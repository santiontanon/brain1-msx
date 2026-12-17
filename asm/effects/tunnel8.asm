;-----------------------------------------------
; Tunnel8 — Turbo Portal-Clipped Hybrid "Dense Dotted-Outline" 3D Morphing Tunnel
;           (8 Rings x 32 Dense Glowing Dots, Direct-to-Aperture 96-Band Portal,
;            Scale-Invariant Constant ROM Slopes & Left-Right Symmetry,
;            Double-Buffered Screen 1, VBlank 768 B ISR Burst!)
;
; Zero-compromise speed architecture:
;   - Single-pass inline dot projection + portal culling (zero t8_ap_top/bot
;     test per dot because all closed bands hold [255, 0]!).
;   - 3 specialized occluded dot loops (1x1 with fully inlined plot + tile hit,
;     2x1, 2x2) -> zero per-dot size dispatch!
;   - Direct in-place portal merge into t8_ap_l/t8_ap_r (NO t8_ring_l/r buffers,
;     NO 96-band t8_merge_loop — only scans inward from k_top/k_bot!).
;   - Scale-invariant constant 8.8 ROM slopes + left-right symmetry:
;       * ZERO division, ZERO reciprocal table, ZERO runtime slope multiplies!
;       * Rect: 2 vertical merges; "1": 1 exact -2px/band serif + vertical merges;
;         6-Point Star & Circle: symmetric unsigned 8.8 loop updates BOTH walls at once!
;-----------------------------------------------

T8_SHAPE_TRI:           equ 0
T8_SHAPE_TR_A:          equ 1
T8_SHAPE_TR_B:          equ 2
T8_SHAPE_RECT:          equ 3
T8_SHAPE_RS_A:          equ 4
T8_SHAPE_RS_B:          equ 5
T8_SHAPE_STAR:          equ 6
T8_SHAPE_SC_A:          equ 7
T8_SHAPE_SC_B:          equ 8
T8_SHAPE_CIRCLE:        equ 9
T8_SHAPE_EMPTY:         equ #ff

