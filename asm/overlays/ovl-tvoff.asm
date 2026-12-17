;-----------------------------------------------
; ZX0 Code Overlay 13: CRT "Switching the TV Off" Finale + PSG SFX (org #C000)
;   Runs directly over live Screen 2 MegaBrain image; full #C000..#F17F RAM is free!
;-----------------------------------------------
DEMO_OVERLAY:   equ 1
    include "../common/constants.asm"
    include "../common/overlay-api.asm"

    org OVL_TVOFF_BASE
    jp tvoff_entry                  ; +0: OVL_TVOFF_RUN (A = VBlanks/sec: 60 NTSC or 50 PAL)

tvoff_entry:
    ld (tvo_hz_vbs), a
    jp tvoff_run

    include "../effects/tvoff.asm"
