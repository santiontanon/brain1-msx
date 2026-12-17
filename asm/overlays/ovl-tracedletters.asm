;-----------------------------------------------
; ZX0 RAM Code Overlay 0: "BRAIN GAMES PRESENTS" Vector Trace (org #C100)
;-----------------------------------------------
DEMO_OVERLAY: equ 1
    include "../common/constants.asm"
    include "../common/overlay-api.asm"

    org OVL_TL_BASE
    jp tl_init                      ; +0: OVL_TL_INIT
    jp tl_render_frame              ; +3: OVL_TL_RENDER
    jp tl_present_vblank            ; +6: OVL_TL_PRESENT

    include "../effects/tracedletters.asm"

    org DEMO_EFFECT_RAM
    include "../effects/tracedletters-ram.asm"
