;-----------------------------------------------
; Rotozoom2 — Full-Screen 256x192 (64x48 Subtile) JIT Halftone Rotozoomer
;             (256-byte packed ROM texture -> 8 KB RAM table at #C000..#DFFF!)
;
; Architecture:
;   1. Tiny ROM footprint: stores only a 256-byte 2-bit-packed 32x32 texture
;      in ROM, unpacked at boot into an 8 KB wrapped RAM table (#C000..#DFFF:
;      32 rows x 256 bytes, values 0..3). Fits easily in a 16 KB ROM!
;   2. Real-time Z80 JIT Scanline Compiler: once per frame (~4.5k T), compiles
;      the exact optimal branchless inc/dec step sequence for all 64 X-subtiles
;      directly into RAM (roto2_even_code & roto2_odd_code).
;      - Unified #C0..#DF (110xxxxx) vertical wrapping for BOTH even & odd rows:
;          +1/+2 -> inc h ; res 5, h           (12/16 T!)
;          -1/-2 -> dec h ; set 6, h ; res 5, h (20/24 T!)
;      - L starts in 128..159 and never wraps 0..255 across the 64-pixel scanline!
;      - Even scanline uses DE = #E000 (16-byte shl4 LUT) for 11 T nibble shift!
;   3. Full-Screen 768-byte VBlank ISR Blast: custom TIMI interrupt handler
;      blasts all 768 bytes via unrolled OUTI (~12,500 T < 15,960 T NTSC VBlank)
;      BEFORE calling update_sound! Locked 20 FPS (NTSC) full-screen 256x192!
;   4. 4 procedurally generated Screen 1 halftone banks (Dots, Bayer, Scanlines,
;      Boxes) + 4 brightness-mapped 5-color palettes!
;-----------------------------------------------

ROTO2_CLRTBL_0:         equ #1f00       ; Reg 3 = #7C
ROTO2_CLRTBL_1:         equ #1f40       ; Reg 3 = #7D
ROTO2_CLRTBL_2:         equ #1f80       ; Reg 3 = #7E
ROTO2_CLRTBL_3:         equ #1fc0       ; Reg 3 = #7F

IFNDEF DEMO_INTEGRATED
ROTO2_MODE_FRAMES:      equ 85          ; ~4 sec per palette/style step at 20 FPS
ELSE
ROTO2_MODE_FRAMES:      equ 64          ; ~4 sec per palette cycle (Dots-only!)
ROTO2_START_ZOOM:       equ 152         ; magnified upright start (zoom=44 -> ~188x188 px centered!)
ENDIF


IFNDEF DEMO_INTEGRATED
;-----------------------------------------------
; Installs the custom VBlank ISR that blasts 768 B BEFORE update_sound.
roto2_setup_interrupt:
    ld hl, roto2_isr_rom_start
    ld de, roto2_isr_ram
    ld bc, roto2_isr_rom_end - roto2_isr_rom_start
    ldir
    ld a, JP_OPCODE
    di
        ld (TIMI), a
        ld hl, roto2_isr_ram
        ld (TIMI + 1), hl
    ei
    ret


; Relocatable VBlank ISR (copied to RAM — no internal JP instructions!)
roto2_isr_rom_start:
    push af
    push bc
    push de
    push hl
    push ix
    push iy
        ld hl, interrupt_cycle
        inc (hl)

        ; Blast full-screen 768-byte Name Table immediately at VBlank start!
        ld a, (roto2_frame_ready)
        or a
        jr z, roto2_isr_skip_upload
        xor a
        ld (roto2_frame_ready), a
        call roto2_vblank_blast_768
roto2_isr_skip_upload:
        ; Run PSG music update right after VRAM blast
        call update_sound
    pop iy
    pop ix
    pop hl
    pop de
    pop bc
    pop af
    ei
    ret
roto2_isr_rom_end:
ENDIF


;-----------------------------------------------
; Called from roto2_isr at the VERY START of VBlank (interrupts disabled):
; Updates VDP Reg 4 + Reg 3 and blasts all 768 bytes of roto2_fb to NAMTBL1
; in ~12,500 T-states (completes well before scanline 0 on 60 Hz NTSC & 50 Hz PAL).
roto2_vblank_blast_768:
    ; Latch active halftone style (Reg 4) and palette (Reg 3)
    ld a, (roto2_reg4_val)
    out (VDP_CTRL), a
    ld a, #84
    out (VDP_CTRL), a

    ld a, (roto2_reg3_val)
    out (VDP_CTRL), a
    ld a, #83
    out (VDP_CTRL), a

    ; Set VRAM write address = NAMTBL1 (#1800)
    xor a
    out (VDP_CTRL), a
    ld a, #18 | #40
    out (VDP_CTRL), a

    ; Blast 768 bytes = 12 chunks x 64 unrolled OUTIs (16 T/byte = 12,288 T)
    ld hl, roto2_fb
    ld c, VDP_DATA
    ld a, 12
roto2_blast_chunk:
    rept 64
        outi
    endm
    dec a
    jp nz, roto2_blast_chunk
    ret


;-----------------------------------------------
; Initializes Screen 1, unpacks the 256-byte ROM texture into 8 KB RAM (#C000..#DFFF),
; initializes the 16-byte shl4 LUT (#E000..#E00F), generates all 4 halftone pattern
; banks (1,024 tiles), uploads 4 Color Tables, and renders Frame 0.
; input:
; - hl: pointer to 256-byte packed 32x32 4-shade texture in ROM
roto2_init:
    push hl
IFNDEF DEMO_INTEGRATED
        ld a, COLOR_WHITE
        ld (FORCLR), a
        ld a, COLOR_BLACK
        ld (BAKCLR), a
        ld (BDRCLR), a
        call INIT32
        call DISSCR
ELSE
        ; Configure Screen 1 blanked on pure #1 Black FIRST (zero BIOS INIT32 blue flash!):
        ld a, #11
        ld b, 7
        call vdp_write_reg      ; Reg 7 = #11 -> Black backdrop/border
        ld a, #a2
        ld (DEMO_RG1SAV), a
        ld b, 1
        call vdp_write_reg      ; Reg 1 = #A2 -> Blanked, IRQ on, 16x16 sprites
        xor a
        ld b, 0
        call vdp_write_reg      ; Reg 0 = #00 -> Screen 1 (Graphics I mode)
ENDIF

        ; Configure Screen 1 VRAM layout:
        ld a, 6
        ld b, 2
        call vdp_write_reg      ; Reg 2 = 6   -> Name Table (#1800)
        ld a, #7c
        ld b, 3
        call vdp_write_reg      ; Reg 3 = #7C -> Color Table 0 (#1F00)
        xor a
        ld b, 4
        call vdp_write_reg      ; Reg 4 = 0   -> Pattern Bank 0 (#0000)
        ld a, #36
        ld b, 5
        call vdp_write_reg      ; Reg 5 = #36 -> Sprite Attrs (#1B00)

        ; Hide all hardware sprites
        ld hl, SPRATR1
        ld bc, 1
        ld a, #d0
        call vdp_fill_vram
    pop hl

    ; 1. Unpack 256-byte ROM texture into 8 KB RAM table at #C000..#DFFF
    call roto2_unpack_texture

    ; 2. Populate 16-byte shl4 LUT at #E000..#E00F (#00, #10, #20, ..., #F0)
    ld hl, roto2_shl4_lut
    xor a
    ld b, 16
roto2_init_shl4_loop:
    ld (hl), a
    inc hl
    add a, #10
    djnz roto2_init_shl4_loop

    ; 3. Procedurally generate all 4 Pattern Banks (4 x 256 = 1,024 tiles)
    call roto2_gen_all_banks

    ; 4. Upload all 4 brightness-mapped Color Tables
    ld hl, roto2_pal_synthwave
    ld de, ROTO2_CLRTBL_0
    ld bc, 32
    call vdp_copy_fast
    ld hl, roto2_pal_mono
    ld de, ROTO2_CLRTBL_1
    ld bc, 32
    call vdp_copy_fast
    ld hl, roto2_pal_fire
    ld de, ROTO2_CLRTBL_2
    ld bc, 32
    call vdp_copy_fast
    ld hl, roto2_pal_emerald
    ld de, ROTO2_CLRTBL_3
    ld bc, 32
    call vdp_copy_fast

    ; 5. Reset animation state
    xor a
IFNDEF DEMO_INTEGRATED
    ld (roto2_frame_ready), a
    ld (roto2_zoom_phase), a
ELSE
    ld (roto2_angle), a
    ld (roto2_pan_phase), a
    ld (roto2_style_idx), a
    ld (roto2_pal_idx), a
    ld (roto2_reg4_val), a
    ld a, ROTO2_START_ZOOM
    ld (roto2_zoom_phase), a
ENDIF
IFNDEF DEMO_INTEGRATED
    ld (roto2_angle), a
    ld (roto2_pan_phase), a
    ld (roto2_style_idx), a
    ld (roto2_pal_idx), a
    ld (roto2_reg4_val), a
ENDIF
    ld a, #7c
    ld (roto2_reg3_val), a
    ld a, ROTO2_MODE_FRAMES
    ld (roto2_mode_timer), a

    ; 6. Render Frame 0 and upload immediately before turning display on
IFNDEF DEMO_INTEGRATED
    call roto2_update
ELSE
    call roto2_render_current   ; exact upright, magnified, centered Frame 0!
ENDIF
    di
        call roto2_vblank_blast_768
    ei

IFNDEF DEMO_INTEGRATED
    call ENASCR
ENDIF
    ret


;-----------------------------------------------
; Unpacks 256-byte 2-bit-packed 32x32 texture (HL) into 8 KB RAM at roto2_tex_ram
; (#C000..#DFFF: 32 rows x 256 bytes, repeating each 32-byte row 8 times).
roto2_unpack_texture:
    ld de, roto2_tex_ram        ; DE = #C000
    ld b, 32                    ; 32 texture rows
roto2_unpack_row_loop:
    push bc
    push de                     ; save row start (#C000 + r*256)
        ; Unpack 8 packed bytes -> first 32 pixels of this row
        ld b, 8
roto2_unpack_byte_loop:
        ld a, (hl)              ; 4 pixels packed MSB-first: x0, x1, x2, x3
        inc hl
        rept 4
            rlca
            rlca
            ld c, a
            and 3
            ld (de), a
            inc de
            ld a, c
        endm
        djnz roto2_unpack_byte_loop
    pop de                      ; DE = row start
    push hl                     ; save ROM source ptr
        ; Overlapping LDIR repeats bytes 0..31 into 32..255 (7 more copies = 224 B)!
        ld h, d
        ld l, e                 ; HL = row_start
        ld e, 32                ; DE = row_start + 32 (row_start is 256-byte aligned!)
        ld bc, 224
        ldir                    ; after LDIR, DE = row_start + 256 (next row!)
    pop hl
    pop bc
    djnz roto2_unpack_row_loop
    ret


;-----------------------------------------------
; Advances camera, JIT-compiles both 64-pixel scanline routines into RAM,
; and renders the entire 32 x 24 (768 tile = 3,072 subtile) screen into roto2_fb.
roto2_update:
    ; Advance animation angles (tuned for ~20 FPS)
    ld hl, roto2_angle
    ld a, (hl)
    add a, 3
    ld (hl), a

    ld hl, roto2_zoom_phase
    ld a, (hl)
    add a, 2
    ld (hl), a

    ld hl, roto2_pan_phase
    inc (hl)

    ; Periodically cycle palette (and halftone style in standalone)
    ld hl, roto2_mode_timer
    dec (hl)
    jr nz, roto2_no_mode_change
    ld (hl), ROTO2_MODE_FRAMES

    ld a, (roto2_pal_idx)
    inc a
    and 3
    ld (roto2_pal_idx), a
IFNDEF DEMO_INTEGRATED
    bit 0, a
    jr nz, roto2_latch_regs
    ld a, (roto2_style_idx)
    inc a
    and 3
    ld (roto2_style_idx), a
roto2_latch_regs:
    ld a, (roto2_style_idx)
    ld hl, roto2_bank_regs
    ADD_HL_A
    ld a, (hl)
    ld (roto2_reg4_val), a
    ld a, (roto2_pal_idx)
ENDIF
    add a, #7c
    ld (roto2_reg3_val), a
roto2_no_mode_change:

roto2_render_current:
    ; 1. Compute affine camera vectors (du_x, dv_x, du_y, dv_y, row_u, row_v)
    call roto2_compute_camera

    ; 2. Precompute 64 X-steps & JIT-compile roto2_even_code and roto2_odd_code!
    call roto2_jit_compile

    ; 3. Execute JIT-compiled scanlines for all 24 full-width tile rows (768 tiles!)
    ld de, roto2_fb             ; DE = framebuffer write pointer (used by odd scanline)
    ld a, ROTO2_ROWS
roto2_row_loop:
    push af
    push de
        ; --- Even scanline (TL, TR from #C000..#DFFF -> shl4 via D=#E0 -> top_buf) ---
        ld a, (roto2_row_v + 1)
        and #1f
        or #c0                  ; H in #C0..#DF
        ld h, a
        ld a, (roto2_row_u + 1)
        and #1f
        or #80                  ; L in 128..159 (never wraps 0..255!)
        ld l, a
        ld d, roto2_shl4_lut >> 8 ; D = #E0 (high byte of 16-byte shl4 LUT!)
        call roto2_even_code

        ; Advance row_u += du_y, row_v += dv_y
        ld hl, (roto2_row_u)
        ld de, (roto2_du_y)
        add hl, de
        ld (roto2_row_u), hl

        ld hl, (roto2_row_v)
        ld de, (roto2_dv_y)
        add hl, de
        ld (roto2_row_v), hl
    pop de                      ; restore DE = current row ptr in roto2_fb

        ; --- Odd scanline (BL, BR from #C000..#DFFF + top_buf -> (DE)++) ---
        ld a, (roto2_row_v + 1)
        and #1f
        or #c0                  ; H in #C0..#DF
        ld h, a
        ld a, (roto2_row_u + 1)
        and #1f
        or #80                  ; L in 128..159
        ld l, a
        call roto2_odd_code     ; advances DE by +32 automatically!

    push de                     ; save updated framebuffer ptr
        ; Advance row_u += du_y, row_v += dv_y
        ld hl, (roto2_row_u)
        ld de, (roto2_du_y)
        add hl, de
        ld (roto2_row_u), hl

        ld hl, (roto2_row_v)
        ld de, (roto2_dv_y)
        add hl, de
        ld (roto2_row_v), hl
    pop de
    pop af
    dec a
    jr nz, roto2_row_loop
    ret


;===============================================
; Real-Time Z80 JIT Scanline Compiler
;===============================================

;-----------------------------------------------
; Computes the 64 integer (du_step, dv_step) pairs into roto2_steps_buf,
; then emits branchless machine code into roto2_even_code and roto2_odd_code.
roto2_jit_compile:
    push ix
    push iy
        ; Step 1: Trace 64 X-steps once into roto2_steps_buf (128 bytes)
        ld ix, roto2_steps_buf
        xor a
        ld (ix + 0), a
        ld (ix + 1), a
        inc ix
        inc ix

        ld hl, 0
        ld de, (roto2_dv_x)
        exx
        ld hl, 0
        ld de, (roto2_du_x)

        ld b, 63                ; pixels 1..63
roto2_trace_loop:
        ld a, h
        add hl, de
        ld c, a
        ld a, h
        sub c                   ; du_step (-2..+2)
        ld (ix + 0), a
        inc ix

        exx
        ld a, h
        add hl, de
        ld c, a
        ld a, h
        sub c                   ; dv_step (-2..+2)
        ld (ix + 0), a
        inc ix
        exx

        djnz roto2_trace_loop
        exx                     ; restore primary register bank cleanly

        ; Step 2: Emit roto2_even_code (32 tile columns = 64 pixels -> roto2_top_buf)
        ld ix, roto2_steps_buf
        ld de, roto2_even_code
        ld iy, roto2_top_buf
        ld b, ROTO2_COLS
roto2_jit_even_loop:
        push bc
            ; Left pixel (TL): emit step + left_sample
            call roto2_emit_step
            ld hl, roto2_tmpl_left_sample
            ld bc, 4
            ldir

            ; Right pixel (TR): emit step + even_right (includes shl4 LUT!) + ld (top+col),a
            call roto2_emit_step
            ld hl, roto2_tmpl_even_right
            ld bc, 4
            ldir
            ld a, #32           ; LD (nn), A opcode
            ld (de), a
            inc de
            push iy
            pop hl
            ld a, l
            ld (de), a
            inc de
            ld a, h
            ld (de), a
            inc de
            inc iy
        pop bc
        djnz roto2_jit_even_loop
        ld a, RET_OPCODE
        ld (de), a

        ; Step 3: Emit roto2_odd_code (32 tile columns = 64 pixels -> (DE)++)
        ld ix, roto2_steps_buf
        ld de, roto2_odd_code
        ld iy, roto2_top_buf
        ld b, ROTO2_COLS
roto2_jit_odd_loop:
        push bc
            ; Left pixel (BL): emit step + left_sample
            call roto2_emit_step
            ld hl, roto2_tmpl_left_sample
            ld bc, 4
            ldir

            ; Right pixel (BR): emit step + odd_right_a + ld a,(top+col) + odd_right_b
            call roto2_emit_step
            ld hl, roto2_tmpl_odd_right_a
            ld bc, 3
            ldir
            ld a, #3a           ; LD A, (nn) opcode
            ld (de), a
            inc de
            push iy
            pop hl
            ld a, l
            ld (de), a
            inc de
            ld a, h
            ld (de), a
            inc de
            ld hl, roto2_tmpl_odd_right_b
            ld bc, 3
            ldir
            inc iy
        pop bc
        djnz roto2_jit_odd_loop
        ld a, RET_OPCODE
        ld (de), a
    pop iy
    pop ix
    ret


;-----------------------------------------------
; Unified step emitter for BOTH even and odd scanlines (H wrapped in #C0..#DF!).
; Reads 2 bytes from (IX+0, IX+1) and advances IX += 2.
roto2_emit_step:
    ; Emit du_step on L (never wraps 0..255!)
    ld a, (ix + 0)
    inc ix
    call roto2_emit_du_l

    ; Emit dv_step on H (#C0..#DF wrapped!)
    ld a, (ix + 0)
    inc ix
    or a
    ret z
    cp 1
    jr z, roto2_dv_inc1
    cp 2
    jr z, roto2_dv_inc2
    cp #ff
    jr z, roto2_dv_dec1
    ; -2:
    ld hl, roto2_tmpl_dv_dec2
    ld bc, 6
    ldir
    ret
roto2_dv_dec1:
    ld hl, roto2_tmpl_dv_dec1
    ld bc, 5
    ldir
    ret
roto2_dv_inc1:
    ld hl, roto2_tmpl_dv_inc1
    ld bc, 3
    ldir
    ret
roto2_dv_inc2:
    ld hl, roto2_tmpl_dv_inc2
    ld bc, 4
    ldir
    ret


;-----------------------------------------------
; Emits du_step (-2..+2) on L at (DE)
roto2_emit_du_l:
    or a
    ret z
    cp 1
    jr z, roto2_du_p1
    cp 2
    jr z, roto2_du_p2
    cp #ff
    jr z, roto2_du_m1
    ; -2: dec l ; dec l
    ld a, #2d
    ld (de), a
    inc de
    ld (de), a
    inc de
    ret
roto2_du_m1:
    ld a, #2d                   ; dec l
    ld (de), a
    inc de
    ret
roto2_du_p2:
    ld a, #2c                   ; inc l ; inc l
    ld (de), a
    inc de
    ld (de), a
    inc de
    ret
roto2_du_p1:
    ld a, #2c                   ; inc l
    ld (de), a
    inc de
    ret


;-----------------------------------------------
; Assembled Z80 machine-code templates copied by JIT compiler
roto2_tmpl_left_sample:         ; 4 bytes
    ld a, (hl)
    add a, a
    add a, a
    ld b, a

roto2_tmpl_even_right:          ; 4 bytes (combines TL<<2|TR and shifts << 4 via DE=#E000!)
    ld a, (hl)
    or b
    ld e, a
    ld a, (de)

roto2_tmpl_odd_right_a:         ; 3 bytes
    ld a, (hl)
    or b
    ld c, a

roto2_tmpl_odd_right_b:         ; 3 bytes
    or c
    ld (de), a
    inc de

roto2_tmpl_dv_inc1:             ; 3 bytes (#C0..#DF +1 wrap: #DF->#E0->#C0)
    inc h
    res 5, h

roto2_tmpl_dv_inc2:             ; 4 bytes (#C0..#DF +2 wrap)
    inc h
    inc h
    res 5, h

roto2_tmpl_dv_dec1:             ; 5 bytes (#C0..#DF -1 wrap: #C0->#BF->#FF->#DF)
    dec h
    set 6, h
    res 5, h

roto2_tmpl_dv_dec2:             ; 6 bytes (#C0..#DF -2 wrap)
    dec h
    dec h
    set 6, h
    res 5, h


;===============================================
; Affine Camera & Fixed-Point Math
;===============================================

roto2_compute_camera:
    ; zoom = 62 + (sin(zoom_phase) >> 2) -> 30..93 (scale 0.46..1.44 texels/subtile)
    ld a, (roto2_zoom_phase)
    ld hl, roto2_sin_table
    ADD_HL_A
    ld a, (hl)
    sra a
    sra a
    add a, 62
    ld e, a

    ; du_x = (cos(angle) * zoom) >> 5
    ld a, (roto2_angle)
    add a, 64
    ld hl, roto2_sin_table
    ADD_HL_A
    ld a, (hl)
    push de
        call roto2_mul_s8_u8_shr5
        ld (roto2_du_x), hl
        ld (roto2_dv_y), hl
    pop de

    ; dv_x = (sin(angle) * zoom) >> 5
    ld a, (roto2_angle)
    ld hl, roto2_sin_table
    ADD_HL_A
    ld a, (hl)
    call roto2_mul_s8_u8_shr5
    ld (roto2_dv_x), hl

    ; du_y = -dv_x
    xor a
    sub l
    ld l, a
    sbc a, a
    sub h
    ld h, a
    ld (roto2_du_y), hl

    ; Center of 64 x 48 full screen = (32, 24) subtiles + gentle pan
    ld a, (roto2_pan_phase)
    ld hl, roto2_sin_table
    ADD_HL_A
    ld a, (hl)
    sra a
    sra a
    sra a
    sra a
    add a, 16
    ld h, a
    ld l, 0

    push hl
        ld de, (roto2_du_x)
        ld b, 32
        call roto2_mul_s16_b
        ex de, hl
    pop hl
    or a
    sbc hl, de
    push hl
        ld de, (roto2_du_y)
        ld b, 24
        call roto2_mul_s16_b
        ex de, hl
    pop hl
    or a
    sbc hl, de
    ld (roto2_row_u), hl

    ld a, (roto2_pan_phase)
    add a, 64
    ld hl, roto2_sin_table
    ADD_HL_A
    ld a, (hl)
    sra a
    sra a
    sra a
    sra a
IFNDEF DEMO_INTEGRATED
    add a, 16
ELSE
    add a, 9                    ; cos(0)>>4 = +7 -> 9+7 = 16.0 EXACT vertical center at pan=0!
ENDIF
    ld h, a
    ld l, 0

    push hl
        ld de, (roto2_dv_x)
        ld b, 32
        call roto2_mul_s16_b
        ex de, hl
    pop hl
    or a
    sbc hl, de
    push hl
        ld de, (roto2_dv_y)
        ld b, 24
        call roto2_mul_s16_b
        ex de, hl
    pop hl
    or a
    sbc hl, de
    ld (roto2_row_v), hl
    ret


roto2_mul_s8_u8_shr5:
    ld c, 0
    bit 7, a
    jr z, roto2_mul_pos
    neg
    ld c, 1
roto2_mul_pos:
    ld hl, 0
    ld d, 0
    ld b, 8
roto2_mul_loop:
    add hl, hl
    rla
    jr nc, roto2_mul_noadd
    add hl, de
roto2_mul_noadd:
    djnz roto2_mul_loop
    rept 5
        srl h
        rr l
    endm
    ld a, c
    or a
    ret z
    xor a
    sub l
    ld l, a
    sbc a, a
    sub h
    ld h, a
    ret


roto2_mul_s16_b:
    ld hl, 0
roto2_mul_s16_b_loop:
    add hl, de
    djnz roto2_mul_s16_b_loop
    ret


;===============================================
; Boot-Time Procedural Pattern Generator (4 Banks x 256 Tiles)
;===============================================

roto2_gen_all_banks:
    ld hl, roto2_style_dots
    ld de, #0000
IFNDEF DEMO_INTEGRATED
    call roto2_gen_bank

    ld hl, roto2_style_bayer
    ld de, #0800
    call roto2_gen_bank

    ld hl, roto2_style_scanlines
    ld de, #1000
    call roto2_gen_bank

    ld hl, roto2_style_boxes
    ld de, #2000
ENDIF
    jp roto2_gen_bank


roto2_gen_bank:
    ld (roto2_gen_style), hl
    ex de, hl
    call vdp_set_write_addr
    xor a
roto2_gen_tile_loop:
    push af
        ld b, a
        rlca
        rlca
        and 3
        ld c, a
        ld a, b
        rrca
        rrca
        rrca
        rrca
        and 3
        call roto2_emit_half_tile
    pop af
    push af
        ld b, a
        rrca
        rrca
        and 3
        ld c, a
        ld a, b
        and 3
        call roto2_emit_half_tile
    pop af
    inc a
    jr nz, roto2_gen_tile_loop
    ret


roto2_emit_half_tile:
    add a, a
    add a, a
    ld hl, (roto2_gen_style)
    ADD_HL_A
    ex de, hl
    ld a, c
    add a, a
    add a, a
    ld hl, (roto2_gen_style)
    ADD_HL_A
    ld b, 4
roto2_emit_half_loop:
    ld a, (hl)
    add a, a
    add a, a
    add a, a
    add a, a
    ex de, hl
    or (hl)
    ex de, hl
    out (VDP_DATA), a
    inc hl
    inc de
    djnz roto2_emit_half_loop
    ret


;===============================================
; ROM Data Tables
;===============================================

IFNDEF DEMO_INTEGRATED
roto2_bank_regs:
    db 0, 1, 2, 4
ENDIF

roto2_style_dots:               ; Bank 0: Glowing Halftone Dots / Orbs
    db #00, #00, #00, #00
    db #00, #04, #00, #00
    db #04, #0e, #04, #00
    db #06, #0f, #0f, #06

IFNDEF DEMO_INTEGRATED
roto2_style_bayer:              ; Bank 1: Ordered 4-Level Bayer Dither
    db #00, #00, #00, #00
    db #0a, #00, #05, #00
    db #0a, #05, #0a, #05
    db #0f, #0f, #0f, #0f

roto2_style_scanlines:          ; Bank 2: Retro 80s CRT Scanlines
    db #00, #00, #00, #00
    db #00, #06, #00, #00
    db #0f, #00, #0f, #00
    db #0f, #0f, #0f, #00

roto2_style_boxes:              ; Bank 3: Cyber Geometric Squares
    db #00, #00, #00, #00
    db #00, #06, #06, #00
    db #0e, #0a, #0e, #00
    db #0f, #0f, #0f, #0f
ENDIF

roto2_pal_synthwave:
    db #41, #51, #41, #51, #51, #d1, #51, #d1, #41, #51, #51, #d1, #51, #d1, #d1, #71
    db #51, #d1, #51, #d1, #d1, #71, #d1, #71, #51, #d1, #d1, #71, #d1, #71, #71, #f1

roto2_pal_mono:
    db #e1, #e1, #e1, #e1, #e1, #e1, #e1, #e1, #e1, #e1, #e1, #e1, #e1, #e1, #e1, #f1
    db #e1, #e1, #e1, #e1, #e1, #f1, #e1, #f1, #e1, #e1, #e1, #f1, #e1, #f1, #f1, #f1

roto2_pal_fire:
    db #61, #81, #61, #81, #81, #91, #81, #91, #61, #81, #81, #91, #81, #91, #91, #b1
    db #81, #91, #81, #91, #91, #b1, #91, #b1, #81, #91, #91, #b1, #91, #b1, #b1, #f1

roto2_pal_emerald:
    db #c1, #21, #c1, #21, #21, #31, #21, #31, #c1, #21, #21, #31, #21, #31, #31, #b1
    db #21, #31, #21, #31, #31, #b1, #31, #b1, #21, #31, #31, #b1, #31, #b1, #b1, #f1

IFNDEF DEMO_INTEGRATED
roto2_sin_table:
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
ELSE
roto2_sin_table:        equ demo_sin_table
ENDIF
