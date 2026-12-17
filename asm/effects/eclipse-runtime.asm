
;-----------------------------------------------
; 60 Hz VBlank 3-Channel Note-Trigger & Volume-Attack Latch (~650 T):
;   Catches BOTH MUSIC_ch_retriggered row hits (Ch A/B/C + HW env #10 -> 15) AND upward volume jumps!
ec_latch_music_peaks:
    ld a, (MUSIC_tempo)
    ld hl, MUSIC_tempo_counter
    cp (hl)
    ld d, 0
    jr nz, ec_lmp_nr
    ld a, (MUSIC_ch_retriggered)
    ld d, a
ec_lmp_nr:
    ld hl, PSG_registers + 8
    ld ix, ec_isr_prev_vol
    ld iy, ec_isr_ch_peak
    ld b, 3
ec_lmp_lp:
    ld a, (hl)
    bit 4, a                        ; HW envelope (Ch A synth bass)?
    jr z, ec_lmp_sw
    ld a, 15
    jr ec_lmp_lv
ec_lmp_sw:
    and #0f
ec_lmp_lv:
    ld e, a
    ld c, (ix+0)
    ld (ix+0), e
    srl d                           ; Carry = retrigger bit!
    jr c, ec_lmp_hit
    ld a, c
    cp e                            ; prev < cur (volume jump)?
    jr nc, ec_lmp_nxt
ec_lmp_hit:
    ld a, e
    cp 4
    jr c, ec_lmp_nxt
    cp (iy+0)
    jr c, ec_lmp_nxt
    ld (iy+0), e
ec_lmp_nxt:
    inc hl
    inc ix
    inc iy
    djnz ec_lmp_lp
    ret


;-----------------------------------------------
; Atomic Tear-Free VBlank Present (~1,300 T = 8.3% of NTSC VBlank!)
ec_vblank_present:
    ; 1. Flip Name Table (R2 = #06 NT0 <-> #07 NT1) & Pattern Bank (R4 = ec_cur_r4) atomically!
    ld a, (ec_back_page)
    or a
    jr z, ec_vb_show0
    ld a, #07
    out (VDP_CTRL), a
    ld a, #82
    out (VDP_CTRL), a
    xor a
    ld (ec_back_page), a
    jr ec_vb_r4
ec_vb_show0:
    ld a, #06
    out (VDP_CTRL), a
    ld a, #82
    out (VDP_CTRL), a
    ld a, 1
    ld (ec_back_page), a
ec_vb_r4:
    ld a, (ec_cur_r4)
    out (VDP_CTRL), a
    ld a, #84
    out (VDP_CTRL), a

    ; 2. Blast 32-byte Screen 1 Color Table to #1F80 (512 T!):
    ld a, EC_CT & #ff
    out (VDP_CTRL), a
    ld a, (EC_CT >> 8) | #40
    out (VDP_CTRL), a
    ld hl, ec_ct_buf
    ld c, VDP_DATA
    rept 32
        outi
    endm

    ; 3. Blast 37-byte Sprite Attribute Table (9 16x16 #1 Black Moon sprites + #D0) to #1B00 (592 T!):
    ld a, EC_SAT & #ff
    out (VDP_CTRL), a
    ld a, (EC_SAT >> 8) | #40
    out (VDP_CTRL), a
    ld hl, ec_sat_buf
    ld c, VDP_DATA
    rept 37
        outi
    endm

    ; 4. On odd-frame 3D polyhedron ticks, blast 288 B carved Moon sprites to #3800 (~4,608 T -> 38% VB!):
    ld a, (ec_spr_dirty)
    or a
    ret z
    xor a
    ld (ec_spr_dirty), a
    ld a, EC_SPG & #ff
    out (VDP_CTRL), a
    ld a, (EC_SPG >> 8) | #40
    out (VDP_CTRL), a
    ld hl, (ec_poly_ptr)
    ld c, VDP_DATA
    ld d, 18                        ; 18 x 16 = 288 bytes!
ec_vb_sp_lp:
    rept 16
        outi
    endm
    dec d
    jr nz, ec_vb_sp_lp
    ret


;-----------------------------------------------
; Stage 2 Init (runs in ovl-eclipse-run @ #E780 after ovl-eclipse-init finishes!):
;   Builds ec_asc192/desc192 (#C400..#C5FF) & ec_quad2px (#C600..#D8BF), initializes state,
;   and pre-renders + blasts Frame 0 behind blanked screen!
ec_init_stage2:
    call ec_build_mod_luts
    call ec_build_quad2px

    xor a
    ld (ec_back_page), a
    ld (ec_frame_ready), a
    ld (ec_rot_step), a
    ld (ec_bank_idx), a
    ld (ec_cur_r4), a
    ld (ec_poly_idx), a
    ld (ec_spr_dirty), a
    ld (ec_fade_dim), a
    ld (ec_ch_lvl + 0), a
    ld (ec_ch_lvl + 1), a
    ld (ec_ch_lvl + 2), a
    ld hl, ec_poly_frames
    ld (ec_poly_ptr), hl
    call ec_build_qluts

    call ec_render_frame
    di
        call ec_vblank_present
    ei
    ret

ec_build_mod_luts:
    ; Also build ec_asc192 [0..191, 0..63] & ec_desc192 [191..0, 191..128] for fast LDI Q0..Q3 copy!
    ld hl, ec_asc192
    ld de, ec_desc192
    ld c, 0                         ; asc val 0..191
    ld a, 191                       ; desc val 191..0
    ld b, 0                         ; 256 bytes
ec_bmod_lp:
    ld (hl), c
    ld (de), a
    inc l
    inc e
    inc c
    ld a, c
    cp 192
    jr nz, ec_bmod_aok
    ld c, 0
ec_bmod_aok:
    ld a, 191
    sub c                           ; exact 191..0 mirror!
    djnz ec_bmod_lp
    ret

;-----------------------------------------------
; Procedural 80x60 2-Pixel Quadrant Polar Angle Table Builder (4,800 B in RAM, ~0.25s!)
;   ec_quad2px[y][x] = round(atan2(y, x) * 48 / 90 deg) in 0..47!
ec_build_quad2px:
    ld de, ec_quad2px
    xor a
    ld (ec_qy), a
ec_bq_y_lp:
    xor a
    ld (ec_qx), a
ec_bq_x_lp:
    ; Compute atan2(qy, qx) in 0..47 using 65-byte ec_atan_oct[min*64 / max]:
    ld a, (ec_qy)
    ld b, a                         ; B = y (0..59)
    ld a, (ec_qx)                   ; A = x (0..79)
    or b
    jr z, ec_bq_zero                ; (0, 0) -> 0
    ld a, (ec_qx)
    cp b                            ; x < y -> Carry!
    jr c, ec_bq_ygt
    ; Octant 0 (y <= x): ratio = (y * 64) / x -> ec_atan_oct[ratio] (0..23)
    ld c, a                         ; C = denom = x (1..79)
    ld a, b                         ; A = num = y (0..x)
    call ec_div64                   ; A = (num * 64) / denom (0..64)
    ld l, a
    ld h, 0
    ld bc, ec_atan_oct
    add hl, bc
    ld a, (hl)
    jr ec_bq_wr
ec_bq_ygt:
    ; Octant 1 (x < y): ratio = (x * 64) / y -> 47 - ec_atan_oct[ratio] (24..47)
    ld c, b                         ; C = denom = y (1..59)
    ; A = num = x (0..y-1)
    call ec_div64
    ld l, a
    ld h, 0
    ld bc, ec_atan_oct
    add hl, bc
    ld a, 47
    sub (hl)
    jr ec_bq_wr
ec_bq_zero:
    xor a
ec_bq_wr:
    ld (de), a
    inc de

    ld hl, ec_qx
    inc (hl)
    ld a, (hl)
    cp 80
    jr nz, ec_bq_x_lp

    ld hl, ec_qy
    inc (hl)
    ld a, (hl)
    cp 60
    jr nz, ec_bq_y_lp
    ret


; Exact 6-bit integer division: A = (A * 64) / C (0 <= A <= C <= 79 -> result 0..64!)
ec_div64:
    cp c
    jr nz, ec_d64_go
    ld a, 64
    ret
ec_d64_go:
    ; Shift-and-subtract 6 bits (A < C <= 79 -> remainder always fits in 8 bits!):
    ld b, 6
    ld h, 0                         ; H = quotient
ec_d64_lp:
    add a, a                        ; rem *= 2 (max 78*2 = 156 < 256!)
    sla h
    cp c
    jr c, ec_d64_n
    sub c
    inc h
ec_d64_n:
    djnz ec_d64_lp
    ld a, h
    ret


;===============================================================================
; MAIN 60.00 FPS REAL-TIME FRAME RENDERER (~37,000 T < 62% of 1 NTSC VBlank!)
;===============================================================================
ec_render_frame:
    ld hl, (ec_frame_cnt)
    inc hl
    ld (ec_frame_cnt), hl

    ; 1. Advance majestic 144-angle rotation on EVEN frames (2.5 deg every 2 frames -> 4.8s 360 deg sweep!)
    ;    and advance 12-frame 3D Dodecahedron seam rotation on ODD frames (frame & 3 == 1 -> interleaved VBlank!):
    ld a, l
    and 1
    jr z, ec_rf_even
    ; Odd frame: check (frame & 3 == 1) -> step 3D Dodecahedron (15 Hz smooth spin = 4.0s/360 deg!)
    ld a, l
    and 3
    cp 1
    jr nz, ec_rf_orb
    ld a, (ec_poly_idx)
    inc a
    cp 12
    jr c, ec_rf_pi_ok
    xor a
ec_rf_pi_ok:
    ld (ec_poly_idx), a
    add a, a
    ld l, a
    ld h, 0
    ld de, ec_poly_ptrs
    add hl, de
    ld e, (hl)
    inc hl
    ld d, (hl)
    ld (ec_poly_ptr), de
    ld a, 1
    ld (ec_spr_dirty), a
    jr ec_rf_orb
ec_rf_even:
    ld a, (ec_bank_idx)
    inc a
    cp 6
    jr c, ec_rf_bk_ok
    xor a
    ld (ec_bank_idx), a
    ld a, (ec_rot_step)
    inc a
    cp 24
    jr c, ec_rf_rs_ok
    xor a
ec_rf_rs_ok:
    ld (ec_rot_step), a
    jr ec_rf_r4
ec_rf_bk_ok:
    ld (ec_bank_idx), a

ec_rf_r4:
    ld a, (ec_bank_idx)
    ld l, a
    ld h, 0
    ld de, ec_bank_r4
    add hl, de
    ld a, (hl)
    ld (ec_cur_r4), a
    ; Rebuild 4 quadrant LUTs ONLY when ec_bank_idx actually changed (~3,100 T via unrolled LDI!)
    call ec_build_qluts

ec_rf_orb:
    ; 2. Compute smooth circling Eclipse Moon position (1x1-px sprites + 2-px sub-tile ray origin!):
    ;    Circle radius: X = ±20 px, Y = ±18 px around (128, 96), smooth 4.25s orbit at 60 FPS!
    ld a, (ec_frame_cnt)
    ld h, ec_sin_tab >> 8
    ld l, a
    ld a, (hl)                      ; sin (-127..+127)
    call ec_scale_18                ; -18..+18
    add a, 96
    ld (ec_moon_cy), a
    srl a                           ; cy2 = cy >> 1 (39..57)
    ld (ec_cy2), a

    ld a, l
    add a, 64
    ld l, a
    ld a, (hl)                      ; cos (-127..+127)
    call ec_scale_20                ; -20..+20
    add a, 128
    ld (ec_moon_cx), a
    srl a                           ; cx2 = cx >> 1 (54..74)
    ld (ec_cx2), a

    ; 3. Stream full 768-byte orbiting Name Table to OFF-SCREEN back NT at 36 T/tile (~31.5k T!):
    call ec_stream_orbit_nt

    ; 4. Update 3-Channel Real-Time Music Ray Widths & Build live 32-byte Screen 1 Color Table:
    call ec_update_music_rays
    call ec_build_ct

    ; 5. Update 9 16x16 #1 Black Circular Moon Sprites (1x1-px orbit, max_spl = 3!):
    call ec_update_sprites
    ret

; Fast signed orbit radius scalers:
ec_scale_18:                        ; 18/128 = (A>>3) + (A>>6) = 18/128!
    sra a
    sra a
    sra a
    ld c, a
    sra a
    sra a
    sra a
    add a, c
    ret

ec_scale_20:                        ; 20/128 = (A>>3) + (A>>5) = 20/128!
    sra a
    sra a
    sra a
    ld c, a
    sra a
    sra a
    add a, c
    ret

ec_poly_ptrs:
    dw ec_poly_frames + 0,    ec_poly_frames + 288,  ec_poly_frames + 576,  ec_poly_frames + 864
    dw ec_poly_frames + 1152, ec_poly_frames + 1440, ec_poly_frames + 1728, ec_poly_frames + 2016
    dw ec_poly_frames + 2304, ec_poly_frames + 2592, ec_poly_frames + 2880, ec_poly_frames + 3168


;-----------------------------------------------
; Blazing Unrolled LDI Builder for 4 Quadrant LUTs (~3,100 T vs 6,460 T!):
;   Q0[u] = asc192[(192 - shift) + u]   (for shift=0: asc192[0 + u])
;   Q1[u] = desc192[(96 + shift) + u]   (191 - (96+shift+u) = 95 - u - shift!)
;   Q2[u] = asc192[(96 - shift) + u]
;   Q3[u] = desc192[shift + u]          (191 - (shift+u) = 191 - u - shift!)
ec_build_qluts:
    ld a, (ec_bank_idx)
    ld l, a
    ld h, 0
    ld de, ec_bank_shift
    add hl, de
    ld a, (hl)
    ex af, af'                      ; A' = shift (0, 1, 3, 4, 5, 7)

    ; Q0: asc192 + (192 - shift) mod 192 -> ec_lut_q0 (48 B)
    ex af, af'
    ld b, a
    ex af, af'
    ld a, 192
    sub b
    cp 192
    jr c, ec_bq0_ok
    xor a
ec_bq0_ok:
    ld l, a
    ld h, ec_asc192 >> 8
    ld de, ec_lut_q0
    call ec_ldi48

    ; Q1: desc192 + (96 + shift) -> ec_lut_q1 (48 B)
    ex af, af'
    ld b, a
    ex af, af'
    ld a, 96
    add a, b
    ld l, a
    ld h, ec_desc192 >> 8
    ld de, ec_lut_q1
    call ec_ldi48

    ; Q2: asc192 + (96 - shift) -> ec_lut_q2 (48 B)
    ex af, af'
    ld b, a
    ex af, af'
    ld a, 96
    sub b
    ld l, a
    ld h, ec_asc192 >> 8
    ld de, ec_lut_q2
    call ec_ldi48

    ; Q3: desc192 + shift -> ec_lut_q3 (48 B)
    ex af, af'
    ld l, a
    ld h, ec_desc192 >> 8
    ld de, ec_lut_q3
    ; fall through into ec_ldi48!
ec_ldi48:
    rept 48
        ldi
    endm
    ret


;-----------------------------------------------
; Blazing 36 T/tile Unrolled 2-Pixel Sub-Tile Orbiting Name Table Streamer (~31.8k T!)
ec_stream_orbit_nt:
    ; Set VRAM write address to OFF-SCREEN back Name Table (NT0 #1800 or NT1 #1C00):
    ld a, (ec_back_page)
    or a
    ld a, (EC_NT0 >> 8) | #40
    jr z, ec_so_nt_a
    ld a, (EC_NT1 >> 8) | #40
ec_so_nt_a:
    ld b, a
    xor a
    di
        out (VDP_CTRL), a
        ld a, b
        out (VDP_CTRL), a
    ei

    ; Compute X & Y splits + precompute Left/Right unroll jump targets ONCE per frame!
    ld a, (ec_cx2)
    ld c, a
    sub 2
    ld (ec_vx_left), a
    ld a, c
    inc a
    srl a
    srl a
    ld (ec_tx_split), a             ; tx_split (14..18)
    ld b, a
    add a, a
    add a, a
    add a, 2
    sub c
    ld (ec_vx_right), a

    ; ec_jmp_left = ec_unroll_32 + (32 - tx_split) * 5
    ld a, 32
    sub b                           ; right_cnt = 32 - tx_split (14..18)
    ld e, a
    add a, a
    add a, a
    add a, e
    ld l, a
    ld h, 0
    ld de, ec_unroll_32
    add hl, de
    ld (ec_jmp_left), hl

    ; ec_jmp_right = ec_unroll_32 + tx_split * 5
    ld a, b
    add a, a
    add a, a
    add a, b
    ld l, a
    ld h, 0
    add hl, de
    ld (ec_jmp_right), hl

    ; ty_split = (cy2 + 1) >> 2 (10..14)
    ld a, (ec_cy2)
    ld c, a
    inc a
    srl a
    srl a
    ld (ec_ty_split), a

    ; --- TOP HALF (ty = 0 .. ty_split - 1): vy_start = cy2 - 2, step -320/row, Left=Q2, Right=Q3! ---
    ld a, ec_lut_q2 >> 8
    ld (ec_ql_hi), a
    ld a, ec_lut_q3 >> 8
    ld (ec_qr_hi), a
    ld a, c
    sub 2
    call ec_mul80_quad
    push hl
    pop ix                          ; IX = running row_ptr!
    ld a, (ec_ty_split)
    ld (ec_rows_left), a
ec_so_top_lp:
    call ec_stream_one_row
    ld de, -320
    add ix, de
    ld hl, ec_rows_left
    dec (hl)
    jr nz, ec_so_top_lp

    ; --- BOTTOM HALF (ty = ty_split .. 23): vy_start = ty_split*4 + 2 - cy2, step +320/row, Left=Q1, Right=Q0! ---
    ld a, ec_lut_q1 >> 8
    ld (ec_ql_hi), a
    ld a, ec_lut_q0 >> 8
    ld (ec_qr_hi), a
    ld a, (ec_ty_split)
    ld b, a
    add a, a
    add a, a
    add a, 2
    ld hl, ec_cy2
    sub (hl)
    call ec_mul80_quad
    push hl
    pop ix                          ; IX = running row_ptr!
    ld a, 24
    sub b
    ld (ec_rows_left), a
ec_so_bot_lp:
    call ec_stream_one_row
    ld de, 320
    add ix, de
    ld hl, ec_rows_left
    dec (hl)
    jr nz, ec_so_bot_lp
    ret


ec_mul80_quad:
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    ld d, h
    ld e, l
    add hl, hl
    add hl, hl
    add hl, de
    add hl, hl
    add hl, hl
    ld de, ec_quad2px
    add hl, de
    ret


; Stream one 32-tile row using precomputed ec_jmp_left & ec_jmp_right (IX = row_ptr):
ec_stream_one_row:
    ; Left segment (step -4):
    push ix
    pop hl
    ld a, (ec_vx_left)
    ld e, a
    ld d, 0
    add hl, de
    ld a, (ec_ql_hi)
    ld d, a
    ld bc, -4
    call ec_call_left

    ; Right segment (step +4):
    push ix
    pop hl
    ld a, (ec_vx_right)
    ld e, a
    ld d, 0
    add hl, de
    ld a, (ec_qr_hi)
    ld d, a
    ld bc, 4
    ld iy, (ec_jmp_right)
    jp (iy)

ec_call_left:
    ld iy, (ec_jmp_left)
    jp (iy)

; 32 unrolled iterations x 5 bytes = 160 B -> EXACTLY 36 T/tile (>= 29 T TMS9918A safe!):
ec_unroll_32:
    rept 32
        ld e, (hl)                  ; 1 B,  7 T
        ld a, (de)                  ; 1 B,  7 T
        out (VDP_DATA), a           ; 2 B, 11 T
        add hl, bc                  ; 1 B, 11 T -> 36 T/tile total!
    endm
    ret


;-----------------------------------------------
; Update 3-Channel Real-Time Music Ray Widths (ec_ch_lvl[0..2] in 0..4!)
ec_update_music_rays:
    ld ix, ec_isr_ch_peak
    ld iy, ec_ch_lvl
    ld b, 3
ec_umr_lp:
    di
        ld a, (ix+0)
        ld (ix+0), 0
    ei
    or a
    jr z, ec_umr_dec
    ; Map latched attack loudness (4..15) -> dramatic ray width level (1..4)!
    cp 12
    jr nc, ec_umr_w4                ; 12..15 (kick / snare / main lead / HW bass) -> lvl 4 (135 deg white blast!)
    cp 10
    jr nc, ec_umr_w3                ; 10..11 (hi-hat / bright note) -> lvl 3 (105 deg yellow-gold!)
    cp 7
    jr nc, ec_umr_w2                ;  7..9  (mid note) -> lvl 2 (75 deg amber-gold!)
    ld c, 1                         ;  4..6  (echo / soft note) -> lvl 1 (45 deg orange!)
    jr ec_umr_cmp
ec_umr_w4:
    ld c, 4
    jr ec_umr_cmp
ec_umr_w3:
    ld c, 3
    jr ec_umr_cmp
ec_umr_w2:
    ld c, 2
ec_umr_cmp:
    ld a, (iy+0)
    cp c
    jr z, ec_umr_snap
    jr c, ec_umr_snap
ec_umr_dec:
    ld a, (ec_frame_cnt)
    and 3
    jr nz, ec_umr_nxt
    ld a, (iy+0)
    or a
    jr z, ec_umr_sust
    dec a
ec_umr_sust:
    ld c, a
    ld a, 3
    sub b
    add a, (PSG_registers + 8) & #ff
    ld l, a
    ld h, (PSG_registers + 8) >> 8
    ld a, (hl)
    bit 4, a
    jr nz, ec_umr_st
    and #0f
    srl a
    srl a
    cp c
    jr c, ec_umr_st
    ld c, a
ec_umr_st:
    ld (iy+0), c
    jr ec_umr_nxt
ec_umr_snap:
    ld (iy+0), c
ec_umr_nxt:
    inc ix
    inc iy
    djnz ec_umr_lp
    ret


;-----------------------------------------------
; Fast 3-Ray Dynamic-Width Color Table Builder (~1,800 T vs 7,897 T!)
ec_build_ct:
    ; 1. Clear 24-slice heat buffer to 0:
    ld hl, ec_slice_heat
    xor a
    rept 24
        ld (hl), a
        inc hl
    endm

    ; 2. Stamp Ray 1 (Ch A Bass @ rot_step), Ray 2 (Ch B Lead @ +8), Ray 3 (Ch C Drums @ +16):
    ld a, (ec_rot_step)
    ld d, a
    ld a, (ec_ch_lvl + 0)
    call ec_stamp_ray

    ld a, (ec_rot_step)
    add a, 8
    cp 24
    jr c, ec_bc_r2
    sub 24
ec_bc_r2:
    ld d, a
    ld a, (ec_ch_lvl + 1)
    call ec_stamp_ray

    ld a, (ec_rot_step)
    add a, 16
    cp 24
    jr c, ec_bc_r3
    sub 24
ec_bc_r3:
    ld d, a
    ld a, (ec_ch_lvl + 2)
    call ec_stamp_ray

    ; 3. Fast inline heat (0..5) -> MSX1 color map with smooth live fade-out dim (ec_fade_dim 0..5 -> #1 Black!):
    ld ix, ec_slice_heat
    ld de, ec_slice_col
    ld bc, ec_heat_col_lut
    ld a, 24
ec_bc_map:
    ex af, af'
    ld a, (ec_fade_dim)
    ld l, a
    ld a, (ix+0)
    sub l
    jr nc, ec_bc_dim_ok
    xor a
ec_bc_dim_ok:
    ld l, a
    ld h, 0
    add hl, bc
    ld a, (hl)
    ld (de), a
    inc ix
    inc de
    ex af, af'
    dec a
    jr nz, ec_bc_map

    ; 4. Pack ec_ct_buf[s] = (ec_slice_col[s] << 4) | ec_slice_col[(s+1)%24] for s=0..23:
    ld hl, ec_slice_col
    ld de, ec_ct_buf
    ld b, 23
ec_bc_pk:
    ld a, (hl)
    add a, a
    add a, a
    add a, a
    add a, a
    inc hl
    or (hl)
    ld (de), a
    inc de
    djnz ec_bc_pk
    ld a, (hl)
    add a, a
    add a, a
    add a, a
    add a, a
    ld hl, ec_slice_col
    or (hl)
    ld (de), a
    inc de

    ld a, #11
    rept 8
        ld (de), a
        inc de
    endm
    ret


; Fast zero-push 7-slice ray stamper (A = lvl 0..4, D = center slice 0..23 -> max 105 deg, NEVER fuses!):
ec_stamp_ray:
    ld c, a
    add a, a                        ; *2
    add a, a                        ; *4
    add a, a                        ; *8
    sub c                           ; *7!
    ld e, a
    ld a, d
    sub 3
    jr nc, ec_sr_s0
    add a, 24
ec_sr_s0:
    ld d, a                         ; D = slice index (0..23)
    ld l, e
    ld h, 0
    ld bc, ec_ray_profiles
    add hl, bc
    push hl
    pop ix                          ; IX = profile ptr (7 bytes)

    ; HL = ec_slice_heat + D, wrap back by -24 when D hits 24!
    ld l, d
    ld h, 0
    ld bc, ec_slice_heat
    add hl, bc
    ld a, 24
    sub d
    ld c, a                         ; C = steps left before wrap!
    ld b, 7
ec_sr_lp:
    ld a, (ix+0)
    inc ix
    cp (hl)                         ; new > existing?
    jr c, ec_sr_sk
    ld (hl), a
ec_sr_sk:
    inc hl
    dec c
    jr nz, ec_sr_nw
    ld hl, ec_slice_heat
    ld c, 24
ec_sr_nw:
    djnz ec_sr_lp
    ret


;-----------------------------------------------
; Update 9 16x16 #1 Black Circular Moon Sprites (3x3 grid orbiting at 1x1-px precision, max_spl = 3!)
ec_update_sprites:
    ld de, ec_sat_buf
    ld a, (ec_moon_cy)
    sub 25                          ; top-left SAT Y = cy - 24 - 1
    ld h, a                         ; H = row Y (steps +16 per row)
    ld a, (ec_moon_cx)
    sub 24                          ; top-left SAT X = cx - 24
    ld l, a                         ; L = base X
    ld c, 0                         ; C = sprite pattern ID (0, 4, 8, ..., 32)
    ld b, 3                         ; 3 rows
ec_us_row:
    ; Col 0 (X + 0):
    ld a, h
    ld (de), a
    inc de
    ld a, l
    ld (de), a
    inc de
    ld a, c
    ld (de), a
    inc de
    ld a, #01
    ld (de), a
    inc de
    ld a, c
    add a, 4
    ld c, a

    ; Col 1 (X + 16):
    ld a, h
    ld (de), a
    inc de
    ld a, l
    add a, 16
    ld (de), a
    inc de
    ld a, c
    ld (de), a
    inc de
    ld a, #01
    ld (de), a
    inc de
    ld a, c
    add a, 4
    ld c, a

    ; Col 2 (X + 32):
    ld a, h
    ld (de), a
    inc de
    ld a, l
    add a, 32
    ld (de), a
    inc de
    ld a, c
    ld (de), a
    inc de
    ld a, #01
    ld (de), a
    inc de
    ld a, c
    add a, 4
    ld c, a

    ld a, h
    add a, 16
    ld h, a
    djnz ec_us_row

    ld a, #d0
    ld (de), a
    ret
