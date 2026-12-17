;-----------------------------------------------
; Full Standard Screen 1 Procedural Initialization (runs blanked!)
;   Stage 1 (ovl-eclipse-init @ #C000): VDP setup, 6 VRAM ray banks, 12 carved dodecahedron frames!
IFNDEF DEMO_OVERLAY
ec_init:
    call INIT32
    call DISSCR
    call ec_init_stage1
    call ec_init_stage2
    ld a, #e2                       ; R1 = #E2 display ON (16x16 sprites, IRQ on)
    ld (EC_RG1SAV), a
    ld b, 1
    jp vdp_write_reg
ENDIF

ec_init_stage1:
    ld a, #01                       ; R7 = #01 (Black border FIRST -> zero flash when blanking!)
    ld b, 7
    call vdp_write_reg
    ld a, #a2                       ; R1 = #A2 blanked (16KB, IRQ on, 16x16 sprites!)
    ld (EC_RG1SAV), a
    ld b, 1
    call vdp_write_reg
    ld a, #00                       ; R0 = #00 (Screen 1 / Graphics I)
    ld b, 0
    call vdp_write_reg
    ld a, #06                       ; R2 = #06 (NT0 = #1800)
    ld b, 2
    call vdp_write_reg
    ld a, #7e                       ; R3 = #7E (Color Table = #1F80..#1F9F)
    ld b, 3
    call vdp_write_reg
    ld a, #00                       ; R4 = #00 (Pattern Bank 0 = #0000)
    ld b, 4
    call vdp_write_reg
    ld a, #36                       ; R5 = #36 (SAT = #1B00)
    ld b, 5
    call vdp_write_reg
    ld a, #07                       ; R6 = #07 (SPG = #3800)
    ld b, 6
    call vdp_write_reg

IFNDEF DEMO_INTEGRATED
    ; 1. Build 256-byte page-aligned signed sine table in RAM (standalone only):
    call ec_build_sin_tab
ENDIF

    ; 2. Procedurally generate all 6 Bayer-dithered Volumetric Ray Pattern Banks directly into VRAM!
    call ec_build_banks_vram

    ; 3. Procedurally carve 12 rotating 3D Dodecahedron 1-px glowing seam frames into RAM (~0.03s!):
    call ec_build_poly_frames

    ; 4. Upload Frame 0 of carved 9-sprite Moon (288 B) to #3800 (interrupt-safe!):
    ld hl, ec_poly_frames
    ld de, EC_SPG
    ld bc, 288
    jp vdp_copy_fast


IFNDEF DEMO_INTEGRATED
;-----------------------------------------------
; Build 256-byte signed sine table (ec_sin_tab) from 64-byte quarter-sine (ec_sin64):
ec_build_sin_tab:
    ld hl, ec_sin_tab
    ld de, ec_sin64
    ld b, 64
ec_bs0:
    ld a, (de)
    ld (hl), a
    inc l
    inc de
    djnz ec_bs0
    ld (hl), 127
    inc l
    ld de, ec_sin64 + 63
    ld b, 63
ec_bs1:
    ld a, (de)
    ld (hl), a
    inc l
    dec de
    djnz ec_bs1
    ld de, ec_sin64
    ld b, 64
ec_bs2:
    ld a, (de)
    neg
    ld (hl), a
    inc l
    inc de
    djnz ec_bs2
    ld (hl), -127
    inc l
    ld de, ec_sin64 + 63
    ld b, 63
ec_bs3:
    ld a, (de)
    neg
    ld (hl), a
    inc l
    dec de
    djnz ec_bs3

    ret
ENDIF

;-----------------------------------------------
; Procedural Bayer 4x4 Volumetric Ray Pattern Bank Generator (6 Banks -> VRAM!)
ec_build_banks_vram:
    xor a
    ld (ec_b_idx), a
ec_bb_bank_lp:
    ld a, (ec_b_idx)
    ld l, a
    ld h, 0
    ld de, ec_bank_r4
    add hl, de
    ld a, (hl)
    add a, a
    add a, a
    add a, a                        ; r4 << 3 = high byte (#00, #08, #10, #20, #28, #30)!
    ld h, a
    ld l, 0
    call vdp_set_write_addr         ; interrupt-safe (di..ei) while live music plays!

    xor a
    ld (ec_s_idx), a
ec_bb_slice_lp:
    ; Emit Tile s*8 + 0: solid #FF (8 bytes)
    ld b, 8
    ld a, #ff
ec_bb_sol:
    out (VDP_DATA), a
    djnz ec_bb_sol

    ; Midpoint ray angle index = (s * 6 + 3 + b) mod 144:
    ld a, (ec_s_idx)
    ld b, a
    add a, a
    add a, b
    add a, a
    add a, 3
    ld hl, ec_b_idx
    add a, (hl)
    cp 144
    jr c, ec_bb_aok
    sub 144
ec_bb_aok:
    ld c, a
    ld l, c
    ld h, 0
    ld de, ec_sin144
    add hl, de
    ld a, (hl)
    sra a
    sra a
    ld (ec_nx), a
    ld a, c
    add a, 36
    cp 144
    jr c, ec_bb_cok
    sub 144
ec_bb_cok:
    ld l, a
    ld h, 0
    add hl, de
    ld a, (hl)
    sra a
    sra a
    neg
    ld (ec_ny), a

    ; 1. Prebuild 64-byte slice threshold table in ec_span_l[0..63] ONCE per slice (7x fewer shifts!):
    ;    thresh[py, px] = bayer[py&3, px&3] + 1 - (d >> 2), where d starts at -(3*nx + 3*ny)
    ld a, (ec_nx)
    ld b, a
    add a, a
    add a, b                        ; 3 * nx
    ld c, a
    ld a, (ec_ny)
    ld b, a
    add a, a
    add a, b                        ; 3 * ny
    add a, c                        ; 3*nx + 3*ny
    neg                             ; d_row = -(3*nx + 3*ny)
    ld (ec_cval), a                 ; reuse ec_cval as incremental d_row!

    ld de, ec_span_l
    xor a
    ld (ec_py), a
ec_bb_trow:
    ld a, (ec_py)
    and 3
    add a, a
    add a, a
    ld l, a
    ld h, 0
    ld bc, ec_bayer16
    add hl, bc
    ld a, (ec_cval)
    ld b, a                         ; B = d
    ld a, (ec_nx)
    ld c, a                         ; C = nx
    rept 2
        rept 4
            ld a, b
            sra a
            sra a                   ; q = d >> 2
            neg                     ; -q
            add a, (hl)             ; bayer - q
            inc a                   ; thresh = bayer + 1 - q (in 2..125!)
            ld (de), a
            inc de
            ld a, b
            add a, c
            ld b, a                 ; d += nx
            inc hl
        endm
        dec hl
        dec hl
        dec hl
        dec hl
    endm
    ld a, (ec_ny)
    ld hl, ec_cval
    add a, (hl)
    ld (hl), a                      ; d_row += ny
    ld hl, ec_py
    inc (hl)
    ld a, (hl)
    cp 8
    jp nz, ec_bb_trow

    ; 2. Emit all 7 tiles (k = 1..7, cval = 88, 80, 72, 64, 56, 48, 40) from 64-B thresh table (~9x faster!):
    ld d, 88                        ; D = cval
    ld e, 7                         ; E = tile counter (7..1)
ec_bb_k_lp:
    ld hl, ec_span_l
    ld b, 8                         ; 8 rows per tile
ec_bb_emit_row:
    ld a, d                         ; A = cval
    rept 8
        cp (hl)                     ; Carry = (cval < thresh) -> inverted via cpl!
        rl c
        inc hl
    endm
    ld a, c
    cpl                             ; bit = 1 iff cval >= thresh!
    out (VDP_DATA), a
    djnz ec_bb_emit_row
    ld a, d
    sub 8
    ld d, a
    dec e
    jr nz, ec_bb_k_lp

    ld hl, ec_s_idx
    inc (hl)
    ld a, (hl)
    cp 24
    jp nz, ec_bb_slice_lp

    ld hl, ec_b_idx
    inc (hl)
    ld a, (hl)
    cp 6
    jp nz, ec_bb_bank_lp
    ret


;-----------------------------------------------
; Procedural 12-Frame Pure 3D Dodecahedron Silhouette + 1-Pixel Interior Seam Builder (~0.08s boot!):
;   1) Traces exact convex hull polygon into ec_span_l/r[0..47] via Bresenham
;   2) Fills solid #1 Black polygonal dodecahedron silhouette (ZERO outer circle!)
;   3) Carves ONLY interior front-facing facet seams so live volumetric rays glint through!
ec_build_poly_frames:
    ld hl, ec_poly_frames
    ld (ec_pf_base), hl
    ld ix, ec_poly_stream
    ld a, 12
    ld (ec_pf_cnt), a
