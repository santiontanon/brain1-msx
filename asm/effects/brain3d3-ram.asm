;-----------------------------------------------
; RAM variables for Ultra-Optimized Option B: Real-Time 3D Shaded Polygons "BRAIN"!
;   (demo-brain3d3.rom — Additive Vertex LUTs + Single-Side Convex DDA + Inlined Span Loop!)
;
; IMPORTANT: Include FIRST at org #c000 so all tables are exact page-aligned:
;   - b3p_namtbl_buf  #C000..#C2FF (  768 B: Screen 1 Name Table render buffer)
;   - b3p_sin         #C300..#C3FF (  256 B: signed -127..+127 sine LUT)
;   - b3p_qsq_lo      #C400..#C5FF (  512 B: 512-entry quarter-square (k^2 >> 2) low bytes)
;   - b3p_qsq_hi      #C600..#C7FF (  512 B: 512-entry quarter-square (k^2 >> 2) high bytes; +2 pages!)
;   - b3p_pat_buf     #C800..#CFFF (2,048 B: TRANSPOSED 8 pages: page #C8+sy, byte tid!)
;   - b3p_xmin        #D000..#D05F (   96 B: page-aligned quad scanline left edge)
;   - b3p_xmax        #D100..#D15F (   96 B: page-aligned quad scanline right edge)
;   - b3p_lmask_256   #D200..#D2FF (  256 B: left_mask[x & 7] O(1) LUT)
;   - b3p_rmask_256   #D300..#D3FF (  256 B: right_mask[x & 7] O(1) LUT)
;   - b3p_x_to_tx     #D400..#D4FF (  256 B: x >> 3 O(1) LUT)
;   - b3p_recip       #D500..#D5FF (  256 B: smooth exponential depth scale 255*(63/64)^t)
;   - b3p_inv_dy      #D600..#D6FF (  256 B: edge DDA floor(256 / dy) LUT)
;   - b3p_vlut_lo     #D700..#D7FF (  256 B: per-letter additive vertex LUT lo: ux/vx/uy/vy)
;   - b3p_vlut_hi     #D800..#D8FF (  256 B: per-letter additive vertex LUT hi; +1 page!)
;   - b3p_clrtbl_buf  #D900..#D91F (   32 B: dynamic per-frame Screen 1 Color Table)
;   - b3p_proj_v      #D920..#D94F (   48 B: up to 24 projected verts x 2 B (sx, sy_half))
;   Total Effect RAM: ~6.7 KB (~6.4 KB FREE below #F380!)
;-----------------------------------------------

b3p_namtbl_buf:         ds virtual 768  ; #C000..#C2FF
b3p_sin:                ds virtual 256  ; #C300..#C3FF
b3p_qsq_lo:             ds virtual 512  ; #C400..#C5FF (k = 0..511!)
b3p_qsq_hi:             ds virtual 512  ; #C600..#C7FF (inc h : inc h from qsq_lo!)
b3p_pat_buf:            ds virtual 1024 ; #C800..#CBFF (4 transposed pages: 2-scanline pairs!)
b3p_xmin:               ds virtual 96   ; #CC00..#CC5F (96 scanline pairs = 192 px!)
b3p_pad_cc:             ds virtual 160  ; pad to #CD00
b3p_xmax:               ds virtual 96   ; #CD00..#CD5F
b3p_pad_cd:             ds virtual 160  ; pad to #CE00
b3p_lmask_256:          ds virtual 256  ; #CE00..#CEFF
b3p_rmask_256:          ds virtual 256  ; #CF00..#CFFF
b3p_x_to_tx:            ds virtual 256  ; #D000..#D0FF
b3p_recip:              ds virtual 256  ; #D100..#D1FF
b3p_inv_dy:             ds virtual 256  ; #D200..#D2FF
b3p_vlut:               ds virtual 256  ; #D300..#D3FF (1-byte baked-center LUT: ux/vx/uy/vy!)
b3p_proj_v:             ds virtual 48   ; #D400..#D42F (PAGE-ALIGNED! 24 verts x 2 B: sx, sy_half!)
b3p_clrtbl_buf:         ds virtual 32   ; #D430..#D44F (32 B Screen 1 Color Table)

; Double-buffer, dirty-row tracking, & choreography state:
b3p_frame_ready:        ds virtual 1
b3p_frame_start:        ds virtual 1
b3p_active_buf:         ds virtual 1
b3p_next_tid:           ds virtual 1
b3p_master_t:           ds virtual 2
b3p_gone_cnt:           ds virtual 1
b3p_restart_cnt:        ds virtual 1
b3p_mode:               ds virtual 1    ; 0 = Fly-OUT (default), 1 = Fly-IN (Scene 1!)
b3p_done:               ds virtual 1    ; 1 once Fly-IN sequence & final hold finish!
b3p_landed_cnt:         ds virtual 1    ; count of letters landed in Fly-IN mode (0..5)
b3p_thud_timer:         ds virtual 1    ; 0 = idle, 1..16 = active 60 Hz PSG thud SFX frame!
b3p_dust_next:          ds virtual 1    ; ring index (0 or 2) for next pair of landing dust puffs
b3p_dust_tick:          ds virtual 1    ; 60 Hz tick counter for dust motion
b3p_dust_slots:         ds virtual 16   ; 4 dust puffs x 4 B: (timer, x, y, vx_signed)
b3p_dust_sat:           ds virtual 20   ; 4 sprites x 4 B + #D0 terminator (16x16 dust puffs!)

; Dirty tile-row tracking (0..23) for RAM clear + per-VRAM-buffer upload!
b3p_cur_min_ty:         ds virtual 1
b3p_cur_max_ty:         ds virtual 1
b3p_ram_min_ty:         ds virtual 1
b3p_ram_max_ty:         ds virtual 1
b3p_prev_min_0:         ds virtual 1
b3p_prev_max_0:         ds virtual 1
b3p_prev_min_1:         ds virtual 1
b3p_prev_max_1:         ds virtual 1
b3p_save_sp:            ds virtual 2

; 5 x 3D Letter Structs (18 B each = 90 B):
b3p_letters:            ds virtual 90

; Per-letter projected 2D screen center & Z-scaled 2D basis vectors:
b3p_ux:                 ds virtual 1
b3p_uy:                 ds virtual 1
b3p_vx:                 ds virtual 1
b3p_vy:                 ds virtual 1
b3p_nz:                 ds virtual 1
b3p_sc_ux:              ds virtual 2
b3p_sc_uy:              ds virtual 2
b3p_sc_vx:              ds virtual 2
b3p_sc_vy:              ds virtual 2
b3p_sc_cx:              ds virtual 2
b3p_sc_cy:              ds virtual 2    ; in half-scanline units (0..95, center=48!)
b3p_cur_invz:           ds virtual 1
b3p_is_static:          ds virtual 1
b3p_cur_u:              ds virtual 1
b3p_cur_v:              ds virtual 1

; Single-side convex edge target pages (#D0 = xmin, #D1 = xmax) based on N_z winding!
b3p_edge_down_hi:       ds virtual 1
b3p_edge_up_hi:         ds virtual 1

b3p_sx_trig:            ds virtual 1
b3p_cx_trig:            ds virtual 1
b3p_sy_trig:            ds virtual 1
b3p_cy_trig:            ds virtual 1
b3p_sz_trig:            ds virtual 1
b3p_cz_trig:            ds virtual 1
b3p_sxsy:               ds virtual 1

; Rasterizer scratch:
b3p_nverts:             ds virtual 1
b3p_nquads:             ds virtual 1
b3p_mesh_ptr:           ds virtual 2
b3p_q_verts:            ds virtual 8
b3p_q_ymin:             ds virtual 1
b3p_q_ymax:             ds virtual 1
b3p_nt_row:             ds virtual 2    ; incremental b3p_namtbl_buf row pointer!

b3p_isr_ram:            ds virtual 80
