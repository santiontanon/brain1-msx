#!/usr/bin/env python3
"""
Editable MSX1 Spaceship Spritesheet Generator & Converter (tools/convert_spaceship.py)

Spritesheet layout: art/spaceship-sprites.png (208 x 16 RGB PNG = 13 cells of 16 x 16 px):
  - Cell  0 (x=  0.. 15): Forward Level      (up to 2 MSX1 colors -> Hull + Cockpit/Trim)
  - Cell  1 (x= 16.. 31): Forward Bank Left  (up to 2 MSX1 colors -> Hull + Cockpit/Trim)
  - Cell  2 (x= 32.. 47): Forward Bank Right (up to 2 MSX1 colors -> Hull + Cockpit/Trim)
  - Cell  3 (x= 48.. 63): Side-View Right    (up to 2 MSX1 colors -> Hull + Cockpit/Trim, Scenes 5 & 8!)
  - Cell  4 (x= 64.. 79): Forward Flame A    (1 MSX1 color -> flickering engine flame A)
  - Cell  5 (x= 80.. 95): Forward Flame B    (1 MSX1 color -> flickering engine flame B)
  - Cell  6 (x= 96..111): Side Flame A       (1 MSX1 color -> horizontal exhaust A, aligned to right edge!)
  - Cell  7 (x=112..127): Side Flame B       (1 MSX1 color -> horizontal exhaust B, aligned to right edge!)
  - Cell  8 (x=128..143): CityOrbit Left Lvl (up to 2 MSX1 colors -> Hull + Cockpit, Scene 9!)
  - Cell  9 (x=144..159): CityOrbit Climb    (up to 2 MSX1 colors -> Hull + Cockpit, Scene 9!)
  - Cell 10 (x=160..175): CityOrbit Dive     (up to 2 MSX1 colors -> Hull + Cockpit, Scene 9!)
  - Cell 11 (x=176..191): CityOrbit Flame A  (1 MSX1 color -> rightward exhaust A, aligned to left edge!)
  - Cell 12 (x=192..207): CityOrbit Flame B  (1 MSX1 color -> rightward exhaust B, aligned to left edge!)

Black (#000000) is transparent. Edit art/spaceship-sprites.png freely in any pixel editor
and run `python3 tools/convert_spaceship.py` to regenerate asm/data/spaceship-data.asm
and asm/data/cityorbit2-ship-data.asm!
"""
import os
import sys
import struct
import zlib

REPO_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PNG_PATH = os.path.join(REPO_ROOT, "art", "spaceship-sprites.png")
OUT_ASM = os.path.join(REPO_ROOT, "asm", "data", "spaceship-data.asm")
OUT_CO2_ASM = os.path.join(REPO_ROOT, "asm", "data", "cityorbit2-ship-data.asm")

SHEET_W = 208
SHEET_H = 16
CELL_SIZE = 16
POSE_CELLS = (0, 1, 2)        # Forward: Level, Bank Left, Bank Right
FLAME_CELLS = (4, 5)          # Forward: Afterburner A, Afterburner B
SIDE_POSE_CELL = 3            # Side-View facing right (2 layers: Hull + Cockpit/Trim)
SIDE_FLAME_CELLS = (6, 7)     # Side-View horizontal flames A & B (aligned to right edge of cell)
CO2_POSE_CELLS = (8, 9, 10)   # CityOrbit Left-Flying: Level, Climb (nose-up), Dive (nose-down)
CO2_FLAME_CELLS = (11, 12)    # CityOrbit rightward flames A & B (aligned to left edge of cell)
SHIP_SPRITE_BYTES = (len(POSE_CELLS) * 2 + len(FLAME_CELLS)) * 32      # 256 B (8 x 16x16 patterns)
SHIP_SIDE_BYTES = (2 + len(SIDE_FLAME_CELLS)) * 32                     # 128 B (4 x 16x16 patterns)
CO2_SHIP_BYTES = (len(CO2_POSE_CELLS) * 2 + len(CO2_FLAME_CELLS)) * 32 # 256 B (8 x 16x16 patterns)

