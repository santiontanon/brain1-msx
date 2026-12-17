#!/usr/bin/env python3
"""
Read-Only Asset Converter & ZX0 Packer for demo-megabrain.rom
  Reads (STRICTLY READ-ONLY):
    - art/megabrain-msx.png    (256x192 MSX1 Screen 2 artwork)
    - art/megabrain-mask.png   (#00FF00 green = drifting storm-cloud sky)
    - art/megabrain-cables.png (#00FF00 green = 8 cable spark paths, #FFFF00 yellow = blinking lights)
  Writes:
    - asm/data/megabrain-data.asm
  Pure Python standard library + java/zx0.
"""
import os, sys, struct, zlib
from collections import deque
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from zx0_compress import zx0_compress

ROOT = "/Users/santi/Dropbox/Brain/AI-coded/msx-demo"
ART = os.path.join(ROOT, "art")
OUT_ASM = os.path.join(ROOT, "asm", "data", "megabrain-data.asm")
EXCLUDED_LIGHT_PATS = {392, 407, 454, 474}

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


def trace_cable_path(comp_pts):
    """Order an 8-connected pixel curve from bottom-most endpoint to top-most endpoint & subsample cleanly."""
    pset = set(comp_pts)
    # Build adjacency graph (prefer 4-neighbors, allow 8-neighbors):
    adj = {}
    for p in comp_pts:
        x, y = p
        nbs = []
        for dy in (-1, 0, 1):
            for dx in (-1, 0, 1):
                if dx == 0 and dy == 0: continue
                np = (x + dx, y + dy)
                if np in pset: nbs.append(np)
        adj[p] = nbs

    # Pick start endpoint: lowest-degree pixel near maximum Y (bottom socket -> brain socket!)
    # For arched horizontal-ish cable (Cable 6), start at rightmost/bottommost end.
    deg1 = [p for p in comp_pts if len(adj[p]) == 1]
    if deg1:
        start = max(deg1, key=lambda p: (p[1], p[0]))
    else:
        start = max(comp_pts, key=lambda p: (p[1], p[0]))

    # BFS to find farthest pixel from start (true other endpoint), then reconstruct shortest path!
    q = deque([start]); parent = {start: None}; far = start
    while q:
        u = q.popleft(); far = u
        for v in adj[u]:
            if v not in parent:
                parent[v] = u; q.append(v)

    path = []
    cur = far
    while cur is not None:
        path.append(cur); cur = parent[cur]
    path.reverse()  # start (bottom) -> far (top)

    # Subsample to smooth 2-px steps (preserving exact start & end):
    sampled = [path[0]]
    for p in path[1:-1]:
        lx, ly = sampled[-1]
        if (p[0] - lx)**2 + (p[1] - ly)**2 >= 3:
            sampled.append(p)
    if sampled[-1] != path[-1]:
        sampled.append(path[-1])
    return sampled


