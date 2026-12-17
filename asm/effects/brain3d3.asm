;-----------------------------------------------
; Brain3D3 (Option B) — Ultra-Optimized Real-Time 3D Shaded Polygons "BRAIN" in Screen 1!
;
; Highlights:
;   - Free 3-axis Euler rotation (Rx, Ry, Rz) + free 3D translation (X, Y, Z) with
;     smooth exponential perspective Z-zoom (zero pops, shrinks to 1-px vanishing speck!)
;   - Real-time 6-level Lambertian 3D flat lighting from rotated surface normal N_z:
;       * Front: White (#F1) -> Cyan (#71) -> Dark Blue (#41)
;       * Back : Light Yellow (#B1) -> Orange (#91) -> Dark Red (#61)
;   - 6 Major Z80 Demoscene Optimizations:
;       1. Per-letter additive vertex LUTs (#D700/#D800: ZERO multiplies per vertex, full precision!)
;       2. Single-side convex DDA edge walker (N_z winding -> ZERO xmin/xmax clear, 54 T/row!)
;          + 512-entry O(1) quarter-square multiply (#C400..#C7FF) + vertical-edge fast-path!
;       3. Fully inlined register-resident transposed-page span filler (B'/C'/H' in shadow regs!)
;       4. Transposed 8-page pattern buffer (#C800..#CFFF) + 35 MSX1 T active-display VRAM upload!
;       5. Per-buffer dirty tile-row Name Table upload + fast SP-push dirty-row RAM clear!
;       6. Dynamic 8-tile color groups + atomic 120-T VBlank R2/R3/R4 register flip!
;-----------------------------------------------

B3P_PAT0:               equ #0000       ; Pattern Bank 0 (R4 = 0)
B3P_PAT1:               equ #0800       ; Pattern Bank 1 (R4 = 1)
B3P_NT0:                equ #1800       ; Name Table 0   (R2 = 6)
B3P_NT1:                equ #1c00       ; Name Table 1   (R2 = 7)
B3P_CLR0:               equ #2000       ; Color Table 0  (R3 = #80)
B3P_CLR1:               equ #2040       ; Color Table 1  (R3 = #81)
B3P_SPRATR:             equ #1b80       ; Sprite Attr    (R5 = #37)
B3P_SPG_ADDR:           equ #3800       ; Sprite Pattern (R6 = #07)

B3P_MODE_OUT_ALL:       equ 0           ; standalone Fly-OUT (all 5 letters leave & loop)
B3P_MODE_FLYIN:         equ 1           ; Scene 1 Fly-IN (all 5 fly in, <= 2 active, THUD + dust)
B3P_MODE_OUT_KEEP_A:    equ 2           ; Scene 3 Fly-OUT (B, R, I, N leave <= 2 at once; A stays!)

B3P_IN_STEPS:           equ 32          ; exact 3D steps for each letter to fly in & land at (0,0,0)
B3P_IN_HOLD:            equ 9           ; 18 VBlanks = exact 'N' thud SFX (16) + dust (18), then immediate flash!
B3P_OUT_KEEP_A_STEPS:   equ 48          ; exact 3D steps for B,R,I,N to recede to 4 outer corners & vanish
B3P_OUT_HOLD:           equ 24          ; resting hold ticks with solo 'A' after B,R,I,N vanish
B3P_KEEP_A_T_B:         equ 8           ; Pair 1 far upper-left launch (vanishes t=56)
B3P_KEEP_A_T_N:         equ 18          ; Pair 1 far upper-right launch (vanishes t=66)
B3P_KEEP_A_T_R:         equ 58          ; Pair 2 far lower-left launch (after B gone -> <= 2 active!)
B3P_KEEP_A_T_I:         equ 68          ; Pair 2 far lower-right launch (after N gone -> <= 2 active!)
B3P_THUD_FRAMES:        equ 16          ; 16-frame (60 Hz) seismic monolith PSG impact thud
B3P_DUST_FRAMES:        equ 18          ; 18-frame (60 Hz) outward-billowing landing dust puffs
B3P_PSG_MIX_THUD:       equ #aa         ; Ch A Tone + Ch C Tone + Ch B Noise (MSX I/O bits 10)
B3P_PSG_MIX_OFF:        equ #b8         ; all tone/noise off (MSX I/O bits 10)


IFNDEF DEMO_INTEGRATED
;-----------------------------------------------
; Installs custom atomic VBlank ISR (flips R2/R3/R4 in ~120 T + updates music!)
b3p_setup_interrupt:
    ld hl, b3p_isr_rom_start
    ld de, b3p_isr_ram
    ld bc, b3p_isr_rom_end - b3p_isr_rom_start
    ldir
    ld a, JP_OPCODE
    di
        ld (TIMI), a
        ld hl, b3p_isr_ram
        ld (TIMI + 1), hl
    ei
    ret


b3p_isr_rom_start:
    push af
    push bc
    push de
    push hl
    push ix
    push iy
        ld hl, interrupt_cycle
        inc (hl)

        ld a, (b3p_frame_ready)
        or a
        jr z, b3p_isr_skip
        xor a
        ld (b3p_frame_ready), a
        call b3p_vblank_swap
b3p_isr_skip:
        call update_sound
    pop iy
    pop ix
    pop hl
    pop de
    pop bc
    pop af
    ei
    ret
b3p_isr_rom_end:
ENDIF


; Atomically flips R2 (Name Table), R3 (Color Table), and R4 (Pattern Bank) at VBlank,
; AND uploads 20 B impact dust SAT (#1B80) safely (ONLY when demo_frame_ready=1, so active-display
; b3p_upload_dirty_tiles can NEVER have its VRAM pointer hijacked by a 60 Hz tick interrupt!):
b3p_vblank_swap:
    ld a, (b3p_active_buf)
    xor 1
    ld (b3p_active_buf), a
    or a
    jr nz, b3p_vb_buf1

    ld a, 6
    out (VDP_CTRL), a
    ld a, #82
    out (VDP_CTRL), a
    ld a, #80
    out (VDP_CTRL), a
    ld a, #83
    out (VDP_CTRL), a
    xor a
    out (VDP_CTRL), a
    ld a, #84
    out (VDP_CTRL), a
    jr b3p_vb_sat

b3p_vb_buf1:
    ld a, 7
    out (VDP_CTRL), a
    ld a, #82
    out (VDP_CTRL), a
    ld a, #81
    out (VDP_CTRL), a
    ld a, #83
    out (VDP_CTRL), a
    ld a, 1
    out (VDP_CTRL), a
    ld a, #84
    out (VDP_CTRL), a

b3p_vb_sat:
    ld a, (b3p_mode)
    cp B3P_MODE_FLYIN
    ret nz                      ; only Fly-IN mode has landing dust sprites
    ld a, B3P_SPRATR & #ff
    out (VDP_CTRL), a
    ld a, (B3P_SPRATR >> 8) | #40
    out (VDP_CTRL), a
    ld hl, b3p_dust_sat
    ld c, VDP_DATA
    rept 20
        outi
    endm
    ret


;-----------------------------------------------
; Uploads dirty dynamic tiles (B3P_DYN_TILE_START..next_tid-1) + dirty Name Table rows + 32 B Color Table
; to INACTIVE VRAM banks! All writes paced at >= 30 MSX1 T -> 100% active-display safe with EI!
b3p_upload_dirty_tiles:
    ; 1. Upload ONLY dirty dynamic pattern tiles (B3P_DYN_TILE_START .. b3p_next_tid-1) to inactive PAT bank
    ld a, (b3p_next_tid)
    sub B3P_DYN_TILE_START
    jr c, b3p_udt_nt
    jr z, b3p_udt_nt
    ld b, a                     ; B = dirty dynamic tile count

    ld a, (b3p_active_buf)
    or a
    ld hl, B3P_PAT1 + (B3P_DYN_TILE_START * 8)
    jr z, b3p_udt_hi
    ld hl, B3P_PAT0 + (B3P_DYN_TILE_START * 8)
b3p_udt_hi:
    call vdp_set_write_addr

    ld l, B3P_DYN_TILE_START    ; L = cur tid (B3P_DYN_TILE_START .. next_tid-1)
b3p_udt_tile:
    ld h, b3p_pat_buf >> 8      ; #C8 (4 transposed 2-scanline pages -> 8 VRAM bytes!)
    rept 4
        ld a, (hl)              ;  7 (8)
        out (VDP_DATA), a       ; 11 (12)  <- even scanline
        nop                     ;  4 (5)
        nop                     ;  4 (5)
        nop                     ;  4 (5)
        nop                     ;  4 (5)   -> 32 MSX1 T between OUTs!
        out (VDP_DATA), a       ; 11 (12)  <- odd scanline (exact pair!)
        inc h                   ;  4 (5)
        nop                     ;  4 (5)   -> 30 MSX1 T before next OUT!
    endm
    inc l
    djnz b3p_udt_tile

b3p_udt_nt:
    ; 2. Upload ONLY union of [prev_min..prev_max] and [cur_min..cur_max] rows to inactive NT bank!
    ld a, (b3p_active_buf)
    or a
    jr z, b3p_udt_nt_b1
    ; Inactive buffer is 0 (B3P_NT0):
    ld a, (b3p_prev_min_0)
    ld d, a                     ; D = prev_min
    ld a, (b3p_prev_max_0)
    ld e, a                     ; E = prev_max
    ld a, (b3p_cur_min_ty)
    ld (b3p_prev_min_0), a
    ld b, a                     ; B = cur_min
    ld a, (b3p_cur_max_ty)
    ld (b3p_prev_max_0), a
    ld c, a                     ; C = cur_max
    ld hl, B3P_NT0
    jr b3p_udt_nt_union

b3p_udt_nt_b1:
    ; Inactive buffer is 1 (B3P_NT1):
    ld a, (b3p_prev_min_1)
    ld d, a
    ld a, (b3p_prev_max_1)
    ld e, a
    ld a, (b3p_cur_min_ty)
    ld (b3p_prev_min_1), a
    ld b, a
    ld a, (b3p_cur_max_ty)
    ld (b3p_prev_max_1), a
    ld c, a
    ld hl, B3P_NT1

b3p_udt_nt_union:
    ; Union [D..E] and [B..C]: min in B, max in C! (empty ranges have min=24, max=0!)
    ld a, d
    cp b
    jr nc, b3p_un_minok
    ld b, a
b3p_un_minok:
    ld a, e
    cp c
    jr c, b3p_un_maxok
    ld c, a
b3p_un_maxok:
    ; If B > C (or B >= 24), nothing to upload!
    ld a, b
    cp 24
    jr nc, b3p_udt_clr
    ld a, c
    cp b
    jr c, b3p_udt_clr
    sub b
    inc a                       ; A = nrows (1..24)
    push af                     ; save nrows
        ; Offset = B * 32 -> DE
        push hl                 ; save VRAM NT base
            ld l, b
            ld h, 0
            add hl, hl
            add hl, hl
            add hl, hl
            add hl, hl
            add hl, hl          ; HL = B * 32
            ld e, l
            ld d, h             ; DE = byte offset (0..736)
        pop hl
        add hl, de              ; HL = VRAM dest address
        call vdp_set_write_addr
        ld hl, b3p_namtbl_buf
        add hl, de              ; HL = RAM src address
    pop af                      ; A = nrows (1..24)
    ld c, VDP_DATA
b3p_udt_nt_row:
    ld b, 32
b3p_udt_nt_b:
    outi                        ; 16 (18)
    jr nz, b3p_udt_nt_b         ; 12 (13) -> 31 MSX1 T between OUTIs (>= 29 T spec!)
    dec a
    jr nz, b3p_udt_nt_row

b3p_udt_clr:
    ; 3. Upload 32 B Color Table to inactive CLR bank (31 MSX1 T/byte!)
    ld a, (b3p_active_buf)
    or a
    ld hl, B3P_CLR1
    jr z, b3p_udt_clr_go
    ld hl, B3P_CLR0
b3p_udt_clr_go:
    call vdp_set_write_addr
    ld hl, b3p_clrtbl_buf
    ld c, VDP_DATA
    ld b, 32
b3p_udt_clr_lp:
    outi                        ; 16 (18)
    jr nz, b3p_udt_clr_lp       ; 12 (13) -> 31 MSX1 T between OUTIs!
    ret


;-----------------------------------------------
; Boot initialization (<0.10s!): Screen 1 + sin, 512-entry qsq, exp-recip, inv_dy, & span LUTs!
;   - b3p_init               : standalone Fly-OUT mode (b3p_mode = 0, enables screen at end)
;   - b3p_init_flyin         : demo Scene 1 Fly-IN mode (b3p_mode = 1, blanked black)
;   - b3p_init_flyout_keep_a : demo Scene 3 Fly-OUT Keep-A mode (b3p_mode = 2, blanked white w/ #FF CT!)
b3p_init_flyout_keep_a:
    ld a, B3P_MODE_OUT_KEEP_A
    ld b, COLOR_WHITE
    jr b3p_init_common
b3p_init_flyin:
    ld a, B3P_MODE_FLYIN
    ld b, COLOR_BLACK
IFNDEF DEMO_INTEGRATED
    jr b3p_init_common
b3p_init:
    ld a, B3P_MODE_OUT_ALL
    ld b, COLOR_BLACK
ENDIF
b3p_init_common:
    ld (b3p_mode), a
    xor a
    ld (b3p_done), a
    ld (b3p_landed_cnt), a
    ld (b3p_thud_timer), a
    ld (b3p_dust_next), a
    ld (b3p_dust_tick), a

    ; Program ALL 8 Screen 1 VDP registers directly (no BIOS INIGRP/INIT32 black flash when blanked white!):
    di
        ld a, b                 ; R7: Backdrop FIRST (#1 Black or #F White for seamless flash!)
        out (VDP_CTRL), a
        ld a, #87
        out (VDP_CTRL), a
        ld a, #a2               ; R1: 16KB, BLANKED, IRQ on, 16x16 sprites (universal MSX1!)
        ld (#f3e0), a
        out (VDP_CTRL), a
        ld a, #81
        out (VDP_CTRL), a
        xor a                   ; R0: Screen 1 (M3=0)
        out (VDP_CTRL), a
        ld a, #80
        out (VDP_CTRL), a
        ld a, 6
        out (VDP_CTRL), a
        ld a, #82
        out (VDP_CTRL), a
        ld a, #80
        out (VDP_CTRL), a
        ld a, #83
        out (VDP_CTRL), a
        xor a
        out (VDP_CTRL), a
        ld a, #84
        out (VDP_CTRL), a
        ld a, #37
        out (VDP_CTRL), a
        ld a, #85
        out (VDP_CTRL), a
        ld a, #07               ; R6: SPG = #3800
        out (VDP_CTRL), a
        ld a, #86
        out (VDP_CTRL), a
    ei

    ld hl, B3P_SPRATR
    ld bc, 1
    ld a, #d0
    call vdp_fill_vram
    ld (b3p_dust_sat), a

    ; Clear dust slots & upload 3 x 16x16 impact dust puff patterns (96 B @ #3800):
    ld hl, b3p_dust_slots
    ld de, b3p_dust_slots + 1
    ld (hl), 0
    ld bc, 15
    ldir
    ld hl, b3p_dust_pats
    ld de, B3P_SPG_ADDR
    ld bc, 96
    call vdp_copy_fast

    ld hl, B3P_PAT0
    ld bc, 64
    xor a
    call vdp_fill_vram
    ld hl, B3P_PAT1
    ld bc, 64
    xor a
    call vdp_fill_vram

    ld hl, B3P_NT0
    ld bc, 768
    xor a
    call vdp_fill_vram
    ld hl, B3P_NT1
    ld bc, 768
    xor a
    call vdp_fill_vram

    ; 0. Upload plug-and-play High-Res 1x1 Static Logo patterns ONCE to BOTH PAT0 & PAT1!
    ld hl, b3p_static_patterns
    ld de, B3P_PAT0 + (B3P_STATIC_TILE_START * 8)
    ld bc, B3P_STATIC_TILE_COUNT * 8
    call vdp_copy_fast
    ld hl, b3p_static_patterns
    ld de, B3P_PAT1 + (B3P_STATIC_TILE_START * 8)
    ld bc, B3P_STATIC_TILE_COUNT * 8
    call vdp_copy_fast

    ; 1. Copy 256 B signed sine table -> #C300
    ld hl, b3p_sin_rom
    ld de, b3p_sin
    ld bc, 256
    ldir

    ; 2. Precompute 512-entry Quarter-Square LUT q(k) = floor(k^2 / 4) -> #C400..#C5FF (lo), #C600..#C7FF (hi)!
    ;    Incremental recurrence: q(0)=0, q(k+1) = q(k) + floor((k+1)/2) -> ZERO 16-bit overflow up to k=511!
    ld hl, 0                    ; HL = q(k)
    ld de, 0                    ; DE = step
    ld bc, 0                    ; BC = k (0..511)
b3p_mk_qsq_lp:
    push bc
    push de
        ex de, hl               ; DE = q(k)
        ld a, b
        add a, b3p_qsq_lo >> 8  ; #C4 or #C5
        ld h, a
        ld l, c
        ld (hl), e              ; store lo
        inc h
        inc h                   ; #C6 or #C7
        ld (hl), d              ; store hi
        ex de, hl               ; HL = q(k)
    pop de
    pop bc
    inc bc                      ; k + 1
    bit 0, c
    jr nz, b3p_qsq_odd
    inc de                      ; even k+1 -> delta += 1!
b3p_qsq_odd:
    add hl, de                  ; q(k+1) = q(k) + delta!
    ld a, b
    cp 2
    jr nz, b3p_mk_qsq_lp

    ; 3. Precompute Smooth Exponential Depth-Scale LUT: b3p_recip[t] = 255 * (63/64)^t -> #D500
    ld hl, #ff00
    ld c, 0
b3p_mk_rec:
    ld a, h
    ld d, b3p_recip >> 8
    ld e, c
    ld (de), a
    push hl
        xor a
        add hl, hl
        rla
        add hl, hl
        rla
        ld d, a                 ; D = bits 15..14
        ld e, h                 ; E = bits 13..6 -> DE = HL >> 6 exact!
    pop hl
    or a
    sbc hl, de
    inc c
    jr nz, b3p_mk_rec

    ; 4. Precompute Edge DDA Inverse LUT: b3p_inv_dy[dy] = floor(256 / dy) -> #D600
    ld c, 0
b3p_mk_idy:
    ld a, c
    cp 2
    jr nc, b3p_idy_div
    ld a, 255
    jr b3p_idy_st
b3p_idy_div:
    ld hl, 256
    ld e, c
    ld d, 0
    xor a
b3p_idy_lp:
    or a
    sbc hl, de
    jr c, b3p_idy_st
    inc a
    jr b3p_idy_lp
b3p_idy_st:
    ld h, b3p_inv_dy >> 8
    ld l, c
    ld (hl), a
    inc c
    jr nz, b3p_mk_idy

    ; 5. Precompute O(1) Page-Aligned Span LUTs: lmask_256 (#D200), rmask_256 (#D300), x_to_tx (#D400)!
    ld c, 0
b3p_mk_span_luts:
    ld a, c
    and 7
    ld hl, b3p_lmask
    ADD_HL_A
    ld a, (hl)
    ld h, b3p_lmask_256 >> 8
    ld l, c
    ld (hl), a
    ld a, c
    and 7
    ld hl, b3p_rmask
    ADD_HL_A
    ld a, (hl)
    ld h, b3p_rmask_256 >> 8
    ld l, c
    ld (hl), a
    ld a, c
    rrca
    rrca
    rrca
    and #1f
    ld h, b3p_x_to_tx >> 8
    ld l, c
    ld (hl), a
    inc c
    jr nz, b3p_mk_span_luts

    ; 6. Init dirty-row bounds (clear full NT once), reset choreography, render initial "BRAIN"!
    xor a
    ld (b3p_active_buf), a
    ld (b3p_frame_ready), a
    ld (b3p_ram_min_ty), a
    ld (b3p_prev_min_0), a
    ld (b3p_prev_min_1), a
    ld a, 23
    ld (b3p_ram_max_ty), a
    ld (b3p_prev_max_0), a
    ld (b3p_prev_max_1), a
    call b3p_reset_demo

    call b3p_update
    call b3p_upload_dirty_tiles
    call b3p_vblank_swap
    ld a, (b3p_mode)
    cp B3P_MODE_OUT_KEEP_A
    jr nz, b3p_init_chk_on
    ; Keep-A starts behind white flash: fill BOTH VRAM CT banks w/ #FF pure white (b3p_clrtbl_buf stays #F1 for fade-in!)
    ld hl, B3P_CLR0
    ld bc, 32
    ld a, #ff
    call vdp_fill_vram
    ld hl, B3P_CLR1
    ld bc, 32
    ld a, #ff
    jp vdp_fill_vram
b3p_init_chk_on:
IFDEF DEMO_INTEGRATED
    ret
ELSE
    or a
    ret nz                      ; Fly-IN returns blanked so main.asm installs hooks before display ON!
    ld a, #e2
    ld (#f3e0), a
    di
        out (VDP_CTRL), a
        ld a, #81
        out (VDP_CTRL), a
    ei
    ret
ENDIF


;-----------------------------------------------
; Resets 5 x 3D "BRAIN" letters (Mode 0/2: resting static; Mode 1: off-screen Fly-IN!)
b3p_reset_demo:
    xor a
    ld (b3p_gone_cnt), a
    ld (b3p_restart_cnt), a
    ld (b3p_landed_cnt), a
    ld (b3p_done), a
    ld hl, 0
    ld (b3p_master_t), hl
    ld a, (b3p_mode)
    cp B3P_MODE_FLYIN
    ld hl, b3p_init_letters_in
    jr z, b3p_rd_cp
IFDEF DEMO_INTEGRATED
    ld hl, b3p_init_letters_out_a
ELSE
    cp B3P_MODE_OUT_KEEP_A
    ld hl, b3p_init_letters_out_a
    jr z, b3p_rd_cp
    ld hl, b3p_init_letters
ENDIF
b3p_rd_cp:
    ld de, b3p_letters
    ld bc, 90
    ldir
    ret


;-----------------------------------------------
; Main Per-Frame 3D Update & Ultra-Optimized Convex-Quad Rasterization!
b3p_update:
    ; 1. Fast SP-push clear of ONLY dirty rows [b3p_ram_min_ty .. b3p_ram_max_ty] in b3p_namtbl_buf!
    ;    Per-row DI window is only ~240 T -> 100% interrupt-safe, ~3.5x faster than full-screen loop!
    ld a, (b3p_ram_min_ty)
    cp 24
    jr nc, b3p_clr_done
    ld b, a                     ; B = start row
    ld a, (b3p_ram_max_ty)
    cp b
    jr c, b3p_clr_done
    sub b
    inc a                       ; A = nrows (1..24)
    ld c, a                     ; C = row counter
    ; HL = end of first dirty row = b3p_namtbl_buf + (B + 1) * 32
    ld l, b
    inc l
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld de, b3p_namtbl_buf
    add hl, de                  ; HL -> end of row B
    ld de, 0
b3p_clr_row:
    di
        ld (b3p_save_sp), sp
        ld sp, hl
        rept 16
            push de             ; 11 (12) x 16 = 192 MSX1 T per 32-B row!
        endm
        ld sp, (b3p_save_sp)
    ei
    ld de, 32
    add hl, de
    ld de, 0
    dec c
    jr nz, b3p_clr_row

b3p_clr_done:
    ; Reset current frame dirty tile-row bounding box to empty [24..0]
    ld a, 24
    ld (b3p_cur_min_ty), a
    xor a
    ld (b3p_cur_max_ty), a

    ; Initialize Color Table: copy plug-and-play static logo colors, default remaining groups to #F1
    ld hl, b3p_static_colors
    ld de, b3p_clrtbl_buf
    ld bc, B3P_STATIC_CLR_GROUPS
    ldir
    ld hl, b3p_clrtbl_buf + B3P_STATIC_CLR_GROUPS
    ld de, b3p_clrtbl_buf + B3P_STATIC_CLR_GROUPS + 1
    ld bc, 31 - B3P_STATIC_CLR_GROUPS
    ld (hl), #f1
    ldir
    ld a, B3P_DYN_TILE_START
    ld (b3p_next_tid), a

    ; 2. Advance master choreography timer & launch B, R, A, I, N:
    ;    - Mode 0 (OUT_ALL):    all 5 detach at t = 20, 48, 76, 112, 146 (state -> 1)
    ;    - Mode 1 (FLYIN):      all 5 fly IN at t = 4, 22, 40, 58, 76 (state -> 4; <= 2 active)
    ;    - Mode 2 (OUT_KEEP_A): B, N, R, I detach at t = 10, 22, 92, 104 (<= 2 active; A stays center!)
    ld hl, (b3p_master_t)
    inc hl
    ld (b3p_master_t), hl
    ld a, h
    or a
    jp nz, b3p_arm_done
    ld a, (b3p_mode)
    cp B3P_MODE_FLYIN
    jr z, b3p_arm_flyin
    cp B3P_MODE_OUT_KEEP_A
    jr z, b3p_arm_keep_a

    ld a, l
    cp 20
    jr nz, b3p_a1
    ld a, 1
    ld (b3p_letters + 0*18), a
    jp b3p_arm_done
b3p_a1:
    cp 48
    jr nz, b3p_a2
    ld a, 1
    ld (b3p_letters + 1*18), a
    jp b3p_arm_done
b3p_a2:
    cp 76
    jr nz, b3p_a3
    ld a, 1
    ld (b3p_letters + 2*18), a
    jp b3p_arm_done
b3p_a3:
    cp 112
    jr nz, b3p_a4
    ld a, 1
    ld (b3p_letters + 3*18), a
    jp b3p_arm_done
b3p_a4:
    cp 146
    jp nz, b3p_arm_done
    ld a, 1
    ld (b3p_letters + 4*18), a
    jp b3p_arm_done

b3p_arm_keep_a:
    ld a, l
    cp B3P_KEEP_A_T_B
    jr nz, b3p_ka1
    ld a, 1
    ld (b3p_letters + 0*18), a      ; B -> upper-left
    jr b3p_arm_done
b3p_ka1:
    cp B3P_KEEP_A_T_N
    jr nz, b3p_ka2
    ld a, 1
    ld (b3p_letters + 4*18), a      ; N -> upper-right
    jr b3p_arm_done
b3p_ka2:
    cp B3P_KEEP_A_T_R
    jr nz, b3p_ka3
    ld a, 1
    ld (b3p_letters + 1*18), a      ; R -> lower-left (B already gone -> <= 2 active!)
    jr b3p_arm_done
b3p_ka3:
    cp B3P_KEEP_A_T_I
    jr nz, b3p_arm_done
    ld a, 1
    ld (b3p_letters + 3*18), a      ; I -> lower-right (N already gone -> <= 2 active; A stays!)
    jr b3p_arm_done

b3p_arm_flyin:
    ld a, l
    cp 4
    jr nz, b3p_fi1
    ld a, 4
    ld (b3p_letters + 0*18), a
    jr b3p_arm_done
b3p_fi1:
    cp 22
    jr nz, b3p_fi2
    ld a, 4
    ld (b3p_letters + 1*18), a
    jr b3p_arm_done
b3p_fi2:
    cp 40
    jr nz, b3p_fi3
    ld a, 4
    ld (b3p_letters + 2*18), a
    jr b3p_arm_done
b3p_fi3:
    cp 58
    jr nz, b3p_fi4
    ld a, 4
    ld (b3p_letters + 3*18), a
    jr b3p_arm_done
b3p_fi4:
    cp 76
    jr nz, b3p_arm_done
    ld a, 4
    ld (b3p_letters + 4*18), a
b3p_arm_done:

    ; 3. Pass 1: Animate & render all ACTIVE 3D letters (state == 1 or 2) first!
    xor a
    ld (b3p_gone_cnt), a
    ld ix, b3p_letters
    ld b, 5
b3p_let_lp:
    push bc
        ld a, (ix + 0)
        cp 3
        jp z, b3p_let_gone
        or a
        jp z, b3p_let_next      ; static resting letters are stamped in Pass 2 (~350 T each!)

        ; Update 3D position: cx += vx, cy += vy, t += vt (16-bit 8.8!)
        ld l, (ix + 2)
        ld h, (ix + 3)
        ld e, (ix + 8)
        ld d, (ix + 9)
        add hl, de
        ld (ix + 2), l
        ld (ix + 3), h

        ld l, (ix + 4)
        ld h, (ix + 5)
        ld e, (ix + 10)
        ld d, (ix + 11)
        add hl, de
        ld (ix + 4), l
        ld (ix + 5), h

        ld l, (ix + 6)
        ld h, (ix + 7)
        ld e, (ix + 12)
        ld d, (ix + 13)
        add hl, de
        ld (ix + 6), l
        ld (ix + 7), h

        ; Advance all 3 Euler angles (Rx, Ry, Rz)!
        ld a, (ix + 17)
        ld c, a
        add a, a
        add a, c
        ld hl, b3p_ang_vels
        ADD_HL_A
        ld a, (ix + 14)
        add a, (hl)
        ld (ix + 14), a
        inc hl
        ld a, (ix + 15)
        add a, (hl)
        ld (ix + 15), a
        inc hl
        ld a, (ix + 16)
        add a, (hl)
        ld (ix + 16), a

        ; State transitions:
        ;   - State 4 (Fly-IN): after B3P_IN_STEPS (32), snaps cleanly to State 0 (static!), fires THUD + dust!
        ;   - State 1 (Fly-OUT swoop 24 fr) -> State 2 (exponential vanish) -> State 3 (gone)
        inc (ix + 1)
        ld a, (ix + 0)
        cp 4
        jr nz, b3p_st_out_chk
        ld a, (ix + 1)
        cp B3P_IN_STEPS
        jr c, b3p_let_draw
        ; Exact landing! Snap to static resting letter (NEVER 3D-rasterized again!), fire THUD + dust!
        ld (ix + 0), 0
        ld hl, b3p_landed_cnt
        inc (hl)
        call b3p_trigger_thud
        ld a, (ix + 17)
        call b3p_spawn_dust
        jr b3p_let_next

b3p_st_out_chk:
        ld c, a
        ld a, (b3p_mode)
        cp B3P_MODE_OUT_KEEP_A
        jr nz, b3p_st_out_std
        ; Mode 2 (Keep-A): smooth 48-step direct-corner recession -> vanishes as 1x2 px speck in corner!
        ld a, (ix + 1)
        cp B3P_OUT_KEEP_A_STEPS
        jr c, b3p_let_draw
        jr b3p_mark_gone

b3p_st_out_std:
        ld a, c
        cp 1
        jr nz, b3p_st2_chk
        ld a, (ix + 1)
        cp 24
        jr c, b3p_let_draw
        ld (ix + 0), 2
        ld (ix + 12), #c0
        ld (ix + 13), #00       ; initial vt = +0.75/frame
        jr b3p_let_draw

b3p_st2_chk:
        ld l, (ix + 12)
        ld h, (ix + 13)
        ld a, h
        cp 5
        jr nc, b3p_st2_vok
        ld de, 44
        add hl, de
        ld (ix + 12), l
        ld (ix + 13), h
b3p_st2_vok:
        ld a, (ix + 7)          ; log-depth t: vanishes cleanly at t >= 240 (invz = 6 -> 1x2 px speck!)
        cp 240
        jr c, b3p_let_draw

b3p_mark_gone:
        ld (ix + 0), 3
        jr b3p_let_gone

b3p_let_draw:
        call b3p_render_letter_3d
        jr b3p_let_next

b3p_let_gone:
        ld hl, b3p_gone_cnt
        inc (hl)

b3p_let_next:
        ld de, 18
        add ix, de
    pop bc
    dec b
    jp nz, b3p_let_lp

    ; 3b. Pass 2: Stamp high-res 1x1 static tiles for any letters still at rest (state == 0)!
    ;     Stamping AFTER dynamic letters ensures dynamic tiles never touch static tile IDs,
    ;     and only writing into empty cells lets zoomed-in 3D letters pass cleanly in front!
    ld ix, b3p_letters
    ld b, 5
b3p_st_lp:
    ld a, (ix + 0)
    or a
    jr nz, b3p_st_skip
    push bc
        ld a, (ix + 17)         ; letter idx (0..4)
        call b3p_stamp_static_letter
    pop bc
b3p_st_skip:
    ld de, 18
    add ix, de
    djnz b3p_st_lp

    ; Save dirty tile-row bounds for next frame's RAM clear!
    ld a, (b3p_cur_min_ty)
    ld (b3p_ram_min_ty), a
    ld a, (b3p_cur_max_ty)
    ld (b3p_ram_max_ty), a

    ld a, (b3p_mode)
    cp B3P_MODE_FLYIN
    jr z, b3p_chk_in_done
IFNDEF DEMO_INTEGRATED
    cp B3P_MODE_OUT_KEEP_A
    jr z, b3p_chk_keep_a_done

    ld a, (b3p_gone_cnt)
    cp 5
    ret nz
    ld hl, b3p_restart_cnt
    inc (hl)
    ld a, (hl)
    cp 20
    ret c
    call b3p_reset_demo
    ret
ENDIF

b3p_chk_keep_a_done:
    ld a, (b3p_gone_cnt)
    cp 4
    ret nz
    ld hl, b3p_restart_cnt
    inc (hl)
    ld a, (hl)
    cp B3P_OUT_HOLD
    ret c
    ld a, 1
    ld (b3p_done), a
    ret

b3p_chk_in_done:
    ld a, (b3p_landed_cnt)
    cp 5
    ret nz
    ld hl, b3p_restart_cnt
    inc (hl)
    ld a, (hl)
    cp B3P_IN_HOLD
    ret c
    ld a, 1
    ld (b3p_done), a
    ret


;-----------------------------------------------
; Transforms (via Additive Vertex LUTs!), shades (6-level N_z), & rasterizes one 3D letter at IX!
b3p_render_letter_3d:
    ; Align b3p_next_tid to next 8-tile color-group boundary
    ld a, (b3p_next_tid)
    add a, 7
    and #f8
    ret z
    ld (b3p_next_tid), a
    rrca
    rrca
    rrca
    and #1f
    push af                     ; save start_group!

        ; 1. Compute Z-scaled 2D basis (sc_ux, sc_uy, sc_vx, sc_vy), screen center, & N_z!
        call b3p_build_basis

        ; 1a. Deep-Z Speck LOD: when t >= 172 (invz <= 16 -> letter is <= 3x4 px!),
        ;     plot a crisp 2x2 pixel speck at (sc_cx, sc_cy) instead of 6 sub-pixel quads (~14k T saved!)
        ld a, (ix + 7)
        cp 172
        jr c, b3p_lod_full
        call b3p_plot_speck
        jp b3p_let_shade
b3p_lod_full:

        ; 1b. Set single-side convex edge target pages from N_z winding!
        ;     Front (N_z >= 0): CW -> downward edges write xmax (#D1), upward write xmin (#D0)!
        ;     Back  (N_z <  0): CCW -> downward edges write xmin (#D0), upward write xmax (#D1)!
        ld a, (b3p_nz)
        bit 7, a
        jr nz, b3p_wind_back
        ld a, b3p_xmax >> 8
        ld (b3p_edge_down_hi), a
        ld a, b3p_xmin >> 8
        ld (b3p_edge_up_hi), a
        jr b3p_wind_ok
b3p_wind_back:
        ld a, b3p_xmin >> 8
        ld (b3p_edge_down_hi), a
        ld a, b3p_xmax >> 8
        ld (b3p_edge_up_hi), a
b3p_wind_ok:

        ; 2. Lookup mesh header [n_verts, n_quads]
        ld a, (ix + 17)
        add a, a
        ld hl, b3p_mesh_ptrs
        ADD_HL_A
        ld e, (hl)
        inc hl
        ld d, (hl)
        ld a, (de)
        ld (b3p_nverts), a
        inc de
        ld a, (de)
        ld (b3p_nquads), a
        inc de
        ld (b3p_mesh_ptr), de

        ; 3. Project ALL vertices -> b3p_proj_v (ZERO multiplies per vertex!)
        call b3p_transform_verts

        ; 4. Rasterize ALL convex quads into transposed Screen 1 tiles!
        ld hl, (b3p_mesh_ptr)
        ld a, (b3p_nquads)
        ld b, a
b3p_rq_lp:
        push bc
        push hl
            call b3p_draw_quad_from_hl
        pop hl
        inc hl
        inc hl
        inc hl
        inc hl
        pop bc
        djnz b3p_rq_lp

b3p_let_shade:
    pop bc                      ; B = start_group!
    ; 5. Assign 6-level Lambertian lighting color from b3p_nz to [start_group .. end_group]!
    ld a, (b3p_nz)
    bit 7, a
    jr nz, b3p_clr_back
    cp 92
    ld c, #f1                   ; Bright White
    jr nc, b3p_clr_fill
    cp 48
    ld c, #71                   ; Cyan
    jr nc, b3p_clr_fill
    ld c, #41                   ; Dark Blue
    jr b3p_clr_fill
b3p_clr_back:
    neg
    cp 92
    ld c, #b1                   ; Light Yellow
    jr nc, b3p_clr_fill
    cp 48
    ld c, #91                   ; Orange/Light Red
    jr nc, b3p_clr_fill
    ld c, #61                   ; Dark Red
b3p_clr_fill:
    ld a, (b3p_next_tid)
    dec a
    rrca
    rrca
    rrca
    and #1f
    sub b
    ret c
    inc a
    ld d, a
    ld hl, b3p_clrtbl_buf
    ld a, b
    ADD_HL_A
    ld b, d
b3p_cf_lp:
    ld (hl), c
    inc hl
    djnz b3p_cf_lp
    ret


; Deep-Z Speck LOD: plots a crisp 2x2 pixel dot at (b3p_sc_cx, b3p_sc_cy) in current color group!
b3p_plot_speck:
    ld a, (b3p_sc_cy)           ; y_half (0..95)
    ld c, a
    ; Update dirty tile-row bounds
    rrca
    rrca
    and #1f
    ld hl, b3p_cur_min_ty
    cp (hl)
    jr nc, $+3
    ld (hl), a
    ld hl, b3p_cur_max_ty
    cp (hl)
    jr c, $+3
    ld (hl), a
    ; Compute nt cell DE = b3p_namtbl_buf + (y_half >> 2) * 32 + (x >> 3)
    ld a, c
    and #fc
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    ld de, b3p_namtbl_buf
    add hl, de
    ld a, (b3p_sc_cx)
    ld b, a                     ; B = x
    rrca
    rrca
    rrca
    and #1f
    add a, l
    ld l, a
    ex de, hl                   ; DE -> namtbl cell!
    ; Set H' = pat_buf_hi + (y_half & 3)
    ld a, c
    and 3
    add a, b3p_pat_buf >> 8
    exx
        ld h, a
    exx
    ; 2-px mask at bit (x & 7): #C0 >> (x & 7) (clamped to #03 at bit 7)
    ld a, b
    and 7
    ld hl, b3p_speck_masks
    ADD_HL_A
    ld a, (hl)
    ld c, a
    ld a, (de)
    or a
    jr z, b3p_ps_new
    exx
        ld l, a
    exx
    ld a, c
    exx
        or (hl)
        ld (hl), a
    exx
    ret
b3p_ps_new:
    ld a, c
    jp b3p_alloc_plot_de

b3p_speck_masks:
    db #c0, #60, #30, #18, #0c, #06, #03, #03


;-----------------------------------------------
; Computes Z-scaled 2D basis (sc_ux, sc_uy, sc_vx, sc_vy), screen center (sc_cx, sc_cy), & N_z!
b3p_build_basis:
    ld a, (ix + 0)
    or a
    jr nz, b3p_bb_3d
    ld a, 1
    ld (b3p_is_static), a
    ld a, 127
    ld (b3p_nz), a
    ld a, (ix + 3)
    ld l, a
    add a, a
    sbc a, a
    ld h, a
    ld de, 128
    add hl, de
    ld (b3p_sc_cx), hl
    ld a, (ix + 5)
    sra a
    ld l, a
    add a, a
    sbc a, a
    ld h, a
    ld de, 48
    add hl, de
    ld (b3p_sc_cy), hl
    ret

b3p_bb_3d:
    xor a
    ld (b3p_is_static), a

    ; Lookup invZ = b3p_recip[t] (exponential curve, clamped t >= 8)
    ld a, (ix + 7)
    cp 8
    jr nc, b3p_bb_zok
    ld a, 8
b3p_bb_zok:
    ld h, b3p_recip >> 8
    ld l, a
    ld a, (hl)
    ld (b3p_cur_invz), a

    ; Compute Euler 3x3 columns (ux, uy, vx, vy, nz)
    ld h, b3p_sin >> 8
    ld a, (ix + 14)
    ld l, a
    ld a, (hl)
    ld (b3p_sx_trig), a
    ld a, l
    add a, 64
    ld l, a
    ld a, (hl)
    ld (b3p_cx_trig), a

    ld a, (ix + 15)
    ld l, a
    ld a, (hl)
    ld (b3p_sy_trig), a
    ld a, l
    add a, 64
    ld l, a
    ld a, (hl)
    ld (b3p_cy_trig), a

    ld a, (ix + 16)
    ld l, a
    ld a, (hl)
    ld (b3p_sz_trig), a
    ld a, l
    add a, 64
    ld l, a
    ld a, (hl)
    ld (b3p_cz_trig), a

    ; ux = (cy * cz) >> 7, uy = (cy * sz) >> 7
    ld a, (b3p_cy_trig)
    ld e, a
    ld a, (b3p_cz_trig)
    call b3p_mul_shr7
    ld (b3p_ux), a

    ld a, (b3p_cy_trig)
    ld e, a
    ld a, (b3p_sz_trig)
    call b3p_mul_shr7
    ld (b3p_uy), a

    ; sxsy = (sx * sy) >> 7
    ld a, (b3p_sx_trig)
    ld e, a
    ld a, (b3p_sy_trig)
    call b3p_mul_shr7
    ld (b3p_sxsy), a

    ; vx = clamp(((sxsy * cz) >> 7) - ((cx * sz) >> 7), -127, +127)
    ld a, (b3p_sxsy)
    ld e, a
    ld a, (b3p_cz_trig)
    call b3p_mul_shr7
    push af
        ld a, (b3p_cx_trig)
        ld e, a
        ld a, (b3p_sz_trig)
        call b3p_mul_shr7
        neg
        ld c, a
    pop af
    call b3p_add_sat_s8
    ld (b3p_vx), a

    ; vy = clamp(((sxsy * sz) >> 7) + ((cx * cz) >> 7), -127, +127)
    ld a, (b3p_sxsy)
    ld e, a
    ld a, (b3p_sz_trig)
    call b3p_mul_shr7
    push af
        ld a, (b3p_cx_trig)
        ld e, a
        ld a, (b3p_cz_trig)
        call b3p_mul_shr7
        ld c, a
    pop af
    call b3p_add_sat_s8
    ld (b3p_vy), a

    ; nz = (cx * cy) >> 7
    ld a, (b3p_cx_trig)
    ld e, a
    ld a, (b3p_cy_trig)
    call b3p_mul_shr7
    ld (b3p_nz), a

    ; Scale 4 basis components & center by invZ (O(1) quarter-square, ONLY 6 calls per letter!):
    ld a, (b3p_ux)
    call b3p_mul_s8_invz_shr7
    ld (b3p_sc_ux), hl
    ld a, (b3p_uy)
    call b3p_mul_s8_invz_shr7
    ld (b3p_sc_uy), hl
    ld a, (b3p_vx)
    call b3p_mul_s8_invz_shr7
    ld (b3p_sc_vx), hl
    ld a, (b3p_vy)
    call b3p_mul_s8_invz_shr7
    ld (b3p_sc_vy), hl

    ld a, (b3p_mode)
    or a
    jr nz, b3p_bb_direct_c      ; Fly-IN & Keep-A Fly-OUT: direct screen-space corner lanes (0 overlap!)

    ld a, (ix + 3)              ; Fly-OUT: perspective-projected signed Cx
    call b3p_mul_s8_invz_shr7
    ld de, 128
    add hl, de
    ld (b3p_sc_cx), hl

    ld a, (ix + 5)              ; Fly-OUT: perspective-projected signed Cy -> 0..95 (center=48)
    call b3p_mul_s8_invz_shr7
    sra h
    rr l
    ld de, 48
    add hl, de
    ld (b3p_sc_cy), hl
    ret

b3p_bb_direct_c:
    ld a, (ix + 3)              ; signed Cx (-127..+127) -> S_cx = 128 + Cx (1..255)
    ld l, a
    add a, a
    sbc a, a
    ld h, a
    ld de, 128
    add hl, de
    ld (b3p_sc_cx), hl

    ld a, (ix + 5)              ; signed Cy (-127..+127) -> S_cy = 48 + (Cy >> 1) (0..95)
    sra a
    ld l, a
    add a, a
    sbc a, a
    ld h, a
    ld de, 48
    add hl, de
    ld (b3p_sc_cy), hl
    ret


; Helper: signed saturating A = clamp(s8(A) + s8(C), -127, +127)
b3p_add_sat_s8:
    ld l, a
    add a, a
    sbc a, a
    ld h, a
    ld a, c
    ld e, a
    add a, a
    sbc a, a
    ld d, a
    add hl, de
    ld a, h
    or a
    jr z, b3p_as_pos
    cp #ff
    jr z, b3p_as_neg
    bit 7, h
    ld a, 127
    ret z
    ld a, -127
    ret
b3p_as_pos:
    ld a, l
    bit 7, a
    ret z
    ld a, 127
    ret
b3p_as_neg:
    ld a, l
    bit 7, a
    jr z, b3p_as_nmin
    cp #80
    ret nz
b3p_as_nmin:
    ld a, -127
    ret


; Helper: HL = signed 16-bit (s8(A) * b3p_cur_invz) >> 7 using O(1) 512-entry quarter-square!
b3p_mul_s8_invz_shr7:
    bit 7, a
    ld d, 0
    jr z, b3p_msi_p
    ld d, 1
    neg
b3p_msi_p:
    push de                     ; save sign in D
        ld e, a                 ; E = |A| (0..127)
        ld a, (b3p_cur_invz)    ; A = invz (4..255)
        call b3p_mul_u8_u8      ; HL = |A| * invz (0..32385)
        add hl, hl
        ld l, h
        ld h, 0
        rl h                    ; HL = exact >> 7 (0..253)!
    pop de
    ld a, d
    or a
    ret z
    xor a
    sub l
    ld l, a
    sbc a, a
    sub h
    ld h, a
    ret


;-----------------------------------------------
; Exact O(1) Unsigned 8x8 -> 16-bit Quarter-Square Multiply: HL = u8(A) * u8(E)!
; Uses 512-entry b3p_qsq_lo (#C400..#C5FF) & b3p_qsq_hi (#C600..#C7FF)!
b3p_mul_u8_u8:
    ld c, a                     ; C = A
    add a, e                    ; A = (A + E) & 255, CF = bit 8
    ld l, a
    ld a, b3p_qsq_lo >> 8       ; #C4
    adc a, 0                    ; #C4 or #C5
    ld h, a
    ld b, (hl)                  ; B = qsq_lo[sum]
    inc h
    inc h                       ; #C6 or #C7
    ld h, (hl)                  ; H = qsq_hi[sum]
    ld l, b                     ; HL = qsq[sum]
    ld a, c
    sub e
    jr nc, b3p_mu_dp
    neg
b3p_mu_dp:
    ex de, hl                   ; DE = qsq[sum]
    ld l, a
    ld h, b3p_qsq_lo >> 8       ; #C4 (diff is always 0..255)
    ld c, (hl)
    inc h
    inc h                       ; #C6
    ld b, (hl)                  ; BC = qsq[diff]
    ex de, hl
    or a
    sbc hl, bc                  ; HL = EXACT A * E!
    ret


; Exact O(1) Signed 8x8 -> 16-bit Multiply: HL = s8(A) * s8(E)!
b3p_mul_s8_s8:
    ld b, a
    xor e
    push af                     ; save sign bit 7
        ld a, b
        bit 7, a
        jr z, b3p_m1p
        neg
b3p_m1p:
        ld b, a
        ld a, e
        bit 7, a
        jr z, b3p_m2p
        neg
b3p_m2p:
        ld e, a
        ld a, b
        call b3p_mul_u8_u8
    pop af
    bit 7, a
    ret z
    xor a
    sub l
    ld l, a
    sbc a, a
    sub h
    ld h, a
    ret

b3p_mul_shr7:
    call b3p_mul_s8_s8
    add hl, hl
    ld a, h
    ret


;-----------------------------------------------
; Additive Vertex LUT Builder + Zero-Multiply 3D Vertex Transformer!
; Builds 4 tiny tables in #D700 (lo) / #D800 (hi) ONCE per letter:
;   - ux (-12..+12) at L = 4..28    (center 16, base = +64 for exact >>7 rounding!)
;   - vx (-16..+16) at L = 64..96   (center 80, base = 0)
;   - uy (-12..+12) at L = 132..156 (center 144, base = +128 for exact >>8 rounding!)
;   - vy (-16..+16) at L = 192..224 (center 208, base = 0)
; Helper: fills one axis table (unrolled 4x -> ~55 MSX1 T/entry, ZERO multiplies!)
;   Input: HL = base at 0, DE = signed 16-bit step, C = center index, A = groups of 4 (3 for u, 4 for v)
; Fully unrolled 1-byte baked-center axis LUT builders (ZERO loop overhead -> 30 MSX1 T/entry!)
;   b3p_fill_vlut_16: fills -16..+16 around center C (falls through into 12!)
;   b3p_fill_vlut_12: fills -12..+12 around center C
b3p_fill_vlut_16:
    push bc
    push hl
        ld b, b3p_vlut >> 8
        ld a, h
        ld (bc), a
        rept 16
            add hl, de
            inc c
            ld a, h
            ld (bc), a
        endm
    pop hl
    pop bc
    xor a
    sub e
    ld e, a
    sbc a, a
    sub d
    ld d, a
    ld b, b3p_vlut >> 8
    rept 16
        add hl, de
        dec c
        ld a, h
        ld (bc), a
    endm
    ret

b3p_fill_vlut_12:
    push bc
    push hl
        ld b, b3p_vlut >> 8
        ld a, h
        ld (bc), a
        rept 12
            add hl, de
            inc c
            ld a, h
            ld (bc), a
        endm
    pop hl
    pop bc
    xor a
    sub e
    ld e, a
    sbc a, a
    sub d
    ld d, a
    ld b, b3p_vlut >> 8
    rept 12
        add hl, de
        dec c
        ld a, h
        ld (bc), a
    endm
    ret


; Stamps one high-res 1x1 static letter (A = 0..4) from b3p_static_map_ptrs into b3p_namtbl_buf!
b3p_stamp_static_letter:
    add a, a
    ld hl, b3p_static_map_ptrs
    ADD_HL_A
    ld e, (hl)
    inc hl
    ld d, (hl)
    ex de, hl                   ; HL -> [tx, ty, w, h, tid...]
    ld c, (hl)                  ; C = tx
    inc hl
    ld b, (hl)                  ; B = ty
    inc hl
    ld d, (hl)                  ; D = w
    inc hl
    ld e, (hl)                  ; E = h
    inc hl
    ; Update frame dirty tile-row range [b3p_cur_min_ty .. b3p_cur_max_ty]!
    push hl
        ld a, b
        ld hl, b3p_cur_min_ty
        cp (hl)
        jr nc, b3p_ss_nmin
        ld (hl), a
b3p_ss_nmin:
        ld a, b
        add a, e
        dec a                   ; ty + h - 1
        ld hl, b3p_cur_max_ty
        cp (hl)
        jr c, b3p_ss_nmax
        ld (hl), a
b3p_ss_nmax:
        ; Compute DE_dest = b3p_namtbl_buf + ty * 32 + tx
        ld l, b
        ld h, 0
        add hl, hl
        add hl, hl
        add hl, hl
        add hl, hl
        add hl, hl
        ld a, l
        add a, c
        ld l, a
        ld bc, b3p_namtbl_buf
        add hl, bc
        ex de, hl               ; DE = dest in b3p_namtbl_buf; HL = (D=w, E=h) -> save w in B, h in C!
        ld b, h                 ; B = w
        ld c, l                 ; C = h
    pop hl                      ; HL = src tile IDs!
b3p_ss_row:
    push bc                     ; save B=w, C=h
    push de                     ; save row start in b3p_namtbl_buf
b3p_ss_col:
        ld a, (hl)              ; static tid (0 = transparent)
        inc hl
        or a
        jr z, b3p_ss_skip
        ld c, a
        ld a, (de)
        or a                    ; leave dynamic 3D letter on top if cell already occupied!
        jr nz, b3p_ss_skip
        ld a, c
        ld (de), a
b3p_ss_skip:
        inc de
        djnz b3p_ss_col
    pop de
    ld a, e
    add a, 32
    ld e, a
    jr nc, b3p_ss_nc
    inc d
b3p_ss_nc:
    pop bc
    dec c
    jr nz, b3p_ss_row
    ret


; Helper: HL = signed 16-bit s16(HL, |HL|<=255) * s8(A, |A|<=16) via O(1) quarter-square!
b3p_mul_sc_s8:
    ld d, a                     ; D = s8(u or v)
    xor h
    push af                     ; save result sign bit 7
        bit 7, h
        jr z, b3p_msc_hp
        xor a
        sub l
        ld l, a                 ; L = |HL| (0..255)
b3p_msc_hp:
        ld e, l                 ; E = |sc| (0..255)
        ld a, d
        bit 7, a
        jr z, b3p_msc_ap
        neg
b3p_msc_ap:
        call b3p_mul_u8_u8      ; HL = |sc| * |u|!
    pop af
    bit 7, a
    ret z
    xor a
    sub l
    ld l, a
    sbc a, a
    sub h
    ld h, a
    ret


b3p_transform_verts:
    ; Tiny letter (nverts < 6, i.e. I=4): skip 112-entry LUT build -> direct O(1) qsq!
    ld a, (b3p_nverts)
    cp 6
    jp nc, b3p_tv_lut

    ; Direct O(1) quarter-square transform for tiny letter I (4 verts)!
    ld b, a
    ld hl, (b3p_mesh_ptr)
    ld de, b3p_proj_v
b3p_tv_dir_lp:
    push bc
    push de
        ld a, (hl)              ; u
        inc hl
        ld (b3p_cur_u), a
        ld a, (hl)              ; v
        inc hl
        ld (b3p_cur_v), a
        ld (b3p_mesh_ptr), hl
        ; SX = S_cx + ((u*sc_ux + v*sc_vx + 64) >> 7)
        ld hl, (b3p_sc_ux)
        ld a, (b3p_cur_u)
        call b3p_mul_sc_s8
        push hl
            ld hl, (b3p_sc_vx)
            ld a, (b3p_cur_v)
            call b3p_mul_sc_s8
        pop bc
        add hl, bc
        ld bc, 64
        add hl, bc
        add hl, hl              ; H = signed (sum >> 7)!
        ld a, (b3p_sc_cx)
        add a, h
        push af                 ; save sx
            ; SY = S_cy + ((u*sc_uy + v*sc_vy + 128) >> 8)
            ld hl, (b3p_sc_uy)
            ld a, (b3p_cur_u)
            call b3p_mul_sc_s8
            push hl
                ld hl, (b3p_sc_vy)
                ld a, (b3p_cur_v)
                call b3p_mul_sc_s8
            pop bc
            add hl, bc
            ld bc, 128
            add hl, bc          ; H = signed (sum >> 8)!
            ld a, (b3p_sc_cy)
            add a, h
            ; Update per-letter dirty tile-row bounds from sy_half:
            ld c, a
            rrca
            rrca
            and #1f
            ld hl, b3p_cur_min_ty
            cp (hl)
            jr nc, $+3
            ld (hl), a
            ld hl, b3p_cur_max_ty
            cp (hl)
            jr c, $+3
            ld (hl), a
            ld a, c
        pop bc                  ; B = sx
    pop de
        ld c, a                 ; C = sy_half
        ld a, b
        ld (de), a
        inc de
        ld a, c
        ld (de), a
        inc de
        ld hl, (b3p_mesh_ptr)
    pop bc
    dec b
    jp nz, b3p_tv_dir_lp
    ret

    ; Ultra-Fast 1-Byte Baked-Center Additive LUT Transform for B, R, A, N!
    ; (~145 MSX1 T/vertex: ONE 8-bit add for sx, ONE 8-bit add for sy, ZERO clamping!)
b3p_tv_lut:
    ld hl, (b3p_sc_ux)
    add hl, hl                  ; step = sc_ux << 1 (8.8 for >> 7!)
    ex de, hl
    ld a, (b3p_sc_cx)           ; bake S_cx directly into vlut_ux!
    ld h, a
    ld l, 128                   ; +0.5 round-to-nearest!
    ld c, 16
    call b3p_fill_vlut_12

    ld hl, (b3p_sc_vx)
    add hl, hl                  ; step = sc_vx << 1
    ex de, hl
    ld hl, 128                  ; 0 + 0.5 rounding
    ld c, 80
    call b3p_fill_vlut_16

    ld de, (b3p_sc_uy)          ; step = sc_uy (8.8 for >> 8!)
    ld a, (b3p_sc_cy)           ; bake S_cy directly into vlut_uy!
    ld h, a
    ld l, 128                   ; +0.5 round-to-nearest!
    ld c, 144
    call b3p_fill_vlut_12

    ld de, (b3p_sc_vy)          ; step = sc_vy
    ld hl, 128
    ld c, 208
    call b3p_fill_vlut_16

    ; Setup shadow regs: HL' = mesh_ptr, DE' = b3p_proj_v, B' = nverts!
    ; Main regs held across loop: H = b3p_vlut >> 8 (#D7), D = min_sy (96), E = max_sy (0)!
    ld a, (b3p_nverts)
    exx
        ld b, a
        ld hl, (b3p_mesh_ptr)
        ld de, b3p_proj_v
    exx
    ld h, b3p_vlut >> 8
    ld d, 96                    ; D = letter min sy_half
    ld e, 0                     ; E = letter max sy_half

b3p_tv_3d_lp:
    exx
        ld a, (hl)              ; u (-12..+12)
        inc hl
        add a, 16               ; u_idx (4..28)
        ld c, a                 ; C' = u_idx
        ld a, (hl)              ; v (-16..+16)
        inc hl
        add a, 80               ; v_idx (64..96)
        ex af, af'              ; A' = v_idx
        ld a, c                 ; A = u_idx
    exx
    ; SX = vlut_ux[u] + vlut_vx[v] (ONE 8-bit ADD, ZERO shifts, ZERO clamp!)
    ld l, a
    ld c, (hl)                  ; C = round(S_cx + u*sc_ux/128)
    ex af, af'
    ld l, a
    ex af, af'
    ld a, c
    add a, (hl)                 ; A = sx!
    exx
        ld (de), a              ; store sx
        inc de
        ld a, c                 ; A = u_idx
    exx
    ; SY = vlut_uy[u] + vlut_vy[v] (ONE 8-bit ADD, ZERO shifts, ZERO clamp!)
    or #80                      ; uy_idx (132..156)
    ld l, a
    ld c, (hl)                  ; C = round(S_cy + u*sc_uy/256)
    ex af, af'
    or #80                      ; vy_idx (192..224)
    ld l, a
    ld a, c
    add a, (hl)                 ; A = sy_half!
    ; Track letter [min_sy .. max_sy] in D, E (updates dirty ty ONCE per letter!):
    cp d
    jr nc, $+3
    ld d, a
    cp e
    jr c, $+3
    ld e, a
    exx
        ld (de), a              ; store sy_half
        inc de
        dec b
    exx
    jp nz, b3p_tv_3d_lp
    exx
        ld (b3p_mesh_ptr), hl
    exx
    ; Update frame dirty tile-row bounds ONCE per letter from D=min_sy, E=max_sy!
    ld a, d
    rrca
    rrca
    and #1f
    ld hl, b3p_cur_min_ty
    cp (hl)
    jr nc, $+3
    ld (hl), a
    ld a, e
    rrca
    rrca
    and #1f
    ld hl, b3p_cur_max_ty
    cp (hl)
    jr c, $+3
    ld (hl), a
    ret


;-----------------------------------------------
; Ultra-Fast Convex Quad Rasterizer:
;   Unrolled Page-Aligned Loader + Zero-IX Edge Dispatch + Merged-EXX Inlined Span Loop!
b3p_draw_quad_from_hl:
    ; 1. Unrolled load of 4 projected verts in (sy_half, sx) byte order into b3p_q_verts!
    ;    (Storing y first, x second lets ld de,(b3p_q_verts) load E=y, D=x directly — ZERO IX!)
    exx
        ld h, b3p_proj_v >> 8
        ld b, 96                ; B' = ymin
        ld c, 0                 ; C' = ymax
    exx
    ld de, b3p_q_verts
    rept 4
        ld a, (hl)              ; vert idx (0..23)
        inc hl
        add a, a                ; idx * 2
        exx
            ld l, a
            ld d, (hl)          ; D' = sx
            inc l
            ld a, (hl)          ; A = sy_half
            cp b
            jr nc, $+3
            ld b, a             ; ymin = min(ymin, sy)
            cp c
            jr c, $+3
            ld c, a             ; ymax = max(ymax, sy)
        exx
        ld (de), a              ; store sy_half at +0 (low byte -> E/L!)
        inc de
        exx
            ld a, d             ; A = sx
        exx
        ld (de), a              ; store sx at +1 (high byte -> D/H!)
        inc de
    endm
    exx
        ld a, b                 ; A = ymin
        ld (b3p_q_ymin), a
        ld a, c                 ; A = ymax
        ld (b3p_q_ymax), a
    exx
    ld d, a                     ; D = ymax
    ld a, (b3p_q_ymin)
    ld c, a                     ; C = ymin
    ld a, d
    cp c
    ret c                       ; empty

    ; 2. Special case: flat 1-row quad (ymin == ymax)
    jr nz, b3p_dq_edges
    ld hl, b3p_q_verts + 1      ; x-coords are at +1, +3, +5, +7!
    ld a, (hl)
    ld d, a                     ; D = min_x
    ld e, a                     ; E = max_x
    ld b, 3
b3p_dq_f1:
    inc hl
    inc hl
    ld a, (hl)
    cp d
    jr nc, b3p_dq_fn1
    ld d, a
b3p_dq_fn1:
    cp e
    jr c, b3p_dq_fn2
    ld e, a
b3p_dq_fn2:
    djnz b3p_dq_f1
    ld h, b3p_xmin >> 8
    ld l, c
    ld (hl), d
    inc h
    ld (hl), e
    ld d, c
    jr b3p_dq_fill_start

b3p_dq_edges:
    ; 3. Zero-IX single-side convex edge dispatch (ld de,(nn) loads E=y, D=x in 22 T!)
    ld de, (b3p_q_verts + 0)
    ld hl, (b3p_q_verts + 2)
    call b3p_scan_edge_fast
    ld de, (b3p_q_verts + 2)
    ld hl, (b3p_q_verts + 4)
    call b3p_scan_edge_fast
    ld de, (b3p_q_verts + 4)
    ld hl, (b3p_q_verts + 6)
    call b3p_scan_edge_fast
    ld de, (b3p_q_verts + 6)
    ld hl, (b3p_q_verts + 0)
    call b3p_scan_edge_fast

    ld a, (b3p_q_ymin)
    ld c, a
    ld a, (b3p_q_ymax)
    ld d, a

b3p_dq_fill_start:
    ; 4. Setup register-resident inlined span loop!
    ld a, c
    and #fc
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    ld de, b3p_namtbl_buf
    add hl, de
    ld (b3p_nt_row), hl

    ld a, (b3p_q_ymax)
    sub c
    inc a
    ld b, a                     ; B = nrows
    ld a, c
    and 3
    add a, b3p_pat_buf >> 8     ; A = init pat_hi (#C8/#C9/#CA/#CB — 4 pages!)
    exx
        ld h, a                 ; H' = pat_hi!
    exx
    ld a, b                     ; A = nrows
    ld d, c                     ; D = ymin
    exx
        ld b, a                 ; B' = nrows!
    exx
    ld a, d                     ; A = ymin -> ALSO enters b3p_sp_lp with A = cur_y!
    exx
        ld c, a                 ; C' = cur_y!
    exx

    ; --- ULTRA-FAST 4-PAGE MERGED-EXX REGISTER-RESIDENT SPAN LOOP! (Entry: A = cur_y!) ---
b3p_sp_lp:
    ld l, a
    ld h, b3p_xmin >> 8
    ld d, (hl)                  ; D = x0 (stays in reg!)
    inc h
    ld e, (hl)                  ; E = x1 (stays in reg!)
    ld a, e
    cp d
    jp c, b3p_sp_next           ; x1 < x0 -> skip

    ; O(1) tile column lookup: B = tx0, A = tx1 - tx0
    ld h, b3p_x_to_tx >> 8
    ld l, d
    ld b, (hl)                  ; B = tx0 (0..31)
    ld l, e
    ld a, (hl)                  ; A = tx1 (0..31)
    sub b                       ; A = span_tiles - 1 (0..31)
    jr nz, b3p_sp_multi

    ; --- SINGLE-TILE SPAN (100% INLINED, 1 WRITE, SINGLE EXX PAIR!) ---
    ld h, b3p_lmask_256 >> 8
    ld l, d
    ld c, (hl)                  ; C = lmask[x0]
    inc h                       ; rmask_256
    ld l, e
    ld a, (hl)
    and c                       ; A = combined mask
    ex af, af'                  ; save mask in A'
    ld hl, (b3p_nt_row)
    ld a, l
    add a, b                    ; + tx0
    ld l, a
    ld a, (hl)                  ; A = tid
    or a
    jr z, b3p_sp_s1_new
    exx
        ld l, a                 ; HL' -> (pat_hi, tid)
        ex af, af'              ; A = mask!
        or (hl)
        ld (hl), a              ; SINGLE WRITE (4-page buffer!)
    exx
    jr b3p_sp_next
b3p_sp_s1_new:
    ex de, hl                   ; DE -> namtbl cell
    ex af, af'                  ; A = mask!
    call b3p_alloc_plot_de
    jr b3p_sp_next

    ; --- MULTI-TILE SPAN (1 WRITE PER TILE, D' HOLDS SPAN COUNT -> ZERO PUSH/POP!) ---
b3p_sp_multi:
    exx
        ld d, a                 ; save span_tiles - 1 in D' (ZERO push/pop!)
    exx
    ld h, b3p_rmask_256 >> 8
    ld l, e
    ld a, (hl)                  ; right_mask
    ex af, af'                  ; save right_mask in A'
    ld h, b3p_lmask_256 >> 8
    ld l, d
    ld c, (hl)                  ; C = left_mask
    ld hl, (b3p_nt_row)
    ld a, l
    add a, b
    ld e, a
    ld d, h                     ; DE -> namtbl cell!
    ; Left edge tile:
    ld a, (de)
    or a
    jr z, b3p_sm_lnew
    exx
        ld l, a
    exx
    ld a, c
    exx
        or (hl)
        ld (hl), a              ; SINGLE WRITE!
    exx
    jr b3p_sm_ldone
b3p_sm_lnew:
    ld a, c
    call b3p_alloc_plot_de
b3p_sm_ldone:
    inc de
    exx
        ld a, d                 ; restore span_tiles - 1 from D'!
    exx
    dec a
    jr z, b3p_sm_right
    ld b, a
b3p_sm_mid:
    ld a, (de)
    or a
    jr z, b3p_sm_mnew
    exx
        ld l, a
        ld (hl), #ff            ; SINGLE WRITE!
    exx
    inc de
    djnz b3p_sm_mid
    jr b3p_sm_right
b3p_sm_mnew:
    ld a, #ff
    call b3p_alloc_plot_de
    inc de
    djnz b3p_sm_mid
b3p_sm_right:
    ; right_mask is ALREADY in A' -> SINGLE EXX PAIR + SINGLE WRITE!
    ld a, (de)
    or a
    jr z, b3p_sm_rnew
    exx
        ld l, a
        ex af, af'              ; A = right_mask!
        or (hl)
        ld (hl), a              ; SINGLE WRITE!
    exx
    jr b3p_sp_next
b3p_sm_rnew:
    ex af, af'                  ; A = right_mask!
    call b3p_alloc_plot_de

b3p_sp_next:
    exx
        inc c                   ; cur_y++
        inc h                   ; pat_hi++ (#C8->#C9->#CA->#CB->#CC!)
        ld a, h
        cp (b3p_pat_buf >> 8) + 4
        jr c, b3p_sp_phok
        ld h, b3p_pat_buf >> 8
        exx
        ld hl, (b3p_nt_row)
        ld de, 32
        add hl, de
        ld (b3p_nt_row), hl
        exx
b3p_sp_phok:
        ld a, c                 ; load next cur_y into A BEFORE leaving EXX!
        dec b
    exx
    jp nz, b3p_sp_lp
    ret


; Allocates a fresh tile at (DE), clears ONLY 4 transposed pages (#C8..#CB), and writes mask A into H'!
; Preserves B, DE, B', C', H', A'!
b3p_alloc_plot_de:
    ld c, a
    ld a, (b3p_next_tid)
    cp 255
    ret z
    ld (de), a
    ld l, a
    inc a
    ld (b3p_next_tid), a
    ld h, b3p_pat_buf >> 8
    xor a
    ld (hl), a
    inc h
    ld (hl), a
    inc h
    ld (hl), a
    inc h
    ld (hl), a
    ld a, l                     ; A = tid
    exx
        ld l, a                 ; HL' -> (pat_hi, tid)!
    exx
    ld a, c                     ; A = mask
    exx
        ld (hl), a              ; SINGLE WRITE!
    exx
    ret


;-----------------------------------------------
; Ultra-Fast Single-Side Convex Edge Walker (~54 MSX1 T/scanline, vertical fast-path ~21 T/row!)
; Input: D=x0, E=y0, H=x1, L=y1 (0..255 / 0..95). Preserves IX!
b3p_scan_edge_fast:
    ld a, l
    sub e                       ; A = y1 - y0
    ret z                       ; horizontal edge -> skip! (endpoints written by adjacent edges!)
    jr nc, b3p_sef_down
    ; Upward edge (y0 > y1): swap endpoints & target b3p_edge_up_hi!
    neg                         ; A = dy = y0 - y1 (1..95)
    ex de, hl                   ; now D=x_top, E=y_top, H=x_bot, L=y_bot!
    ld c, a                     ; C = dy
    ld a, (b3p_edge_up_hi)
    jr b3p_sef_set_hl
b3p_sef_down:
    ld c, a                     ; C = dy = y1 - y0 (1..95)
    ld a, (b3p_edge_down_hi)
b3p_sef_set_hl:
    ; Setup shadow HL' = (target_hi, y_top)!
    exx
        ld h, a                 ; H' = #D0 (xmin) or #D1 (xmax)!
    exx
    ld a, e                     ; A = y_top
    exx
        ld l, a                 ; HL' -> xmin[y_top] or xmax[y_top]!
    exx

    ; Fast-path dy == 1: plot (x_top, y_top) & (x_bot, y_top+1) directly!
    ld a, c
    cp 1
    jr nz, b3p_sef_chk_vert
    ld a, d
    exx
        ld (hl), a
        inc l
    exx
    ld a, h
    exx
        ld (hl), a
    exx
    ret

b3p_sef_chk_vert:
    ; Compute signed dx = x_bot - x_top (H - D)
    ld a, h
    sub d
    jr nz, b3p_sef_diag
    ; --- VERTICAL EDGE FAST-PATH (~26 MSX1 T/ROW, ZERO EXX IN LOOP!) ---
    ld a, c
    inc a                       ; dy + 1 rows inclusive!
    exx
        ld b, a
    exx
    ld a, d                     ; constant x!
    exx
b3p_sef_vlp:
        ld (hl), a
        inc l
        djnz b3p_sef_vlp
    exx
    ret

b3p_sef_diag:
    ; A = x_bot - x_top (non-zero!), CF = negative!
    ld b, 0
    jr nc, b3p_sef_dxp
    neg                         ; A = |dx| (1..255)
    ld b, 1                     ; B = negative flag
b3p_sef_dxp:
    push hl                     ; save H = x_bot!
    push de                     ; save D = x_top!
    push bc                     ; save B = sign, C = dy!
        ld e, a                 ; E = |dx| (1..255)
        ld h, b3p_inv_dy >> 8
        ld l, c
        ld a, (hl)              ; A = floor(256 / dy) (1..128)
        ; Inlined O(1) 512-entry Quarter-Square Multiply: HL = u8(A) * u8(E) (saves call/ret!)
        ld c, a
        add a, e
        ld l, a
        ld a, b3p_qsq_lo >> 8
        adc a, 0
        ld h, a
        ld b, (hl)
        inc h
        inc h
        ld h, (hl)
        ld l, b
        ld a, c
        sub e
        jr nc, b3p_sef_mdp
        neg
b3p_sef_mdp:
        ex de, hl
        ld l, a
        ld h, b3p_qsq_lo >> 8
        ld c, (hl)
        inc h
        inc h
        ld b, (hl)
        ex de, hl
        or a
        sbc hl, bc
    pop bc                      ; B = sign, C = dy!
    ld a, b
    or a
    jr z, b3p_sef_pos
    xor a
    sub l
    ld l, a
    sbc a, a
    sub h
    ld h, a
b3p_sef_pos:
    ex de, hl                   ; DE = signed 8.8 dx_step!
    pop hl                      ; H = x_top!
    ld l, #80                   ; HL = (x_top, 0.5)
    ld b, c                     ; B = dy scanlines (y_top .. y_bot - 1)

    ; --- TIGHT SINGLE-SIDE REGISTER-ONLY EDGE LOOP (~54 MSX1 T / SCANLINE!) ---
b3p_ew_lp:
    ld a, h                     ;  4 (5)
    exx                         ;  4 (5)
    ld (hl), a                  ;  7 (8)  direct write (ZERO cp / inc h / dec h!)
    inc l                       ;  4 (5)
    exx                         ;  4 (5)
    add hl, de                  ; 11 (12)
    djnz b3p_ew_lp              ; 13 (14)

    ; Plot exact final endpoint x_bot at y_bot!
    pop hl                      ; H = x_bot!
    ld a, h
    exx
        ld (hl), a
    exx
    ret


;-----------------------------------------------
; Compact Tables & 3D Choreography Data
;-----------------------------------------------

b3p_lmask:
    db #ff, #7f, #3f, #1f, #0f, #07, #03, #01

b3p_rmask:
    db #80, #c0, #e0, #f0, #f8, #fc, #fe, #ff

; Per-letter 3-axis Euler angular velocities (vrx, vry, vrz) tuned for locked 15 FPS!
b3p_ang_vels:
    db  4,  8,  3               ; B
    db  6, -7,  4               ; R
    db -4,  9, -3               ; A
    db  8,  7,  5               ; I
    db -5, -8,  4               ; N

IFNDEF DEMO_INTEGRATED
; Initial 5 x 18 B 3D Letter Structs — Fly-OUT (aligned with tile-aligned brain3d3-logo.png!):
;   +0:state=0, +1:timer=0, cx(8.8), cy(8.8), t(8.8, init=#2B80 -> invz~128), vx, vy, vt, rx,ry,rz, idx
b3p_init_letters:
    ; B: Cx=-60 (x=56..79), upper-left lane
    db 0, 0
    dw #c400, #0000, #2b80, #ffc0, #fea0, #ff40
    db 0, 0, 0, 0
    ; R: Cx=-28 (x=88..111), lower-left lane
    db 0, 0
    dw #e400, #0000, #2b80, #ff98, #0158, #ff40
    db 0, 0, 0, 1
    ; A: Cx=+4 (x=120..143), upper-center/right lane
    db 0, 0
    dw #0400, #0000, #2b80, #0050, #fe90, #ff38
    db 0, 0, 0, 2
    ; I: Cx=+28 (x=152..159), lower-right lane (never crosses center 'A'!)
    db 0, 0
    dw #1c00, #0000, #2b80, #0068, #0160, #ff48
    db 0, 0, 0, 3
    ; N: Cx=+52 (x=168..191), upper-right lane
    db 0, 0
    dw #3400, #0000, #2b80, #0030, #fea8, #ff40
    db 0, 0, 0, 4
ENDIF

; Initial 5 x 18 B 3D Letter Structs — Fly-IN (Scene 1: exact 32-step zero-overlap fan-in to (cx_rest,0,#2B80,0,0,0)!):
;   +0:state=3 (waiting off-screen), +1:timer=0, cx_start, cy_start, t_start=#AB80, vx, vy, vt=-#0400, rx0,ry0,rz0, idx
;   Minimum pairwise clearance across all 133 frames = +19.3 px (zero letter-on-letter overlap!)
b3p_init_letters_in:
    ; B: (-108, -72) -> (-60, 0) [screen (20,24) -> (68,96), far upper-left lane]
    db 3, 0
    dw #9400, #b800, #ab80, #0180, #0240, #fc00
    db #80, #00, #a0, 0
    ; R: (-84, +72) -> (-28, 0) [screen (44,168) -> (100,96), far lower-left lane]
    db 3, 0
    dw #ac00, #4800, #ab80, #01c0, #fdc0, #fc00
    db #40, #e0, #80, 1
    ; A: (-4, -76) -> (+4, 0) [screen (124,20) -> (132,96), top-center lane]
    db 3, 0
    dw #fc00, #b400, #ab80, #0040, #0260, #fc00
    db #80, #e0, #60, 2
    ; I: (+84, +72) -> (+28, 0) [screen (212,168) -> (156,96), far lower-right lane]
    db 3, 0
    dw #5400, #4800, #ab80, #fe40, #fdc0, #fc00
    db #00, #20, #60, 3
    ; N: (+108, -72) -> (+52, 0) [screen (236,24) -> (180,96), far upper-right lane]
    db 3, 0
    dw #6c00, #b800, #ab80, #fe40, #0240, #fc00
    db #a0, #00, #80, 4

; Initial 5 x 18 B 3D Letter Structs — Keep-A Fly-OUT (Scene 3: 48-step 4-corner zero-overlap fan-out!):
;   Each side letter moves strictly AWAY from 'A' and every other letter toward its own outer corner!
b3p_init_letters_out_a:
    ; B: (-60, 0) -> (-114, -78) [screen (68,96) -> (14,18), far upper-left corner]
    db 0, 0
    dw #c400, #0000, #2b80, #fee0, #fe60, #0400
    db 0, 0, 0, 0
    ; R: (-28, 0) -> (-106, +78) [screen (100,96) -> (22,174), far lower-left corner]
    db 0, 0
    dw #e400, #0000, #2b80, #fe60, #01a0, #0400
    db 0, 0, 0, 1
    ; A: (+4, 0) [stays static dead-center, never launched!]
    db 0, 0
    dw #0400, #0000, #2b80, #0000, #0000, #0000
    db 0, 0, 0, 2
    ; I: (+28, 0) -> (+106, +78) [screen (156,96) -> (234,174), far lower-right corner]
    db 0, 0
    dw #1c00, #0000, #2b80, #01a0, #01a0, #0400
    db 0, 0, 0, 3
    ; N: (+52, 0) -> (+112, -78) [screen (180,96) -> (240,18), far upper-right corner]
    db 0, 0
    dw #3400, #0000, #2b80, #0140, #fe60, #0400
    db 0, 0, 0, 4


;-----------------------------------------------
; Impact THUD PSG SFX & 60 Hz Landing Dust Puff Sprites (<= 4 sprites, max_spl <= 4!)
;-----------------------------------------------

; Trigger 16-frame seismic AY-3-8910 PSG monolith THUD (interrupt-safe):
b3p_trigger_thud:
    ld a, 1
    ld (b3p_thud_timer), a
    ret

; Spawn 2 outward-billowing 16x16 dust puffs at the bottom corners of landed letter A (0..4):
b3p_spawn_dust:
    ld l, a
    ld h, 0
    ld de, b3p_dust_cx_tab
    add hl, de
    ld c, (hl)                      ; C = letter center X (68, 100, 132, 156, 180)
    di
        ld a, (b3p_dust_next)
        ld e, a
        xor 2                       ; alternate ring slots (0,1) <-> (2,3) -> strictly <= 4 sprites!
        ld (b3p_dust_next), a
        ld a, e
        add a, a
        add a, a                    ; offset 0 or 8 in b3p_dust_slots
        ld l, a
        ld h, 0
        ld de, b3p_dust_slots
        add hl, de
        ; Left dust puff (bursts left from letter base):
        ld (hl), B3P_DUST_FRAMES
        inc hl
        ld a, c
        sub 16
        ld (hl), a                  ; x_left
        inc hl
        ld (hl), 100                ; y near bottom of letter (y=111)
        inc hl
        ld (hl), #ff                ; vx = -1
        inc hl
        ; Right dust puff (bursts right from letter base):
        ld (hl), B3P_DUST_FRAMES
        inc hl
        ld a, c
        ld (hl), a                  ; x_right
        inc hl
        ld (hl), 100
        inc hl
        ld (hl), 1                  ; vx = +1
    ei
    ret

; 60 Hz VBlank Tick Hook (install via demo_set_tick_hook in main.asm!):
;   1) Steps 16-frame seismic AY-3-8910 PSG thud SFX (ports #A0/#A1 ONLY!)
;   2) Updates 4 dust puff sprites in RAM (b3p_dust_sat) — ZERO VDP port writes so active-display
;      b3p_upload_dirty_tiles can NEVER have its VRAM pointer corrupted mid-upload!
;      (b3p_vblank_swap blasts b3p_dust_sat to #1B80 atomically when demo_frame_ready=1!)
b3p_tick_60hz:
    ; --- 1. Step AY-3-8910 PSG Impact THUD ---
    ld a, (b3p_thud_timer)
    or a
    jp z, b3p_tk_dust
    cp B3P_THUD_FRAMES + 1
    jr nc, b3p_tk_thud_off

    dec a                           ; idx = 0..15
    ld e, a
    ld d, 0
    ; Next frame:
    add a, 2
    ld (b3p_thud_timer), a

    ; Look up Ch A 12-bit period (b3p_thud_per_a[idx*2]) -> HL, also compute Ch C = HL + HL/2 -> DE:
    ld hl, b3p_thud_per_a
    add hl, de
    add hl, de
    ld c, (hl)
    inc hl
    ld b, (hl)                      ; BC = Ch A period
    ld a, 0
    out (PSG_REGS), a
    ld a, c
    out (PSG_DATA), a
    ld a, 1
    out (PSG_REGS), a
    ld a, b
    out (PSG_DATA), a

    ; Ch C = BC + (BC >> 1) (deep sub-harmonic resonance!):
    ld h, b
    ld l, c
    srl b
    rr c
    add hl, bc
    ld a, 4
    out (PSG_REGS), a
    ld a, l
    out (PSG_DATA), a
    ld a, 5
    out (PSG_REGS), a
    ld a, h
    out (PSG_DATA), a

    ; R6 noise period, R7 mixer (#AA), R8/R9/R10 volumes:
    ld hl, b3p_thud_np
    add hl, de
    ld a, 6
    out (PSG_REGS), a
    ld a, (hl)
    out (PSG_DATA), a

    ld a, 7
    out (PSG_REGS), a
    ld a, B3P_PSG_MIX_THUD
    out (PSG_DATA), a

    ld hl, b3p_thud_va
    add hl, de
    ld a, 8
    out (PSG_REGS), a
    ld a, (hl)
    out (PSG_DATA), a

    ld hl, b3p_thud_vb
    add hl, de
    ld a, 9
    out (PSG_REGS), a
    ld a, (hl)
    out (PSG_DATA), a

    ld hl, b3p_thud_vc
    add hl, de
    ld a, 10
    out (PSG_REGS), a
    ld a, (hl)
    out (PSG_DATA), a
    jr b3p_tk_dust

b3p_tk_thud_off:
    xor a
    ld (b3p_thud_timer), a
    ld a, 8
    out (PSG_REGS), a
    xor a
    out (PSG_DATA), a
    ld a, 9
    out (PSG_REGS), a
    xor a
    out (PSG_DATA), a
    ld a, 10
    out (PSG_REGS), a
    xor a
    out (PSG_DATA), a
    ld a, 7
    out (PSG_REGS), a
    ld a, B3P_PSG_MIX_OFF
    out (PSG_DATA), a

    ; --- 2. Step 4 Dust Puff Sprites & Upload 20 B SAT (#1B80) ---
b3p_tk_dust:
    ld hl, b3p_dust_tick
    inc (hl)
    ld c, (hl)                      ; C = tick counter
    ld ix, b3p_dust_slots
    ld iy, b3p_dust_sat
    ld b, 4
b3p_tk_dlp:
    ld a, (ix+0)
    or a
    jr z, b3p_tk_dnext
    dec a
    ld (ix+0), a
    jr z, b3p_tk_dnext

    ; Move horizontally every 2 ticks, gently billow upward every 4 ticks:
    bit 0, c
    jr nz, b3p_tk_dnomv
    ld a, (ix+1)
    add a, (ix+3)
    ld (ix+1), a
    bit 1, c
    jr nz, b3p_tk_dnomv
    dec (ix+2)
b3p_tk_dnomv:
    ; Emit sprite into SAT (3 dissolving stages: t=17..12 -> pat 0 #F, 11..6 -> pat 4 #E, 5..1 -> pat 8 #4):
    ld a, (ix+2)
    ld (iy+0), a                    ; Y
    ld a, (ix+1)
    ld (iy+1), a                    ; X
    ld a, (ix+0)
    cp 12
    jr nc, b3p_tk_ds0
    cp 6
    jr nc, b3p_tk_ds1
    ld (iy+2), 8
    ld (iy+3), #04                  ; dissipating dark-blue/slate wisp
    jr b3p_tk_dadv
b3p_tk_ds0:
    ld (iy+2), 0
    ld (iy+3), #0f                  ; bright white impact burst
    jr b3p_tk_dadv
b3p_tk_ds1:
    ld (iy+2), 4
    ld (iy+3), #0e                  ; expanding gray dust cloud
b3p_tk_dadv:
    ld de, 4
    add iy, de
b3p_tk_dnext:
    ld de, 4
    add ix, de
    djnz b3p_tk_dlp
    ld (iy+0), #d0
    ret

b3p_dust_cx_tab:
    db 68, 100, 132, 156, 180

; Auditioned 16-frame seismic monolith impact THUD tables:
b3p_thud_per_a:
    dw 380, 540, 740, 960, 1180, 1400, 1600, 1780, 1940, 2080, 2200, 2300, 2400, 2480, 2550, 2620
b3p_thud_np:
    db 18, 22, 26, 29, 31, 31, 31, 31, 31, 31, 31, 31, 31, 31, 31, 31
b3p_thud_va:
    db 15, 15, 15, 14, 14, 13, 12, 11, 10,  9,  8,  6,  5,  4,  2,  1
b3p_thud_vb:
    db 15, 15, 13, 11,  9,  8,  6,  5,  3,  2,  1,  0,  0,  0,  0,  0
b3p_thud_vc:
    db 14, 14, 13, 11, 10,  9,  7,  6,  4,  3,  2,  1,  0,  0,  0,  0

; 3 dissolving 16x16 stippled impact dust cloud sprite patterns (96 B):
b3p_dust_pats:
    ; Pat 0 (id 0): Dense bright impact puff
    db #00,#00,#00,#00,#00,#00,#03,#07,#1f,#3f,#7f,#7e,#3c,#00,#00,#00
    db #00,#00,#00,#00,#00,#00,#c0,#e0,#f8,#fc,#fe,#7e,#3c,#00,#00,#00
    ; Pat 1 (id 4): Expanding dithered dust cloud
    db #00,#00,#00,#00,#02,#0d,#15,#2b,#55,#2a,#54,#28,#10,#00,#00,#00
    db #00,#00,#00,#00,#40,#b0,#a8,#d4,#aa,#54,#2a,#14,#08,#00,#00,#00
    ; Pat 2 (id 8): Sparse dissipating wisps
    db #00,#00,#00,#01,#00,#08,#02,#20,#04,#10,#02,#00,#00,#00,#00,#00
    db #00,#00,#00,#80,#00,#10,#40,#04,#20,#08,#40,#00,#00,#00,#00,#00
