;-----------------------------------------------
; ZX0 Runtime Overlay 8b: Solar Eclipse Stage 2 + 60 FPS Runtime (org #E780)
;   Builds #C400..#D8BF LUTs & quad2px, runs 60 FPS 3-ch music-reactive eclipse + live smooth fade-out!
;-----------------------------------------------
DEMO_OVERLAY:   equ 1
EC_RUN_ONLY:    equ 1
    include "../common/constants.asm"
    include "../common/overlay-api.asm"

EC_NT0:         equ #1800
EC_NT1:         equ #1c00
EC_SAT:         equ #1b00
EC_CT:          equ #1f80
EC_SPG:         equ #3800
EC_RG1SAV:      equ #f3e0

    org OVL_EC_RUN_BASE
    jp ec_init_stage2               ; +0:  OVL_EC_INIT2
    jp ec_render_frame              ; +3:  OVL_EC_RENDER
    jp ec_vblank_present            ; +6:  OVL_EC_PRESENT
    jp ec_latch_music_peaks         ; +9:  OVL_EC_LATCH
    jp ec_set_fade_dim              ; +12: OVL_EC_SET_DIM (A = 0..5)

ec_set_fade_dim:
    ld (ec_fade_dim), a
    ret

    include "../effects/eclipse-runtime.asm"
    include "../data/eclipse-data.asm"

    org DEMO_EFFECT_RAM
    include "../effects/eclipse-ram.asm"

    org DEMO_GLOBAL_RAM
    include "../common/sound-ram.asm"
