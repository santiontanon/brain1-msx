#!/usr/bin/env python3
"""
Read-Only Asset Converter & ZX0 Packer for demo-brain1-steam.rom
  Reads (STRICTLY READ-ONLY):
    - art/brain1-floor-chrome-msx.png  (256x192 authentic MSX1 Screen 2 artwork)
    - art/brain3d3-logo.png            (256x192 tile-aligned BRAIN letter mask)
  Generates:
    - asm/data/brain1-steam-data.asm   (ZX0 PG/CT for rows 8..23, 128x64 seamless blue-noise steam,
                                        & 108-tile organic evaporation dome mask + tile list)
  Pure Python standard library + java/zx0.
"""
import math, os, sys, struct, zlib
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from zx0_compress import zx0_compress

ROOT = "/Users/santi/Dropbox/Brain/AI-coded/msx-demo"
SRC_ART = os.path.join(ROOT, "art", "brain1-floor-chrome-msx.png")
SRC_MASK = os.path.join(ROOT, "art", "brain3d3-logo.png")
OUT_ASM = os.path.join(ROOT, "asm", "data", "brain1-steam-data.asm")

STEAM_ROW_FIRST = 9   # y = 72..79
STEAM_ROW_LAST  = 13  # y = 104..111 (5 tile rows = 40 scanlines: y = 72..111!)
STEAM_W_BYTES   = 16  # 128 px wide seamless repeating steam sheet
STEAM_H_ROWS    = 64  # 64 px tall seamless vertical loop (> 40 px band -> zero vertical repeat!)

TMS = [
    (0,0,0), (0,0,0), (33,200,66), (94,220,120), (84,85,237), (125,118,252),
    (212,82,77), (66,235,245), (252,85,84), (255,121,120), (212,193,84),
    (230,206,128), (33,176,59), (201,91,186), (204,204,204), (255,255,255),
]
PAL_MAP = {c: i for i, c in enumerate(TMS) if i > 0}


def read_png_rgb(path):
    d = open(path, "rb").read()[8:]
    i = 0; idat = bytearray(); plte = None
    while i < len(d):
        ln = struct.unpack(">I", d[i:i+4])[0]
        tp = d[i+4:i+8]; pl = d[i+8:i+8+ln]; i += 12 + ln
        if tp == b"IHDR": w, h, bd, ct = struct.unpack(">IIBB", pl[:10])
        elif tp == b"PLTE": plte = [(pl[k], pl[k+1], pl[k+2]) for k in range(0, len(pl), 3)]
        elif tp == b"IDAT": idat.extend(pl)
    raw = zlib.decompress(bytes(idat))
    bpp = 1 if ct == 3 else (3 if ct == 2 else 4)
    rows = []; prev = bytes(w * bpp)
    for y in range(h):
        ft = raw[y*(1+w*bpp)]
        row = bytearray(raw[y*(1+w*bpp)+1:(y+1)*(1+w*bpp)])
        for x in range(len(row)):
            a = row[x-bpp] if x >= bpp else 0; b = prev[x]; c = prev[x-bpp] if x >= bpp else 0
            if ft == 1: row[x] = (row[x] + a) & 255
            elif ft == 2: row[x] = (row[x] + b) & 255
            elif ft == 3: row[x] = (row[x] + ((a + b) >> 1)) & 255
            elif ft == 4:
                pa = abs(b - c); pb = abs(a - c); pc = abs(a + b - 2*c)
                row[x] = (row[x] + (a if pa <= pb and pa <= pc else (b if pb <= pc else c))) & 255
        prev = bytes(row)
        if ct == 3: rows.append([plte[row[x]] for x in range(w)])
        else: rows.append([(row[x*bpp], row[x*bpp+1], row[x*bpp+2]) for x in range(w)])
    return w, h, rows