T8_CENTER_X_STD:        equ 128         ; standalone tunnel center X
T8_CENTER_Y_STD:        equ 96          ; standalone tunnel center Y
T8_CENTER_X_DEMO:       equ 131         ; demo center X (exact match w/ letter 'A' center!)
T8_CENTER_Y_DEMO:       equ 95          ; demo center Y (tight y=79..111 match w/ letter 'A'!)
T8_RING0_Z:             equ 112         ; spawn Z of Ring 7 (z64 = 56 -> matches morph's 32 dots!)

T8_Z_MAX:               equ 128         ; 8 rings x 16 units spacing
T8_Z_SPEED:             equ 3           ; 1.5x faster forward speed!
T8_TURN_X_SPEED:        equ 2
T8_TURN_Y_SPEED:        equ 1
T8_MAX_BEND:            equ 36          ; expressive winding 3D curves
T8_CYCLE_LEN:           equ 56          ; 4 halved main shapes (8,7,7,8) + 6 morph shapes (3x6) + 8 empty exit rings

T8_PAT_A:               equ #0000       ; Reg 4 = 0
T8_PAT_B:               equ #0800       ; Reg 4 = 1
T8_NAM_A:               equ #1800       ; Reg 2 = 6
T8_NAM_B:               equ #1c00       ; Reg 2 = 7
T8_CLR_A:               equ #1f00       ; Reg 3 = #7C
T8_CLR_B:               equ #1f40       ; Reg 3 = #7D


IFNDEF DEMO_INTEGRATED
;-----------------------------------------------
; Installs custom VBlank ISR (768 B Name Table blast + Reg 2/4/3 swap BEFORE music)
t8_setup_interrupt:
    ld hl, t8_isr_rom_start
    ld de, t8_isr_ram
    ld bc, t8_isr_rom_end - t8_isr_rom_start
    ldir
    ld a, JP_OPCODE
    di
        ld (TIMI), a
        ld hl, t8_isr_ram
        ld (TIMI + 1), hl
    ei
    ret


t8_isr_rom_start:
    push af
    push bc
    push de
    push hl
    push ix
    push iy
        ld hl, interrupt_cycle
        inc (hl)

        ld a, (t8_frame_ready)
        or a
        jr z, t8_isr_skip_blast
        xor a
        ld (t8_frame_ready), a
        call t8_vblank_blast_and_swap
t8_isr_skip_blast:
        call update_sound
    pop iy
    pop ix
    pop hl
    pop de
    pop bc
    pop af
    ei
    ret
t8_isr_rom_end:
ENDIF


t8_vblank_blast_and_swap:
    ld a, (t8_page)
    xor 1
    ld (t8_page), a
    or a
    jr nz, t8_vb_to_b

    xor a
    out (VDP_CTRL), a
    ld a, (T8_NAM_A >> 8) | #40
    out (VDP_CTRL), a
    call t8_blast_768_outi
    ld a, 6
    out (VDP_CTRL), a
    ld a, #82
    out (VDP_CTRL), a
    xor a
    out (VDP_CTRL), a
    ld a, #84
    out (VDP_CTRL), a
    ld a, #7c
    out (VDP_CTRL), a
    ld a, #83
    out (VDP_CTRL), a
    ret

t8_vb_to_b:
    xor a
    out (VDP_CTRL), a
    ld a, (T8_NAM_B >> 8) | #40
    out (VDP_CTRL), a
    call t8_blast_768_outi
    ld a, 7
    out (VDP_CTRL), a
    ld a, #82
    out (VDP_CTRL), a
    ld a, 1
    out (VDP_CTRL), a
    ld a, #84
    out (VDP_CTRL), a
    ld a, #7d
    out (VDP_CTRL), a
    ld a, #83
    out (VDP_CTRL), a
    ret


t8_blast_768_outi:
    ld hl, t8_namtbl_buf
    ld c, VDP_DATA
    ld a, 12
t8_blast_chunk:
    rept 64
        outi
    endm
    dec a
    jp nz, t8_blast_chunk
    ret


IFNDEF DEMO_INTEGRATED
    include "tunnel8-init.asm"
ENDIF


;-----------------------------------------------
; Advances 8-ring tunnel choreography, renders rings CLOSEST -> FARTHEST
; through the shrinking direct-merge coarse portal, and reverse-paints colors!
t8_update:
    ; 1. Fast 128-byte chunked interrupt-safe stack-blast clear of t8_namtbl_buf (768 B)
    ;    + allocated tiles of t8_pat_buf (~5.8 T/byte!) — shared 128B blast loop!
    ld de, 0
    ld hl, t8_namtbl_buf + 768
    ld b, 6                     ; 6 x 128 B = 768 B!
    call t8_clear_chunks_128

    ld a, (t8_prev_alloc_cnt)
    or a
    jr z, t8_clear_done
    ld c, a
    inc a
    jr z, t8_cp_end_full
    ld h, t8_pat_lo_lut >> 8
    ld l, a
    ld a, (hl)
    dec h
    ld h, (hl)
    ld l, a
    jr t8_cp_have_end
t8_cp_end_full:
    ld hl, t8_pat_buf + 2048
t8_cp_have_end:
    ld a, c
    rrca
    rrca
    rrca
    rrca
    and #0f                     ; tiles / 16 = 128 B chunks!
    jr z, t8_cp_do_rem
    ld b, a
    call t8_clear_chunks_128

t8_cp_do_rem:
    ld a, c
    and 15
    jr z, t8_clear_done
    ld b, a
    di
    ld (t8_sp_save), sp
    ld sp, hl
t8_cp_rem8:
    push de
    push de
    push de
    push de
    djnz t8_cp_rem8
    ld sp, (t8_sp_save)
    ei

t8_clear_done:
    ld a, 1
    ld (t8_next_tile), a

    ld hl, t8_clrtbl_buf
    ld bc, 32 - 1
    ld a, #41
    call clear_memory_a

    ; 2. Advance 3D winding S-curve phases, smooth bend ramp & precompute frame_bx/by!
    ld hl, t8_turn_x
    ld a, (hl)
    add a, T8_TURN_X_SPEED
    ld (hl), a

    ld hl, t8_turn_y
    ld a, (hl)
    add a, T8_TURN_Y_SPEED
    ld (hl), a

    ld a, (t8_spawn_cnt)
    cp 6
    jr c, t8_bend_straight
    cp 78
    jr nc, t8_bend_straight
    ld a, (t8_bend_ramp)
    cp T8_MAX_BEND
    jr nc, t8_bend_done
    inc a
    ld (t8_bend_ramp), a
    jr t8_bend_done
t8_bend_straight:
    ld a, (t8_bend_ramp)
    or a
    jr z, t8_bend_done
    dec a
    ld (t8_bend_ramp), a
t8_bend_done:
    ; Precompute signed frame_bx = (sin(turn_x) * bend_ramp) >> 7 (-36..+36)
    ;            signed frame_by = (sin(turn_y) * bend_ramp * 3) >> 9 (-27..+27)
    ld a, (t8_bend_ramp)
    ld e, a
    push de
        ld a, (t8_turn_x)
        ld hl, t8_sin_table
        ADD_HL_A
        ld a, (hl)
        call t8_qmul_s7
        ld (t8_frame_bx), a
    pop de
    ld a, (t8_turn_y)
    ld hl, t8_sin_table
    ADD_HL_A
    ld a, (hl)
    call t8_qmul_s7
    ld c, a
    sra c
    sra c                       ; /4
    sub c                       ; * 3/4 -> -27..+27!
    ld (t8_frame_by), a

    ; 3. Advance all 8 rings toward camera (z -= T8_Z_SPEED; wrap mod 128)
    ld b, T8_NUM_RINGS
    ld c, 0
t8_adv_loop:
    ld hl, t8_ring_z
    ld a, c
    ADD_HL_A
    ld a, (hl)
    sub T8_Z_SPEED
    jr nc, t8_adv_no_wrap
    add a, T8_Z_MAX
    ld (hl), a

    ld a, (t8_head_ring)
    inc a
    cp T8_NUM_RINGS
    jr c, t8_head_ok
    xor a
t8_head_ok:
    ld (t8_head_ring), a

    ld a, (t8_spawn_cnt)
    ld hl, t8_spawn_sched
t8_sched_loop:
    cp (hl)
    inc hl
    jr c, t8_sched_hit
    inc hl
    jr t8_sched_loop
t8_sched_hit:
    ld d, (hl)
    ld hl, t8_ring_shape
    ld a, c
    ADD_HL_A
    ld (hl), d

    ld a, (t8_spawn_cnt)
    cp T8_CYCLE_LEN
    jr nc, t8_sc_done_cap
    inc a
    cp T8_CYCLE_LEN
    jr c, t8_sc_ok
    ld d, a
    ld a, (t8_loop_mode)
    or a
    jr nz, t8_sc_keep_cap
    xor a
    jr t8_sc_ok
t8_sc_keep_cap:
    ld a, d
t8_sc_ok:
    ld (t8_spawn_cnt), a
t8_sc_done_cap:
    jr t8_adv_next

t8_adv_no_wrap:
    ld (hl), a
t8_adv_next:
    inc c
    djnz t8_adv_loop

    ; 4. Initialize portal state (uninit -> first non-empty ring writes ap_l/r directly!)
    xor a
    ld (t8_ap_top), a
    ld (t8_drawn_rings), a
    ld a, 191
    ld (t8_ap_bot), a
    ld a, 1
    ld (t8_ap_uninit), a

    ; 5. Render rings CLOSEST -> FARTHEST with shrinking direct-merge portal!
    ld a, (t8_head_ring)
    ld c, a
    ld b, T8_NUM_RINGS
t8_draw_rings_loop:
    ld a, b
    ld (t8_rings_left), a       ; 1 = deepest ring -> skip portal update!
    push bc
        call t8_process_ring    ; Carry = 1 -> portal closed (early-out!)
    pop bc
    jr c, t8_rings_done
    ld a, c
    inc a
    cp T8_NUM_RINGS
    jr c, t8_next_ring_ok
    xor a
t8_next_ring_ok:
    ld c, a
    djnz t8_draw_rings_loop

t8_rings_done:
    ; 6. Reverse-paint 32 B Screen 1 Color Table (FARTHEST -> CLOSEST)
    ld a, (t8_drawn_rings)
    or a
    jr nz, t8_clr_has_rings
    ; If finite demo mode finished all 86 rings & screen is now empty, signal t8_done = 1!
    ld a, (t8_loop_mode)
    or a
    jr z, t8_clr_done
    ld a, (t8_spawn_cnt)
    cp T8_CYCLE_LEN
    jr c, t8_clr_done
    ld a, 1
    ld (t8_done), a
    jr t8_clr_done
t8_clr_has_rings:
    ld a, (t8_drawn_rings)
    ld b, a
    ld c, a
    add a, a
    add a, c
    ld hl, t8_ring_log
    ADD_HL_A
    ex de, hl

t8_clr_rev_loop:
    push bc
        dec de
        ld a, (de)
        ex af, af'
        dec de
        ld a, (de)
        ld b, a
        dec de
        ld a, (de)
        cp b
        jr z, t8_clr_rev_next

        push de
            ld d, a
            ld a, b
            dec a
            rrca
            rrca
            rrca
            and #1f
            ld c, a
            ld a, d
            rrca
            rrca
            rrca
            and #1f
            ld b, a
            ld hl, t8_clrtbl_buf
            ADD_HL_A
            ex af, af'
            ld d, a
t8_clr_grp_loop:
            ld (hl), d
            inc hl
            ld a, b
            cp c
            jr z, t8_clr_grp_done
            inc b
            jr t8_clr_grp_loop
t8_clr_grp_done:
        pop de
t8_clr_rev_next:
    pop bc
    djnz t8_clr_rev_loop

t8_clr_done:
    ld a, (t8_next_tile)
    dec a
    ld (t8_prev_alloc_cnt), a
    ret


; Shared 128-byte chunked stack-blast clearer (DE = 0, HL = top ptr, B = chunk count)
t8_clear_chunks_128:
    di
    ld (t8_sp_save), sp
    ld sp, hl
    rept 64
        push de
    endm
    ld sp, (t8_sp_save)
    ei
    ld a, l
    sub 128
    ld l, a
    jr nc, t8_cc128_ok
    dec h
t8_cc128_ok:
    djnz t8_clear_chunks_128
    ret


;-----------------------------------------------
; Uploads dynamic patterns (1..N) + 32 B Color Table to HIDDEN VRAM (active display)
t8_upload_hidden_pat_clr:
    ld a, (t8_page)
    or a
    jr nz, t8_up_to_a
    ld de, T8_PAT_B + 8
    call t8_upload_patterns_safe
    ld hl, t8_clrtbl_buf
    ld de, T8_CLR_B
    jp t8_upload_32_safe

t8_up_to_a:
    ld de, T8_PAT_A + 8
    call t8_upload_patterns_safe
    ld hl, t8_clrtbl_buf
    ld de, T8_CLR_A
    jp t8_upload_32_safe


; Unrolled 8-byte pattern upload (27 Z80 T / 31 real MSX1 T with M1 wait states!)
t8_upload_patterns_safe:
    ld a, (t8_prev_alloc_cnt)
    or a
    ret z
    push af
        ex de, hl
        call vdp_set_write_addr
    pop af
    ld d, a
    ld hl, t8_pat_buf + 8
    ld c, VDP_DATA
t8_up_pat_tile_loop:
    rept 7
        outi                    ; 16 Z80 T (18 MSX1 T)
        ld a, 0                 ;  7 Z80 T ( 8 MSX1 T)
        nop                     ;  4 Z80 T ( 5 MSX1 T) -> 31 MSX1 T (> 29 T safe!)
    endm
    outi                        ; 16 Z80 T (18 MSX1 T)
    dec d                       ;  4 Z80 T ( 5 MSX1 T)
    jp nz, t8_up_pat_tile_loop  ; 10 Z80 T (11 MSX1 T) -> 34 MSX1 T! (216 Z80 T/tile!)
    ret


t8_upload_32_safe:
    push hl
        ex de, hl
        call vdp_set_write_addr
    pop hl
    ld c, VDP_DATA
    ld b, 32
t8_up_32_loop:
    outi
    nop
    jr nz, t8_up_32_loop
    ret


;===============================================
; Per-Ring Processing: Single-Pass Dot Plot -> Direct In-Place Portal Update!
;===============================================

t8_process_ring:
    ld hl, t8_ring_shape
    ld a, c
    ADD_HL_A
    ld a, (hl)
    cp T8_SHAPE_EMPTY
    jr nz, t8_pr_not_empty
    or a                        ; Carry = 0
    ret

t8_pr_not_empty:
    ld (t8_cur_shape), a

    ; Read z (0..127) -> z64 = z >> 1 (0..63)
    ld hl, t8_ring_z
    ld a, c
    ADD_HL_A
    ld a, (hl)
    srl a
    ld (t8_cur_z64), a

    ; Fast depth-table lookup for neon color & 3-tier dot size (0=1x1, 1=2x1, 2=2x2)
    ld hl, t8_depth_color
    ADD_HL_A
    ld a, (hl)
    ld (t8_cur_color), a
    ld a, (t8_cur_z64)
    ld hl, t8_depth_size
    ADD_HL_A
    ld a, (hl)
    ld (t8_cur_size), a

    ; Compute 3D bent center (cx, cy) via 55-T Quarter-Square LUT (zero software mul!)
    ld a, (t8_cur_z64)
    ld hl, t8_curve_w
    ADD_HL_A
    ld e, (hl)                  ; E = curve_w_128 (0..127)
    push de
        ld a, (t8_frame_bx)
        call t8_qmul_s7
        ld hl, t8_base_cx
        add a, (hl)
        ld (t8_cur_cx), a
        ld (T8_DR_CX1), a
        ld (T8_DR_CX2), a
        ld (T8_DR_CX3), a
        ld (T8_DR_CX4), a
    pop de
    ld a, (t8_frame_by)
    call t8_qmul_s7
    ld hl, t8_base_cy
    add a, (hl)
    ld (t8_cur_cy), a
    ld (T8_DR_CY1), a
    ld (T8_DR_CY2), a
    ld (T8_DR_CY3), a
    ld (T8_DR_CY4), a

    ; Compute mul_lut_hi & L_base (passed in H & C — ZERO L_base patches!)
    ld a, (t8_cur_z64)
    ld c, a
    rrca
    rrca
    and #0f
    add a, t8_mul_lut >> 8
    ld (t8_cur_lut_hi), a
    ld a, c
    rrca
    rrca
    and #c0
    ld (t8_cur_lut_lo), a

    ; Save start_tid on stack for reverse color-table logging + load C' = next_tile!
    ld a, (t8_next_tile)
    push af
    exx
        ld c, a                 ; Shadow C' = next_tile for ALL 32 dots of this ring!
    exx

    ; --- FAST PATH CHECK: 4-Way Symmetric On-Screen Quad Engine (Shapes 3..9!) ---
    ; Eligible when: occluded (ap_uninit == 0) AND shape >= 3 AND full ring strictly on-screen!
    ld a, (t8_ap_uninit)
    or a
    jr nz, t8_use_quad4
    ld a, (t8_cur_shape)
    cp 3
    jr c, t8_use_quad4
    ; Check strict on-screen bounds using max_m = mul_lut[z64][60]!
    ld a, (t8_cur_lut_hi)
    ld h, a
    ld a, (t8_cur_lut_lo)
    or 60
    ld l, a
    ld b, (hl)                  ; B = max_m (0..183)
    ld a, (t8_cur_cx)
    cp b
    jr c, t8_use_quad4          ; cx < max_m (left off-screen possible)
    add a, b
    jr c, t8_use_quad4          ; cx + max_m > 255 (right off-screen possible)
    ld a, (t8_cur_cy)
    cp b
    jr c, t8_use_quad4          ; cy < max_m (top off-screen possible)
    add a, b
    jr c, t8_use_quad4          ; cy + max_m > 255
    cp 192
    jr nc, t8_use_quad4         ; cy + max_m >= 192 (bottom off-screen possible)

    ; === 4-WAY SYMMETRIC ON-SCREEN QUAD ENGINE (16 LUT lookups + shared-Y pair plotters!) ===
    ld a, (t8_cur_cx)
    ld (T8_SQ_CX1), a
    ld (T8_SQ_CX2), a
    ld a, (t8_cur_cy)
    ld (T8_SQ_CY1), a
    ld (T8_SQ_CY2), a
    ld a, (t8_cur_size)
    or a
    jr z, t8_sel_p1x1
    dec a
    jr z, t8_sel_p2x2
    ld hl, t8_pair_3x3
    jr t8_patch_sq
t8_sel_p2x2:
    ld hl, t8_pair_2x2
    jr t8_patch_sq
t8_sel_p1x1:
    ld hl, t8_pair_1x1
t8_patch_sq:
    ld (T8_SQ_CALL1), hl
    ld (T8_SQ_CALL2), hl
    ld a, (t8_cur_shape)
    add a, a
    ld hl, t8_sym_ptrs
    ADD_HL_A
    ld e, (hl)
    inc hl
    ld d, (hl)                  ; DE = symmetric quad table
    ld a, (t8_cur_lut_hi)
    ld h, a                     ; H = mul_lut_hi
    ld a, (t8_cur_lut_lo)
    ld c, a                     ; C = L_base
    call T8_SYM_RAM
    jr t8_dots_save_nt

t8_use_quad4:
    ; Select ROM dot handler ONCE per ring (direct unocc vs occ 1x1 / 2x2 / 3x3!)
    ld a, (t8_ap_uninit)
    or a
    jr z, t8_sel_occ_h
    ld a, (t8_cur_size)
    or a
    jr z, t8_sel_u1x1
    dec a
    jr z, t8_sel_u2x2
    ld hl, t8_unocc_3x3
    jr t8_patch_h
t8_sel_u2x2:
    ld hl, t8_unocc_2x2
    jr t8_patch_h
t8_sel_u1x1:
    ld hl, t8_unocc_1x1
    jr t8_patch_h
t8_sel_occ_h:
    ld a, (t8_cur_size)
    or a
    jr z, t8_sel_1x1
    dec a
    jr z, t8_sel_2x2
    ld hl, t8_occ_3x3
    jr t8_patch_h
t8_sel_2x2:
    ld hl, t8_occ_2x2
    jr t8_patch_h
t8_sel_1x1:
    ld hl, t8_occ_1x1
t8_patch_h:
    ld (T8_DR_JP1), hl
    ld (T8_DR_JP2), hl
    ld (T8_DR_JP3), hl
    ld (T8_DR_JP4), hl

    ; --- PASS 1 (General / Clipping): 4-Quadrant RAM Self-Modifying 32-Dot Projector! ---
    ld a, (t8_cur_shape)
    add a, a
    ld hl, t8_dot_ptrs
    ADD_HL_A
    ld e, (hl)
    inc hl
    ld d, (hl)                  ; DE = quadrant-sorted ROM 32-dot list
    ld a, (t8_cur_lut_hi)
    ld h, a                     ; H = mul_lut high byte (#D4..#E3)
    ld a, (t8_cur_lut_lo)
    ld c, a                     ; C = L_base (#00/#40/#80/#C0)
    call t8_dot_ram

t8_dots_save_nt:
    exx
        ld a, c                 ; write back updated next_tile from shadow C'!
    exx
    ld (t8_next_tile), a

t8_dots_plotted:
    ; Log [start_tid, end_tid, color] for reverse color-table painting
    pop af
    ld d, a
    ld a, (t8_drawn_rings)
    ld c, a
    add a, a
    add a, c
    ld hl, t8_ring_log
    ADD_HL_A
    ld (hl), d
    inc hl
    ld a, (t8_next_tile)
    ld (hl), a
    inc hl
    ld a, (t8_cur_color)
    ld (hl), a
    ld a, c
    inc a
    ld (t8_drawn_rings), a

    ; --- PASS 2: Only update portal on the closest 4 rings (skip 4 farthest pinpoint rings!) ---
    ld a, (t8_rings_left)
    cp 5
    jr nc, t8_do_portal_dispatch
    or a                        ; Carry = 0
    ret

t8_do_portal_dispatch:
    ; Dispatch across all 10 shapes (4 main + 6 intermediate morphs) via parameterized updaters!
    ld a, (t8_cur_shape)
    cp 3
    jp z, t8_portal_shape_rect
    jr nc, t8_pd_sym
    ; Shapes 0, 1, 2 (Triangle, Tri->Rect 33%, Tri->Rect 67%): 4-byte descriptor -> IX!
    add a, a
    add a, a
    ld e, a
    ld d, 0
    ld ix, t8_ptri_descs
    add ix, de
    jp t8_portal_shape_tri_param

t8_pd_sym:
    cp 7
    jr nc, t8_pd_6edge
    ; Shapes 4, 5, 6 (Rect->Star 33%, 67%, Star6): 14-byte descriptor -> IX!
    sub 4
    ld e, a
    add a, a                    ; *2
    ld d, a
    add a, a                    ; *4
    add a, a                    ; *8
    add a, a                    ; *16
    sub d                       ; *14!
    ld e, a
    ld d, 0
    ld ix, t8_p4_descs
    add ix, de
    jp t8_portal_4edge_param

t8_pd_6edge:
    ; Shapes 7, 8, 9 (Star->Circle 33%, 67%, Circle): 19-byte descriptor -> IX!
    sub 7
    ld d, a
    add a, a                    ; *2
    ld e, a
    add a, a                    ; *4
    add a, a                    ; *8
    add a, a                    ; *16
    add a, e                    ; *18
    add a, d                    ; *19!
    ld e, a
    ld d, 0
    ld ix, t8_p6_descs
    add ix, de
    jp t8_portal_6edge_param


;===============================================
; Direct-to-Aperture Portal Updaters (Zero Multiply, Constant 8.8 Slopes!)
;===============================================

; Helper: Look up t8_mul_lut[z64][A] -> A (preserves BC, DE!)
t8_lut_mag:
    ld l, a
    ld a, (t8_cur_lut_lo)
    or l
    ld l, a
    ld a, (t8_cur_lut_hi)
    ld h, a
    ld a, (hl)
    ret

; Helper: ONE lookup of m = mul_lut[z64][A] -> A = m, DE = cy - m (s16), HL = cy + m (s16)
t8_cy_pm_mag:
    call t8_lut_mag
    ld c, a
    ld a, (t8_cur_cy)
    ld b, a
    sub c
    ld e, a
    sbc a, a
    ld d, a                     ; DE = cy - m (s16)
    ld a, b
    add a, c
    ld l, a
    ld a, 0
    adc a, 0
    ld h, a                     ; HL = cy + m (s16)
    ld a, c                     ; A = m
    ret

; Helper: Compute signed 16-bit HL = cy - mul_lut[z64][A]
t8_cy_minus_mag:
    call t8_lut_mag
    ld e, a
    ld a, (t8_cur_cy)
    sub e
    ld l, a
    sbc a, a
    ld h, a
    ret

; Helper: Compute signed 16-bit HL = cy + mul_lut[z64][A]
t8_cy_plus_mag:
    call t8_lut_mag
    ld e, a
    ld a, (t8_cur_cy)
    add a, e
    ld l, a
    ld a, 0
    adc a, 0
    ld h, a
    ret

; Helper: Compute clamped u8 A = clamp(cx - mul_lut[z64][A], 0, 255)
t8_cx_minus_mag_c:
    call t8_lut_mag
    ld e, a
    ld a, (t8_cur_cx)
    sub e
    ret nc
    xor a
    ret

; Helper: Compute clamped u8 A = clamp(cx + mul_lut[z64][A], 0, 255)
t8_cx_plus_mag_c:
    call t8_lut_mag
    ld e, a
    ld a, (t8_cur_cx)
    add a, e
    ret nc
    ld a, 255
    ret


;-----------------------------------------------
; Begins direct portal update for a ring spanning signed 16-bit [DE = y_top .. HL = y_bot]:
;   - Rejects (Carry = 1) if ring is completely above ap_top or below ap_bot!
;   - Closes shaved top/bottom bands to [ap_l=255, ap_r=0]!
;   - Sets t8_cur_ktop, t8_cur_kbot, and updates t8_ap_top/bot to [k_top*2 .. k_bot*2+1].
t8_portal_begin:
    ; Check y_bot (HL) < ap_top?
    ld a, (t8_ap_top)
    ld b, a
    ld a, (t8_ap_bot)
    ld c, a
    bit 7, h
    jr nz, t8_pb_closed
    ld a, h
    or a
    jr nz, t8_pb_bot_ok
    ld a, l
    cp b
    jr c, t8_pb_closed
t8_pb_bot_ok:
    ; Check y_top (DE) > ap_bot?
    bit 7, d
    jr nz, t8_pb_top_ok
    ld a, d
    or a
    jr nz, t8_pb_closed
    ld a, c
    cp e
    jr c, t8_pb_closed
t8_pb_top_ok:
    ; Clamp y_bot (HL) to [B..C] -> k_bot (0..47, 4-scanline bands!)
    push de
        call t8_clamp_hl_bc
        rrca
        rrca
        and #3f
        ld (t8_cur_kbot), a
    pop hl                      ; HL = y_top
    call t8_clamp_hl_bc
    rrca
    rrca
    and #3f
    ld (t8_cur_ktop), a

    ; Close shaved top bands [old_top4 .. k_top - 1] to [255, 0]
    ld a, b                     ; old ap_top
    rrca
    rrca
    and #3f
    ld e, a                     ; E = old_top4
    ld a, (t8_cur_ktop)
    sub e
    jr c, t8_pb_no_top_close
    jr z, t8_pb_no_top_close
    ld b, a                     ; B = count
    ld l, e
    call t8_close_bands_bl
t8_pb_no_top_close:
    ; Close shaved bottom bands [k_bot + 1 .. old_bot4] to [255, 0]
    ld a, (t8_ap_bot)
    rrca
    rrca
    and #3f
    ld d, a                     ; D = old_bot4
    ld a, (t8_cur_kbot)
    inc a
    ld e, a                     ; E = k_bot + 1
    ld a, d
    sub e
    jr c, t8_pb_no_bot_close
    inc a
    ld b, a
    ld l, e
    call t8_close_bands_bl
t8_pb_no_bot_close:
    ; Shrink ap_top/ap_bot to [k_top*4 .. k_bot*4+3] for edge clipping
    ld a, (t8_cur_ktop)
    add a, a
    add a, a
    ld (t8_ap_top), a
    ld a, (t8_cur_kbot)
    add a, a
    add a, a
    or 3
    ld (t8_ap_bot), a
    or a                        ; Carry = 0 -> proceed!
    ret

t8_pb_closed:
    scf                         ; Carry = 1 -> portal closed!
    ret


; Helper: closes B bands starting at L to [ap_l=255, ap_r=0]
t8_close_bands_bl:
    ld h, t8_ap_l >> 8
    ld d, t8_ap_r >> 8
    ld e, l
    xor a
t8_cb_loop:
    ld (hl), 255
    ld (de), a
    inc l
    inc e
    djnz t8_cb_loop
    ret


;-----------------------------------------------
; Finalizes direct portal update: scans inward from k_top and k_bot (only ~2-6 bands!)
; to find tightest open [new_top2 .. new_bot2], closing any dead edge bands to [255, 0].
; Returns Carry = 1 if portal completely closed!
t8_portal_finalize:
    xor a
    ld (t8_ap_uninit), a

    ld a, (t8_cur_ktop)
    ld l, a
    ld e, a
    ld a, (t8_cur_kbot)
    sub l
    jr c, t8_pf_closed
    inc a
    ld b, a                     ; B = max bands to scan
    ld h, t8_ap_l >> 8
    ld d, t8_ap_r >> 8

    ; Scan downward from k_top until first open band (ap_l[k] < ap_r[k])
t8_pf_top_loop:
    ld a, (de)                  ; ap_r[k]
    cp (hl)                     ; ap_r[k] > ap_l[k]?
    jr z, t8_pf_top_dead
    jr nc, t8_pf_found_top
t8_pf_top_dead:
    ld (hl), 255
    xor a
    ld (de), a
    inc l
    inc e
    djnz t8_pf_top_loop
t8_pf_closed:
    scf                         ; ALL bands closed -> early-out!
    ret

t8_pf_found_top:
    ld a, l
    ld c, a                     ; C = new_top4!
    add a, a
    add a, a
    ld (t8_ap_top), a           ; top scanline (4*k)

    ; Scan upward from k_bot down to new_top4 until first open band
    ld a, (t8_cur_kbot)
    ld l, a
    ld e, a
t8_pf_bot_loop:
    ld a, (de)
    cp (hl)
    jr z, t8_pf_bot_dead
    jr nc, t8_pf_found_bot
t8_pf_bot_dead:
    ld (hl), 255
    xor a
    ld (de), a
    ld a, l
    cp c
    jr z, t8_pf_closed
    dec l
    dec e
    jr t8_pf_bot_loop

t8_pf_found_bot:
    ld a, l
    add a, a
    add a, a
    or 3
    ld (t8_ap_bot), a           ; bot scanline (4*k + 3)
    or a                        ; Carry = 0 -> portal STILL OPEN!
    ret


;-----------------------------------------------
; Direct vertical merge helpers:
; Input: DE = y0 (s16), HL = y1 (s16), A = clamped x (0..255)
; Clips [y0..y1] to [ap_top..ap_bot], then writes/merges into ap_l or ap_r!
t8_v_merge_l:
    push af                     ; save x
        call t8_clip_y_band     ; Carry=1 if clipped out; else L=k0, B=cnt
    pop de                      ; D = x
    ret c
    ld c, d
    ld h, t8_ap_l >> 8
    ld a, (t8_ap_uninit)
    or a
    jr nz, t8_v_direct_fill
t8_vml_loop:
    ld a, (hl)
    cp c                        ; ap_l[k] < x?
    jr nc, t8_vml_ok
    ld (hl), c
t8_vml_ok:
    inc l
    djnz t8_vml_loop
    ret

t8_v_merge_r:
    push af                     ; save x
        call t8_clip_y_band     ; Carry=1 if clipped out; else L=k0, B=cnt
    pop de                      ; D = x
    ret c
    ld c, d
    ld h, t8_ap_r >> 8
    ld a, (t8_ap_uninit)
    or a
    jr nz, t8_v_direct_fill
t8_vmr_loop:
    ld a, (hl)
    cp c                        ; ap_r[k] <= x?
    jr c, t8_vmr_ok
    ld (hl), c
t8_vmr_ok:
    inc l
    djnz t8_vmr_loop
    ret

t8_v_direct_fill:
    ld (hl), c
    inc l
    djnz t8_v_direct_fill
    ret


; Helper: Clips signed 16-bit [DE=y0 .. HL=y1] to [ap_top..ap_bot].
; Fast 8-bit path when y0_hi == 0 and y1_hi == 0 (~90% of edges!).
; Returns Carry=1 if completely outside; else Carry=0, L=k0, B=cnt, A=ys_seg!
t8_clip_y_band:
    ld a, (t8_ap_top)
    ld b, a
    ld a, (t8_ap_bot)
    ld c, a
    ld a, d
    or h
    jr nz, t8_cyb_s16
    ; --- FAST 8-BIT PATH: both y0 (E) and y1 (L) are in 0..255! ---
    ld a, l
    cp b
    jr c, t8_cyb_out            ; y1 < ap_top
    ld a, c
    cp e
    jr c, t8_cyb_out            ; y0 > ap_bot
    ; Clamp y1 = min(L, C) -> k1 in D
    ld a, l
    cp c
    jr c, t8_cyb8_1ok
    ld a, c
t8_cyb8_1ok:
    rrca
    rrca
    and #3f
    ld d, a                     ; D = k1
    ; Clamp y0 = max(E, B) -> ys_seg in E, k0 in L
    ld a, e
    cp b
    jr nc, t8_cyb8_0ok
    ld a, b
t8_cyb8_0ok:
    ld e, a
    rrca
    rrca
    and #3f
    ld l, a                     ; L = k0
    ld a, d
    sub l
    inc a
    ld b, a                     ; B = cnt
    ld a, e                     ; A = ys_seg
    or a
    ret

t8_cyb_s16:
    ; Reject if y1 (HL) < ap_top
    bit 7, h
    jr nz, t8_cyb_out
    ld a, h
    or a
    jr nz, t8_cyb_1ok
    ld a, l
    cp b
    jr c, t8_cyb_out
t8_cyb_1ok:
    ; Reject if y0 (DE) > ap_bot
    bit 7, d
    jr nz, t8_cyb_0ok
    ld a, d
    or a
    jr nz, t8_cyb_out
    ld a, c
    cp e
    jr c, t8_cyb_out
t8_cyb_0ok:
    push de
        call t8_clamp_hl_bc
        rrca
        rrca
        and #3f
        ld d, a                 ; D = k1 (0..47)
    pop hl                      ; HL = y0
    push de
        call t8_clamp_hl_bc     ; A = ys_seg
    pop de
    ld e, a                     ; E = ys_seg
    rrca
    rrca
    and #3f
    ld l, a                     ; L = k0 (0..47)
    ld a, d
    sub l
    inc a
    ld b, a                     ; B = cnt (1..48)
    ld a, e                     ; A = ys_seg
    or a                        ; Carry = 0
    ret
t8_cyb_out:
    scf
    ret


;-----------------------------------------------
; SYMMETRIC CONSTANT-SLOPE DIRECT-MERGE ENGINE (Star6 & Circle!)
; Updates BOTH ap_l[k] = max(ap_l, cx - hw) AND ap_r[k] = min(ap_r, cx + hw)
; in ONE single unsigned 8.8 pass using scale-invariant constant ROM slopes!
; Input: DE = y0 (s16), HL = y1 (s16), A = hw0 (0..183), BC = constant 8.8 slope step
t8_sym_slope_merge:
    ld (t8_sy0), de
    ld (t8_shw0), a
    ld (t8_sstep), bc
    call t8_clip_y_band         ; Carry=1 if out; else L=k0, B=cnt, A=ys_seg
    ret c

    ; Lock shadow regs: HL' = ap_l[k0] (#E400+k0), B' = cnt
    ld d, b                     ; D = cnt
    ld e, l                     ; E = k0
    ld c, a                     ; C = ys_seg
    exx
        ld h, t8_ap_l >> 8
    exx
    ld a, e
    exx
        ld l, a                 ; L' = k0
    exx
    ld a, d
    exx
        ld b, a                 ; B' = cnt!
    exx

    ; HL = (hw0 << 8) + 128, DE = constant 8.8 slope step
    ld a, (t8_shw0)
    ld h, a
    ld l, 128
    ld de, (t8_sstep)

    ; Fast bypass: 95% of edges are NOT top-clipped (sy0_hi == 0 && sy0_lo == ys_seg)!
    ld a, (t8_sy0 + 1)
    or a
    jr nz, t8_sym_do_skip
    ld a, (t8_sy0)
    cp c
    jr z, t8_sym_ready
t8_sym_do_skip:
    ; If top-clipped (ys_seg > sy0), advance HL by (ys_seg - sy0) >> 2 bands!
    push hl
        ld l, c                 ; ys_seg
        ld h, 0
        ld bc, (t8_sy0)
        or a
        sbc hl, bc              ; ys_seg - sy0 (>= 0)
        srl h
        rr l
        srl h
        rr l
        ld a, l
    pop hl
    or a
    jr z, t8_sym_ready
    ld b, a
    bit 7, d
    jr nz, t8_sym_skip_neg
t8_sym_skip_pos:
    add hl, de
    djnz t8_sym_skip_pos
    jr t8_sym_ready
t8_sym_skip_neg:
    add hl, de
    jr c, t8_sym_sn_ok
    ld hl, 0
t8_sym_sn_ok:
    djnz t8_sym_skip_neg

t8_sym_ready:
    ld a, (t8_cur_cx)
    ld c, a                     ; C = cx!
    exx
        ld a, b                 ; move cnt from B' -> main B for fast 13-T djnz!
    exx
    ld b, a
    ld a, (t8_ap_uninit)
    or a
    jr nz, t8_sym_ring0

    ; --- RINGS 1..6: DIRECT IN-PLACE MERGE INTO ap_l & ap_r (main B = djnz!) ---
    bit 7, d
    jr nz, t8_sym_m_neg

t8_sym_m_pos:
    ld a, c
    sub h
    jr nc, t8_smp_l
    xor a
t8_smp_l:
    exx
        cp (hl)
        jr c, t8_smp_lok
        ld (hl), a
t8_smp_lok:
    exx
    ld a, c
    add a, h
    jr nc, t8_smp_r
    ld a, 255
t8_smp_r:
    exx
        inc h
        cp (hl)
        jr nc, t8_smp_rok
        ld (hl), a
t8_smp_rok:
        dec h
        inc l
    exx
    add hl, de
    djnz t8_sym_m_pos
    ret

t8_sym_m_neg:
    ld a, c
    sub h
    jr nc, t8_smn_l
    xor a
t8_smn_l:
    exx
        cp (hl)
        jr c, t8_smn_lok
        ld (hl), a
t8_smn_lok:
    exx
    ld a, c
    add a, h
    jr nc, t8_smn_r
    ld a, 255
t8_smn_r:
    exx
        inc h
        cp (hl)
        jr nc, t8_smn_rok
        ld (hl), a
t8_smn_rok:
        dec h
        inc l
    exx
    add hl, de
    jr c, t8_smn_next
    ld hl, 0                    ; clamp negative underflow at bottom tip!
t8_smn_next:
    djnz t8_sym_m_neg
    ret

    ; --- RING 0: DIRECT WRITE TO ap_l & ap_r (ZERO READ-MODIFY-WRITE!) ---
t8_sym_ring0:
    bit 7, d
    jr nz, t8_sym_w_neg

t8_sym_w_pos:
    ld a, c
    sub h
    jr nc, t8_swp_l
    xor a
t8_swp_l:
    exx
        ld (hl), a
    exx
    ld a, c
    add a, h
    jr nc, t8_swp_r
    ld a, 255
t8_swp_r:
    exx
        inc h
        ld (hl), a
        dec h
        inc l
    exx
    add hl, de
    djnz t8_sym_w_pos
    ret

t8_sym_w_neg:
    ld a, c
    sub h
    jr nc, t8_swn_l
    xor a
t8_swn_l:
    exx
        ld (hl), a
    exx
    ld a, c
    add a, h
    jr nc, t8_swn_r
    ld a, 255
t8_swn_r:
    exx
        inc h
        ld (hl), a
        dec h
        inc l
    exx
    add hl, de
    jr c, t8_swn_next
    ld hl, 0
t8_swn_next:
    djnz t8_sym_w_neg
    ret


;-----------------------------------------------
; SHAPE 1 PORTAL UPDATER: RECTANGLE (2 LUT lookups + 2 vertical merges TOTAL!)
t8_portal_shape_rect:
    ld a, 44
    call t8_cy_pm_mag           ; DE = cy - m44, HL = cy + m44
    ld (t8_sv0), de
    ld (t8_sv1), hl
    call t8_portal_begin
    ret c

    ; ONE lookup for m54 -> both left & right walls!
    ld a, 54
    call t8_lut_mag
    ld (t8_m0), a
    ld c, a
    ld a, (t8_cur_cx)
    sub c
    jr nc, t8_pr_xl_ok
    xor a
t8_pr_xl_ok:
    ld de, (t8_sv0)
    ld hl, (t8_sv1)
    call t8_v_merge_l

    ld a, (t8_m0)
    ld c, a
    ld a, (t8_cur_cx)
    add a, c
    jr nc, t8_pr_xr_ok
    ld a, 255
t8_pr_xr_ok:
    ld de, (t8_sv0)
    ld hl, (t8_sv1)
    call t8_v_merge_r

    jp t8_portal_finalize


;-----------------------------------------------
; SHAPES 0, 1, 2 PORTAL UPDATER: PARAMETERIZED SYMMETRIC TRIANGLE -> RECT (Trapezoid) MORPHS!
; IX -> [y_top, hw_top, dw slope_88]  (4 bytes per shape -> 12 B total!)
t8_portal_shape_tri_param:
    ld a, (ix + 0)              ; y_top (half-height: 54 Tri, 51 TR_A, 47 TR_B)
    call t8_cy_pm_mag           ; DE = y(-y_top), HL = y(+y_top)
    ld (t8_sv0), de
    ld (t8_sv1), hl
    call t8_portal_begin
    ret c
    ld a, (ix + 1)              ; hw_top (0 Tri apex, 18 TR_A, 36 TR_B)
    call t8_lut_mag
    ld de, (t8_sv0)
    ld hl, (t8_sv1)
    ld c, (ix + 2)
    ld b, (ix + 3)
    call t8_sym_slope_merge
    jp t8_portal_finalize


;-----------------------------------------------
; SHAPES 4, 5, 6 PORTAL UPDATER: PARAMETERIZED 4-EDGE SYMMETRIC (Rect->Star6 Morphs & Star6!)
; IX -> [y_tip, y_sh, hw_tip0, hw_in, hw_out, hw_waist, dw s1, dw s2, dw -s2, dw -s1]
t8_portal_4edge_param:
    ld a, (ix + 0)              ; y_tip
    call t8_cy_pm_mag           ; DE = y(-y_tip), HL = y(+y_tip)
    ld (t8_sv0), de
    ld (t8_sv4), hl
    call t8_portal_begin
    ret c

    ld a, (ix + 1)              ; y_sh
    call t8_cy_pm_mag           ; DE = y(-y_sh), HL = y(+y_sh)
    ld (t8_sv1), de
    ld (t8_sv3), hl
    ld a, (t8_cur_cy)
    ld l, a
    ld h, 0
    ld (t8_sv2), hl             ; sv2 = y(0) = cy

    ; Edge 1: y(-y_tip)..y(-y_sh), hw_tip0, s1
    ld de, (t8_sv0)
    ld hl, (t8_sv1)
    ld a, (ix + 2)
    ld c, (ix + 6)
    ld b, (ix + 7)
    call t8_sym_slope_merge

    ; Edge 2: y(-y_sh)..y(0), mul[hw_out], s2
    ld a, (ix + 4)
    call t8_lut_mag
    ld de, (t8_sv1)
    ld hl, (t8_sv2)
    ld c, (ix + 8)
    ld b, (ix + 9)
    call t8_sym_slope_merge

    ; Edge 3: y(0)..y(+y_sh), mul[hw_waist], -s2
    ld a, (ix + 5)
    call t8_lut_mag
    ld de, (t8_sv2)
    ld hl, (t8_sv3)
    ld c, (ix + 10)
    ld b, (ix + 11)
    call t8_sym_slope_merge

    ; Edge 4: y(+y_sh)..y(+y_tip), mul[hw_in], -s1
    ld a, (ix + 3)
    call t8_lut_mag
    ld de, (t8_sv3)
    ld hl, (t8_sv4)
    ld c, (ix + 12)
    ld b, (ix + 13)
    call t8_sym_slope_merge

    jp t8_portal_finalize


;-----------------------------------------------
; SHAPES 7, 8, 9 PORTAL UPDATER: PARAMETERIZED 6-EDGE SYMMETRIC (Star6->Circle Morphs & Circle!)
; IX -> [y0, y1, y2, hw_tip0, hw1, hw2, hw3, dw s1, s2, s3, -s3, -s2, -s1]
t8_portal_6edge_param:
    ld a, (ix + 0)              ; y0
    call t8_cy_pm_mag           ; DE = y(-y0), HL = y(+y0)
    ld (t8_sv0), de
    ld (t8_sv4), hl
    call t8_portal_begin
    ret c

    ld a, (ix + 1)              ; y1
    call t8_cy_pm_mag           ; DE = y(-y1), HL = y(+y1)
    ld (t8_sv1), de
    ld (t8_sv5), hl

    ld a, (ix + 2)              ; y2
    call t8_cy_pm_mag           ; DE = y(-y2), HL = y(+y2)
    ld (t8_sv2), de
    ld (t8_sv6), hl

    ld a, (t8_cur_cy)
    ld l, a
    ld h, 0
    ld (t8_sv3), hl             ; sv3 = y(0) = cy

    ; Precompute m_hw1 (t8_m2), m_hw2 (t8_m1), m_hw3 (t8_m0) ONCE!
    ld a, (ix + 4)
    call t8_lut_mag
    ld (t8_m2), a
    ld a, (ix + 5)
    call t8_lut_mag
    ld (t8_m1), a
    ld a, (ix + 6)
    call t8_lut_mag
    ld (t8_m0), a

    ; Edge 1: y(-y0)..y(-y1), hw_tip0, s1
    ld de, (t8_sv0)
    ld hl, (t8_sv1)
    ld a, (ix + 3)
    ld c, (ix + 7)
    ld b, (ix + 8)
    call t8_sym_slope_merge

    ; Edge 2: y(-y1)..y(-y2), hw1, s2
    ld de, (t8_sv1)
    ld hl, (t8_sv2)
    ld a, (t8_m2)
    ld c, (ix + 9)
    ld b, (ix + 10)
    call t8_sym_slope_merge

    ; Edge 3: y(-y2)..y(0), hw2, s3
    ld de, (t8_sv2)
    ld hl, (t8_sv3)
    ld a, (t8_m1)
    ld c, (ix + 11)
    ld b, (ix + 12)
    call t8_sym_slope_merge

    ; Edge 4: y(0)..y(+y2), hw3, -s3
    ld de, (t8_sv3)
    ld hl, (t8_sv6)
    ld a, (t8_m0)
    ld c, (ix + 13)
    ld b, (ix + 14)
    call t8_sym_slope_merge

    ; Edge 5: y(+y2)..y(+y1), hw2, -s2
    ld de, (t8_sv6)
    ld hl, (t8_sv5)
    ld a, (t8_m1)
    ld c, (ix + 15)
    ld b, (ix + 16)
    call t8_sym_slope_merge

    ; Edge 6: y(+y1)..y(+y0), hw1, -s1
    ld de, (t8_sv5)
    ld hl, (t8_sv4)
    ld a, (t8_m2)
    ld c, (ix + 17)
    ld b, (ix + 18)
    call t8_sym_slope_merge

    jp t8_portal_finalize


;===============================================
; 4-Quadrant RAM Self-Modifying 32-Dot Projector (~173 B, copied to t8_dot_ram #E400!)
; Entry: DE = quadrant-sorted ROM dot list, H = mul_lut_hi (#D4..#E3), C = L_base (#00/#40/#80/#C0)
;        Shadow C' = next_tile!
; ZERO sign checks, ZERO bit 7 / and #3f, ZERO branches on X/Y sign!
;===============================================

IFDEF DEMO_INTEGRATED
; Self-modifying RAM dot projector offsets (copied to #E400 by ovl-tunnel8-init!):
T8_DR_CX1:      equ #e416
T8_DR_CY1:      equ #e420
T8_DR_JP1:      equ #e429
T8_DR_CX2:      equ #e440
T8_DR_CY2:      equ #e44b
T8_DR_JP2:      equ #e454
T8_DR_CX3:      equ #e472
T8_DR_CY3:      equ #e47b
T8_DR_JP3:      equ #e481
T8_DR_CX4:      equ #e497
T8_DR_CY4:      equ #e4a1
T8_DR_JP4:      equ #e4a7
T8_DR_RET:      equ #e457
T8_DR_DJNZ:     equ #e458
T8_DR_QDONE_LO: equ #e45a
T8_SYM_RAM:     equ #e4aa
T8_SQ_CX1:      equ #e4bd
T8_SQ_CX2:      equ #e4c1
T8_SQ_CY1:      equ #e4c5
T8_SQ_CY2:      equ #e4c9
T8_SQ_CALL1:    equ #e4cd
T8_SQ_CALL2:    equ #e4d2

; Dot plotters & shape/depth tables live in ZX0 overlay ovl-tunnel8-dots.zx0 (#E800..#F0D6!):
t8_unocc_1x1:   equ OVL_T8D_UNOCC_1X1
t8_occ_1x1:     equ OVL_T8D_OCC_1X1
t8_unocc_2x2:   equ OVL_T8D_UNOCC_2X2
t8_occ_2x2:     equ OVL_T8D_OCC_2X2
t8_unocc_3x3:   equ OVL_T8D_UNOCC_3X3
t8_occ_3x3:     equ OVL_T8D_OCC_3X3
t8_pair_1x1:    equ OVL_T8D_PAIR_1X1
t8_pair_2x2:    equ OVL_T8D_PAIR_2X2
t8_pair_3x3:    equ OVL_T8D_PAIR_3X3
t8_sym_axial:   equ OVL_T8D_SYM_AXIAL
t8_dot_ptrs:    equ OVL_T8D_DOT_PTRS
t8_sym_ptrs:    equ OVL_T8D_SYM_PTRS
t8_depth_color: equ OVL_T8D_DEPTH_COLOR
t8_depth_size:  equ OVL_T8D_DEPTH_SIZE
t8_curve_w:     equ OVL_T8D_CURVE_W
ELSE
    include "tunnel8-dots.asm"
ENDIF

;===============================================
; Small Clamping & Unrolled 8x8 Bend Multiply Helpers
;===============================================

; Clamps signed 16-bit HL to [B..C] -> A
t8_clamp_hl_bc:
    bit 7, h
    jr nz, t8_ch_min
    ld a, h
    or a
    jr nz, t8_ch_max
    ld a, l
    cp b
    jr c, t8_ch_min
    cp c
    ret c
    ret z
t8_ch_max:
    ld a, c
    ret
t8_ch_min:
    ld a, b
    ret

; Quarter-Square Multiply: signed A (-127..+127) * unsigned E (0..127) -> signed (A*E)>>7
; Exact 16-bit product via 512 B LUT (#E500/#E600), ~65 T (4x faster than shift-add!)
t8_qmul_s7:
    bit 7, a
    jr z, t8_qmul_u7
    neg
    call t8_qmul_u7
    neg
    ret

t8_qmul_u7:
    ld c, a                     ; C = u (0..127)
    add a, e                    ; A = s = u + v (0..254)
    ld l, a
    ld a, c
    sub e
    jr nc, t8_qm_dok
    neg
t8_qm_dok:
    ld e, a                     ; E = d = |u - v|
    ld h, t8_qsq_lo >> 8
    ld d, h
    ld a, (de)
    ld c, a                     ; C = qsq_lo[d]
    ld a, (hl)                  ; A = qsq_lo[s]
    sub c                       ; A = prod_lo (Carry = borrow!)
    ld c, a
    inc h
    inc d
    ld a, (de)
    ld b, a                     ; B = qsq_hi[d]
    ld a, (hl)
    sbc a, b                    ; A = prod_hi
    rl c                        ; bit 7 of prod_lo -> Carry!
    rla                         ; A = (prod >> 7)!
    ret


;===============================================
; Compact ROM Data Tables
;===============================================

; Smooth morph choreography schedule: [end_cnt, shape_id]
;   Triangle(16) -> TR_A(3) -> TR_B(3) -> Rect(14) -> RS_A(3) -> RS_B(3)
;   -> Star6(14) -> SC_A(3) -> SC_B(3) -> Circle(16) -> Empty(8)
t8_spawn_sched:
    db  8, T8_SHAPE_TRI
    db 11, T8_SHAPE_TR_A
    db 14, T8_SHAPE_TR_B
    db 21, T8_SHAPE_RECT
    db 24, T8_SHAPE_RS_A
    db 27, T8_SHAPE_RS_B
    db 34, T8_SHAPE_STAR
    db 37, T8_SHAPE_SC_A
    db 40, T8_SHAPE_SC_B
    db 48, T8_SHAPE_CIRCLE
    db 255, T8_SHAPE_EMPTY

; Portal descriptors for Shapes 0, 1, 2 (Isosceles Trapezoid -> Rect morphs, 4 B each)
; [y_top, hw_top, dw slope_88]
t8_ptri_descs:
    db 47, 11
    dw #010b        ; Shape 0: Isosceles Trapezoid (y=±47, hw=11..35 -> hugs 'A' flush!)
    db 47, 26
    dw #00b9        ; Shape 1: Trap -> Rect 33% (y=±47, hw=26..43)
    db 45, 40
    dw #005b        ; Shape 2: Trap -> Rect 67% (y=±45, hw=40..48)

; Portal descriptors for Shapes 4, 5, 6 (Rect -> Star6 morphs & Star6, 14 B each)
; [y_tip, y_sh, hw_tip0, hw_in, hw_out, hw_waist, dw s1, s2, -s2, -s1]
t8_p4_descs:
    db 50, 39,  7, 42, 53, 46
    dw #0f46, #ff48, #00b8, #f0ba       ; Shape 4: Rect -> Star6 (33%)
    db 55, 34,  3, 30, 52, 39
    dw #05b7, #fe78, #0188, #fa49       ; Shape 5: Rect -> Star6 (67%)
    db 60, 30,  1, 18, 52, 32
    dw #0266, #fd55, #02ab, #fd9a       ; Shape 6: Star6

; Portal descriptors for Shapes 7, 8, 9 (Star6 -> Circle morphs & Circle, 19 B each)
; [y0, y1, y2, hw_tip0, hw1, hw2, hw3, dw s1, s2, s3, -s3, -s2, -s1]
t8_p6_descs:
    db 59, 36, 29,  2, 25, 51, 41
    dw #0459, #0edb, #fe9f, #0161, #f125, #fba7 ; Shape 7: Star6 -> Circle (33%)
    db 57, 44, 28,  4, 28, 49, 50
    dw #089e, #0540, #0025, #ffdb, #fac0, #f762 ; Shape 8: Star6 -> Circle (67%)
    db 56, 48, 28,  7, 28, 48, 56
    dw #0e00, #0400, #0125, #fedb, #fc00, #f200 ; Shape 9: Circle

IFNDEF DEMO_INTEGRATED
    include "tunnel8-tables.asm"
ENDIF

IFDEF DEMO_INTEGRATED
t8_sin_table: equ demo_sin_table
ELSE
t8_sin_table:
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
