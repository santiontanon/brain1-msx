;-----------------------------------------------
; ZX0 Stage 1 Boot Overlay 12a: MegaBrain2 Art Unpack + Shared 40-Glyph Font Extractor (org #E800)
;   Runs blanked at #E800..#ECxx (strictly above mb2_unpack_buf #CD00..#E4FF & font #E300..#E7FF!),
;   then Stage 2 runtime (ovl-megabrain2) unpacks right over #E800!
;-----------------------------------------------
DEMO_OVERLAY:   equ 1
    include "../common/constants.asm"
    include "../common/overlay-api.asm"

MB2_SAT_ADDR:       equ #1b00
MB2_SPG_ADDR:       equ #3800
MB2_HOLD_FRAMES:    equ 240         ; 4.0 seconds @ 60 Hz before bottom wipe begins!
MB2_SHARED_GLYPHS:  equ 40
MB_EDGE_CNT:        equ 33

    org OVL_MB2_BASE
    jp mb2_init                     ; +0: OVL_MB2_INIT (HL = 12-B ROM table [ct,pg,cld,msk,font,text])

    include "../effects/megabrain2-init.asm"

    org DEMO_EFFECT_RAM
    include "../effects/megabrain2-ram.asm"
