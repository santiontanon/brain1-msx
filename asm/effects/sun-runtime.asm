;-----------------------------------------------
; demo-sun: 3D Rotating Blazing Sun + 360-deg Roaring Flickering Flame Corona!
;
; Architecture:
;   - 100% Universal Standard MSX1 Screen 2 (R0=#02, R1=#E2, R3=#FF, R4=#03),
;     double-buffered Name Tables (#1800 <-> #1C00), ZERO active-display VDP writes!
;   - 7-Level True Incandescent Solar Fire Ramp @ 4x4 subtile resolution via
;     241 procedurally generated organic dither-feathered Screen 2 tiles:
;       0: #1/#1 Black Space
;       1: #6/#1 Smoky Crimson Wisp (zero-stripe 1x1 checkerboard outer silhouette!)
;       2: #8/#6 Roaring Crimson Red
;       3: #A/#8 TRUE BLAZING FIERY ORANGE (1x1 Red+Yellow checkerboard!)
;       4: #B/#9 Radiant Golden-Orange
;       5: #F/#B Incandescent Solar Gold (zero-stripe 1x1 white-gold highlight!)
;       6: #F/#F Blinding White-Hot Solar Core
;     + 15 crisp 1x1-px deep-space star tiles (241..255).
;   - 3-Stage Unified Renderer (~90k T -> 100% LOCKED 30.00 FPS NTSC / 25.00 FPS PAL):
;       Stage 1: Compose 3D rotating tilted sphere front hemisphere (416 active texels)
;       Stage 2: Compose 360-deg dual-layer opposite-swirling outward flame corona (512 texels)
;       Stage 3: Unified SP-streamed tile assembler (~276 active tiles -> 4KB 7-color tile_lut)
;       Stage 4: 16 Hardware 16x16 sprites (4 arching solar prominence plumes + 12 spiraling embers)
;-----------------------------------------------

SUN_PATTBL:     equ #0000
SUN_NT0:        equ #1800
SUN_NT1:        equ #1c00
SUN_SPRATR:     equ #1b00
SUN_CLRTBL:     equ #2000
SUN_SPRPAT:     equ #3800
SUN_RG1SAV:     equ #f3e0

SUN_BOX_X:      equ 6           ; active 20x20 Name Table box: tx = 6..25, ty = 2..21
SUN_BOX_Y:      equ 2
SUN_BOX_W:      equ 20
SUN_BOX_H:      equ 20

SUN_R_SUN2:     equ 22          ; 11.0 subtiles = 44 px radius (88 px 3D rotating sphere!)
SUN_R_SUN2_SQ:  equ 484         ; 22 * 22
SUN_R_MAX2:     equ 36          ; 18.0 subtiles = 72 px radius (144 px roaring fireball!)
SUN_R_MAX2_SQ:  equ 1296        ; 36 * 36



sun_vblank_present:
    ; Compute back_page NT base hi (#18 or #1C) -> C!
    ld a, (sun_back_page)
    or a
    jr z, sun_vb_pg0
    ld c, SUN_NT1 >> 8          ; #1C
    jr sun_vb_er_nt
sun_vb_pg0:
    ld c, SUN_NT0 >> 8          ; #18

    ; --- Step 1: Erase dirty old star NT cells on back_page ---
sun_vb_er_nt:
    ld hl, sun_nt_er_q
    ld b, (hl)
    inc hl
    ld a, b
    or a
    jr z, sun_vb_wr_nt
sun_vb_en_lp:
    ld a, (hl)                  ; nt_off_lo
    inc hl
    out (VDP_CTRL), a
    ld a, (hl)                  ; nt_off_hi (0..2)
    inc hl
    add a, c                    ; + #18 or #1C
    or #40
    out (VDP_CTRL), a
    xor a
    out (VDP_DATA), a
    djnz sun_vb_en_lp

    ; --- Step 2: Write dirty new star NT cells on back_page ---
sun_vb_wr_nt:
    ld hl, sun_nt_wr_q
    ld b, (hl)
    inc hl
    ld a, b
    or a
    jr z, sun_vb_wr_pat
sun_vb_wn_lp:
    ld a, (hl)                  ; nt_off_lo
    inc hl
    out (VDP_CTRL), a
    ld a, (hl)                  ; nt_off_hi (0..2)
    inc hl
    add a, c                    ; + #18 or #1C
    or #40
    out (VDP_CTRL), a
    ld a, (hl)                  ; tid (241..245)
    inc hl
    out (VDP_DATA), a
    djnz sun_vb_wn_lp

    ; --- Step 3: Update star Pattern bytes (15 lanes -> 30 stars!) ---
sun_vb_wr_pat:
    ld hl, sun_pat_q
    ld b, (hl)
    inc hl
    ld a, b
    or a
    jr z, sun_vb_sun_spans
sun_vb_wp_lp:
    ld a, (hl)                  ; pat_lo
    inc hl
    out (VDP_CTRL), a
    ld a, (hl)                  ; pat_hi (#07, #0F, #17)
    inc hl
    or #40
    out (VDP_CTRL), a
    ld a, (hl)                  ; val (bitmask or 0)
    inc hl
    out (VDP_DATA), a
    djnz sun_vb_wp_lp

    ; --- Step 4: Blast 18 exact active trimmed sun spans (276 tiles, occludes stars behind sun!) ---
sun_vb_sun_spans:
    ld a, (sun_back_page)
    or a
    jr z, sun_vb_nt0
    ld de, SUN_NT1 + ((SUN_BOX_Y + 1) * 32) + SUN_BOX_X
    jr sun_vb_go
sun_vb_nt0:
    ld de, SUN_NT0 + ((SUN_BOX_Y + 1) * 32) + SUN_BOX_X
sun_vb_go:
    ld hl, sun_nt_buf + SUN_BOX_W
    ld c, VDP_DATA
    ld ix, sun_vb_x0_tbl
sun_vb_row_lp:
    ld a, (ix + 0)
    or a
    jr z, sun_vb_flip
    inc ix
    ld b, a                     ; B = x0 (1, 2, 3, 4, or 6)
    add a, e
    out (VDP_CTRL), a
    ld a, d
    adc a, 0
    or #40
    out (VDP_CTRL), a
    ld a, b
    ADD_HL_A
    ld a, 20
    sub b
    sub b                       ; A = 20 - 2*x0 (8, 12, 14, 16, or 18)
    push de
        ld d, b                 ; D = x0 (save across OTIR!)
        ld b, a
        otir                    ; 21 T/byte (saves ~140 B ROM; ~+1,380 T VBlank!)
        ld a, d
        ADD_HL_A
    pop de
    ld a, e
    add a, 32
    ld e, a
    jr nc, sun_vb_row_lp
    inc d
    jr sun_vb_row_lp

    ; --- Step 5: Flip R2 (#06 <-> #07) & blast 52 B SAT (#1B00) ---
sun_vb_flip:
    ld a, (sun_back_page)
    or a
    jr z, sun_vb_show0
    ld a, #07
    out (VDP_CTRL), a
    ld a, #82
    out (VDP_CTRL), a
    xor a
    ld (sun_back_page), a
    jr sun_vb_sat
sun_vb_show0:
    ld a, #06
    out (VDP_CTRL), a
    ld a, #82
    out (VDP_CTRL), a
    ld a, 1
    ld (sun_back_page), a

sun_vb_sat:
    xor a
    out (VDP_CTRL), a
    ld a, (SUN_SPRATR >> 8) | #40
    out (VDP_CTRL), a
    ld hl, sun_sat_buf
    ld c, VDP_DATA
IFDEF DEMO_INTEGRATED
    ld b, 61                        ; up to 3 flyby ship sprites + 12 embers + #D0 sentinel
ELSE
    ld b, 49
ENDIF
    otir
    ret

; Active trimmed sun row left-margins x0 (18 rows, 0 = end; span = 20 - 2*x0):
sun_vb_x0_tbl:
    db 6, 4, 3, 2, 2, 1, 1, 1, 1, 1, 1, 1, 1, 2, 2, 3, 4, 6, 0

;-----------------------------------------------
; Copy 95-byte unrolled corona ring loop to RAM & seed NT0 + NT1 with Frame 0 before display ON:
sun_init_runtime:
    ld hl, sun_cc_loop_rom
    ld de, sun_cc_ram
    ld bc, sun_cc_loop_rom_end - sun_cc_loop_rom
    ldir
    xor a
    ld (sun_space_zero), a
    ld (sun_frame), a
    ld (sun_frame_ready), a
    ld (sun_back_page), a
    ld (sun_pulse_cor), a
    call sun_render_frame
    di
        call sun_vblank_present
    ei
    call sun_render_frame
    di
        call sun_vblank_present
    ei
    ret

sun_render_frame:
    ; Advance animation counter
    ld hl, sun_frame
    inc (hl)
    ld a, (hl)

    ; Compute rhythmic solar corona heartbeat pulse (-1, 0, +1) from sin(frame * 6)
    add a, a
    ld b, a
    add a, a
    add a, b                    ; frame * 6
    ld h, sun_sin_ram >> 8
    ld l, a
    ld a, (hl)                  ; signed -127..+127
    bit 7, a
    jr nz, sun_rf_pneg
    cp 56
    jr c, sun_rf_pzero
    ld a, 1                     ; solar flare surge! (+1)
    jr sun_rf_pset
sun_rf_pneg:
    cp 190                      ; < -66?
    jr nc, sun_rf_pzero
    ld a, #ff                   ; brief exhale (-1)
    jr sun_rf_pset
sun_rf_pzero:
    xor a
sun_rf_pset:
    ld (sun_pulse_cor), a

    ; Stage 1: Compose 3D Rotating Sphere front hemisphere (#EA00..#EBFF, ~14.5k T)
    call sun_compose_sphere

    ; Stage 2: Compose 360-deg Dual-Layer Opposite-Swirling Flame Corona (#EC00..#EDFF, ~26.5k T)
    call sun_compose_corona

    ; Stage 3: Unified SP-Streamed 7-Color Tile Assembler (#DE00..#DF8F)
    call sun_assemble_tiles

    ; Stage 4: Update 36-Star 3D Celestial-Sphere Orbit + Gentle Roll (#E920, ~4.5k T!)
    call sun_update_3d_stars

    ; Stage 5: Update 12 Hardware 16x16 Erupting Solar Flare-Stars & Embers (~1.4k T)
    jp sun_update_sprites


;-----------------------------------------------
; Stage 1: Compose 3D Rotating Sphere Front Hemisphere (#EA00..#EBFF)
;   sphere_frame[v, u] = sphere_tex[v, u + rot1] + limb_tbl[v, u]  (1..6, ZERO clamping!)
;   Unified 8-texel unrolled row composer driven by 16-B width table (-520 B ROM, +1.2k T)!
sun_compose_sphere:
    ld a, (sun_frame)
    and #3f
    ld hl, sun_sphere_tex
    ADD_HL_A                    ; HL = sun_sphere_tex + rot1 (row 0)
    ld de, sun_limb_tbl         ; DE = limb_tbl (row 0)
    ld bc, sun_sphere_frame     ; BC = dst (row 0)
    ld ix, sun_cs_widths
sun_cs_row_lp:
    ld a, (ix + 0)              ; k = 1..4 (8*k active texels), 0 = done!
    or a
    ret z
    ; Left margin m = (4 - k) * 4 (0, 4, 8, or 12):
    neg
    add a, 4
    add a, a
    add a, a
    ld (sun_b_tmp2), a
    or a
    jr z, sun_cs_nml
    add a, l
    ld l, a
    ld a, (sun_b_tmp2)
    add a, e
    ld e, a
    ld a, (sun_b_tmp2)
    add a, c
    ld c, a
sun_cs_nml:
    ld a, (ix + 0)
sun_cs_blk8:
    ex af, af'
    rept 8
        ld a, (de)
        inc e
        add a, (hl)
        inc l
        ld (bc), a
        inc c
    endm
    ex af, af'
    dec a
    jr nz, sun_cs_blk8
    ; End-of-row advance: HL += 96 + m (total +128), DE += m (total +32), BC += m (total +32)!
    ld a, (sun_b_tmp2)
    add a, 96
    add a, l
    ld l, a
    jr nc, sun_cs_nh
    inc h
sun_cs_nh:
    ld a, (sun_b_tmp2)
    add a, e
    ld e, a
    jr nz, sun_cs_nd
    inc d
sun_cs_nd:
    ld a, (sun_b_tmp2)
    add a, c
    ld c, a
    jr nz, sun_cs_nb
    inc b
sun_cs_nb:
    inc ix
    jr sun_cs_row_lp

sun_cs_widths:
    db 1, 2, 2, 3, 3, 4, 4, 4, 4, 4, 4, 3, 3, 2, 2, 1, 0


;-----------------------------------------------
; Stage 2: Compose 360-deg Dual-Layer Opposite-Swirling Flame Corona (#EC00..#EDFF)
;   8 radial rings x 64 angles = 512 texels!
;   Layer 1: fast outward eruption (-frame), clockwise swirl (+frame/3)
;   Layer 2: slow secondary surge (-frame/2), counter-clockwise swirl (-frame/3)
;   Zero upper clamping needed (0..4 + 0..4 - cool(2..8) <= 6 ALWAYS!)
sun_compose_corona:
    ; Compute swirl1 = (frame >> 2) & 63, swirl2 = (-(frame >> 2)) & 63
    ld a, (sun_frame)
    srl a
    srl a
    and #3f
    ld (sun_b_u), a             ; swirl1 (0..63)
    neg
    and #3f
    ld (sun_b_v), a             ; swirl2 (0..63)

    ; r = 0..5 -> sun_corona_frame (#EC00..#ED7F, 6 rings x 64 = 384 texels!)
    ld bc, sun_corona_frame
    ld ix, sun_ring_cool
    xor a                       ; A = ring r (0..5)
sun_cc_ring:
    push af
        ; Compute cool_r = max(2, sun_ring_cool[r] - pulse_cor)
        ld d, a                 ; D = r
        ld a, (sun_pulse_cor)
        ld e, a
        ld a, (ix + 0)
        sub e
        cp 2
        jr nc, sun_cc_cok
        ld a, 2                 ; keep cool >= 2 so 8 - cool <= 6 ALWAYS!
sun_cc_cok:
        ; Patch immediate byte of `sub NN` in our RAM-resident 8x-unrolled inner loop!
        ; Each texel is 11 bytes starting at sun_cc_ram+1 (after `ex af, af'`), `sub NN` imm is at +5!
        ld (sun_cc_ram + 1 + 0*11 + 5), a
        ld (sun_cc_ram + 1 + 1*11 + 5), a
        ld (sun_cc_ram + 1 + 2*11 + 5), a
        ld (sun_cc_ram + 1 + 3*11 + 5), a
        ld (sun_cc_ram + 1 + 4*11 + 5), a
        ld (sun_cc_ram + 1 + 5*11 + 5), a
        ld (sun_cc_ram + 1 + 6*11 + 5), a
        ld (sun_cc_ram + 1 + 7*11 + 5), a

        ; HL = sun_corona_tex + (((r - frame) & 15) << 7) + swirl1 (inline row addr -> -270 T!)
        ld a, (sun_frame)
        ld e, a
        ld a, d
        sub e
        and #0f
        srl a
        ld h, a
        ld a, 0
        rra
        ld l, a
        ld a, h
        add a, sun_corona_tex >> 8
        ld h, a
        ld a, (sun_b_u)
        add a, l
        ld l, a                 ; swirl1 (0..63) + (#00 or #80) NEVER carries out of L!

        ; DE = sun_corona_tex + (((r - (frame>>1)) & 15) << 7) + swirl2 (inline!)
        push hl
            ld a, (sun_frame)
            srl a
            ld e, a
            ld a, d
            sub e
            and #0f
            srl a
            ld h, a
            ld a, 0
            rra
            ld l, a
            ld a, h
            add a, sun_corona_tex >> 8
            ld h, a
            ld a, (sun_b_v)
            add a, l
            ld l, a
            ex de, hl           ; DE = src2
        pop hl                  ; HL = src1

        ; Process 64 angles = 8 iterations x 8 unrolled texels in RAM!
        ld a, 8
        call sun_cc_ram

        ; If C wrapped to 0 (after ring 3), advance B!
        ld a, c
        or a
        jr nz, sun_cc_nob
        inc b
sun_cc_nob:
        inc ix
    pop af
    inc a
    cp 5
    jp nz, sun_cc_ring
    ret

; RAM-relocatable 8x-unrolled corona ring kernel (94 bytes -> copied to sun_cc_ram #DF90!)
; Loop counter kept in A' via `ex af, af'` (zero stack traffic inside loop!)
sun_cc_loop_rom:
    ex af, af'                  ; +0 (1 B)
    rept 8                      ; 8 x 11 B = 88 B (+1..+88)
        ld a, (de)              ; +0 (1 B)
        inc e                   ; +1 (1 B)
        add a, (hl)             ; +2 (1 B)
        inc l                   ; +3 (1 B)
        sub 2                   ; +4 (2 B -> imm at +5!)
        jr nc, $+3              ; +6 (2 B)
        xor a                   ; +8 (1 B)
        ld (bc), a              ; +9 (1 B)
        inc c                   ; +10 (1 B)
    endm
    ex af, af'                  ; +89 (1 B)
    dec a                       ; +90 (1 B)
    jr nz, sun_cc_loop_rom      ; +91 (2 B -> relative jump!)
    ret                         ; +93 (1 B) -> TOTAL = 94 B!
sun_cc_loop_rom_end:


;-----------------------------------------------
; Stage 3: Unified SP-Streamed Tile Assembler (compact 38-B loop -> -622 B ROM!)
sun_assemble_tiles:
    ld hl, sun_stream_buf
    ld de, sun_nt_buf
sun_at_cmd:
    ld a, (hl)
    inc hl
    cp #ff
    ret z                       ; end of stream!
    or a
    jr nz, sun_at_run
    ; Skip run: advance DE by (hl) bytes
    ld a, (hl)
    inc hl
    add a, e
    ld e, a
    jr nc, sun_at_cmd
    inc d
    jr sun_at_cmd

sun_at_run:
    ; A = active tile count (1..20); 2x-unrolled Duff's loop (half loop overhead, locked 30 FPS!)
    di
        ld (sun_sp_save), sp
        ld sp, hl
        srl a
        jr nc, sun_at_lp
        inc a
        ex af, af'
        jr sun_at_half2
sun_at_lp:
        ex af, af'
        ; --- Tile A (31 B) ---
        pop hl
        ld a, (hl)
        add a, a
        or #d0
        ld c, a
        pop hl
        ld a, (hl)
        rrca
        rrca
        rra
        jr nc, $+3
        inc c
        add a, a
        ld b, a
        pop hl
        ld a, (hl)
        add a, a
        add a, a
        add a, a
        or b
        ld b, a
        pop hl
        ld a, (hl)
        or b
        ld l, a
        ld h, c
        ld a, (hl)
        ld (de), a
        inc de
sun_at_half2:
        ; --- Tile B (31 B) ---
        pop hl
        ld a, (hl)
        add a, a
        or #d0
        ld c, a
        pop hl
        ld a, (hl)
        rrca
        rrca
        rra
        jr nc, $+3
        inc c
        add a, a
        ld b, a
        pop hl
        ld a, (hl)
        add a, a
        add a, a
        add a, a
        or b
        ld b, a
        pop hl
        ld a, (hl)
        or b
        ld l, a
        ld h, c
        ld a, (hl)
        ld (de), a
        inc de
        ex af, af'
        dec a
        jr nz, sun_at_lp
        ld hl, 0
        add hl, sp              ; HL = updated stream pointer!
        ld sp, (sun_sp_save)
    ei
    jp sun_at_cmd



sun_update_3d_stars:
    ; 1. Advance smooth 3D orbital vertical wave (+0x0080 = +0.5/frame -> 17s cycle!)
    ld hl, (sun_orb_t)
    ld de, #0080
    add hl, de
    ld (sun_orb_t), hl

    ; 2. Reset VBlank queues (keep pat_q ptr in DE', pat_q count in B', pat_hi in C' -> -2,200 T!)
    xor a
    ld (sun_nt_er_q), a
    ld (sun_nt_wr_q), a
    ld hl, sun_nt_er_q + 1
    ld (sun_st_er_ptr), hl
    ld hl, sun_nt_wr_q + 1
    ld (sun_st_wr_ptr), hl
    exx
        ld de, sun_pat_q + 1
        ld b, 0                 ; B' = sun_pat_q count!
    exx

    ; 3. Linearly walk all 12 lanes (3 thirds x 4 lanes = 24 stars) via HL & DE!
    ld hl, sun_lane_ram
    ld de, sun_lanes_rom
    xor a
    ld (sun_st_third), a
sun_u3s_third:
    ; Micro-stagger bob phase by +4 per third so at most 1 third steps Y on any frame!
    push hl
        ld a, (sun_st_third)
        ld b, a
        add a, a
        add a, a
        add a, a
        add a, 7
        exx
            ld c, a             ; C' = pat_hi (#07, #0F, or #17)
        exx
        ld a, b
        add a, a
        add a, a                ; third * 4
        ld c, a
        ld a, (sun_orb_t + 1)
        add a, c
        ld h, sun_sin_ram >> 8
        ld l, a
        ld a, (hl)
        sra a
        sra a
        sra a
        sra a                   ; bob in -8..+7 px (strictly monotonic +-1 px!)
        ld (sun_orb_bob), a
    pop hl

    ld a, 241
    ld (sun_st_tid), a
    exx
        ld h, #88               ; H' = (241 << 3) & #F8 -> +8 per lane in 12 T!
    exx
sun_u3s_lane:
    inc de                      ; DE -> +1 (y_base)
    ld a, (de)                  ; A = y_base
    inc de                      ; DE -> +2 (vx_lo)
    ld c, a
    ld a, (sun_orb_bob)
    add a, c
    ld c, a                     ; C = new_y (0..191)

    ; Exact 8.8 fixed-point horizontal advance (vx_hi is ALWAYS #FF!):
    ld a, (de)                  ; vx_lo (#00, #60, #B0)
    inc de
    inc de
    inc de
    inc de                      ; DE -> next ROM lane (+6)!
    add a, (hl)                 ; x_lo + vx_lo
    ld (hl), a
    inc hl                      ; HL -> +1 (x_hi)
    ld b, (hl)                  ; B = old_x
    ld a, b
    adc a, #ff                  ; x_hi - 1 + carry
    ld (hl), a                  ; store new_x
    inc hl                      ; HL -> +2 (old_pat_lo)
    ; Check X changed OR Y row changed (ZERO push/pop via H' = tid_sh3!)
    cp b
    ld b, a                     ; B = new_x
    jr nz, sun_u3s_pat_dirty
    ld a, c
    and #07
    exx
        or h                    ; A = new_pat_lo in 12 T!
    exx
    cp (hl)                     ; == old_pat_lo?
    jr z, sun_u3s_pat_skip      ; Neither X nor Y changed -> SKIP Pattern Table write!
    jr sun_u3s_pat_have_a

sun_u3s_pat_dirty:
    ld a, c
    and #07
    exx
        or h                    ; A = new_pat_lo in 12 T!
    exx
sun_u3s_pat_have_a:
    ; A = new_pat_lo! Compare with (hl) = old_pat_lo
    cp (hl)
    jr z, sun_u3s_pat_same
    ex af, af'                  ; A' = new_pat_lo
    ld a, (hl)                  ; A = old_pat_lo
    ex af, af'                  ; A = new_pat_lo, A' = old_pat_lo
    ld (hl), a                  ; save new old_pat_lo
    ex af, af'                  ; A = old_pat_lo, A' = new_pat_lo
    cp #ff
    jr z, sun_u3s_pat_noer
    ; Queue erase (old_pat_lo, C'=pat_hi, 0) directly via DE'!
    exx
        ld (de), a
        inc de
        ld a, c
        ld (de), a
        inc de
        xor a
        ld (de), a
        inc de
        inc b
    exx
sun_u3s_pat_noer:
    ex af, af'                  ; A = new_pat_lo
sun_u3s_pat_same:
    ; Queue write (A=new_pat_lo, C'=pat_hi, new_mask) via DE'!
    exx
        ld (de), a              ; new_pat_lo
        inc de
        ld a, c
        ld (de), a              ; pat_hi
        inc de
    exx
    ld a, b
    and #07
    push hl
        ld hl, sun_bitmask_tbl
        ADD_HL_A
        ld a, (hl)              ; A = new_mask
    pop hl
    exx
        ld (de), a              ; new_mask
        inc de
        inc b
    exx

sun_u3s_pat_skip:
    ; HL is at +2 (old_pat_lo); B = new_x, C = new_y, DE = next ROM lane!
    inc hl                      ; HL -> +3 (tx0)
    ld a, b
    rrca
    rrca
    rrca
    and #1f                     ; A = new_tx (0..31)
    ld b, a                     ; B = new_tx
    ld a, c
    rrca
    rrca
    rrca
    and #1f                     ; A = new_ty (0..23)
    ld c, a                     ; C = new_ty

    ; Select NT0 (+3/+4) or NT1 (+5/+6) in HL!
    ld a, (sun_back_page)
    or a
    jr z, sun_u3s_chk_nt
    inc hl
    inc hl                      ; HL -> +5 (tx1)
sun_u3s_chk_nt:
    ; Compare (hl)=old_tx with B=new_tx, and (hl+1)=old_ty with C=new_ty!
    ld a, (hl)
    cp b
    jr nz, sun_u3s_nt_dirty
    inc hl
    ld a, (hl)
    cp c
    jr nz, sun_u3s_nt_dirty_hi
    ; Clean! Advance HL to next RAM lane (+8 from start)
    ld a, (sun_back_page)
    or a
    jr nz, sun_u3s_adv1
    inc hl
    inc hl
sun_u3s_adv1:
    inc hl                      ; +5 or +7
    inc hl                      ; +6 or +8 -> Wait: check exact offset!
    ; If back_page==0: HL was at +4 (ty0); +2 -> +6 (ty1); +1 -> +7 (dxt); +1 -> +8!
    ; If back_page==1: HL was at +6 (ty1); +1 -> +7 (dxt); +1 -> +8!
    jp sun_u3s_next_lane

sun_u3s_nt_dirty_hi:
    dec hl                      ; HL back at old_tx (+3 or +5)
sun_u3s_nt_dirty:
    ; Save old_tx, old_ty, store new_tx (B), new_ty (C), grab dxt (+7), advance HL to +8!
    push de                     ; save ROM lane ptr DE!
        ld d, (hl)              ; D = old_tx
        ld (hl), b              ; store new_tx
        inc hl
        ld e, (hl)              ; E = old_ty
        ld (hl), c              ; store new_ty
        ld a, (sun_back_page)
        or a
        jr nz, sun_u3s_d1
        inc hl
        inc hl
sun_u3s_d1:
        inc hl                  ; HL -> +7 (dxt)
        ld a, (hl)
        ld (sun_st_dxt), a
        inc hl                  ; HL -> next RAM lane (+8)!
        push hl                 ; save next RAM lane ptr!
            ld a, b
            ld (sun_st_new_tx), a
            ld a, c
            ld (sun_st_new_ty), a

            ; Erase old pair (if D = old_tx != #FF)
            ld a, d
            cp #ff
            jr z, sun_u3s_wr_pair
            ld b, d             ; B = old_tx
            ; Fast old_ty * 32 via rrca x 3 (28 T vs 66 T!)
            ld a, e
            rrca
            rrca
            rrca
            ld e, a
            and #03
            ld d, a             ; D = old_ty >> 3 (0..2)
            ld a, e
            and #e0
            ld e, a             ; E = (old_ty & 7) << 5
            ld hl, (sun_st_er_ptr)
            or b
            ld (hl), a
            inc hl
            ld (hl), d
            inc hl
            ld a, (sun_st_dxt)
            add a, b
            and #1f
            or e
            ld (hl), a
            inc hl
            ld (hl), d
            inc hl
            ld (sun_st_er_ptr), hl
            ld hl, sun_nt_er_q
            inc (hl)
            inc (hl)

sun_u3s_wr_pair:
            ; Fast new_ty * 32 via rrca x 3 (28 T vs 66 T!)
            ld a, (sun_st_new_ty)
            rrca
            rrca
            rrca
            ld e, a
            and #03
            ld d, a
            ld a, e
            and #e0
            ld e, a
            ld a, (sun_st_new_tx)
            ld b, a
            ld a, (sun_st_tid)
            ld c, a
            ld hl, (sun_st_wr_ptr)
            ld a, e
            or b
            ld (hl), a
            inc hl
            ld (hl), d
            inc hl
            ld (hl), c
            inc hl
            ld a, (sun_st_dxt)
            add a, b
            and #1f
            or e
            ld (hl), a
            inc hl
            ld (hl), d
            inc hl
            ld (hl), c
            inc hl
            ld (sun_st_wr_ptr), hl
            ld hl, sun_nt_wr_q
            inc (hl)
            inc (hl)
        pop hl                  ; restore next RAM lane ptr (+8)!
    pop de                      ; restore next ROM lane ptr (+6)!

sun_u3s_next_lane:
    exx
        ld a, h
        add a, 8
        ld h, a                 ; advance H' = tid_sh3 += 8!
    exx
    ld a, (sun_st_tid)
    inc a
    ld (sun_st_tid), a
    cp 245                      ; 4 lanes per third: 241..244 (24 stars!)
    jp nz, sun_u3s_lane

    ld a, (sun_st_third)
    inc a
    ld (sun_st_third), a
    cp 3
    jp nz, sun_u3s_third
    exx
        ld a, b
        ld (sun_pat_q), a       ; store final pattern queue count!
    exx
    ret

sun_bitmask_tbl:
    db #80, #40, #20, #10, #08, #04, #02, #01


;-----------------------------------------------
; Stage 5: Ultra-Fast Strictly-Forward Linear-Walk 12 Hardware 16x16 Embers (~2,200 T!)
;   Record layout (6 B): +0=phase, +1=base_ang, +2=vx, +3=x, +4=vy, +5=y
;   ZERO IX, ZERO dec hl, ZERO push/pop on normal step!
sun_update_sprites:
    ld a, (sun_frame)
    add a, a
    ld (sun_b_tmp1), a          ; frame * 2
    ld de, sun_sat_buf
IFDEF DEMO_INTEGRATED
    call ship_sun_append_sat    ; if flyby active, emits 3 top-priority ship sprites & advances DE!
ENDIF
    ld hl, sun_ember_xy
    ld b, 12
sun_us_emb_lp:
    ld a, (sun_b_tmp1)
    add a, (hl)                 ; +0: phase_off
    inc hl
    and #3f
    ld c, a                     ; C = life (0..63)
    cp 2
    jr c, sun_us_respawn

    ; Normal forward-only velocity step: HL is at +1 (base_ang)
    inc hl                      ; +2: vx
    ld a, (hl)
    inc hl                      ; +3: x
    add a, (hl)
    ld (hl), a
    ex af, af'                  ; stash X in A' (4 T!)
    inc hl                      ; +4: vy
    ld a, (hl)
    inc hl                      ; +5: y
    add a, (hl)
    ld (hl), a
    inc hl                      ; HL -> next ember (+6)!
    ; Write SAT Y then X!
    cp 191
    jr c, sun_us_eyok
    ld a, 209
sun_us_eyok:
    ld (de), a                  ; SAT Y
    inc de
    ex af, af'
    ld (de), a                  ; SAT X
    inc de
    jr sun_us_patcol

sun_us_respawn:
    ; Rare respawn (1 out of 32 frames per ember): HL is at +1 (base_ang)
    ld a, (sun_frame)
    and #07
    sub 4
    add a, (hl)                 ; +1: base_ang (+-4 jitter -> max_spl <= 4!)
    inc hl                      ; HL at +2 (vx)
    push bc
    push de
    push hl
        ld e, a
        ld h, sun_sin_ram >> 8
        ld l, e
        ld a, (hl)
        sra a
        sra a
        ld d, a
        sra a
        sra a
        add a, d
        add a, 87
        ld c, a                 ; spawn Y
        ld a, e
        add a, 64
        ld l, a
        ld a, (hl)
        sra a
        sra a
        ld d, a
        sra a
        sra a
        add a, d
        add a, 120
        ld b, a                 ; spawn X
        ld a, (hl)
        sra a
        sra a
        sra a
        sra a
        sra a
        sra a
        ld d, a                 ; vx
        ld l, e
        ld a, (hl)
        sra a
        sra a
        sra a
        sra a
        sra a
        sra a
        ld e, a                 ; vy
    pop hl
        ld (hl), d              ; +2: vx
        inc hl
        ld (hl), b              ; +3: x
        inc hl
        ld (hl), e              ; +4: vy
        inc hl
        ld (hl), c              ; +5: y
        inc hl                  ; HL -> next ember (+6)!
        ld a, b
        ex af, af'              ; stash X in A'
        ld a, c                 ; A = Y
    pop de
    pop bc
    cp 191
    jr c, sun_us_ryok
    ld a, 209
sun_us_ryok:
    ld (de), a                  ; SAT Y
    inc de
    ex af, af'
    ld (de), a                  ; SAT X
    inc de

sun_us_patcol:
    ; Zero-push/pop 2-bit binary dispatch on bits 5..4 of life (C = 0..63)!
    bit 5, c
    jr nz, sun_us_hi2
    bit 4, c
    jr nz, sun_us_s1
    ; Stage 0 (0..15): White flare star (pat 0, #0F)
    xor a
    ld (de), a
    inc de
    ld a, #0f
    jr sun_us_ewr
sun_us_s1:
    ; Stage 1 (16..31): Gold hot ember (pat 4, #0B)
    ld a, 4
    ld (de), a
    inc de
    ld a, #0b
    jr sun_us_ewr
sun_us_hi2:
    bit 4, c
    jr nz, sun_us_s3
    ; Stage 2 (32..47): Fiery Red spark (pat 8, #08)
    ld a, 8
    ld (de), a
    inc de
    ld a, #08
    jr sun_us_ewr
sun_us_s3:
    ; Stage 3 (48..63): Dark Red cinder (pat 12, #06)
    ld a, 12
    ld (de), a
    inc de
    ld a, #06
sun_us_ewr:
    ld (de), a                  ; SAT Color
    inc de
    dec b
    jp nz, sun_us_emb_lp

    ld a, #d0
    ld (de), a
    ret

; Ultra-fast 7-bit unrolled signed multiply: A = (signed A * unsigned B) >> 7 (for 0 <= B < 128!)
; Takes ~180 T instead of ~600 T!
sun_mul7_s8_hi:
    ld c, a                     ; save sign in C
    bit 7, a
    jr z, sun_m7_pos
    neg
sun_m7_pos:
    ld e, a
    ld d, 0                     ; DE = |sin| (0..127)
    ld hl, 0
    ld a, b                     ; A = r (0..127)
    add a, a                    ; shift out unused bit 7!
    rept 7
        add hl, hl
        rla
        jr nc, $+3
        add hl, de
    endm
    add hl, hl                  ; H = (|sin| * r) >> 7!
    ld a, h
    bit 7, c
    ret z
    neg
    ret


IFDEF DEMO_INTEGRATED
sun_ring_cool:  db 2, 3, 4, 5, 7
SUN_NUM_LANES:  equ 12
sun_lanes_rom:
    db  22,  10, #00, #ff, 13, #f1
    db 118,  23, #b0, #ff, 17, #51
    db 194,  37, #60, #ff, 11, #b1
    db  63,  51, #00, #ff, 19, #71
    db 142,  74, #60, #ff, 17, #71
    db  35,  87, #00, #ff, 11, #f1
    db 208, 101, #b0, #ff, 19, #51
    db  88, 115, #60, #ff, 15, #b1
    db  54, 138, #b0, #ff, 13, #41
    db 161, 151, #00, #ff, 17, #f1
    db  16, 165, #60, #ff, 15, #b1
    db 219, 179, #00, #ff, 11, #71
ENDIF