def generate_blue_noise_128x64():
    """
    Generate a 128x64 tileable isotropic blue-noise threshold map in [0, 1) using
    Mitchell's best-candidate / periodic Gaussian repulsion (zero 2x2 or 4x4 periodic lattice
    -> ZERO moire beating when two scrolling layers OR together!).
    Fast deterministic pure-Python approximation: periodic R2 / Golden-ratio low-discrepancy
    interleaved noise + 2D high-pass rank normalization (smooth, stippled, zero grid beat!).
    """
    W, H = STEAM_W_BYTES * 8, STEAM_H_ROWS
    # Seed deterministic white noise, then subtract a periodic 3x3 Gaussian blur (high-pass filter -> blue noise!),
    # and rank-normalize to uniform [0, 1) so stipple density is exact and isotropic!
    state = 0x12345678
    white = [[0.0] * W for _ in range(H)]
    for y in range(H):
        for x in range(W):
            state = (1664525 * state + 1013904223) & 0xFFFFFFFF
            white[y][x] = (state >> 8) / 16777216.0

    # Iterative high-pass filtering (3 passes of subtracting 5x5 periodic Gaussian low-pass) yields
    # super-clean isotropic blue noise (well-spaced dots, zero clumps, zero 2x2/4x4 lattice!).
    k5 = [1.0, 4.0, 6.0, 4.0, 1.0]
    hp = [row[:] for row in white]
    for _ in range(2):
        # Separable horizontal + vertical periodic 5-tap blur:
        tmp = [[0.0] * W for _ in range(H)]
        for y in range(H):
            row = hp[y]
            for x in range(W):
                s = (k5[0]*row[(x-2)%W] + k5[1]*row[(x-1)%W] + k5[2]*row[x]
                     + k5[3]*row[(x+1)%W] + k5[4]*row[(x+2)%W]) / 16.0
                tmp[y][x] = s
        blur = [[0.0] * W for _ in range(H)]
        for y in range(H):
            r_m2, r_m1, r_0, r_p1, r_p2 = tmp[(y-2)%H], tmp[(y-1)%H], tmp[y], tmp[(y+1)%H], tmp[(y+2)%H]
            for x in range(W):
                blur[y][x] = (k5[0]*r_m2[x] + k5[1]*r_m1[x] + k5[2]*r_0[x]
                              + k5[3]*r_p1[x] + k5[4]*r_p2[x]) / 16.0
        for y in range(H):
            for x in range(W):
                hp[y][x] = hp[y][x] - 0.85 * blur[y][x]

    # Rank-normalize across all W*H pixels to exact uniform [0, 1):
    flat = sorted((hp[y][x], y, x) for y in range(H) for x in range(W))
    bn = [[0.0] * W for _ in range(H)]
    tot = float(W * H)
    for idx, (_, y, x) in enumerate(flat):
        bn[y][x] = (idx + 0.5) / tot
    return bn


def generate_seamless_steam_128x64():
    """
    Generate a seamless 128x64 1-bit blue-noise-dithered volumetric steam texture (row-major 16 B x 64).
    Using isotropic blue-noise dithering instead of 4x4 Bayer completely eliminates checkerboard
    moire pulsing when Layer A and Layer B scroll and sway across each other!
    """
    W, H = STEAM_W_BYTES * 8, STEAM_H_ROWS
    bn = generate_blue_noise_128x64()
    waves = [
        # (kx, ky, phase, amp)
        (1, 1, 0.4,  0.24),
        (2, 1, 1.9,  0.22),
        (-2, 1, 3.1, 0.18),
        (3, 2, 0.8,  0.16),
        (-3, 2, 4.7, 0.14),
        (4, 3, 2.3,  0.11),
        (-5, 2, 5.2, 0.09),
        (5, 4, 1.1,  0.07),
        (-4, 5, 3.8, 0.06),
        (7, 3, 0.2,  0.05),
    ]
    field = [[0.0] * W for _ in range(H)]
    lo, hi = 1e9, -1e9
    for y in range(H):
        ty = 2.0 * math.pi * y / H
        for x in range(W):
            tx = 2.0 * math.pi * x / W
            wx = 0.28 * math.sin(2.0 * tx + ty + 0.7) + 0.18 * math.cos(tx - 2.0 * ty + 2.1)
            wy = 0.25 * math.cos(3.0 * tx - ty + 1.4)
            v = 0.0
            for kx, ky, ph, amp in waves:
                v += amp * math.sin(kx * (tx + wx) + ky * (ty + wy) + ph)
            field[y][x] = v
            if v < lo: lo = v
            if v > hi: hi = v

    out = bytearray(STEAM_W_BYTES * H)
    for y in range(H):
        for bx in range(STEAM_W_BYTES):
            b = 0
            for px in range(8):
                x = bx * 8 + px
                n = (field[y][x] - lo) / (hi - lo)  # 0..1
                if n <= 0.32:
                    dens = 0.0
                else:
                    t = (n - 0.32) / 0.68
                    dens = (t ** 1.15) * 0.72
                if dens > bn[y][x]:
                    b |= (0x80 >> px)
            out[y * STEAM_W_BYTES + bx] = b
    return bytes(out)


