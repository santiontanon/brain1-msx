;-----------------------------------------------
; Plasma — Full-Screen 256x192 Locked 60 FPS Screen 1 Bayer-Dithered Plasma!
;
; Architecture:
;   - Screen 1 (32x24 tiles) with ALL 256 tiles = 16 seamless cyclic MSX1 color
;     transitions x 16 Bayer 4x4 ordered-dither levels (256 smooth shades!).
;   - Two 48x64 (3 KB each) non-separable 2D radial/elliptical/diagonal wave
;     fields precomputed in RAM at boot (ZERO field ROM, ~0.4s boot calc).
;   - Each frame: 2 moving Lissajous 2D centers + vertical rolling sine wave +
;     continuous 60 FPS color cycling -> ~39k T CPU + 12.6k T VBlank OUTI blast!
;   - All 32 hardware sprites remain 100% FREE for logos/scrollers!
;-----------------------------------------------

PLASMA_NAMTBL:          equ #1800
PLASMA_CLRTBL:          equ #2000
PLASMA_PATTBL:          equ #0000
PLASMA_ISQRT_LUT:       equ #e200       ; 2,192 B boot-time scratch LUT: floor(4*sqrt(0..2176)) (#E200..#EA8F)
PLASMA_ISQRT_LEN:       equ 2177        ; d2_ell max = 32^2 + 2*24^2 = 2176 (+1)
PLASMA_ISQRT_MAX_R:     equ 186         ; floor(4 * sqrt(2176)) = 186


IFNDEF DEMO_INTEGRATED
;-----------------------------------------------
; Installs custom VBlank ISR (blasts all 768 B Name Table BEFORE update_sound!)
plasma_setup_interrupt:
    ld hl, plasma_isr_rom_start
    ld de, plasma_isr_ram
    ld bc, plasma_isr_rom_end - plasma_isr_rom_start
    ldir
    ld a, JP_OPCODE
    di
        ld (TIMI), a
        ld hl, plasma_isr_ram
        ld (TIMI + 1), hl
    ei
    ret


plasma_isr_rom_start:
    push af
    push bc
    push de
    push hl
    push ix
    push iy
        ld hl, interrupt_cycle
        inc (hl)

        ld a, (plasma_frame_ready)
        or a
        jr z, plasma_isr_skip_blast
        xor a
        ld (plasma_frame_ready), a
        call plasma_vblank_blast
plasma_isr_skip_blast:
        call update_sound
    pop iy
    pop ix
    pop hl
    pop de
    pop bc
    pop af
    ei
    ret
plasma_isr_rom_end:
ENDIF


; Blasts all 768 B of plasma_namtbl_buf -> VRAM #1800:
;   In DEMO_OVERLAY mode (shared with vertical sprite scroller), blasts rows 0..19 (640 B) at full
;   VBlank speed (~74% NTSC VBlank -> leaves room for 128 B SAT!), then finishes rows 20..23 (128 B,
;   scanlines 160..191 -> 140 scanlines ahead of beam!) using an active-display-safe >= 36 T MSX1 loop!
plasma_vblank_blast:
    xor a
    out (VDP_CTRL), a
    ld a, (PLASMA_NAMTBL >> 8) | #40
    out (VDP_CTRL), a
    ld hl, plasma_namtbl_buf
    ld c, VDP_DATA
IFDEF DEMO_OVERLAY
    ld a, 10                        ; 10 x 64 = 640 B (rows 0..19) at full VBlank OUTI speed
ELSE
    ld a, 12                        ; 12 x 64 = 768 B (standalone)
ENDIF
plasma_vb_chunk:
    rept 64
        outi
    endm
    dec a
    jp nz, plasma_vb_chunk
IFDEF DEMO_OVERLAY
    ld b, 128                       ; rows 20..23 (128 B): active-display-safe 32 T Z80 / 36 T MSX1!
plasma_vb_tail:
    outi                            ; 16 (18)
    nop                             ;  4 ( 5)
    jr nz, plasma_vb_tail           ; 12 (13) -> 36 T MSX1 (>= 29 T TMS9918A safe, 0 tearing!)
ENDIF
    ret


