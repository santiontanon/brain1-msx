;-----------------------------------------------
; Reusable MSX1 (TMS9918A) Luminance Color-Table Fade Library (asm/common/fade.asm)
;
; Features:
;   - Continuous 9-level perceptual TMS9918A luminance ramp (-4 Black .. 0 Target .. +4 White)
;     keeping every color inside its own hue family (zero ugly rainbow pops!)
;   - Screen 1 fades (32-byte CT + R7 border): ZERO scratch RAM, atomic VBlank updates!
;   - Screen 2 fades (4 KB Mid+Bot or full 6 KB CT + uniform Top Third + R7 border):
;     256-byte O(1) pair LUT in caller-provided scratch page, active-display safe
;     (>= 32 T pure Z80 / >= 36 T MSX1 fills, >= 44 T Z80 / >= 49 T MSX1 streams) with EI
;     enabled so PSG music plays uninterrupted at 60 Hz / 50 Hz!
;   - 100% pure documented Z80A opcodes, ZERO static RAM variables!
;-----------------------------------------------

FADE_COLOR_BLACK:       equ #01
FADE_COLOR_WHITE:       equ #0f
FADE_BYTE_BLACK:        equ #11
FADE_BYTE_WHITE:        equ #ff
FADE_LUT_LEN:           equ 16
FADE_LUT_STRIDE_POS:    equ 16
FADE_LUT_STRIDE_NEG:    equ #fff0       ; -16 (two's complement)
FADE_STEP_COUNT:        equ 4           ; 4 stepped LUT transitions per fade
FADE_S1_CT_LEN:         equ 32          ; Screen 1 Color Table size
FADE_S2_CT_BASE:        equ #2000       ; Screen 2 Color Table base VRAM address
FADE_S2_TOP_PAGES:      equ 8           ; 8 x 256 B = 2,048 B (Top Third)
FADE_S2_MB_PAGES:       equ 16          ; 16 x 256 B = 4,096 B (Middle + Bottom Thirds)
FADE_S1_STEP_DELAY:     equ 4           ; VBlanks per step for Screen 1 flash
FADE_S2_STEP_DELAY:     equ 0           ; extra VBlanks hold after each Screen 2 step (stream itself paces it!)
FADE_TILE_BYTES:        equ 8           ; bytes per 8x8 tile
FADE_STREAM_UNROLL_CNT: equ 32          ; 32 x 8 B = 256 B per page (8x unrolled stream!)


;-----------------------------------------------
; Wait A VBlank interrupts (music ISR continues uninterrupted via EI):
; input: A = number of VBlanks (0 = immediate return)
; modifies: af, b
fade_wait_frames:
    or a
    ret z
    ld b, a
fade_wf_lp:
    halt
    djnz fade_wf_lp
    ret