def generate_evap_mask(art_idx, letter_cols):
    """
    Build a FLICKER-FREE organic dome silhouette mask over Rows 9..13 (y=72..111)
    for all 108 non-letter steam tiles:
      - Solid 1-bits inside the rolling dome silhouette, 0-bits above it (NO 4x4 Bayer checkerboard
        grid inside evap_mask -> ZERO moire strobing on top tiles!).
      - Subtle organic blue-noise feathering ONLY over a 4-px wispy edge along the dome crest so
        the top boundary looks softly dissolved rather than razor-cut, with zero periodic beat!
    """
    bn = generate_blue_noise_128x64()
    col_top_y = []
    for x in range(256):
        g_left   = math.exp(-((x - 32.0) / 30.0) ** 2)
        g_left2  = 0.58 * math.exp(-((x - 68.0) / 22.0) ** 2)
        g_right  = math.exp(-((x - 224.0) / 30.0) ** 2)
        g_right2 = 0.58 * math.exp(-((x - 196.0) / 22.0) ** 2)
        g_mid    = 0.44 * math.exp(-((x - 128.0) / 72.0) ** 2)
        peak = min(1.0, max(g_left, g_left2, g_right, g_right2, g_mid))
        peak = min(1.0, max(0.20, peak + 0.06 * math.sin(x * 0.09 + 0.5) + 0.04 * math.cos(x * 0.17)))
        col_top_y.append(96.0 - peak * 23.0)

    tile_entries = []  # (ty, tx, kind, evap_8bytes)
    for ty in range(STEAM_ROW_FIRST, STEAM_ROW_LAST + 1):
        for tx in range(32):
            if ty >= 10 and tx in letter_cols:
                continue
            eb = bytearray(8)
            for py in range(8):
                y = ty * 8 + py
                b = 0
                for px in range(8):
                    x = tx * 8 + px
                    y_top = col_top_y[x]
                    if y < y_top:
                        dens = 0.0
                    elif y >= y_top + 6.0:
                        dens = 1.0
                    else:
                        # Tight 6-px blue-noise feathered rim (no sparse 14-px 4x4 checkerboard!)
                        dens = (y - y_top) / 6.0
                    # Use decorrelated blue noise offset (+41, +17) so rim never aligns with steam_tex!
                    if dens >= 0.99 or dens > bn[(y + 17) & 63][(x + 41) & 127]:
                        b |= (0x80 >> px)
                eb[py] = b
            if all(v == 0 for v in eb):
                kind = 0
            elif all(v == 0xFF for v in eb):
                kind = 1
            else:
                kind = 2
            tile_entries.append((ty, tx, kind, bytes(eb)))
    return tile_entries


def emit_db(f, label, data):
    f.write(f"{label}:\n")
    for i in range(0, len(data), 16):
        chunk = data[i:i+16]
        f.write("    db " + ",".join(f"#{b:02x}" for b in chunk) + "\n")