TMS_PAL = [
    (0, 0, 0),        # 0: Transparent
    (0, 0, 0),        # 1: Black (treated as transparent in sprite PNG)
    (33, 200, 66),    # 2: Medium Green
    (94, 220, 120),   # 3: Light Green
    (84, 85, 237),    # 4: Dark Blue
    (125, 118, 252),  # 5: Light Blue
    (212, 82, 77),    # 6: Dark Red
    (66, 235, 245),   # 7: Cyan
    (252, 85, 84),    # 8: Medium Red
    (255, 121, 120),  # 9: Light Red / Orange
    (212, 193, 84),   # 10: Dark Yellow
    (230, 206, 128),  # 11: Light Yellow
    (33, 176, 59),    # 12: Dark Green
    (201, 91, 186),   # 13: Magenta
    (204, 204, 204),  # 14: Gray
    (255, 255, 255),  # 15: White
]

# Starter 16x16 MSX1 sprite bitmaps reused from cw_ship_sprites + new Heavy Bank Right pose:
STARTER_POSES = [
    # Cell 0: Level (White #F Hull, Cyan #7 Cockpit)
    (
        15, [0x01,0x03,0x03,0x07,0x07,0x0f,0x1f,0x3f,0x7f,0xff,0xe7,0xc3,0x03,0x00,0x00,0x00,
             0x80,0xc0,0xc0,0xe0,0xe0,0xf0,0xf8,0xfc,0xfe,0xff,0xe7,0xc3,0xc0,0x00,0x00,0x00],
        7,  [0x00,0x00,0x01,0x03,0x03,0x03,0x01,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,
             0x00,0x00,0x80,0xc0,0xc0,0xc0,0x80,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00],
    ),
    # Cell 1: Bank Left
    (
        15, [0x06,0x07,0x0f,0x0f,0x1f,0x3f,0x7f,0xff,0xe7,0xc3,0x01,0x00,0x00,0x00,0x00,0x00,
             0x00,0x00,0x80,0xc0,0xe0,0xf0,0xf8,0xfc,0xfe,0xff,0xf3,0xf1,0x70,0x00,0x00,0x00],
        7,  [0x00,0x00,0x07,0x07,0x07,0x03,0x01,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,
             0x00,0x00,0x00,0x80,0x80,0x80,0x80,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00],
    ),
    # Cell 2: Bank Right
    (
        15, [0x00,0x00,0x01,0x03,0x07,0x0f,0x1f,0x3f,0x7f,0xff,0xcf,0x8f,0x0e,0x00,0x00,0x00,
             0x60,0xe0,0xf0,0xf0,0xf8,0xfc,0xfe,0xff,0xe7,0xc3,0x80,0x00,0x00,0x00,0x00,0x00],
        7,  [0x00,0x00,0x00,0x01,0x01,0x01,0x01,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,
             0x00,0x00,0xe0,0xe0,0xe0,0xc0,0x80,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00],
    ),
    # Cell 3: Side-View Starfighter facing right (White #F Hull, Light Blue #5 Cockpit/Trim)
    (
        15, [0x00,0x00,0x60,0x70,0x38,0x3c,0x7e,0xff,0xff,0xff,0x7e,0x3f,0x38,0x60,0x00,0x00,
             0x00,0x00,0x00,0x00,0x00,0x00,0x0c,0xfc,0xff,0xfc,0x0c,0xe0,0x00,0x00,0x00,0x00],
        5,  [0x00,0x00,0x00,0x00,0x01,0x03,0x01,0x00,0x00,0x00,0x01,0x00,0x00,0x00,0x00,0x00,
             0x00,0x00,0x00,0x00,0xe0,0xf0,0xf0,0x00,0x00,0x00,0xf0,0x00,0x00,0x00,0x00,0x00],
    ),
]

STARTER_FLAMES = [
    # Cell 4: Dual Afterburner Flame A (Light Red/Orange #9)
    (9,  [0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x04,0x0e,0x06,0x02,
          0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x20,0x70,0x60,0x40]),
    # Cell 5: Dual Afterburner Flame B (Light Yellow #B)
    (11, [0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x06,0x06,0x02,0x00,
          0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x60,0x60,0x40,0x00]),
]