def main():
    w, h, base = read_png_rgb(os.path.join(ART, "megabrain-msx.png"))
    _, _, mimg = read_png_rgb(os.path.join(ART, "megabrain-mask.png"))
    _, _, cimg = read_png_rgb(os.path.join(ART, "megabrain-cables.png"))
    cw, ch, cld_img = read_png_rgb(os.path.join(ART, "megabrain-clouds.png"))
    assert w == 256 and h == 192 and cw == 256 and ch == 104

    idx = [[PAL_MAP[base[y][x]] for x in range(w)] for y in range(h)]
    sky_mask = [[(mimg[y][x][1] > 200 and mimg[y][x][0] < 80 and mimg[y][x][2] < 80) for x in range(w)] for y in range(h)]

    # Encode seamless loopable clouds from art/megabrain-clouds.png (13 tile rows x 256 B = 3,328 B row-major!):
    #   Page r (0..12) = screen tile row ty = r + 1 (y = 8..111): scanline py (0..7), col tx (0..31) at r*256 + py*32 + tx!
    cloud_raw = bytearray(3328)
    for r in range(13):
        for py in range(8):
            ry = r * 8 + py
            y = 8 + ry
            fg_idx = 4 if y < 96 else 5
            for tx in range(32):
                b = 0
                for bx in range(8):
                    if PAL_MAP[cld_img[ry][tx*8 + bx]] == fg_idx:
                        b |= (0x80 >> bx)
                cloud_raw[r * 256 + py * 32 + tx] = b

    # 1. Encode 1-to-1 Screen 2 PG (6,144 B) + CT (6,144 B) with normalized cloud-band slivers!
    #    Rows 1..11 (y=8..95): sky slivers normalized to CT=#41 (#4 Dark Blue FG on #1 Black BG)
    #    Rows 12..13 (y=96..111): horizon slivers normalized to CT=#54 (#5 Light Blue FG on #4 Dark Blue BG)
    pg = bytearray(6144)
    ct = bytearray(6144)

    # Track per-scanline sky spans & exact 8-bit boundary masks for y = 8..111 (104 rows):
    # Each row has: L_cnt (0..32 full/partial left sky bytes), L_mask, L_bg, R_start (0..32), R_mask, R_bg
    # Wait: even simpler & 100% general (handles ANY mask shape including bumps/curves!):
    # Check how many sky tiles exist in Rows 1..13!
    sliver_mask = [[0]*32 for _ in range(112)]   # 8-bit sky mask per (y, tx) where scrolling is clash-free!
    sliver_sbg  = [[0]*32 for _ in range(112)]   # static non-sky FG bits for partial boundary slivers!

    for ty in range(24):
        third = ty >> 3
        row_in_th = ty & 7
        for tx in range(32):
            tid = row_in_th * 32 + tx
            v_off = third * 2048 + tid * 8
            for py in range(8):
                y = ty * 8 + py
                pxs = idx[y][tx*8 : tx*8 + 8]
                msks = sky_mask[y][tx*8 : tx*8 + 8] if y < 112 else [False]*8
                mbyte = 0
                for bx in range(8):
                    if msks[bx]: mbyte |= (0x80 >> bx)

                if 8 <= y <= 95 and mbyte != 0:
                    # Check if non-sky pixels in this sliver are compatible with CT=#41 ({1, 4} only):
                    non_sky = {pxs[bx] for bx in range(8) if not msks[bx]}
                    if non_sky <= {1, 4}:
                        # 100% clash-free sky/boundary sliver! Normalize CT=#41 and clear sky pixels in PG
                        # (seamless clouds come from mb_clouds_comp -> saves ~1 KB in mb_pg_comp!):
                        sb = 0
                        for bx in range(8):
                            bit = 0x80 >> bx
                            if pxs[bx] == 4 and not msks[bx]:
                                sb |= bit
                        pg[v_off + py] = sb
                        ct[v_off + py] = 0x41
                        sliver_mask[y][tx] = mbyte
                        sliver_sbg[y][tx] = sb
                        continue
                elif 96 <= y <= 111 and mbyte != 0:
                    # Horizon haze band: check if non-sky pixels are compatible with CT=#54 ({4, 5} only):
                    non_sky = {pxs[bx] for bx in range(8) if not msks[bx]}
                    if non_sky <= {4, 5}:
                        sb = 0
                        for bx in range(8):
                            bit = 0x80 >> bx
                            if pxs[bx] == 5 and not msks[bx]:
                                sb |= bit
                        pg[v_off + py] = sb
                        ct[v_off + py] = 0x54
                        sliver_mask[y][tx] = mbyte
                        sliver_sbg[y][tx] = sb
                        continue

                # Standard static Screen 2 sliver (<= 2 unique colors):
                ucols = sorted(set(pxs))
                if len(ucols) == 1:
                    fg = ucols[0]; bg = 1
                    pb = 0xFF if fg != bg else 0x00
                else:
                    # Put larger color index as FG for consistent compression:
                    bg, fg = ucols[0], ucols[1]
                    pb = 0
                    for bx in range(8):
                        if pxs[bx] == fg: pb |= (0x80 >> bx)
                pg[v_off + py] = pb
                ct[v_off + py] = (fg << 4) | bg
                if y < 112:
                    sliver_sbg[y][tx] = pb

    # Verify per-row span structure (L_end, R_start) for y = 8..111:
    # For each row y, find contiguous left sky tiles (0..L_end-1) and right sky tiles (R_start..31)!
    # Check if any interior sky sliver exists between L_end and R_start:
    interior_cnt = 0
    row_spans = []  # (l_full, l_edge_tx, l_mask, l_sbg, r_start, r_edge_mask, r_edge_sbg)
    # Actually, let's check per TILE ROW (ty = 1..13) which columns tx have ANY sky sliver!
    row_meta = []   # Per tile row ty (1..13): store 1 byte mask-kind per tx? Wait: 13*32 = 416 B!
    # Wait — how many bytes for EXACT per-scanline (L_cnt, R_start) + exact partial-tile masks?
    # Let's check exact counts first!
    partial_slivers = 0; full_slivers = 0
    for y in range(8, 112):
        nz = [tx for tx in range(32) if sliver_mask[y][tx] != 0]
        for tx in nz:
            if sliver_mask[y][tx] == 0xFF: full_slivers += 1
            else: partial_slivers += 1
        # Check gaps:
        segs = []
        in_seg = False
        for tx in range(32):
            if sliver_mask[y][tx] != 0 and not in_seg:
                s0 = tx; in_seg = True
            elif sliver_mask[y][tx] == 0 and in_seg:
                segs.append((s0, tx - 1)); in_seg = False
        if in_seg: segs.append((s0, 31))
        if len(segs) > 2: interior_cnt += 1

    print(f"Cloud slivers (y=8..111): full={full_slivers}, partial_edge={partial_slivers}, rows_with_>2_segs={interior_cnt}")

    # Build per-tile-row (ty = 1..13) compact exact mask table for fast Z80 upload!
    # For each tile (ty, tx) in Rows 1..13 (13 x 32 = 416 tiles):
    #   - If all 8 slivers have mask == 0x00 -> STATIC (skip tile completely in VRAM upload!)
    #   - If all 8 slivers have mask == 0xFF -> PURE SKY (blast 8 cloud bytes directly to VRAM!)
    #   - Otherwise -> EDGE TILE (apply exact 8-byte mask + 8-byte static_bg per scanline!)
    tile_kind = []     # 13 * 32 = 416 B: 0=static, 1=pure_sky, 2..N=edge_index
    edge_masks = bytearray()
    edge_sbgs = bytearray()
    pure_tiles = 0; edge_tiles = 0; static_tiles = 0
    for ty in range(1, 14):
        for tx in range(32):
            ms = [sliver_mask[ty*8 + py][tx] for py in range(8)]
            if all(m == 0 for m in ms):
                tile_kind.append(0); static_tiles += 1
            elif all(m == 0xFF for m in ms):
                tile_kind.append(1); pure_tiles += 1
            else:
                edge_idx = 2 + edge_tiles
                assert edge_idx < 256, f"Too many edge tiles: {edge_tiles}"
                tile_kind.append(edge_idx)
                edge_masks.extend(ms)
                edge_sbgs.extend([sliver_sbg[ty*8 + py][tx] for py in range(8)])
                edge_tiles += 1
    print(f"Cloud tile map (Rows 1..13 = 416 tiles): pure_sky={pure_tiles}, edge={edge_tiles}, static_brain={static_tiles}")

    # 2. Extract 8 green cable paths & 16 yellow blinking lights from megabrain-cables.png!
    c_green = [(x, y) for y in range(h) for x in range(w) if cimg[y][x][1] > 200 and cimg[y][x][0] < 80 and cimg[y][x][2] < 80]
    c_yel   = [(x, y) for y in range(h) for x in range(w) if cimg[y][x][0] > 200 and cimg[y][x][1] > 200 and cimg[y][x][2] < 80]

    def get_comps(pts):
        pset = set(pts); vis = set(); comps = []
        for p in pts:
            if p in vis: continue
            q = deque([p]); vis.add(p); comp = []
            while q:
                x, y = q.popleft(); comp.append((x, y))
                for dy in (-1, 0, 1):
                    for dx in (-1, 0, 1):
                        np = (x + dx, y + dy)
                        if np in pset and np not in vis:
                            vis.add(np); q.append(np)
            comps.append(comp)
        return comps

    gcomps = sorted(get_comps(c_green), key=lambda c: (min(x for x, y in c), min(y for x, y in c)))
    ycomps = sorted(get_comps(c_yel), key=lambda c: (min(y for x, y in c), min(x for x, y in c)))

    cable_paths = [trace_cable_path(c) for c in gcomps]
    print(f"Traced {len(cable_paths)} cables: lengths = {[len(p) for p in cable_paths]} (total pts={sum(len(p) for p in cable_paths)})")

    # Prepare 16 blinking lights:
    # For each yellow marker (lx, ly), find its 8x1 VRAM address (pg_addr, ct_addr) and build crisp ON/OFF bytes!
    # Antenna tips (y < 120): crimson #8 <-> bright #F white warning beacon (2x2 glow across ly, ly+1!)
    # Pyramid/city windows (y >= 120): warm gold #B / cyan #7 / white #F <-> dark #1/#4!
    lights_data = []
    for li, comp in enumerate(ycomps):
        lx = round(sum(x for x, y in comp) / len(comp))
        ly = round(sum(y for x, y in comp) / len(comp))
        tx = lx >> 3; bx = lx & 7
        ty = ly >> 3; py = ly & 7
        pat_id = ty * 32 + tx
        if pat_id in EXCLUDED_LIGHT_PATS:
            continue
        third = ty >> 3; tid = (ty & 7) * 32 + tx
        pg_addr = third * 0x800 + tid * 8 + py
        ct_addr = 0x2000 + pg_addr
        orig_pg = pg[pg_addr]
        orig_ct = ct[pg_addr]
        # Make a crisp 2-px wide dot at bx (clamped inside tile):
        bx0 = min(bx, 6)
        dot_mask = (0xC0 >> bx0) & 0xFF
        is_ant = (ly < 120)
        if is_ant:
            # Antenna beacon: bright red #8 / white #F on dark #1/#4 BG!
            bg_n = orig_ct & 0x0F
            if bg_n not in (1, 4): bg_n = 1
            pg_on = orig_pg | dot_mask
            pg_off = orig_pg & (~dot_mask & 0xFF)
            ct_on = 0x80 | bg_n    # blazing red beacon!
            ct_hi = 0xF0 | bg_n    # blinding white peak flash!
            ct_off = orig_ct
        else:
            # Structure window: warm gold #B or cyan #7 or bright white #F on dark #1/#4!
            bg_n = orig_ct & 0x0F
            if bg_n not in (1, 4): bg_n = 1
            on_col = (0xB0, 0x70, 0xA0, 0xF0)[li & 3]
            pg_on = orig_pg | dot_mask
            pg_off = orig_pg & (~dot_mask & 0xFF)
            ct_on = on_col | bg_n
            ct_hi = 0xF0 | bg_n
            ct_off = orig_ct
        lights_data.append((pg_addr, ct_addr, pg_on, pg_off, ct_on, ct_hi, ct_off, 1 if is_ant else 0))

    # 3. Compress Screen 2 PG (6,144 B) & CT (6,144 B) separately so boot unpacks both in one 6 KB scratch buffer!
    comp_pg = zx0_compress(bytes(pg))
    comp_ct = zx0_compress(bytes(ct))

    raw_mask_blob = bytes(tile_kind) + bytes(edge_masks) + bytes(edge_sbgs)
    comp_mask = zx0_compress(raw_mask_blob)

    comp_clouds = zx0_compress(bytes(cloud_raw))

    print(f"PG     ZX0: 6,144 B -> {len(comp_pg):,} B ({100.0*len(comp_pg)/6144:.1f}%)")
    print(f"CT     ZX0: 6,144 B -> {len(comp_ct):,} B ({100.0*len(comp_ct)/6144:.1f}%)")
    print(f"Clouds ZX0: 3,328 B -> {len(comp_clouds):,} B ({100.0*len(comp_clouds)/3328:.1f}%)")
    print(f"Mask   ZX0: {len(raw_mask_blob):,} B -> {len(comp_mask):,} B ({100.0*len(comp_mask)/len(raw_mask_blob):.1f}%)")

    def emit_bytes(label, blob):
        out = [f"{label}:"]
        for off in range(0, len(blob), 16):
            chunk = blob[off:off+16]
            out.append("    db " + ",".join(f"#{b:02x}" for b in chunk))
        return out

    lines = [
        ";-----------------------------------------------",
        "; Auto-generated by tools/convert_megabrain.py (READ-ONLY on art/megabrain-*.png)",
        ";-----------------------------------------------",
        f"MB_PG_COMP_LEN:     equ {len(comp_pg)}",
        f"MB_CT_COMP_LEN:     equ {len(comp_ct)}",
        f"MB_CLOUDS_COMP_LEN: equ {len(comp_clouds)}",
        f"MB_MASK_RAW_LEN:    equ {len(raw_mask_blob)}",
        f"MB_MASK_COMP_LEN:   equ {len(comp_mask)}",
        f"MB_EDGE_CNT:        equ {edge_tiles}",
        f"MB_CABLE_CNT:       equ {len(cable_paths)}",
        f"MB_LIGHT_CNT:       equ {len(lights_data)}",
        "",
    ]

    # Emit cable path pointer table & (x, y) arrays:
    lines.append("mb_cable_ptrs:")
    for ci in range(len(cable_paths)):
        lines.append(f"    dw mb_cable_{ci}")
    lines.append("mb_cable_lens:")
    lines.append("    db " + ",".join(str(len(p)) for p in cable_paths))
    lines.append("")
    for ci, pts in enumerate(cable_paths):
        lines.append(f"mb_cable_{ci}: ; {len(pts)} pts ({pts[0]} -> {pts[-1]})")
        flat = []
        for x, y in pts: flat.extend((x, y))
        for off in range(0, len(flat), 16):
            lines.append("    db " + ",".join(str(v) for v in flat[off:off+16]))
    lines.append("")

    lines.append("mb_lights_tab: ; 8 bytes/entry: pg_addr(2), pg_on, pg_off, ct_on, ct_hi, ct_off, flags(bit0=antenna)")
    for pg_a, ct_a, p_on, p_off, c_on, c_hi, c_off, is_ant in lights_data:
        lines.append(f"    dw #{pg_a:04x}")
        lines.append(f"    db #{p_on:02x}, #{p_off:02x}, #{c_on:02x}, #{c_hi:02x}, #{c_off:02x}, {is_ant}")
    lines.append("")

    lines.extend(emit_bytes("mb_mask_comp", comp_mask))
    lines.append("")
    lines.extend(emit_bytes("mb_clouds_comp", comp_clouds))
    lines.append("")
    lines.extend(emit_bytes("mb_pg_comp", comp_pg))
    lines.append("")
    lines.extend(emit_bytes("mb_ct_comp", comp_ct))
    lines.append("mb_data_end:")

    with open(OUT_ASM, "w") as f:
        f.write("\n".join(lines) + "\n")
    tot_data = len(comp_pg) + len(comp_ct) + len(comp_clouds) + len(comp_mask) + sum(len(p)*2 for p in cable_paths) + len(cable_paths)*3 + len(lights_data)*8
    print(f"Wrote {OUT_ASM} | Total ROM data = {tot_data:,} B!")


if __name__ == "__main__":
    main()