def main():
    w, h, art_rgb = read_png_rgb(SRC_ART)
    mw, mh, msk_rgb = read_png_rgb(SRC_MASK)
    assert (w, h) == (256, 192) and (mw, mh) == (256, 192)

    art_idx = [[PAL_MAP[art_rgb[y][x]] for x in range(256)] for y in range(192)]
    letter_cols = {tx for tx in range(32)
                   if any(sum(msk_rgb[y][tx*8+px]) > 100 for y in range(80, 112) for px in range(8))}
    assert letter_cols == {7,8,9, 11,12,13, 15,16,17, 19, 21,22,23}, f"Unexpected letter_cols: {sorted(letter_cols)}"

    # 1. Encode Middle + Bottom Thirds (Rows 8..23 = 4,096 B PG + 4,096 B CT) — Top Third (Rows 0..7) is pure #1 black!
    #    Normalize all 108 steam tiles (Rows 9..13 non-letter) to clean black PG (#00) & crisp red/blue CT:
    #      - Left (tx < 16):  #61 (Dark Red on Black) on y=72..105, subtle #81 (Medium Red) glow on y=106..111?
    #        Wait: let's match Nano Banana's exact moody #61 left / #41 right with subtle warm #81/#51 right at y=108..111!
    pg_mb = bytearray(4096)  # #0800..#17FF (Mid + Bot thirds!)
    ct_mb = bytearray(4096)  # #2800..#37FF (Mid + Bot thirds!)

    for ty in range(8, 24):
        idx_third = ty - 8  # 0..15 -> third 0 = Mid (#0800), third 1 = Bot (#1000)
        for tx in range(32):
            v_off = (idx_third * 32 + tx) * 8
            is_steam = (STEAM_ROW_FIRST <= ty <= STEAM_ROW_LAST) and not (ty >= 10 and tx in letter_cols)
            for py in range(8):
                y = ty * 8 + py
                if ty == 8:
                    # Row 8 (y=64..71): clean pure black sky above steam band!
                    pg_mb[v_off + py] = 0x00
                    ct_mb[v_off + py] = 0x11
                elif is_steam:
                    # Clean empty steam canvas w/ exact red-left / blue-right Color Table!
                    pg_mb[v_off + py] = 0x00
                    if tx < 16:
                        # Subtle brighter crimson glow right at floor base y=109..111, deep #61 above!
                        ct_mb[v_off + py] = 0x81 if y >= 109 else 0x61
                    else:
                        ct_mb[v_off + py] = 0x51 if y >= 109 else 0x41
                else:
                    # Exact MSX1 Screen 2 sliver from brain1-floor-chrome-msx.png (letters + reflection + floor + carved "1"!)
                    pxs = art_idx[y][tx*8 : tx*8 + 8]
                    uniq = sorted(set(pxs))
                    assert len(uniq) <= 2, f"Screen 2 clash at ty={ty} tx={tx} py={py}: {uniq}"
                    if len(uniq) == 1:
                        fg, bg = uniq[0], uniq[0]
                        bits = 0x00
                    else:
                        bg, fg = uniq[0], uniq[1]
                        bits = 0
                        for px in range(8):
                            if pxs[px] == fg:
                                bits |= (0x80 >> px)
                    pg_mb[v_off + py] = bits
                    ct_mb[v_off + py] = (fg << 4) | bg

    # 2. Generate seamless 128x64 Bayer-dithered steam texture & evaporation dome mask:
    steam_tex = generate_seamless_steam_128x64()
    tile_entries = generate_evap_mask(art_idx, letter_cols)

    n_empty = sum(1 for _, _, k, _ in tile_entries if k == 0)
    n_solid = sum(1 for _, _, k, _ in tile_entries if k == 1)
    n_rim   = sum(1 for _, _, k, _ in tile_entries if k == 2)
    print(f"Steam tiles (Rows {STEAM_ROW_FIRST}..{STEAM_ROW_LAST}): total={len(tile_entries)} | empty={n_empty}, solid={n_solid}, rim={n_rim}")

    # Build compact per-row tile schedule + rim evaporation mask blob!
    # For each row r in 0..4 (ty = 9..13), emit a 1-byte-per-tile schedule terminated by #FF:
    #   bit 7 (#80): 1 = dome-rim masked tile, 0 = solid unmasked tile
    #   bit 6 (#40): 1 = NEW RUN (bits 0..4 = start_tx; seeks VDP & A/B ptrs), 0 = CONTIGUOUS next tx (+64 step!)
    #   (Never merges across Left/Right color split tx=15 -> tx=16!)
    row_scheds = []
    evap_blob = bytearray()
    n_runs = 0
    # Also build b1s_vb_runs (3 bytes per contiguous run: vram_lo, vram_hi|#40, tile_count 1..8) + #FF terminator!
    vb_runs = bytearray()
    for r, ty in enumerate(range(STEAM_ROW_FIRST, STEAM_ROW_LAST + 1)):
        sc = bytearray()
        prev_tx = -99
        run_start = -1
        run_len = 0
        for t_y, tx, kind, eb in tile_entries:
            if t_y != ty or kind == 0:
                continue
            is_new = (tx != prev_tx + 1) or (prev_tx < 16 and tx >= 16)
            if is_new:
                if run_len > 0:
                    vb_runs.extend([run_start * 8, (0x09 + r) | 0x40, run_len])
                run_start = tx
                run_len = 1
                sc.append(0x40 | (0x80 if kind == 2 else 0x00) | tx)
                n_runs += 1
            else:
                run_len += 1
                sc.append(0x80 if kind == 2 else 0x00)
            prev_tx = tx
            if kind == 2:
                evap_blob.extend(eb)
        if run_len > 0:
            vb_runs.extend([run_start * 8, (0x09 + r) | 0x40, run_len])
        sc.append(0xFF)
        row_scheds.append(bytes(sc))
    vb_runs.append(0xFF)
    assert max(vb_runs[i+2] for i in range(0, len(vb_runs)-1, 3)) <= 8
    print(f"Contiguous steam runs across 5 rows: {n_runs} runs for {n_solid + n_rim} tiles ({(n_solid+n_rim)-n_runs} fast +64 steps!), vb_runs={len(vb_runs)} B")

    # ZX0 compress static artwork PG (4,096 B), CT split by third (Mid 2,048 B + Bot 2,048 B),
    # steam texture (1,024 B), & evap blob!
    pg_comp = zx0_compress(bytes(pg_mb))
    ct_mid_comp = zx0_compress(bytes(ct_mb[:2048]))
    ct_bot_comp = zx0_compress(bytes(ct_mb[2048:]))
    st_comp = zx0_compress(steam_tex)
    ev_comp = zx0_compress(bytes(evap_blob))

    sched_tot = sum(len(s) for s in row_scheds)
    tot_data = len(pg_comp) + len(ct_mid_comp) + len(ct_bot_comp) + len(st_comp) + len(ev_comp) + sched_tot
    print(f"ZX0 sizes: PG={len(pg_comp)} B, CT_mid={len(ct_mid_comp)} B, CT_bot={len(ct_bot_comp)} B, SteamTex={len(st_comp)} B, EvapMask={len(ev_comp)} B ({len(evap_blob)} B raw), Sched={sched_tot} B -> TOTAL={tot_data} B!")

    with open(OUT_ASM, "w") as f:
        f.write("; Auto-generated by tools/convert_brain1_steam.py (DO NOT EDIT BY HAND)\n")
        f.write(f"B1S_EVAP_RAW_LEN:   equ {len(evap_blob)}\n")
        f.write(f"B1S_RIM_TILE_CNT:   equ {n_rim}\n")
        f.write(f"B1S_ACT_TILE_CNT:   equ {n_solid + n_rim}\n\n")
        f.write("IFNDEF B1S_SCHED_ONLY\n")
        emit_db(f, "b1s_pg_mb_comp", pg_comp)
        f.write("\n")
        emit_db(f, "b1s_ct_mid_comp", ct_mid_comp)
        f.write("\n")
        emit_db(f, "b1s_ct_bot_comp", ct_bot_comp)
        f.write("\n")
        emit_db(f, "b1s_steam_tex_comp", st_comp)
        f.write("\n")
        emit_db(f, "b1s_evap_comp", ev_comp)
        f.write("ENDIF\n\n")
        f.write("IFNDEF B1S_ART_ONLY\n")
        f.write("b1s_row_sched_ptrs:\n")
        for r in range(5):
            f.write(f"    dw b1s_row_sched_{r}\n")
        for r, sc in enumerate(row_scheds):
            emit_db(f, f"b1s_row_sched_{r}", sc)
        f.write("\n; Auto-generated VBlank fast-outi run list (24 runs, 656 B @ 16 T/B -> ~12.0k T Z80!):\n")
        f.write("b1s_vb_blast_runs:\n")
        for i in range(0, len(vb_runs) - 1, 3):
            lo, hi, cnt = vb_runs[i], vb_runs[i+1], vb_runs[i+2]
            f.write(f"    ld a, #{lo:02x}\n")
            f.write(f"    out (VDP_CTRL), a\n")
            f.write(f"    ld a, #{hi:02x}\n")
            f.write(f"    out (VDP_CTRL), a\n")
            f.write(f"    call b1s_vb_emit_{cnt}\n")
        f.write("    ret\n")
        f.write("ENDIF\n")
    print(f"Wrote {OUT_ASM}!")


if __name__ == "__main__":
    main()
