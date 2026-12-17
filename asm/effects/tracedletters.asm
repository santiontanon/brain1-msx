;-----------------------------------------------
; 60.00 FPS Vector-Traced "BRAIN GAMES PRESENTS" Intro (tracedletters.asm)
;   Inspired by Santi's original Triton state-braingames.asm, upgraded to:
;     - Trace BOTH "BRAIN GAMES" (Rows 9..10, White #F1) & "PRESENTS" (Rows 12..13, Cyan #71)
;     - 72-pixel glowing laser comet trail + glittering 16x16 laser-tip starburst sprite (1/32 spr)
;     - Zero BIOS RDVRM/WRTVRM calls: direct >= 31 T TMS9918A-safe VRAM read-modify-write
;     - 100% locked 60.00 FPS NTSC (1/1) & 50.00 FPS PAL (1/1)
;     - Tiny footprint: ~0.9 KB ROM, ~90 B RAM, 100% universal MSX1 Screen 2!
;-----------------------------------------------

TL_SAT_ADDR:        equ #1b00
TL_SPG_ADDR:        equ #3800
TL_CT_BG_ADDR:      equ #2900       ; Rows 9..10 Color Table (512 B = "BRAIN GAMES")
TL_CT_PR_ADDR:      equ #2c00       ; Rows 12..13 Color Table (512 B = "PRESENTS")
TL_CT_BG_COL:       equ #f1         ; White on Black for "BRAIN GAMES"
TL_CT_PR_COL:       equ #71         ; Electric Cyan on Black for "PRESENTS"

TL_TRAIL_LEN:       equ 72          ; glowing laser trail length in pixels
TL_TRACE_SPEED:     equ 4           ; pixels traced per 60 Hz frame (~2.9s full trace!)


;-----------------------------------------------
; Initialize Traced Letters Effect (call while display is blanked!):
tl_init:
    ; 1. Program 1-to-1 identity Name Table (#1800..#1AFF: 0..255 x 3 thirds):
    ld hl, #1800
    call tl_vdp_addr_init
    ld c, 3
tl_in_nt_th:
    xor a
    ld b, 0
tl_in_nt_lp:
    out (VDP_DATA), a
    inc a
    djnz tl_in_nt_lp
    dec c
    jr nz, tl_in_nt_th

    ; 2. Clear full Pattern Table (#0000..#17FF = #00):
    ld hl, #0000
    call tl_vdp_addr_init
    xor a
    ld de, 6144
    call tl_fill_vram_init

    ; 3. Clear full Color Table (#2000..#37FF = #11 pure black) & seed trace row colors while blanked:
    ld hl, #2000
    call tl_vdp_addr_init
    ld a, #11
    ld de, 6144
    call tl_fill_vram_init

    ld hl, TL_CT_BG_ADDR
    call tl_vdp_addr_init
    ld a, TL_CT_BG_COL
    ld de, 512
    call tl_fill_vram_init

    ld hl, TL_CT_PR_ADDR
    call tl_vdp_addr_init
    ld a, TL_CT_PR_COL
    ld de, 512
    call tl_fill_vram_init

    ; 4. Upload 2 alternating 16x16 laser-tip starburst sprite patterns (64 B @ #3800):
    ld hl, TL_SPG_ADDR
    call tl_vdp_addr_init
    ld hl, tl_spark_pats
    ld c, VDP_DATA
    ld b, 64
tl_in_spg:
    outi
    jr nz, tl_in_spg

    ; 5. Hide sprites initially & start laser trace:
    ld hl, TL_SAT_ADDR
    call tl_vdp_addr_init
    ld a, #d0
    out (VDP_DATA), a
    ld (tl_sat_buf), a

    xor a
    ld (tl_frame_cnt), a
    ld (tl_frame_ready), a
    ld (tl_done), a
    jp tl_start_trace


tl_start_trace:
    ; Initialize lead tracer (line1) & tail eraser (line2, lagging TL_TRAIL_LEN pixels):
    ld hl, tl_vector_lines
    ld (tl_line1_ptr), hl
    ld ix, tl_line1_state
    call tl_line_start

    ld hl, tl_vector_lines
    ld (tl_line2_ptr), hl
    ld ix, tl_line2_state
    call tl_line_start

    ld a, TL_TRAIL_LEN
    ld (tl_line2_delay), a
    ret


tl_vdp_addr_init:
    ld a, l
    out (VDP_CTRL), a
    ld a, h
    or #40
    out (VDP_CTRL), a
    ret

tl_fill_vram_init:
    ld b, a
tl_fvi_lp:
    ld a, b
    out (VDP_DATA), a
    dec de
    ld a, d
    or e
    jr nz, tl_fvi_lp
    ret


;-----------------------------------------------
; Active-Display 60.00 FPS Laser-Trace Renderer ("BRAIN GAMES" + "PRESENTS"):
tl_render_frame:
    ld hl, tl_frame_cnt
    inc (hl)

    ld b, TL_TRACE_SPEED
tl_p0_step_lp:
    push bc
    call tl_trace_one_pixel
    pop bc
    jr nz, tl_p0_done               ; NZ = both lead tracer & tail eraser completely finished!
    djnz tl_p0_step_lp

    ; Position glittering 16x16 laser spark sprite on lead tracer tip (hide once lead finishes!):
    ld hl, (tl_line1_ptr)
    ld a, (hl)
    cp #ff
    jr z, tl_p0_hide_spr
    ld ix, tl_line1_state
    ld a, (ix+2)                    ; y
    sub 9                           ; center 16x16 sprite on (x, y), MSX Y = y - 1
    ld (tl_sat_buf + 0), a
    ld a, (tl_frame_cnt)
    and 1
    ld d, #0f                       ; White #F / Electric Cyan #7 spark flicker
    jr nz, tl_p0_spcol
    ld d, #07
tl_p0_spcol:
    ld a, (ix+0)                    ; x (0..255)
    sub 8
    jr nc, tl_p0_spx_ok
    add a, 32                       ; x < 8 -> use TMS9918A Early Clock (-32 px) for clean left-edge entry!
    set 7, d
tl_p0_spx_ok:
    ld (tl_sat_buf + 1), a
    ld a, (tl_frame_cnt)
    and 2
    add a, a                        ; pat 0 or pat 4 (alternating crisp starburst every 2 frames!)
    ld (tl_sat_buf + 2), a
    ld a, d
    ld (tl_sat_buf + 3), a
    ld a, #d0
    ld (tl_sat_buf + 4), a
    ret

tl_p0_hide_spr:
    ld a, #d0
    ld (tl_sat_buf + 0), a
    ret

tl_p0_done:
    ; Entire trace finished & cleanly erased! Hide spark, signal scene done, & reset for standalone loop:
    ld a, #d0
    ld (tl_sat_buf + 0), a
    ld a, 1
    ld (tl_done), a
    jp tl_start_trace


;-----------------------------------------------
; Advance Dual Bresenham Cursors by 1 Pixel (Lead Tracer + Delayed Tail Eraser):
;   Returns: Z = still tracing, NZ = complete!
tl_trace_one_pixel:
    ld hl, (tl_line1_ptr)
    ld a, (hl)
    cp #ff
    jr z, tl_top_l1_done
    ld ix, tl_line1_state
    ld c, (ix+0)
    ld b, (ix+2)
    call tl_set_pixel
    call tl_line_next_pixel
    jr nz, tl_top_l1_ok
    ld hl, (tl_line1_ptr)
    ld bc, 4
    add hl, bc
    ld (tl_line1_ptr), hl
    ld a, (hl)
    cp #ff
    call nz, tl_line_start
tl_top_l1_ok:
    ld hl, tl_line2_delay
    ld a, (hl)
    or a
    jr z, tl_top_l2_draw
    cp #ff
    jr z, tl_top_cont               ; #FF = tail eraser disabled (Phase 1 silent redraw!)
    dec (hl)
    jr tl_top_cont

tl_top_l2_draw:
    ld hl, (tl_line2_ptr)
    ld a, (hl)
    cp #ff
    jr z, tl_top_all_done
    ld ix, tl_line2_state
    ld c, (ix+0)
    ld b, (ix+2)
    call tl_clr_pixel
    call tl_line_next_pixel
    jr nz, tl_top_cont
    ld hl, (tl_line2_ptr)
    ld bc, 4
    add hl, bc
    ld (tl_line2_ptr), hl
    ld a, (hl)
    cp #ff
    call nz, tl_line_start
tl_top_cont:
    xor a                           ; Z = ongoing
    ret

tl_top_l1_done:
    ld a, (tl_line2_delay)
    cp #ff
    jr nz, tl_top_l1_ok             ; keep running tail eraser until it catches up!
tl_top_all_done:
    or 1                            ; NZ = done!
    ret


;-----------------------------------------------
; Bresenham Line Stepper (adapted cleanly from Triton state-braingames.asm):
;   Input: HL = ptr to 4 bytes (x1, x2, y1, y2), IX = 7-byte line state
tl_line_start:
    ld a, (hl)
    ld (ix+0), a                    ; x1
    inc hl
    sub (hl)
    jr nc, tl_ls_dxp
    neg
tl_ls_dxp:
    ld (ix+4), a                    ; |x1 - x2|
    ld a, (hl)
    ld (ix+1), a                    ; x2
    inc hl
    ld a, (hl)
    ld (ix+2), a                    ; y1
    inc hl
    sub (hl)
    jr nc, tl_ls_dyp
    neg
tl_ls_dyp:
    ld (ix+5), a                    ; |y1 - y2|
    ld a, (hl)
    ld (ix+3), a                    ; y2
    ld (ix+6), 0                    ; error = 0
    ret

; Advance IX line state by 1 pixel; returns Z = reached endpoint, NZ = ongoing:
tl_line_next_pixel:
    ld a, (ix+0)
    cp (ix+1)
    jr nz, tl_lnp_go
    ld a, (ix+2)
    cp (ix+3)
    ret z
tl_lnp_go:
    ld a, (ix+4)
    cp (ix+5)
    jr c, tl_lnp_vert

    ; Horizontal major:
    ld a, (ix+0)
    cp (ix+1)
    jr c, tl_lnp_ix
    dec (ix+0)
    jr tl_lnp_xd
tl_lnp_ix:
    inc (ix+0)
tl_lnp_xd:
    ld a, (ix+6)
    add a, (ix+5)
    cp (ix+4)
    jr c, tl_lnp_nc
    sub (ix+4)
    ld (ix+6), a
    ld a, (ix+2)
    cp (ix+3)
    jr c, tl_lnp_iy
    dec (ix+2)
    or 1
    ret
tl_lnp_iy:
    inc (ix+2)
    or 1
    ret
tl_lnp_nc:
    ld (ix+6), a
    or 1
    ret

tl_lnp_vert:
    ; Vertical major:
    ld a, (ix+2)
    cp (ix+3)
    jr c, tl_lnp_viy
    dec (ix+2)
    jr tl_lnp_vd
tl_lnp_viy:
    inc (ix+2)
tl_lnp_vd:
    ld a, (ix+6)
    add a, (ix+4)
    cp (ix+5)
    jr c, tl_lnp_nc
    sub (ix+5)
    ld (ix+6), a
    ld a, (ix+0)
    cp (ix+1)
    jr c, tl_lnp_vix
    dec (ix+0)
    or 1
    ret
tl_lnp_vix:
    inc (ix+0)
    or 1
    ret


;-----------------------------------------------
; Direct TMS9918A-Safe Screen 2 Bitmap Pixel Set / Clear (ZERO BIOS calls, >= 31 T safe!):
;   Input: C = x (0..255), B = y (0..191)
tl_pixel_ptr:
    ld a, b
    rrca
    rrca
    rrca
    and #1f
    ld h, a                         ; H = y >> 3
    ld a, b
    and 7
    ld l, a
    ld a, c
    and #f8
    add a, l
    ld l, a                         ; L = (x & #F8) | (y & 7)
    ld a, c
    and 7                           ; A = x & 7 (0..7)
    ret

tl_set_pixel:
    call tl_pixel_ptr
    ld e, a
    ld d, 0
    push hl
    ld hl, tl_set_masks
    add hl, de
    ld d, (hl)                      ; D = bitmask to OR
    pop hl
    di
        ld a, l
        out (VDP_CTRL), a
        ld a, h                     ; VRAM read address (bit 6 = 0)
        out (VDP_CTRL), a
    ei
    nop
    nop
    nop
    nop                             ; >= 31 T Z80 / 36 T MSX1 before VDP read!
    in a, (VDP_DATA)
    or d
    ld e, a
    di
        ld a, l
        out (VDP_CTRL), a
        ld a, h
        or #40                      ; VRAM write address (bit 6 = 1)
        out (VDP_CTRL), a
    ei
    nop
    nop
    nop
    nop                             ; >= 35 T Z80 / 40 T MSX1 before VDP write!
    ld a, e
    out (VDP_DATA), a
    ret

tl_clr_pixel:
    call tl_pixel_ptr
    ld e, a
    ld d, 0
    push hl
    ld hl, tl_clr_masks
    add hl, de
    ld d, (hl)                      ; D = bitmask to AND
    pop hl
    di
        ld a, l
        out (VDP_CTRL), a
        ld a, h
        out (VDP_CTRL), a
    ei
    nop
    nop
    nop
    nop
    in a, (VDP_DATA)
    and d
    ld e, a
    di
        ld a, l
        out (VDP_CTRL), a
        ld a, h
        or #40
        out (VDP_CTRL), a
    ei
    nop
    nop
    nop
    nop
    ld a, e
    out (VDP_DATA), a
    ret


;-----------------------------------------------
; Atomic VBlank Presenter (uploads 8 B SAT: 1 laser spark sprite + #D0 terminator):
tl_present_vblank:
    ld a, TL_SAT_ADDR & #ff
    out (VDP_CTRL), a
    ld a, (TL_SAT_ADDR >> 8) | #40
    out (VDP_CTRL), a
    ld hl, tl_sat_buf
    ld c, VDP_DATA
    rept 8
        outi
    endm
    ret


;-----------------------------------------------
; Static Data: Bitmasks, Spark Sprites, & Vector Font Paths ("BRAIN GAMES" + "PRESENTS")!
tl_set_masks:
    db #80, #40, #20, #10, #08, #04, #02, #01
tl_clr_masks:
    db #7f, #bf, #df, #ef, #f7, #fb, #fd, #fe

; 2 crisp 16x16 laser-tip starburst sprite patterns (64 B):
tl_spark_pats:
    ; Pat 0 (id 0): Sharp horizontal/vertical laser crosshair + glowing core
    db #00,#00,#00,#00,#01,#01,#03,#3f,#ff,#3f,#03,#01,#01,#00,#00,#00
    db #00,#00,#00,#00,#00,#00,#80,#f8,#fe,#f8,#80,#00,#00,#00,#00,#00
    ; Pat 1 (id 4): Diagonal X-spark flare + glowing core
    db #00,#00,#00,#00,#10,#09,#07,#0f,#1f,#0f,#07,#09,#10,#00,#00,#00
    db #00,#00,#00,#00,#10,#20,#c0,#e0,#f0,#e0,#c0,#20,#10,#00,#00,#00

; Vector Segments (4 bytes each: x1, x2, y1, y2), terminated by #FF:
tl_vector_lines:
    ; --- "BRAIN GAMES" (y = 72..83, exact Triton chamfered geometric font + framing laser beams!) ---
    ; B:
    db   0, 88,  83, 83
    db  89, 89,  82, 78
    db  89, 84,  78, 72
    db  84, 80,  72, 72
    db  80, 80,  72, 82
    db  81, 88,  77, 77
    ; R:
    db  91, 91,  83, 72
    db  91, 94,  72, 72
    db  95,100,  72, 77
    db  99, 92,  77, 77
    db  95,100,  78, 83
    ; A:
    db 102,102,  83, 72
    db 103,105,  72, 72
    db 106,111,  72, 77
    db 111,111,  78, 83
    db 110,103,  77, 77
    ; I:
    db 113,113,  83, 72
    ; N:
    db 115,115,  83, 72
    db 116,118,  72, 72
    db 119,123,  73, 77
    db 123,123,  78, 83
    ; G:
    db 140,137,  72, 72
    db 136,131,  72, 77
    db 131,131,  78, 83
    db 132,140,  83, 83
    db 140,140,  82, 78
    db 140,139,  77, 77
    ; A:
    db 142,142,  83, 72
    db 142,146,  72, 72
    db 147,151,  73, 77
    db 151,151,  78, 83
    db 150,143,  77, 77
    ; M:
    db 153,153,  83, 72
    db 154,158,  73, 77
    db 159,163,  76, 72
    db 163,163,  73, 83
    ; E:
    db 172,165,  72, 72
    db 165,165,  73, 83
    db 166,172,  83, 83
    db 166,170,  77, 77
    ; S + right exit beam:
    db 174,183,  83, 83
    db 183,183,  82, 77
    db 182,174,  77, 77
    db 175,179,  76, 72
    db 180,255,  72, 72

    ; --- "PRESENTS" (y = 96..104, matching chamfered geometric font, centered at x = 89..172!) ---
    ; P:
    db  89, 89, 104, 96
    db  90, 92,  96, 96
    db  93, 96,  97,100
    db  95, 90, 100,100
    ; R:
    db 100,100, 104, 96
    db 101,103,  96, 96
    db 104,107,  97,100
    db 106,101, 100,100
    db 104,107, 101,104
    ; E:
    db 117,111,  96, 96
    db 111,111,  97,104
    db 112,117, 104,104
    db 112,115, 100,100
    ; S:
    db 121,128, 104,104
    db 128,128, 103,100
    db 127,121, 100,100
    db 122,125,  99, 96
    db 126,128,  96, 96
    ; E:
    db 138,132,  96, 96
    db 132,132,  97,104
    db 133,138, 104,104
    db 133,136, 100,100
    ; N:
    db 142,142, 104, 96
    db 143,145,  96, 96
    db 146,149,  97,100
    db 149,149, 101,104
    ; T:
    db 153,161,  96, 96
    db 157,157,  97,104
    ; S:
    db 165,172, 104,104
    db 172,172, 103,100
    db 171,165, 100,100
    db 166,169,  99, 96
    db 170,172,  96, 96

    db #ff
tl_data_end:
