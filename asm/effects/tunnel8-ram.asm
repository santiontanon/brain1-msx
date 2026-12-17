;-----------------------------------------------
; RAM variables for Tunnel8 — Max-Speed Portal-Clipped Hybrid "Dense Dotted-Outline"
;   3D Winding & Morphing Neon Tunnel!
;   (8 Rings x 32 Dense Glowing Dots, 48-Band 4-Scanline Direct-Merge Portal,
;    Stack-Blast NamTbl+Pat Clear, Zero Alloc-Log Overhead, Unrolled VRAM Upload!)
;
; IMPORTANT: Include FIRST at org #c000 so all 12 LUTs/buffers are 256-byte aligned:
;   - t8_pat_buf     #C000..#C7FF (2 KB dynamic Screen 1 pattern buffer)
;   - t8_namtbl_buf  #C800..#CAFF (768 B Screen 1 Name Table mirror)
;   - t8_y_nam_lo    #CB00..#CBBF (192 B) + 64 B state/clrtbl
;   - t8_y_nam_hi    #CC00..#CCBF (192 B) + 64 B ISR/rings
;   - t8_x_col       #CD00..#CDFF (256 B x -> x >> 3)
;   - t8_bitmask_1   #CE00..#CEFF (256 B 1-px mask)
;   - t8_bitmask_2   #CF00..#CFFF (256 B 2-px mask)
;   - t8_pat_hi_lut  #D000..#D0FF (256 B tid -> #C0..#C7)
;   - t8_pat_lo_lut  #D100..#D1FF (256 B tid -> (tid & 31) << 3)
;   - t8_ap_l        #D200..#D22F (48 B coarse portal left) + ring_log + scratch
;   - t8_ap_r        #D300..#D32F (48 B coarse portal right) + pad
;   - t8_mul_lut     #D400..#E3FF (4,096 B: 64 depths x 64 magnitudes)
;   - t8_dot_ram     #E400..#E47F (relocatable self-modifying dot projector)
;   - t8_qsq_lo/hi   #E500..#E6FF (512 B quarter-square LUT for bend multiplies)
;-----------------------------------------------

T8_NUM_RINGS:           equ 8
T8_NUM_DOTS:            equ 32          ; 32 dense outline dots per ring (256 dots/frame!)
T8_NUM_SCALES:          equ 64          ; 64 smooth depths (z64 = 0..63)
T8_AP_ROWS:             equ 48          ; 48 coarse 4-scanline aperture bands (0..47)

; #C000..#C7FF: 2 KB dynamic Screen 1 Pattern Buffer
t8_pat_buf:             ds virtual 2048

; #C800..#CAFF: 768 B Screen 1 Name Table mirror (stack-blast cleared in 4.9k T!)
t8_namtbl_buf:          ds virtual 768

; #CB00..#CBFF: y -> namtbl row low byte (192 B) + 64 B packed state (exact 256 B!)
t8_y_nam_lo:            ds virtual 192
t8_clrtbl_buf:          ds virtual 32   ; 32 B Screen 1 Color Table mirror
t8_page:                ds virtual 1
t8_frame_ready:         ds virtual 1
t8_next_tile:           ds virtual 1
t8_prev_alloc_cnt:      ds virtual 1
t8_head_ring:           ds virtual 1
t8_spawn_cnt:           ds virtual 1
t8_turn_x:              ds virtual 1
t8_turn_y:              ds virtual 1
t8_bend_ramp:           ds virtual 1
t8_frame_bx:            ds virtual 1    ; precomputed signed (sin(turn_x)*bend_ramp)>>7
t8_frame_by:            ds virtual 1    ; precomputed signed (sin(turn_y)*bend_ramp*3)>>8
t8_drawn_rings:         ds virtual 1
t8_cur_color:           ds virtual 1
t8_cur_size:            ds virtual 1    ; 0 = 1x1, 1 = 2x1, 2 = 2x2
t8_sp_save:             ds virtual 2
t8_cur_z64:             ds virtual 1
t8_cur_shape:           ds virtual 1
t8_ap_top:              ds virtual 1    ; active portal top scanline (4*k: 0..188)
t8_ap_bot:              ds virtual 1    ; active portal bot scanline (4*k+3: 3..191)
t8_ap_uninit:           ds virtual 1    ; 1 = first non-empty ring (direct write to ap_l/r!)
t8_rings_left:          ds virtual 1    ; 1..8
t8_cur_cx:              ds virtual 1
t8_cur_cy:              ds virtual 1
t8_cur_lut_hi:          ds virtual 1    ; #D4..#E3 for current ring's z64
t8_cur_lut_lo:          ds virtual 1    ; #00/#40/#80/#C0 for current ring's z64
t8_cur_ktop:            ds virtual 1    ; clamped ring top band (0..47)
t8_cur_kbot:            ds virtual 1    ; clamped ring bot band (0..47)
t8_base_cx:             ds virtual 1    ; horizontal tunnel center (128 standalone, 131 demo!)
t8_base_cy:             ds virtual 1    ; vertical tunnel center (96 standalone, 95 demo tight to 'A'!)
t8_loop_mode:           ds virtual 1    ; 0 = infinite loop (standalone), 1 = finite 1-cycle demo exit
t8_done:                ds virtual 1    ; 1 once finite 1-cycle tunnel clears into black space

