;-----------------------------------------------
; ZX0 Code Overlay 9: Sideways-Scrolling 80s Synthwave Neon Grid (org #D000)
;   RAM vars: #C000..#CF9F (~4.0 KB -> > 8 KB headroom for this ~1.9 KB overlay!)
;-----------------------------------------------
DEMO_OVERLAY:   equ 1
    include "../common/constants.asm"
    include "../common/overlay-api.asm"

    org OVL_P3_BASE
    jp parallax3_init               ; +0:  OVL_P3_INIT
    jp parallax3_update             ; +3:  OVL_P3_UPDATE
    jp parallax3_upload_hidden_namtbl ; +6: OVL_P3_UPLOAD
    jp parallax3_present            ; +9:  OVL_P3_PRESENT
    jp parallax3_map_spr_lut        ; +12: OVL_P3_MAP_SPR_LUT (IX = 16-B fade LUT -> dims 12 sparkles!)
    dw parallax3_color_table        ; +15: OVL_P3_CT_PTR (32-byte target CT address for fade_s1_apply_lut!)
    dw parallax3_spratr_buf         ; +17: OVL_P3_SAT_PTR (SAT base for ship_p3_step!)

; Map the 12 foreground sparkle colors from parallax3_spr_init_atr through 16-B fade LUT (IX):
parallax3_map_spr_lut:
    ld hl, parallax3_spr_init_atr + 3
    ld de, parallax3_spratr_buf + PARALLAX3_SHIP_SPR_OFF + 3
    ld b, PARALLAX3_NUM_SPRITES
p3_msl_lp:
    push bc
        ld a, (hl)                  ; original MSX1 sprite color (0..15)
        push hl
            push ix
            pop hl
            ADD_HL_A
            ld a, (hl)              ; mapped dimmed color!
        pop hl
        ld (de), a
        ld bc, 4
        add hl, bc
        ex de, hl
        add hl, bc
        ex de, hl
    pop bc
    djnz p3_msl_lp
    ret

    include "../effects/parallax3.asm"

    org DEMO_EFFECT_RAM
    include "../effects/parallax3-ram.asm"
