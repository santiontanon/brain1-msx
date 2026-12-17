;-----------------------------------------------
; ZX0 RAM Code Overlay 3: Path A Morph ("A" -> Triangle -> 32 Dots, org #C500)
;-----------------------------------------------
DEMO_OVERLAY:           equ 1
B3P_STATIC_TILE_START:  equ 8       ; matches asm/data/brain3d3-logo.asm
    include "../common/constants.asm"
    include "../common/overlay-api.asm"

    org OVL_MA_BASE
    jp morph_a_run                  ; +0: OVL_MA_RUN

    include "../effects/morph_a.asm"

    org DEMO_EFFECT_RAM
    include "../effects/morph_a-ram.asm"
