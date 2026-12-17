
SUN_SHARP_SQ:   equ #de00       ; 128-B scratch LUT: (k*k)>>7 for k=0..127 (inside empty sun_nt_buf!)
SUN_G3_PACKED:  equ #df00       ; 16-B packed 1-byte sun_grad3_rom keys for fast CPIR!

;-----------------------------------------------
; Boot Stage 2 (runs at #EA00..#EFxx; builds #D000..#DDFF, #C000..#CFFF, then #EE00..#EFFF LAST!):
sun_init_stage2:
    call sun_s2_build_luts
    call sun_init_tile_lut
    call sun_init_sphere_tex
    call sun_init_corona_tex
    jp sun_init_limb_tbl

IFDEF DEMO_OVERLAY
; Keep right at #EA00 alongside sun_init_limb_tbl (strictly below #EE00 while filling sun_limb_tbl!):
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
ENDIF

sun_init_limb_tbl:
    ld de, sun_limb_tbl
    xor a
    ld (sun_b_v), a             ; v = 0..15 (lat = -pi/2 .. +pi/2)
sun_lt_vloop:
    ; cos(lat) = sin(v*8 + 4) in 0..127 -> (sun_b_tmp1)
    ld a, (sun_b_v)
    add a, a
    add a, a
    add a, a
    add a, 4
    ld h, sun_sin_ram >> 8
    ld l, a
    ld a, (hl)                  ; cos(lat) >= 0
    ld (sun_b_tmp1), a
    ; sin(lat) = sin(v*8 + 4 - 64) -> signed ny in (sun_b_tmp2)
    ld a, l
    sub 64
    ld l, a
    ld a, (hl)
    ld (sun_b_tmp2), a          ; signed ny (-127..+127)

    xor a
    ld (sun_b_u), a             ; u = 0..31 (front hemisphere lon = -pi/2 .. +pi/2)
sun_lt_uloop:
    ; cos(lon) = sin(u*4 + 2) in 0..127 -> C
    ld a, (sun_b_u)
    add a, a
    add a, a
    add a, 2
    ld h, sun_sin_ram >> 8
    ld l, a
    ld c, (hl)                  ; C = cos(lon) >= 0
    ; nz = (cos(lat) * cos(lon)) >> 7 (0..127)
    push de
        ld a, (sun_b_tmp1)
        ld d, a                 ; D = cos(lat)
        ld e, c                 ; E = cos(lon)
        call sun_mul_u8_clean   ; HL = D * E (0..16129)
        add hl, hl              ; H = (D * E) >> 7 (0..126)
        ld c, h                 ; C = nz (0..126)
    pop de
    ; Upper-left specular directional boost:
    ; light = nz - (nx >> 3) - (ny >> 3)
    ld a, (sun_b_u)
    add a, a
    add a, a
    add a, 2 - 64               ; sin(lon) = nx (-127..+127)
    ld h, sun_sin_ram >> 8
    ld l, a
    ld a, (hl)
    sra a
    sra a
    sra a                       ; nx >> 3 (-16..+15)
    ld b, a
    ld a, c
    sub b
    ld c, a
    ld a, (sun_b_tmp2)          ; ny
    sra a
    sra a
    sra a                       ; ny >> 3
    ld b, a
    ld a, c
    sub b                       ; light in ~-30..+150
    ; Check signed-wrapped negative (>= 200 -> dark rim = 1!)
    cp 200
    jr nc, sun_lt_l1
    ; Threshold: light >= 62 -> limb = 2 (glowing 3D core dome!), else limb = 1 (fiery rim!)
    cp 62
    jr nc, sun_lt_l2
sun_lt_l1:
    ld a, 1
    jr sun_lt_wr
sun_lt_l2:
    ld a, 2
sun_lt_wr:
    ld (de), a
    inc de
    ld a, (sun_b_u)
    inc a
    ld (sun_b_u), a
    cp 32
    jp nz, sun_lt_uloop
    ld a, (sun_b_v)
    inc a
    ld (sun_b_v), a
    cp 16
    jp nz, sun_lt_vloop
    ret


;-----------------------------------------------
; 6. Procedurally Generate 16x128 360-deg Roaring Flame Corona Texture (#C800..#CFFF)
;    16 radial rings x 128 B (64 angles duplicated twice!), values 0..4!
;    Two opposite-swirling layers sum to 0..8 -> minus ring_cool (2..8) NEVER exceeds 6!

; Prebuild scratch LUTs in empty #DE00..#DFFF: SUN_SHARP_SQ (128 B) & SUN_G3_PACKED (16 B):
sun_s2_build_luts:
    ; 1. SUN_SHARP_SQ[k] = (k * k) >> 7 for k = 0..127 (incremental q += odd):
    ld hl, 0
    ld de, 1
    ld ix, SUN_SHARP_SQ
    ld b, 128
sun_s2_sq_lp:
    push hl
        add hl, hl
        ld (ix + 0), h          ; H = (k * k) >> 7 (0..126)
    pop hl
    inc ix
    add hl, de
    inc de
    inc de
    djnz sun_s2_sq_lp

    ; 2. SUN_G3_PACKED[i] = (tl<<6)|(tr<<4)|(bl<<2)|br for 16 sun_grad3_rom entries:
    ld hl, sun_grad3_rom
    ld de, SUN_G3_PACKED
    ld b, 16
sun_s2_g3_lp:
    ld a, (hl)
    inc hl
    add a, a
    add a, a
    or (hl)
    inc hl
    add a, a
    add a, a
    or (hl)
    inc hl
    add a, a
    add a, a
    or (hl)
    inc hl
    ld (de), a
    inc de
    djnz sun_s2_g3_lp
    ret

sun_init_tile_lut:
    ld ix, sun_tile_lut         ; IX = sequential cursor through #D000..#DDFF (zero RAM ptr reload!)
    xor a
    ld (sun_b_tl), a
sun_lut_tl:
    xor a
    ld (sun_b_tr), a
sun_lut_tr:
    xor a
    ld (sun_b_bl), a
sun_lut_bl:
    ; Hoist min3 = min(TL, TR, BL) & max3 = max(TL, TR, BL) out of innermost BR loop (7x fewer mins/maxes!)
    ld a, (sun_b_tl)
    ld b, a                     ; B = mn3
    ld c, a                     ; C = mx3
    ld a, (sun_b_tr)
    cp b
    jr nc, sun_lut_nmin1
    ld b, a
sun_lut_nmin1:
    cp c
    jr c, sun_lut_nmax1
    ld c, a
sun_lut_nmax1:
    ld a, (sun_b_bl)
    cp b
    jr nc, sun_lut_nmin2
    ld b, a
sun_lut_nmin2:
    cp c
    jr c, sun_lut_nmax2
    ld c, a
sun_lut_nmax2:
    ld a, b
    ld (sun_b_mn), a            ; save mn3
    ld a, c
    ld (sun_b_mx), a            ; save mx3

    xor a
sun_lut_br:
    ld (sun_b_br), a
    ; Fold BR (in A) into B = mn4, C = mx4 in ~35 T!
    ld hl, sun_b_mn
    ld b, (hl)                  ; B = mn3
    inc hl                      ; HL = sun_b_mx (contiguous right after sun_b_mn)
    ld c, (hl)                  ; C = mx3
    cp b
    jr nc, sun_lut_nmin3
    ld b, a
sun_lut_nmin3:
    cp c
    jr c, sun_lut_nmax3
    ld c, a
sun_lut_nmax3:
    call sun_compute_best_tid   ; B = mn4, C = mx4 -> returns tid in A (preserves IX!)
    ld (ix + 0), a
    inc ix

    ld a, (sun_b_br)
    inc a
    cp 7
    jr nz, sun_lut_br
    ; Skip br=7 (+1)
    inc ix

    ld a, (sun_b_bl)
    inc a
    ld (sun_b_bl), a
    cp 7
    jr nz, sun_lut_bl
    ; Skip bl=7 (+8)
    ld de, 8
    add ix, de

    ld a, (sun_b_tr)
    inc a
    ld (sun_b_tr), a
    cp 7
    jp nz, sun_lut_tr
    ; Skip tr=7 (+64)
    ld de, 64
    add ix, de

    ld a, (sun_b_tl)
    inc a
    ld (sun_b_tl), a
    cp 7
    jp nz, sun_lut_tl
    ret


; Computes best 7-color tile ID (0..240) for (sun_b_tl..br) with B = mn4, C = mx4 -> A
sun_compute_best_tid:
    ld a, c
    sub b                       ; A = span = mx4 - mn4
    jr nz, sun_cbt_sp1
    ; span == 0: solid tile mn!
    ld a, b
    ret

sun_cbt_sp1:
    cp 1
    jr nz, sun_cbt_sp2
    ; span == 1: 7 + mn*14 + (mask - 1)
    call sun_build_gt_mask      ; A = mask(q > B) in 1..14
    ld c, a
    ld a, b
    call sun_mul14              ; A = mn * 14
    add a, c
    add a, 6                    ; + 7 - 1
    ret

sun_cbt_sp2:
    cp 2
    jp nz, sun_cbt_sp3
    ; span == 2: check if mid = mn+1 is present in (tl,tr,bl,br)
    ld a, b
    inc a
    ld e, a                     ; E = mid = mn + 1
    ld a, (sun_b_tl)
    cp e
    jr z, sun_cbt_hasmid
    ld a, (sun_b_tr)
    cp e
    jr z, sun_cbt_hasmid
    ld a, (sun_b_bl)
    cp e
    jr z, sun_cbt_hasmid
    ld a, (sun_b_br)
    cp e
    jr z, sun_cbt_hasmid
    ; Pure 2-step binary (no mid!): 91 + mn*14 + (mask - 1)
    call sun_build_gt_mask
    ld c, a
    ld a, b
    call sun_mul14
    add a, c
    add a, 90                   ; + 91 - 1
    ret

sun_cbt_hasmid:
    ; Pack 4-corner (q - mn) into 1 byte & match SUN_G3_PACKED via fast CPIR (6x faster!):
    ld a, (sun_b_tl)
    sub b
    add a, a
    add a, a
    ld d, a
    ld a, (sun_b_tr)
    sub b
    or d
    add a, a
    add a, a
    ld d, a
    ld a, (sun_b_bl)
    sub b
    or d
    add a, a
    add a, a
    ld d, a
    ld a, (sun_b_br)
    sub b
    or d                        ; A = packed key
    ld hl, SUN_G3_PACKED
    push bc
        ld bc, 16
        cpir
        ld a, 15
        sub c                   ; matched index d = 15 - C (when Z set!)
    pop bc
    jr nz, sun_cbt_g3miss
    ld d, a
    ; Exact 3-color gradient match! tid = 161 + mn*16 + d
    ld a, b
    add a, a
    add a, a
    add a, a
    add a, a
    add a, d
    add a, 161
    ret
sun_cbt_g3miss:

    ; Fallback for non-canonical 3-color tile:
    ld a, b
    or a
    jr nz, sun_cbt_g3fb
    ; mn == 0: preserve crisp 0/1 wisp silhouette!
    call sun_build_gt_mask
    add a, 6                    ; 7 + 0*14 + (mask - 1)
    ret
sun_cbt_g3fb:
    ; Choose base = mn if sum < (mn+1)*4 else mn+1
    ld a, (sun_b_tl)
    ld hl, sun_b_tr
    add a, (hl)
    inc hl
    add a, (hl)
    inc hl
    add a, (hl)
    ld d, a                     ; D = sum
    ld a, b
    inc a
    add a, a
    add a, a                    ; (mn+1)*4
    ld c, a
    ld a, d
    cp c
    jr c, sun_cbt_fb_lo
    inc b                       ; base = mn + 1
sun_cbt_fb_lo:
    call sun_build_gt_mask
    or a
    jr nz, sun_cbt_fb_nz
    ld a, b
    ret
sun_cbt_fb_nz:
    cp 15
    jr nz, sun_cbt_fb_m
    ld a, b
    inc a
    ret
sun_cbt_fb_m:
    ld c, a
    ld a, b
    call sun_mul14
    add a, c
    add a, 6
    ret

sun_cbt_sp3:
    ; span >= 3: preserve space silhouette if mn == 0 via 2-step {0, 2}!
    ld a, b
    or a
    jr nz, sun_cbt_sp3_nz
    call sun_build_gt_mask
    add a, 90                   ; 91 + 0*14 + (mask - 1)
    ret
sun_cbt_sp3_nz:
    ; base = min(4, (mn4 + mx4 - 2) >> 1), thr = base + 1, 2-step {base, base+2} (C still holds mx4!)
    ld a, c
    add a, b
    sub 2
    srl a
    cp 5
    jr c, sun_cbt_b_ok
    ld a, 4
sun_cbt_b_ok:
    ld b, a                     ; B = base (0..4)
    ; mask(q > base) = mask(q >= base+1)!
    call sun_build_gt_mask
    or a
    jr nz, sun_cbt_s3_nz
    ld a, b
    ret
sun_cbt_s3_nz:
    cp 15
    jr nz, sun_cbt_s3_m
    ld a, b
    add a, 2
    ret
sun_cbt_s3_m:
    ld c, a
    ld a, b
    call sun_mul14
    add a, c
    add a, 90
    ret

; Helper: builds 4-bit mask where bit is 1 iff q > B (TL=bit3, TR=bit2, BL=bit1, BR=bit0)
sun_build_gt_mask:
    ld c, 0
    ld a, b
    ld hl, sun_b_tl
    cp (hl)                     ; B < TL -> Carry!
    rl c
    inc hl
    cp (hl)
    rl c
    inc hl
    cp (hl)
    rl c
    inc hl
    cp (hl)
    rl c
    ld a, c
    ret

; Helper: A = A * 14 (for A in 0..5)
sun_mul14:
    ld d, a
    add a, a                    ; *2
    ld e, a
    add a, a                    ; *4
    add a, e                    ; *6
    add a, a                    ; *12
    add a, e                    ; *14
    ret


;-----------------------------------------------
; 4. Procedurally Generate 16x128 3D Solar Photosphere Texture (#C000..#C7FF)
;    Fast 3-pass generator: Pass 1 base plasma -> Pass 2 local-bbox 3 spots + 3 flares -> Pass 3 clamp & dup!
sun_init_sphere_tex:
    ; --- Pass 1: Base 4-wave warped solar plasma (sequential IX write -> zero v*128 multiply!) ---
    ld ix, sun_sphere_tex
    ld d, 0                     ; D = lv = v * 8 (0, 8, ..., 120)
sun_st_vloop:
    ld e, 0                     ; E = lu = u * 4 (0, 4, ..., 252)
sun_st_uloop:
    ; warp = sin(2*lu + 2*lv) >> 2  (signed!)
    ld a, e
    add a, d
    add a, a                    ; 2*(lu + lv)
    ld h, sun_sin_ram >> 8
    ld l, a
    ld a, (hl)
    sra a
    sra a
    ld c, a                     ; C = warp (signed -32..+31)

    ; s1 = sin(2*lu + 3*lv + warp) >> 4
    ld a, e
    add a, e
    add a, d
    add a, d
    add a, d
    add a, c
    ld l, a
    ld a, (hl)
    sra a
    sra a
    sra a
    sra a
    ld b, a

    ; s2 = sin(4*lu - 4*lv - warp/2 + 64) >> 4
    ld a, e
    sub d
    add a, a
    add a, a
    ld l, a
    ld a, c
    sra a
    neg
    add a, l
    add a, 64
    ld l, a
    ld a, (hl)
    sra a
    sra a
    sra a
    sra a
    add a, b
    ld b, a

    ; s3 = sin(6*lu + 5*lv) >> 5
    ld a, e
    add a, e
    add a, e
    add a, a
    ld l, a
    ld a, d
    add a, a
    add a, a
    add a, d
    add a, l
    ld l, a
    ld a, (hl)
    sra a
    sra a
    sra a
    sra a
    sra a
    add a, b
    ld b, a

    ; s4 = sin(9*lu - 3*lv + 64) >> 5
    ld a, e
    add a, a
    add a, a
    add a, a
    add a, e
    sub d
    sub d
    sub d
    add a, 64
    ld l, a
    ld a, (hl)
    sra a
    sra a
    sra a
    sra a
    sra a
    add a, b
    sra a
    add a, 11                   ; Base heat h = 11 + (acc >> 1) (signed)
    ld (ix + 0), a
    inc ix
    ld a, e
    add a, 4
    ld e, a
    jp nz, sun_st_uloop
    ld bc, 64
    add ix, bc                  ; advance past duplicate half to next row
    ld a, d
    add a, 8
    ld d, a
    cp 128
    jp nz, sun_st_vloop

    ; --- Pass 2: Local bounding-box stamp of 3 dark sunspots & 3 flare ridges (10x fewer checks!) ---
    ld ix, sun_spots_rom
    ld b, 3
    xor a                       ; A = 0 -> sunspot mode
    call sun_stamp_features
    ld ix, sun_flares_rom
    ld b, 3
    ld a, 1                     ; A = 1 -> flare mode
    call sun_stamp_features

    ; --- Pass 3: Clamp raw h >> 2 into 0..4 & duplicate col 0..63 -> 64..127! ---
    ld hl, sun_sphere_tex
    ld b, 16
sun_st_c_row:
    push bc
        ld b, 64
sun_st_c_col:
        ld a, (hl)
        bit 7, a
        jr z, sun_st_c_pos
        xor a
        jr sun_st_c_wr
sun_st_c_pos:
        srl a
        srl a
        cp 5
        jr c, sun_st_c_wr
        ld a, 4
sun_st_c_wr:
        ld (hl), a
        ld c, l
        set 6, l                ; +64 duplicate within same 128-byte aligned row!
        ld (hl), a
        ld l, c
        inc hl
        djnz sun_st_c_col
        ld de, 64
        add hl, de
    pop bc
    djnz sun_st_c_row
    ret

; Stamps B features at IX (pairs of u0, v0); A = 0 for sunspots, 1 for flares:
; Only visits dv in -3..+3 (|dv|<4) and du in -7..+7 (|du|<8) -> <= 105 texels/feature!
sun_stamp_features:
    ld (sun_b_tmp2), a          ; mode (0=spot, 1=flare)
sun_sf_feat_lp:
    push bc
        ld c, -3                ; C = dv (-3..+3)
sun_sf_dv_lp:
        ld a, (ix + 1)
        add a, c                ; v = v0 + dv
        cp 16
        jp nc, sun_sf_dv_next   ; out of 0..15 latitude range
        ; Compute row base = sun_sphere_tex + v * 128 -> HL
        ld l, a
        ld h, 0
        add hl, hl
        add hl, hl
        add hl, hl
        add hl, hl
        add hl, hl
        add hl, hl
        add hl, hl
        ld de, sun_sphere_tex
        add hl, de
        ld (sun_b_ptr), hl
        ; Compute (|dv|*4)^2 = |dv|^2 * 16 -> (sun_b_tmp1) (0, 16, 64, 144)
        ld a, c
        bit 7, a
        jr z, sun_sf_dvp
        neg
sun_sf_dvp:
        ld hl, sun_sq_dv4
        ADD_HL_A
        ld a, (hl)
        ld (sun_b_tmp1), a      ; dv_sq (0..144)

        ld b, -7                ; B = du (-7..+7)
sun_sf_du_lp:
        ld a, b
        bit 7, a
        jr z, sun_sf_dup
        neg
sun_sf_dup:
        ld hl, sun_sq_du2
        ADD_HL_A
        ld a, (sun_b_tmp1)
        add a, (hl)             ; d2 = dv_sq + (|du|*2)^2
        jr c, sun_sf_du_next    ; >= 256 -> skip!
        ld d, a                 ; D = d2 (0..255)
        ld a, (ix + 0)
        add a, b
        and #3f                 ; u = (u0 + du) & 63
        ld hl, (sun_b_ptr)
        ADD_HL_A                ; HL = &sun_sphere_tex[v*128 + u]
        ld a, (sun_b_tmp2)
        or a
        jr nz, sun_sf_flare
        ; Sunspot: d2 < 64 -> h -= (64 - d2)>>3; else d2 < 144 -> h += 3
        ld a, d
        cp 64
        jr nc, sun_sf_fac
        ld a, 64
        sub d
        srl a
        srl a
        srl a
        ld e, a
        ld a, (hl)
        sub e
        ld (hl), a
        jr sun_sf_du_next
sun_sf_fac:
        cp 144
        jr nc, sun_sf_du_next
        ld a, (hl)
        add a, 3
        ld (hl), a
        jr sun_sf_du_next
sun_sf_flare:
        ; Flare: d2 < 80 -> h += (80 - d2) >> 4
        ld a, d
        cp 80
        jr nc, sun_sf_du_next
        ld a, 80
        sub d
        srl a
        srl a
        srl a
        srl a
        add a, (hl)
        ld (hl), a
sun_sf_du_next:
        inc b
        ld a, b
        cp 8
        jr nz, sun_sf_du_lp
sun_sf_dv_next:
        inc c
        ld a, c
        cp 4
        jp nz, sun_sf_dv_lp
        inc ix
        inc ix
    pop bc
    dec b
    jp nz, sun_sf_feat_lp
    ret

sun_sq_dv4: db 0, 16, 64, 144
sun_sq_du2: db 0, 4, 16, 36, 64, 100, 144, 196


;-----------------------------------------------
; 5. Procedurally Generate 16x32 3D Spherical Limb Light Table (#EE00..#EFFF)
;    Values in 1..2 so sphere_tex (0..4) + limb (1..2) = 1..6 (ZERO clamping in Stage 1!)
;    NOTE: cos(lat) is stored in (sun_b_tmp1) so it is NEVER clobbered in the u loop!

sun_init_corona_tex:
    ld ix, sun_corona_tex       ; Sequential write cursor (zero r*128 multiply!)
    ld d, 0                     ; D = rp = r * 16 (0, 16, ..., 240)
sun_ct_rloop:
    xor a
    ld (sun_b_u), a             ; a*4 = ap (0, 4, ..., 252)
sun_ct_aloop:
    ld a, (sun_b_u)
    ld e, a                     ; E = ap

    ; wob = (sin(rp + 2*ap) >> 4) + (sin(2*rp - ap + 64) >> 5)
    ld h, sun_sin_ram >> 8
    ld a, e
    add a, e
    add a, d
    ld l, a
    ld a, (hl)
    sra a
    sra a
    sra a
    sra a
    ld b, a
    ld a, d
    add a, d
    sub e
    add a, 64
    ld l, a
    ld a, (hl)
    sra a
    sra a
    sra a
    sra a
    sra a
    add a, b
    add a, e                    ; A = ac = ap + wob
    ld e, a                     ; E = ac

    ; p1 = sharp(ac*7) * 3 -> HL (O(1) SUN_SHARP_SQ lookup!)
    add a, a
    add a, a
    add a, a                    ; ac*8
    sub e                       ; ac*7
    call sun_ct_sharp_wave      ; A = p1 (0..126)
    ld l, a
    ld h, 0
    ld b, h
    ld c, l
    add hl, hl
    add hl, bc                  ; HL = p1 * 3

    ; p2 = sharp(ac*11 + rp + 48) * 2
    push hl
        ld a, e
        add a, a
        add a, a
        add a, a                ; ac*8
        add a, e
        add a, e
        add a, e                ; ac*11
        add a, d
        add a, 48
        call sun_ct_sharp_wave  ; A = p2 (0..126)
        ld l, a
        ld h, 0
        add hl, hl              ; p2 * 2
    pop bc
    add hl, bc

    ; p3 = (sin(ac*4 - rp + 64) + 128) >> 1
    push hl
        ld a, e
        add a, a
        add a, a
        sub d
        add a, 64
        ld h, sun_sin_ram >> 8
        ld l, a
        ld a, (hl)
        add a, 128
        srl a                   ; 0..127
    pop hl
    ADD_HL_A

    ; p4 = (sin(rp + ac*3) + 128) >> 1
    push hl
        ld a, e
        add a, e
        add a, e
        add a, d
        ld h, sun_sin_ram >> 8
        ld l, a
        ld a, (hl)
        add a, 128
        srl a                   ; 0..127
    pop hl
    ADD_HL_A

    ; Map (HL >> 7) into 0..4 and store to +0 & +64 via IX:
    add hl, hl
    ld a, h
    or a
    jr z, sun_ct_val_ok
    dec a
    cp 5
    jr c, sun_ct_val_ok
    ld a, 4
sun_ct_val_ok:
    ld (ix + 0), a
    ld (ix + 64), a
    inc ix

    ld a, (sun_b_u)
    add a, 4
    ld (sun_b_u), a
    jp nz, sun_ct_aloop
    ld bc, 64
    add ix, bc                  ; skip duplicate half to next row
    ld a, d
    add a, 16
    ld d, a
    jp nz, sun_ct_rloop
    ret

; O(1) sharp-wave lookup: A = phase -> ((sin(A)+128)>>1)^2 >> 7 (0..126), preserves D, E!
sun_ct_sharp_wave:
    ld h, sun_sin_ram >> 8
    ld l, a
    ld a, (hl)
    add a, 128
    srl a                       ; 0..127
    ld h, SUN_SHARP_SQ >> 8
    ld l, a
    ld a, (hl)
    ret

; (sun_sq_u8 no longer needed in Stage 2!)
