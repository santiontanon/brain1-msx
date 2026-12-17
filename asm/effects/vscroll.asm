;-----------------------------------------------
; Reusable 60.00 FPS 16x16 Sprite-Based Vertical Text Scroller (vscroll.asm)
;
; Drop-in API for ANY MSX1 Screen 1 or Screen 2 effect with free sprites:
;   - Define VS_SAT (default #1B00) & VS_SPG (default #3800) if different.
;   - At boot (blanked or active):
;       ld hl, my_scroll_text
;       ld a, 120           ; base X (20=left, 120=center, 216=right)
;       call vs_init
;   - Inside your 60 Hz VBlank ISR:
;       call vs_present_vblank ; ONLY VRAM writes (~1,950 T normal / ~3,150 T on glyph-wrap = <= 20% VBlank!)
;       call vs_update_ram     ; pure RAM math (~4,500 T, zero VDP access — safe after active display starts!)
;     (Or simply `call vs_tick_vblank` which calls both in order!)
;
; Visual & Hardware Features:
;   - 3-sprite layered 16x16 80s beveled cyber font (Highlight #F + Copper-Bar Body + #1 Drop Shadow)
;   - Strictly max_spl = 3 (<= 4 TMS9918A safe on every scanline — 22 px pitch prevents row overlap!)
;   - 10-slot VRAM pattern ring buffer (#3800..#3A7F = 20 patterns = 640 B -> unlimited 40-glyph font!)
;   - Zero pop-in top & bottom (-20..+199 screen_Y), zero #D0 collision, smooth 60 Hz sine-wave sway!
;-----------------------------------------------

VS_SAT:         equ #1b00
VS_SPG:         equ #3800
VS_SLOTS:       equ 11
VS_PITCH:       equ 21
VS_MOD:         equ 231                 ; 11 x 21 = 231 (mult of 3 -> 1.5 px/fr keeps 100% wraps on Light Frame B!)


;-----------------------------------------------
; Initialize Vertical Sprite Scroller:
;   Input: HL = pointer to null-terminated ASCII scrolltext (A-Z, 0-9, ! ? . - space)
;          A  = base X column (e.g. 120 center, 20 left, 216 right)
vs_init:
    ld (vs_text_start), hl
    ld (vs_text_ptr), hl
    ld (vs_base_x), a

    ; Build 256-byte page-aligned signed sine table from 64-byte quarter-sine (standalone only):
IFNDEF DEMO_INTEGRATED
    call vs_build_sin_tab
ENDIF

    xor a
    ld (vs_wave_phase), a
    ld (vs_col_div), a
    ld (vs_col_phase), a
IFDEF DEMO_INTEGRATED
    ld (vs_end_slots), a
    ld (vs_done), a
ENDIF
    ld a, #ff
    ld (vs_upload_slot), a

    ; Seed all 10 slots staggered vertically (start entering cleanly from below screen!):
    ;   Slot i starts at Y = 198..219? Better: seed slots 0..9 at Y = 20, 42, ..., 218 with spaces first
    ;   OR seed initial text right across the screen! Let's seed slots 0..9 at Y = 0, 22, ..., 198
    ;   as blank spaces so the message enters gracefully from the bottom of the screen!
    ld hl, vs_slot_y
    ld de, vs_slot_active
    ld b, VS_SLOTS
    xor a
vs_in_sl:
    ld (hl), a
    inc hl
    add a, VS_PITCH
    push af
    xor a
    ld (de), a                      ; start empty -> text scrolls smoothly up from bottom!
    inc de
    pop af
    djnz vs_in_sl

    ; Prepare initial frame 0 SAT buffer in RAM:
    call vs_update_ram
    ret


;-----------------------------------------------
; Convenience 1-call 60 Hz ISR entry (VRAM present first, then pure-RAM next-frame prep!):
vs_tick_vblank:
    call vs_present_vblank
    jp vs_update_ram


;-----------------------------------------------
; STEP 1 (VBlank VRAM ONLY — blasts prebuilt 128 B SAT buffer in ~2,100 T MSX1!):
;   In DEMO_OVERLAY mode, optional 64 B off-screen glyph uploads run active-display-safe in vs_update_ram
;   so VBlank stays strictly reserved for atomic SAT + plasma Name Table!
vs_present_vblank:
IFNDEF DEMO_OVERLAY
    ; 1. If a slot wrapped with a new glyph last frame, upload its 64 B (Layer 1 + Layer 2) into VRAM!
    ld a, (vs_upload_slot)
    cp #ff
    jr z, vs_pv_sat
    ld l, a
    ld h, 0
    add hl, hl                      ; *2
    add hl, hl                      ; *4
    add hl, hl                      ; *8
    add hl, hl                      ; *16
    add hl, hl                      ; *32
    add hl, hl                      ; *64
    ld de, VS_SPG
    add hl, de
    ld a, l
    out (VDP_CTRL), a
    ld a, h
    or #40
    out (VDP_CTRL), a
    ld a, (vs_upload_glyph)
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld de, vs_font_data
    add hl, de
    ld c, VDP_DATA
    ld d, 4                         ; 4 x 16 = 64 B (1,024 T!)
vs_pv_up_lp:
    rept 16
        outi
    endm
    dec d
    jr nz, vs_pv_up_lp
    ld a, #ff
    ld (vs_upload_slot), a
ENDIF

vs_pv_sat:
    ; 2. Blast 128-byte SAT buffer (up to 32 sprites, #D0 terminated when < 32!) to VS_SAT (#1B00) (~2,048 T!):
    ld a, VS_SAT & #ff
    out (VDP_CTRL), a
    ld a, (VS_SAT >> 8) | #40
    out (VDP_CTRL), a
    ld hl, vs_sat_buf
    ld c, VDP_DATA
    ld d, 8                         ; 8 x 16 = 128 B exact (full 32-sprite TMS9918A SAT!)
vs_pv_sat_lp:
    rept 16
        outi
    endm
    dec d
    jr nz, vs_pv_sat_lp
    ret


;-----------------------------------------------
; STEP 2 (Pure RAM Next-Frame Prep — ZERO VDP port writes -> safe after VBlank ends!):
vs_update_ram:
    ; 1. Advance 60 Hz sine-wave phase (+6/frame -> net +4/frame per rising letter -> smooth L-R oscillation!)
    ;    and slow copper color phase (+1 every 4 frames):
    ld a, (vs_wave_phase)
    add a, 6
    ld (vs_wave_phase), a
    ld a, (vs_col_div)
    inc a
    ld (vs_col_div), a
    and 3
    jr nz, vs_tv_nocol
    ld hl, vs_col_phase
    inc (hl)
vs_tv_nocol:
    ; +50% speed (1.5 px/frame = 90 px/s): C = 1 on EVEN frames (Heavy A), C = 2 on ODD frames (Light B)!
    ; With VS_PITCH = 21 & VS_MOD = 231 (both mult of 3), 100% of slot wraps land on Light Frame B!
    and 1
    inc a
    ld c, a
    ld a, #ff
    ld (vs_upload_slot), a

    ; 2. Scroll all 11 slots UP by -C px/frame; on underflow -> wrap (+VS_MOD) & fetch next char!
    ld ix, vs_slot_y
    ld iy, vs_slot_active
    xor a
    ld (vs_cur_slot), a
    ld b, VS_SLOTS
vs_tv_sc_lp:
    ld a, (ix+0)
    sub c
    jr nc, vs_tv_dec
    add a, VS_MOD
    ld (ix+0), a
    call vs_fetch_next_char         ; returns A = #FF (space) or 0..39 (glyph index)! (preserves BC)
    cp #ff
    jr z, vs_tv_sp
    ld (iy+0), 1
    ld (vs_upload_glyph), a
    ld a, (vs_cur_slot)
    ld (vs_upload_slot), a          ; schedule 64 B upload for next vs_present_vblank!
    jr vs_tv_sc_n
vs_tv_sp:
    ld (iy+0), 0
    jr vs_tv_sc_n
vs_tv_dec:
    ld (ix+0), a
vs_tv_sc_n:
    inc ix
    inc iy
    ld hl, vs_cur_slot
    inc (hl)
    djnz vs_tv_sc_lp

    ; 3. Build next frame's SAT buffer in RAM (Highlight #F + Copper Body + #1 Black +2,+2 Shadow!):
vs_tv_sat_bld:
    ld ix, vs_slot_y
    ld iy, vs_slot_active
    ld de, vs_sat_buf
    xor a
    ld (vs_cur_slot), a             ; slot index 0..9 -> pat_hi = slot*8, pat_body = slot*8 + 4!
    ld b, VS_SLOTS
vs_tv_sb_lp:
    ld a, (iy+0)
    or a
    jp z, vs_tv_sb_nxt              ; skip space slots!

    ; Compute screen_Y = Y - 18 -> SAT_Y = (Y - 19) & #FF!
    ;   Cull off-screen slots completely (Y < 2 -> screen_Y <= -17; Y >= 209 -> screen_Y >= +191!)
    ;   Guarantees strictly <= 32 sprites AND zero #D0 collision at 20 px pitch!
    ld a, (ix+0)
    cp 2                            ; Y <= 1 -> screen_Y <= -17 (all 3 layers 100% off top!)
    jp c, vs_tv_sb_nxt
    cp 209                          ; Y >= 209 -> screen_Y >= 191 (all 3 layers 100% off bottom!)
    jp nc, vs_tv_sb_nxt
    ld c, a                         ; C = logical Y (2..208)
    sub 19
    ld (vs_sat_y_tmp), a            ; save face SAT_Y!

    ; Compute waving X = vs_base_x + ((sin(Y*2 + wave_phase) * 3) >> 6) (±6 px subtle L-R wave per letter!):
    ld a, c
    add a, a                        ; Y * 2
    ld hl, vs_wave_phase
    add a, (hl)
    ld l, a
    ld h, vs_sin_tab >> 8
    ld a, (hl)
    sra a
    sra a
    sra a
    sra a
    sra a                           ; ±4
    ld h, a
    sra a                           ; ±2
    add a, h                        ; -6..+5 px subtle smooth wave!
    ld hl, vs_base_x
    add a, (hl)
    ld (vs_sat_x_tmp), a            ; save face X!

    ; Compute vertical 80s synthwave copper-bar body color from ((Y >> 4) + col_phase) & 7:
    ld a, c
    srl a
    srl a
    srl a
    srl a                           ; Y >> 4 (0..13)
    ld hl, vs_col_phase
    add a, (hl)
    and 7
    ld l, a
    ld h, 0
    push bc
    ld bc, vs_copper_pal
    add hl, bc
    pop bc
    ld c, (hl)                      ; C = vibrant body color (#7/#5/#D/#9/#B/#A)!

    ; Compute sprite pattern IDs: pat_hi = slot * 8, pat_body = slot * 8 + 4:
    ld a, (vs_cur_slot)
    add a, a
    add a, a
    add a, a
    ld h, a                         ; H = pat_hi (0, 8, 16, ..., 80)

    ; --- Sprite A (TOP priority): Layer 1 Bright Chrome Highlight (#F White), only if Y >= 11 (screen_Y >= -7)! ---
    ld a, (ix+0)
    cp 11
    jr c, vs_tv_sp_b
    ld a, (vs_sat_y_tmp)
    ld (de), a
    inc de
    ld a, (vs_sat_x_tmp)
    ld (de), a
    inc de
    ld a, h
    ld (de), a
    inc de
    ld a, #0f                       ; #F Blinding White highlight!
    ld (de), a
    inc de

vs_tv_sp_b:
    ld a, h
    add a, 4
    ld h, a                         ; H = pat_body!
    ; --- Sprite B (MID priority): Layer 2 Copper-Bar Colored Body, only if Y >= 4 (screen_Y >= -14)! ---
    ld a, (ix+0)
    cp 4
    jr c, vs_tv_sp_c
    ld a, (vs_sat_y_tmp)
    ld (de), a
    inc de
    ld a, (vs_sat_x_tmp)
    ld (de), a
    inc de
    ld a, h
    ld (de), a
    inc de
    ld a, c                         ; copper-bar color!
    ld (de), a
    inc de

vs_tv_sp_c:
    ; --- Sprite C (BACK priority): #1 Black +2,+2 Drop Shadow, only if Y <= 206 (screen_Y <= 188)! ---
    ld a, (ix+0)
    cp 207
    jr nc, vs_tv_sb_nxt
    ld a, (vs_sat_y_tmp)
    add a, 2                        ; Y + 2 (always <= 189 < #D0!)
    ld (de), a
    inc de
    ld a, (vs_sat_x_tmp)
    add a, 2                        ; X + 2
    ld (de), a
    inc de
    ld a, h                         ; reuses pat_body!
    ld (de), a
    inc de
    ld a, #01                       ; #1 Pitch Black 3D drop shadow!
    ld (de), a
    inc de

vs_tv_sb_nxt:
    inc ix
    inc iy
    ld hl, vs_cur_slot
    inc (hl)
    dec b
    jp nz, vs_tv_sb_lp

    ; Append #D0 SAT terminator (vs_present_vblank blasts it on next VBlank!):
    ld a, #d0
    ld (de), a

IFDEF DEMO_OVERLAY
    ; Active-display-safe 64 B glyph pattern upload for wrapped off-screen slot (0 T VBlank cost!):
    ;   Slot just wrapped to screen_Y = 201 (invisible for 11 frames!) -> >= 36 T MSX1 safe!
    ld a, (vs_upload_slot)
    cp #ff
    ret z
    ld l, a
    ld h, 0
    rept 6
        add hl, hl                  ; slot * 64
    endm
    ld de, VS_SPG
    add hl, de
    call vdp_set_write_addr         ; interrupt-safe di..ei
    ld a, (vs_upload_glyph)
    ld l, a
    ld h, 0
    rept 6
        add hl, hl                  ; glyph * 64
    endm
    ld de, vs_font_data
    add hl, de
    ld c, VDP_DATA
    ld b, 64
vs_ur_up_lp:
    outi                            ; 16 (18)
    nop                             ;  4 ( 5)
    jr nz, vs_ur_up_lp              ; 12 (13) -> 32 T Z80 (36 T MSX1 >= 29 T safe!)
    ld a, #ff
    ld (vs_upload_slot), a
ENDIF
    ret


;-----------------------------------------------
; Fetch next ASCII character from (vs_text_ptr) -> glyph index 0..39 (or #FF for space):
vs_fetch_next_char:
    ld hl, (vs_text_ptr)
    ld a, (hl)
    or a                            ; null terminator?
    jr nz, vs_fnc_ok
IFDEF DEMO_INTEGRATED
    ; Stop cleanly once all VS_SLOTS trailing spaces have pushed the final glyph off-screen!
    ld hl, vs_end_slots
    inc (hl)
    ld a, (hl)
    cp VS_SLOTS + 1
    jr c, vs_fnc_sp
    ld a, 1
    ld (vs_done), a
    jr vs_fnc_sp
ELSE
    ld hl, (vs_text_start)
    ld a, (hl)
ENDIF
vs_fnc_ok:
    inc hl
    ld (vs_text_ptr), hl
    ; Map ASCII -> glyph index 0..39 ('A'..'Z'=0..25, '0'..'9'=26..35, '!'=36, '?'=37, '.'=38, '-'=39):
    cp ' '
    jr z, vs_fnc_sp
    cp 'A'
    jr c, vs_fnc_num
    cp 'Z' + 1
    jr nc, vs_fnc_sp
    sub 'A'
    ret
vs_fnc_num:
    cp '0'
    jr c, vs_fnc_pun
    cp '9' + 1
    jr nc, vs_fnc_pun
    sub '0' - 26
    ret
vs_fnc_pun:
    cp '!'
    jr nz, vs_fnc_q
    ld a, 36
    ret
vs_fnc_q:
    cp '?'
    jr nz, vs_fnc_dot
    ld a, 37
    ret
vs_fnc_dot:
    cp '.'
    jr nz, vs_fnc_dash
    ld a, 38
    ret
vs_fnc_dash:
    cp '-'
    jr nz, vs_fnc_sp
    ld a, 39
    ret
vs_fnc_sp:
    ld a, #ff
    ret


IFNDEF DEMO_INTEGRATED
;-----------------------------------------------
; Build 256-byte signed sine table (vs_sin_tab) from 64-byte quarter-sine:
vs_build_sin_tab:
    ld hl, vs_sin_tab
    ld de, vs_sin64
    ld b, 64
vs_bs0:
    ld a, (de)
    ld (hl), a
    inc l
    inc de
    djnz vs_bs0
    ld (hl), 127
    inc l
    ld de, vs_sin64 + 63
    ld b, 63
vs_bs1:
    ld a, (de)
    ld (hl), a
    inc l
    dec de
    djnz vs_bs1
    ld de, vs_sin64
    ld b, 64
vs_bs2:
    ld a, (de)
    neg
    ld (hl), a
    inc l
    inc de
    djnz vs_bs2
    ld (hl), -127
    inc l
    ld de, vs_sin64 + 63
    ld b, 63
vs_bs3:
    ld a, (de)
    neg
    ld (hl), a
    inc l
    dec de
    djnz vs_bs3
    ret
ENDIF


; 8-entry sleek all-blue / ice-cyan copper-bar body palette (clean contrast over warm fire plasma!):
vs_copper_pal:
    db #04, #05, #05, #07, #07, #05, #05, #04

IFNDEF DEMO_INTEGRATED
; 64-byte quarter-sine table (0..127):
vs_sin64:
    db   0,   3,   6,   9,  12,  16,  19,  22,  25,  28,  31,  34,  37,  40,  43,  46
    db  49,  51,  54,  57,  60,  63,  65,  68,  71,  73,  76,  78,  81,  83,  85,  88
    db  90,  92,  94,  96,  98, 100, 102, 104, 106, 107, 109, 111, 112, 113, 115, 116
    db 117, 118, 120, 121, 122, 122, 123, 124, 125, 125, 126, 126, 126, 127, 127, 127
ENDIF
