#!/usr/bin/env python3
"""
High-craft MSX1 Screen 2 (256x192, TMS9918A 15-color, 2 colors per 8x1 sliver) Artwork Quantizer.
Uses macOS built-in `sips` + pure Python stdlib (zero external dependencies).
"""
import os, sys, struct, zlib, subprocess, tempfile

TMS_PAL = [
    (0, 0, 0),        # 0: Transparent
    (0, 0, 0),        # 1: Black
    (33, 200, 66),    # 2: Medium Green
    (94, 220, 120),   # 3: Light Green
    (84, 85, 237),    # 4: Dark Blue
    (125, 118, 252),  # 5: Light Blue
    (212, 82, 77),    # 6: Dark Red
    (66, 235, 245),   # 7: Cyan
    (252, 85, 84),    # 8: Medium Red
    (255, 121, 120),  # 9: Light Red / Coral
    (212, 193, 84),   # 10: Dark Yellow / Amber
    (230, 206, 128),  # 11: Light Yellow / Gold
    (33, 176, 59),    # 12: Dark Green
    (201, 91, 186),   # 13: Magenta / Purple
    (204, 204, 204),  # 14: Gray
    (255, 255, 255),  # 15: White
]

# Full cyberpunk Blade Runner subset (excludes bright greens #2/#3/#12 which clash on dark neon scenes)
CYBER_COLS = [1, 4, 5, 6, 7, 8, 9, 10, 11, 13, 14, 15]
PAIRS = [(CYBER_COLS[i], CYBER_COLS[j]) for i in range(len(CYBER_COLS)) for j in range(i + 1, len(CYBER_COLS))]

BAYER4 = [
    [ 0,  8,  2, 10],
    [12,  4, 14,  6],
    [ 3, 11,  1,  9],
    [15,  7, 13,  5],
]
BAYER4 = [[(v + 0.5) / 16.0 - 0.5 for v in row] for row in BAYER4]


def read_bmp_256x192(path):
    data = open(path, "rb").read()
    assert data[:2] == b"BM"
    off = struct.unpack_from("<I", data, 10)[0]
    w, h = struct.unpack_from("<ii", data, 18)
    bpp = struct.unpack_from("<H", data, 28)[0]
    top_down = h < 0
    h = abs(h)
    assert w == 256 and h == 192 and bpp in (24, 32), f"Got {w}x{h} {bpp}bpp"
    bypp = bpp // 8
    stride = (w * bypp + 3) & ~3
    rows = []
    for y in range(h):
        sy = y if top_down else (h - 1 - y)
        base = off + sy * stride
        row = []
        for x in range(w):
            b, g, r = data[base + x*bypp], data[base + x*bypp + 1], data[base + x*bypp + 2]
            row.append((r, g, b))
        rows.append(row)
    return rows


def write_png_rgb(path, w, h, rgb_rows):
    raw = bytearray()
    for y in range(h):
        raw.append(0)
        for r, g, b in rgb_rows[y]:
            raw.append(r); raw.append(g); raw.append(b)
    def chunk(tag, data):
        return (struct.pack(">I", len(data)) + tag + data +
                struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF))
    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n"
                + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
                + chunk(b"IDAT", zlib.compress(bytes(raw), 9))
                + chunk(b"IEND", b""))


def rgb_dist_sq(r1, g1, b1, r2, g2, b2):
    rm = (r1 + r2) * 0.5
    dr = r1 - r2; dg = g1 - g2; db = b1 - b2
    return (2.0 + rm / 256.0) * dr * dr + 4.0 * dg * dg + (2.0 + (255.0 - rm) / 256.0) * db * db


