;-----------------------------------------------
; ZX0 Code Overlay 11: Full-Screen 256x192 JIT Halftone Rotozoomer (org #EB10)
;   RAM vars: #C000..#EB04 (8 KB tex + shl4 LUT + 768 B FB + JIT buffers -> 1,648 B below #F180!)
;-----------------------------------------------
DEMO_OVERLAY:   equ 1
    include "../common/constants.asm"
    include "../common/overlay-api.asm"

    org OVL_ROTO2_BASE
    jp roto2_init                   ; +0:  OVL_ROTO2_INIT (HL = 256-B packed texture in ROM!)
    jp roto2_update                 ; +3:  OVL_ROTO2_UPDATE
    jp roto2_vblank_blast_768       ; +6:  OVL_ROTO2_PRESENT
    jp roto2_ovl_active_pal         ; +9:  OVL_ROTO2_ACTIVE_PAL (-> HL=32-B pal, DE=VRAM CT; A!=0 freezes timer!)

; Return active palette source (HL) + VRAM Color Table target (DE). If A != 0, freeze mode timer!
roto2_ovl_active_pal:
    or a
    jr z, roto2_oap_nofreeze
    ld a, 255
    ld (roto2_mode_timer), a        ; prevent palette/style switch mid-fade!
roto2_oap_nofreeze:
    ld a, (roto2_pal_idx)
    rrca
    rrca
    rrca                            ; A = pal_idx * 32 (0, 32, 64, 96)
    ld e, a                         ; preserve before ADD_HL_A clobbers A!
    ld hl, roto2_pal_synthwave
    ADD_HL_A
    ld a, e
    add a, a                        ; A = pal_idx * 64 (0, #40, #80, #C0)
    ld d, ROTO2_CLRTBL_0 >> 8       ; #1F
    ld e, a                         ; DE = #1F00 + pal_idx * #40
    ret

    include "../effects/rotozoom2.asm"

    org DEMO_EFFECT_RAM
    include "../effects/rotozoom2-ram.asm"
