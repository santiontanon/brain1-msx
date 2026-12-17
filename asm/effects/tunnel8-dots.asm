;===============================================
; Inlined Miss-First Dot Handlers (EXX active, A=y, A'=x, C=next_tile!)
; 78% of dots allocate a new tile -> MISS falls through inline (ZERO call/ret/jr!)
;===============================================

; --- 1x1 HANDLER (UNOCCLUDED RING 0 & OCCLUDED RINGS 1..7) ---
t8_unocc_1x1:
    ld e, a
    ex af, af'
    ld d, a
    jr t8_o1_vis

t8_occ_1x1:
    ld e, a                     ; E = y (0..191)
    rrca
    rrca
    and #3f
    ld l, a
    ld h, t8_ap_l >> 8
    ex af, af'
    ld d, a                     ; D = x (0..255)
    cp (hl)
    jr c, t8_o1_exit
    inc h
    ld a, (hl)
    cp d
    jr c, t8_o1_exit

t8_o1_vis:
    ld h, t8_y_nam_lo >> 8
    ld l, e
    ld a, (hl)
    inc h
    ld b, (hl)
    inc h
    ld l, d
    or (hl)
    ld l, a
    ld h, b                     ; HL = namtbl_buf cell ptr
    ld a, (hl)                  ;  7 T: tid
    or a                        ;  4 T: empty? (78% miss falls through!)
    jr nz, t8_o1_got_tid        ;  7 T (miss) / 12 T (hit)
    ld a, c                     ;  4 T: next_tile in C!
    or a                        ;  4 T: 255-tile pool full?
    jr z, t8_o1_exit            ;  7 T
    ld (hl), a                  ;  7 T: allocate new tile!
    inc c                       ;  4 T: next_tile++
t8_o1_got_tid:
    ld l, a                     ;  4 T: L = tid
    ld h, t8_pat_lo_lut >> 8    ;  7 T
    ld a, e                     ;  4 T
    and 7                       ;  7 T: dy
    or (hl)                     ;  7 T
    dec h                       ;  4 T
    ld h, (hl)                  ;  7 T
    ld l, a                     ;  4 T: HL = pat_buf[tid*8 + dy]
    ld e, d
    ld d, t8_bitmask_1 >> 8
    ld a, (de)
    or (hl)
    ld (hl), a
t8_o1_exit:
    exx
    jp T8_DR_RET


; --- 3x3 SOLID SQUARE HANDLER (UNOCCLUDED RING 0 & OCCLUDED RINGS 1..7) ---
t8_unocc_3x3:
    ld e, a
    ex af, af'
    ld d, a
    jr t8_o33_vis

t8_occ_3x3:
    ld e, a
    rrca
    rrca
    and #3f
    ld l, a
    ld h, t8_ap_l >> 8
    ex af, af'
    ld d, a
    cp (hl)
    jr c, t8_o33_exit
    inc h
    ld a, (hl)
    cp d
    jr c, t8_o33_exit

t8_o33_vis:
    ld h, t8_y_nam_lo >> 8
    ld l, e
    ld a, (hl)
    inc h
    ld b, (hl)
    inc h
    ld l, d
    or (hl)
    ld l, a
    ld h, b                     ; HL = namtbl_buf cell ptr
    ld a, d
    and 7
    cp 6
    jr nc, t8_o33_cross
    ld a, e
    and 7
    cp 6
    jr nc, t8_o33_cross
    ld b, a                     ; B = dy (0..5)
    ld a, (hl)
    or a
    jr nz, t8_o33_got
    ld a, c
    or a
    jr z, t8_o33_exit
    ld (hl), a
    inc c
t8_o33_got:
    ld l, a
    ld h, t8_pat_lo_lut >> 8
    ld a, b                     ; dy (0..5)
    or (hl)
    dec h
    ld h, (hl)
    ld l, a
    ld e, d
    ld d, t8_bitmask_3 >> 8
    ld a, (de)
    ld b, a
    or (hl)
    ld (hl), a
    inc l
    ld a, (hl)
    or b
    ld (hl), a
    inc l
    ld a, (hl)
    or b
    ld (hl), a
t8_o33_exit:
    exx
    jp T8_DR_RET

t8_o33_cross:
    call t8_plot_3x3_cross
    exx
    jp T8_DR_RET


; Shared 3x3 boundary-crossing helper (HL = namtbl ptr, D = x, E = y, C = next_tile)
t8_plot_3x3_cross:
    push hl
        ld h, t8_bitmask_3 >> 8
        ld l, d
        ld b, (hl)              ; B = left-tile 3-px mask
    pop hl
    push hl
        ld a, e                 ; A = y (0..191)
        call t8_col3_mask       ; preserves D, E; updates C!
    pop hl
    ld a, d
    cp 248
    ret nc                      ; col 31 -> right tile would wrap!
    and 7
    cp 6
    ret c                       ; dx <= 5 -> vertical-only cross, DONE!
    ld b, #80                   ; dx == 6 -> right mask = #80
    jr z, t8_p33c_r
    ld b, #c0                   ; dx == 7 -> right mask = #C0
t8_p33c_r:
    inc hl
    ld a, e
    ; fall through into t8_col3_mask!

; Plots 3 vertical pixels (y, y+1, y+2 clamped <= 191) with mask B at HL = namtbl_buf[y, col]
; Preserves D, E; updates C = next_tile!
t8_col3_mask:
    push af                     ; save y (0..191)
    and 7
    cp 6
    jr nc, t8_c3_split
    call t8_ntp_c               ; dy = 0..5 -> all 3 rows inside ONE tile!
    jr c, t8_c3_pop_ret
    ld a, (hl)
    or b
    ld (hl), a
    inc l
    ld a, (hl)
    or b
    ld (hl), a
    inc l
    ld a, (hl)
    or b
    ld (hl), a
t8_c3_pop_ret:
    pop af
    ret

t8_c3_split:
    cp 7
    jr z, t8_c3_dy7
    ; dy == 6: rows 6 & 7 in HL, row 0 in HL+32 (if y < 190!)
    push hl
        call t8_ntp_c
        jr c, t8_c3_6s
        ld a, (hl)
        or b
        ld (hl), a
        inc l
        ld a, (hl)
        or b
        ld (hl), a
t8_c3_6s:
    pop hl
    pop af                      ; A = y
    cp 190
    ret nc
    ld a, l
    add a, 32
    ld l, a
    jr nc, t8_c3_6nc
    inc h
t8_c3_6nc:
    xor a
    call t8_ntp_c
    ret c
    ld a, (hl)
    or b
    ld (hl), a
    ret

t8_c3_dy7:
    ; dy == 7: row 7 in HL, rows 0 & 1 in HL+32 (if y < 191!)
    push hl
        call t8_ntp_c
        jr c, t8_c3_7s
        ld a, (hl)
        or b
        ld (hl), a
t8_c3_7s:
    pop hl
    pop af                      ; A = y
    cp 191
    ret nc
    ld a, l
    add a, 32
    ld l, a
    jr nc, t8_c3_7nc
    inc h
t8_c3_7nc:
    xor a
    call t8_ntp_c
    ret c
    ld a, (hl)
    or b
    ld (hl), a
    inc l
    ld a, (hl)
    or b
    ld (hl), a
    ret


; --- 2x2 HANDLER (UNOCCLUDED RING 0 & OCCLUDED RINGS 1..7, FAST X7 & Y7 CROSS!) ---
t8_unocc_2x2:
    ld e, a
    ex af, af'
    ld d, a
    jr t8_o3_vis

t8_occ_2x2:
    ld e, a
    rrca
    rrca
    and #3f
    ld l, a
    ld h, t8_ap_l >> 8
    ex af, af'
    ld d, a
    cp (hl)
    jr c, t8_o3_exit
    inc h
    ld a, (hl)
    cp d
    jr c, t8_o3_exit

t8_o3_vis:
    ld h, t8_y_nam_lo >> 8
    ld l, e
    ld a, (hl)
    inc h
    ld b, (hl)
    inc h
    ld l, d
    or (hl)
    ld l, a
    ld h, b                     ; HL = namtbl_buf cell ptr
    ld a, d
    and 7
    cp 7
    jr z, t8_o3_x7              ; right-edge cross (1/8)
    ld a, e
    and 7                       ; A = dy (computed ONCE!)
    cp 7
    jr z, t8_o3_y7              ; vertical-only cross (7/64)
    ld b, a                     ; B = dy (0..6)
    ld a, (hl)                  ;  7 T: tid
    or a                        ;  4 T: empty? (78% miss!)
    jr nz, t8_o3_got_tid        ;  7/12 T
    ld a, c                     ;  4 T: next_tile
    or a                        ;  4 T
    jr z, t8_o3_exit            ;  7 T
    ld (hl), a                  ;  7 T
    inc c                       ;  4 T
t8_o3_got_tid:
    ld l, a
    ld h, t8_pat_lo_lut >> 8
    ld a, b                     ; dy
    or (hl)
    dec h
    ld h, (hl)
    ld l, a
    ld e, d
    ld d, t8_bitmask_2 >> 8
    ld a, (de)
    ld b, a
    or (hl)
    ld (hl), a
    inc l
    ld a, (hl)
    or b
    ld (hl), a
t8_o3_exit:
    exx
    jp T8_DR_RET

t8_o3_y7:
    ; Vertical-only cross (dx != 7, dy == 7): mask looked up ONCE in B!
    push hl
        ld h, t8_bitmask_2 >> 8
        ld l, d
        ld b, (hl)              ; B = bitmask_2[x]
    pop hl
    push hl
        ld a, 7
        call t8_ntp_c
        jr c, t8_o3_y7_s1
        ld a, (hl)
        or b
        ld (hl), a
t8_o3_y7_s1:
    pop hl
    ld a, e
    cp 191
    jr nc, t8_o3_exit
    ld a, l
    add a, 32
    ld l, a
    jr nc, t8_o3_y7_nc
    inc h
t8_o3_y7_nc:
    xor a                       ; dy = 0
    call t8_ntp_c
    jr c, t8_o3_exit
    ld a, (hl)
    or b
    ld (hl), a
    exx
    jp T8_DR_RET

t8_o3_x7:
    ; Horizontal cross (dx == 7): check rare 1/64 4-tile corner (dy == 7)
    ld a, e
    and 7
    cp 7
    jr z, t8_o3_xy7
    ; Fast 2-tile cross (dy = 0..6): only 2 tile lookups (NOT 4!), ZERO namtbl recompute!
    ld b, a                     ; B = dy
    push hl
        call t8_ntp_c
        jr c, t8_o3_x7_s1
        ld a, (hl)
        or #01
        ld (hl), a
        inc l
        ld a, (hl)
        or #01
        ld (hl), a
t8_o3_x7_s1:
    pop hl
    ld a, d
    cp 255
    jr z, t8_o3_exit
    inc hl
    ld a, b
    call t8_ntp_c
    jr c, t8_o3_exit
    ld a, (hl)
    or #80
    ld (hl), a
    inc l
    ld a, (hl)
    or #80
    ld (hl), a
    exx
    jp T8_DR_RET

t8_o3_xy7:
    ; Rare 1/64 4-tile corner (dx == 7 AND dy == 7): HL, HL+1, HL+32, HL+33 directly!
    push hl
        ld a, 7
        call t8_ntp_c
        jr c, t8_xy7_s1
        ld a, (hl)
        or #01
        ld (hl), a
t8_xy7_s1:
    pop hl
    ld a, d
    cp 255
    jr z, t8_xy7_bot
    push hl
        inc hl
        ld a, 7
        call t8_ntp_c
        jr c, t8_xy7_s2
        ld a, (hl)
        or #80
        ld (hl), a
t8_xy7_s2:
    pop hl
t8_xy7_bot:
    ld a, e
    cp 191
    jr nc, t8_xy7_exit
    ld a, l
    add a, 32
    ld l, a
    jr nc, t8_xy7_nc
    inc h
t8_xy7_nc:
    push hl
        xor a
        call t8_ntp_c
        jr c, t8_xy7_s3
        ld a, (hl)
        or #01
        ld (hl), a
t8_xy7_s3:
    pop hl
    ld a, d
    cp 255
    jr z, t8_xy7_exit
    inc hl
    xor a
    call t8_ntp_c
    jr c, t8_xy7_exit
    ld a, (hl)
    or #80
    ld (hl), a
t8_xy7_exit:
    exx
    jp T8_DR_RET


; Ultra-fast register-based tile resolver for boundary crosses (C = next_tile, A = dy!)
; Output: Carry = 0 & HL = pat_buf ptr (C incremented if allocated); Carry = 1 if full!
; Preserves: B, D, E!
t8_ntp_c:
    ex af, af'                  ;  4 T: save dy in A'
    ld a, (hl)                  ;  7 T: tid
    or a                        ;  4 T
    jr nz, t8_ntpc_got          ;  7/12 T
    ld a, c                     ;  4 T: next_tile
    or a                        ;  4 T
    jr z, t8_ntpc_full          ;  7 T
    ld (hl), a                  ;  7 T
    inc c                       ;  4 T
t8_ntpc_got:
    ld l, a                     ;  4 T
    ld h, t8_pat_lo_lut >> 8    ;  7 T
    ex af, af'                  ;  4 T: restore dy
    or (hl)                     ;  7 T (clears Carry!)
    dec h                       ;  4 T
    ld h, (hl)                  ;  7 T
    ld l, a                     ;  4 T
    ret                         ; 10 T
t8_ntpc_full:
    scf
    ret


;===============================================
; Shared-Y Dual-Dot Pair Plotters for 4-Way Symmetric On-Screen Rings!
; Input:  A = y (0..191), D = xR, E = xL (xL <= xR), C = next_tile
; Output: C updated; may clobber A, B, D, E, H, L, A'
;===============================================

; --- SHARED-Y 1x1 DUAL-DOT PLOTTER ---
t8_pair_1x1:
    ld b, a                     ; save y in B
    rrca
    rrca
    and #3f
    ld l, a                     ; L = y >> 2
    ld a, b
    ex af, af'                  ; A' = y!
    ld h, t8_ap_r >> 8
    ld a, (hl)                  ; ap_r[k] (0 if closed)
    cp e                        ; ap_r < xL? -> BOTH culled!
    ret c
    ld b, a                     ; B = ap_r[k]
    dec h                       ; H = ap_l >> 8
    ld a, d                     ; xR
    cp (hl)                     ; xR < ap_l? -> BOTH culled!
    ret c
    ld a, e                     ; xL
    cp (hl)                     ; xL < ap_l?
    jr c, t8_p1_chk_xr
    ld a, b                     ; ap_r
    cp d                        ; ap_r < xR?
    jr c, t8_p1_only_xl

    ; === BOTH xL AND xR VISIBLE ON SAME SCANLINE y! ===
    ex af, af'                  ; A = y
    ld l, a
    ld h, t8_y_nam_lo >> 8
    ld b, (hl)                  ; B = y_nam_lo[y] (SHARED!)
    inc h
    ld a, (hl)                  ; A = y_nam_hi[y] (SHARED!)
    ld (t8_m0), a
    ld a, l
    and 7
    ld (t8_m1), a               ; dy = y & 7 (SHARED!)
    ld a, d
    ex af, af'                  ; A' = xR (D is now free!)
    ; Dot 1: xL (E)
    ld h, t8_x_col >> 8
    ld l, e
    ld a, (hl)
    or b
    ld l, a
    ld a, (t8_m0)
    ld h, a
    ld a, (hl)
    or a
    jr nz, t8_p1a_got
    ld a, c
    or a
    jr z, t8_p1_do_xr
    ld (hl), a
    inc c
t8_p1a_got:
    ld l, a
    ld h, t8_pat_lo_lut >> 8
    ld a, (t8_m1)
    or (hl)
    dec h
    ld h, (hl)
    ld l, a
    ld d, t8_bitmask_1 >> 8
    ld a, (de)
    or (hl)
    ld (hl), a
t8_p1_do_xr:
    ; Dot 2: xR (A')
    ex af, af'
    ld e, a
    ld h, t8_x_col >> 8
    ld l, e
    ld a, (hl)
    or b
    ld l, a
    ld a, (t8_m0)
    ld h, a
    ld a, (hl)
    or a
    jr nz, t8_p1b_got
    ld a, c
    or a
    ret z
    ld (hl), a
    inc c
t8_p1b_got:
    ld l, a
    ld h, t8_pat_lo_lut >> 8
    ld a, (t8_m1)
    or (hl)
    dec h
    ld h, (hl)
    ld l, a
    ld d, t8_bitmask_1 >> 8
    ld a, (de)
    or (hl)
    ld (hl), a
    ret

t8_p1_chk_xr:
    ld a, b
    cp d
    ret c
    ld e, d
t8_p1_only_xl:                  ; E = visible x, A' = y
    ex af, af'
    ld d, a                     ; D = y
    ld l, a
    ld h, t8_y_nam_lo >> 8
    ld a, (hl)
    inc h
    ld b, (hl)
    inc h
    ld l, e
    or (hl)
    ld l, a
    ld h, b
    ld a, (hl)
    or a
    jr nz, t8_p1s_got
    ld a, c
    or a
    ret z
    ld (hl), a
    inc c
t8_p1s_got:
    ld l, a
    ld h, t8_pat_lo_lut >> 8
    ld a, d
    and 7
    or (hl)
    dec h
    ld h, (hl)
    ld l, a
    ld d, t8_bitmask_1 >> 8
    ld a, (de)
    or (hl)
    ld (hl), a
    ret


; --- SHARED-Y 3x3 SOLID SQUARE DUAL-DOT PLOTTER ---
t8_pair_3x3:
    ld b, a
    rrca
    rrca
    and #3f
    ld l, a
    ld a, b
    ex af, af'
    ld h, t8_ap_r >> 8
    ld a, (hl)
    cp e
    ret c
    ld b, a
    dec h
    ld a, d
    cp (hl)
    ret c
    ld a, e
    cp (hl)
    jr c, t8_p33_chk_xr
    ld a, b
    cp d
    jr c, t8_p33_only_xl
    ; Both xL and xR visible!
    ex af, af'
    ld (t8_m2), a               ; save y (for boundary crossing!)
    ld l, a
    ld h, t8_y_nam_lo >> 8
    ld b, (hl)
    inc h
    ld a, (hl)
    ld (t8_m0), a
    ld a, l
    and 7
    ld (t8_m1), a
    push de
        call t8_dot33_sub       ; plots E = xL (preserves B = y_nam_lo!)
    pop de
    ld e, d
    jr t8_dot33_sub

t8_p33_chk_xr:
    ld a, b
    cp d
    ret c
    ld e, d
t8_p33_only_xl:
    ex af, af'
    ld (t8_m2), a
    ld l, a
    ld h, t8_y_nam_lo >> 8
    ld b, (hl)
    inc h
    ld a, (hl)
    ld (t8_m0), a
    ld a, l
    and 7
    ld (t8_m1), a
t8_dot33_sub:
    ld h, t8_x_col >> 8
    ld l, e
    ld a, (hl)
    or b
    ld l, a
    ld a, (t8_m0)
    ld h, a
    ld a, e
    and 7
    cp 6
    jr nc, t8_d33_cross
    ld a, (t8_m1)
    cp 6
    jr nc, t8_d33_cross
    ld a, (hl)
    or a
    jr nz, t8_d33_got
    ld a, c
    or a
    ret z
    ld (hl), a
    inc c
t8_d33_got:
    ld l, a
    ld h, t8_pat_lo_lut >> 8
    ld a, (t8_m1)
    or (hl)
    dec h
    ld h, (hl)
    ld l, a
    ld d, t8_bitmask_3 >> 8
    ld a, (de)
    ld d, a                     ; save mask in D (preserves B = y_nam_lo!)
    or (hl)
    ld (hl), a
    inc l
    ld a, (hl)
    or d
    ld (hl), a
    inc l
    ld a, (hl)
    or d
    ld (hl), a
    ret

t8_d33_cross:
    ld a, b                     ; preserve B = y_nam_lo WITHOUT touching C (next_tile!)
    push af
        ld d, e                 ; D = x
        ld a, (t8_m2)
        ld e, a                 ; E = y
        call t8_plot_3x3_cross
    pop af
    ld b, a
    ret


; --- SHARED-Y 2x2 DUAL-DOT PLOTTER ---
t8_pair_2x2:
    ld b, a
    rrca
    rrca
    and #3f
    ld l, a
    ld a, b
    ex af, af'
    ld h, t8_ap_r >> 8
    ld a, (hl)
    cp e
    ret c
    ld b, a
    dec h
    ld a, d
    cp (hl)
    ret c
    ld a, e
    cp (hl)
    jr c, t8_p3_chk_xr
    ld a, b
    cp d
    jr c, t8_p3_only_xl
    ; Both xL and xR visible!
    ex af, af'
    ld (t8_m2), a               ; save y (only read if dy == 7!)
    ld l, a
    ld h, t8_y_nam_lo >> 8
    ld b, (hl)
    inc h
    ld a, (hl)
    ld (t8_m0), a
    ld a, l
    and 7
    ld (t8_m1), a
    push de
        call t8_dot22_sub       ; plots E = xL (preserves B!)
    pop de
    ld e, d
    jr t8_dot22_sub

t8_p3_chk_xr:
    ld a, b
    cp d
    ret c
    ld e, d
t8_p3_only_xl:
    ex af, af'
    ld (t8_m2), a
    ld l, a
    ld h, t8_y_nam_lo >> 8
    ld b, (hl)
    inc h
    ld a, (hl)
    ld (t8_m0), a
    ld a, l
    and 7
    ld (t8_m1), a
t8_dot22_sub:
    ld h, t8_x_col >> 8
    ld l, e
    ld a, (hl)
    or b
    ld l, a
    ld a, (t8_m0)
    ld h, a
    ld a, e
    and 7
    cp 7
    jr z, t8_d22_x7
    ld a, (t8_m1)
    cp 7
    jr z, t8_d22_y7
    ld a, (hl)
    or a
    jr nz, t8_d22_got
    ld a, c
    or a
    ret z
    ld (hl), a
    inc c
t8_d22_got:
    ld l, a
    ld h, t8_pat_lo_lut >> 8
    ld a, (t8_m1)
    or (hl)
    dec h
    ld h, (hl)
    ld l, a
    ld d, t8_bitmask_2 >> 8
    ld a, (de)
    ld d, a                     ; save mask in D (preserves B = y_nam_lo!)
    or (hl)
    ld (hl), a
    inc l
    ld a, (hl)
    or d
    ld (hl), a
    ret

t8_d22_y7:
    push hl
        ld d, t8_bitmask_2 >> 8
        ld a, (de)
        ld d, a                 ; D = mask (preserves B!)
        ld a, 7
        call t8_ntp_c
        jr c, t8_d22y_s1
        ld a, (hl)
        or d
        ld (hl), a
t8_d22y_s1:
    pop hl
    ld a, (t8_m2)
    cp 191
    ret nc
    ld a, l
    add a, 32
    ld l, a
    jr nc, t8_d22y_nc
    inc h
t8_d22y_nc:
    xor a
    call t8_ntp_c
    ret c
    ld a, (hl)
    or d
    ld (hl), a
    ret

t8_d22_x7:
    ld a, (t8_m1)
    cp 7
    jr z, t8_d22_xy7
    push hl
        call t8_ntp_c
        jr c, t8_d22x_s1
        ld a, (hl)
        or #01
        ld (hl), a
        inc l
        ld a, (hl)
        or #01
        ld (hl), a
t8_d22x_s1:
    pop hl
    ld a, e
    cp 255
    ret z
    inc hl
    ld a, (t8_m1)
    call t8_ntp_c
    ret c
    ld a, (hl)
    or #80
    ld (hl), a
    inc l
    ld a, (hl)
    or #80
    ld (hl), a
    ret

t8_d22_xy7:
    push hl
        ld a, 7
        call t8_ntp_c
        jr c, t8_d22xy_s1
        ld a, (hl)
        or #01
        ld (hl), a
t8_d22xy_s1:
    pop hl
    ld a, e
    cp 255
    jr z, t8_d22xy_bot
    push hl
        inc hl
        ld a, 7
        call t8_ntp_c
        jr c, t8_d22xy_s2
        ld a, (hl)
        or #80
        ld (hl), a
t8_d22xy_s2:
    pop hl
t8_d22xy_bot:
    ld a, (t8_m2)
    cp 191
    ret nc
    ld a, l
    add a, 32
    ld l, a
    jr nc, t8_d22xy_nc
    inc h
t8_d22xy_nc:
    push hl
        xor a
        call t8_ntp_c
        jr c, t8_d22xy_s3
        ld a, (hl)
        or #01
        ld (hl), a
t8_d22xy_s3:
    pop hl
    ld a, e
    cp 255
    ret z
    inc hl
    xor a
    call t8_ntp_c
    ret c
    ld a, (hl)
    or #80
    ld (hl), a
    ret


; Axial dot finisher for Rect & Star6 (EXX active, A = |dy_ax|, A' = |dx_ax|, C = next_tile)
t8_sym_axial:
    push af                     ; save |dy_ax|
        ex af, af'
        ld b, a                 ; B = |dx_ax|
        ld a, (t8_cur_cx)
        ld l, a
        add a, b
        ld d, a                 ; D = cx + |dx_ax|
        ld a, l
        sub b
        ld e, a                 ; E = cx - |dx_ax|
        ld a, (t8_cur_cy)
        call t8_sym_call_pair
    pop af                      ; A = |dy_ax|
    ld b, a
    ld a, (t8_cur_cy)
    ld l, a
    sub b
    push af                     ; save cy - |dy_ax|
        ld a, l
        add a, b                ; cy + |dy_ax|
        ld l, a
        ld a, (t8_cur_cx)
        ld d, a
        ld e, a
        ld a, l
        call t8_sym_call_pair
    pop af                      ; cy - |dy_ax|
    ld l, a
    ld a, (t8_cur_cx)
    ld d, a
    ld e, a
    ld a, l
    call t8_sym_call_pair
    exx
    ret

t8_sym_call_pair:
    ld hl, (T8_SQ_CALL1)
    jp (hl)


