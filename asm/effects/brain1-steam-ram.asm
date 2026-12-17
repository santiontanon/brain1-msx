;-----------------------------------------------
; 60.00 FPS BRAIN 1 Animated Red/Blue Steam Scene RAM (brain1-steam-ram.asm)
;   - MUST start on a 256-byte page boundary (#C000)!
;   - b1s_steam_banks (9,216 B @ #C000..#E3FF): 8 pre-shifted horizontal sub-pixel banks
;       (shifts 0..7 px), each column-major 16 cols x 72 B (64 rows + 8 wrap copy bytes)!
;       * During blanked boot, #C000..#CFFF (4,096 B) is reused as ZX0 unpack scratch
;         and #DC00..#DFFF (1,024 B) holds the raw 128x64 steam texture before shifting!
;   - b1s_evap_buf (408 B): unpacked 1x1-px Bayer-dithered evaporation dome rim masks
;   - Total Module RAM: ~9,660 B (leaves > 3,400 B free below #F380 incl. PSG music!)
;-----------------------------------------------

b1s_steam_banks:    ds virtual 9216 ; #C000..#E3FF: 8 shifts x 1,152 B (16 cols x 72 B!)
b1s_unpack_buf:     equ b1s_steam_banks          ; #C000..#CFFF (4,096 B boot ZX0 scratch)
b1s_tex_tmp:        equ b1s_steam_banks + #1c00  ; #DC00..#DFFF (1,024 B boot raw steam tex)

b1s_evap_buf:       ds virtual B1S_EVAP_RAW_LEN     ; 240 B rim tile evaporation masks
b1s_stage_buf:      ds virtual B1S_ACT_TILE_CNT * 8 ; 656 B pure-RAM staging buffer for atomic VBlank blast!

; Engine state:
b1s_frame_cnt:      ds virtual 1
b1s_frame_ready:    ds virtual 1
b1s_scroll_a:       ds virtual 1    ; 0..63 upward scroll Layer A (20 px/s = +1 every 3 frames)
b1s_scroll_a_div:   ds virtual 1    ; 0..2 divider for Layer A
b1s_scroll_b:       ds virtual 1    ; 0..63 upward scroll Layer B (30 px/s = +1 every 2 frames)
b1s_wave_a:         ds virtual 1    ; 0..255 sine sway phase Layer A
b1s_wave_b:         ds virtual 1    ; 0..255 counter-sway phase Layer B

; Per-row working variables (set once per tile row r=0..4):
b1s_cur_row_hi:     ds virtual 1    ; VRAM PG high byte (#09..#0D)
b1s_col_off_a:      ds virtual 1    ; horizontal byte offset for Layer A (0..15)
b1s_col_off_b:      ds virtual 1    ; horizontal byte offset for Layer B (0..15)
b1s_bank_a_L:       ds virtual 2    ; bank_a + ya_L (Left Red steam)
b1s_bank_a_R:       ds virtual 2    ; bank_a + ya_R (Right Blue steam)
b1s_bank_b_L:       ds virtual 2    ; bank_b + yb_L (Left Red steam)
b1s_bank_b_R:       ds virtual 2    ; bank_b + yb_R (Right Blue steam)
b1s_a_end_lo:       ds virtual 1    ; bank_a + 1,152 wrap limit lo
b1s_a_end_hi:       ds virtual 1    ; bank_a + 1,152 wrap limit hi
b1s_b_end_lo:       ds virtual 1    ; bank_b + 1,152 wrap limit lo
b1s_b_end_hi:       ds virtual 1    ; bank_b + 1,152 wrap limit hi
b1s_cur_entry:      ds virtual 1    ; raw schedule byte (bit 7 = rim flag)
b1s_stage_ptr:      ds virtual 2    ; saved staging buffer write ptr across new-run seek

b1s_isr_ram:        ds virtual 64
