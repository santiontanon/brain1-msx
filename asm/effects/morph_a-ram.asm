;-----------------------------------------------
; RAM Overlay for Path A Morph: "A" -> Triangle Outline -> 32 Glowing Tunnel Dots (morph_a-ram.asm)
;   - Total RAM: ~1,000 B (#C000..#C3EF) — zero overlap with tunnel8 (which runs right after!)
;-----------------------------------------------

MA_COLS:            equ 5               ; 5 tile columns (cols 14..18 -> x = 112..151)
MA_ROWS:            equ 5               ; 5 tile rows    (rows  9..13 -> y =  72..111, tight to 'A'!)
MA_TILE_CNT:        equ MA_COLS * MA_ROWS ; 25 tiles (200 bytes)
MA_BUF_BYTES:       equ MA_TILE_CNT * 8 ; 200 B

ma_a_buf:           ds virtual 256      ; #C000..#C0EF: copied static 'A' 5x6 tile bitmap (240 B)
ma_tri_buf:         ds virtual 256      ; #C100..#C1EF: traced 1-px solid triangle outline (240 B)
ma_dot_buf:         ds virtual 256      ; #C200..#C2EF: exact 32 dots of t8_shape_tri @ z64=56, (131,96)
ma_work_buf:        ds virtual 256      ; #C300..#C3EF: composited working 5x6 canvas uploaded to VRAM!
ma_cur_x:           ds virtual 1
ma_cur_y:           ds virtual 1
ma_end_x:           ds virtual 1
ma_end_y:           ds virtual 1
ma_dx:              ds virtual 1
ma_dy:              ds virtual 1
ma_sx:              ds virtual 1
ma_sy:              ds virtual 1
ma_err:             ds virtual 2
ma_step_cnt:        ds virtual 1
ma_sat_buf:         ds virtual 5        ; 1 laser-spark sprite (4 B) + #D0 terminator