def quantize_screen2(rgb_rows, dither_strength=58.0, gamma=0.64, dark_crush=6.0, sat_boost=1.18):
    """Quantize 256x192 RGB image to authentic MSX1 Screen 2 (strictly 2 colors per 8x1 sliver!)."""
    # Apply shadow-lifting gamma so dark cyberpunk architecture & steel hulls render as rich
    # Bayer-dithered #4/#1 dark blue, #E/#1 steel, & #D/#1 violet instead of crushing to pure black!
    adj = []
    for y in range(192):
        row = []
        for r, g, b in rgb_rows[y]:
            r = max(0.0, (r - dark_crush) * (255.0 / (255.0 - dark_crush)))
            g = max(0.0, (g - dark_crush) * (255.0 / (255.0 - dark_crush)))
            b = max(0.0, (b - dark_crush) * (255.0 / (255.0 - dark_crush)))
            r = 255.0 * ((r / 255.0) ** gamma)
            g = 255.0 * ((g / 255.0) ** gamma)
            b = 255.0 * ((b / 255.0) ** gamma)
            avg = (r + g + b) / 3.0
            r = min(255.0, max(0.0, avg + (r - avg) * sat_boost))
            g = min(255.0, max(0.0, avg + (g - avg) * sat_boost))
            b = min(255.0, max(0.0, avg + (b - avg) * sat_boost))
            row.append((r, g, b))
        adj.append(row)

    out_rows = [[(0, 0, 0)] * 256 for _ in range(192)]
    tile_pats = [[bytearray(8) for _ in range(768)]]
    sliver_cols = [[0] * 192 for _ in range(32)]  # per tx, per y: (fg<<4)|bg

    # Precompute pair RGB tuples
    pair_rgb = [(c0, c1, TMS_PAL[c0], TMS_PAL[c1]) for c0, c1 in PAIRS]

    for y in range(192):
        brow = BAYER4[y & 3]
        arow = adj[y]
        orow = out_rows[y]
        for tx in range(32):
            x0 = tx * 8
            # Compute dithered targets for this 8-px sliver
            d_pix = []
            for px in range(8):
                r, g, b = arow[x0 + px]
                d = brow[(x0 + px) & 3] * dither_strength
                d_pix.append((
                    min(255.0, max(0.0, r + d)),
                    min(255.0, max(0.0, g + d)),
                    min(255.0, max(0.0, b + d)),
                ))
            # Pick best (c0, c1) pair minimizing total perceptual error across all 8 pixels!
            best_err = 1e30
            best_c0 = 1; best_c1 = 1
            best_bits = 0
            for c0, c1, (r0, g0, b0), (r1, g1, b1) in pair_rgb:
                err = 0.0
                bits = 0
                for px in range(8):
                    pr, pg, pb = d_pix[px]
                    e0 = rgb_dist_sq(pr, pg, pb, r0, g0, b0)
                    e1 = rgb_dist_sq(pr, pg, pb, r1, g1, b1)
                    if e1 < e0:
                        err += e1
                        bits |= (0x80 >> px)
                    else:
                        err += e0
                    if err >= best_err:
                        break
                if err < best_err:
                    best_err = err
                    best_c0 = c0; best_c1 = c1
                    best_bits = bits
            # Write exact MSX1 Screen 2 pixels
            col0 = TMS_PAL[best_c0]
            col1 = TMS_PAL[best_c1]
            for px in range(8):
                orow[x0 + px] = col1 if (best_bits & (0x80 >> px)) else col0

    # Measure unique (pattern, color) tiles per Screen 2 third (remember max 256/third in Screen 2!)
    uniq_thirds = []
    for third in range(3):
        seen = set()
        for ty in range(third * 8, (third + 1) * 8):
            for tx in range(32):
                tile = tuple(out_rows[ty * 8 + py][tx * 8 + px] for py in range(8) for px in range(8))
                seen.add(tile)
        uniq_thirds.append(len(seen))
    return out_rows, uniq_thirds


def convert_image(src_path, dst_msx_png, dither=58.0, gamma=0.64, dark_crush=6.0, sat=1.18):
    with tempfile.NamedTemporaryFile(suffix=".bmp", delete=False) as tf:
        tmp_bmp = tf.name
    try:
        subprocess.run(
            ["sips", "-z", "192", "256", "-s", "format", "bmp", src_path, "--out", tmp_bmp],
            check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL
        )
        rows = read_bmp_256x192(tmp_bmp)
    finally:
        if os.path.exists(tmp_bmp): os.remove(tmp_bmp)
    msx_rows, uniq = quantize_screen2(rows, dither_strength=dither, gamma=gamma, dark_crush=dark_crush, sat_boost=sat)
    write_png_rgb(dst_msx_png, 256, 192, msx_rows)
    print(f"Saved {dst_msx_png} | Screen 2 unique tiles/third = {uniq} (<= 256 exact!)")
    return msx_rows, uniq


if __name__ == "__main__":
    root = "/Users/santi/Dropbox/Brain/AI-coded/msx-demo"
    art_dir = os.path.join(root, "art")
    os.makedirs(art_dir, exist_ok=True)
    brain_dir = "/Users/santi/.gemini/antigravity/brain/eda66728-0aef-4472-85a5-f38d064d73a6"
    scratch = os.path.join(brain_dir, "scratch")

    jobs = [
        ("neoncity",  os.path.join(brain_dir, "cyberpunk_megacity_msx_1797296690482.jpg"),               58.0, 0.62, 6.0, 1.22),
        ("spaceship", os.path.join(brain_dir, "cyberpunk_starfighter_msx_1797296692568.jpg"),            56.0, 0.62, 5.0, 1.16),
        ("megabrain", os.path.join(brain_dir, "cyberpunk_biomechanical_brain_citadel_1797296689589.jpg"), 56.0, 0.66, 6.0, 1.18),
    ]
    for name, src, dith, gam, crush, sat in jobs:
        orig_dst = os.path.join(art_dir, f"{name}-orig.jpg")
        msx_dst  = os.path.join(art_dir, f"{name}-msx.png")
        with open(src, "rb") as fi, open(orig_dst, "wb") as fo:
            fo.write(fi.read())
        rows, _ = convert_image(src, msx_dst, dither=dith, gamma=gam, dark_crush=crush, sat=sat)
        zoom = [[rows[y // 2][x // 2] for x in range(512)] for y in range(384)]
        write_png_rgb(os.path.join(scratch, f"art_{name}_2x.png"), 512, 384, zoom)
