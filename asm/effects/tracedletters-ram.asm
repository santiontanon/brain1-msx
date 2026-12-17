;-----------------------------------------------
; 60.00 FPS Vector-Traced "BRAIN GAMES PRESENTS" RAM (tracedletters-ram.asm)
;   - Total Module RAM: ~96 B (zero framebuffers, zero large tables!)
;-----------------------------------------------

tl_sat_buf:         ds virtual 8    ; 1 glowing laser-tip 16x16 sprite (4 B) + #D0 terminator
tl_line1_ptr:       ds virtual 2    ; pointer into tl_vector_lines for lead tracer
tl_line1_state:     ds virtual 7    ; x, x2, y, y2, |dx|, |dy|, bresenham_err
tl_line2_ptr:       ds virtual 2    ; pointer into tl_vector_lines for tail eraser
tl_line2_state:     ds virtual 7    ; x, x2, y, y2, |dx|, |dy|, bresenham_err
tl_line2_delay:     ds virtual 1    ; tail lag in pixels (TL_TRAIL_LEN -> 0)

tl_frame_cnt:       ds virtual 1
tl_frame_ready:     ds virtual 1
tl_done:            ds virtual 1    ; 1 once laser trace + trail erase completes!

tl_isr_ram:         ds virtual 64
