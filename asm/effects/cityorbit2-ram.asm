;-----------------------------------------------
; RAM variables for True 3D 1x1-Pixel Pure-Outline Orbiting Megacity (demo-cityorbit2)
;   - 100% Universal Standard MSX1 Screen 2 (R0=#02, R3=#FF, R4=#03 — TMS9918A + T6950 + V9938 safe!)
;   - Double-Buffered Name Tables + Double-Buffered Dynamic 1x1-px Corner Pools
;   - True 3D 4-Corner Polyhedron Projection + 1x1-px 8.8 DDA Upper-Hull Silhouette!
;   - True 1x1-Pixel Hardware Sprite Windows on Foreground Skyscrapers!
;-----------------------------------------------

IFNDEF DEMO_INTEGRATED
co2_sin:                ds virtual 256  ; #C000..#C0FF (signed -127..+127 sine LUT)
ELSE
co2_sin:                equ demo_sin_table ; Shared 256-B sine table (#4100..#41FF -> saves 256 B RAM!)
ENDIF
co2_y_sil:              ds virtual 256  ; #C100..#C1FF standalone / #C000..#C0FF integrated!

; 512-Entry Quarter-Square LUT: floor(i^2 / 4) for i = 0..511 (O(1) 8x8 -> 16 multiply!):
co2_sq_lo:              ds virtual 512  ; #C200..#C3FF (page-aligned!)
co2_sq_hi:              ds virtual 512  ; #C400..#C5FF (page-aligned!)

; Page #C600: Small scratch tables (co2_proj_buf at offset 0!):
co2_proj_buf:           ds virtual 104  ; #C600..#C667 (13 x 8 B: cz, xL, xR, yt_occ, wx_s, wy_s, wz_3d, w_attr)
co2_beacon_xy:          ds virtual 12   ; #C668..#C673 (up to 4 x (sx_px, y_tip, phase))
co2_sat_buf:            ds virtual 48   ; #C674..#C6A3 (up to 11 x 16x16 sprites + #D0 terminator)
co2_band_state:         ds virtual 28   ; #C6A4..#C6BF (7 x 4 B: rem, next_tid, ram_lo, ram_hi!)
co2_k_cos:              ds virtual 16   ; #C6C0..#C6CF (11 B used -> bit4=0 for k=0..10; set 4,l -> co2_k_sin!)
co2_k_sin:              ds virtual 16   ; #C6D0..#C6DF (11 B used -> bit4=1 for k=0..10!)
co2_v_sx:               ds virtual 5    ; #C6E0..#C6E4 (projected 1-px X of 4 corners V0..V3!)
co2_v_sy:               ds virtual 5    ; #C6E5..#C6E9 (projected 1-px Y of 4 corners V0..V3!)
co2_pad_c6:             ds virtual 22   ; #C6EA..#C6FF

co2_nt_buf:             ds virtual 640  ; #C700..#C97F (20 dynamic rows ty=4..23 x 32 cols!)
co2_rbb_ram:            ds virtual 16   ; #C980..#C98F (12 B co2_row_band_base -> bit4=0!)
co2_rbi_ram:            ds virtual 16   ; #C990..#C99F (12 B co2_row_band_idx  -> bit4=1: set 4,c!)
co2_dyn_isl:            ds virtual 80   ; #C9A0..#C9EF (Band 6 ISL, max 10 tiles x 8 B, 8-byte aligned!)
co2_pad_c9:             ds virtual 16   ; #C9F0..#C9FF

; Page-Aligned Fast-Lookup RAM Copies & Pre-Shifted Quarter-Square LUTs:
co2_inv_z_ram:          ds virtual 256  ; #CA00..#CAFF (page-aligned copy of co2_inv_z_lut!)
co2_m2s_ram:            ds virtual 256  ; #CB00..#CBFF (page-aligned copy of co2_mask_to_static!)
co2_s6_lo:              ds virtual 256  ; #CC00..#CCFF (q(i) << 2 lo -> ZERO shift co2_mul_shr6!)
co2_s6_hi:              ds virtual 256  ; #CD00..#CDFF (q(i) << 2 hi -> inc h / dec h = 4 T!)
co2_s7_lo:              ds virtual 256  ; #CE00..#CEFF (q(i) << 1 lo -> ZERO shift co2_mul_r_s8!)
co2_s7_hi:              ds virtual 256  ; #CF00..#CFFF (q(i) << 1 hi -> inc h / dec h = 4 T!)

; Page-Aligned #D000 Delta Scratch + 8-Byte-Aligned Per-Band Dynamic Pools (inc e safe!):
co2_pat_tmp:            ds virtual 8    ; #D000..#D007 (exact page offset #00 -> ZERO add a, LO!)
co2_dyn_t0:             ds virtual 96   ; #D008..#D067 (Band 0 T0, max 12 tiles x 8 B)
co2_dyn_t1:             ds virtual 128  ; #D068..#D0E7 (Band 1 T1, max 16 tiles x 8 B)
co2_dyn_t2:             ds virtual 320  ; #D0E8..#D227 (Band 2 T2, max 40 tiles x 8 B)
co2_dyn_m0:             ds virtual 128  ; #D228..#D2A7 (Band 3 M0, max 16 tiles x 8 B)
co2_dyn_m1:             ds virtual 128  ; #D2A8..#D327 (Band 4 M1, max 16 tiles x 8 B)
co2_dyn_m2:             ds virtual 112  ; #D328..#D397 (Band 5 M2, max 14 tiles x 8 B)

; Double-buffer & animation state:
co2_frame_cnt:          ds virtual 2
co2_angle:              ds virtual 1    ; 0..255 full 360-deg camera orbit angle!
co2_back_buf:           ds virtual 1    ; 0 -> NT0 (#1800, R2=6), 1 -> NT1 (#1C00, R2=7)
co2_r2_next:            ds virtual 1
co2_nt_hi:              ds virtual 1    ; #18 (NT0) or #1C (NT1) for VBlank 640 B NT blast!
IFNDEF DEMO_INTEGRATED
co2_frame_ready:        ds virtual 1
ENDIF

; Per-frame render scratch:
co2_sin_a:              ds virtual 1
co2_cos_a:              ds virtual 1
co2_cam_dist:           ds virtual 1
co2_min_city_x:         ds virtual 1
co2_max_city_x:         ds virtual 1
co2_min_city_tx:        ds virtual 1
co2_max_city_tx:        ds virtual 1
co2_col_min_y:          ds virtual 1
co2_col_max_ns:         ds virtual 1
co2_col_mask:           ds virtual 1
co2_col_st_off:         ds virtual 1
co2_ty:                 ds virtual 1
co2_tx:                 ds virtual 1
co2_gy0:                ds virtual 1
co2_b_cx:               ds virtual 1    ; signed camera-space center X of current building
co2_b_htop:             ds virtual 1    ; building top height (only needed for slanted tower!)
co2_b_ux:               ds virtual 1    ; local X axis rotated -> camera X
co2_b_uz:               ds virtual 1    ; local X axis rotated -> camera Z
co2_b_vx:               ds virtual 1    ; local Z axis rotated -> camera X
co2_b_vz:               ds virtual 1    ; local Z axis rotated -> camera Z
co2_b_x0:               ds virtual 1
co2_b_x1:               ds virtual 1
co2_b_sxc:              ds virtual 1    ; projected center X (NEVER clobbered by DDA!)
co2_b_syc:              ds virtual 1    ; projected center top Y (NEVER clobbered by DDA!)
co2_b_hwpx:             ds virtual 1    ; projected 1-px half-width
co2_b_invz:             ds virtual 1    ; cached inv_z(co2_b_cz)
; Contiguous 8-byte building record copied via 8x LDI into co2_proj_buf!
co2_b_rec:
co2_b_cz:               ds virtual 1    ; +0: unsigned camera-space center Z
co2_b_xl:               ds virtual 1    ; +1: projected leftmost X
co2_b_xr:               ds virtual 1    ; +2: projected rightmost X
co2_b_yt_occ:           ds virtual 1    ; +3: conservative top Y for 3D window occlusion
co2_w_sx:               ds virtual 1    ; +4: projected 1-px X of face-attached window (#FF=hidden)
co2_w_sy:               ds virtual 1    ; +5: projected 1-px Y of face-attached window
co2_w_wz:               ds virtual 1    ; +6: 3D Z of face-attached window
co2_w_attr:             ds virtual 1    ; +7: 0=Gold 3x2, 1=Cyan 2x2
co2_b_ws:               ds virtual 1
co2_b_yt:               ds virtual 1
co2_mir_y:              ds virtual 1
co2_wshift:             ds virtual 1
co2_wbase:              ds virtual 1
co2_tmp0:               ds virtual 1
co2_tmp1:               ds virtual 1
co2_sp_save:            ds virtual 2
co2_beacon_cnt:         ds virtual 1

IFNDEF DEMO_INTEGRATED
; Relocated atomic VBlank ISR (<= 80 B):
co2_isr_ram:            ds virtual 80
ENDIF