ec_bpf_fr_lp:
    ; 1. Clear 288 B sprite frame to 0 (transparent background outside dodecahedron!):
    ld hl, (ec_pf_base)
    ld d, h
    ld e, l
    inc de
    ld (hl), 0
    ld bc, 287
    ldir

    ; 2. Reset ec_span_l[0..47] = 255, ec_span_r[0..47] = 0:
    ld hl, ec_span_l
    ld b, 48
    ld a, 255
ec_bpf_sl:
    ld (hl), a
    inc hl
    djnz ec_bpf_sl
    ld hl, ec_span_r
    ld b, 48
    xor a
ec_bpf_sr:
    ld (hl), a
    inc hl
    djnz ec_bpf_sr

    ; 3. Trace n_hull convex-hull silhouette edges into ec_span_l/r:
    ld a, 1
    ld (ec_line_mode), a
    ld a, (ix+0)
    inc ix
    ld (ec_pe_cnt), a
    ld a, (ix+0)
    ld (ec_hull_fx), a
    ld (ec_hull_px), a
    ld a, (ix+1)
    ld (ec_hull_fy), a
    ld (ec_hull_py), a
    inc ix
    inc ix
ec_bpf_hl_lp:
    ld a, (ec_hull_px)
    ld (ec_bx0), a
    ld a, (ec_hull_py)
    ld (ec_by0), a
    ld a, (ec_pe_cnt)
    cp 1
    jr z, ec_bpf_hl_wrap
    ld a, (ix+0)
    ld (ec_bx1), a
    ld (ec_hull_px), a
    ld a, (ix+1)
    ld (ec_by1), a
    ld (ec_hull_py), a
    inc ix
    inc ix
    jr ec_bpf_hl_go