STARTER_SIDE_FLAMES = [
    # Cell 6: Horizontal Side Flame A (Light Red/Orange #9, anchored to right edge x=15!)
    (9,  [0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x07,0x00,0x00,0x00,0x00,0x00,0x00,0x00,
          0x00,0x00,0x00,0x00,0x00,0x00,0x0f,0xff,0xff,0xff,0x0f,0x00,0x00,0x00,0x00,0x00]),
    # Cell 7: Horizontal Side Flame B (Light Yellow #B, anchored to right edge x=15!)
    (11, [0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x01,0x00,0x00,0x00,0x00,0x00,0x00,0x00,
          0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x3f,0xff,0x3f,0x00,0x00,0x00,0x00,0x00,0x00]),
]

STARTER_CO2_POSES = [
    # Cell 8: CityOrbit Left-Flying Level (White #F Hull, Cyan #7 Cockpit)
    (
        15, [0x00,0x00,0x00,0x00,0x00,0x07,0x3f,0xff,0x7f,0x0f,0x01,0x00,0x00,0x00,0x00,0x00,
             0x00,0x00,0x0c,0x1c,0x3c,0xfc,0xfe,0xfe,0xfe,0xfc,0xf8,0x70,0x00,0x00,0x00,0x00],
        7,  [0x00,0x00,0x00,0x00,0x00,0x07,0x0f,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,
             0x00,0x00,0x00,0x00,0x00,0x80,0xc0,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00],
    ),
    # Cell 9: CityOrbit Left-Flying Climb / Nose-Up (White #F Hull, Cyan #7 Cockpit)
    (
        15, [0x00,0x00,0x00,0x00,0x03,0x1f,0x7f,0xff,0x3f,0x07,0x00,0x00,0x00,0x00,0x00,0x00,
             0x00,0x00,0x00,0x0c,0x1c,0x7c,0xfc,0xfe,0xfe,0xfe,0xfc,0xf0,0x60,0x00,0x00,0x00],
        7,  [0x00,0x00,0x00,0x00,0x03,0x0f,0x07,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,
             0x00,0x00,0x00,0x00,0x00,0x80,0xc0,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00],
    ),
    # Cell 10: CityOrbit Left-Flying Dive / Nose-Down (White #F Hull, Cyan #7 Cockpit)
    (
        15, [0x00,0x00,0x00,0x00,0x00,0x00,0x07,0x3f,0xff,0x7f,0x1f,0x03,0x00,0x00,0x00,0x00,
             0x00,0x0c,0x1c,0x3c,0x7c,0xfc,0xfe,0xfe,0xfe,0xfc,0xf0,0x00,0x00,0x00,0x00,0x00],
        7,  [0x00,0x00,0x00,0x00,0x00,0x00,0x07,0x0f,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,
             0x00,0x00,0x00,0x00,0x00,0x80,0xc0,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00],
    ),
]

STARTER_CO2_FLAMES = [
    # Cell 11: CityOrbit Flame A (Light Yellow #B, streaming RIGHT from left edge x=0!)
    (11, [0x00,0x00,0x00,0x00,0x00,0x00,0xe0,0xfc,0xf0,0x00,0x00,0x00,0x00,0x00,0x00,0x00,
          0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00]),
    # Cell 12: CityOrbit Flame B (Light Red/Orange #9, streaming RIGHT from left edge x=0!)
    (9,  [0x00,0x00,0x00,0x00,0x00,0x00,0xc0,0xf0,0xc0,0x00,0x00,0x00,0x00,0x00,0x00,0x00,
          0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00]),
]


def write_png(path: str, w: int, h: int, rgb: bytearray) -> None:
    def chunk(tag: bytes, data: bytes) -> bytes:
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)
    raw = bytearray()
    for y in range(h):
        raw.append(0)
        raw.extend(rgb[y * w * 3 : (y + 1) * w * 3])
    ihdr = struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(bytes(raw), 6)) + chunk(b"IEND", b""))


