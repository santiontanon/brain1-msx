;-----------------------------------------------
; ZX0 Boot-Init Overlay 8a: Solar Eclipse Stage 1 (org #C000)
;   Blanked Screen 1 setup, 6 VRAM volumetric ray banks, & 12 carved 3D Dodecahedron frames (#D8C0..#E63F)!
;-----------------------------------------------
DEMO_OVERLAY:   equ 1
EC_INIT_ONLY:   equ 1
    include "../common/constants.asm"
    include "../common/overlay-api.asm"

EC_NT0:         equ #1800
EC_NT1:         equ #1c00
EC_SAT:         equ #1b00
EC_CT:          equ #1f80
EC_SPG:         equ #3800
EC_RG1SAV:      equ #f3e0

    org OVL_EC_INIT_BASE
    jp ec_init_stage1               ; +0: OVL_EC_INIT1

    include "../effects/eclipse-init.asm"
    include "../data/eclipse-data.asm"

    org DEMO_EFFECT_RAM
    include "../effects/eclipse-ram.asm"