ec_bpf_hl_wrap:
    ld a, (ec_hull_fx)
    ld (ec_bx1), a
    ld a, (ec_hull_fy)
    ld (ec_by1), a
ec_bpf_hl_go:
    call ec_trace_line
    ld hl, ec_pe_cnt
    dec (hl)
    jr nz, ec_bpf_hl_lp

    ; 4. Fast byte-wise solid #1 Black silhouette fill row-by-row (y = 0..47; stride +16 B per 8-px col!):
    xor a
    ld (ec_by0), a
ec_bpf_fy_lp:
    ld a, (ec_by0)
    ld e, a
    ld d, 0
    ld hl, ec_span_l
    add hl, de
    ld b, (hl)                      ; B = x_left
    ld hl, ec_span_r
    add hl, de
    ld c, (hl)                      ; C = x_right
    ld a, c
    cp b                            ; x_right < x_left (empty row)?
    jr c, ec_bpf_fy_n

    ; Compute row base HL = (ec_pf_base) + (y>>4)*96 + (y&15) ONCE per row!
    ld a, e
    and #0f
    ld l, a
    ld h, 0
    ld a, e
    cp 16
    jr c, ec_bpf_r0
    ld de, 96
    add hl, de
    cp 32
    jr c, ec_bpf_r0
    add hl, de
