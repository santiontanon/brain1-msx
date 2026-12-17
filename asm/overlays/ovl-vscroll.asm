;-----------------------------------------------
; ZX0 Code Overlay 7: 60 Hz Vertical Sprite Scroller (org #E060, coexists with ovl-plasma @ #DC00!)
;   - Code + scrolltext: #E060..#E340 (~700 B raw -> ~410 B ZX0)
;   - RAM state:         #E380..#E42B (171 B, shares demo_sin_table @ #4100!)
;   - Shared font data:  #E600..#EFFF (2,560 B, unpacked from shared ovl-vscroll-font.zx0!)
;-----------------------------------------------
DEMO_OVERLAY:   equ 1
    include "../common/constants.asm"
    include "../common/overlay-api.asm"

VS_DEMO_BASE_X: equ 18              ; left-edge wave ribbon (sways smoothly x = 6..29 px!)
vs_font_data:   equ OVL_FONT_BASE   ; shared 40-glyph 2-layer font unpacked at #E600!

    org OVL_VSCROLL_BASE
    jp vs_init_demo                 ; +0: OVL_VS_INIT
    jp vs_update_ram                ; +3: OVL_VS_UPDATE
    jp vs_present_vblank            ; +6: OVL_VS_PRESENT
    jp vs_is_done                   ; +9: OVL_VS_IS_DONE (returns A = vs_done)

vs_init_demo:
    ld hl, vs_demo_text
    ld a, VS_DEMO_BASE_X
    jp vs_init

vs_is_done:
    ld a, (vs_done)
    ret

    include "../effects/vscroll.asm"

; Placeholder scrolltext (edit freely — A-Z, 0-9, ! ? . - and space; auto-exits cleanly after last glyph!):
vs_demo_text:
    db "IT IS GETTING HOT HERE...    3... 2... BRAIN 1!", 0

    org OVL_VSCROLL_RAM
    include "../effects/vscroll-ram.asm"
