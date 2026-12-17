;-----------------------------------------------
; RAM variables for Parallax3 (Sideways-Scrolling 80s Neon Grid)
;-----------------------------------------------

PARALLAX3_SKY_ROWS:     equ 11          ; Rows 0..10 (sky + sun occlusion)
PARALLAX3_GRID_ROWS:    equ 12          ; Rows 12..23 (96px lower half)
PARALLAX3_NUM_BANKS:    equ 7           ; 7 Screen 1 Pattern Banks in 16 KB VRAM
PARALLAX3_NUM_SPRITES:  equ 12

; Upper-half Name Table RAM mirror (Rows 0..11 = 12 * 32 = 384 bytes)
parallax3_sky_namtbl:   ds virtual 384

; Pre-built Floor Name Tables for all 7 sideways-scroll banks (7 * 384 = 2,688 bytes)
parallax3_floor_namtbls: ds virtual PARALLAX3_NUM_BANKS * 384

; Hardware Sprite Attribute Table mirror:
;   In DEMO_INTEGRATED: 3 top-priority 16x16 side-view ship slots (0..2) + 12 sparkles (3..14) + #D0 = 61 B!
IFDEF DEMO_INTEGRATED
PARALLAX3_SHIP_SPR_OFF: equ 12          ; 3 ship sprites x 4 B before the 12 foreground sparkles
PARALLAX3_SAT_LEN:      equ ((PARALLAX3_NUM_SPRITES + 3) * 4) + 1
ELSE
PARALLAX3_SHIP_SPR_OFF: equ 0
PARALLAX3_SAT_LEN:      equ (PARALLAX3_NUM_SPRITES * 4) + 1
ENDIF
parallax3_spratr_buf:   ds virtual PARALLAX3_SAT_LEN

; Double-buffered Name Table page: 0 -> #1800 (Reg 2 = 6), 1 -> #1C00 (Reg 2 = 7)
parallax3_page:         ds virtual 1

; Current displayed bank (0..6), next bank to present (0..6), and frame divider
parallax3_bank_idx:     ds virtual 1
parallax3_next_bank:    ds virtual 1
parallax3_anim_cnt:     ds virtual 1

; Sky star rows state: 2 bytes per row (frac, int_px)
parallax3_sky_pos:      ds virtual PARALLAX3_SKY_ROWS * 2

; Foreground sprites state: 2 bytes per sprite (frac, x)
parallax3_spr_pos:      ds virtual PARALLAX3_NUM_SPRITES * 2

; --- Boot-time procedural generator scratchpad ---
; 64 upper-half tiles (tiles 0..63 = 512 bytes) copied into all 7 banks
parallax3_sky_pat_buf:  ds virtual 512

; Single-row tile canvas (32 tiles x 8 bytes = 256 bytes, tile-major)
parallax3_row_canvas:   ds virtual 256

; Generator working variables
parallax3_gen_bank:     ds virtual 1    ; current bank being generated (0..6)
parallax3_gen_bank_addr: ds virtual 2   ; current bank VRAM base address
parallax3_gen_rf:       ds virtual 1    ; right-half phase multiplier (0..6)
parallax3_gen_lf:       ds virtual 1    ; left-half phase multiplier (1..7)
parallax3_gen_u0:       ds virtual 2    ; current scanline unit step u_cur (8.8)
parallax3_gen_u1:       ds virtual 2    ; next scanline unit step u_nxt (8.8)
parallax3_gen_s0:       ds virtual 2    ; current scanline full period 7*u_cur (8.8)
parallax3_gen_s1:       ds virtual 2    ; next scanline full period 7*u_nxt (8.8)
parallax3_gen_off0:     ds virtual 2    ; current line offset at y (8.8)
parallax3_gen_off1:     ds virtual 2    ; current line offset at y+1 (8.8)
parallax3_gen_next_tid: ds virtual 1    ; next allocatable tile ID (64..255)
parallax3_gen_row_tid0: ds virtual 1    ; first tile ID allocated for current row
parallax3_gen_row_idx:  ds virtual 1    ; current floor row (0..11)
parallax3_gen_dy:       ds virtual 1    ; current scanline within row (0..7)
parallax3_gen_hmask:    ds virtual 1    ; static horizontal line mask for current row
parallax3_gen_nt_ptr:   ds virtual 2    ; pointer into parallax3_floor_namtbls
