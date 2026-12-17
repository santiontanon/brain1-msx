;-----------------------------------------------
; ZX0 Boot-Init Overlay 5b: Blazing Sun Stage 2 (org #EA00)
;   Builds #D000..#DDFF tile LUT, #C000..#CFFF textures, then #EE00..#EFFF limb table LAST!
;-----------------------------------------------
DEMO_OVERLAY:   equ 1
SUN_INIT2_ONLY: equ 1
    include "../common/constants.asm"
    include "../common/overlay-api.asm"

    org OVL_SUN_INIT2_BASE
    jp sun_init_stage2              ; +0: OVL_SUN_INIT2_RUN

    include "../effects/sun-init2.asm"
    include "../data/sun-data.asm"

    org DEMO_EFFECT_RAM
    include "../effects/sun-ram.asm"