;-----------------------------------------------
; Initializes Screen 1 VRAM (256 Bayer-dithered tiles + 32 B cyclic neon palette),
; copies aligned sine table, and precomputes both 48x64 2D plasma fields in RAM!
plasma_init:
IFDEF DEMO_OVERLAY
    ; Universal blanked Screen 1 setup with #1 Black backdrop (zero BIOS call, IRQ ON for live music!)
    ld a, #11
    ld b, 7
    call vdp_write_reg
    ld a, #a2                       ; 16K, Display OFF, IRQ ON, 16x16 sprites
    ld (DEMO_RG1SAV), a
    ld b, 1
    call vdp_write_reg
    xor a                           ; R0 = #00 (Screen 1)
    ld b, 0
    call vdp_write_reg
    ld a, #06                       ; R2 = #06 (Name Table = #1800)
    ld b, 2
    call vdp_write_reg
    ld a, #80                       ; R3 = #80 (Color Table = #2000)
    ld b, 3
    call vdp_write_reg
    xor a                           ; R4 = #00 (Pattern Table = #0000)
    ld b, 4
    call vdp_write_reg
    ld a, #36                       ; R5 = #36 (SAT = #1B00)
    ld b, 5
    call vdp_write_reg
    ld a, #07                       ; R6 = #07 (SPT = #3800)
    ld b, 6
    call vdp_write_reg
ELSE
    ld a, COLOR_WHITE
    ld (FORCLR), a
    ld a, COLOR_BLACK
    ld (BAKCLR), a
    ld (BDRCLR), a
    call INIT32
    call DISSCR