def read_png(path: str):
    data = open(path, "rb").read()
    assert data[:8] == b"\x89PNG\r\n\x1a\n", "Not a PNG file"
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
        if ct == 3:
            rows.append([plte[row[x]] for x in range(w)])
        elif ct == 6:
            rows.append([(0, 0, 0) if row[x * 4 + 3] < 128 else (row[x * 4], row[x * 4 + 1], row[x * 4 + 2]) for x in range(w)])
        else:
            rows.append([(row[x * bpp], row[x * bpp + 1], row[x * bpp + 2]) for x in range(w)])
    return w, h, rows


def nearest_tms(rgb) -> int:
    r, g, b = rgb
    if r < 24 and g < 24 and b < 24:
        return 0
    best_i = 15
    best_d = 10**9
    for idx in range(2, 16):
        pr, pg, pb = TMS_PAL[idx]
        d = (r - pr) ** 2 + (g - pg) ** 2 + (b - pb) ** 2
        if d < best_d:
            best_d = d
            best_i = idx
    return best_i


def blit_msx_16x16(rgb: bytearray, cell_idx: int, col: int, pat32: list) -> None:
    r, g, b = TMS_PAL[col]
    ox = cell_idx * CELL_SIZE
    for half in range(2):
        for y in range(CELL_SIZE):
            byte = pat32[half * 16 + y]
            for bit in range(8):
                if byte & (0x80 >> bit):
                    x = ox + half * 8 + bit
                    o = (y * SHEET_W + x) * 3
                    rgb[o] = r; rgb[o + 1] = g; rgb[o + 2] = b


def generate_starter_png() -> None:
    rgb = bytearray(SHEET_W * SHEET_H * 3)
    for i, (h_col, h_pat, t_col, t_pat) in enumerate(STARTER_POSES):
        blit_msx_16x16(rgb, i, h_col, h_pat)
        blit_msx_16x16(rgb, i, t_col, t_pat)
    for i, (f_col, f_pat) in enumerate(STARTER_FLAMES):
        blit_msx_16x16(rgb, 4 + i, f_col, f_pat)
    for i, (f_col, f_pat) in enumerate(STARTER_SIDE_FLAMES):
        blit_msx_16x16(rgb, 6 + i, f_col, f_pat)
    for i, (h_col, h_pat, t_col, t_pat) in enumerate(STARTER_CO2_POSES):
        blit_msx_16x16(rgb, CO2_POSE_CELLS[i], h_col, h_pat)
        blit_msx_16x16(rgb, CO2_POSE_CELLS[i], t_col, t_pat)
    for i, (f_col, f_pat) in enumerate(STARTER_CO2_FLAMES):
        blit_msx_16x16(rgb, CO2_FLAME_CELLS[i], f_col, f_pat)
    write_png(PNG_PATH, SHEET_W, SHEET_H, rgb)
    print(f"Generated starter editable spritesheet: {PNG_PATH} ({SHEET_W}x{SHEET_H})")


