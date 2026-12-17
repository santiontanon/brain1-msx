;-----------------------------------------------
; ZX0 Boot-Init Overlay 4a: Tunnel8 LUTs, Perspective Scale Table & Dot Projector (org #C000)
;   Runs inside empty t8_pat_buf (#C000..#C7FF), initializes #CB00..#E7FF!
;-----------------------------------------------
DEMO_OVERLAY:   equ 1
    include "../common/constants.asm"
    include "../common/overlay-api.asm"

T8_SHAPE_TRI:           equ 0
T8_SHAPE_EMPTY:         equ #ff
T8_CENTER_X_DEMO:       equ 131
T8_CENTER_Y_DEMO:       equ 95
T8_RING0_Z:             equ 112
T8_Z_SPEED:             equ 3
T8_PAT_B:               equ #0800
T8_NAM_B:               equ #1c00
T8_CLR_B:               equ #1f40
t8_sym_axial:           equ OVL_T8D_SYM_AXIAL

    org OVL_T8I_BASE
    jp t8_init_demo                 ; +0: OVL_T8I_INIT

    include "../effects/tunnel8-init.asm"

    org DEMO_EFFECT_RAM
    include "../effects/tunnel8-ram.asm"
