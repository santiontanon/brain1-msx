;-----------------------------------------------
; demo-eclipse: 60 FPS Orbiting Solar Eclipse + 3-Ch Dynamic-Width Volumetric Rays RAM (~6.5 KB -> > 6.5 KB free!)
;-----------------------------------------------

; Page-aligned 256-byte fast lookup tables (ec_sin_tab reuses demo_sin_table in demo.rom!):
    ds virtual (((($-1)/#0100)+1)*#0100-$)
IFDEF DEMO_INTEGRATED
ec_sin_tab:             equ demo_sin_table
ELSE
ec_sin_tab:             ds virtual 256  ; Signed sine (-127..+127) for smooth Moon orbit
ENDIF
ec_lut_q0:              ds virtual 256  ; Q0 (u=0..47) -> final Screen 1 tile ID (0..191)
ec_lut_q1:              ds virtual 256  ; Q1 (u=0..47) -> final Screen 1 tile ID (0..191)
ec_lut_q2:              ds virtual 256  ; Q2 (u=0..47) -> final Screen 1 tile ID (0..191)
ec_lut_q3:              ds virtual 256  ; Q3 (u=0..47) -> final Screen 1 tile ID (0..191)
ec_asc192:              ds virtual 256  ; Boot-built [0..191, 0..63] for blazing LDI Q0/Q2 copy!
ec_desc192:             ds virtual 256  ; Boot-built [191..0, 191..128] for blazing LDI Q1/Q3 copy!

; 2-Pixel Sub-Tile Quadrant Polar Angle Table (60 rows x 80 cols = 4,800 B, generated at boot in ~0.2s!):
;   ec_quad2px[y][x] = atan2(y, x) in 0..47 (48 units/quadrant -> 192 units = 360 deg, 8 units/slice!)
ec_quad2px:             ds virtual 4800

; 12 Boot-Carved 3D Dodecahedron-Eclipse 9-Sprite Frames (12 x 288 = 3,456 B -> > 2.7 KB free RAM!):
ec_poly_frames:         ds virtual 3456

; Dynamic per-frame 3-channel ray heat, Color Table, & SAT buffers:
ec_slice_heat:          ds virtual 24   ; 24 live combined ray heat levels (0..5)
ec_slice_col:           ds virtual 24   ; 24 live MSX1 colors
ec_ct_buf:              ds virtual 32   ; 32-byte Screen 1 Color Table (#1F80) blasted in VBlank!
ec_sat_buf:             ds virtual 40   ; 9 16x16 #1 Black Moon sprites x 4 B + #D0 = 37 B blasted in VBlank!

IFNDEF DEMO_INTEGRATED
; Relocated VBlank ISR:
ec_isr_ram:             ds virtual 80
ENDIF

ec_fade_dim:            ds virtual 1    ; 0 = full brightness, 1..5 = smooth live ray fade to #1 black!

; 3-Channel Real-Time Music Sync State (Ch 0=A Bass, Ch 1=B Lead, Ch 2=C Drums):
ec_isr_prev_vol:        ds virtual 3
ec_isr_ch_peak:         ds virtual 3
ec_ch_lvl:              ds virtual 3    ; 0..4 dynamic ray width & brightness level per channel!

; Runtime animation, orbiting core, & boot-builder state:
ec_frame_cnt:           ds virtual 2
ec_frame_ready:         ds virtual 1
ec_back_page:           ds virtual 1    ; 0 -> NT0 (#1800, R2=#06), 1 -> NT1 (#1C00, R2=#07)
ec_cur_r4:              ds virtual 1
ec_rot_step:            ds virtual 1    ; 0..23 Color Table rotation step
ec_bank_idx:            ds virtual 1    ; 0..5 Pattern Bank micro-rotation index
ec_moon_cx:             ds virtual 1    ; current 1x1-px Moon center X (108..148)
ec_moon_cy:             ds virtual 1    ; current 1x1-px Moon center Y (78..114)
ec_cx2:                 ds virtual 1    ; 2-px ray origin X (54..74)
ec_cy2:                 ds virtual 1    ; 2-px ray origin Y (39..57)
ec_tx_split:            ds virtual 1    ; tile X split (14..18)
ec_ty_split:            ds virtual 1    ; tile Y split (10..14)
ec_vx_left:             ds virtual 1    ; starting |vx2| for tx=0
ec_vx_right:            ds virtual 1    ; starting |vx2| for tx=tx_split
ec_jmp_left:            ds virtual 2    ; precomputed unroll entry for Left segment (once/frame!)
ec_jmp_right:           ds virtual 2    ; precomputed unroll entry for Right segment (once/frame!)
ec_row_ptr:             ds virtual 2    ; running pointer into ec_quad2px during NT stream
ec_rows_left:           ds virtual 1
ec_ql_hi:               ds virtual 1    ; high byte of left quadrant LUT (Q2 or Q1)
ec_qr_hi:               ds virtual 1    ; high byte of right quadrant LUT (Q3 or Q0)
ec_poly_idx:            ds virtual 1    ; 0..11 rotating 3D Dodecahedron frame index!
ec_spr_dirty:           ds virtual 1    ; 1 -> upload 288 B carved sprites in VBlank (odd frames only!)
ec_poly_ptr:            ds virtual 2    ; pointer to active 288 B frame in ec_poly_frames!

; Boot procedural generator scratch vars:
ec_b_idx:               ds virtual 1
ec_s_idx:               ds virtual 1
ec_k_idx:               ds virtual 1
ec_cval:                ds virtual 1
ec_nx:                  ds virtual 1
ec_ny:                  ds virtual 1
ec_py:                  ds virtual 1
ec_qx:                  ds virtual 1
ec_qy:                  ds virtual 1
ec_pf_base:             ds virtual 2
ec_pf_cnt:              ds virtual 1
ec_pe_cnt:              ds virtual 1
ec_bx0:                 ds virtual 1
ec_by0:                 ds virtual 1
ec_bx1:                 ds virtual 1
ec_by1:                 ds virtual 1
ec_bdx:                 ds virtual 1
ec_bdy:                 ds virtual 1
ec_bsx:                 ds virtual 1
ec_bsy:                 ds virtual 1
ec_berr:                ds virtual 1
ec_line_mode:           ds virtual 1    ; 1 = trace hull into span_l/r, 0 = carve 1-px transparent seam!
ec_hull_fx:             ds virtual 1
ec_hull_fy:             ds virtual 1
ec_hull_px:             ds virtual 1
ec_hull_py:             ds virtual 1
ec_span_l:              ds virtual 48   ; boot-time convex-hull left span per row (0..47)
ec_span_r:              ds virtual 48   ; boot-time convex-hull right span per row (0..47)
