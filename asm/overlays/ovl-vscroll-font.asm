;-----------------------------------------------
; Shared ZX0 Font Asset: 40 x 16x16 2-Layer Beveled Font (art/vscroll-font.png -> 2,560 B raw, 721 B ZX0!)
;   Used directly by Scene 6 Vertical Scroller (unpacked to #E600..#EFFF), and reused later
;   by the Horizontal Scroller (Layer 2 bitmap + procedural color bands -> ZERO duplicate font bytes!).
;-----------------------------------------------
    org #e600
    include "../data/vscroll-font-data.asm"
