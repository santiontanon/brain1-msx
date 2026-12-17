;-----------------------------------------------
; RAM layout for demo-sun (3D Rotating Blazing Sun + 360-deg Roaring Flame Corona)
; Strictly page-aligned for zero-overhead Z80 indexing; ends well below #F380!
;-----------------------------------------------

; #C000..#C7FF (2,048 B): 3D Solar Photosphere Texture (16 lat x 128 B = 64+64 dup lon)
sun_sphere_tex:         ds virtual 2048

; #C800..#CFFF (2,048 B): 360-deg Flame Corona Texture (16 rad x 128 B = 64+64 dup ang)
sun_corona_tex:         ds virtual 2048

; #D000..#DDFF (3,584 B): 7-Color Organic Screen 2 Tile LUT (TL:0..6, TR:0..6, BL:0..6, BR:0..6)
sun_tile_lut:           ds virtual 3584

; #DE00..#DF8F (400 B): Active 20x20 Name Table buffer (tx=6..25, ty=2..21)
sun_nt_buf:             ds virtual 400
sun_cc_ram:             ds virtual 112          ; 95 B unrolled corona ring loop in RAM (pads to #E000!)

; #E000..#E91F (2,336 B): Precomputed active-tile stream (~2,301 B used, ends #E8FC!)
sun_stream_buf:         ds virtual 2336
; #E920..#E9FF (224 B): 15-Lane (30-Star) 8.8 Parallax State (120 B) + NT Write Queue (91 B)
sun_lane_ram:           ds virtual 120          ; 15 x 8 B: x_lo, x_hi, old_pat_lo, tx0, ty0, tx1, ty1, dx_tiles
sun_nt_wr_q:            ds virtual 91           ; cnt + up to 30 x (nt_off_lo, nt_off_hi, tid)
                        ds virtual 13           ; pad cleanly to #EA00

; #EA00..#EBFF (512 B): Per-frame composed 3D Sphere front hemisphere (16 lat x 32 lon, 1..6)
sun_sphere_frame:       ds virtual 512

; #EC00..#ED3F (320 B): Per-frame composed 360-deg Corona (5 rad rings x 64 ang, 0..6)
sun_corona_frame:       ds virtual 320
; #ED40..#EDFF (192 B): 30-Star VBlank Pattern Queue (91 B) + NT Erase Queue (61 B) + vars (16 B)
sun_pat_q:              ds virtual 91           ; cnt + up to 30 x (pat_lo, pat_hi, val)
sun_nt_er_q:            ds virtual 61           ; cnt + up to 30 x (nt_off_lo, nt_off_hi)
sun_orb_t:              ds virtual 2            ; 8.8 fixed-point 3D orbital vertical wave phase
sun_orb_bob:            ds virtual 1            ; signed orbital vertical bob (-8..+7 px)
sun_orb_bob_prev:       ds virtual 1            ; previous frame bob (skip pat write if unchanged!)
sun_st_pat_ptr:         ds virtual 2            ; write cursor in sun_pat_q
sun_st_er_ptr:          ds virtual 2            ; write cursor in sun_nt_er_q
sun_st_wr_ptr:          ds virtual 2            ; write cursor in sun_nt_wr_q
sun_st_third:           ds virtual 1            ; current third (0..2)
sun_st_tid:             ds virtual 1            ; current lane tid (241..245)
sun_st_pat_hi:          ds virtual 1            ; current third pat_hi (#07, #0F, #17)
sun_st_new_tx:          ds virtual 1            ; scratch new tx (0..31)
sun_st_new_ty:          ds virtual 1            ; scratch new ty (0..23)
sun_st_dxt:             ds virtual 1            ; scratch lane dx_tiles
                        ds virtual 24           ; pad cleanly to #EE00

; #EE00..#EFFF (512 B): Precomputed 3D Sphere limb/specular light bias (16 lat x 32 lon, 1..2)
sun_limb_tbl:           ds virtual 512

; #F000..#F0FF (256 B): Aligned sine table (reuses page-aligned demo_sin_table #4100 in demo.rom!)
IFDEF DEMO_INTEGRATED
sun_sin_ram:            equ demo_sin_table
ELSE
sun_sin_ram:            ds virtual 256
ENDIF

; #F000..#F0BB (~187 B in demo.rom, well below #F180!): SAT buffer, state variables, space-zero byte
sun_sat_buf:            ds virtual 68           ; 16 sprites x 4 B + #D0 terminator + pad
IFNDEF DEMO_INTEGRATED
sun_isr_ram:            ds virtual 64           ; VBlank ISR copied to RAM
ENDIF

sun_space_zero:         ds virtual 1            ; constant 0 byte (black space subtile!)
sun_frame:              ds virtual 1            ; animation frame counter (0..255)
sun_frame_ready:        ds virtual 1            ; 1 = new frame ready for VBlank present
sun_back_page:          ds virtual 1            ; 0 = write NT0 (#1800), 1 = write NT1 (#1C00)
sun_sp_save:            ds virtual 2            ; saved SP during stream pop loop
sun_pulse_cor:          ds virtual 1            ; signed corona pulse (-1, 0, +1)
sun_ember_xy:           ds virtual 72           ; 12 embers x 6 B (x, y, vx, vy, phase, base_ang -> ZERO IX!)

; Boot-time scratch variables (never needed in inner loop):
sun_b_ty:               ds virtual 1
sun_b_tx:               ds virtual 1
sun_b_sy:               ds virtual 1
sun_b_sx:               ds virtual 1
sun_b_tl:               ds virtual 1
sun_b_tr:               ds virtual 1
sun_b_bl:               ds virtual 1
sun_b_br:               ds virtual 1
sun_b_mn:               ds virtual 1
sun_b_mx:               ds virtual 1
sun_b_dx2:              ds virtual 1
sun_b_dy2:              ds virtual 1
sun_b_ptr:              ds virtual 2
sun_b_cnt_ptr:          ds virtual 2
sun_b_run_cnt:          ds virtual 1
sun_b_skip_cnt:         ds virtual 1
sun_b_v:                ds virtual 1
sun_b_u:                ds virtual 1
sun_b_tmp1:             ds virtual 1
sun_b_tmp2:             ds virtual 1
sun_b_pat_tmp:          ds virtual 8
sun_b_clr_tmp:          ds virtual 8
sun_b_q_ptrs:           ds virtual 8            ; 4 subtile pointers for current tile
