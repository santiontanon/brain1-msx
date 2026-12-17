#!/usr/bin/env python3
"""
Generates a 16 KB wrapped 32x32 4-shade texture binary (asm/data/rotozoom_tex.bin)
for the MSX1 Screen 1 halftone rotozoomer (Page 2 ROM: #8000..#BFFF):
  - #8000..#9FFF (8 KB): 32 rows x 256 bytes (32px row repeated x8), values 0..3
  - #A000..#BFFF (8 KB): same 32 rows x 256 bytes pre-shifted << 4 (0, #10, #20, #30)

Usage:
  python3 tools/gen_rotozoom_tex.py                   # built-in 3D orb + diamond pattern
  python3 tools/gen_rotozoom_tex.py --export-png      # export built-in 32x32 4-shade PNG to art/rotozoom-tex.png
  python3 tools/gen_rotozoom_tex.py art/rotozoom-tex.png # convert 32x32 (or any) PNG to 4-shade binary
"""

import math
import os
import struct
import sys
import zlib

DEFAULT_PNG_PATH = os.path.join("art", "rotozoom-tex.png")
SHADE_GRAY = (0, 85, 170, 255)


def make_builtin_texture():
    tex = [[0] * 32 for _ in range(32)]
    for y in range(32):
        for x in range(32):
            dx = x - 15.5
            dy = y - 15.5
            r = math.hypot(dx, dy)
            if r <= 11.5:
                # 3D shaded orb with upper-left highlight
                dl = math.hypot(dx + 3.5, dy + 3.5)
                if dl < 4.5:
                    v = 3
                elif dl < 9.0:
                    v = 2
                else:
                    v = 1
            elif r <= 13.5:
                v = 0
            else:
                # Seamless beveled corner diamonds across tile boundaries
                cx = min(x, 31 - x)
                cy = min(y, 31 - y)
                md = cx + cy
                if md <= 4:
                    v = 3
                elif md <= 7:
                    v = 2
                elif md <= 9:
                    v = 1
                else:
                    v = 1 if (x == 0 or y == 0) else 0
            tex[y][x] = v
    return tex


def write_png_32x32(tex, out_path):
    raw = bytearray()
    for y in range(32):
        raw.append(0)
        for x in range(32):
            g = SHADE_GRAY[tex[y][x]]
            raw.extend((g, g, g))
    def chunk(tag, data):
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)
    ihdr = struct.pack(">IIBBBBB", 32, 32, 8, 2, 0, 0, 0)
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    with open(out_path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(bytes(raw), 6)) + chunk(b"IEND", b""))


