;-----------------------------------------------
; Tunnel8 Boot-Init, Perspective Scale Table & Relocatable RAM Dot Projector
;   - Standalone: included directly by asm/effects/tunnel8.asm
;   - Demo ROM:   ZX0 Stage 1 overlay ovl-tunnel8-init.zx0 (unpacked to #C000 before Frame 0!)
;-----------------------------------------------

t8_init_demo:
    ld a, T8_CENTER_X_DEMO
    ld (t8_base_cx), a
    ld a, T8_CENTER_Y_DEMO
    ld (t8_base_cy), a
    ld a, 1
    ld (t8_loop_mode), a
    xor a
    ld (t8_done), a

    ; Clear ONLY hidden Buffer 1 (active Buffer 0 keeps displaying morph's 32 dots seamlessly!):
    ld hl, T8_PAT_B
    ld bc, 8
    xor a
    call vdp_fill_vram
    ld hl, T8_NAM_B
    ld bc, 768
    xor a
    call vdp_fill_vram
    ld hl, T8_CLR_B
    ld bc, 32
    ld a, #41
    call vdp_fill_vram
IFNDEF DEMO_INTEGRATED
    jp t8_init_build_luts

t8_init:
    ld a, T8_CENTER_X_STD
    ld (t8_base_cx), a
    ld a, T8_CENTER_Y_STD
    ld (t8_base_cy), a
    xor a
    ld (t8_loop_mode), a
    ld (t8_done), a

    ld a, COLOR_WHITE
    ld (FORCLR), a
    ld a, COLOR_BLACK
    ld (BAKCLR), a
    ld (BDRCLR), a
    call INIT32
    call DISSCR

    ld a, 6
    ld b, 2
    call vdp_write_reg
    ld a, #7c
    ld b, 3
    call vdp_write_reg
    xor a
    ld b, 4
    call vdp_write_reg
    ld a, #36
    ld b, 5
    call vdp_write_reg

    ld hl, SPRATR1
    ld bc, 1
    ld a, #d0
    call vdp_fill_vram

    ld hl, T8_PAT_A
    ld bc, 8
    xor a
    call vdp_fill_vram
    ld hl, T8_PAT_B
    ld bc, 8
    xor a
    call vdp_fill_vram

    ld hl, T8_NAM_A
    ld bc, 768
    xor a
    call vdp_fill_vram
    ld hl, T8_NAM_B
    ld bc, 768
    xor a
    call vdp_fill_vram

    ld hl, T8_CLR_A
    ld bc, 32
    ld a, #41
    call vdp_fill_vram
    ld hl, T8_CLR_B
    ld bc, 32
    ld a, #41
    call vdp_fill_vram
ENDIF

t8_init_build_luts:
    ; 1. Build y -> namtbl_buf row address LUTs (#CB00 = lo, #CC00 = hi)
    ld hl, t8_y_nam_lo
    ld de, t8_y_nam_hi
    ld b, 192
    xor a
t8_init_ylut_loop:
    push af
        push bc
            and #f8
            ld c, a
            add a, a
            add a, a
            ld (hl), a
            ld a, c
            rlca
            rlca
            and #03
            add a, t8_namtbl_buf >> 8
            ld (de), a
        pop bc
    pop af
    inc l
    inc e
    inc a
    djnz t8_init_ylut_loop

    ; 2. Build x_col (#CD00), bitmask_1 (#CE00), bitmask_2 (#CF00)
    ld hl, t8_x_col
    ld de, t8_bitmask_1
    ld c, #80
    xor a
t8_init_xlut_loop:
    push af
        rrca
        rrca
        rrca
        and #1f
        ld (hl), a
        ld a, c
        ld (de), a
        inc d
        ld b, a
        srl b
        or b
        ld (de), a
        dec d
        rrc c
    pop af
    inc l
    inc e
    inc a
    jr nz, t8_init_xlut_loop

    ; 2b. Build t8_bitmask_3 (#E700): 3-pixel left-tile mask (#E0 >> (x&7))
    ld hl, t8_bitmask_3
    ld de, t8_bitmask_3_pat
    ld b, 32
t8_init_bm3_loop:
    push bc
        push de
            ld bc, 8
            ex de, hl
            ldir
            ex de, hl
        pop de
    pop bc
    djnz t8_init_bm3_loop

    ; 3. Build tid -> pat_buf address LUTs (#D000 = hi, #D100 = lo)
    ld hl, t8_pat_hi_lut
    ld de, t8_pat_lo_lut
    xor a
    ld (hl), a
    ld (de), a
    ld b, 1
t8_init_patlut_loop:
    inc l
    inc e
    ld a, b
    rlca
    rlca
    rlca
    and #07
    or t8_pat_buf >> 8
    ld (hl), a
    ld a, b
    add a, a
    add a, a
    add a, a
    ld (de), a
    inc b
    jr nz, t8_init_patlut_loop

    ; 4. Build 4 KB 16-bit perspective scale LUT (#D400..#E3FF, ZERO multiplies!)
    ld hl, t8_scale_table_16
    ld de, t8_mul_lut
    ld b, T8_NUM_SCALES
t8_init_mul_depth:
    push bc
        ld c, (hl)
        inc hl
        ld b, (hl)
        inc hl
        push hl
            ld hl, 128
            ld a, 64
t8_init_mul_mag:
            ex af, af'
            ld a, h
            ld (de), a
            inc de
            add hl, bc
            ex af, af'
            dec a
            jr nz, t8_init_mul_mag
        pop hl
    pop bc
    djnz t8_init_mul_depth

    ; 4b. Copy self-modifying dot projector to RAM (#E400) & build 512 B Quarter-Square LUT!
    ld hl, t8_dot_rom_start
    ld de, t8_dot_ram
    ld bc, t8_dot_rom_end - t8_dot_rom_start
    ldir

    ; qsq[n] = (n*n) >> 2 for n = 0..255 (incremental: qsq[n+1] = qsq[n] + ((n+1)>>1)!)
    ld hl, 0
    ld de, t8_qsq_lo
    xor a
t8_init_qsq_loop:
    ex af, af'
        ld a, l
        ld (de), a
        inc d
        ld a, h
        ld (de), a
        dec d
        inc e
    ex af, af'
    inc a
    jr z, t8_init_qsq_done
    ld c, a
    srl c
    ld b, 0
    add hl, bc
    jr t8_init_qsq_loop
t8_init_qsq_done:

IFNDEF DEMO_OVERLAY
    ; 5. Clear RAM buffers (in DEMO_OVERLAY, caller clears #C000..#CAFF after this overlay returns!)
    ld hl, t8_pat_buf
    ld bc, 2048 - 1
    call clear_memory
    ld hl, t8_namtbl_buf
    ld bc, 768 - 1
    call clear_memory
ENDIF

    xor a
    ld (t8_page), a
    ld (t8_frame_ready), a
    ld (t8_prev_alloc_cnt), a
    ld a, 1
    ld (t8_next_tile), a

    ld hl, t8_ring_z
    ld de, t8_ring_shape
    xor a
    ld b, T8_NUM_RINGS
t8_init_rings_loop:
    ld (hl), a
    inc hl
    push af
        ld a, T8_SHAPE_EMPTY
        ld (de), a
        inc de
    pop af
    add a, 16
    djnz t8_init_rings_loop

    ld a, T8_SHAPE_TRI
    ld (t8_ring_shape + 7), a

    xor a
    ld (t8_head_ring), a
    ld (t8_turn_x), a
    ld a, 64
    ld (t8_turn_y), a
    xor a
    ld (t8_bend_ramp), a
    ld a, 1
    ld (t8_spawn_cnt), a

IFNDEF DEMO_OVERLAY
    ld a, (t8_loop_mode)
    or a
    jr z, t8_init_std_on
ENDIF
    ; Demo mode: offset Ring 7 by +T8_Z_SPEED so Frame 0 lands at exact z=112 (z64=56, pixel-exact match!)
    ld a, T8_RING0_Z + T8_Z_SPEED
    ld (t8_ring_z + 7), a
    ret
IFNDEF DEMO_OVERLAY
t8_init_std_on:
    call ENASCR
    ret
ENDIF

t8_bitmask_3_pat:
    db #e0, #70, #38, #1c, #0e, #07, #03, #01

; 64-entry 16-bit hyperbolic perspective scale table: round(5200 / (d + 7))
t8_scale_table_16:
    dw 743, 650, 578, 520, 473, 433, 400, 371
    dw 347, 325, 306, 289, 274, 260, 248, 236
    dw 226, 217, 208, 200, 193, 186, 179, 173
    dw 168, 162, 158, 153, 149, 144, 141, 137
    dw 133, 130, 127, 124, 121, 118, 116, 113
    dw 111, 108, 106, 104, 102, 100,  98,  96
    dw  95,  93,  91,  90,  88,  87,  85,  84
    dw  83,  81,  80,  79,  78,  76,  75,  74

T8_DR_CX1:      equ t8_dot_ram + (t8_dr_cx1 - t8_dot_rom_start) + 1
T8_DR_CY1:      equ t8_dot_ram + (t8_dr_cy1 - t8_dot_rom_start) + 1
T8_DR_JP1:      equ t8_dot_ram + (t8_dr_jp1 - t8_dot_rom_start) + 1
T8_DR_CX2:      equ t8_dot_ram + (t8_dr_cx2 - t8_dot_rom_start) + 1
T8_DR_CY2:      equ t8_dot_ram + (t8_dr_cy2 - t8_dot_rom_start) + 1
T8_DR_JP2:      equ t8_dot_ram + (t8_dr_jp2 - t8_dot_rom_start) + 1
T8_DR_CX3:      equ t8_dot_ram + (t8_dr_cx3 - t8_dot_rom_start) + 1
T8_DR_CY3:      equ t8_dot_ram + (t8_dr_cy3 - t8_dot_rom_start) + 1
T8_DR_JP3:      equ t8_dot_ram + (t8_dr_jp3 - t8_dot_rom_start) + 1
T8_DR_CX4:      equ t8_dot_ram + (t8_dr_cx4 - t8_dot_rom_start) + 1
T8_DR_CY4:      equ t8_dot_ram + (t8_dr_cy4 - t8_dot_rom_start) + 1
T8_DR_JP4:      equ t8_dot_ram + (t8_dr_jp4 - t8_dot_rom_start) + 1
T8_DR_RET:      equ t8_dot_ram + (t8_dr_ret - t8_dot_rom_start)
T8_DR_DJNZ:     equ t8_dot_ram + (t8_dr_ret - t8_dot_rom_start) + 1
T8_DR_QDONE_LO: equ t8_dot_ram + (t8_dr_qdone - t8_dot_rom_start) + 1
T8_SYM_RAM:     equ t8_dot_ram + (t8_sym_ram - t8_dot_rom_start)
T8_SQ_CX1:      equ t8_dot_ram + (t8_sq_cx1 - t8_dot_rom_start) + 1
T8_SQ_CX2:      equ t8_dot_ram + (t8_sq_cx2 - t8_dot_rom_start) + 1
T8_SQ_CY1:      equ t8_dot_ram + (t8_sq_cy1 - t8_dot_rom_start) + 1
T8_SQ_CY2:      equ t8_dot_ram + (t8_sq_cy2 - t8_dot_rom_start) + 1
T8_SQ_CALL1:    equ t8_dot_ram + (t8_sq_call1 - t8_dot_rom_start) + 1
T8_SQ_CALL2:    equ t8_dot_ram + (t8_sq_call2 - t8_dot_rom_start) + 1

t8_dot_rom_start:
    ; --- Quadrant 1: (+x, +y) ---
t8_dr_q1:
    ld a, (de)
    inc de
    or a
    jr z, t8_dr_q2
    ld b, a
    ld a, (t8_dr_pp_loop - (t8_dr_ret + 2)) & #ff
    ld (T8_DR_DJNZ), a
    ld a, (t8_dot_ram + (t8_dr_q2 - t8_dot_rom_start)) & #ff
    ld (T8_DR_QDONE_LO), a
t8_dr_pp_loop:
    ld a, (de)
    inc de
    or c
    ld l, a
    ld a, (hl)
t8_dr_cx1:
    add a, 0
    jr c, t8_dr_skipy
    ex af, af'
    ld a, (de)
    inc de
    or c
    ld l, a
    ld a, (hl)
t8_dr_cy1:
    add a, 0
    jr c, t8_dr_ret
    cp 192
    jr nc, t8_dr_ret
    exx
t8_dr_jp1:
    jp 0

    ; --- Quadrant 2: (-x, +y) ---
t8_dr_q2:
    ld a, (de)
    inc de
    or a
    jr z, t8_dr_q3
    ld b, a
    ld a, (t8_dr_np_loop - (t8_dr_ret + 2)) & #ff
    ld (T8_DR_DJNZ), a
    ld a, (t8_dot_ram + (t8_dr_q3 - t8_dot_rom_start)) & #ff
    ld (T8_DR_QDONE_LO), a
t8_dr_np_loop:
    ld a, (de)
    inc de
    or c
    ld l, a
t8_dr_cx2:
    ld a, 0
    sub (hl)
    jr c, t8_dr_skipy
    ex af, af'
    ld a, (de)
    inc de
    or c
    ld l, a
    ld a, (hl)
t8_dr_cy2:
    add a, 0
    jr c, t8_dr_ret
    cp 192
    jr nc, t8_dr_ret
    exx
t8_dr_jp2:
    jp 0

    ; --- Shared Center Dispatch (within +/-75 B of ALL 4 quadrant loops!) ---
t8_dr_skipy:
    inc de
t8_dr_ret:
    djnz t8_dr_pp_loop
t8_dr_qdone:
    jp t8_dot_ram

    ; --- Quadrant 3: (+x, -y) ---
t8_dr_q3:
    ld a, (de)
    inc de
    or a
    jr z, t8_dr_q4
    ld b, a
    ld a, (t8_dr_pn_loop - (t8_dr_ret + 2)) & #ff
    ld (T8_DR_DJNZ), a
    ld a, (t8_dot_ram + (t8_dr_q4 - t8_dot_rom_start)) & #ff
    ld (T8_DR_QDONE_LO), a
t8_dr_pn_loop:
    ld a, (de)
    inc de
    or c
    ld l, a
    ld a, (hl)
t8_dr_cx3:
    add a, 0
    jr c, t8_dr_skipy
    ex af, af'
    ld a, (de)
    inc de
    or c
    ld l, a
t8_dr_cy3:
    ld a, 0
    sub (hl)
    jr c, t8_dr_ret
    exx
t8_dr_jp3:
    jp 0

    ; --- Quadrant 4: (-x, -y) ---
t8_dr_q4:
    ld a, (de)
    inc de
    or a
    ret z
    ld b, a
    ld a, (t8_dr_nn_loop - (t8_dr_ret + 2)) & #ff
    ld (T8_DR_DJNZ), a
    ld a, (t8_dot_ram + (t8_dr_done - t8_dot_rom_start)) & #ff
    ld (T8_DR_QDONE_LO), a
t8_dr_nn_loop:
    ld a, (de)
    inc de
    or c
    ld l, a
t8_dr_cx4:
    ld a, 0
    sub (hl)
    jr c, t8_dr_skipy
    ex af, af'
    ld a, (de)
    inc de
    or c
    ld l, a
t8_dr_cy4:
    ld a, 0
    sub (hl)
    jr c, t8_dr_ret
    exx
t8_dr_jp4:
    jp 0
t8_dr_done:
    ret

    ; --- 4-Way Symmetric On-Screen Quad Projector (61 B, lives right in #E4AA..#E4E6!) ---
t8_sym_ram:
    ld a, (de)
    inc de
    ld b, a
t8_sq_loop:
    ld a, (de)
    inc de
    or c
    ld l, a
    ld a, (hl)
    ex af, af'
    ld a, (de)
    inc de
    or c
    ld l, a
    ld a, (hl)
    exx
    ld l, a
    ex af, af'
    ld h, a
t8_sq_cx1:
    ld a, 0
    add a, h
    ld d, a
t8_sq_cx2:
    ld a, 0
    sub h
    ld e, a
t8_sq_cy1:
    ld a, 0
    sub l
    push af
t8_sq_cy2:
    ld a, 0
    add a, l
    push de
t8_sq_call1:
        call 0
    pop de
    pop af
t8_sq_call2:
    call 0
    exx
    djnz t8_sq_loop
    ld a, (de)
    or a
    ret z
    inc de
    or c
    ld l, a
    ld a, (hl)
    ex af, af'
    ld a, (de)
    or c
    ld l, a
    ld a, (hl)
    exx
    jp t8_sym_axial
t8_dot_rom_end:
