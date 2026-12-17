;-----------------------------------------------
; ZX0 RAM Code Overlay 2: BRAIN 1 Living Red/Blue Steam Code + Schedules (org #E800)
;-----------------------------------------------
DEMO_OVERLAY:   equ 1
B1S_SCHED_ONLY: equ 1
    include "../common/constants.asm"
    include "../common/overlay-api.asm"

    org OVL_B1S_BASE
    jp b1s_init_white_with_steam    ; +0: OVL_B1S_INIT_WHITE (HL = ptr to 6-B art ptrs)
    jp b1s_render_frame             ; +3: OVL_B1S_RENDER
    jp b1s_present_vblank           ; +6: OVL_B1S_PRESENT

    include "../effects/brain1-steam.asm"
    include "../data/brain1-steam-data.asm"

    org DEMO_EFFECT_RAM
    include "../effects/brain1-steam-ram.asm"