def upgrade_legacy_png(w: int, h: int, rows) -> None:
    """Extend an existing 96x16 or 128x16 user-edited PNG to 208x16, preserving existing cells verbatim!"""
    rgb = bytearray(SHEET_W * SHEET_H * 3)
    for y in range(SHEET_H):
        for x in range(w):
            r, g, b = rows[y][x]
            o = (y * SHEET_W + x) * 3
            rgb[o] = r; rgb[o + 1] = g; rgb[o + 2] = b
    if w < 128:
        c3_nonblack = any(
            nearest_tms(rows[y][SIDE_POSE_CELL * CELL_SIZE + x]) != 0
            for y in range(CELL_SIZE)
            for x in range(CELL_SIZE)
        )
        if not c3_nonblack:
            h_col, h_pat, t_col, t_pat = STARTER_POSES[SIDE_POSE_CELL]
            blit_msx_16x16(rgb, SIDE_POSE_CELL, h_col, h_pat)
            blit_msx_16x16(rgb, SIDE_POSE_CELL, t_col, t_pat)
        for i, (f_col, f_pat) in enumerate(STARTER_SIDE_FLAMES):
            blit_msx_16x16(rgb, SIDE_FLAME_CELLS[i], f_col, f_pat)
    if w < SHEET_W:
        for i, (h_col, h_pat, t_col, t_pat) in enumerate(STARTER_CO2_POSES):
            blit_msx_16x16(rgb, CO2_POSE_CELLS[i], h_col, h_pat)
            blit_msx_16x16(rgb, CO2_POSE_CELLS[i], t_col, t_pat)
        for i, (f_col, f_pat) in enumerate(STARTER_CO2_FLAMES):
            blit_msx_16x16(rgb, CO2_FLAME_CELLS[i], f_col, f_pat)
    write_png(PNG_PATH, SHEET_W, SHEET_H, rgb)
    print(f"Upgraded {PNG_PATH} from {w}x{h} -> {SHEET_W}x{SHEET_H} (preserved existing cells + appended CityOrbit cells 8..12!)")


def extract_layer_pat32(grid, target_col: int) -> list:
    out = []
    for half in range(2):
        for y in range(CELL_SIZE):
            b = 0
            for bit in range(8):
                if grid[y][half * 8 + bit] == target_col:
                    b |= (0x80 >> bit)
            out.append(b)
    return out


def extract_two_layer_cell(rows, ci: int):
    ox = ci * CELL_SIZE
    grid = [[nearest_tms(rows[y][ox + x]) for x in range(CELL_SIZE)] for y in range(CELL_SIZE)]
    counts = {}
    for y in range(CELL_SIZE):
        for x in range(CELL_SIZE):
            c = grid[y][x]
            if c:
                counts[c] = counts.get(c, 0) + 1
    sorted_cols = sorted(counts.keys(), key=lambda c: -counts[c])
    hull_col = sorted_cols[0] if sorted_cols else 15
    trim_col = sorted_cols[1] if len(sorted_cols) > 1 else 5
    if len(sorted_cols) > 2:
        print(f"WARNING: Cell {ci} has {len(sorted_cols)} non-black colors {sorted_cols}; keeping top 2 ({hull_col}, {trim_col})!")
    return hull_col, extract_layer_pat32(grid, hull_col), trim_col, extract_layer_pat32(grid, trim_col)


def extract_flame_cell(rows, cell_idx: int, fallback_col: int):
    ox = cell_idx * CELL_SIZE
    grid = [[nearest_tms(rows[y][ox + x]) for x in range(CELL_SIZE)] for y in range(CELL_SIZE)]
    counts = {}
    for y in range(CELL_SIZE):
        for x in range(CELL_SIZE):
            c = grid[y][x]
            if c:
                counts[c] = counts.get(c, 0) + 1
    f_col = max(counts, key=counts.get) if counts else fallback_col
    f_pat = [0] * 32
    for half in range(2):
        for y in range(CELL_SIZE):
            b = 0
            for bit in range(8):
                if grid[y][half * 8 + bit]:
                    b |= (0x80 >> bit)
            f_pat[half * 16 + y] = b
    return f_col, f_pat


