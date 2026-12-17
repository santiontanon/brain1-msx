;-----------------------------------------------
; ZX0 Code Overlay 6: Full-Screen 60 FPS Screen 1 Bayer Plasma (org #DC00)
;   RAM vars: #C000..#DB0E (fields + 768 B NT + state; reuses demo_sin_table @ #4100!)
;-----------------------------------------------
DEMO_OVERLAY:   equ 1
    include "../common/constants.asm"
    include "../common/overlay-api.asm"

    org OVL_PLASMA_BASE
    jp plasma_init                  ; +0: OVL_PLASMA_INIT
    jp plasma_update                ; +3: OVL_PLASMA_UPDATE (sets plasma_frame_ready=1)
    jp plasma_vblank_blast          ; +6: OVL_PLASMA_PRESENT
    jp plasma_present_if_rdy        ; +9: OVL_PLASMA_PRESENT_IF_RDY (for 2-phase 60Hz vscroll + 30Hz plasma!)
    jp plasma_advance_phases        ; +12: OVL_PLASMA_ADVANCE (extra phase step for seamless 2x speed!)

plasma_present_if_rdy:
    ld a, (plasma_frame_ready)
    or a
    ret z
    xor a
    ld (plasma_frame_ready), a
    jp plasma_vblank_blast

    include "../effects/plasma.asm"

    org DEMO_EFFECT_RAM
    include "../effects/plasma-ram.asm"
