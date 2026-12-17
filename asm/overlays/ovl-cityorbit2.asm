;-----------------------------------------------
; ZX0 Code Overlay 10: 30 FPS True 1x1-Pixel 3D Orbiting Megacity (org #D300)
;   RAM vars: #C000..#D2DC (~4.7 KB -> 7,808 B overlay headroom below #F180!)
;-----------------------------------------------
DEMO_OVERLAY:   equ 1
    include "../common/constants.asm"
    include "../common/overlay-api.asm"

    org OVL_CO2_BASE
    jp co2_init                     ; +0: OVL_CO2_INIT
    jp co2_render_frame             ; +3: OVL_CO2_RENDER
    jp co2_vblank_present           ; +6: OVL_CO2_PRESENT

    include "../effects/cityorbit2.asm"
    include "../data/cityorbit2-data.asm"

    org DEMO_EFFECT_RAM
    include "../effects/cityorbit2-ram.asm"
