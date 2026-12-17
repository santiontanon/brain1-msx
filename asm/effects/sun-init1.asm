
SUN_TILES_PAT_RAM: equ #d000    ; 2,048 B scratch Pattern Table during Stage 1 (#D000..#D7FF)
SUN_TILES_CLR_RAM: equ #d800    ; 2,048 B scratch Color Table during Stage 1 (#D800..#DFFF)

;-----------------------------------------------
; Boot Stage 1 (runs at #C000 before #C000..#DDFF textures/LUT are built!):
;   Split into pure-RAM pass (safe while ship_exit_tick animates!) & blanked VRAM blast!
IFNDEF DEMO_OVERLAY
sun_init_stage1:
    call sun_init_stage1_ram
    jp sun_init_stage1_vram
ENDIF

; Stage 1a: 100% PURE RAM (zero VRAM writes!) — overlaps with ship exit & music fade!
sun_init_stage1_ram:
    call sun_init_geometry          ; #D000..#D558 isqrt LUT + #DC00/#DD00 sq LUT -> #E000 stream
    call sun_init_embers            ; -> #F000..#F047 embers
    jp sun_init_tileset_ram         ; -> #D000..#D7FF pat (2 KB) + #D800..#DFFF clr (2 KB)

; Stage 1b: Fast blanked VRAM upload (runs AFTER ship clears right edge & Screen 2 blanks!)
sun_init_stage1_vram:
    ; Upload 4 x 16x16 hardware sprite patterns (128 B -> pat 0, 4, 8, 12) -> VRAM #3800
    ld hl, sun_spr_patterns
    ld de, SUN_SPRPAT
    ld bc, 128
    call vdp_copy_fast

    ; Hide sprites until first frame
    ld a, #d0
    ld (sun_sat_buf), a
    ld hl, SUN_SPRATR
    ld bc, 1
    call vdp_fill_vram

    ; Blast 2 KB Pattern Table + 2 KB Color Table x 3 Screen 2 banks via OUTI (~61 ms total!)
    ld hl, SUN_TILES_PAT_RAM
    ld de, SUN_PATTBL
    call sun_blast_3banks
    ld hl, SUN_TILES_CLR_RAM
    ld de, SUN_CLRTBL
    call sun_blast_3banks

    call sun_init_starfield_nts
    jp sun_init_lanes

sun_blast_3banks:
    ld b, 3
sun_b3b_lp:
    push bc
    push hl
    push de
        ld bc, #0800
        call vdp_copy_fast
    pop hl                          ; HL = prev VRAM bank dest
    ld bc, #0800
    add hl, bc
    ex de, hl                       ; DE = next VRAM bank dest (+#0800)
    pop hl                          ; restore RAM source base
    pop bc
    djnz sun_b3b_lp
    ret

IFDEF DEMO_OVERLAY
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

ENDIF

; 1. Procedural 256-Tile 7-Color Organic Dither-Feathered Screen 2 Tileset Builder
;    Builds all 256 tiles into pure RAM (#D000..#D7FF pat, #D800..#DFFF clr) during Stage 1a
;    so tileset generation overlaps with ship_exit_tick & blasts to VRAM via vdp_copy_fast!
;
;    Tile ID allocation:
;      0..6     : 7 solid tiles (k,k,k,k)
;      7..90    : 84 1-step binary contour tiles (k, k+1), k=0..5, mask=1..14
;      91..160  : 70 2-step binary contour tiles (k, k+2), k=0..4, mask=1..14
;      161..240 : 80 3-color smooth radial gradient tiles (k + grad3_off), k=0..4, i=0..15
;      241..255 : 15 crisp 1x1-px deep-space star tiles
sun_init_tileset_ram:
    ld de, SUN_TILES_PAT_RAM        ; #D000..#D7FF sequential cursor!
    xor a                           ; A = tid (0..255)
sun_ts_loop:
    push af
    push de
        call sun_decode_tid_to_buf  ; fills sun_b_pat_tmp (8 B) & sun_b_clr_tmp (8 B)
    pop de
    push de
        ld hl, sun_b_pat_tmp
        ld bc, 8
        ldir                        ; 8 B pat -> #D000 + tid*8
    pop de
    set 3, d                        ; #D000..#D7F8 -> #D800..#DFF8
    ld hl, sun_b_clr_tmp
    ld bc, 8
    ldir                            ; 8 B clr -> #D800 + tid*8 (DE advances +8!)
    res 3, d                        ; back to #D008..#D7F8 for next tile
    pop af
    inc a
    jp nz, sun_ts_loop
    ret


; Decodes tile ID in A (0..255) -> sun_b_pat_tmp[8] & sun_b_clr_tmp[8]
sun_decode_tid_to_buf:
    cp 7
    jr c, sun_dt_solid
    cp 91
    jr c, sun_dt_step1
    cp 161
    jr c, sun_dt_step2
    cp 241
    jp c, sun_dt_grad3

    ; 241..255: Start blank (lane colors for 241..245 per third are painted in sun_init_lanes!)
    ld hl, sun_b_pat_tmp
    ld b, 8
    xor a
sun_dt_st_clrp:
    ld (hl), a
    inc hl
    djnz sun_dt_st_clrp
    ld hl, sun_b_clr_tmp
    ld b, 8
    ld a, #11
sun_dt_st_clrc:
    ld (hl), a
    inc hl
    djnz sun_dt_st_clrc
    ret

sun_dt_solid:
    ld (sun_b_tl), a
    ld (sun_b_tr), a
    ld (sun_b_bl), a
    ld (sun_b_br), a
    jp sun_build_fire_tile

sun_dt_step1:
    sub 7                       ; 0..83 -> k = A / 14, mask = (A % 14) + 1
    ld b, 0
sun_dt_s1_div:
    cp 14
    jr c, sun_dt_s1_done
    sub 14
    inc b
    jr sun_dt_s1_div
sun_dt_s1_done:
    inc a                       ; A = mask (1..14), B = k (0..5)
    ld c, 1                     ; step = 1
    jp sun_dt_unpack_bin

sun_dt_step2:
    sub 91                      ; 0..69 -> k = A / 14, mask = (A % 14) + 1
    ld b, 0
sun_dt_s2_div:
    cp 14
    jr c, sun_dt_s2_done
    sub 14
    inc b
    jr sun_dt_s2_div
sun_dt_s2_done:
    inc a                       ; A = mask (1..14), B = k (0..4)
    ld c, 2                     ; step = 2
sun_dt_unpack_bin:
    ; B = k, C = step (1 or 2), A = mask (bits 3..0 = TL, TR, BL, BR)
    ld d, a
    ld a, b
    bit 3, d
    jr z, sun_ub_tl0
    add a, c
sun_ub_tl0:
    ld (sun_b_tl), a
    ld a, b
    bit 2, d
    jr z, sun_ub_tr0
    add a, c
sun_ub_tr0:
    ld (sun_b_tr), a
    ld a, b
    bit 1, d
    jr z, sun_ub_bl0
    add a, c
sun_ub_bl0:
    ld (sun_b_bl), a
    ld a, b
    bit 0, d
    jr z, sun_ub_br0
    add a, c
sun_ub_br0:
    ld (sun_b_br), a
    jp sun_build_fire_tile

sun_dt_grad3:
    sub 161                     ; 0..79 -> k = A >> 4 (0..4), idx = A & 15
    ld b, a
    rrca
    rrca
    rrca
    rrca
    and #0f                     ; A = k (0..4)
    ld c, a                     ; C = k
    ld a, b
    and #0f
    add a, a
    add a, a                    ; idx * 4
    ld hl, sun_grad3_rom
    ADD_HL_A
    ld a, (hl)
    add a, c
    ld (sun_b_tl), a
    inc hl
    ld a, (hl)
    add a, c
    ld (sun_b_tr), a
    inc hl
    ld a, (hl)
    add a, c
    ld (sun_b_bl), a
    inc hl
    ld a, (hl)
    add a, c
    ld (sun_b_br), a
    ; fall through to sun_build_fire_tile!


; Builds authentic Screen 2 organic dither-feathered pat[8] & clr[8] from (sun_b_tl..br)
sun_build_fire_tile:
    ; Check pure horizontal edge: TL==TR && BL==BR && TL!=BL
    ld a, (sun_b_tl)
    ld b, a
    ld a, (sun_b_tr)
    cp b
    jp nz, sun_bft_halves
    ld a, (sun_b_bl)
    ld c, a
    ld a, (sun_b_br)
    cp c
    jp nz, sun_bft_halves
    ld a, b
    cp c
    jp z, sun_bft_halves

    ; --- Pure horizontal edge (B = top level, C = bot level) ---
    ; Zero-stripe special case (1, 0): crimson checkerboard fading into black!
    ld a, b
    cp 1
    jr nz, sun_bft_h_chk01
    ld a, c
    or a
    jr nz, sun_bft_h_gen
    ld hl, sun_hpat_10
    ld de, sun_b_pat_tmp
    ld bc, 8
    ldir
    ld a, #61
    jp sun_bft_fill_clr8

sun_bft_h_chk01:
    or a
    jr nz, sun_bft_h_gen
    ld a, c
    cp 1
    jr nz, sun_bft_h_gen
    ld hl, sun_hpat_01
    ld de, sun_b_pat_tmp
    ld bc, 8
    ldir
    ld a, #61
    jp sun_bft_fill_clr8

sun_bft_h_gen:
    ; General feathered horizontal edge:
    ;   pat = #AA, #55, #AA, #AA, #55, #55, #AA, #55
    ;   clr = ct, ct, ct, (th<<4)|bh, (tlo<<4)|blo, cb, cb, cb
    push bc
        ld hl, sun_hpat_gen
        ld de, sun_b_pat_tmp
        ld bc, 8
        ldir
    pop bc
    ; Fetch top (th->D, tlo->E) and bot (bh->H, blo->L)
    ld a, b
    call sun_get_fire_pair      ; D = th, E = tlo
    push de
        ld a, c
        call sun_get_fire_pair  ; D = bh, E = blo
        ld h, d
        ld l, e                 ; H = bh, L = blo
    pop de                      ; D = th, E = tlo
    ; ct = (D<<4)|E -> rows 0..2
    ld a, d
    add a, a
    add a, a
    add a, a
    add a, a
    or e
    ld (sun_b_clr_tmp + 0), a
    ld (sun_b_clr_tmp + 1), a
    ld (sun_b_clr_tmp + 2), a
    ; cm1 = (D<<4)|H -> row 3
    ld a, d
    add a, a
    add a, a
    add a, a
    add a, a
    or h
    ld (sun_b_clr_tmp + 3), a
    ; cm2 = (E<<4)|L -> row 4
    ld a, e
    add a, a
    add a, a
    add a, a
    add a, a
    or l
    ld (sun_b_clr_tmp + 4), a
    ; cb = (H<<4)|L -> rows 5..7
    ld a, h
    add a, a
    add a, a
    add a, a
    add a, a
    or l
    ld (sun_b_clr_tmp + 5), a
    ld (sun_b_clr_tmp + 6), a
    ld (sun_b_clr_tmp + 7), a
    ret

sun_bft_fill_clr8:
    ld hl, sun_b_clr_tmp
    ld b, 8
sun_bft_fc8:
    ld (hl), a
    inc hl
    djnz sun_bft_fc8
    ret

sun_hpat_10:    db #aa, #55, #aa, #44, #00, #00, #00, #00
sun_hpat_01:    db #00, #00, #00, #00, #22, #55, #aa, #55
sun_hpat_gen:   db #aa, #55, #aa, #aa, #55, #55, #aa, #55

sun_bft_halves:
    ; Top half (rows 0..3): L=TL, R=TR, oppL=BL, oppR=BR, is_top=1
    ld a, (sun_b_tl)
    ld b, a
    ld a, (sun_b_tr)
    ld c, a
    ld a, (sun_b_bl)
    ld d, a
    ld a, (sun_b_br)
    ld e, a
    ld ix, sun_b_pat_tmp
    ld iy, sun_b_clr_tmp
    ld a, 1
    call sun_build_half

    ; Bottom half (rows 4..7): L=BL, R=BR, oppL=TL, oppR=TR, is_top=0
    ld a, (sun_b_bl)
    ld b, a
    ld a, (sun_b_br)
    ld c, a
    ld a, (sun_b_tl)
    ld d, a
    ld a, (sun_b_tr)
    ld e, a
    ld ix, sun_b_pat_tmp + 4
    ld iy, sun_b_clr_tmp + 4
    xor a
    jp sun_build_half


; Builds 4 rows of pat (IX+0..3) and clr (IY+0..3)
; Input: B=L, C=R, D=oppL, E=oppR, A=is_top (1=top, 0=bot)
sun_build_half:
    ld (sun_b_tmp1), a          ; save is_top
    ld a, b
    cp c
    jr nz, sun_bh_edge

    ; Solid half (L == R): checkerboard if col_hi != col_lo, else #FF!
    call sun_get_fire_pair      ; D = ch, E = cl
    ld a, d
    add a, a
    add a, a
    add a, a
    add a, a
    or e                        ; color byte = (ch<<4)|cl
    ld (iy + 0), a
    ld (iy + 1), a
    ld (iy + 2), a
    ld (iy + 3), a
    ld a, d
    cp e
    jr nz, sun_bh_chk
    ld hl, sun_pat_solid
    jr sun_bh_copypat
sun_bh_chk:
    ld hl, sun_pat_check
sun_bh_copypat:
    ld a, (hl)
    ld (ix + 0), a
    inc hl
    ld a, (hl)
    ld (ix + 1), a
    inc hl
    ld a, (hl)
    ld (ix + 2), a
    inc hl
    ld a, (hl)
    ld (ix + 3), a
    ret

sun_bh_edge:
    ; Select organic contour mask -> HL
    ld a, (sun_b_tmp1)
    or a
    jr z, sun_bh_bot_mask
    ; Top half mask:
    ld a, c                     ; R
    cp d                        ; R == oppL?
    jr nz, sun_bh_t2
    ld hl, sun_pat_rtl
    jr sun_bh_gotmask
sun_bh_t2:
    ld a, b                     ; L
    cp e                        ; L == oppR?
    jr nz, sun_bh_vert
    ld hl, sun_pat_rtr
    jr sun_bh_gotmask
sun_bh_bot_mask:
    ld a, c                     ; R
    cp d                        ; R == oppL?
    jr nz, sun_bh_b2
    ld hl, sun_pat_rbl
    jr sun_bh_gotmask
sun_bh_b2:
    ld a, b                     ; L
    cp e                        ; L == oppR?
    jr nz, sun_bh_vert
    ld hl, sun_pat_rbr
    jr sun_bh_gotmask
sun_bh_vert:
    ld hl, sun_pat_vert

sun_bh_gotmask:
    ; Check ZERO-STRIPE Special Cases!
    ; Case 1: L==1, R==0 -> pat & check, clr=#61
    ld a, b
    cp 1
    jr nz, sun_bh_c01
    ld a, c
    or a
    jr nz, sun_bh_c65
    ld de, sun_pat_check
    ld a, #61
    jp sun_bh_and_mask

sun_bh_c01:
    ; Case 2: L==0, R==1 -> (~pat) & check, clr=#61
    or a
    jr nz, sun_bh_c65
    ld a, c
    cp 1
    jr nz, sun_bh_gen
    ld de, sun_pat_check
    ld a, #61
    jp sun_bh_inv_and_mask

sun_bh_c65:
    ; Case 3: L==6, R==5 -> pat | check, clr=#FB
    ld a, b
    cp 6
    jr nz, sun_bh_c56
    ld a, c
    cp 5
    jr nz, sun_bh_gen
    ld de, sun_pat_check
    ld a, #fb
    jp sun_bh_or_mask

sun_bh_c56:
    ; Case 4: L==5, R==6 -> (~pat) | check, clr=#FB
    cp 5
    jr nz, sun_bh_gen
    ld a, c
    cp 6
    jr nz, sun_bh_gen
    ld de, sun_pat_check
    ld a, #fb
    jp sun_bh_inv_or_mask

sun_bh_gen:
    ; General edge: copy pat[0..3], clr = [ce, co, ce, co]
    push bc
        call sun_bh_copypat
    pop bc
    ld a, b
    call sun_get_fire_pair      ; D=lh, E=ll
    push de
        ld a, c
        call sun_get_fire_pair  ; D=rh, E=rl
        ld h, d
        ld l, e                 ; H=rh, L=rl
    pop de                      ; D=lh, E=ll
    ; ce = (lh<<4)|rh
    ld a, d
    add a, a
    add a, a
    add a, a
    add a, a
    or h
    ld (iy + 0), a
    ld (iy + 2), a
    ; co = (ll<<4)|rl
    ld a, e
    add a, a
    add a, a
    add a, a
    add a, a
    or l
    ld (iy + 1), a
    ld (iy + 3), a
    ret

sun_bh_and_mask:
    call sun_bh_set_clr4
    ld b, 4
sun_bh_am_lp:
    ld a, (de)
    and (hl)
    ld (ix + 0), a
    inc hl
    inc de
    inc ix
    djnz sun_bh_am_lp
    ret

sun_bh_inv_and_mask:
    call sun_bh_set_clr4
    ld b, 4
sun_bh_iam_lp:
    ld a, (hl)
    cpl
    ld c, a
    ld a, (de)
    and c
    ld (ix + 0), a
    inc hl
    inc de
    inc ix
    djnz sun_bh_iam_lp
    ret

sun_bh_or_mask:
    call sun_bh_set_clr4
    ld b, 4
sun_bh_om_lp:
    ld a, (de)
    or (hl)
    ld (ix + 0), a
    inc hl
    inc de
    inc ix
    djnz sun_bh_om_lp
    ret

sun_bh_inv_or_mask:
    call sun_bh_set_clr4
    ld b, 4
sun_bh_iom_lp:
    ld a, (hl)
    cpl
    ld c, a
    ld a, (de)
    or c
    ld (ix + 0), a
    inc hl
    inc de
    inc ix
    djnz sun_bh_iom_lp
    ret

sun_bh_set_clr4:
    ld (iy + 0), a
    ld (iy + 1), a
    ld (iy + 2), a
    ld (iy + 3), a
    ret

; Input: A = heat level (0..6). Output: D = col_hi, E = col_lo. Preserves BC!
sun_get_fire_pair:
    push hl
        ld hl, sun_fire_hi
        ADD_HL_A
        ld d, (hl)
        ld a, 7
        ADD_HL_A                ; sun_fire_lo sits right after sun_fire_hi!
        ld e, (hl)
    pop hl
    ret


;-----------------------------------------------
; 2. Clear BOTH double-buffered Name Tables (#1800 & #1C00) to #00 (deep black space)
;    so our dynamic 1x1-px 3D celestial-sphere starfield has a completely clean canvas!
sun_init_starfield_nts:
    ld hl, SUN_NT0
    ld bc, 768
    xor a
    call vdp_fill_vram
    ld hl, SUN_NT1
    ld bc, 768
    xor a
    call vdp_fill_vram
    ret


;-----------------------------------------------
; 3. Build 3,584-byte 7-Color Tile LUT (#D000..#DDFF) via direct formula!
;    Address = #D000 | (TL<<9) | (TR<<6) | (BL<<3) | BR for TL,TR,BL,BR in 0..6

SUN_ISQRT_LUT:  equ #d000       ; 1,369-B scratch LUT: isqrt(0..1368) during sun_init_geometry!
SUN_SQ_LO:      equ #dc00       ; 64-entry scratch square LUT (lo) inside empty #C000..#DDFF during Stage 1!
SUN_SQ_HI:      equ #dd00       ; 64-entry scratch square LUT (hi)

sun_init_geometry:
    ; 1. Prebuild 1,369-byte O(1) isqrt LUT at #D000..#D558 (for r = 0..36, fill 2*r+1 bytes with r!):
    ld hl, SUN_ISQRT_LUT
    xor a                           ; A = r (0..36)
    ld c, 1                         ; C = 2*r + 1 (1, 3, 5, ..., 73)
sun_mk_isq_r:
    ld b, c
sun_mk_isq_f:
    ld (hl), a
    inc hl
    djnz sun_mk_isq_f
    inc c
    inc c
    inc a
    cp SUN_R_MAX2 + 1
    jr nz, sun_mk_isq_r

    ; 2. Prebuild 64-entry square LUT k^2 (k=0..63) at #DC00/#DD00 (~2 ms -> 6x faster sun_sq_u8!):
    ld hl, 0
    ld de, 1
    ld b, 64
    xor a
sun_mk_sq_lp:
    push hl
        ld c, l
        ld l, a
        ld a, h
        ld h, SUN_SQ_HI >> 8
        ld (hl), a
        dec h                   ; SUN_SQ_LO >> 8
        ld (hl), c
        ld a, l
    pop hl
    add hl, de
    inc de
    inc de
    inc a
    djnz sun_mk_sq_lp

    ld hl, sun_stream_buf
    ld (sun_b_ptr), hl
    xor a
    ld (sun_b_run_cnt), a
    ld (sun_b_skip_cnt), a

    ld a, SUN_BOX_Y
    ld (sun_b_ty), a
sun_geo_y:
    ld a, SUN_BOX_X
    ld (sun_b_tx), a
sun_geo_x:
    ; Evaluate 4 subtiles of tile (tx, ty) -> sun_b_q_ptrs[0..7], track if ANY active!
    xor a
    ld (sun_b_tmp2), a          ; active flag (0 = all 4 black space)

    ; TL: (tx*2, ty*2)
    ld a, (sun_b_tx)
    add a, a
    ld (sun_b_sx), a
    ld a, (sun_b_ty)
    add a, a
    ld (sun_b_sy), a
    call sun_calc_subtile_ptr   ; HL = ptr, A = active (0 or 1)
    ld (sun_b_q_ptrs + 0), hl
    ld hl, sun_b_tmp2
    or (hl)
    ld (hl), a

    ; TR: (tx*2+1, ty*2)
    ld hl, sun_b_sx
    inc (hl)
    call sun_calc_subtile_ptr
    ld (sun_b_q_ptrs + 2), hl
    ld hl, sun_b_tmp2
    or (hl)
    ld (hl), a

    ; BL: (tx*2, ty*2+1)
    ld hl, sun_b_sx
    dec (hl)
    ld hl, sun_b_sy
    inc (hl)
    call sun_calc_subtile_ptr
    ld (sun_b_q_ptrs + 4), hl
    ld hl, sun_b_tmp2
    or (hl)
    ld (hl), a

    ; BR: (tx*2+1, ty*2+1)
    ld hl, sun_b_sx
    inc (hl)
    call sun_calc_subtile_ptr
    ld (sun_b_q_ptrs + 6), hl
    ld hl, sun_b_tmp2
    or (hl)
    ld (hl), a

    ; Active tile or black space?
    ld a, (sun_b_tmp2)
    or a
    jr z, sun_geo_inactive

    ; Active tile! Flush any pending skip run first
    call sun_geo_flush_skip
    ; Start new active run if run_cnt == 0 or run_cnt == 20
    ld a, (sun_b_run_cnt)
    or a
    jr z, sun_geo_new_run
    cp 20
    jr c, sun_geo_append
    call sun_geo_flush_run
sun_geo_new_run:
    ld hl, (sun_b_ptr)
    ld (sun_b_cnt_ptr), hl      ; reserve 1 B for active tile count (1..20)!
    inc hl
    ld (sun_b_ptr), hl
sun_geo_append:
    ; Copy 8 bytes (4 subtile pointers) into stream!
    ld de, (sun_b_ptr)
    ld hl, sun_b_q_ptrs
    ld bc, 8
    ldir
    ld (sun_b_ptr), de
    ld hl, sun_b_run_cnt
    inc (hl)
    jr sun_geo_next

sun_geo_inactive:
    call sun_geo_flush_run
    ld hl, sun_b_skip_cnt
    inc (hl)
    ld a, (hl)
    cp 200
    jr c, sun_geo_next
    call sun_geo_flush_skip

sun_geo_next:
    ld a, (sun_b_tx)
    inc a
    ld (sun_b_tx), a
    cp SUN_BOX_X + SUN_BOX_W
    jp nz, sun_geo_x

    ; Flush active run at end of each row so SP/di burst is <= 20 tiles (~3.3k T)!
    call sun_geo_flush_run
    ld a, (sun_b_ty)
    inc a
    ld (sun_b_ty), a
    cp SUN_BOX_Y + SUN_BOX_H
    jp nz, sun_geo_y

    ; Terminate stream with #FF!
    call sun_geo_flush_run
    call sun_geo_flush_skip
    ld hl, (sun_b_ptr)
    ld (hl), #ff
    ret

sun_geo_flush_run:
    ld a, (sun_b_run_cnt)
    or a
    ret z
    ld hl, (sun_b_cnt_ptr)
    ld (hl), a                  ; store active run count (1..20) directly!
    xor a
    ld (sun_b_run_cnt), a
    ret

sun_geo_flush_skip:
    ld a, (sun_b_skip_cnt)
    or a
    ret z
    ld hl, (sun_b_ptr)
    ld (hl), 0
    inc hl
    ld (hl), a
    inc hl
    ld (sun_b_ptr), hl
    xor a
    ld (sun_b_skip_cnt), a
    ret


; Computes subtile pointer HL & active flag A (0/1) for (sun_b_sx, sun_b_sy)
sun_calc_subtile_ptr:
    ; dx2 = sx*2 - 63 (signed), dy2 = sy*2 - 47 (signed); instant bounding-box reject if |dx2|>36 or |dy2|>36!
    ld a, (sun_b_sx)
    add a, a
    sub 63
    ld (sun_b_dx2), a
    bit 7, a
    jr z, sun_csp_dxp
    neg
sun_csp_dxp:
    cp SUN_R_MAX2 + 1
    jr nc, sun_csp_black
    ld h, SUN_SQ_LO >> 8
    ld l, a
    ld e, (hl)
    inc h
    ld d, (hl)                  ; DE = dx2^2 (O(1) lookup!)
    ld a, (sun_b_sy)
    add a, a
    sub 47
    ld (sun_b_dy2), a
    bit 7, a
    jr z, sun_csp_dyp
    neg
sun_csp_dyp:
    cp SUN_R_MAX2 + 1
    jr nc, sun_csp_black
    ld h, SUN_SQ_LO >> 8
    ld l, a
    ld c, (hl)
    inc h
    ld h, (hl)
    ld l, c                     ; HL = dy2^2 (O(1) lookup!)
    add hl, de                  ; HL = r2 = dx2^2 + dy2^2

    ; Check r2 <= SUN_R_SUN2_SQ (484)?
    push hl
        ld de, SUN_R_SUN2_SQ + 1
        or a
        sbc hl, de
    pop hl
    jr c, sun_csp_sphere

    ; Check r2 <= SUN_R_MAX2_SQ (1296)?
    push hl
        ld de, SUN_R_MAX2_SQ + 1
        or a
        sbc hl, de
    pop hl
    jp c, sun_csp_corona

sun_csp_black:
    ; Outside corona -> black space!
    ld hl, sun_space_zero
    xor a
    ret

sun_csp_sphere:
    ; Inside 3D Rotating Tilted Sphere!
    ; nz2 = isqrt(484 - r2) in 0..22 -> O(1) lookup in SUN_ISQRT_LUT (#D000)!
    ex de, hl
    ld hl, SUN_R_SUN2_SQ
    or a
    sbc hl, de
    ld a, h
    add a, SUN_ISQRT_LUT >> 8
    ld h, a
    ld a, (hl)                  ; A = nz2 (0..22) in 22 T!
    ld (sun_b_tmp1), a          ; save nz2

    ; 20-deg axial tilt: cos(20)~=240/256 (u - u>>4), sin(20)~=88/256 (u>>2 + u>>4 + u>>5)
    ; rx2 = (dx2*240 + dy2*88) >> 8 -> (sun_b_u)
    ld a, (sun_b_dx2)
    call sun_mul240_s8
    ld c, a
    ld a, (sun_b_dy2)
    call sun_mul88_s8
    add a, c
    ld (sun_b_u), a

    ; ry2 = (-dx2*88 + dy2*240) >> 8 -> E
    ld a, (sun_b_dx2)
    neg
    call sun_mul88_s8
    ld c, a
    ld a, (sun_b_dy2)
    call sun_mul240_s8
    add a, c
    ld e, a                     ; E = ry2 (signed -22..+22)

    ; u_front = (atan64(nz2, rx2) + 16) & 63, clamped to 0..31!
    push de
        ld a, (sun_b_tmp1)
        ld b, a                 ; B = nz2 (>= 0)
        ld a, (sun_b_u)
        ld c, a                 ; C = rx2 (signed -22..+22!)
        call sun_atan64         ; A = -16..+16 mod 64
        add a, 16
        and #3f
        cp 32
        jr c, sun_csp_uok
        ld a, 31
sun_csp_uok:
        ld (sun_b_u), a         ; u_front (0..31)
    pop de

    ; v = 8 + (asin(|ry2|*127/23) >> 2) if ry2>=0 else 7 - (...) -> 0..15!
    ld a, e
    ld c, a                     ; save sign in C
    bit 7, a
    jr z, sun_csp_ryp
    neg
sun_csp_ryp:
    ; |ry2| * 127 // 23 -> approx |ry2| * 5 + (|ry2| >> 1), capped at 127!
    ld b, a
    add a, a
    add a, a
    add a, b                    ; *5
    srl b
    add a, b                    ; *5.5 (23 * 5.5 = 126.5 -> spot on!)
    cp 128
    jr c, sun_csp_ayok
    ld a, 127
sun_csp_ayok:
    ld hl, sun_asin_rom
    ADD_HL_A
    ld a, (hl)                  ; la in 0..32
    srl a
    srl a                       ; la >> 2 (0..8)
    bit 7, c
    jr nz, sun_csp_vneg
    add a, 8
    cp 16
    jr c, sun_csp_vok
    ld a, 15
    jr sun_csp_vok
sun_csp_vneg:
    ld b, a
    ld a, 7
    sub b
    bit 7, a
    jr z, sun_csp_vok
    xor a
sun_csp_vok:
    ; ptr = sun_sphere_frame + (v << 5) + u_front
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl                  ; v * 32
    ld a, (sun_b_u)
    ADD_HL_A
    ld bc, sun_sphere_frame
    add hl, bc
    ld a, 1
    ret

sun_csp_corona:
    ; Inside 360-deg Roaring Flame Corona: r = isqrt(r2) in 22..36 -> O(1) SUN_ISQRT_LUT lookup!
    ld a, h
    add a, SUN_ISQRT_LUT >> 8
    ld h, a
    ld a, (hl)                  ; A = isqrt(r2) in 22..36 in 22 T!
    sub SUN_R_SUN2              ; dist = 0..14
    ld hl, sun_dist_to_ring
    ADD_HL_A
    ld a, (hl)                  ; rad = 0..5
    ld (sun_b_v), a

    ld a, (sun_b_dx2)
    ld b, a
    ld a, (sun_b_dy2)
    ld c, a
    call sun_atan64             ; A = ang (0..63)
    ld (sun_b_u), a

    ; ptr = sun_corona_frame + (rad << 6) + ang
    ld a, (sun_b_v)
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl                  ; rad * 64
    ld a, (sun_b_u)
    ADD_HL_A
    ld bc, sun_corona_frame
    add hl, bc
    ld a, 1
    ret


;-----------------------------------------------
; Boot-time Integer Math Helpers:
;   sun_sq_u8: HL = A * A (unsigned 8-bit)
;   sun_mul_u8: HL = D * E (unsigned 8-bit)
;   sun_muls8_u8_hi: A = (signed A * unsigned B) >> 8
;   sun_atan64: A = atan2(signed C=dy, signed B=dx) in 0..63
sun_sq_u8:
    ld d, a
    ld e, a
sun_mul_u8:
    jp sun_mul_u8_clean

; Fast symmetric signed shift-add helpers for 20-deg axial tilt (preserves C):
;   sun_mul240_s8: A ~= (signed A * 240) >> 8   (u - u>>4)
;   sun_mul88_s8 : A ~= (signed A * 88)  >> 8   (u>>2 + u>>4 + u>>5)
sun_mul240_s8:
    bit 7, a
    jr z, sun_m240_u
    neg
    call sun_m240_u
    neg
    ret
sun_m240_u:
    ld b, a
    rrca
    rrca
    rrca
    rrca
    and #0f
    ld d, a
    ld a, b
    sub d
    ret

sun_mul88_s8:
    bit 7, a
    jr z, sun_m88_u
    neg
    call sun_m88_u
    neg
    ret
sun_m88_u:
    srl a
    srl a                       ; u >> 2
    ld b, a
    srl a
    srl a                       ; u >> 4
    ld d, a
    srl a                       ; u >> 5
    add a, d
    add a, b
    ret


; Clean 8x8 -> 16 unsigned multiply: HL = D * E (preserves C!)
sun_mul_u8_clean:
    ld hl, 0
    ld a, d
    ld d, 0
    ld b, 8
sun_muc_lp:
    add hl, hl
    rla
    jr nc, sun_muc_sk
    add hl, de
sun_muc_sk:
    djnz sun_muc_lp
    ret

; Integer atan2(dy=C signed, dx=B signed) -> A in 0..63
sun_atan64:
    ld a, b
    or c
    ret z
    ; Save signs of dx (B) & dy (C) in stack
    push bc
        ; ax = |B| -> D, ay = |C| -> E
        ld a, b
        bit 7, a
        jr z, sun_at_bxp
        neg
sun_at_bxp:
        ld d, a
        ld a, c
        bit 7, a
        jr z, sun_at_cyp
        neg
sun_at_cyp:
        ld e, a
        ; Compare ax (D) vs ay (E)
        ld a, d
        cp e
        jr c, sun_at_steep
        ; Shallow: idx = (ay * 16) / ax (0..16) -> a = atan17[idx]
        ld a, e
        ld b, d
        call sun_div16_u8       ; A = (A * 16) / B
        ld hl, sun_atan17_rom
        ADD_HL_A
        ld a, (hl)              ; 0..8
        jr sun_at_quad
sun_at_steep:
        ; Steep: idx = (ax * 16) / ay -> a = 16 - atan17[idx]
        ld a, d
        ld b, e
        call sun_div16_u8
        ld hl, sun_atan17_rom
        ADD_HL_A
        ld b, (hl)
        ld a, 16
        sub b                   ; 8..16
sun_at_quad:
        ld d, a                 ; D = Q1 angle (0..16)
    pop bc                      ; B = signed dx, C = signed dy
    bit 7, b
    jr nz, sun_at_dxneg
    bit 7, c
    jr nz, sun_at_q4
    ; Q1 (dx>=0, dy>=0): a
    ld a, d
    and #3f
    ret
sun_at_q4:
    ; Q4 (dx>=0, dy<0): (64 - a) & 63
    ld a, 64
    sub d
    and #3f
    ret
sun_at_dxneg:
    bit 7, c
    jr nz, sun_at_q3
    ; Q2 (dx<0, dy>=0): (32 - a) & 63
    ld a, 32
    sub d
    and #3f
    ret
sun_at_q3:
    ; Q3 (dx<0, dy<0): (32 + a) & 63
    ld a, 32
    add a, d
    and #3f
    ret

; Fast unrolled 4-step restoring binary division: (A * 16) / B -> A in 0..16 (0 <= A <= B <= 64)
sun_div16_u8:
    cp b
    jr nz, sun_d16_bin
    ld a, 16
    ret
sun_d16_bin:
    ld c, 0
    rept 4
        sla c
        add a, a                ; rem <<= 1 (max 2*63 = 126 < 256!)
        cp b
        jr c, $+4
        sub b
        inc c
    endm
    ld a, c
    ret


;===============================================================================
; REAL-TIME PER-FRAME 4-STAGE RENDERER (~90k T -> 100% LOCKED 30 FPS NTSC / 25 FPS PAL!)
;===============================================================================

;-----------------------------------------------
; Boot: Pre-seed 12 embers in linear-walk 6-byte records in sun_ember_xy (72 B)
; Format per ember (6 B): +0=phase, +1=base_ang, +2=vx, +3=x, +4=vy, +5=y (ZERO dec hl!)
sun_init_embers:
    ld ix, sun_spr_cfg          ; 12 ember configs
    ld iy, sun_ember_xy
    ld b, 12
sun_ie_lp:
    push bc
        ld e, (ix + 0)          ; base_ang (0..255)
        ld c, (ix + 1)          ; initial life / phase_off (0..63)
        ld (iy + 0), c          ; +0: phase_off
        ld (iy + 1), e          ; +1: base_ang
        ; r = 44 + life
        ld a, c
        add a, 44
        ld d, a
        ; x = 120 + (cos(E) * r) >> 7
        ld a, e
        add a, 64
        ld h, sun_sin_ram >> 8
        ld l, a
        ld a, (hl)
        push de
            ld b, d
            call sun_mul7_s8_hi
            add a, 120
            ld (iy + 3), a      ; +3: x_pos
        pop de
        ; y = 87 + (sin(E) * r) >> 7
        ld h, sun_sin_ram >> 8
        ld l, e
        ld a, (hl)
        push de
            ld b, d
            call sun_mul7_s8_hi
            add a, 87
            ld (iy + 5), a      ; +5: y_pos
        pop de
        ; vx = cos(E) >> 6, vy = sin(E) >> 6
        ld a, e
        add a, 64
        ld h, sun_sin_ram >> 8
        ld l, a
        ld a, (hl)
        sra a
        sra a
        sra a
        sra a
        sra a
        sra a
        ld (iy + 2), a          ; +2: vx
        ld l, e
        ld a, (hl)
        sra a
        sra a
        sra a
        sra a
        sra a
        sra a
        ld (iy + 4), a          ; +4: vy
        ld bc, 4
        add ix, bc
        ld bc, 6
        add iy, bc
    pop bc
    djnz sun_ie_lp
    ret


;-----------------------------------------------
; Boot: Initialize 15 permanent-tile 8.8 parallax star lanes (30 stars) + per-third Color Tables!
sun_init_lanes:
    ld ix, sun_lanes_rom
    ld iy, sun_lane_ram
    ld c, 0                     ; third = 0..2
sun_il_third:
    ld b, 0                     ; lane_in_third = 0..4 (tid = 241 + B)
sun_il_lane:
    push bc
        ; Initialize sun_lane_ram (8 B): x_lo=0, x_hi=x0, old_pat=#FF, tx0=#FF, ty0=0, tx1=#FF, ty1=0, dxt
        xor a
        ld (iy + 0), a          ; x_lo
        ld a, (ix + 0)
        ld (iy + 1), a          ; x_hi = x0_hi
        ld a, #ff
        ld (iy + 2), a          ; old_pat_lo = none
        ld (iy + 3), a          ; old_tx0 = none
        xor a
        ld (iy + 4), a          ; old_ty0
        ld a, #ff
        ld (iy + 5), a          ; old_tx1 = none
        xor a
        ld (iy + 6), a          ; old_ty1
        ld a, (ix + 4)
        ld (iy + 7), a          ; dx_tiles (11..19)

        ; Paint permanent star color into Color Table Bank `C` at tile `241 + B`!
        ; VRAM addr = #2000 + C*#0800 + (241 + B)*8
        ld a, 241
        add a, b
        ld l, a
        ld h, 0
        add hl, hl
        add hl, hl
        add hl, hl              ; (241+B)*8 (#0788..#07A8)
        ld a, c
        add a, a
        add a, a
        add a, a
        add a, #20              ; #20, #28, or #30
        add a, h
        ld h, a
        call vdp_set_write_addr
        ld a, (ix + 5)          ; lane permanent color byte (#F1/#71/#B1/#51/#41)
        ld d, 8
sun_il_clr8:
        out (VDP_DATA), a
        dec d
        jr nz, sun_il_clr8

        ; Mark sun_orb_bob = #7F so Frame 0 sees bob != bob_prev and writes all 15 initial patterns!
        ld a, #7f
        ld (sun_orb_bob), a
        ld de, 6
        add ix, de
        ld de, 8
        add iy, de
    pop bc
    inc b
    ld a, b
    cp 4                        ; 4 lanes per third (tids 241..244 -> 24 stars!)
    jp nz, sun_il_lane
    inc c
    ld a, c
    cp 3
    jp nz, sun_il_third
    ret


;-----------------------------------------------
; Stage 4: Ultra-Fast Zero-IX/IY 30-Star 3-Depth Parallax Orbital Camera (~4,500 T!)
;   - 15 non-overlapping vertical lanes (2 stars/lane = 30 crisp 1x1-px stars @ FULL 30 FPS!)
;   - Exact 8.8 fixed-point horizontal parallax (-1.00 / -0.625 / -0.3125 px/frame)
;   - Smooth inclined 3D orbital vertical wave (+-8 px bob, strictly max|dx|<=1, max|dy|<=1!)
;   - Skips VBlank pattern writes when neither x nor bob changed (~40% fewer VDP writes!)
;   - Uses HL (sun_lane_ram) & DE (sun_lanes_rom) linearly -> ZERO IX/IY penalty!
