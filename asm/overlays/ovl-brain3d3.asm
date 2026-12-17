;-----------------------------------------------
; ZX0 RAM Code Overlay 1: Brain3D3 (Fly-IN & Fly-OUT Keep-A, org #D600)
;-----------------------------------------------
DEMO_OVERLAY: equ 1
    include "../common/constants.asm"
    include "../common/overlay-api.asm"

    org OVL_B3P_BASE
    jp b3p_init_flyin               ; +0:  OVL_B3P_INIT_FLYIN
    jp b3p_init_flyout_keep_a       ; +3:  OVL_B3P_INIT_OUT_A
    jp b3p_update                   ; +6:  OVL_B3P_UPDATE
    jp b3p_upload_dirty_tiles       ; +9:  OVL_B3P_UPLOAD
    jp b3p_vblank_swap              ; +12: OVL_B3P_VBLANK_SWAP
    jp b3p_tick_60hz                ; +15: OVL_B3P_TICK_60HZ
    dw b3p_smap_A                   ; +18: OVL_B3P_SMAP_A_PTR (read by morph_a!)
    dw b3p_static_patterns          ; +20: OVL_B3P_PAT_PTR    (read by morph_a!)

    include "../effects/brain3d3.asm"
    include "../data/brain3d3-data.asm"
    include "../data/brain3d3-logo.asm"

    org DEMO_EFFECT_RAM
    include "../effects/brain3d3-ram.asm"
