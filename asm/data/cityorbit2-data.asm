;-----------------------------------------------
; Data Tables for True 3D 1x1-Pixel Pure-Outline Orbiting Megacity (demo-cityorbit2)
;   - 100% Universal Standard MSX1 Screen 2 (R0=#02, R3=#FF, R4=#03 — TMS9918A + T6950 + V9938 safe!)
;   - TRUE 3D 4-Corner Polyhedron Projection (pixel-perfect 3D slanted roofs, slabs, ziggurats, pyramids!)
;   - TRUE 1x1-Pixel Hardware Sprite Windows on Foreground Skyscrapers (0 tile windows -> 140 dyn slots!)
;-----------------------------------------------

CO2_NUM_BLDGS:          equ 13
; True 3D Polyhedron Megacity Layout (8 B per building: R, phi, hw, hd, h_top, sph, shape, win_spec):
;   13 sleek, slender skyscrapers (~25-50% thinner than before!) with ONLY ONE expensive 4-corner
;   3D slanted wedge (Tower 1) + pyramids, stepped Art-Deco ziggurats, thin blades & needles!
;   shape 0 = True 3D Rectangular Slab/Blade/Needle (hw != hd rotates wide face-on / thin edge-on!)
;   shape 1 = True 3D 4-Corner Slanted Wedge Roof (high ridge V0-V1, low eave V2-V3 = h_top - 20!)
;   shape 2 = True 3D Stepped Art-Deco Ziggurat (wide 3D base + inset 3D setback crown + 1-px spire!)
;   shape 3 = True 3D Square Pyramid Peak (exact 3D breathing width + 2 crisp 8.8 DDA slopes!)
;   win_spec: 0 = no window, else (face<<6) | h_win (1..63 in 3D world height!):
;     face 0 (#00) = -Z face (Gold 3x2), face 1 (#40) = +Z face (Cyan 2x2),
;     face 2 (#80) = +X face (Cyan 2x2), face 3 (#C0) = -X face (Gold 3x2)
co2_buildings:
    db    0,   0, 10, 10, 78, 13, 2, #00 + 48  ;  0: Central Citadel 3D Ziggurat + spire (-Z Gold)
    db   34, 152,  9,  8, 68,  0, 1, #80 + 30  ;  1: ONLY 3D 4-Corner Slanted Wedge Tower (+X Cyan)
    db   32, 220,  4,  4, 64,  9, 0, #00       ;  2: Razor-Thin 3D Needle Skyscraper + spire
    db   38,  90,  8,  8, 62,  9, 3, #c0 + 30  ;  3: Sleek 3D Gothic Pyramid + spire (-X Gold)
    db   36,  28, 10,  6, 64,  9, 2, #40 + 36  ;  4: Inner East 3D Art-Deco Stepped Tower + spire (+Z Cyan)
    db   52, 136,  9,  6, 46,  0, 0, #00 + 24  ;  5: Sleek Mid-Rise Slab (-Z Gold)
    db   54,   6,  7,  5, 54,  0, 0, #80 + 28  ;  6: Outer East Rectangular Blade (+X Cyan)
    db   48, 168,  4,  7, 56,  8, 0, #00       ;  7: Thin Rotating Blade Tower + spire
    db   50,  72,  7,  7, 52,  0, 3, #40 + 22  ;  8: Outer South 3D Pyramid Tower (+Z Cyan)
    db   56, 104,  8,  5, 38,  0, 0, #c0 + 18  ;  9: Low Harbor Slab (-X Gold)
    db   46, 200,  6,  5, 48,  0, 0, #00 + 24  ; 10: SW Sleek Mid Tower (-Z Gold)
    db   54, 236,  5,  4, 44,  0, 0, #40 + 20  ; 11: NW Slim Spireless Tower (+Z Cyan)
    db   46,  40,  6,  6, 40,  0, 0, #c0 + 18  ; 12: NE Outer Mid Tower (-X Gold)

;-----------------------------------------------
; City Row (ty = 4..15) -> Band Static Base Tile ID & Band State Pointer:
;   37 Static Tiles/Band (31 + 6 interior 1-px vertical slits #BF,#DF,#EF,#F7,#FB,#FD)!
;   Top Third (rows 4..7):  T0 = 8 (37+2x12), T1 = 69 (37+2x16), T2 = 138 (37+2x40)
;   Mid Third (rows 8..15): M0 = 8 (37+2x16), M1 = 77 (37+2x16), M2 = 146 (37+2x14), Row 15 Horizon = 7!
co2_row_band_base:
    db   8,  69, 138, 138
    db   8,   8,  77,  77, 146, 146, 146,   7

; Stack-Push Full-Sky Prefill Table (row_count, sky_tid) from row 15 down to row 4 (0 = end):
co2_sky_prefill_tbl:
    db   1,   7
    db   3, 146
    db   2,  77
    db   2,   8
    db   2, 138
    db   1,  69
    db   1,   8
    db   0

; Direct low-byte pointer into co2_band_state (#C6A4 + band*4) for rows ty=4..15!
co2_row_band_idx:
    db  (co2_band_state +  0) & #ff, (co2_band_state +  4) & #ff, (co2_band_state +  8) & #ff, (co2_band_state +  8) & #ff
    db  (co2_band_state + 12) & #ff, (co2_band_state + 12) & #ff, (co2_band_state + 16) & #ff, (co2_band_state + 16) & #ff
    db  (co2_band_state + 20) & #ff, (co2_band_state + 20) & #ff, (co2_band_state + 20) & #ff, (co2_band_state + 24) & #ff

; Per-Band DOUBLE-BUFFERED Dynamic Pool Descriptor (7 bands: T0, T1, T2, M0, M1, M2, ISL):
;   28-byte init templates copied directly into co2_band_state via 1 LDIR per frame: (rem, next_tid, ram_ptr)!
co2_band_init0:
    db  12,  45
    dw co2_dyn_t0
    db  16, 106
    dw co2_dyn_t1
    db  40, 175
    dw co2_dyn_t2
    db  16,  45
    dw co2_dyn_m0
    db  16, 114
    dw co2_dyn_m1
    db  14, 183
    dw co2_dyn_m2
    db  10, 229
    dw co2_dyn_isl
co2_band_init1:
    db  12,  57
    dw co2_dyn_t0
    db  16, 122
    dw co2_dyn_t1
    db  40, 215
    dw co2_dyn_t2
    db  16,  61
    dw co2_dyn_m0
    db  16, 130
    dw co2_dyn_m1
    db  14, 197
    dw co2_dyn_m2
    db  10, 239
    dw co2_dyn_isl
co2_band_dyn_max:
    db  12,  16,  40,  16,  16,  14,  10
co2_band_dyn_ram:
    dw co2_dyn_t0, co2_dyn_t1, co2_dyn_t2, co2_dyn_m0, co2_dyn_m1, co2_dyn_m2, co2_dyn_isl
co2_band_dyn_vram0:
    dw #0000 + 45*8, #0000 + 106*8, #0000 + 175*8
    dw #0800 + 45*8, #0800 + 114*8, #0800 + 183*8, #0800 + 229*8
co2_band_dyn_vram1:
    dw #0000 + 57*8, #0000 + 122*8, #0000 + 215*8
    dw #0800 + 61*8, #0800 + 130*8, #0800 + 197*8, #0800 + 239*8

; Water Reflection Row (wri = 0..7 for ty = 16..23) -> Pre-shifted wbase = band << 5 (0,32,64,96,128)!
co2_water_row_band:
    db 128, 96, 64, 64, 32, 32, 0, 0

;-----------------------------------------------
; Screen 2 Per-Scanline Sunset Sky & Ocean Gradient Color Tables (8 bytes = py 0..7, FG=#1 Black!):
co2_grad_t0:                        ; Top Row 4: Night Black -> Deep Twilight Blue
    db #11, #11, #14, #11, #14, #14, #14, #15
co2_grad_t1:                        ; Top Row 5: Dark Blue -> Electric Blue -> Magenta
    db #14, #15, #14, #15, #15, #1d, #15, #1d
co2_grad_t2:                        ; Top Rows 6..7: Rich Synthwave Magenta
    db #1d, #1d, #1d, #1d, #1d, #1d, #1d, #1d

co2_grad_m0:                        ; Mid Rows 8..9: Crimson-Coral Sunset Blend (#6 / #9)
    db #16, #19, #16, #19, #16, #19, #16, #19
co2_grad_m1:                        ; Mid Rows 10..11: Warm Tangerine Blend (#9 / #A)
    db #19, #1a, #19, #1a, #19, #1a, #19, #1a
co2_grad_m2:                        ; Mid Rows 12..14: Golden Sunset Blend (#A / #B)
    db #1a, #1b, #1a, #1b, #1a, #1b, #1a, #1b
co2_grad_horiz:                     ; Mid Row 15: Blazing Gold -> White Sunset Horizon behind Island!
    db #1b, #1b, #1b, #1f, #1b, #1f, #1f, #1b

; Ocean Reflection Per-Scanline Color Tables (Bot Third Bands 0..4 — NO cyan/white! Strictly #5/#4/#D/#1!):
;   Each band has 2 color tables:
;     co2_grad_w0..4  : Reflected silhouette (FG = #4 Dark Blue / #1 Black) on cool ocean (BG = #D/#5/#4)
;     co2_glint_w0..4 : Subtle animated open-ocean wave highlights (FG = #5/#D) on EXACT SAME ocean BG!
co2_grad_w0:                        ; Water Band 0 (Rows 22..23): Deep Ocean (#4), 25% Black fade-out
    db #14, #14, #14, #14, #14, #14, #14, #14
co2_grad_w1:                        ; Water Band 1 (Rows 20..21): Deep Ocean (#4), 37.5% glassy checker
    db #14, #14, #14, #14, #14, #14, #14, #14
co2_grad_w2:                        ; Water Band 2 (Rows 18..19): Mid Ocean (#4/#5), 50% glassy checker
    db #14, #14, #45, #14, #14, #14, #45, #14
co2_grad_w3:                        ; Water Band 3 (Row 17): Upper Ocean (#5/#4), smooth #4 -> 50% indigo
    db #45, #14, #45, #14, #45, #14, #14, #14
co2_grad_w4:                        ; Water Band 4 (Row 16): Cool Twilight Waterline (#D/#5), Solid Dark Blue!
    db #4d, #4d, #45, #4d, #45, #45, #45, #45

; Open-Ocean Wave Shimmer Highlight Color Tables (EXACT SAME BG per scanline as co2_grad_w0..4!):
co2_glint_w0:                       ; Band 0: subtle #5 Light Blue glints on #4 Dark Blue
    db #54, #54, #54, #54, #54, #54, #54, #54
co2_glint_w1:                       ; Band 1: subtle #5 Light Blue / #D Magenta glints on #4 Dark Blue
    db #54, #54, #d4, #54, #54, #54, #54, #54
co2_glint_w2:                       ; Band 2: #5 on #4, #D on #5
    db #54, #54, #d5, #54, #54, #54, #d5, #54
co2_glint_w3:                       ; Band 3: #D on #5, #5 on #4
    db #d5, #54, #d5, #54, #d5, #54, #54, #54
co2_glint_w4:                       ; Band 4: #5 on #D, #D on #5
    db #5d, #5d, #d5, #5d, #d5, #d5, #d5, #d5

co2_water_grad_ptrs:
    dw co2_grad_w0, co2_glint_w0
    dw co2_grad_w1, co2_glint_w1
    dw co2_grad_w2, co2_glint_w2
    dw co2_grad_w3, co2_glint_w3
    dw co2_grad_w4, co2_glint_w4

; 1-Pixel Smooth Sloped Rocky Island Capes (py=4..7 for sub-pixel offset 0..7 -> ZERO 8-px cape jump!):
co2_isl_lcapes:                     ; Left cape main tile at tx_L (sub = 0..7, 4 bytes each = py 4..7):
    db #ff, #ff, #ff, #ff           ; sub=0 (tip spills 3 px into tx_L-1)
    db #7f, #ff, #ff, #ff           ; sub=1 (tip spills 2 px into tx_L-1)
    db #3f, #7f, #ff, #ff           ; sub=2 (tip spills 1 px into tx_L-1)
    db #1f, #3f, #7f, #ff           ; sub=3
    db #0f, #1f, #3f, #7f           ; sub=4
    db #07, #0f, #1f, #3f           ; sub=5
    db #03, #07, #0f, #1f           ; sub=6
    db #01, #03, #07, #0f           ; sub=7
co2_isl_ltips:                      ; Left cape spill tip at tx_L - 1 (only for sub = 0, 1, 2; py 4..7):
    db #00, #01, #03, #07           ; sub=0
    db #00, #00, #01, #03           ; sub=1
    db #00, #00, #00, #01           ; sub=2
co2_isl_rcapes:                     ; Right cape main tile at tx_R (sub = 0..7, 4 bytes each = py 4..7):
    db #80, #c0, #e0, #f0           ; sub=0
    db #c0, #e0, #f0, #f8           ; sub=1
    db #e0, #f0, #f8, #fc           ; sub=2
    db #f0, #f8, #fc, #fe           ; sub=3
    db #f8, #fc, #fe, #ff           ; sub=4
    db #fc, #fe, #ff, #ff           ; sub=5 (tip spills 1 px into tx_R+1)
    db #fe, #ff, #ff, #ff           ; sub=6 (tip spills 2 px into tx_R+1)
    db #ff, #ff, #ff, #ff           ; sub=7 (tip spills 3 px into tx_R+1)
co2_isl_rtips:                      ; Right cape spill tip at tx_R + 1 (only for sub = 5, 6, 7; py 4..7):
    db #00, #00, #00, #80           ; sub=5
    db #00, #00, #80, #c0           ; sub=6
    db #00, #80, #c0, #e0           ; sub=7

; 16 True 1-Pixel Monotonic Silhouette Masks (ALL City Bands [0..15], Island [213..228], & Water!):
co2_mono16_masks:
    db #00, #01, #03, #07, #0f, #1f, #3f, #7f
    db #ff, #fe, #fc, #f8, #f0, #e0, #c0, #80

; 8 True 1-Pixel Spire Masks (Static Offsets 23..30) + 6 Interior 1-px Slit Masks (Offsets 31..36)!
co2_spire8_masks:
    db #80, #40, #20, #10, #08, #04, #02, #01
    db #bf, #df, #ef, #f7, #fb, #fd

; 5 Progressive Glassy Depth-Fade Dither Masks (ZERO zebra stripes — silky luminance transition!):
co2_water_fade_masks:
    ; Band 0 (Rows 22..23): 25% sparse glassy fade-out into deep blue ocean
    db #88, #00, #22, #00, #88, #00, #22, #00
    ; Band 1 (Rows 20..21): 37.5% soft glassy checker dissolve
    db #aa, #44, #55, #11, #aa, #44, #55, #11
    ; Band 2 (Rows 18..19): 50% fine 1-px checkerboard semi-transparent indigo reflection
    db #aa, #55, #ff, #aa, #55, #aa, #ff, #55
    ; Band 3 (Row 17): solid #4 on #5 lines, 50% checker #1 on #4 lines -> matches Band 4 luminance smoothly!
    db #ff, #aa, #ff, #55, #ff, #aa, #55, #aa
    ; Band 4 (Row 16): 100% solid Dark Blue waterline reflection right beneath island!
    db #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff

; 8 Sub-Pixel Smoothly Drifting Open-Ocean Wave Shimmer Highlight Tiles (band*32 + 16..23):
;   Each tile has a crisp 3-px wave glint on py=2 and a gentle 2-px glint on py=6, shifting 1 px per phase!
co2_water_glint_pats:
    db #00, #00, #e0, #00, #00, #00, #0c, #00
    db #00, #00, #70, #00, #00, #00, #18, #00
    db #00, #00, #38, #00, #00, #00, #30, #00
    db #00, #00, #1c, #00, #00, #00, #60, #00
    db #00, #00, #0e, #00, #00, #00, #c0, #00
    db #00, #00, #07, #00, #00, #00, #81, #00
    db #00, #00, #83, #00, #00, #00, #03, #00
    db #00, #00, #c1, #00, #00, #00, #06, #00

; Night Sky Stars (rows 0..3): (row*32 + col, tid 1..5) + #FF
co2_sky_stars:
    db   3, 1,  11, 4,  20, 2,  28, 3
    db  38, 5,  48, 1,  57, 2,  66, 3
    db  77, 4,  87, 1, 104, 2, 125, 5
    db #ff

; Group 0 Star Patterns (tids 0..7 = 64 B -> Top Third #0000):
co2_star_pats:
    db #00, #00, #00, #00, #00, #00, #00, #00
    db #00, #40, #00, #00, #00, #00, #00, #00
    db #00, #00, #00, #08, #00, #00, #00, #00
    db #00, #00, #00, #00, #00, #20, #00, #00
    db #00, #00, #04, #00, #00, #00, #00, #00
    db #00, #00, #00, #00, #00, #00, #10, #00
    db #00, #00, #00, #00, #00, #00, #00, #00
    db #00, #00, #00, #00, #00, #00, #00, #00

IFNDEF DEMO_INTEGRATED
; 64-byte Quarter-Sine Table (0..90 deg, 0..127 -> expands to 256 B co2_sin at boot):
co2_qsin_rom:
    db   0,   3,   6,   9,  12,  16,  19,  22
    db  25,  28,  31,  34,  37,  40,  43,  46
    db  49,  51,  54,  57,  60,  63,  65,  68
    db  71,  73,  76,  78,  81,  83,  85,  88
    db  90,  92,  94,  96,  98, 100, 102, 104
    db 106, 107, 109, 111, 112, 114, 115, 117
    db 118, 119, 120, 121, 122, 123, 124, 125
    db 125, 126, 126, 127, 127, 127, 127, 127
ENDIF

; 64-Byte Hybrid High-Precision Reciprocal Table for 8.8 DDA 3D Edge Rasterizer:
;   dx = 2..7  -> round(256 / dx)   (multiply directly!)
;   dx = 8..63 -> round(2048 / dx)  (multiply then >> 3 -> <= 0.15 px error!)
co2_inv_dx_lut:
    db #00, #00, #80, #55, #40, #33, #2b, #25, #ff, #e4, #cd, #ba, #ab, #9e, #92, #89
    db #80, #78, #72, #6c, #66, #62, #5d, #59, #55, #52, #4f, #4c, #49, #47, #44, #42
    db #40, #3e, #3c, #3b, #39, #37, #36, #35, #33, #32, #31, #30, #2f, #2e, #2d, #2c
    db #2b, #2a, #29, #28, #27, #27, #26, #25, #25, #24, #23, #23, #22, #22, #21, #21

; 256-Byte Inverse-Z Perspective LUT: round(176.0 * 64.0 / max(48, rz)) — natural telephoto 3D lens!
co2_inv_z_lut:
    db #eb, #eb, #eb, #eb, #eb, #eb, #eb, #eb, #eb, #eb, #eb, #eb, #eb, #eb, #eb, #eb
    db #eb, #eb, #eb, #eb, #eb, #eb, #eb, #eb, #eb, #eb, #eb, #eb, #eb, #eb, #eb, #eb
    db #eb, #eb, #eb, #eb, #eb, #eb, #eb, #eb, #eb, #eb, #eb, #eb, #eb, #eb, #eb, #eb
    db #eb, #e6, #e1, #dd, #d9, #d5, #d1, #cd, #c9, #c6, #c2, #bf, #bc, #b9, #b6, #b3
    db #b0, #ad, #ab, #a8, #a6, #a3, #a1, #9f, #9c, #9a, #98, #96, #94, #92, #90, #8f
    db #8d, #8b, #89, #88, #86, #85, #83, #81, #80, #7f, #7d, #7c, #7a, #79, #78, #77
    db #75, #74, #73, #72, #71, #70, #6e, #6d, #6c, #6b, #6a, #69, #68, #67, #66, #65
    db #65, #64, #63, #62, #61, #60, #5f, #5f, #5e, #5d, #5c, #5c, #5b, #5a, #59, #59
    db #58, #57, #57, #56, #55, #55, #54, #53, #53, #52, #52, #51, #50, #50, #4f, #4f
    db #4e, #4e, #4d, #4d, #4c, #4c, #4b, #4b, #4a, #4a, #49, #49, #48, #48, #47, #47
    db #46, #46, #46, #45, #45, #44, #44, #43, #43, #43, #42, #42, #41, #41, #41, #40
    db #40, #40, #3f, #3f, #3f, #3e, #3e, #3e, #3d, #3d, #3d, #3c, #3c, #3c, #3b, #3b
    db #3b, #3a, #3a, #3a, #39, #39, #39, #39, #38, #38, #38, #37, #37, #37, #37, #36
    db #36, #36, #36, #35, #35, #35, #35, #34, #34, #34, #34, #33, #33, #33, #33, #33
    db #32, #32, #32, #32, #31, #31, #31, #31, #31, #30, #30, #30, #30, #30, #2f, #2f
    db #2f, #2f, #2f, #2e, #2e, #2e, #2e, #2e, #2d, #2d, #2d, #2d, #2d, #2d, #2c, #2c

; 256-Byte O(1) Lookup Table: 8-bit 1-px vertical silhouette mask -> Static Offset (0..36) or #FF (dynamic!)
;   Includes 6 interior 1-px vertical slits (#BF=31, #DF=32, #EF=33, #F7=34, #FB=35, #FD=36)!
co2_mask_to_static:
    db   0,   1,  29,   2,  28, #ff, #ff,   3,  27, #ff, #ff, #ff, #ff, #ff, #ff,   4
    db  26, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff,   5
    db  25, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff
    db #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff,   6
    db  24, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff
    db #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff
    db #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff
    db #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff,   7
    db  15, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff
    db #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff
    db #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff
    db #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff,  31
    db  14, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff
    db #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff,  32
    db  13, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff,  33
    db  12, #ff, #ff, #ff, #ff, #ff, #ff,  34,  11, #ff, #ff,  35,  10,  36,   9,   8

; 12 x 16x16 Hardware Sprite Patterns (384 B -> VRAM #3800):
;   Pats 0..28  : Left-Flying Side-Profile Delta Starfighter + Horizontal Plasma Afterburner
;   Pat 32      : 2x2 Blinking Red Rooftop Antenna Warning Beacon
;   Pat 36      : Sleek Orbiting Cyber-Shuttle Craft
;   Pats 40, 44 : TRUE 1x1-Pixel Hardware Sprite Window Clusters (for foreground skyscrapers!)
co2_sprites:
    include "cityorbit2-ship-data.asm"
    ; Pat 32: 2x2 Blinking Red Rooftop Antenna Warning Beacon!
    db #c0, #c0, #00, #00, #00, #00, #00, #00, #00, #00, #00, #00, #00, #00, #00, #00
    db #00, #00, #00, #00, #00, #00, #00, #00, #00, #00, #00, #00, #00, #00, #00, #00
    ; Pat 36: Sleek Orbiting Cyber-Shuttle Craft (8x3 glowing starship!)
    db #18, #7e, #18, #00, #00, #00, #00, #00, #00, #00, #00, #00, #00, #00, #00, #00
    db #00, #00, #00, #00, #00, #00, #00, #00, #00, #00, #00, #00, #00, #00, #00, #00
    ; Pat 40: Single Crisp 3x2 Lit Penthouse Window (rotates in 3D on building wall!)
    db #e0, #e0, #00, #00, #00, #00, #00, #00, #00, #00, #00, #00, #00, #00, #00, #00
    db #00, #00, #00, #00, #00, #00, #00, #00, #00, #00, #00, #00, #00, #00, #00, #00
    ; Pat 44: Single Crisp 2x2 Lit Cyber-Office Window (rotates in 3D on building wall!)
    db #c0, #c0, #00, #00, #00, #00, #00, #00, #00, #00, #00, #00, #00, #00, #00, #00
    db #00, #00, #00, #00, #00, #00, #00, #00, #00, #00, #00, #00, #00, #00, #00, #00