; #CC00..#CCFF: y -> namtbl row high byte (192 B) + 64 B ISR & ring arrays (exact 256 B!)
t8_y_nam_hi:            ds virtual 192
t8_isr_ram:             ds virtual 48   ; relocatable custom VBlank ISR (38 B)
t8_ring_z:              ds virtual T8_NUM_RINGS
t8_ring_shape:          ds virtual T8_NUM_RINGS

; #CD00..#CDFF: x -> tile column (x >> 3)
t8_x_col:               ds virtual 256

; #CE00..#CEFF: 1-pixel bitmask LUT (x -> 0x80 >> (x & 7))
t8_bitmask_1:           ds virtual 256

; #CF00..#CFFF: 2-pixel bitmask LUT (x -> (0xC0 >> (x & 7)) & 0xFF)
t8_bitmask_2:           ds virtual 256

; #D000..#D1FF: 512 B aligned tid -> pat_buf address LUTs
t8_pat_hi_lut:          ds virtual 256
t8_pat_lo_lut:          ds virtual 256

; #D200..#D2FF: Coarse Aperture Left X [0..47] + ring_log + scratch (exact 256 B!)
t8_ap_l:                ds virtual 48
t8_ring_log:            ds virtual T8_NUM_RINGS * 3 ; 24 B [start_tid, end_tid, color]
t8_sy0:                 ds virtual 2
t8_sstep:               ds virtual 2
t8_shw0:                ds virtual 1
t8_sv0:                 ds virtual 2
t8_sv1:                 ds virtual 2
t8_sv2:                 ds virtual 2
t8_sv3:                 ds virtual 2
t8_sv4:                 ds virtual 2
t8_sv5:                 ds virtual 2
t8_sv6:                 ds virtual 2
t8_m0:                  ds virtual 1
t8_m1:                  ds virtual 1
t8_m2:                  ds virtual 1
t8_pad_d2:              ds virtual 162  ; pads #D200 page to exact 256 B -> #D300!

; #D300..#D3FF: Coarse Aperture Right X [0..47] + padding to #D400 (exact 256 B!)
t8_ap_r:                ds virtual 48
t8_pad_d3:              ds virtual 208

; #D400..#E3FF: 4,096 B 16-bit-precision perspective LUT (64 depths x 64 magnitudes)
t8_mul_lut:             ds virtual T8_NUM_SCALES * 64

; #E400..#E4FF: 4-Quadrant Self-Modifying RAM dot projector (<= 256 B!)
t8_dot_ram:             ds virtual 256

; #E500..#E6FF: 512 B aligned Quarter-Square LUT: (n*n)>>2 for n = 0..255
t8_qsq_lo:              ds virtual 256
t8_qsq_hi:              ds virtual 256

; #E700..#E7FF: 3-pixel bitmask LUT (x -> (0xE0 >> (x & 7)) & 0xFF)
t8_bitmask_3:           ds virtual 256