def read_png_gray(path):
    data = open(path, "rb").read()
    assert data[:8] == b"\x89PNG\r\n\x1a\n", f"Not a PNG file: {path}"
    p = 8
    w = h = bd = ct = 0
    plte = []
    idat = bytearray()
    while p < len(data):
        ln = struct.unpack(">I", data[p : p + 4])[0]
        tag = data[p + 4 : p + 8]
        chunk = data[p + 8 : p + 8 + ln]
        p += 12 + ln
        if tag == b"IHDR":
            w, h, bd, ct = struct.unpack(">IIBB", chunk[:10])
        elif tag == b"PLTE":
            plte = [(chunk[i], chunk[i + 1], chunk[i + 2]) for i in range(0, len(chunk), 3)]
        elif tag == b"IDAT":
            idat.extend(chunk)
        elif tag == b"IEND":
            break
    raw = zlib.decompress(bytes(idat))
    bpp = {0: 1, 2: 3, 3: 1, 4: 2, 6: 4}[ct]
    stride = w * bpp
    rows = []
    prev = bytes(stride)
    pos = 0
    for _ in range(h):
        ft = raw[pos]; pos += 1
        row = bytearray(raw[pos : pos + stride]); pos += stride
        if ft == 1:
            for x in range(bpp, stride): row[x] = (row[x] + row[x - bpp]) & 255
        elif ft == 2:
            for x in range(stride): row[x] = (row[x] + prev[x]) & 255
        elif ft == 3:
            for x in range(stride):
                a = row[x - bpp] if x >= bpp else 0
                row[x] = (row[x] + ((a + prev[x]) >> 1)) & 255
        elif ft == 4:
            for x in range(stride):
                a = row[x - bpp] if x >= bpp else 0
                b = prev[x]
                c = prev[x - bpp] if x >= bpp else 0
                pa, pb, pc = abs(b - c), abs(a - c), abs(a + b - 2 * c)
                row[x] = (row[x] + (a if pa <= pb and pa <= pc else (b if pb <= pc else c))) & 255
        prev = bytes(row)
        gray_row = []
        for x in range(w):
            if ct == 0:
                g = row[x]
            elif ct == 4:
                g = row[x * 2] if row[x * 2 + 1] >= 128 else 0
            elif ct == 3:
                r, gr, b = plte[row[x]]
                g = (299 * r + 587 * gr + 114 * b) // 1000
            elif ct == 6:
                g = 0 if row[x * 4 + 3] < 128 else (299 * row[x * 4] + 587 * row[x * 4 + 1] + 114 * row[x * 4 + 2]) // 1000
            else:
                g = (299 * row[x * 3] + 587 * row[x * 3 + 1] + 114 * row[x * 3 + 2]) // 1000
            gray_row.append(g)
        rows.append(gray_row)
    return w, h, rows


def load_image_texture(path):
    w, h, rows = read_png_gray(path)
    px = [rows[(y * h) // 32][(x * w) // 32] for y in range(32) for x in range(32)]
    lo, hi = min(px), max(px)
    span = max(1, hi - lo)
    tex = [[0] * 32 for _ in range(32)]
    for y in range(32):
        for x in range(32):
            norm = (px[y * 32 + x] - lo) / span
            tex[y][x] = min(3, int(norm * 4))
    return tex


def write_rotozoom_bin(tex, out_path):
    # Low bank (#8000..#9FFF): values 0..3, each 32-byte row repeated 8 times = 256 B
    low_bank = bytearray()
    high_bank = bytearray()
    for y in range(32):
        row = bytes(tex[y])
        low_bank.extend(row * 8)
        high_bank.extend(bytes(v << 4 for v in row) * 8)
    assert len(low_bank) == 8192 and len(high_bank) == 8192
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    with open(out_path, "wb") as f:
        f.write(low_bank)
        f.write(high_bank)


def write_rotozoom_packed_256(tex, out_path):
    # 256 bytes total: 32 rows x 8 bytes (4 horizontal 2-bit pixels per byte, MSB first)
    packed = bytearray()
    for y in range(32):
        row = tex[y]
        for x in range(0, 32, 4):
            b = (row[x] << 6) | (row[x + 1] << 4) | (row[x + 2] << 2) | row[x + 3]
            packed.append(b)
    assert len(packed) == 256
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    with open(out_path, "wb") as f:
        f.write(packed)


def main():
    out_16k = os.path.join("asm", "data", "rotozoom_tex.bin")
    out_256 = os.path.join("asm", "data", "rotozoom_tex_256.bin")
    if "--export-png" in sys.argv:
        tex = make_builtin_texture()
        write_png_32x32(tex, DEFAULT_PNG_PATH)
        print(f"Exported editable 32x32 4-shade texture to {DEFAULT_PNG_PATH}")
        return
    if len(sys.argv) > 1:
        tex = load_image_texture(sys.argv[1])
        src_desc = sys.argv[1]
    else:
        tex = make_builtin_texture()
        src_desc = "built-in 32x32 shaded orb & diamond pattern"
    write_rotozoom_bin(tex, out_16k)
    write_rotozoom_packed_256(tex, out_256)
    print(f"Wrote {out_16k} (16384 B) and {out_256} (256 B) from {src_desc}")


if __name__ == "__main__":
    main()