def convert_png_to_asm() -> None:
    w, h, rows = read_png(PNG_PATH)
    if w in (96, 128) and h == SHEET_H:
        upgrade_legacy_png(w, h, rows)
        w, h, rows = read_png(PNG_PATH)
    assert w == SHEET_W and h == SHEET_H, f"Expected {SHEET_W}x{SHEET_H}, got {w}x{h}"

    pose_entries = [extract_two_layer_cell(rows, ci) for ci in POSE_CELLS]
    flame_entries = [extract_flame_cell(rows, ci, 9 if fi == 0 else 11) for fi, ci in enumerate(FLAME_CELLS)]
    side_pose = extract_two_layer_cell(rows, SIDE_POSE_CELL)
    side_flames = [extract_flame_cell(rows, ci, 9 if fi == 0 else 11) for fi, ci in enumerate(SIDE_FLAME_CELLS)]
    co2_poses = [extract_two_layer_cell(rows, ci) for ci in CO2_POSE_CELLS]
    co2_flames = [extract_flame_cell(rows, ci, 11 if fi == 0 else 9) for fi, ci in enumerate(CO2_FLAME_CELLS)]

    lines = [
        ";-----------------------------------------------",
        "; Auto-generated by tools/convert_spaceship.py from art/spaceship-sprites.png",
        ";   To edit the spaceship: edit art/spaceship-sprites.png (208x16)",
        ";     Cells 0..2 = forward poses, Cell 3 = side-view right, Cells 4..5 = fwd flames,",
        ";     Cells 6..7 = side flames, Cells 8..10 = cityorbit left poses, Cells 11..12 = cityorbit flames",
        ";   and run: python3 tools/convert_spaceship.py",
        ";-----------------------------------------------",
        f"SHIP_SPRITE_BYTES:      equ {SHIP_SPRITE_BYTES}     ; 8 x 16x16 forward patterns (3 poses x 2 layers + 2 flames)",
        f"SHIP_SIDE_BYTES:        equ {SHIP_SIDE_BYTES}     ; 4 x 16x16 side-view patterns (Hull + Trim + 2 side flames)",
        f"SHIP_COL_HULL_0:        equ {pose_entries[0][0]}",
        f"SHIP_COL_TRIM_0:        equ {pose_entries[0][2]}",
        f"SHIP_COL_HULL_1:        equ {pose_entries[1][0]}",
        f"SHIP_COL_TRIM_1:        equ {pose_entries[1][2]}",
        f"SHIP_COL_HULL_2:        equ {pose_entries[2][0]}",
        f"SHIP_COL_TRIM_2:        equ {pose_entries[2][2]}",
        f"SHIP_COL_FLAME_A:       equ {flame_entries[0][0]}",
        f"SHIP_COL_FLAME_B:       equ {flame_entries[1][0]}",
        f"SHIP_SIDE_COL_HULL:     equ {side_pose[0]}",
        f"SHIP_SIDE_COL_TRIM:     equ {side_pose[2]}",
        f"SHIP_SIDE_COL_FLAME_A:  equ {side_flames[0][0]}",
        f"SHIP_SIDE_COL_FLAME_B:  equ {side_flames[1][0]}",
        "",
        "; Per-pose color table: [trim_col, hull_col] x 3 forward poses (Level, Bank L, Bank R)",
        "ship_pose_colors:",
        f"    db {pose_entries[0][2]}, {pose_entries[0][0]}   ; Pose 0: Level",
        f"    db {pose_entries[1][2]}, {pose_entries[1][0]}   ; Pose 1: Bank Left",
        f"    db {pose_entries[2][2]}, {pose_entries[2][0]}   ; Pose 2: Bank Right",
        "",
        "; 8 x 16x16 Forward MSX1 Hardware Sprite Patterns (256 B):",
        "ship_sprite_pats:",
    ]
    pose_names = ["Level", "Bank Left", "Bank Right"]
    for i, (_, h_pat, _, t_pat) in enumerate(pose_entries):
        lines.append(f"    ; Pose {i} ({pose_names[i]}) — Hull")
        lines.append("    db " + ", ".join(f"#{b:02x}" for b in h_pat[:16]))
        lines.append("    db " + ", ".join(f"#{b:02x}" for b in h_pat[16:]))
        lines.append(f"    ; Pose {i} ({pose_names[i]}) — Cockpit/Trim")
        lines.append("    db " + ", ".join(f"#{b:02x}" for b in t_pat[:16]))
        lines.append("    db " + ", ".join(f"#{b:02x}" for b in t_pat[16:]))
    for fi, (_, f_pat) in enumerate(flame_entries):
        lines.append(f"    ; Forward Afterburner Flame {chr(65 + fi)}")
        lines.append("    db " + ", ".join(f"#{b:02x}" for b in f_pat[:16]))
        lines.append("    db " + ", ".join(f"#{b:02x}" for b in f_pat[16:]))

    lines.extend([
        "",
        "; 4 x 16x16 Side-View MSX1 Hardware Sprite Patterns (128 B, Scene 5 sun flyby -> pat 16, 20, 24, 28):",
        "ship_side_pats:",
        "    ; Side-View Hull (pat 16)",
        "    db " + ", ".join(f"#{b:02x}" for b in side_pose[1][:16]),
        "    db " + ", ".join(f"#{b:02x}" for b in side_pose[1][16:]),
        "    ; Side-View Cockpit/Trim (pat 20)",
        "    db " + ", ".join(f"#{b:02x}" for b in side_pose[3][:16]),
        "    db " + ", ".join(f"#{b:02x}" for b in side_pose[3][16:]),
        "    ; Side-View Afterburner Flame A (pat 24)",
        "    db " + ", ".join(f"#{b:02x}" for b in side_flames[0][1][:16]),
        "    db " + ", ".join(f"#{b:02x}" for b in side_flames[0][1][16:]),
        "    ; Side-View Afterburner Flame B (pat 28)",
        "    db " + ", ".join(f"#{b:02x}" for b in side_flames[1][1][:16]),
        "    db " + ", ".join(f"#{b:02x}" for b in side_flames[1][1][16:]),
        "",
    ])

    with open(OUT_ASM, "w") as f:
        f.write("\n".join(lines))
    print(f"Wrote {OUT_ASM} ({SHIP_SPRITE_BYTES} B fwd + {SHIP_SIDE_BYTES} B side) from {PNG_PATH}!")

    co2_lines = [
        ";-----------------------------------------------",
        "; Auto-generated by tools/convert_spaceship.py from art/spaceship-sprites.png (Cells 8..12)",
        ";   Pats 0..28 of co2_sprites (Left-Flying Starfighter: Level, Climb, Dive + Flames A/B)",
        ";-----------------------------------------------",
        f"CO2_SHIP_COL_HULL:      equ {co2_poses[0][0]}",
        f"CO2_SHIP_COL_TRIM:      equ {co2_poses[0][2]}",
        f"CO2_SHIP_COL_FLAME_A:   equ {co2_flames[0][0]}",
        f"CO2_SHIP_COL_FLAME_B:   equ {co2_flames[1][0]}",
        "",
    ]
    co2_pose_names = ["Level Cruise", "Slight Climb / Nose-Up", "Slight Dive / Nose-Down"]
    for i, (_, h_pat, _, t_pat) in enumerate(co2_poses):
        co2_lines.append(f"    ; Pat {i * 8}: {co2_pose_names[i]} Hull (Flying LEFT)")
        co2_lines.append("    db " + ", ".join(f"#{b:02x}" for b in h_pat[:16]))
        co2_lines.append("    db " + ", ".join(f"#{b:02x}" for b in h_pat[16:]))
        co2_lines.append(f"    ; Pat {i * 8 + 4}: {co2_pose_names[i]} Cockpit/Trim")
        co2_lines.append("    db " + ", ".join(f"#{b:02x}" for b in t_pat[:16]))
        co2_lines.append("    db " + ", ".join(f"#{b:02x}" for b in t_pat[16:]))
    for fi, (_, f_pat) in enumerate(co2_flames):
        co2_lines.append(f"    ; Pat {24 + fi * 4}: Horizontal Plasma Afterburner {chr(65 + fi)} (streaming RIGHT)")
        co2_lines.append("    db " + ", ".join(f"#{b:02x}" for b in f_pat[:16]))
        co2_lines.append("    db " + ", ".join(f"#{b:02x}" for b in f_pat[16:]))
    co2_lines.append("")

    with open(OUT_CO2_ASM, "w") as f:
        f.write("\n".join(co2_lines))
    print(f"Wrote {OUT_CO2_ASM} ({CO2_SHIP_BYTES} B cityorbit ship) from {PNG_PATH}!")


if __name__ == "__main__":
    if "--init-png" in sys.argv or not os.path.exists(PNG_PATH):
        generate_starter_png()
    convert_png_to_asm()
