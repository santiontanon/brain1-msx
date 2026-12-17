;-----------------------------------------------
; ZX0 RAM Code Overlay 4: Tunnel8 Miss-First Dot Plotters (org #E800)
;-----------------------------------------------
DEMO_OVERLAY:   equ 1
T8_DR_RET:      equ OVL_T8D_DR_RET
T8_SQ_CALL1:    equ OVL_T8D_SQ_CALL1
    include "../common/constants.asm"
    include "../common/overlay-api.asm"

    org OVL_T8D_BASE
    jp t8_unocc_1x1                 ; +0:  OVL_T8D_UNOCC_1X1
    jp t8_occ_1x1                   ; +3:  OVL_T8D_OCC_1X1
    jp t8_unocc_2x2                 ; +6:  OVL_T8D_UNOCC_2X2
    jp t8_occ_2x2                   ; +9:  OVL_T8D_OCC_2X2
    jp t8_unocc_3x3                 ; +12: OVL_T8D_UNOCC_3X3
    jp t8_occ_3x3                   ; +15: OVL_T8D_OCC_3X3
    jp t8_pair_1x1                  ; +18: OVL_T8D_PAIR_1X1
    jp t8_pair_2x2                  ; +21: OVL_T8D_PAIR_2X2
    jp t8_pair_3x3                  ; +24: OVL_T8D_PAIR_3X3
    jp t8_sym_axial                 ; +27: OVL_T8D_SYM_AXIAL

    ; Fixed-offset runtime tables (+30, +50, +70, +134, +198 -> zero indirection!):
    include "../effects/tunnel8-tables.asm"
    include "../effects/tunnel8-dots.asm"

    org DEMO_EFFECT_RAM
    include "../effects/tunnel8-ram.asm"