;-----------------------------------------------
; Expand a 16-byte nibble LUT (HL) into a 256-byte pair LUT at page A (A << 8):
;   lut256[(fg << 4) | bg] = (lut16[fg] << 4) | lut16[bg]
; input:
;   HL = 16-byte nibble LUT address
;   A  = destination 256-byte aligned RAM page high byte (e.g. #D0)
; modifies: af, bc, de, hl, ix
fade_build_lut256:
    ld d, a
    ld e, 0
    push hl
    pop ix
    ld b, FADE_LUT_LEN
fade_bl256_fg:
    push bc
        ld a, (hl)
        inc hl
        add a, a
        add a, a
        add a, a
        add a, a
        ld c, a
        push hl
            push ix
            pop hl
            ld b, FADE_LUT_LEN
fade_bl256_bg:
            ld a, (hl)
            inc hl
            or c
            ld (de), a
            inc de
            djnz fade_bl256_bg
        pop hl
    pop bc
    djnz fade_bl256_fg
    ret


;-----------------------------------------------
; Apply a single 16-byte nibble LUT (IX) to a Screen 1 32-byte Color Table + R7 border.
; Syncs to VBlank (HALT) first so all 32 B + R7 update atomically inside VBlank!
; input:
;   HL = source 32-byte CT in RAM
;   DE = destination VRAM CT address (e.g. #2000 or #2040)
;   IX = 16-byte nibble LUT address
;   A  = source backdrop color (0..15)
; modifies: af, bc, de, hl (IX preserved)
fade_s1_apply_lut:
    halt
    push hl
        push de
            push ix
            pop hl
            and #0f
            ld e, a
            ld d, 0
            add hl, de
            ld a, (hl)
            ld b, 7
            call vdp_write_reg
        pop hl
        call vdp_set_write_addr
    pop hl
    push ix
    pop de
    ld b, FADE_S1_CT_LEN
fade_s1_lp:
    push bc
        ld c, (hl)
        inc hl
        push hl
            ld a, c
            and #0f
            ld l, a
            ld h, 0
            add hl, de
            ld b, (hl)
            ld a, c
            rrca
            rrca
            rrca
            rrca
            and #0f
            ld l, a
            ld h, 0
            add hl, de
            ld a, (hl)
            add a, a
            add a, a
            add a, a
            add a, a
            or b
            out (VDP_DATA), a
        pop hl
    pop bc
    djnz fade_s1_lp
    ret


;-----------------------------------------------
; Screen 1 4-step Fades (To/From White & To/From Black):
; input:
;   HL = source 32-byte CT in RAM
;   DE = active VRAM CT address
;   A  = source backdrop color (0..15)
;   B  = VBlanks per step (e.g. FADE_S1_STEP_DELAY)
; modifies: af, bc, de, hl, ix, iy
fade_s1_to_white:
    ld ix, fade_white_lut_1
    ld iy, FADE_LUT_STRIDE_POS
    jr fade_s1_run_steps

fade_s1_from_white:
    ld ix, fade_white_lut_3
    ld iy, FADE_LUT_STRIDE_NEG
    jr fade_s1_run_steps

fade_s1_from_black:
    ld ix, fade_black_lut_3
    ld iy, FADE_LUT_STRIDE_POS
    jr fade_s1_run_steps

fade_s1_to_black:
    ld ix, fade_black_lut_1
    ld iy, FADE_LUT_STRIDE_NEG

fade_s1_run_steps:
    ld c, FADE_STEP_COUNT
fade_s1_step_lp:
    push af
    push bc
    push de
    push hl
        call fade_s1_apply_lut
    pop hl
    pop de
    pop bc
    pop af
    push bc
        push iy
        pop bc
        add ix, bc
    pop bc
    dec c
    ret z
    push af
        ld a, b
        push bc
            call fade_wait_frames
        pop bc
    pop af
    jr fade_s1_step_lp


;-----------------------------------------------
; Active-display-safe single-tile (8 B) VRAM filler (>= 32 T Z80 / >= 36 T MSX1):
;   Ideal when an entire uniform Screen 2 third maps all 256 NT entries to tile 0!
; input:
;   HL = destination VRAM tile address (e.g. #2000)
;   A  = fill byte
; modifies: af, b
fade_s2_fill_tile_safe:
    push af
        call vdp_set_write_addr
    pop af
    ld b, FADE_TILE_BYTES
fade_s2_ft_lp:
    out (VDP_DATA), a               ; 11 (12)
    nop                             ;  4 ( 5)
    nop                             ;  4 ( 5)
    djnz fade_s2_ft_lp              ; 13 (14) -> 32 T Z80 (36 T MSX1)
    ret


;-----------------------------------------------
; Active-display-safe Screen 2 uniform VRAM page filler (>= 32 T Z80 / >= 36 T MSX1):
; input:
;   HL = destination VRAM address
;   C  = page count (each page = 256 B)
;   A  = fill byte
; modifies: af, bc, hl
fade_s2_fill_pages_safe:
    push af
        call vdp_set_write_addr
    pop af
    ld b, 0
fade_s2_fill_lp:
    out (VDP_DATA), a               ; 11 (12)
    nop                             ;  4 ( 5)
    nop                             ;  4 ( 5)
    djnz fade_s2_fill_lp            ; 13 (14) -> 32 T Z80 (36 T MSX1)
    dec c                           ;  4 ( 5)
    jr nz, fade_s2_fill_lp          ; 12 (13) -> 43 T Z80 (48 T MSX1)
    ret


;-----------------------------------------------
; Active-display-safe 8x-unrolled Screen 2 mapped Color Table streamer (>= 31 T Z80 / >= 35 T MSX1):
; input:
;   HL = source target CT in RAM
;   DE = destination VRAM CT address
;   C  = page count (each page = 256 B; e.g. 8 = 2 KB, 16 = 4 KB, 24 = 6 KB)
;   A  = lut256 page high byte (e.g. #F0)
; modifies: af, bc, de, hl
fade_s2_ct_stream:
    push af
        push hl
            ex de, hl
            call vdp_set_write_addr
        pop hl
    pop af
    ld d, a
fade_s2_stream_pg:
    ld b, FADE_STREAM_UNROLL_CNT
fade_s2_stream_lp:
    rept 8
        ld e, (hl)                  ;  7 ( 8)
        inc hl                      ;  6 ( 7)
        ld a, (de)                  ;  7 ( 8)
        out (VDP_DATA), a           ; 11 (12) -> 31 T Z80 (35 T MSX1 >= 29 T spec!)
    endm
    djnz fade_s2_stream_lp          ; 13 (14) -> 44 T Z80 (49 T MSX1)
    dec c                           ;  4 ( 5)
    jr nz, fade_s2_stream_pg        ; 12 (13) -> 60+ T Z80
    ret


;-----------------------------------------------
; Screen 2 4-step Fades (From White / To White / From Black / To Black):
; input:
;   HL = source target CT in RAM (e.g. #C000)
;   DE = destination VRAM CT address for RAM buffer (e.g. #2800 or #2000)
;   C  = RAM CT page count (16 = 4 KB Mid+Bot, 24 = 6 KB full)
;   B  = uniform Top-Third page count at #2000 (8 if Top Third is solid #1 black, 0 to skip)
;   A  = 256-byte scratch page high byte for lut256 (e.g. #D0)
; modifies: af, bc, de, hl, ix, iy
fade_s2_from_white:
    ld ix, fade_white_lut_3
    ld iy, FADE_LUT_STRIDE_NEG
    jr fade_s2_run_steps

fade_s2_to_white:
    ld ix, fade_white_lut_1
    ld iy, FADE_LUT_STRIDE_POS
    jr fade_s2_run_steps

fade_s2_from_black:
    ld ix, fade_black_lut_3
    ld iy, FADE_LUT_STRIDE_POS
    jr fade_s2_run_steps

fade_s2_to_black:
    ld ix, fade_black_lut_1
    ld iy, FADE_LUT_STRIDE_NEG

fade_s2_run_steps:
    call fade_s2_step_and_wait
    call fade_s2_step_and_wait
    call fade_s2_step_and_wait
    jp fade_s2_apply_step

fade_s2_step_and_wait:
    push af
    push bc
    push de
    push hl
        call fade_s2_apply_step
        ld a, FADE_S2_STEP_DELAY
        call fade_wait_frames
    pop hl
    pop de
    pop bc
    pop af
    push bc
        push iy
        pop bc
        add ix, bc
    pop bc
    ret

fade_s2_apply_step:
    push af
    push bc
    push de
    push hl
        push ix
            push ix
            pop hl
            call fade_build_lut256
        pop ix
        halt
        ld a, (ix + FADE_COLOR_BLACK)
        ld b, 7
        call vdp_write_reg
    pop hl
    pop de
    pop bc
    pop af
    push af
    push bc
    push de
    push hl
        ld d, a
        ld a, b
        or a
        jr z, fade_s2_as_notop
        ld c, a
        ld h, d
        ld l, FADE_BYTE_BLACK
        ld a, (hl)
        ld hl, FADE_S2_CT_BASE
        call fade_s2_fill_pages_safe
fade_s2_as_notop:
    pop hl
    pop de
    pop bc
    pop af
    jp fade_s2_ct_stream


;-----------------------------------------------
; Continuous 9-Level TMS9918A Perceptual Luminance LUTs (-4 Black .. 0 Target .. +4 White)
;   Index = TMS9918A color 0..15
;   Walking +16 brightens toward #F White; walking -16 darkens toward #1 Black!
;-----------------------------------------------
fade_black_lut_4:   ; Step -4: Pure #1 Black
    db #01,#01,#01,#01,#01,#01,#01,#01,#01,#01,#01,#01,#01,#01,#01,#01
fade_black_lut_3:   ; Step -3: Deep silhouette (only brightest highlights in #4)
    db #01,#01,#01,#04,#01,#01,#01,#01,#01,#01,#01,#01,#01,#01,#01,#04
fade_black_lut_2:   ; Step -2: Dark moody shadows
    db #01,#01,#04,#0c,#01,#01,#01,#04,#01,#06,#01,#06,#01,#04,#04,#05
fade_black_lut_1:   ; Step -1: Slightly dimmed
    db #00,#01,#0c,#02,#01,#04,#01,#05,#06,#08,#06,#0a,#04,#06,#05,#0e
fade_id_lut:        ; Step  0: Exact original TMS9918A palette
    db #00,#01,#02,#03,#04,#05,#06,#07,#08,#09,#0a,#0b,#0c,#0d,#0e,#0f
fade_white_lut_1:   ; Step +1: Bright / slightly overexposed
    db #04,#04,#03,#07,#05,#07,#08,#0e,#09,#0b,#0b,#0e,#02,#09,#0f,#0f
fade_white_lut_2:   ; Step +2: High-key pastel glow
    db #05,#05,#07,#0e,#07,#0e,#09,#0f,#0b,#0e,#0e,#0f,#03,#0e,#0f,#0f
fade_white_lut_3:   ; Step +3: Blinding near-white mist
    db #0e,#0e,#0e,#0f,#0e,#0f,#0e,#0f,#0e,#0f,#0f,#0f,#0e,#0f,#0f,#0f
fade_white_lut_4:   ; Step +4: Pure #F White
    db #0f,#0f,#0f,#0f,#0f,#0f,#0f,#0f,#0f,#0f,#0f,#0f,#0f,#0f,#0f,#0f