ec_bpf_r0:
    ld de, (ec_pf_base)
    add hl, de                      ; HL -> byte col 0 (x=0..7); next cols at +16, +32, +48, +64, +80!

    xor a                           ; A = col_start (0, 8, 16, 24, 32, 40)
ec_bpf_col_lp:
    ; Skip if x_right (C) < col_start (A):
    ld d, a                         ; D = col_start
    ld a, c
    cp d
    jr c, ec_bpf_fy_n               ; all remaining columns are past x_right!
    ; Skip if x_left (B) > col_start + 7:
    ld a, d
    add a, 7
    cp b
    jr c, ec_bpf_col_nx
    ; Compute left mask -> E:
    ld a, b
    sub d
    jr c, ec_bpf_lm_ff
    jr z, ec_bpf_lm_ff
    push hl
        ld hl, ec_lmask_tbl
        ADD_HL_A
        ld e, (hl)
    pop hl
    jr ec_bpf_rm
ec_bpf_lm_ff:
    ld e, #ff
ec_bpf_rm:
    ; Intersect with right mask (if x_right < col_start + 7):
    ld a, c
    sub d
    cp 7
    jr nc, ec_bpf_wr_m
    push hl
        ld hl, ec_rmask_tbl
        ADD_HL_A
        ld a, (hl)
    pop hl
    and e
    ld e, a
ec_bpf_wr_m:
    ld (hl), e
ec_bpf_col_nx:
    ld a, d
    ld de, 16
    add hl, de
    add a, 8
    cp 48
    jr nz, ec_bpf_col_lp

ec_bpf_fy_n:
    ld hl, ec_by0
    inc (hl)
    ld a, (hl)
    cp 48
    jr nz, ec_bpf_fy_lp
    jr ec_bpf_seams

ec_lmask_tbl: db #ff, #7f, #3f, #1f, #0f, #07, #03, #01
ec_rmask_tbl: db #80, #c0, #e0, #f0, #f8, #fc, #fe, #ff

ec_bpf_seams:

    ; 5. Carve n_int_edges interior front-facing facet seams (1-px transparent cutouts!):
    xor a
    ld (ec_line_mode), a
    ld a, (ix+0)
    inc ix
    or a
    jr z, ec_bpf_fr_n
    ld (ec_pe_cnt), a
ec_bpf_ed_lp:
    ld a, (ix+0)
    ld (ec_bx0), a
    ld a, (ix+1)
    ld (ec_by0), a
    ld a, (ix+2)
    ld (ec_bx1), a
    ld a, (ix+3)
    ld (ec_by1), a
    inc ix
    inc ix
    inc ix
    inc ix
    call ec_trace_line
    ld hl, ec_pe_cnt
    dec (hl)
    jr nz, ec_bpf_ed_lp

ec_bpf_fr_n:
    ld hl, (ec_pf_base)
    ld de, 288
    add hl, de
    ld (ec_pf_base), hl
    ld hl, ec_pf_cnt
    dec (hl)
    jp nz, ec_bpf_fr_lp
    ret


; Exact unsigned major-axis Bresenham tracer (mode 1 = update span_l/r, mode 0 = clear pixel seam!):
ec_trace_line:
    ld a, (ec_bx0)
    ld b, a
    ld a, (ec_bx1)
    sub b
    jr nc, ec_cl_xp
    neg
    ld (ec_bdx), a
    ld a, -1
    jr ec_cl_xs
ec_cl_xp:
    ld (ec_bdx), a
    ld a, 1