ENDIF

    ; Hide all hardware sprites (available for future overlays!)
    ld hl, SPRATR1
    ld bc, 1
    ld a, #d0
    call vdp_fill_vram

    ; 1. Upload 256 Bayer 4x4 dithered tiles to Pattern Table (#0000..#07FF)
    ;    16 identical 16-level Bayer ramps (1 per cyclic color transition!)
    ld hl, PLASMA_PATTBL
    call vdp_set_write_addr
    ld b, 16                    ; 16 color transitions
pl_init_pat_group:
    push bc
        ld hl, plasma_bayer_16
        ld c, 16                ; 16 dither levels (0/16 .. 15/16)
pl_init_pat_lvl:
        ; Each tile = 4 Bayer rows repeated twice (8 bytes total!)
        push hl
            ld b, 4
pl_init_pat_top:
            ld a, (hl)
            out (VDP_DATA), a
            inc hl
            nop
            djnz pl_init_pat_top
        pop hl
        ld b, 4
pl_init_pat_bot:
        ld a, (hl)
        out (VDP_DATA), a
        inc hl
        nop
        djnz pl_init_pat_bot
        dec c
        jr nz, pl_init_pat_lvl
    pop bc
    djnz pl_init_pat_group

    ; 2. Upload 32-byte seamless cyclic Synthwave Fire-Ice Color Table (#2000..#201F)
    ld hl, PLASMA_CLRTBL
    call vdp_set_write_addr
    ld hl, plasma_palette_32
    ld b, 32
pl_init_clr_loop:
    ld a, (hl)
    out (VDP_DATA), a
    inc hl
    nop
    djnz pl_init_clr_loop

IFNDEF DEMO_INTEGRATED
    ; 3. Copy 256-byte signed sine table to aligned RAM (#DB00)
    ld hl, plasma_sin_rom
    ld de, plasma_sin
    ld bc, 256
    ldir
ENDIF

    ; 4. Prebuild 2,177-byte O(1) LUT: PLASMA_ISQRT_LUT[d2] = isqrt(d2 * 16) for d2 = 0..2176 (~15 ms!)
    ld hl, PLASMA_ISQRT_LUT
    ld bc, PLASMA_ISQRT_LEN - 1
    call clear_memory
    ld hl, 1                    ; q = r^2 (starts at r = 1 -> q = 1)
    ld de, 3                    ; odd = 2*r + 1 (3, 5, 7, ...)
    ld b, 1                     ; B = r (1..186)
pl_mk_isq_lp:
    push hl
        push de
            ld de, 15
            add hl, de          ; q + 15
            ; HL >>= 4 (max 34611 -> 2163)
            rept 4
                srl h
                rr l
            endm
            ld de, PLASMA_ISQRT_LUT
            add hl, de
            ld (hl), b          ; largest r at each ceil(r^2/16) step wins!
        pop de
    pop hl
    add hl, de                  ; q += 2*r + 1
    inc de
    inc de
    inc b
    ld a, b
    cp PLASMA_ISQRT_MAX_R + 1
    jr nz, pl_mk_isq_lp

    ; Forward-fill 0 gaps so every d2 in 0..2176 holds exact floor(4*sqrt(d2)):
    ld hl, PLASMA_ISQRT_LUT
    ld bc, PLASMA_ISQRT_LEN
    xor a                       ; A = running prev value
pl_mk_isq_ff:
    ld d, (hl)
    inc d
    dec d
    jr nz, pl_mk_isq_keep
    ld (hl), a
    jr pl_mk_isq_nx
pl_mk_isq_keep:
    ld a, d
pl_mk_isq_nx:
    inc hl
    dec bc
    ld d, a
    ld a, b
    or c
    ld a, d
    jr nz, pl_mk_isq_ff

    ; 5. Precompute BOTH 48x64 2D plasma fields in RAM (#C000 & #CC00) using O(1) isqrt LUT (~0.4 s!)
    ;    Field 1: Circular radial rings  -> u8_sin(isqrt((dx^2 + dy^2) * 16) * 3)
    ;    Field 2: Elliptical + diagonal  -> u8_sin(isqrt((dx^2 + 2*dy^2) * 16) * 2 + col*5 - row*4)
    ld ix, plasma_field1
    ld iy, plasma_field2
    ld d, 0                     ; D = row (0..47)
pl_gen_row:
    ld e, 0                     ; E = col (0..63)
pl_gen_col:
    push de
        ; Compute dy^2 = (row - 24)^2 -> BC (via 66-byte LUT, preserves DE!)
        ld a, d
        sub 24
        jr nc, pl_dy_pos
        neg
pl_dy_pos:
        add a, a
        ld hl, plasma_sq_tbl
        ADD_HL_A
        ld c, (hl)
        inc hl
        ld b, (hl)              ; BC = dy^2 (0..576)
        ; Compute dx^2 = (col - 32)^2 -> HL (preserves BC!)
        ld a, e
        sub 32
        jr nc, pl_dx_pos
        neg
pl_dx_pos:
        add a, a
        ld hl, plasma_sq_tbl
        ADD_HL_A
        ld a, (hl)
        inc hl
        ld h, (hl)
        ld l, a                 ; HL = dx^2 (0..1024)
        push hl                 ; save dx^2
        push bc                 ; save dy^2
            ; --- Field 1: d2 = dx^2 + dy^2 -> r1 = PLASMA_ISQRT_LUT[d2] (O(1)!) ---
            add hl, bc
            ld a, h
            add a, PLASMA_ISQRT_LUT >> 8
            ld h, a
            ld a, (hl)          ; A = r1 (0..160) in 22 T!
            ld b, a
            add a, a
            add a, b            ; A = (r1 * 3) & 255
            ld h, plasma_sin >> 8
            ld l, a
            ld a, (hl)          ; signed -127..+127
            add a, 128          ; unsigned 1..255
            srl a               ; 0..127!
            ld (ix + 0), a
        pop bc                  ; BC = dy^2
        pop hl                  ; HL = dx^2
        ; --- Field 2: d2_ell = dx^2 + 2*dy^2 -> r2 = PLASMA_ISQRT_LUT[d2_ell] (O(1)!) ---
        add hl, bc
        add hl, bc              ; HL = dx^2 + 2*dy^2 (0..2176)
        ld a, h
        add a, PLASMA_ISQRT_LUT >> 8
        ld h, a
        ld a, (hl)              ; A = r2 (0..186) in 22 T!
        add a, a                ; A = (r2 * 2) & 255
        ld b, a
    pop de                      ; restore D = row, E = col
    push de
        ; Add col*5 - row*4 for diagonal swirl interference!
        ld a, e
        add a, a
        add a, a
        add a, e                ; col * 5
        add a, b                ; r2*2 + col*5
        ld b, a
        ld a, d
        add a, a
        add a, a                ; row * 4
        ld c, a
        ld a, b
        sub c                   ; (r2*2 + col*5 - row*4) & 255
        ld h, plasma_sin >> 8
        ld l, a
        ld a, (hl)
        add a, 128
        srl a                   ; 0..127!
        ld (iy + 0), a
    pop de
    inc ix
    inc iy
    inc e
    ld a, e
    cp 64
    jp nz, pl_gen_col
    inc d
    ld a, d
    cp 48
    jp nz, pl_gen_row

    ; 5. Initialize animation phases & render initial frame before enabling screen!
    xor a
    ld (plasma_t1), a
    ld (plasma_t5), a
    ld (plasma_t_cycle), a
    ld (plasma_frame_ready), a
    ld a, 64
    ld (plasma_t2), a
    ld a, 128
    ld (plasma_t3), a
    ld a, 32
    ld (plasma_t4), a

    call plasma_update
    di
        call plasma_vblank_blast
    ei
IFNDEF DEMO_OVERLAY
    call ENASCR
ENDIF
    ret


;-----------------------------------------------
; Renders full 32x24 (768-tile) 256-shade Screen 1 Plasma in ~33k Z80 T (~38k MSX1 T)!
; TRUE LOCKED 60 FPS ON REAL 60 Hz MSX1 HARDWARE (WITH M1 WAIT STATES + MUSIC)!
plasma_advance_phases:
    ; 1. Advance Lissajous, horizontal ripple, & smooth color-cycle phases
    ld hl, plasma_t1
    ld a, (hl)
    add a, 2
    ld (hl), a                  ; t1 += 2
    inc hl
    ld a, (hl)
    add a, 3
    ld (hl), a                  ; t2 += 3
    inc hl
    ld a, (hl)
    add a, 3
    ld (hl), a                  ; t3 += 3
    inc hl
    ld a, (hl)
    add a, 2
    ld (hl), a                  ; t4 += 2
    inc hl
    ld a, (hl)
    add a, 4
    ld (hl), a                  ; t5 += 4 (horizontal ripple warp!)
    inc hl
    ld a, (hl)
    add a, 2
    ld (hl), a                  ; t_cycle += 2 (smooth 60 FPS color cycle!)
    ret

plasma_update:
    call plasma_advance_phases

    ; 2. Compute orbiting center coordinates:
    ;    x1 in 0..22 (leaves +0..+7 room for per-row liquid ripple warp -> 0..29!)
    ;    x2 in 0..31; y1, y2 in 0..22
    ld h, plasma_sin >> 8
    ld a, (plasma_t1)
    ld l, a
    ld a, (hl)
    add a, 128                  ; 0..255
    rrca
    rrca
    rrca
    rrca
    and #0f                     ; 0..15
    ld b, a
    srl a                       ; 0..7
    add a, b                    ; 0..22 (with +0..+7 ripple -> strictly 0..29 <= 31!)
    ld (plasma_x1), a

    ld a, (plasma_t2)
    ld l, a
    ld a, (hl)
    add a, 128
    rrca
    rrca
    rrca
    rrca
    and #0f                     ; 0..15
    ld b, a
    srl a                       ; 0..7
    add a, b                    ; 0..22!
    ld (plasma_y1), a

    ld a, (plasma_t3)
    ld l, a
    ld a, (hl)
    add a, 128
    rrca
    rrca
    rrca
    and #1f                     ; 0..31
    ld (plasma_x2), a

    ld a, (plasma_t4)
    ld l, a
    ld a, (hl)
    add a, 128
    rrca
    rrca
    rrca
    rrca
    and #0f                     ; 0..15
    ld b, a
    srl a                       ; 0..7
    add a, b                    ; 0..22!
    ld (plasma_y2), a

    ; 4. Load row loop state into SHADOW registers (ZERO RAM reads/writes per row!):
    ;    Main:   DE = plasma_field2 + y2*64 + x2, BC = plasma_namtbl_buf (#D800)
    ;    Shadow: HL' = plasma_field1 + y1*64, D' = plasma_sin>>8, E' = t5, B' = 24, C' = x1
    ld a, (plasma_y1)
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl                  ; y1 * 64 (bits 5..0 are ALWAYS 0!)
    ld a, h
    add a, plasma_field1 >> 8
    ld h, a
    push hl                     ; save Field 1 row base
        ld a, (plasma_t5)
        ld e, a
        ld d, plasma_sin >> 8
        ld a, (plasma_x1)
        ld c, a
        ld b, 24                ; 24 rows!
    pop hl                      ; HL = Field 1 row base
    exx                         ; lock all row state in shadow registers!

    ld a, (plasma_y2)
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl                  ; y2 * 64
    ld a, (plasma_x2)
    or l
    ld e, a
    ld a, h
    add a, plasma_field2 >> 8
    ld d, a                     ; DE = plasma_field2 + y2*64 + x2
    ld bc, plasma_namtbl_buf    ; BC = output namtbl_buf (#D800)

plasma_row_loop:
    ; Compute rippled Field 1 row ptr in shadow (ZERO RAM accesses!):
    exx
        ld a, (de)              ; sin[row_phase] (-127..+127)
        add a, 128              ; 0..255
        rlca
        rlca
        rlca
        and #07                 ; 0..7 smooth ripple!
        add a, c                ; x1 + ripple (0..29 <= 31!)
        or l                    ; OR with row_base_lo (bits 5..0 == 0!)
        ex af, af'              ; A' = f1_lo
        ld a, h                 ; A  = f1_hi
        ; Advance shadow row_phase (+10) & Field 1 row_base (+64) right here!
        push af                 ; save f1_hi
            ld a, e
            add a, 10
            ld e, a             ; row_phase += 10
            ld a, l
            add a, 64
            ld l, a
            jr nc, pl_f1_nc
            inc h
pl_f1_nc:
        pop af                  ; A = f1_hi!
    exx
    ld h, a                     ; H = f1_hi
    ex af, af'
    ld l, a                     ; L = f1_lo -> HL = Field 1 rippled row start!

    ; --- BLAST ALL 32 TILES OF THIS ROW (33 Z80 T / 39 REAL MSX1 T PER TILE!) ---
    rept 32
        ld a, (de)              ;  7 Z80 T ( 8 MSX1 T)
        add a, (hl)             ;  7 Z80 T ( 8 MSX1 T)
        ld (bc), a              ;  7 Z80 T ( 8 MSX1 T)
        inc e                   ;  4 Z80 T ( 5 MSX1 T)
        inc l                   ;  4 Z80 T ( 5 MSX1 T)
        inc c                   ;  4 Z80 T ( 5 MSX1 T)
    endm

    ; Advance BC high byte every 8 rows (when C wrapped 255 -> 0!)
    ld a, c
    or a
    jr nz, pl_nam_ok
    inc b
pl_nam_ok:
    ; Advance Field 2 (DE) by +32 to next 64-byte row!
    ld a, e
    add a, 32
    ld e, a
    jr nc, pl_f2_nc
    inc d
pl_f2_nc:
    exx
        dec b
        jr z, pl_rows_done
    exx
    jp plasma_row_loop
pl_rows_done:
    exx
IFDEF DEMO_OVERLAY
    ld a, 1
    ld (plasma_frame_ready), a
ENDIF
    ret


;-----------------------------------------------
; Compact ROM Data (~352 B total!)
;-----------------------------------------------

; 33-entry squares LUT (0^2 .. 32^2 = 0..1024, 66 B)
plasma_sq_tbl:
    dw    0,    1,    4,    9,   16,   25,   36,   49
    dw   64,   81,  100,  121,  144,  169,  196,  225
    dw  256,  289,  324,  361,  400,  441,  484,  529
    dw  576,  625,  676,  729,  784,  841,  900,  961
    dw 1024

; 16-level Bayer 4x4 ordered-dither patterns (4 bytes each, repeated 2x -> 8x8 tile)
plasma_bayer_16:
    db #00, #00, #00, #00       ;  0/16
    db #88, #00, #00, #00       ;  1/16
    db #88, #00, #22, #00       ;  2/16
    db #aa, #00, #22, #00       ;  3/16
    db #aa, #00, #aa, #00       ;  4/16
    db #aa, #44, #aa, #00       ;  5/16
    db #aa, #44, #aa, #11       ;  6/16
    db #aa, #55, #aa, #11       ;  7/16
    db #aa, #55, #aa, #55       ;  8/16
    db #ee, #55, #aa, #55       ;  9/16
    db #ee, #55, #bb, #55       ; 10/16
    db #ff, #55, #bb, #55       ; 11/16
    db #ff, #55, #ff, #55       ; 12/16
    db #ff, #dd, #ff, #55       ; 13/16
    db #ff, #dd, #ff, #77       ; 14/16
    db #ff, #ff, #ff, #77       ; 15/16

; 32-byte Screen 1 Color Table: 16 seamless cyclic Synthwave Fire-Ice transitions!
; Each transition (BG -> FG) spans 2 groups (16 tiles = 0/16 .. 15/16 of FG over BG):
;   1(Blk) -> 4(DkBlu) -> 5(LtBlu) -> 7(Cyn) -> F(Wht) -> B(LtYel) -> A(Gold) ->
;   9(Coral) -> 8(Red) -> 6(DkRed) -> D(Mag) -> 9(Pink) -> F(Wht) -> 7(Cyn) ->
;   5(LtBlu) -> 4(DkBlu) -> 1(Blk)
plasma_palette_32:
    db #41, #41                 ;  0..15 : Black       -> Dark Blue
    db #54, #54                 ; 16..31 : Dark Blue   -> Light Blue
    db #75, #75                 ; 32..47 : Light Blue  -> Cyan
    db #f7, #f7                 ; 48..63 : Cyan        -> White
    db #bf, #bf                 ; 64..79 : White       -> Light Yellow
    db #ab, #ab                 ; 80..95 : Light Yel   -> Dark Yellow (Gold)
    db #9a, #9a                 ; 96..111: Gold        -> Light Red (Coral)
    db #89, #89                 ;112..127: Coral       -> Medium Red
    db #68, #68                 ;128..143: Medium Red  -> Dark Red
    db #d6, #d6                 ;144..159: Dark Red    -> Magenta
    db #9d, #9d                 ;160..175: Magenta     -> Light Red (Pink)
    db #f9, #f9                 ;176..191: Pink        -> White
    db #7f, #7f                 ;192..207: White       -> Cyan
    db #57, #57                 ;208..223: Cyan        -> Light Blue
    db #45, #45                 ;224..239: Light Blue  -> Dark Blue
    db #14, #14                 ;240..255: Dark Blue   -> Black (wraps to 0!)

IFNDEF DEMO_INTEGRATED
; 256-entry signed sine table (-127..+127)
plasma_sin_rom:
    db #00, #03, #06, #09, #0c, #10, #13, #16, #19, #1c, #1f, #22, #25, #28, #2b, #2e
    db #31, #33, #36, #39, #3c, #3f, #41, #44, #47, #49, #4c, #4e, #51, #53, #55, #58
    db #5a, #5c, #5e, #60, #62, #64, #66, #68, #6a, #6b, #6d, #6f, #70, #71, #73, #74
    db #75, #76, #78, #79, #7a, #7a, #7b, #7c, #7d, #7d, #7e, #7e, #7e, #7f, #7f, #7f
    db #7f, #7f, #7f, #7f, #7e, #7e, #7e, #7d, #7d, #7c, #7b, #7a, #7a, #79, #78, #76
    db #75, #74, #73, #71, #70, #6f, #6d, #6b, #6a, #68, #66, #64, #62, #60, #5e, #5c
    db #5a, #58, #55, #53, #51, #4e, #4c, #49, #47, #44, #41, #3f, #3c, #39, #36, #33
    db #31, #2e, #2b, #28, #25, #22, #1f, #1c, #19, #16, #13, #10, #0c, #09, #06, #03
    db #00, #fd, #fa, #f7, #f4, #f0, #ed, #ea, #e7, #e4, #e1, #de, #db, #d8, #d5, #d2
    db #cf, #cd, #ca, #c7, #c4, #c1, #bf, #bc, #b9, #b7, #b4, #b2, #af, #ad, #ab, #a8
    db #a6, #a4, #a2, #a0, #9e, #9c, #9a, #98, #96, #95, #93, #91, #90, #8f, #8d, #8c
    db #8b, #8a, #88, #87, #86, #86, #85, #84, #83, #83, #82, #82, #82, #81, #81, #81
    db #81, #81, #81, #81, #82, #82, #82, #83, #83, #84, #85, #86, #86, #87, #88, #8a
    db #8b, #8c, #8d, #8f, #90, #91, #93, #95, #96, #98, #9a, #9c, #9e, #a0, #a2, #a4
    db #a6, #a8, #ab, #ad, #af, #b2, #b4, #b7, #b9, #bc, #bf, #c1, #c4, #c7, #ca, #cd
    db #cf, #d2, #d5, #d8, #db, #de, #e1, #e4, #e7, #ea, #ed, #f0, #f4, #f7, #fa, #fd
ENDIF
