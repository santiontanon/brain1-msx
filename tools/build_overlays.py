#!/usr/bin/env python3
"""Assemble & ZX0-compress all MSX1 RAM code overlays in asm/overlays/ -> build/*.zx0."""
import os
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools"))
from zx0_compress import zx0_compress

BUILD_DIR = os.path.join(ROOT, "build")
MDL_JAR = os.path.join(ROOT, "java", "mdl.jar")
RAM_CEILING = 0xF180  # DEMO_GLOBAL_RAM (overlays must strictly stay below #F180!)

# (overlay_name, asm_rel_path, load_addr, ram_limit)
OVERLAYS = [
    ("ovl-tracedletters", "asm/overlays/ovl-tracedletters.asm", 0xC100, RAM_CEILING),
    ("ovl-brain3d3",      "asm/overlays/ovl-brain3d3.asm",      0xD600, RAM_CEILING),
    ("ovl-brain1-steam",  "asm/overlays/ovl-brain1-steam.asm",  0xE800, RAM_CEILING),
    ("ovl-morph-a",       "asm/overlays/ovl-morph-a.asm",       0xC500, 0xD600),  # Keep brain3d3 @ #D600 intact!
    ("ovl-tunnel8-init",  "asm/overlays/ovl-tunnel8-init.asm",  0xC000, 0xCB00),  # Boot init inside empty pat/nt!
    ("ovl-tunnel8-dots",  "asm/overlays/ovl-tunnel8-dots.asm",  0xE800, RAM_CEILING),
    ("ovl-sun-init1",     "asm/overlays/ovl-sun-init1.asm",     0xC000, 0xDE00),  # Empty #C000..#DDFF before Stage 2!
    ("ovl-sun-init2",     "asm/overlays/ovl-sun-init2.asm",     0xEA00, 0xF000),  # limb_tbl @ #EA00 runs LAST into #EE00!
    ("ovl-plasma",        "asm/overlays/ovl-plasma.asm",        0xDC00, 0xE080),  # Coexists w/ vscroll @ #E080!
    ("ovl-vscroll",       "asm/overlays/ovl-vscroll.asm",       0xE080, 0xE380),  # Code + text (#E080..#E37F)!
    ("ovl-vscroll-font",  "asm/overlays/ovl-vscroll-font.asm",  0xE600, 0xF001),  # Shared 2,560 B font (#E600..#EFFF)!
    ("ovl-eclipse-init",  "asm/overlays/ovl-eclipse-init.asm",  0xC000, 0xD8C0),  # Stage 1 before #C000..#D8BF!
    ("ovl-eclipse-run",   "asm/overlays/ovl-eclipse-run.asm",   0xE780, RAM_CEILING),  # Stage 2 + 60 FPS runtime!
    ("ovl-parallax3",     "asm/overlays/ovl-parallax3.asm",     0xD000, RAM_CEILING),  # RAM vars #C000..#CF9F!
    ("ovl-cityorbit2",    "asm/overlays/ovl-cityorbit2.asm",    0xD300, RAM_CEILING),  # RAM vars #C000..#D2C9!
    ("ovl-rotozoom2",     "asm/overlays/ovl-rotozoom2.asm",     0xEB10, RAM_CEILING),  # RAM vars #C000..#EB04!
    ("ovl-megabrain2-init","asm/overlays/ovl-megabrain2-init.asm", 0xE800, RAM_CEILING),  # Stage 1 boot init!
    ("ovl-megabrain2",    "asm/overlays/ovl-megabrain2.asm",    0xE800, RAM_CEILING),  # Stage 2 runtime!
    ("ovl-tvoff",         "asm/overlays/ovl-tvoff.asm",         0xC000, RAM_CEILING),  # CRT TV-off finale!
]


def main() -> None:
    os.makedirs(BUILD_DIR, exist_ok=True)
    tot_raw = 0
    tot_zx0 = 0
    for name, rel_src, base_addr, limit_addr in OVERLAYS:
        src = os.path.join(ROOT, rel_src)
        raw_path = os.path.join(BUILD_DIR, f"{name}.bin")
        zx0_path = os.path.join(BUILD_DIR, f"{name}.zx0")
        res = subprocess.run(
            ["java", "-jar", MDL_JAR, "-dialect", "glass", src, "-bin", raw_path],
            capture_output=True,
            text=True,
            cwd=ROOT,
        )
        if res.returncode != 0:
            sys.stderr.write(f"ERROR assembling {rel_src}:\n{res.stdout}\n{res.stderr}\n")
            sys.exit(res.returncode)
        raw = open(raw_path, "rb").read()
        end_addr = base_addr + len(raw)
        if end_addr > limit_addr:
            sys.stderr.write(
                f"ERROR: {name} overflows RAM limit! #{base_addr:04X}..#{end_addr:04X} > #{limit_addr:04X}\n"
            )
            sys.exit(1)
        comp = zx0_compress(raw)
        with open(zx0_path, "wb") as f:
            f.write(comp)
        tot_raw += len(raw)
        tot_zx0 += len(comp)
        print(
            f"  {name:<20} #{base_addr:04X}..#{end_addr:04X} "
            f"raw={len(raw):5,d} B -> zx0={len(comp):5,d} B (save {len(raw)-len(comp):5,d} B, "
            f"RAM headroom {limit_addr - end_addr:5,d} B)"
        )
    print(f"  TOTAL OVERLAYS       raw={tot_raw:5,d} B -> zx0={tot_zx0:5,d} B (save {tot_raw - tot_zx0:5,d} B)")


if __name__ == "__main__":
    main()