ec_cl_xs:
    ld (ec_bsx), a

    ld a, (ec_by0)
    ld b, a
    ld a, (ec_by1)
    sub b
    jr nc, ec_cl_yp
    neg
    ld (ec_bdy), a
    ld a, -1
    jr ec_cl_ys
ec_cl_yp:
    ld (ec_bdy), a
    ld a, 1
ec_cl_ys:
    ld (ec_bsy), a

    ld a, (ec_bdx)
    ld b, a
    ld a, (ec_bdy)
    cp b
    jr nc, ec_cl_ymaj

    ld a, b
    srl a
    ld (ec_berr), a
    inc b
ec_cl_xlp:
    push bc
    call ec_line_plot
    ld a, (ec_bx0)
    ld hl, ec_bsx
    add a, (hl)
    ld (ec_bx0), a
    ld a, (ec_berr)
    ld hl, ec_bdy
    add a, (hl)
    ld hl, ec_bdx
    cp (hl)
    jr c, ec_cl_xne
    sub (hl)
    ld (ec_berr), a
    ld a, (ec_by0)
    ld hl, ec_bsy
    add a, (hl)
    ld (ec_by0), a
    jr ec_cl_xn
ec_cl_xne:
    ld (ec_berr), a
ec_cl_xn:
    pop bc
    djnz ec_cl_xlp
    ret

ec_cl_ymaj:
    ld b, a
    srl a
    ld (ec_berr), a
    inc b
ec_cl_ylp:
    push bc
    call ec_line_plot
    ld a, (ec_by0)
    ld hl, ec_bsy
    add a, (hl)
    ld (ec_by0), a
    ld a, (ec_berr)
    ld hl, ec_bdx
    add a, (hl)
    ld hl, ec_bdy
    cp (hl)
    jr c, ec_cl_yne
    sub (hl)
    ld (ec_berr), a
    ld a, (ec_bx0)
    ld hl, ec_bsx
    add a, (hl)
    ld (ec_bx0), a
    jr ec_cl_yn
ec_cl_yne:
    ld (ec_berr), a
ec_cl_yn:
    pop bc
    djnz ec_cl_ylp
    ret

ec_line_plot:
    ld a, (ec_line_mode)
    or a
    jr z, ec_clear_moon_px
    ; Mode 1: Update ec_span_l[by0] = min(l, bx0) and ec_span_r[by0] = max(r, bx0):
    ld a, (ec_by0)
    ld e, a
    ld d, 0
    ld a, (ec_bx0)
    ld c, a
    ld hl, ec_span_l
    add hl, de
    ld a, c
    cp (hl)
    jr nc, ec_lp_mr
    ld (hl), a
ec_lp_mr:
    ld hl, ec_span_r
    add hl, de
    ld a, (hl)
    cp c
    ret nc
    ld (hl), c
    ret


; Compute HL = sprite byte address for (ec_bx0, ec_by0) in 0..47 inside 288 B buffer at (ec_pf_base):
ec_moon_px_addr:
    ld a, (ec_by0)
    srl a
    srl a
    srl a
    srl a
    ld b, a
    add a, a
    add a, b
    ld b, a
    ld a, (ec_bx0)
    srl a
    srl a
    srl a
    srl a
    add a, b
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld a, (ec_by0)
    and 15
    ld e, a
    ld a, (ec_bx0)
    and 8
    jr z, ec_mpa_lh
    ld a, e
    add a, 16
    ld e, a
ec_mpa_lh:
    ld d, 0
    add hl, de
    ld de, (ec_pf_base)
    add hl, de
    ret

ec_clear_moon_px:
    call ec_moon_px_addr
    ld a, (ec_bx0)
    and 7
    ld e, a
    ld d, 0
    push hl
    ld hl, ec_clr_bit_tab
    add hl, de
    ld a, (hl)
    pop hl
    and (hl)
    ld (hl), a
    ret

ec_clr_bit_tab:
    db #7f, #bf, #df, #ef, #f7, #fb, #fd, #fe


