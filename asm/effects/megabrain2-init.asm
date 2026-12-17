;-----------------------------------------------
; MegaBrain2 Boot Initialization + Shared 40-Glyph Font Extractor (megabrain2-init.asm)
;   - Standalone: included directly by asm/effects/megabrain2.asm
;   - Demo ROM:   Stage 1 ZX0 overlay ovl-megabrain2-init.zx0 (org #E800, runs before Stage 2!)
;                 Input: HL = 12-B ROM table [ct, pg, clouds, mask, font_zx0, credits_text]
;-----------------------------------------------

mb2_init:
IFNDEF DEMO_OVERLAY
    ld (mb2_text_start), hl
    ld (mb2_text_ptr), hl
ELSE
    push hl                         ; save 12-B ROM table ptr across steps 1..9!
ENDIF

    ; 1. Program 1-to-1 identity Name Table (#1800..#1AFF: 0..255 x 3 thirds):
    ld hl, #1800
    call mb2_vdp_addr_init
    ld c, 3
mb2_in_nt_th:
    xor a
    ld b, 0
mb2_in_nt_lp:
    out (VDP_DATA), a
    inc a
    djnz mb2_in_nt_lp
    dec c
    jr nz, mb2_in_nt_th

    ; 2. Unpack Color Table (6,144 B) -> mb2_unpack_buf -> VRAM #2000..#37FF:
IFNDEF DEMO_OVERLAY
    ld hl, mb_ct_comp
ELSE
    pop hl
    ld e, (hl)
    inc hl
    ld d, (hl)
    inc hl
    push hl
    ex de, hl
ENDIF
    ld de, mb2_unpack_buf
    call dzx0
    ld hl, #2000
    call mb2_vdp_addr_init
    ld hl, mb2_unpack_buf
    ld de, 6144
    call mb2_blast_vram_init

    ; 3. Unpack Pattern Table (6,144 B) -> mb2_unpack_buf -> VRAM #0000..#17FF:
IFNDEF DEMO_OVERLAY
    ld hl, mb_pg_comp
ELSE
    pop hl
    ld e, (hl)
    inc hl
    ld d, (hl)
    inc hl
    push hl
    ex de, hl
ENDIF
    ld de, mb2_unpack_buf
    call dzx0
    ld hl, #0000
    call mb2_vdp_addr_init
    ld hl, mb2_unpack_buf
    ld de, 6144
    call mb2_blast_vram_init

    ; 4. Unpack seamless loopable storm clouds (3,328 B) -> mb2_cloud_buf (#C000..#CCFF):
IFNDEF DEMO_OVERLAY
    ld hl, mb_clouds_comp
ELSE
    pop hl
    ld e, (hl)
    inc hl
    ld d, (hl)
    inc hl
    push hl
    ex de, hl
ENDIF
    ld de, mb2_cloud_buf
    call dzx0

    ; 5. Unpack cloud mask + edge tables (944 B) -> mb2_unpack_buf (#CD00..#D0AF)
    ;    & interleave (mask, sbg) pairs in-place at mb2_edge_pairs (#CEA0..#D0AF) for 2x faster edge tiles!
IFNDEF DEMO_OVERLAY
    ld hl, mb_mask_comp
ELSE
    pop hl
    ld e, (hl)
    inc hl
    ld d, (hl)
    inc hl
    push hl
    ex de, hl
ENDIF
    ld de, mb2_unpack_buf
    call dzx0

    ld hl, mb2_edge_masks
    ld de, mb2_ring0
    ld bc, MB_EDGE_CNT * 16
    ldir
    ld hl, mb2_ring0
    ld de, mb2_ring0 + (MB_EDGE_CNT * 8)
    ld ix, mb2_edge_pairs
    ld bc, MB_EDGE_CNT * 8
mb2_in_ilv_lp:
    ld a, (hl)
    inc hl
    ld (ix+0), a
    ld a, (de)
    inc de
    ld (ix+1), a
    inc ix
    inc ix
    dec bc
    ld a, b
    or c
    jr nz, mb2_in_ilv_lp

IFNDEF DEMO_OVERLAY
    ; 6. Paint initial seamless clouds onto all 13 sky rows (Rows 1..13) while blanked!
    ;    (In DEMO_OVERLAY, Stage 2 paints clouds via OVL_MB2_PAINT_CLOUDS -> zero code duplication!)
    xor a
mb2_in_cld_lp:
    push af
    call mb2_upload_cloud_row
    pop af
    inc a
    cp 13
    jr nz, mb2_in_cld_lp
ELSE
    ; 6b. Unpack shared 40-glyph font (ovl_vscroll_font_zx0) -> #D100..#DAFF scratch,
    ;     extract Layer-2 body bitmaps -> left-aligned row-interleaved mb2_font_ram (#E300..#E7FF)
    ;     and auto-measure proportional advance widths -> mb2_glyph_w (#E270..#E297)!
    pop hl
    ld e, (hl)
    inc hl
    ld d, (hl)
    inc hl
    push hl                         ; top of stack now points to credits_text ptr!
    ex de, hl
    ld de, mb2_ring0
    call dzx0
    call mb2_extract_shared_font
ENDIF

    ; 7. Clear 4-phase sine scroller ring buffers + acc + in_col inside unused #D100..#E26F!
    ld hl, mb2_ring0
    ld de, mb2_ring0 + 1
    ld (hl), 0
    ld bc, 4096 - 1
    ldir
IFNDEF DEMO_INTEGRATED
    ld hl, mb2_sin_tab
    ld de, mb2_sin_ram
    ld bc, 256
    ldir
ELSE
    ; Build 256-entry smooth wave LUT (0..7) directly from resident demo_sin_table (#4100)!
    ld hl, demo_sin_table
    ld de, mb2_sin_ram
    ld b, 0
mb2_in_sin_lp:
    ld a, (hl)
    inc l
    add a, 128
    rlca
    rlca
    rlca
    and 7
    ld (de), a
    inc e
    djnz mb2_in_sin_lp
ENDIF
    ld hl, mb2_in_col
    ld de, mb2_in_col + 1
    ld (hl), 0
    ld bc, 32 + 16 - 1
    ldir

    ; 8. Upload 6 custom 16x16 cable spark & starburst sprite patterns (192 B @ #3800):
    ld hl, MB2_SPG_ADDR
    call mb2_vdp_addr_init
    ld hl, mb2_sprite_pats
    ld de, 192
    call mb2_blast_vram_init

    ; 9. Initialize animation, choreography, & scroller state:
IFDEF DEMO_OVERLAY
    pop hl
    ld e, (hl)
    inc hl
    ld d, (hl)
    ex de, hl
    ld (mb2_text_start), hl
    ld (mb2_text_ptr), hl
ENDIF
    xor a
    ld (mb2_frame_cnt), a
    ld (mb2_band0_row), a
    ld (mb2_cloud_half), a
    ld (mb2_light_idx), a
IFNDEF DEMO_INTEGRATED
    ld (mb2_psg_latch), a
    ld (mb2_frame_ready), a
ELSE
    ld (mb2_sc_done), a
ENDIF
    ld (mb2_psg_frame), a
    ld (mb2_phase_mode), a
    ld (mb2_nt_arm), a
    ld (mb2_sc_vb_arm), a
    ld (mb2_cols_left), a
    ld (mb2_sc_phase), a
    ld (mb2_sc_head), a
    ld (mb2_wave_phase), a

    ld a, 11
    ld (mb2_band2_row), a
    ld a, #a7
    ld (mb2_rng_seed), a
    ld a, MB2_HOLD_FRAMES
    ld (mb2_phase_timer), a
    ld a, 191
    ld (mb2_wipe_y), a

    ld hl, mb2_init_sparks
    ld de, mb2_sparks
    ld bc, 30
    ldir

    ld hl, MB2_SAT_ADDR
    call mb2_vdp_addr_init
    ld a, #d0
    out (VDP_DATA), a
    ld (mb2_sat_buf), a
    ret

mb2_vdp_addr_init:
IFDEF DEMO_OVERLAY
    jp vdp_set_write_addr
ELSE
    ld a, l
    out (VDP_CTRL), a
    ld a, h
    or #40
    out (VDP_CTRL), a
    ret
ENDIF

mb2_blast_vram_init:
    ld c, VDP_DATA
mb2_bvi_lp:
    outi
    dec de
    ld a, d
    or e
    jr nz, mb2_bvi_lp
    ret

IFDEF DEMO_OVERLAY
; Convert 40 unpacked 2-layer vscroll glyphs (#D100..#DAFF, 64 B each) ->
; left-aligned row-interleaved Layer-2 bitmaps (mb2_font_ram #E300..#E7FF, 32 B each)
; and auto-measured proportional advance widths (mb2_glyph_w #E270..#E297, 40 B)!
mb2_extract_shared_font:
    ld ix, mb2_ring0 + 32
    ld iy, mb2_font_ram
    ld hl, mb2_glyph_w
    ld c, MB2_SHARED_GLYPHS
mb2_ef_glp:
    push bc
    push hl
        ld de, 0
        push iy
        pop hl
        ld b, 16
mb2_ef_rlp:
        ld a, (ix + 0)
        ld (hl), a
        inc hl
        or d
        ld d, a
        ld a, (ix + 16)
        ld (hl), a
        inc hl
        or e
        ld e, a
        inc ix
        djnz mb2_ef_rlp

        ld a, d
        or e
        jr nz, mb2_ef_lchk
        ld a, 8
        jr mb2_ef_wset
mb2_ef_lchk:
        bit 7, d
        jr nz, mb2_ef_meas
        sla e
        rl d
        push iy
        pop hl
        ld b, 16
mb2_ef_shl:
        inc hl
        sla (hl)
        dec hl
        rl (hl)
        inc hl
        inc hl
        djnz mb2_ef_shl
        jr mb2_ef_lchk

mb2_ef_meas:
        ld c, 0
mb2_ef_wlp:
        ld a, d
        or e
        jr z, mb2_ef_wdn
        sla e
        rl d
        inc c
        jr mb2_ef_wlp
mb2_ef_wdn:
        ld a, c
        add a, 2
        cp 17
        jr c, mb2_ef_wset
        ld a, 16
mb2_ef_wset:
    pop hl
    ld (hl), a
    inc hl
    ld de, 48
    add ix, de
    ld de, 32
    add iy, de
    pop bc
    dec c
    jr nz, mb2_ef_glp
    ret
ENDIF

mb2_init_sparks:
    db 0, 0, 1, 0, 0, 0
    db 1, 0, 0, 4, 0, 1
    db 4, 0, 0, 9, 0, 2
    db 7, 0, 1, 0, 0, 3
    db 6, 0, 0, 14, 0, 4

mb2_sprite_pats:
    ; Pat 0 (id 0): Thin jagged crackling spark A
    db #00,#00,#00,#01,#00,#02,#00,#01,#03,#01,#04,#00,#00,#00,#00,#00
    db #00,#00,#80,#00,#c4,#40,#c0,#c0,#a0,#80,#80,#40,#80,#00,#00,#00
    ; Pat 1 (id 4): Branching electric zappy fork B
    db #00,#00,#01,#00,#05,#02,#01,#03,#01,#02,#04,#00,#00,#00,#00,#00
    db #00,#00,#00,#88,#80,#80,#c0,#c0,#50,#40,#20,#40,#00,#00,#00,#00
    ; Pat 2 (id 8): Tight electric spark bead + micro-sparks C
    db #00,#00,#00,#04,#00,#01,#03,#0b,#03,#01,#04,#00,#00,#00,#00,#00
    db #00,#00,#00,#20,#00,#80,#c8,#c0,#80,#80,#40,#00,#80,#00,#00,#00
    ; Pat 3 (id 12): Vertical zig-zag voltage bolt D
    db #00,#00,#00,#00,#01,#00,#01,#03,#04,#00,#00,#01,#02,#00,#00,#00
    db #00,#00,#40,#80,#80,#90,#80,#80,#c0,#40,#80,#10,#00,#00,#00,#00
    ; Pat 4 (id 16): Sharp electric socket starburst A
    db #00,#01,#01,#11,#09,#05,#33,#07,#0e,#04,#08,#10,#00,#00,#00,#00
    db #00,#00,#10,#20,#40,#c0,#cc,#c0,#e0,#90,#88,#80,#80,#00,#00,#00
    ; Pat 5 (id 20): Scatter electric discharge B
    db #00,#04,#00,#02,#21,#05,#03,#0b,#01,#08,#00,#02,#00,#00,#00,#00
    db #00,#00,#20,#40,#88,#80,#c0,#a0,#88,#40,#40,#10,#00,#00,#00,#00
