;-----------------------------------------------
; RAM variables for Rotozoom2 (Full-Screen 256x192 JIT Halftone Rotozoomer)
;
; IMPORTANT: Include this FIRST at org #c000 so that:
;   - roto2_tex_ram   sits at #C000..#DFFF (8 KB aligned -> H in #C0..#DF!)
;   - roto2_shl4_lut  sits at #E000..#E00F (256-byte aligned -> D = #E0!)
;-----------------------------------------------

ROTO2_COLS:             equ 32          ; full screen: 32 tiles = 64 subtiles = 256 px
ROTO2_ROWS:             equ 24          ; full screen: 24 tiles = 48 subtiles = 192 px
ROTO2_FB_SIZE:          equ 768         ; 32 * 24

; 8 KB unpacked wrapped texture (#C000..#DFFF: 32 rows x 256 bytes, values 0..3)
; Generated at boot from a 256-byte packed texture in ROM!
roto2_tex_ram:          ds virtual 8192

; 16-byte nibble shift LUT (#E000..#E00F: #00, #10, #20, ..., #F0)
roto2_shl4_lut:         ds virtual 16

; Full-screen Name Table framebuffer (768 bytes, blasted in VBlank ISR!)
roto2_fb:               ds virtual ROTO2_FB_SIZE

; Top half-row buffer (32 bytes: stores (TL<<6)|(TR<<4) for even scanline)
roto2_top_buf:          ds virtual ROTO2_COLS

; Precomputed 64 X-steps per frame (64 x 2 bytes: du_step, dv_step in -2..+2)
roto2_steps_buf:        ds virtual 128

IFNDEF DEMO_INTEGRATED
; Handshake flag between main loop and VBlank ISR:
;   0 = ISR consumed previous frame, main loop may render next frame
;   1 = roto2_fb is ready; ISR will blast 768 B immediately at next VBlank!
roto2_frame_ready:      ds virtual 1
ENDIF

; Animation state
roto2_angle:            ds virtual 1
roto2_zoom_phase:       ds virtual 1
roto2_pan_phase:        ds virtual 1
roto2_style_idx:        ds virtual 1    ; active pattern bank (0..3)
roto2_pal_idx:          ds virtual 1    ; active color palette (0..3)
roto2_mode_timer:       ds virtual 1

; Active VDP registers latched for ISR upload
roto2_reg4_val:         ds virtual 1
roto2_reg3_val:         ds virtual 1

; Current frame affine vectors (8.8 signed fixed point)
roto2_du_x:             ds virtual 2
roto2_dv_x:             ds virtual 2
roto2_du_y:             ds virtual 2
roto2_dv_y:             ds virtual 2
roto2_row_u:            ds virtual 2
roto2_row_v:            ds virtual 2

; Boot-time tile generator scratchpad
roto2_gen_style:        ds virtual 2

; Dynamically JIT-compiled scanline routines in RAM (rebuilt once per frame!):
;   Even max: 32 cols x (11 B fixed + 16 B steps) + 1 B RET = 865 B
;   Odd  max: 32 cols x (13 B fixed + 16 B steps) + 1 B RET = 929 B
roto2_even_code:        ds virtual 896
roto2_odd_code:         ds virtual 960

IFNDEF DEMO_INTEGRATED
; Relocated custom VBlank ISR (uploads 768 B BEFORE music update!)
roto2_isr_ram:          ds virtual roto2_isr_rom_end - roto2_isr_rom_start
ENDIF
