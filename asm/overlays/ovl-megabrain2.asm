;-----------------------------------------------
; ZX0 Stage 2 Runtime Overlay 12b: 60 FPS MegaBrain + Wipe + Sine Copper Scroller (org #E800)
;   RAM vars + shared Layer-2 font: #C000..#E7FF -> #E800..#F17F (2,432 B runtime space!)
;-----------------------------------------------
DEMO_OVERLAY:   equ 1
MB_TABLES_ONLY: equ 1
    include "../common/constants.asm"
    include "../common/overlay-api.asm"

    org OVL_MB2_BASE
    jp mb2_paint_init_clouds        ; +0: OVL_MB2_PAINT_CLOUDS (paints initial 13 sky rows blanked!)
    jp mb2_render_frame             ; +3: OVL_MB2_RENDER  (A = latched PSG retriggers)
    jp mb2_present_vblank           ; +6: OVL_MB2_PRESENT (atomic VBlank SAT + NT + lights + 20-col PG)
    jp mb2_is_done                  ; +9: OVL_MB2_IS_DONE (-> A = 1 once scrolltext finishes!)

mb2_paint_init_clouds:
    xor a
mb2_pic_lp:
    push af
    call mb2_upload_cloud_row
    pop af
    inc a
    cp 13
    jr nz, mb2_pic_lp
    ret

mb2_is_done:
    ld a, (mb2_sc_done)
    cp 1                            ; 0 = scrolling, 33..2 = flushing off left edge, 1 = DONE!
    ld a, 0
    ret nz
    inc a
    ret

    include "../effects/megabrain2.asm"
    include "../data/megabrain-data.asm"

    org DEMO_EFFECT_RAM
    include "../effects/megabrain2-ram.asm"
