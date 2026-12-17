;-----------------------------------------------
; Plug-and-Play High-Res (1x1 px) Static "BRAIN" Logo Data for brain3d3
; Auto-generated from tile-aligned brain3d3-logo.png (0 = transparent tile).
;-----------------------------------------------

B3P_STATIC_TILE_START:  equ 8
B3P_STATIC_TILE_COUNT:  equ 36
B3P_DYN_TILE_START:     equ 48        ; 207 dynamic 3D tiles available!
B3P_STATIC_CLR_GROUPS:  equ 6

; Screen 1 Color Table attributes for groups 0 .. B3P_STATIC_CLR_GROUPS-1:
b3p_static_colors:
    db #f1, #f1, #f1, #f1, #f1, #f1

; Per-letter static stamp pointer table (B, R, A, I, N):
b3p_static_map_ptrs:
    dw b3p_smap_B
    dw b3p_smap_R
    dw b3p_smap_A
    dw b3p_smap_I
    dw b3p_smap_N

; Per-letter static tile stamps: db tx, ty, w_tiles, h_tiles, followed by w*h tile IDs (0=skip):
b3p_smap_B:
    db 7, 10, 3, 4
    db 8, 9, 10
    db 11, 12, 13
    db 14, 15, 16
    db 17, 18, 19
b3p_smap_R:
    db 11, 10, 3, 4
    db 8, 9, 10
    db 11, 12, 20
    db 14, 21, 22
    db 23, 24, 25
b3p_smap_A:
    db 15, 10, 3, 4
    db 26, 27, 28
    db 29, 30, 31
    db 32, 33, 34
    db 35, 36, 37
b3p_smap_I:
    db 19, 10, 1, 4
    db 27
    db 27
    db 27
    db 27
b3p_smap_N:
    db 21, 10, 3, 4
    db 27, 38, 39
    db 14, 40, 39
    db 23, 41, 42
    db 23, 43, 27

; Unique 1x1 static logo tile patterns (36 tiles x 8 B = 288 B):
b3p_static_patterns:
    db #ff, #ff, #ff, #ff, #ff, #ff, #ff, #fe    ; tid 8
    db #ff, #ff, #ff, #ff, #ff, #ff, #ff, #00    ; tid 9
    db #f0, #f8, #fc, #fe, #fe, #ff, #ff, #ff    ; tid 10
    db #fe, #fe, #fe, #fe, #fe, #ff, #ff, #ff    ; tid 11
    db #00, #00, #00, #00, #00, #ff, #ff, #ff    ; tid 12
    db #7f, #7f, #7f, #7f, #fe, #fe, #fc, #f8    ; tid 13
    db #ff, #ff, #ff, #ff, #fe, #fe, #fe, #fe    ; tid 14
    db #ff, #ff, #ff, #ff, #00, #00, #00, #00    ; tid 15
    db #f8, #fc, #fc, #fe, #fe, #7f, #7f, #7f    ; tid 16
    db #fe, #fe, #ff, #ff, #ff, #ff, #ff, #ff    ; tid 17
    db #00, #00, #ff, #ff, #ff, #ff, #ff, #ff    ; tid 18
    db #7f, #ff, #ff, #fe, #fe, #fc, #f8, #f0    ; tid 19
    db #7f, #7f, #7f, #7f, #ff, #fe, #fe, #fc    ; tid 20
    db #ff, #ff, #ff, #ff, #0f, #0f, #07, #07    ; tid 21
    db #f8, #e0, #c0, #c0, #e0, #e0, #f0, #f0    ; tid 22
    db #fe, #fe, #fe, #fe, #fe, #fe, #fe, #fe    ; tid 23
    db #03, #03, #01, #01, #00, #00, #00, #00    ; tid 24
    db #f8, #f8, #fc, #fc, #fe, #fe, #7f, #7f    ; tid 25
    db #00, #00, #01, #01, #01, #01, #03, #03    ; tid 26
    db #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff    ; tid 27
    db #00, #00, #80, #80, #80, #80, #c0, #c0    ; tid 28
    db #03, #03, #07, #07, #07, #07, #0f, #0f    ; tid 29
    db #ff, #ff, #ff, #ff, #e7, #e7, #c3, #c3    ; tid 30
    db #c0, #c0, #e0, #e0, #e0, #e0, #f0, #f0    ; tid 31
    db #0f, #0f, #1f, #1f, #1f, #1f, #3f, #3f    ; tid 32
    db #c3, #c3, #ff, #ff, #ff, #ff, #ff, #ff    ; tid 33
    db #f0, #f0, #f8, #f8, #f8, #f8, #fc, #fc    ; tid 34
    db #3f, #3f, #7f, #7f, #7f, #7f, #fe, #fe    ; tid 35
    db #ff, #81, #00, #00, #00, #00, #00, #00    ; tid 36
    db #fc, #fc, #fe, #fe, #fe, #fe, #7f, #7f    ; tid 37
    db #e0, #f0, #f0, #f8, #f8, #f8, #f8, #fc    ; tid 38
    db #7f, #7f, #7f, #7f, #7f, #7f, #7f, #7f    ; tid 39
    db #fc, #fc, #fc, #fe, #fe, #fe, #fe, #ff    ; tid 40
    db #ff, #7f, #7f, #7f, #7f, #3f, #3f, #3f    ; tid 41
    db #7f, #7f, #7f, #ff, #ff, #ff, #ff, #ff    ; tid 42
    db #3f, #1f, #1f, #1f, #1f, #0f, #0f, #07    ; tid 43
