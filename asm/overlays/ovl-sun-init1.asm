;-----------------------------------------------
; ZX0 Boot-Init Overlay 5a: Blazing Sun Stage 1 (org #C000)
;   Builds VRAM tileset & starfield NTs, #E000..#E9FF geometry + lanes, & #F000..#F0BB embers!
;-----------------------------------------------
DEMO_OVERLAY:   equ 1
SUN_INIT1_ONLY: equ 1
    include "../common/constants.asm"
    include "../common/overlay-api.asm"

SUN_PATTBL:     equ #0000
SUN_NT0:        equ #1800
SUN_NT1:        equ #1c00
SUN_SPRATR:     equ #1b00
SUN_CLRTBL:     equ #2000
SUN_SPRPAT:     equ #3800
SUN_BOX_X:      equ 6
SUN_BOX_Y:      equ 2
SUN_BOX_W:      equ 20
SUN_BOX_H:      equ 20
SUN_R_SUN2:     equ 22
SUN_R_SUN2_SQ:  equ 484
SUN_R_MAX2:     equ 36
SUN_R_MAX2_SQ:  equ 1296

    org OVL_SUN_INIT1_BASE
    jp sun_init_stage1_ram          ; +0: OVL_SUN_INIT1_RAM  (100% pure RAM!)
    jp sun_init_stage1_vram         ; +3: OVL_SUN_INIT1_VRAM (fast VRAM upload after screen blanks!)

    include "../effects/sun-init1.asm"
    include "../data/sun-data.asm"

    org DEMO_EFFECT_RAM
    include "../effects/sun-ram.asm"
