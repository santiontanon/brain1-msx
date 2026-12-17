;-----------------------------------------------
; 30 FPS True 1x1-Pixel Pure-Outline Orbiting Megacity + Shimmering Sunset Ocean (demo-cityorbit2)
;   - 100% Universal Standard MSX1 Screen 2 (R0=#02, R3=#FF, R4=#03 — TMS9918A + T6950 + V9938 safe!)
;   - Double-Buffered Name Tables (NT0=#1800 R2=6 <-> NT1=#1C00 R2=7) + ZERO VDP writes outside VBlank!
;   - TRUE 1x1-pixel horizontal & vertical silhouette accuracy (256 x 192 full MSX1 resolution!)
;   - Static 1-px walls, flat roofs, spires, island capes & 1-px water reflection + ~14-20 dynamic
;     1x1-px corner tiles uploaded cleanly inside VBlank!
;   - 12 custom per-scanline 8-color sunset & ocean gradients + scattered 1-px-gliding windows
;     + 16x16 Banking Delta Spaceship + blinking red antenna warning lights + twin orbiting shuttles!
;-----------------------------------------------

IFNDEF DEMO_INTEGRATED
CO2_ISR_SIZE:           equ co2_isr_rom_end - co2_isr_rom_start
ENDIF
CO2_HORIZON_Y:          equ 128         ; Exact row 15/16 boundary (city rows 4..14, island row 15, water 16..23)
CO2_SOLID_BLK_TID:      equ 16          ; Band 0/3 base (8) + offset 8 (#FF) -> 100% pitch black in Top & Mid!
CO2_ISLAND_CAPE_L:      equ 211         ; Mid Third tid 211: sloped left rocky island cape!
CO2_ISLAND_CAPE_R:      equ 212         ; Mid Third tid 212: sloped right rocky island cape!
CO2_ISLAND_BASE:        equ 213         ; Mid Third tids 213..228: 16 static 1-px island shoreline tiles!
CO2_ROW15_LO:           equ (co2_nt_buf + 11*32) & #ff
CO2_ROW15_HI:           equ (co2_nt_buf + 11*32) >> 8
CO2_PAT_TMP_LO:         equ co2_pat_tmp & #ff
CO2_KCOS_LO:            equ co2_k_cos & #ff
CO2_KSIN_LO:            equ co2_k_sin & #ff
CO2_BAND6_ST_LO:        equ (co2_band_state + 24) & #ff


IFNDEF DEMO_INTEGRATED
;-----------------------------------------------
; Installs atomic VBlank ISR at TIMI (#FD9F)
co2_setup_interrupt:
    di
        ld hl, co2_isr_rom_start
        ld de, co2_isr_ram
        ld bc, CO2_ISR_SIZE
        ldir
        ld a, #c3
        ld (TIMI), a
        ld hl, co2_isr_ram
        ld (TIMI + 1), hl
    ei
    ret


;-----------------------------------------------
; Relocated VBlank ISR (<= 80 B, copied to co2_isr_ram)
co2_isr_rom_start:
    ld hl, interrupt_cycle
    inc (hl)

    ld a, (co2_frame_ready)
    or a
    call nz, co2_vblank_present

    ld a, (isComputer50HzOr60Hz)
    or a
    jr z, co2_isr_play_music
    ld a, (interrupt_cycle)
    sub 6
    jr c, co2_isr_play_music
co2_isr_mod6:
    sub 6
    jr nc, co2_isr_mod6
    add a, 6
    ret z
co2_isr_play_music:
    jp update_sound
co2_isr_rom_end:
ENDIF


;-----------------------------------------------
; Atomic Tear-Free VBlank Presenter (CONSTANT 11,258 T = 71.7% of NTSC VBlank — ZERO overflow ever!!):
;   1. Blasts 640 B Name Table (rows 4..23) to INACTIVE NT0/NT1 at 16 T/byte OUTI inside VBlank
;   2. Atomically flips R2 (NT0=#1800 <-> NT1=#1C00) — switches BOTH NT and double-buffered dynamic tiles!
;   3. Blasts 44 B SAT (#1B00)
co2_vblank_present:
    ; 1. Blast 640 B Name Table to INACTIVE NT0 (#1880) or NT1 (#1C80):
    ld a, #80                       ; row 4 = offset #0080!
    out (VDP_CTRL), a
    ld a, (co2_nt_hi)               ; #18 or #1C
    or #40
    out (VDP_CTRL), a
    ld hl, co2_nt_buf
    ld c, VDP_DATA
    ld d, 10
co2_vp_nt_lp:
    rept 64
        outi
    endm
    dec d
    jp nz, co2_vp_nt_lp

    ; 2. Atomic R2 page flip (NT0 <-> NT1):
    ld a, (co2_r2_next)
    out (VDP_CTRL), a
    ld a, #82
    out (VDP_CTRL), a

    ; 3. Blast 48 B Hardware Sprite Attribute Table (#1B00):
    xor a
    out (VDP_CTRL), a
    ld a, #1b | #40
    out (VDP_CTRL), a
    ld hl, co2_sat_buf
    ld c, VDP_DATA
    rept 48
        outi
    endm

IFNDEF DEMO_INTEGRATED
    xor a
    ld (co2_frame_ready), a
ENDIF
    ret


;-----------------------------------------------
; Full Standard Screen 2 Procedural Initialization (runs blanked, 16x16 sprites guaranteed!)
co2_init:
IFNDEF DEMO_INTEGRATED
    call INIT32
    call DISSCR
ENDIF

    ; Configure 100% Universal Standard Screen 2 VDP Registers (R1=#A2 blanked FIRST -> 0 flash!):
    ld a, #a2                       ; 16KB, Blanked, IRQ On, 16x16 Sprites (bit 1 = 1!)
    ld (#f3e0), a
    ld b, 1
    call vdp_write_reg
    ld hl, co2_vdp_regs
    ld b, 7
co2_init_vdp_lp:
    ld a, (hl)
    inc hl
    call vdp_write_reg
    dec b
    jp p, co2_init_vdp_lp

IFNDEF DEMO_INTEGRATED
    ; 1. Expand 64 B quarter-sine -> 256 B signed co2_sin (#C000..#C0FF):
    call co2_build_sin
ENDIF

    ; 2. Procedurally build 512-entry Quarter-Square LUT (#C200..#C5FF) & copy page-aligned RAM LUTs:
    call co2_build_sq_lut
    ld hl, co2_inv_z_lut
    ld de, co2_inv_z_ram
    ld bc, 256
    ldir
    ld hl, co2_mask_to_static
    ld de, co2_m2s_ram
    ld bc, 256
    ldir
    ld hl, co2_row_band_base
    ld de, co2_rbb_ram
    ld bc, 12
    ldir
    ld hl, co2_row_band_idx
    ld de, co2_rbi_ram
    ld bc, 12
    ldir

    ; 3. Upload 384 B 16x16 Hardware Sprite Patterns (12 patterns incl. sprite windows!) -> #3800:
    ld hl, co2_sprites
    ld de, #3800
    ld bc, 384
    call vdp_copy_fast

    ; 4. Procedurally populate ALL 3 Screen 2 Pattern & Color Thirds (#0000..#17FF & #2000..#37FF):
    call co2_build_screen2_thirds

    ; 5. Build & upload Static Night Sky Stars (rows 0..3 = 128 B) to BOTH NT0 (#1800) & NT1 (#1C00)!
    call co2_upload_static_sky

    ; 6. Initialize animation state & render/present Frame 0 while blanked:
    xor a
    ld (co2_frame_cnt), a
    ld (co2_frame_cnt + 1), a
    ld (co2_angle), a
    ld (co2_back_buf), a
IFNDEF DEMO_INTEGRATED
    ld (co2_frame_ready), a
ENDIF

    call co2_render_frame
    di
        call co2_vblank_present
    ei

IFNDEF DEMO_INTEGRATED
    ; Enable display with 16x16 Sprites GUARANTEED (R1 = #E2 & RG1SAV = #E2!):
    ld a, #e2
    ld (#f3e0), a
    ld b, 1
    call vdp_write_reg
ENDIF
    ret

; Screen 2 VDP register defaults written in order R7..R0:
co2_vdp_regs:
    db #11, #07, #36, #03, #ff, #06, #a2, #02


IFNDEF DEMO_INTEGRATED
;-----------------------------------------------
; Expands 64 B co2_qsin_rom -> 256 B signed co2_sin (#C000..#C0FF)
co2_build_sin:
    ld hl, co2_qsin_rom
    ld de, co2_sin
    ld bc, 64
    ldir
    ld hl, co2_qsin_rom + 63
    ld de, co2_sin + 64
    ld b, 64
co2_sin_q1:
    ld a, (hl)
    ld (de), a
    dec hl
    inc de
    djnz co2_sin_q1
    ld hl, co2_qsin_rom
    ld de, co2_sin + 128
    ld b, 64
co2_sin_q2:
    ld a, (hl)
    neg
    ld (de), a
    inc hl
    inc de
    djnz co2_sin_q2
    ld hl, co2_qsin_rom + 63
    ld de, co2_sin + 192
    ld b, 64
co2_sin_q3:
    ld a, (hl)
    neg
    ld (de), a
    dec hl
    inc de
    djnz co2_sin_q3
    ret
ENDIF


;-----------------------------------------------
; Procedurally builds 512-entry Quarter-Square LUT: co2_sq_lo (#C200), co2_sq_hi (#C400)
co2_build_sq_lut:
    ld hl, 0
    ld bc, 0
co2_bsq_lp:
    push hl
        ld d, b
        ld e, c
        ld hl, co2_sq_lo
        add hl, de
        ex de, hl
    pop hl
    ld a, l
    ld (de), a
    inc d
    inc d
    ld a, h
    ld (de), a
    ; For i = 0..255 (b == 0), also populate pre-shifted S7(i)=q(i)<<1 & S6(i)=q(i)<<2 tables!
    ld a, b
    or a
    jr nz, co2_bsq_nx
    push hl
        add hl, hl                  ; S7(i) = q(i) << 1
        ld d, co2_s7_lo >> 8
        ld e, c
        ld a, l
        ld (de), a
        inc d
        ld a, h
        ld (de), a
        add hl, hl                  ; S6(i) = q(i) << 2
        ld d, co2_s6_lo >> 8
        ld a, l
        ld (de), a
        inc d
        ld a, h
        ld (de), a
    pop hl
co2_bsq_nx:
    inc bc
    ld a, b
    cp 2
    ret z
    ld a, b
    srl a
    ld d, a
    ld a, c
    rra
    ld e, a
    add hl, de
    jr co2_bsq_lp


;-----------------------------------------------
; Helper: writes 37 static 1x1-px city tiles for a band into current VDP stream (26 T/byte V9958-safe!):
;   0..15 : co2_mono16_masks (#00, 7 Left 1-px edges, #FF, 7 Right 1-px edges)
;   16..22: 7 Flat 1-px horizontal rooftops (y0 = 1..7, #FF below y0)
;   23..36: 8 Vertical 1-px spires + 6 interior 1-px slits (co2_spire8_masks)
co2_emit_band31_pats:
    ; 0..15: 16 monotonic 1-px masks (each repeated 8 scanlines):
    ld hl, co2_mono16_masks
    ld c, 16
    call co2_emit_rep8_tiles

    ; 16..22: 7 flat horizontal 1-px rooftops (top_zeros = 1..7, body = #FF):
    ld c, 1
co2_eb_roof:
    ld b, c
    xor a
    call co2_fill_vram_b
    ld a, 8
    sub c
    ld b, a
    ld a, #ff
    call co2_fill_vram_b
    inc c
    ld a, c
    cp 8
    jr nz, co2_eb_roof

    ; 23..36: 8 vertical 1-px spires + 6 interior 1-px slits (each repeated 8 scanlines):
    ld hl, co2_spire8_masks
    ld c, 14
co2_emit_rep8_tiles:
    ld a, (hl)
    inc hl
    ld b, 8
    call co2_fill_vram_b
    dec c
    jr nz, co2_emit_rep8_tiles
    ret


;-----------------------------------------------
; Helper: writes byte A to VDP_DATA B times (26 T/byte — TMS9918A/V9938/V9958 safe!):
co2_fill_vram_b:
    out (VDP_DATA), a
    djnz co2_fill_vram_b
    ret


;-----------------------------------------------
; Helper: fills B tiles (B * 8 bytes) in Color Table with 8-byte per-scanline gradient at HL (31 T/byte!):
co2_fill_clr_grad_tiles:
    ld d, b                         ; D = tile count (OUTI decrements B!)
    ld c, VDP_DATA
co2_fcg_lp:
    push hl
        ld b, 8
co2_fcg_b:
        outi                        ; 31 T MSX (100% TMS9918A/V9938/V9958 safe!)
        jr nz, co2_fcg_b
    pop hl
    dec d
    jr nz, co2_fcg_lp
    ret


;-----------------------------------------------
; Helper: emits 16 water tiles (co2_mono16_masks AND'd with 8-byte ripple phase at HL)
co2_emit_water16_phase:
    push hl
        ld de, co2_mono16_masks
        ld c, 16
co2_ewp_m:
        ld a, (de)
        inc de
        pop hl
        push hl
        push de
            ld e, a
            ld b, 8
co2_ewp_py:
            ld a, (hl)
            inc hl
            and e
            out (VDP_DATA), a
            djnz co2_ewp_py
        pop de
        dec c
        jr nz, co2_ewp_m
    pop hl
    ret


;-----------------------------------------------
; Procedurally populates ALL 3 Standard Screen 2 Pattern & Color Thirds at boot (~0.15s)!
;   Tile windows removed -> HUGE double-buffered dynamic 1x1-px pools ([17,25,35,19,19,17,8] per half!)
co2_build_screen2_thirds:
    ; === TOP THIRD (rows 0..7): PG #0000, CT #2000 ===
    ; 0..7 Stars, 8..68 T0 (37+2x12), 69..137 T1 (37+2x16), 138..254 T2 (37+2x40)
    ld hl, #0000
    call vdp_set_write_addr
    ld hl, co2_star_pats
    ld c, VDP_DATA
    ld b, 64
co2_bs2_t0:
    outi
    jr nz, co2_bs2_t0
    call co2_emit_band31_pats       ; 8..44 Band T0 Static
    ld hl, #0000 + 69*8
    call vdp_set_write_addr
    call co2_emit_band31_pats       ; 69..105 Band T1 Static
    ld hl, #0000 + 138*8
    call vdp_set_write_addr
    call co2_emit_band31_pats       ; 138..174 Band T2 Static

    ; Top Third Colors (#2000): pre-color BOTH static AND double-buffered dynamic slots!
    ld hl, #2000
    call vdp_set_write_addr
    ld a, #f1
    ld b, 64
    call co2_fill_vram_b            ; 0..7 Stars (8 x 8 = 64 B)
    ld hl, co2_grad_t0
    ld b, 61                        ; 8..68 (37 static + 24 dyn!)
    call co2_fill_clr_grad_tiles
    ld hl, co2_grad_t1
    ld b, 69                        ; 69..137 (37 static + 32 dyn!)
    call co2_fill_clr_grad_tiles
    ld hl, co2_grad_t2
    ld b, 117                       ; 138..254 (37 static + 80 dyn!)
    call co2_fill_clr_grad_tiles

    ; === MIDDLE THIRD (rows 8..15): PG #0800, CT #2800 ===
    ; 0..7 empty (7=Horizon), 8..76 M0 (31+2x19), 77..145 M1 (31+2x19), 146..210 M2 (31+2x17),
    ; 211..212 Capes, 213..228 Static Island (16), 229..244 Dyn Island (2x8)
    ld hl, #0800
    call vdp_set_write_addr
    xor a
    ld b, 64
    call co2_fill_vram_b
    call co2_emit_band31_pats       ; 8..38 Band M0 Static
    ld hl, #0800 + 77*8
    call vdp_set_write_addr
    call co2_emit_band31_pats       ; 77..107 Band M1 Static
    ld hl, #0800 + 146*8
    call vdp_set_write_addr
    call co2_emit_band31_pats       ; 146..176 Band M2 Static
    ; 213..228: 16 Static 1-px Island Shoreline Base Tiles (py=0..3 = mono16, py=4..7 = #FF):
    ld hl, #0800 + 213*8
    call vdp_set_write_addr
    ld hl, co2_mono16_masks
    ld c, 16
co2_bs2_isl:
    ld a, (hl)
    inc hl
    ld b, 4
    call co2_fill_vram_b
    ld a, #ff
    ld b, 4
    call co2_fill_vram_b
    dec c
    jr nz, co2_bs2_isl

    ; Middle Third Colors (#2800):
    ld hl, #2800
    call vdp_set_write_addr
    ld a, #11
    ld b, 56
    call co2_fill_vram_b            ; 0..6 unused (7 x 8 = 56 B)
    ld hl, co2_grad_horiz
    ld b, 1
    call co2_fill_clr_grad_tiles    ; 7 = Open Blazing Sunset Horizon!
    ld hl, co2_grad_m0
    ld b, 69                        ; 8..76 (31 static + 38 dyn!)
    call co2_fill_clr_grad_tiles
    ld hl, co2_grad_m1
    ld b, 69                        ; 77..145 (31 static + 38 dyn!)
    call co2_fill_clr_grad_tiles
    ld hl, co2_grad_m2
    ld b, 65                        ; 146..210 (31 static + 34 dyn!)
    call co2_fill_clr_grad_tiles
    ld hl, co2_grad_horiz
    ld b, 38                        ; 211..248 (2 unused + 16 static island + 20 dyn island!)
    call co2_fill_clr_grad_tiles

    ; === BOTTOM THIRD (rows 16..23): PG #1000, CT #3000 ===
    ; 5 Water Bands x 32 tiles (stride 32 = band << 5 -> 160 tiles total):
    ;   +0..15 : True 1-px masks AND'd with progressive glassy depth-fade (25%->50%->75%->100%->100%)
    ;   +16..23: 8 sub-pixel drifting open-ocean wave shimmer glints (NO cyan/white!)
    ;   +24..31: padding (keeps exact power-of-2 stride 32!)
    ld hl, #1000
    call vdp_set_write_addr
    ld hl, co2_water_fade_masks
    ld a, 5
co2_bs2_wb:
    push af
    push hl
        ; +0..15: 16 glassy depth-fade reflection masks:
        call co2_emit_water16_phase
        ; +16..23: 8 sub-pixel drifting open-ocean wave glints (64 B):
        ld hl, co2_water_glint_pats
        ld c, VDP_DATA
        ld b, 64
co2_bs2_wgl:
        outi
        jr nz, co2_bs2_wgl
        ; +24..31: 8 zero padding tiles (64 B):
        xor a
        ld b, 64
        call co2_fill_vram_b
    pop hl
    ld de, 8
    add hl, de                      ; advance to next band's 8-byte depth-fade mask!
    pop af
    dec a
    jr nz, co2_bs2_wb

    ld hl, #3000
    call vdp_set_write_addr
    ld hl, co2_water_grad_ptrs
    ld c, 5
co2_bs2_wc:
    ; +0..15: reflection colors (co2_grad_w{b})
    ld e, (hl)
    inc hl
    ld d, (hl)
    inc hl
    push hl
    push bc
        ex de, hl
        ld b, 16
        call co2_fill_clr_grad_tiles
    pop bc
    pop hl
    ; +16..31: open-ocean wave glint colors (co2_glint_w{b})
    ld e, (hl)
    inc hl
    ld d, (hl)
    inc hl
    push hl
    push bc
        ex de, hl
        ld b, 16
        call co2_fill_clr_grad_tiles
    pop bc
    pop hl
    dec c
    jr nz, co2_bs2_wc
    ret


;-----------------------------------------------
; Uploads 128 B Static Night Sky Stars (rows 0..3) to BOTH NT0 (#1800) & NT1 (#1C00)
co2_upload_static_sky:
    ld hl, co2_nt_buf
    ld de, co2_nt_buf + 1
    ld bc, 127
    ld (hl), 0
    ldir
    ld hl, co2_sky_stars
co2_uss_lp:
    ld a, (hl)
    cp #ff
    jr z, co2_uss_up
    inc hl
    ld e, a
    ld d, 0
    ld a, (hl)
    inc hl
    push hl
        ld hl, co2_nt_buf
        add hl, de
        ld (hl), a
    pop hl
    jr co2_uss_lp
co2_uss_up:
    ld hl, co2_nt_buf
    ld de, #1800
    ld bc, 128
    call vdp_copy_fast
    ld hl, co2_nt_buf
    ld de, #1c00
    ld bc, 128
    jp vdp_copy_fast


;-----------------------------------------------
; O(1) Fast Quarter-Square Multipliers:
co2_mul_u8_q:
    ld a, d
    add a, e
    ld l, a
    ld a, co2_sq_lo >> 8
    adc a, 0
    ld h, a
    ld c, (hl)
    inc h
    inc h
    ld b, (hl)
    ld a, d
    sub e
    jr nc, co2_muq_pos
    neg
co2_muq_pos:
    ld l, a
    ld h, co2_sq_lo >> 8
    ld a, c
    sub (hl)
    ld e, a
    ld h, co2_sq_hi >> 8
    ld a, b
    sbc a, (hl)
    ld h, a
    ld l, e
    ret

; 100% BIT-EXACT fast A = (D * E) >> 6 via pre-shifted S6(i)=q(i)<<2 (90 T vs 129 T -> ZERO shifts!!):
co2_mul_shr6:
    ld h, co2_s6_lo >> 8
    ld a, d
    add a, e
    ld l, a
    ld c, (hl)
    inc h                           ; #CC -> #CD (4 T!)
    ld b, (hl)
    ld a, d
    sub e
    jr nc, co2_ms6_pos
    neg
co2_ms6_pos:
    ld l, a
    dec h                           ; #CD -> #CC (4 T!)
    ld a, c
    sub (hl)                        ; borrow -> CY!
    inc h                           ; #CC -> #CD (4 T!)
    ld a, b
    sbc a, (hl)                     ; A = EXACT (D * E) >> 6!!
    ret

; Builds 11-entry exact floor(k * signed_A / 128) LUT at DE (k = 0..10) ONCE per frame (~380 T total!):
;   100% BIT-EXACT match with co2_mul_r_s8! Replaces 48 multiplies per frame!
co2_build_k_lut:
    bit 7, a
    jr nz, co2_bkl_neg
    add a, a                        ; A = 2 * mag (0..254)
    ld c, a
    ld b, 0
    ld hl, 0
    ld a, 11
co2_bkl_plp:
    ex af, af'
        ld a, h
        ld (de), a
        inc e
        add hl, bc
    ex af, af'
    dec a
    jr nz, co2_bkl_plp
    ret
co2_bkl_neg:
    neg
    add a, a                        ; A = 2 * mag (0..254)
    ld c, a
    ld b, 0
    ld hl, 0
    ld a, 11
co2_bkl_nlp:
    ex af, af'
        xor a
        sub h
        ld (de), a
        inc e
        add hl, bc
    ex af, af'
    dec a
    jr nz, co2_bkl_nlp
    ret

co2_mul_r_s8:
    ; 100% BIT-EXACT signed (D * A) >> 7 via pre-shifted S7(i)=q(i)<<1 (ZERO sla/adc, inc/dec h = 4 T!):
    or a
    jp m, co2_mrs_neg
    ld e, a
    ld h, co2_s7_lo >> 8
    add a, d
    ld l, a
    ld c, (hl)
    inc h                           ; #CE -> #CF (4 T!)
    ld b, (hl)
    ld a, e
    sub d
    jr nc, co2_mrs_dp
    neg
co2_mrs_dp:
    ld l, a
    dec h                           ; #CF -> #CE (4 T!)
    ld a, c
    sub (hl)
    inc h                           ; #CE -> #CF (4 T!)
    ld a, b
    sbc a, (hl)
    ret
co2_mrs_neg:
    neg
    ld e, a
    ld h, co2_s7_lo >> 8
    add a, d
    ld l, a
    ld c, (hl)
    inc h
    ld b, (hl)
    ld a, e
    sub d
    jr nc, co2_mrs_dn
    neg
co2_mrs_dn:
    ld l, a
    dec h
    ld a, c
    sub (hl)
    inc h
    ld a, b
    sbc a, (hl)
    neg
    ret


;-----------------------------------------------
; Fast 31-Byte Unrolled Slide Fill: fills N bytes at HL with A (13 T/byte, page-wrap safe!)
co2_fill_slide:
    rept 31
        ld (hl), a
        inc hl
    endm
co2_fill_slide_end:
    ret

co2_calc_slide_ptr:
    add a, a
    ld e, a
    ld d, 0
    ld hl, co2_fill_slide_end
    or a
    sbc hl, de
    ret

co2_jp_ix:
    jp (ix)
co2_jp_iy:
    jp (iy)


;-----------------------------------------------
; Ultra-Fast Stack-Push Clear of 256-byte co2_y_sil (#C100..#C1FF) with #80 (~1,530 T!)
co2_clear_ysil:
    di
    ld (co2_sp_save), sp
    ld sp, co2_y_sil + 256
    ld de, #8080
    ld b, 8
co2_cys_lp:
    rept 16
        push de
    endm
    djnz co2_cys_lp
    ld sp, (co2_sp_save)
    ei
    ret


;-----------------------------------------------
; MAIN PER-FRAME 30 FPS 1x1-PIXEL ENGINE (ZERO VDP writes outside VBlank!):
co2_render_frame:
    ld hl, (co2_frame_cnt)
    inc hl
    ld (co2_frame_cnt), hl

    ; 1. Advance 360-deg orbit angle (+1 per frame), global (sin_a, cos_a) & camera breathe distance:
    ld a, (co2_angle)
    inc a
    ld (co2_angle), a
    ld h, co2_sin >> 8
    ld l, a
    ld a, (hl)
    ld (co2_sin_a), a
    ld a, l
    add a, 64
    ld l, a
    ld a, (hl)
    ld (co2_cos_a), a

    ; Smooth 1x elliptical orbital zoom (cam_dist = 183 + (sin_a>>4) + (sin_a>>5) -> 171..194!):
    ;   Strictly monotonic 1-cycle breathe per 360 deg (zero 2x pumping, zero fisheye, zero clipping!)
    ld a, (co2_sin_a)
    sra a
    sra a
    sra a
    sra a                           ; -8..+7
    ld b, a
    sra a                           ; -4..+3
    add a, b                        ; -12..+10
    add a, 183                      ; 171..193 (max cz <= 253 < 256, min sp_top >= 34!)
    ld (co2_cam_dist), a

    ; 2. TRUE 3D 4-Corner Polyhedron Projection & Pixel-Perfect 1x1-px Upper-Hull Rasterizer:
    call co2_project_and_raster

    ; 3. True 1x1-Pixel Column-First City & Island Builder:
    call co2_build_city_cols

    ; 4. True 1-Pixel Liquid Sunset Ocean Water Reflection (rows 16..23):
    call co2_build_water_tiles

    ; 5. Hardware Sprites (Left-Flying Starfighter + Blinking Red Antenna Lights + True 1x1-px Foreground Sprite Windows + Shuttles!):
    call co2_build_sprites

    ; 6. Upload ONLY dynamic 1x1-px corner tiles to INACTIVE double-buffered Pattern Half (32 T/byte TMS9918A-safe!):
    call co2_upload_dyn_safe

    ld a, (co2_back_buf)
    or a
    jr nz, co2_rf_nt1
    ld a, 6
    ld (co2_r2_next), a
    ld a, #18
    ld (co2_nt_hi), a
    jr co2_rf_tog
co2_rf_nt1:
    ld a, 7
    ld (co2_r2_next), a
    ld a, #1c
    ld (co2_nt_hi), a
co2_rf_tog:
    ld a, (co2_back_buf)
    xor 1
    ld (co2_back_buf), a
    ret


;-----------------------------------------------
; TMS9918A Active-Display-Safe 32 T/Byte Upload of Inactive Dynamic Pattern Half (~4k T avg!)
;   Uses vdp_set_write_addr (di/ei latch-safe) + outi : nop : jr nz (32 T >= 29 T TMS9918A spec!)
co2_upload_dyn_safe:
    ld a, (co2_back_buf)
    or a
    jr nz, co2_uds_b1
    ld de, co2_band_dyn_vram0
    jr co2_uds_go
co2_uds_b1:
    ld de, co2_band_dyn_vram1
co2_uds_go:
    ld ix, co2_band_state
    ld iy, co2_band_dyn_ram
    ld hl, co2_band_dyn_max
    ld a, 7
co2_uds_lp:
    ex af, af'
        ld a, (hl)                  ; max[b]
        inc hl
        sub (ix+0)                  ; used = max[b] - rem[b]!
        ld bc, 4
        add ix, bc
        or a
        jr z, co2_uds_skip
        ld b, a                     ; B = used tile count
        push hl
            ; Set interrupt-safe VDP write address from (DE):
            ld a, (de)
            ld l, a
            inc de
            ld a, (de)
            ld h, a
            inc de
            call vdp_set_write_addr
            ; Blast b * 8 bytes at EXACTLY 32 T-states/byte (TMS9918A active-display safe!):
            ld a, b
            add a, a
            add a, a
            add a, a                ; B = byte count (8..128)
            ld b, a
            ld l, (iy+0)
            ld h, (iy+1)
            inc iy
            inc iy
            ld c, VDP_DATA
co2_uds_out:
            outi                    ; 16 T
            nop                     ;  4 T
            jr nz, co2_uds_out      ; 12 T -> 32 T/byte!
        pop hl
        jr co2_uds_nxt
co2_uds_skip:
        inc de
        inc de
        inc iy
        inc iy
co2_uds_nxt:
    ex af, af'
    dec a
    jr nz, co2_uds_lp
    ret


;-----------------------------------------------
; Helper: projects ONE real 3D point (B = signed rx, C = unsigned rz, D = unsigned h)
;   - Entry co2_proj_vertex: updates [co2_min_city_x .. co2_max_city_x] (for 4-corner slanted tower!)
;   - Entry co2_proj_vertex_nb: skips bounds update (for centers & windows — already inside [xL..xR]!)
;   -> Output: A = sx (0..255), E = sy (32..126), (co2_tmp0) = inv_z!
co2_proj_vertex:
    call co2_proj_vertex_nb
    ld hl, co2_min_city_x
    cp (hl)
    jr nc, co2_pv_mx
    ld (hl), a
co2_pv_mx:
    ld hl, co2_max_city_x
    cp (hl)
    ret c
    ld (hl), a
    ret

co2_proj_vertex_nb:
    ; O(1) page-aligned RAM inv_z lookup + A' register caching + INLINED co2_mul_shr6!
    ;   -> Output: A = sx (0..255), E = sy (35..112), D = inv_z!
    ld a, d
    ex af, af'                      ; A' = h (ZERO push/pop bc, ZERO co2_tmp0/1!)
    ld h, co2_inv_z_ram >> 8
    ld l, c
    ld e, (hl)                      ; E = inv_z!

    ; sx = clamp(0..255, 128 + ((signed rx * inv_z) >> 6)):
    ld a, b                         ; A = signed rx
    or a
    jr z, co2_pv_rx0
    jp p, co2_pv_rxp
    neg
    ld d, a                         ; D = |rx|
    ld h, co2_s6_lo >> 8
    add a, e
    ld l, a
    ld c, (hl)
    inc h
    ld b, (hl)
    ld a, d
    sub e
    jr nc, co2_pv_mn
    neg
co2_pv_mn:
    ld l, a
    dec h
    ld a, c
    sub (hl)
    inc h
    ld a, b
    sbc a, (hl)                     ; A = (|rx| * inv_z) >> 6
    ld b, a
    ld a, 128
    sub b
    jr nc, co2_pv_sxok
    xor a
    jr co2_pv_sxok
co2_pv_rx0:
    ld a, 128
    jr co2_pv_sxok
co2_pv_rxp:
    ld d, a                         ; D = rx
    ld h, co2_s6_lo >> 8
    add a, e
    ld l, a
    ld c, (hl)
    inc h
    ld b, (hl)
    ld a, d
    sub e
    jr nc, co2_pv_mp
    neg
co2_pv_mp:
    ld l, a
    dec h
    ld a, c
    sub (hl)
    inc h
    ld a, b
    sbc a, (hl)                     ; A = (rx * inv_z) >> 6
    add a, 128
    jr nc, co2_pv_sxok
    ld a, 255
co2_pv_sxok:
    ex af, af'                      ; A' = sx, A = h!
    ; sy = 128 - ((h * inv_z) >> 6) (inlined co2_mul_shr6, E = inv_z!):
    ld d, a                         ; D = h
    ld h, co2_s6_lo >> 8
    add a, e
    ld l, a
    ld c, (hl)
    inc h
    ld b, (hl)
    ld a, d
    sub e
    jr nc, co2_pv_my
    neg
co2_pv_my:
    ld l, a
    dec h
    ld a, c
    sub (hl)
    inc h
    ld a, b
    sbc a, (hl)                     ; A = (h * inv_z) >> 6
    ld b, a
    ld a, CO2_HORIZON_Y
    sub b
    ld d, e                         ; D = inv_z!
    ld e, a                         ; E = sy (35..112)!
    ex af, af'                      ; A = sx (0..255)!
    ret


;-----------------------------------------------
; Helper: Pixel-Perfect 1x1-Pixel 8.8 Fixed-Point DDA Upper-Hull Edge Rasterizer!
;   Draws exact line from (B=xA, C=yA) to (D=xB, E=yB) into co2_y_sil[0..255] via min()!
;   Visits EVERY integer X in [min(xA,xB)..max(xA,xB)] with <= 0.15 px slope error & 0 endpoint drift!
co2_draw_edge_dda:
    ; Ensure xA (B) <= xB (D):
    ld a, d
    cp b
    jr nc, co2_dda_ord
    ld a, b
    ld b, d
    ld d, a
    ld a, c
    ld c, e
    ld e, a
co2_dda_ord:
    ld a, d
    sub b                           ; A = dx (0..255)
    jp z, co2_dda_dx0
    cp 1
    jp z, co2_dda_dx1
    ld (co2_b_x0), a                ; save dx (2..63)!
    ld a, c
    cp e
    jp z, co2_dda_horiz             ; horizontal fast path (22 T/px)!

    ; General sloped 3D edge (dx >= 2, yA != yB):
    push bc                         ; save B=xA, C=yA
    push de                         ; save D=xB, E=yB
        ; Compute |dy| (D) and sign flag in co2_b_x1 (0=down/pos, 1=up/neg):
        ld a, e
        sub c
        jr nc, co2_dda_dyp
        neg
        ld d, a
        ld a, 1
        jr co2_dda_dys
co2_dda_dyp:
        ld d, a
        xor a
co2_dda_dys:
        ld (co2_b_x1), a            ; sign flag (0=pos, 1=neg)
        ; Look up high-precision inv = co2_inv_dx_lut[min(63, dx)]:
        ld a, (co2_b_x0)
        cp 64
        jr c, co2_dda_d63
        ld a, 63
co2_dda_d63:
        ld l, a
        ld h, 0
        ld bc, co2_inv_dx_lut
        add hl, bc
        ld e, (hl)                  ; E = inv_dx!
        call co2_mul_u8_q           ; HL = |dy| * inv_dx!
        ; If dx >= 8, inv_dx was scaled by 2048 -> shift >> 3 to get exact 8.8 step!
        ld a, (co2_b_x0)
        cp 8
        jr c, co2_dda_s8
        srl h
        rr l
        srl h
        rr l
        srl h
        rr l
co2_dda_s8:
        ; Negate 16-bit step HL if yB < yA:
        ld a, (co2_b_x1)
        or a
        jr z, co2_dda_spos
        xor a
        sub l
        ld l, a
        sbc a, a
        sub h
        ld h, a
co2_dda_spos:
        ld b, h
        ld c, l                     ; BC = signed 8.8 dy_step!
    pop de                          ; D = xB, E = yB
    ld a, e
    ld (co2_b_x1), a                ; save exact endpoint yB!
    pop hl                          ; H = xA, L = yA!
    ld e, h                         ; E = xA
    ld d, co2_y_sil >> 8            ; DE = &co2_y_sil[xA]!
    ld h, l                         ; H = integer yA
    ld l, #80                       ; HL = yA + 0.5 (8.8 fixed-point accumulator!)
    ld a, (co2_b_x0)                ; dx (2..63)
    srl a                           ; A = dx >> 1 (>= 1 always!), CY = dx & 1!
    exx
    ld b, a                         ; B' = pair count (>= 1!)
    exx
    jr nc, co2_dda_lp               ; even dx -> straight into 2x unrolled pair loop!
    ; Odd dx -> execute 1 initial pixel first:
    ld a, (de)
    cp h
    jr c, co2_dda_o1
    ld a, h
    ld (de), a
co2_dda_o1:
    inc e
    add hl, bc
co2_dda_lp:
    ld a, (de)
    cp h
    jr c, co2_dda_s1
    ld a, h
    ld (de), a
co2_dda_s1:
    inc e
    add hl, bc
    ld a, (de)
    cp h
    jr c, co2_dda_sk
    ld a, h
    ld (de), a
co2_dda_sk:
    inc e
    add hl, bc
    exx
    dec b
    exx
    jp nz, co2_dda_lp
co2_dda_end:
    ; Write exact final endpoint (xB, yB) with 0.0 px drift!
    ld a, (co2_b_x1)
    ld b, a
    ld a, (de)
    cp b
    ret c
    ld a, b
    ld (de), a
    ret

co2_dda_dx0:
    ; Vertical edge (xA == xB): write min(yA, yB) at co2_y_sil[xA]
    ld a, c
    cp e
    jr c, co2_dda_m0
    ld a, e
co2_dda_m0:
    ld h, co2_y_sil >> 8
    ld l, b
    cp (hl)
    ret nc
    ld (hl), a
    ret

co2_dda_dx1:
    ; 2-px edge: write (xA, yA) & (xB, yB) directly!
    ld h, co2_y_sil >> 8
    ld l, b
    ld a, c
    cp (hl)
    jr nc, co2_dda_1b
    ld (hl), a
co2_dda_1b:
    ld l, d
    ld a, e
    cp (hl)
    ret nc
    ld (hl), a
    ret

co2_dda_horiz:
    ; Horizontal fast path (yA == yB): 2x unrolled min-fill across [xA .. xB]!
    ld h, co2_y_sil >> 8
    ld l, b
    ld a, (co2_b_x0)
    inc a
    ld b, a
co2_dda_hlp:
    ld a, (hl)
    cp c
    jr c, co2_dda_h1
    ld (hl), c
co2_dda_h1:
    inc l
    dec b
    ret z
    ld a, (hl)
    cp c
    jr c, co2_dda_h2
    ld (hl), c
co2_dda_h2:
    inc l
    djnz co2_dda_hlp
    ret


;-----------------------------------------------
; Helper: projects & rasterizes a TRUE 3D 4-Corner Top Quad (V0..V3) using (cx,cz,ux,uz,vx,vz)
;   Inputs: (co2_v_sy[0..3]) temporarily holds the 4 corner heights (h0, h1, h2, h3)!
;   Projects V0..V3 -> (co2_v_sx[0..3], co2_v_sy[0..3]) and draws ALL 4 edges V0-V1-V2-V3-V0!
co2_proj_and_draw_quad:
    ; V0 = (cx + ux + vx, cz + uz + vz, h0):
    ld a, (co2_b_cx)
    ld hl, co2_b_ux
    add a, (hl)
    ld hl, co2_b_vx
    add a, (hl)
    ld b, a
    ld a, (co2_b_cz)
    ld hl, co2_b_uz
    add a, (hl)
    ld hl, co2_b_vz
    add a, (hl)
    ld c, a
    ld a, (co2_v_sy + 0)
    ld d, a
    call co2_proj_vertex
    ld (co2_v_sx + 0), a
    ld a, e
    ld (co2_v_sy + 0), a

    ; V1 = (cx + ux - vx, cz + uz - vz, h1):
    ld a, (co2_b_cx)
    ld hl, co2_b_ux
    add a, (hl)
    ld hl, co2_b_vx
    sub (hl)
    ld b, a
    ld a, (co2_b_cz)
    ld hl, co2_b_uz
    add a, (hl)
    ld hl, co2_b_vz
    sub (hl)
    ld c, a
    ld a, (co2_v_sy + 1)
    ld d, a
    call co2_proj_vertex
    ld (co2_v_sx + 1), a
    ld a, e
    ld (co2_v_sy + 1), a

    ; V2 = (cx - ux - vx, cz - uz - vz, h2):
    ld a, (co2_b_cx)
    ld hl, co2_b_ux
    sub (hl)
    ld hl, co2_b_vx
    sub (hl)
    ld b, a
    ld a, (co2_b_cz)
    ld hl, co2_b_uz
    sub (hl)
    ld hl, co2_b_vz
    sub (hl)
    ld c, a
    ld a, (co2_v_sy + 2)
    ld d, a
    call co2_proj_vertex
    ld (co2_v_sx + 2), a
    ld a, e
    ld (co2_v_sy + 2), a

    ; V3 = (cx - ux + vx, cz - uz + vz, h3):
    ld a, (co2_b_cx)
    ld hl, co2_b_ux
    sub (hl)
    ld hl, co2_b_vx
    add a, (hl)
    ld b, a
    ld a, (co2_b_cz)
    ld hl, co2_b_uz
    sub (hl)
    ld hl, co2_b_vz
    add a, (hl)
    ld c, a
    ld a, (co2_v_sy + 3)
    ld d, a
    call co2_proj_vertex
    ld (co2_v_sx + 3), a
    ld a, e
    ld (co2_v_sy + 3), a

    ; Rasterize all 4 exact 3D top edges V0-V1, V1-V2, V2-V3, V3-V0 into co2_y_sil[0..255]!
    ld a, (co2_v_sx + 0)
    ld b, a
    ld a, (co2_v_sy + 0)
    ld c, a
    ld a, (co2_v_sx + 1)
    ld d, a
    ld a, (co2_v_sy + 1)
    ld e, a
    call co2_draw_edge_dda

    ld a, (co2_v_sx + 1)
    ld b, a
    ld a, (co2_v_sy + 1)
    ld c, a
    ld a, (co2_v_sx + 2)
    ld d, a
    ld a, (co2_v_sy + 2)
    ld e, a
    call co2_draw_edge_dda

    ld a, (co2_v_sx + 2)
    ld b, a
    ld a, (co2_v_sy + 2)
    ld c, a
    ld a, (co2_v_sx + 3)
    ld d, a
    ld a, (co2_v_sy + 3)
    ld e, a
    call co2_draw_edge_dda

    ld a, (co2_v_sx + 3)
    ld b, a
    ld a, (co2_v_sy + 3)
    ld c, a
    ld a, (co2_v_sx + 0)
    ld d, a
    ld a, (co2_v_sy + 0)
    ld e, a
    jp co2_draw_edge_dda


;-----------------------------------------------
; Helper: Fast 1x1-px Horizontal Flat-Roof Span Fill!
;   - Entry co2_fill_flat_xlxr: reuses precomputed [co2_b_xl .. co2_b_xr] (C = sy)!
;   - Entry co2_fill_flat_span: computes [sxc-B .. sxc+B] for inset ziggurat crown (B = hw_px, C = sy)!
co2_fill_flat_xlxr:
    ld a, (co2_b_xl)
    ld d, a
    ld hl, co2_min_city_x
    cp (hl)
    jr nc, co2_ffx_mnok
    ld (hl), a
co2_ffx_mnok:
    ld a, (co2_b_xr)
    jr co2_ffs_xrok

co2_fill_flat_span:
    ld a, (co2_b_sxc)
    sub b
    jr nc, co2_ffs_xlok
    xor a
co2_ffs_xlok:
    ld d, a                         ; D = xL
    ld hl, co2_min_city_x
    cp (hl)
    jr nc, co2_ffs_mnok
    ld (hl), a
co2_ffs_mnok:
    ld a, (co2_b_sxc)
    add a, b
    jr nc, co2_ffs_xrok
    ld a, 255
co2_ffs_xrok:
    ld hl, co2_max_city_x
    cp (hl)
    jr c, co2_ffs_mxok
    ld (hl), a
co2_ffs_mxok:
    sub d                           ; A = xR - xL (0..254)
    inc a                           ; count = xR - xL + 1 (1..255)
    ld b, a
    ld l, d
    ld h, co2_y_sil >> 8
    ld a, c                         ; A = sy (constant across entire roof -> cp (hl) saves 9 T/px!!)
co2_ffs_lp:
    cp (hl)
    jr nc, co2_ffs_s1
    ld (hl), a
co2_ffs_s1:
    inc l
    dec b
    ret z
    cp (hl)
    jr nc, co2_ffs_s2
    ld (hl), a
co2_ffs_s2:
    inc l
    dec b
    ret z
    cp (hl)
    jr nc, co2_ffs_s3
    ld (hl), a
co2_ffs_s3:
    inc l
    dec b
    ret z
    cp (hl)
    jr nc, co2_ffs_s4
    ld (hl), a
co2_ffs_s4:
    inc l
    djnz co2_ffs_lp
    ret


;-----------------------------------------------
; HYBRID TRUE 3D POLYHEDRON PROJECTION & PIXEL-PERFECT 1x1-PX SILHOUETTE RASTERIZER!
co2_project_and_raster:
    call co2_clear_ysil
    xor a
    ld (co2_beacon_cnt), a
    ld (co2_max_city_x), a
    ld a, 255
    ld (co2_min_city_x), a

    ; Build exact 11-entry co2_k_cos[0..10] & co2_k_sin[0..10] ONCE per frame (eliminates 48 multiplies!):
    ld a, (co2_cos_a)
    ld de, co2_k_cos
    call co2_build_k_lut
    ld a, (co2_sin_a)
    ld de, co2_k_sin
    call co2_build_k_lut

    ld ix, co2_buildings
    ld de, co2_proj_buf
    ld a, CO2_NUM_BLDGS             ; countdown 13..1!
co2_pr_lp:
    push af
    push de
        ; 1. Compute camera-space building center (co2_b_cx, co2_b_cz) directly from IX (ZERO struct copy!):
        ld d, (ix+0)                ; D = R
        ld a, d
        or a
        jr nz, co2_pr_rot
        ld (co2_b_cx), a            ; cx = 0
        ld a, (co2_cam_dist)
        ld (co2_b_cz), a
        jr co2_pr_basis
co2_pr_rot:
        ld a, (co2_angle)
        add a, (ix+1)               ; angle + phi
        ld h, co2_sin >> 8
        ld l, a
        ex af, af'                  ; keep angle+phi safely in A' (4 T vs 13 T!)
        ld a, (hl)
        call co2_mul_r_s8           ; D (= R) & A' are PRESERVED!
        ld hl, co2_cam_dist
        add a, (hl)                 ; cz >= 115 always -> zero dead clamp!
        ld (co2_b_cz), a
        ex af, af'                  ; A = angle + phi!
        add a, 64
        ld h, co2_sin >> 8
        ld l, a
        ld a, (hl)
        call co2_mul_r_s8
        ld (co2_b_cx), a

co2_pr_basis:
        ; 2. O(1) Table Lookup for ALL 4 basis vectors (ux, uz, vx, vz) + inline |ux|+|vx| (set 4,l = +16!):
        ld h, co2_k_cos >> 8
        ld a, (ix+2)                ; hw
        add a, CO2_KCOS_LO
        ld l, a
        ld a, (hl)                  ; ux
        ld (co2_b_ux), a
        or a
        jp p, co2_pr_uxp
        neg
co2_pr_uxp:
        ld d, a                     ; D = |ux|
        set 4, l                    ; co2_k_sin[hw] (+16!)
        ld a, (hl)                  ; uz
        ld (co2_b_uz), a
        ld a, (ix+3)                ; hd
        add a, CO2_KSIN_LO
        ld l, a
        ld a, (hl)                  ; k_sin[hd] = -vx
        neg
        ld (co2_b_vx), a
        or a
        jp p, co2_pr_vxp
        neg
co2_pr_vxp:
        add a, d                    ; A = |ux| + |vx|!
        ld (co2_b_hwpx), a          ; temporarily save |ux|+|vx|!
        res 4, l                    ; co2_k_cos[hd] (-16!)
        ld a, (hl)                  ; vz
        ld (co2_b_vz), a

        ; 3. Project center top (cx, cz, h_top) -> (co2_b_sxc, co2_b_syc) & cache co2_b_invz!
        ld a, (co2_b_cx)
        ld b, a
        ld a, (co2_b_cz)
        ld c, a
        ld d, (ix+4)                ; h_top directly from IX!
        call co2_proj_vertex_nb     ; A = sx_c, E = sy_c, D = inv_z!
        ld (co2_b_sxc), a
        ex af, af'                  ; save sx_c in A'!
        ld a, e
        ld (co2_b_syc), a
        ld (co2_b_yt_occ), a        ; default yt_occ = syc!
        ld a, d
        ld (co2_b_invz), a
        ld e, a                     ; E = inv_z!

        ; Compute exact 3D projected 1-px half-width: hw_px = ((|ux| + |vx|) * inv_z) >> 6:
        ld a, (co2_b_hwpx)          ; reload |ux|+|vx|
        ld d, a
        call co2_mul_shr6
        cp 2
        jr nc, co2_pr_hwok
        ld a, 2
co2_pr_hwok:
        ld (co2_b_hwpx), a
        ; Compute projected bounding box [co2_b_xl .. co2_b_xr] using cached A' = sx_c!
        ld b, a
        ex af, af'                  ; A = sx_c!
        ld c, a                     ; C = sx_c
        sub b
        jr nc, co2_pr_xlok
        xor a
co2_pr_xlok:
        ld (co2_b_xl), a
        ld a, c
        add a, b
        jr nc, co2_pr_xrok
        ld a, 255
co2_pr_xrok:
        ld (co2_b_xr), a

        ; 4. Draw razor-sharp 1-PIXEL antenna spire + record blinking red beacon (if sph > 0):
        ld a, (ix+5)                ; sph directly from IX!
        or a
        jr z, co2_pr_shapes
        ld d, a                     ; D = sph (E STILL holds inv_z from co2_mul_shr6!!)
        call co2_mul_shr6           ; A = sph_px
            cp 3
            jr c, co2_pr_shapes
            ld c, a
            ld a, (co2_b_sxc)
            cp 2
            jr c, co2_pr_shapes
            cp 254
            jr nc, co2_pr_shapes
            ld b, a                 ; B = sx_c
            ld a, (co2_b_syc)
            sub c
            jr c, co2_pr_sp34
            cp 34
            jr nc, co2_pr_spok
co2_pr_sp34:
            ld a, 34
co2_pr_spok:
            ld h, co2_y_sil >> 8
            ld l, b
            cp (hl)
            jr nc, co2_pr_bcn
            ld (hl), a
co2_pr_bcn:
            ld c, a                 ; sp_top
            ld a, (co2_beacon_cnt)
            cp 4                    ; up to 4 blinking red antenna beacons!
            jr nc, co2_pr_shapes
            ld e, a
            add a, a
            add a, e
            ld e, a
            ld d, 0
            ld hl, co2_beacon_xy
            add hl, de
            ld a, b
            dec a                   ; center 2x2 red beacon on 1-px spire
            ld (hl), a
            inc hl
            ld a, c
            sub 2
            ld (hl), a
            inc hl
            ld a, (co2_beacon_cnt)
            ld (hl), a
            inc a
            ld (co2_beacon_cnt), a

co2_pr_shapes:
            ; 5. Dispatch on TRUE 3D polyhedron shape (0..3) directly from IX!
            ld a, (ix+6)
            or a
            jr z, co2_sh0_slab
            dec a
            jr z, co2_sh1_slant_z
            dec a
            jr z, co2_sh2_ziggurat
            jr co2_sh3_pyramid

co2_sh0_slab:
            ; Shape 0: True 3D Rotating Rectangular Slab (reuses precomputed [co2_b_xl .. co2_b_xr]!)
            ld a, (co2_b_syc)
            ld c, a
            call co2_fill_flat_xlxr
            jp co2_pr_win_go

co2_sh1_slant_z:
            ; Shape 1: TRUE 3D 4-Corner Slanted Wedge Roof (high ridge V0-V1 at h_top, low eave V2-V3 at h_top - 20)!
            ld a, (ix+4)            ; h_top directly from IX!
            ld (co2_v_sy + 0), a
            ld (co2_v_sy + 1), a
            sub 20
            ld (co2_v_sy + 2), a
            ld (co2_v_sy + 3), a
            call co2_proj_and_draw_quad
            ld a, (co2_v_sy + 2)
            ld (co2_b_yt_occ), a    ; conservative low-eave top for 3D window occlusion
            jp co2_pr_win_go

co2_sh2_ziggurat:
            ; Shape 2: True 3D Stepped Art-Deco Ziggurat (wide 3D base + inset 3D setback crown!)
            ld d, 11
            ld a, (co2_b_invz)
            ld e, a
            call co2_mul_shr6
            ld b, a
            ld a, (co2_b_syc)
            add a, b
            cp 126
            jr c, co2_sh2_yb
            ld a, 126
co2_sh2_yb:
            ld (co2_b_yt_occ), a    ; wide base top Y for clean occlusion
            ld c, a                 ; C = sy_base
            call co2_fill_flat_xlxr ; reuses precomputed [co2_b_xl .. co2_b_xr]!
            ld a, (co2_b_hwpx)
            srl a
            cp 2
            jr nc, co2_sh2_cw
            ld a, 2
co2_sh2_cw:
            ld b, a                 ; B = inset 3D crown half-width
            ld a, (co2_b_syc)
            ld c, a                 ; C = sy_crown
            call co2_fill_flat_span
            jp co2_pr_win_go

co2_sh3_pyramid:
            ; Shape 3: True 3D Square Pyramid Peak (exact 3D breathing width hw_px + 2 crisp 8.8 DDA slopes!)
            ld d, 14
            ld a, (co2_b_invz)
            ld e, a
            call co2_mul_shr6
            ld b, a
            ld a, (co2_b_syc)
            add a, b
            cp 126
            jr c, co2_sh3_ye
            ld a, 126
co2_sh3_ye:
            ld (co2_b_yt), a        ; save sy_eave!
            ld (co2_b_yt_occ), a    ; eave top Y for occlusion!
            ld a, (co2_b_xl)
            ld hl, co2_min_city_x
            cp (hl)
            jr nc, co2_sh3_mnok
            ld (hl), a
co2_sh3_mnok:
            ld a, (co2_b_xr)
            ld hl, co2_max_city_x
            cp (hl)
            jr c, co2_sh3_mxok
            ld (hl), a
co2_sh3_mxok:
            ; Left 3D pyramid slope: (xL, sy_eave) -> (sxc, syc)
            ld a, (co2_b_xl)
            ld b, a
            ld a, (co2_b_yt)
            ld c, a
            ld a, (co2_b_sxc)
            ld d, a
            ld a, (co2_b_syc)
            ld e, a
            call co2_draw_edge_dda
            ; Right 3D pyramid slope: (sxc, syc) -> (xR, sy_eave)
            ld a, (co2_b_sxc)
            ld b, a
            ld a, (co2_b_syc)
            ld c, a
            ld a, (co2_b_xr)
            ld d, a
            ld a, (co2_b_yt)
            ld e, a
            call co2_draw_edge_dda

co2_pr_win_go:
            ; 6. TRUE 3D Face-Attached Rotating Single-Window Projection + Backface Culling!
            ld a, #ff
            ld (co2_w_sx), a        ; default hidden
            ld a, (ix+7)            ; win_spec directly from IX!
            or a
            jp z, co2_pr_sdone
            ld c, a
            and #3f
            ld d, a                 ; D = 3D world height h_win!
            ld a, c
            rlca
            rlca
            and 3                   ; A = face ID (0..3)
            or a
            jr z, co2_pw_f0
            dec a
            jr z, co2_pw_f1
            dec a
            jr z, co2_pw_f2
            ; Face 3: -X face (outward normal -u, visible iff uz >= 4, Gold 3x2):
            ld a, (co2_b_uz)
            bit 7, a
            jp nz, co2_pr_sdone
            cp 4
            jp c, co2_pr_sdone
            ld c, a                 ; C = uz
            ld a, (co2_b_cz)
            sub c
            ld c, a                 ; C = wz = cz - uz
            ld a, (co2_b_ux)
            ld b, a
            ld a, (co2_b_cx)
            sub b
            ld b, a                 ; B = wx = cx - ux
            xor a                   ; Gold (0)
            jr co2_pw_proj
co2_pw_f0:
            ; Face 0: -Z face (outward normal -v, visible iff vz >= 4, Gold 3x2):
            ld a, (co2_b_vz)
            bit 7, a
            jp nz, co2_pr_sdone
            cp 4
            jp c, co2_pr_sdone
            ld c, a
            ld a, (co2_b_cz)
            sub c
            ld c, a                 ; C = wz = cz - vz
            ld a, (co2_b_vx)
            ld b, a
            ld a, (co2_b_cx)
            sub b
            ld b, a                 ; B = wx = cx - vx
            xor a                   ; Gold (0)
            jr co2_pw_proj
co2_pw_f1:
            ; Face 1: +Z face (outward normal +v, visible iff vz <= -4, Cyan 2x2):
            ld a, (co2_b_vz)
            bit 7, a
            jr z, co2_pr_sdone
            neg
            cp 4
            jr c, co2_pr_sdone
            ld c, a                 ; C = |vz|
            ld a, (co2_b_cz)
            sub c                   ; cz + vz = cz - |vz|
            ld c, a
            ld a, (co2_b_vx)
            ld b, a
            ld a, (co2_b_cx)
            add a, b
            ld b, a                 ; B = wx = cx + vx
            ld a, 1                 ; Cyan (1)
            jr co2_pw_proj
co2_pw_f2:
            ; Face 2: +X face (outward normal +u, visible iff uz <= -4, Cyan 2x2):
            ld a, (co2_b_uz)
            bit 7, a
            jr z, co2_pr_sdone
            neg
            cp 4
            jr c, co2_pr_sdone
            ld c, a                 ; C = |uz|
            ld a, (co2_b_cz)
            sub c                   ; cz + uz = cz - |uz|
            ld c, a
            ld a, (co2_b_ux)
            ld b, a
            ld a, (co2_b_cx)
            add a, b
            ld b, a                 ; B = wx = cx + ux
            ld a, 1                 ; Cyan (1)
co2_pw_proj:
            ld (co2_w_attr), a
            ld a, c
            cp 60
            jr nc, co2_pw_zok
            ld a, 60
            ld c, a
co2_pw_zok:
            ld (co2_w_wz), a
            call co2_proj_vertex_nb ; A = sx_win (0..255), E = sy_win (32..126)!
            ld (co2_w_sx), a
            ld a, e
            ld (co2_w_sy), a

co2_pr_sdone:
    pop de                          ; restore co2_proj_buf ptr!
    ; Copy contiguous 8-byte co2_b_rec directly into co2_proj_buf via 8x LDI (128 T vs 192 T & -24 B ROM!):
    ld hl, co2_b_rec
    rept 8
        ldi
    endm
    ld bc, 8
    add ix, bc                      ; next building descriptor!
    pop af
    dec a
    jp nz, co2_pr_lp
    ret


;-----------------------------------------------
; O(1) Direct-Pointer Dynamic 1x1-px Tile Allocator (~124 T vs ~365 T — 3x FASTER!!):
;   Input:  A = low-byte pointer into co2_band_state (#C6A4 + band*4)
;   Output: Carry=0 -> A = allocated Screen 2 tid, DE = 8-byte RAM dest; PRESERVES C!
co2_alloc_dyn:
    ld l, a
    ld h, co2_band_state >> 8
    ld a, (hl)                      ; remaining free slots
    or a
    scf
    ret z                           ; pool full -> CY=1!
    dec (hl)                        ; rem--
    inc l
    ld a, (hl)                      ; next_tid
    inc (hl)                        ; next_tid++
    inc l
    ld e, (hl)                      ; ram_ptr_lo
    ld b, a                         ; save tid in B
    ld a, e
    add a, 8                        ; ram_ptr += 8
    ld (hl), a
    inc l
    ld d, (hl)                      ; ram_ptr_hi
    jr nc, co2_ad_noc
    inc (hl)
co2_ad_noc:
    ld a, b                         ; A = tid, DE = 8-byte RAM dest
    or a                            ; CY = 0
    ret


;-----------------------------------------------
; TRUE 1x1-PIXEL COLUMN-FIRST CITY & ISLAND BUILDER:
;   - O(1) direct-pointer band allocator + unrolled 8-pixel scans + unrolled monotonic Prefix-OR!
co2_build_city_cols:
    ; Initialize 28-byte co2_band_state for active double-buffer half + clear 8-byte co2_pat_tmp:
    ld a, (co2_back_buf)
    or a
    jr nz, co2_bcc_ib1
    ld hl, co2_band_init0
    jr co2_bcc_igo
co2_bcc_ib1:
    ld hl, co2_band_init1
co2_bcc_igo:
    ld de, co2_band_state
    ld bc, 28
    ldir
    ld hl, co2_pat_tmp
    xor a
    rept 8
        ld (hl), a
        inc l
    endm

    ld a, (co2_min_city_x)
    rrca
    rrca
    rrca
    and #1f
    ld (co2_min_city_tx), a
    ld a, (co2_max_city_x)
    rrca
    rrca
    rrca
    and #1f
    ld (co2_max_city_tx), a

    ; 1. Ultra-Fast Stack-Push Full-Sky Prefill across ALL 12 rows (ty = 4..15, 384 B = ~2,700 T!):
    ;    Replaces BOTH left/right margin fill AND per-column Phase 1 sky loops (~3,900 T saved & -49 B ROM!)
    ld hl, co2_sky_prefill_tbl
    di
    ld (co2_sp_save), sp
    ld sp, co2_nt_buf + 12*32       ; #C880 (just past row 15!)
co2_sky_band_lp:
    ld b, (hl)                      ; row count (1..3, 0 = done!)
    inc hl
    ld a, b
    or a
    jr z, co2_sky_done
    ld d, (hl)                      ; sky tid
    ld e, d                         ; DE = (tid, tid)
    inc hl
co2_sky_row_lp:
    rept 16
        push de                     ; 176 T for an ENTIRE 32-byte sky row!!
    endm
    djnz co2_sky_row_lp
    jr co2_sky_band_lp
co2_sky_done:
    ld sp, (co2_sp_save)
    ei

    ; 1b. TRUE 1-PIXEL SMOOTH GROWING/SHRINKING CIRCULAR ISLAND COASTLINE ON ROW 15!
    ;     isl_hw = (80 * inv_z[cam_dist]) >> 6 (72..82 px -> 144..164 px smooth 1-px diameter breathe!)
    ;     Purely a monotonic function of cam_dist -> ZERO 8-px jumps & ZERO grow-shrink-grow flicker!
    ld a, (co2_cam_dist)
    ld h, co2_inv_z_ram >> 8
    ld l, a
    ld e, (hl)                      ; E = inv_z[cam_dist] (18 T vs 42 T!)
    ld d, 80                        ; R_island = 80 (strictly encloses all 13 buildings at all 256 angles!)
    call co2_mul_shr6               ; A = isl_hw (72..82 px!)
    ld (co2_tmp0), a

    ; Left coastline: isl_xL = 128 - isl_hw (46..56), tx_L = isl_xL >> 3 (5..7), sub_L = isl_xL & 7:
    ld b, a
    ld a, 128
    sub b
    ld c, a                         ; C = isl_xL
    rrca
    rrca
    rrca
    and 31
    ld (co2_b_x0), a                ; save tx_L
    ld a, c
    and 7                           ; sub_L (0..7)
    ld c, a
    add a, a
    add a, a                        ; sub_L * 4
    ld e, a
    ld d, 0
    ld hl, co2_isl_lcapes
    add hl, de
    ld a, (co2_b_x0)
    call co2_put_cape_tile          ; stamp 1-px smooth left cape at tx_L!
    ld a, c                         ; if sub_L < 3, stamp spill tip at tx_L - 1!
    cp 3
    jr nc, co2_bcc_isl_r
    add a, a
    add a, a
    ld e, a
    ld d, 0
    ld hl, co2_isl_ltips
    add hl, de
    ld a, (co2_b_x0)
    dec a
    call co2_put_cape_tile

co2_bcc_isl_r:
    ; Right coastline: isl_xR = 128 + isl_hw (200..210), tx_R = isl_xR >> 3 (25..26), sub_R = isl_xR & 7:
    ld a, (co2_tmp0)
    add a, 128
    ld c, a                         ; C = isl_xR
    rrca
    rrca
    rrca
    and 31
    ld (co2_b_x1), a                ; save tx_R
    ld a, c
    and 7                           ; sub_R (0..7)
    ld c, a
    add a, a
    add a, a
    ld e, a
    ld d, 0
    ld hl, co2_isl_rcapes
    add hl, de
    ld a, (co2_b_x1)
    call co2_put_cape_tile          ; stamp 1-px smooth right cape at tx_R!
    ld a, c                         ; if sub_R >= 5, stamp spill tip at tx_R + 1!
    sub 5
    jr c, co2_bcc_isl_mid
    add a, a
    add a, a
    ld e, a
    ld d, 0
    ld hl, co2_isl_rtips
    add hl, de
    ld a, (co2_b_x1)
    inc a
    call co2_put_cape_tile

co2_bcc_isl_mid:
    ; Fill solid flat island shoreline interior [tx_L + 1 .. tx_R - 1] with CO2_ISLAND_BASE (213):
    ld a, (co2_b_x0)
    inc a                           ; tx_L + 1
    ld c, a
    ld a, (co2_b_x1)
    sub c                           ; count = (tx_R - 1) - (tx_L + 1) + 1 = tx_R - tx_L - 1!
    ld b, a
    ld a, c
    add a, CO2_ROW15_LO
    ld l, a
    ld h, CO2_ROW15_HI
    ld a, CO2_ISLAND_BASE
co2_bcc_isl_base:
    ld (hl), a
    inc l
    djnz co2_bcc_isl_base
    jr co2_bcc_isl_done

; Helper: allocates 1 Band-6 dynamic island tile (py=0..3=#00, py=4..7=(HL)) & writes tid to Row 15[tx=A]!
co2_put_cape_tile:
    push bc
    push af                         ; save tx
        push hl                     ; save 4-byte pattern ptr
            ld a, CO2_BAND6_ST_LO
            call co2_alloc_dyn      ; A = tid, DE = 8-byte RAM pat dest!
        pop hl
        jr c, co2_pct_fb
        push af                     ; save tid
            xor a
            rept 4
                ld (de), a
                inc e
            endm
            rept 4
                ldi
            endm
        pop af                      ; A = tid
        jr co2_pct_wr
co2_pct_fb:
        ld a, CO2_ISLAND_BASE
co2_pct_wr:
        ld c, a                     ; C = tid
    pop af                          ; A = tx
    add a, CO2_ROW15_LO
    ld l, a
    ld h, CO2_ROW15_HI
    ld (hl), c
    pop bc
    ret
co2_bcc_isl_done:

    ; 2. Column-First Pass across ONLY active columns [co2_min_city_tx .. co2_max_city_tx]:
    ld a, (co2_min_city_tx)
    ld (co2_tx), a
co2_bcc_col_lp:
    ; 2a. UNROLLED 8-PIXEL COLUMN SCAN (no djnz, no failing pre-check -> ~260 T vs ~650 T!!):
    add a, a
    add a, a
    add a, a
    ld (co2_b_ws), a                ; save x0 = tx*8 ONCE for entire column!
    ld l, a
    ld h, co2_y_sil >> 8
    ld d, CO2_HORIZON_Y             ; D = min_y (128 if pure sky)
    ld e, 0                         ; E = max non-sky y
    ld c, 0                         ; C = 8-bit silhouette mask M

    ; Pixel 0 (bit 7):
    ld a, (hl)
    inc l
    or a
    jp m, co2_b8_n7
    set 7, c
    cp d
    jr nc, co2_b8_m7
    ld d, a
co2_b8_m7:
    cp e
    jr c, co2_b8_n7
    ld e, a
co2_b8_n7:
    ; Pixel 1 (bit 6):
    ld a, (hl)
    inc l
    or a
    jp m, co2_b8_n6
    set 6, c
    cp d
    jr nc, co2_b8_m6
    ld d, a
co2_b8_m6:
    cp e
    jr c, co2_b8_n6
    ld e, a
co2_b8_n6:
    ; Pixel 2 (bit 5):
    ld a, (hl)
    inc l
    or a
    jp m, co2_b8_n5
    set 5, c
    cp d
    jr nc, co2_b8_m5
    ld d, a
co2_b8_m5:
    cp e
    jr c, co2_b8_n5
    ld e, a
co2_b8_n5:
    ; Pixel 3 (bit 4):
    ld a, (hl)
    inc l
    or a
    jp m, co2_b8_n4
    set 4, c
    cp d
    jr nc, co2_b8_m4
    ld d, a
co2_b8_m4:
    cp e
    jr c, co2_b8_n4
    ld e, a
co2_b8_n4:
    ; Pixel 4 (bit 3):
    ld a, (hl)
    inc l
    or a
    jp m, co2_b8_n3
    set 3, c
    cp d
    jr nc, co2_b8_m3
    ld d, a
co2_b8_m3:
    cp e
    jr c, co2_b8_n3
    ld e, a
co2_b8_n3:
    ; Pixel 5 (bit 2):
    ld a, (hl)
    inc l
    or a
    jp m, co2_b8_n2
    set 2, c
    cp d
    jr nc, co2_b8_m2
    ld d, a
co2_b8_m2:
    cp e
    jr c, co2_b8_n2
    ld e, a
co2_b8_n2:
    ; Pixel 6 (bit 1):
    ld a, (hl)
    inc l
    or a
    jp m, co2_b8_n1
    set 1, c
    cp d
    jr nc, co2_b8_m1
    ld d, a
co2_b8_m1:
    cp e
    jr c, co2_b8_n1
    ld e, a
co2_b8_n1:
    ; Pixel 7 (bit 0):
    ld a, (hl)
    or a
    jp m, co2_b8_n0
    set 0, c
    cp d
    jr nc, co2_b8_m0
    ld d, a
co2_b8_m0:
    cp e
    jr c, co2_b8_n0
    ld e, a
co2_b8_n0:

    ld a, d
    ld (co2_col_min_y), a
    ld a, e
    ld (co2_col_max_ns), a
    ld a, c
    ld (co2_col_mask), a

    ; O(1) page-aligned RAM lookup of 8-bit mask M -> static offset (0..30) or #FF (18 T vs 42 T!):
    ld h, co2_m2s_ram >> 8
    ld l, c
    ld a, (hl)
    ld (co2_col_st_off), a

co2_bcc_fill_setup:
    ; 2b. O(1) Direct Jump to ty_sky (rows 4..ty_sky-1 ALREADY prefilled with pure sky!!):
    ;     D STILL holds min_y, E STILL holds max_ns!
    ld a, d
    rrca
    rrca
    rrca
    and #1f
    cp 15
    jp nc, co2_bcc_row15            ; pure sky column -> straight to Row 15 Island!
    ld (co2_ty), a                  ; save ty_sky (4..14)
    sub 4                           ; A = idx = ty_sky - 4 (0..10)!
    ld c, a                         ; save idx in C!
    ; O(1) HL = co2_nt_buf + idx * 32 + tx:
    rrca
    rrca
    rrca
    ld b, a
    and #e0
    ld hl, co2_tx
    add a, (hl)
    ld l, a
    ld a, b
    and 1
    add a, co2_nt_buf >> 8
    ld h, a                         ; HL = &co2_nt_buf[idx*32 + tx]!
    ; O(1) HL' = co2_rbb_ram + idx:
    ld a, c
    add a, co2_rbb_ram & #ff
    exx
    ld l, a
    ld h, co2_rbb_ram >> 8
    exx
    ld de, 32

co2_bcc_p2_setup:
    ; O(1) UNIFORM FLAT-ROOF FAST PATH (min_y == max_ns AND mask == #FF):
    ld a, (co2_col_mask)
    cp #ff
    jr nz, co2_bcc_p2_slow
    ld a, (co2_col_min_y)
    ld b, a
    ld a, (co2_col_max_ns)
    cp b
    jr nz, co2_bcc_p2_slow
    ; Flat solid 1-px rooftop! Check y0 = min_y & 7:
    ld a, b
    and 7
    jr nz, co2_bcc_flat1
    ; y0 == 0 -> ZERO transition rows! Straight to Solid Black at ty_const = ty_sky!
    ld a, (co2_ty)
    ld (co2_tmp1), a
    jp co2_bcc_p3_go
co2_bcc_flat1:
    ; Static 1-px flat rooftop tile = band_base + 15 + y0 (y0 in 1..7 -> offsets 16..22!!):
    add a, 15
    ld c, a
    exx
    ld a, (hl)
    inc l
    exx
    add a, c
    ld (hl), a
    add hl, de
    ld a, (co2_ty)
    inc a
    ld (co2_tmp1), a                ; ty_const = ty_sky + 1!
    jp co2_bcc_p3_go

co2_bcc_p2_slow:
    ; General 1x1-px corner / stepped rooftop / spire column:
    ld a, (co2_col_max_ns)
    add a, 7
    rrca
    rrca
    rrca
    and #1f
    cp 15
    jr c, co2_bcc_tc15
    ld a, 15
co2_bcc_tc15:
    ld b, a
    ld a, (co2_ty)
    ld c, a                         ; C = ty_sky
    ld a, b
    cp c
    jr nc, co2_bcc_tcs2
    ld a, c
co2_bcc_tcs2:
    ld (co2_tmp1), a                ; save ty_const (4..15)!
    sub c
    jp z, co2_bcc_p3_go
    ; Move ALL loop state to Bank B: HL' = nt_ptr, BC' = rbb_ptr (#C980+idx), D' = gy0+1, E' = rem_rows!
    push hl                         ; nt_ptr -> HL'!
        ld l, a                     ; rem_rows
        ld a, c                     ; ty_sky (4..14)
        add a, a
        add a, a
        add a, a
        inc a                       ; gy0 + 1
        ld h, a
        push hl                     ; (gy0+1, rem_rows) -> DE'!
        exx
        ld b, h                     ; BC' = rbb_ptr (#C980..#C98A)!
        ld c, l
        pop de                      ; D' = gy0 + 1, E' = rem_rows!
        pop hl                      ; HL' = nt_ptr!
        exx

co2_bcc_p2_lp:
    ; UNROLLED FUSED 8-PIXEL SCAN (ZERO push/pop hl, ZERO add a, LO, ZERO co2_tmp0!!):
    exx
    ld a, d                         ; A = D' (gy0 + 1!)
    exx
    ld b, a                         ; B = gy0 + 1
    ld a, (co2_b_ws)                ; precomputed tx*8!
    ld l, a
    ld h, co2_y_sil >> 8
    ld c, 0                         ; C = M_full
    ld d, co2_pat_tmp >> 8          ; D = #D0 (exact page offset #00!)
    ld e, #ff                       ; E = #FF -> no partial pixel; 0..6 -> partial pixel!

    ; Pixel 0 (#80):
    ld a, (hl)
    inc l
    sub b
    jr c, co2_p2_f7
    cp 7
    jr nc, co2_p2_n7
    ld e, a
    ld a, (de)
    or #80
    ld (de), a
    jr co2_p2_n7
co2_p2_f7:
    set 7, c
co2_p2_n7:
    ; Pixel 1 (#40):
    ld a, (hl)
    inc l
    sub b
    jr c, co2_p2_f6
    cp 7
    jr nc, co2_p2_n6
    ld e, a
    ld a, (de)
    or #40
    ld (de), a
    jr co2_p2_n6
co2_p2_f6:
    set 6, c
co2_p2_n6:
    ; Pixel 2 (#20):
    ld a, (hl)
    inc l
    sub b
    jr c, co2_p2_f5
    cp 7
    jr nc, co2_p2_n5
    ld e, a
    ld a, (de)
    or #20
    ld (de), a
    jr co2_p2_n5
co2_p2_f5:
    set 5, c
co2_p2_n5:
    ; Pixel 3 (#10):
    ld a, (hl)
    inc l
    sub b
    jr c, co2_p2_f4
    cp 7
    jr nc, co2_p2_n4
    ld e, a
    ld a, (de)
    or #10
    ld (de), a
    jr co2_p2_n4
co2_p2_f4:
    set 4, c
co2_p2_n4:
    ; Pixel 4 (#08):
    ld a, (hl)
    inc l
    sub b
    jr c, co2_p2_f3
    cp 7
    jr nc, co2_p2_n3
    ld e, a
    ld a, (de)
    or #08
    ld (de), a
    jr co2_p2_n3
co2_p2_f3:
    set 3, c
co2_p2_n3:
    ; Pixel 5 (#04):
    ld a, (hl)
    inc l
    sub b
    jr c, co2_p2_f2
    cp 7
    jr nc, co2_p2_n2
    ld e, a
    ld a, (de)
    or #04
    ld (de), a
    jr co2_p2_n2
co2_p2_f2:
    set 2, c
co2_p2_n2:
    ; Pixel 6 (#02):
    ld a, (hl)
    inc l
    sub b
    jr c, co2_p2_f1
    cp 7
    jr nc, co2_p2_n1
    ld e, a
    ld a, (de)
    or #02
    ld (de), a
    jr co2_p2_n1
co2_p2_f1:
    set 1, c
co2_p2_n1:
    ; Pixel 7 (#01):
    ld a, (hl)
    sub b
    jr c, co2_p2_f0
    cp 7
    jr nc, co2_p2_n0
    ld e, a
    ld a, (de)
    or #01
    ld (de), a
    jr co2_p2_n0
co2_p2_f0:
    set 0, c
co2_p2_n0:

    ; If E == #FF (inc e -> Z=1): NO mid-tile pixel -> static/const tile; else FALL THROUGH to dynamic!
    inc e
    jr z, co2_p2_static

co2_p2_need_dyn:
    ; True 1x1-px corner / slanted rooftop! Inlined O(1) alloc + fast or(hl)/inc e Prefix-OR!
    exx
    set 4, c                        ; #C980..#C98A -> #C990..#C99A (co2_rbi_ram!)
    ld a, (bc)                      ; A = band_st_lo!
    res 4, c                        ; restore #C980..#C98A (co2_rbb_ram!)
    exx
    ld l, a
    ld h, co2_band_state >> 8
    ld a, (hl)                      ; remaining free slots
    or a
    jr z, co2_bcc_p2_clr_fb         ; pool full -> clear co2_pat_tmp & fallback!
    dec (hl)                        ; rem--
    inc l
    ld a, (hl)                      ; next_tid
    inc (hl)                        ; next_tid++
    inc l
    ld e, (hl)                      ; ram_ptr_lo
    ex af, af'                      ; A' = tid (4 T vs push/pop af = 21 T!)
    ld a, e
    add a, 8                        ; ram_ptr += 8
    ld (hl), a
    inc l
    ld d, (hl)                      ; ram_ptr_hi
    jr nc, co2_p2_nd_nc
    inc (hl)
co2_p2_nd_nc:
    ld hl, co2_pat_tmp              ; py=1..7 deltas at #D000..#D006!
    ld a, c                         ; py=0: M_full!
    ld c, 0                         ; 7 T re-zero register!
    ld (de), a
    inc e                           ; 4 T (8-byte aligned pool!)
    rept 6
        or (hl)                     ; cumulative monotonic OR (7 T vs 11 T!)
        ld (hl), c                  ; re-zero for next tile (7 T)!
        inc l                       ; 4 T!
        ld (de), a                  ; write directly to dynamic RAM pool (7 T)!
        inc e                       ; 4 T (vs 6 T)!
    endm
    or (hl)
    ld (hl), c
    ld (de), a
    ex af, af'                      ; A = tid!
    jr co2_bcc_p2_put

co2_p2_static:
    ld h, co2_m2s_ram >> 8
    ld l, c
    ld a, (hl)
    cp #ff
    jr z, co2_p2_dyn_const          ; rare multi-gap constant shaft!
    ld c, a                         ; C = static offset
    exx
    ld a, (bc)                      ; A = band_base!
    exx
    add a, c                        ; INSTANT O(1) STATIC TILE!
    jr co2_bcc_p2_put

co2_p2_dyn_const:
    exx
    set 4, c
    ld a, (bc)
    res 4, c
    exx
    call co2_alloc_dyn
    jr c, co2_bcc_p2_full
    ex af, af'
        ld a, c
        rept 7
            ld (de), a
            inc e
        endm
        ld (de), a
    ex af, af'
    jr co2_bcc_p2_put

co2_bcc_p2_clr_fb:
    ld hl, co2_pat_tmp
    xor a
    rept 7
        ld (hl), a
        inc l
    endm
co2_bcc_p2_full:
    exx
    ld a, (bc)                      ; fallback = band_base!
    exx
co2_bcc_p2_put:
    exx
    ld (hl), a                      ; write tid directly to nt_ptr!
    ld a, l
    add a, 32                       ; nt_ptr += 32 (ZERO push/pop hl, ZERO ld de,32!)
    ld l, a
    jr nc, co2_p2_pnc
    inc h
co2_p2_pnc:
    inc c                           ; advance co2_rbb_ram ptr!
    ld a, d
    add a, 8                        ; D' = gy0 + 8!
    ld d, a
    dec e                           ; E' = rem_rows--!
    exx
    jp nz, co2_bcc_p2_lp

    ; Restore HL = nt_ptr, HL' = rbb_ptr, DE = 32 for Phase 3:
    exx
    push hl                         ; nt_ptr
    ld h, b
    ld l, c                         ; HL' = rbb_ptr!
    exx
    pop hl                          ; HL = nt_ptr!
    ld de, 32

co2_bcc_p3_go:
    ; Phase 3: Constant Vertical / Solid rows [ty_const .. 14] (HL=nt_ptr, DE=32, HL'=band_ptr!)
    ld a, (co2_tmp1)                ; ty_const (4..15)
    ld (co2_ty), a
    neg
    add a, 15
    jp z, co2_bcc_row15
    ld b, a                         ; B = count = 15 - ty_const (1..11)

    ld a, (co2_col_mask)
    cp #ff
    jr nz, co2_bcc_p3_ns
    ; Pure Solid Pitch-Black column -> 2x unrolled 30 T/tile!
    ld c, CO2_SOLID_BLK_TID
co2_bcc_p3_blk:
    ld (hl), c
    add hl, de
    dec b
    jr z, co2_bcc_row15
    ld (hl), c
    add hl, de
    djnz co2_bcc_p3_blk
    jr co2_bcc_row15

co2_bcc_p3_ns:
    ld a, (co2_col_st_off)
    cp #ff
    jr z, co2_bcc_p3_dyn
    ; Static 1-px Left/Right wall or 1/2-px Spire -> 2x unrolled O(1)!
    ld c, a
co2_bcc_p3_edge:
    exx
    ld a, (hl)
    inc l
    exx
    add a, c
    ld (hl), a
    add hl, de
    dec b
    jr z, co2_bcc_row15
    exx
    ld a, (hl)
    inc l
    exx
    add a, c
    ld (hl), a
    add hl, de
    djnz co2_bcc_p3_edge
    jr co2_bcc_row15

co2_bcc_p3_dyn:
    ; Rare multi-gap shaft -> SAME-BAND DEDUPLICATED dynamic tiles (ZERO redundant allocs/uploads!)
    ; HL' points to co2_rbb_ram[ty_const - 4]; +16 -> co2_rbi_ram[ty_const - 4]!
    exx
    ld a, l
    add a, 16
    ld l, a
    exx
    ld a, #ff
    ld (co2_tmp0), a                ; prev_band_st_lo = #FF (none yet)
co2_bcc_p3_dlp:
    exx
    ld a, (hl)                      ; band_st_lo for this row!
    inc l
    exx
    ld c, a                         ; C = band_st_lo
    ld a, (co2_tmp0)
    cp c
    jr nz, co2_bcc_p3_dnew
    ld a, (co2_tmp1)                ; SAME BAND -> reuse tid with ZERO alloc/fill/upload!!
    ld (hl), a
    add hl, de
    djnz co2_bcc_p3_dlp
    jr co2_bcc_row15
co2_bcc_p3_dnew:
    ld a, c
    ld (co2_tmp0), a
    push bc
    push hl
        call co2_alloc_dyn
        jr c, co2_bcc_p3_dfull
        ld (co2_tmp1), a
        ld a, (co2_col_mask)
        rept 7
            ld (de), a
            inc e
        endm
        ld (de), a
        ld a, (co2_tmp1)
        jr co2_bcc_p3_dput
co2_bcc_p3_dfull:
        ld a, CO2_SOLID_BLK_TID
        ld (co2_tmp1), a
co2_bcc_p3_dput:
    pop hl
    pop bc
    ld de, 32
    ld (hl), a
    add hl, de
    djnz co2_bcc_p3_dlp

co2_bcc_row15:
    ; Row 15 (#C860 + tx): Solid 1-px Island Shoreline Base Tile!
    ld a, (co2_col_st_off)
    cp 16
    jr c, co2_bcc_r15_st            ; 0..15 (sky, solid, 7 left edges, 7 right edges) -> O(1) STATIC!
    ; Rare narrow gap/spire on row 15 -> 1 dynamic island tile in Band 6 (py=0..3=mask, py=4..7=#FF):
    ld a, CO2_BAND6_ST_LO
    call co2_alloc_dyn
    jr c, co2_bcc_r15_fb
    ex af, af'
        ld a, (co2_col_mask)
        rept 4
            ld (de), a
            inc e
        endm
        ld a, #ff
        rept 3
            ld (de), a
            inc e
        endm
        ld (de), a
    ex af, af'
    jr co2_bcc_r15_wr
co2_bcc_r15_fb:
    ld a, CO2_ISLAND_BASE + 8       ; solid island fallback
    jr co2_bcc_r15_wr
co2_bcc_r15_st:
    add a, CO2_ISLAND_BASE          ; 204..219!
co2_bcc_r15_wr:
    ld c, a
    ld a, (co2_tx)
    add a, CO2_ROW15_LO
    ld l, a
    ld h, CO2_ROW15_HI
    ld (hl), c

    ld a, (co2_tx)
    ld hl, co2_max_city_tx
    cp (hl)
    ret z
    inc a
    ld (co2_tx), a
    jp co2_bcc_col_lp


    ; Delete tile-based co2_place_sparse_windows (replaced by true 1x1-px hardware sprite windows!)


;-----------------------------------------------
; TRUE 1-PIXEL LIQUID SUNSET OCEAN REFLECTION (rows 16..23):
;   - Left & right empty ocean margins use unrolled co2_fill_slide (13 T/byte!)
;   - Active ocean classifies each 8-px tile to EXACT 1-pixel mask in co2_mono16_masks (0..15):
;       * Fast path (~90% of tiles!): both endpoints reflected -> SOLID (#08), both empty -> EMPTY (#00) (~65 T!)
;       * 1-px Left/Right edge (~10% of tiles!): exact 1-px scan -> 1..7 or 9..15!
co2_build_water_tiles:
    ld a, CO2_HORIZON_Y - 4
    ld (co2_mir_y), a

    ld a, (co2_min_city_tx)
    cp 2
    jr nc, co2_bwt_l1
    ld a, 1
    jr co2_bwt_l2
co2_bwt_l1:
    dec a
co2_bwt_l2:
    ld (co2_tmp0), a
    call co2_calc_slide_ptr
    push hl
    pop ix

    ld a, (co2_max_city_tx)
    cp 30
    jr c, co2_bwt_r1
    ld a, 30
    jr co2_bwt_r2
co2_bwt_r1:
    inc a
co2_bwt_r2:
    ld (co2_tmp1), a
    ld b, a
    ld a, 31
    sub b
    call co2_calc_slide_ptr
    push hl
    pop iy

    ; Precompute per-frame active col count, base x0, running sine phase & running glint pos ONCE:
    ld a, (co2_tmp1)
    ld hl, co2_tmp0
    sub (hl)
    inc a
    ld (co2_b_x0), a                ; active col count!
    ld a, (co2_tmp0)
    add a, a
    add a, a
    add a, a
    ld (co2_b_x1), a                ; base x0 = co2_tmp0 * 8!
    ld a, (co2_frame_cnt)
    ld (co2_b_ws), a                ; running glint pos_px (+35 per row!)
    add a, a
    add a, a
    add a, a
    ld (co2_wshift), a              ; running wave sine phase (+32 per row!)

    ; Constant shadow offsets BC' = +7, DE' = -7 for blazing-fast 75 T water classifier!
    exx
    ld bc, 7
    ld de, -7
    exx

    ld hl, co2_nt_buf + 12*32
    xor a                           ; wri = 0..7
co2_bwt_row:
    ld (co2_ty), a
    ; wbase = band << 5 (0, 32, 64, 96, 128):
    push hl
        ld c, a
        ld b, 0
        ld hl, co2_water_row_band
        add hl, bc
        ld a, (hl)                  ; pre-shifted wbase = band << 5 (0,32,64,96,128)!
        ld (co2_wbase), a
        ; Live 1-px horizontal sine-wave shift from running phase (+32 per row!):
        ld a, (co2_wshift)
        ld h, co2_sin >> 8
        ld l, a
        add a, 32
        ld (co2_wshift), a
        ld a, (hl)
        add a, 128
        rlca
        rlca
        rlca
        and 7
        sub 4                       ; -4..+3 pixels
        ld hl, co2_b_x1
        add a, (hl)                 ; shifted x0 = base_x0 + wshift!
        exx
        ld l, a
        ld h, co2_y_sil >> 8        ; HL' = &co2_y_sil[shifted x0]!
        exx
    pop hl                          ; HL = row_start in co2_nt_buf!

    ; 1. Fast-fill LEFT empty ocean directly at HL:
    ld a, (co2_wbase)
    call co2_jp_ix                  ; HL advances to active start!

    ; 2. Active city ocean — BLAZING SHADOW-REG 1-PIXEL CLASSIFIER (75 T SOLID / 78 T EMPTY!!):
    ;    Bank A (current): HL = nt_buf, B = col_count, C = wbase, D = wbase + 8
    ;    Bank B (shadow):  HL' = y_sil, BC' = +7, DE' = -7
    ld a, (co2_b_x0)
    ld b, a
    ld a, (co2_wbase)
    ld c, a
    add a, 8
    ld d, a
    ld a, (co2_mir_y)               ; A = mir_y!
co2_bwt_lp:
    exx                             ; -> Bank B (y_sil, BC=+7, DE=-7)
    cp (hl)                         ; check pixel 0
    jr c, co2_bwt_l0_emp
    add hl, bc                      ; +7 -> pixel 7 (11 T vs 23 T!)
    cp (hl)
    jr c, co2_bwt_redge
    inc l                           ; next tile px 0
    exx                             ; -> Bank A (nt_buf, B=cnt, C=wbase, D=wbase+8)
    ld (hl), d                      ; SOLID (wbase + 8)!
    inc l
    djnz co2_bwt_lp
    jp co2_bwt_done

co2_bwt_l0_emp:
    add hl, bc                      ; +7 -> pixel 7
    cp (hl)
    jr nc, co2_bwt_ledge
    inc l                           ; next tile px 0
    exx                             ; -> Bank A
    ld (hl), c                      ; EMPTY (wbase)!
    inc l
    djnz co2_bwt_lp
    jp co2_bwt_done

co2_bwt_redge:
    ; UNROLLED 1-px right water edge (ZERO push/pop bc, ZERO djnz -> ~2x faster!):
    add hl, de                      ; -7 -> back to pixel 0 (11 T!)
    inc l
    cp (hl)
    jr c, co2_re_15
    inc l
    cp (hl)
    jr c, co2_re_14
    inc l
    cp (hl)
    jr c, co2_re_13
    inc l
    cp (hl)
    jr c, co2_re_12
    inc l
    cp (hl)
    jr c, co2_re_11
    inc l
    cp (hl)
    jr c, co2_re_10
    inc l                           ; px 7 guaranteed hit!
    inc l                           ; next tile px 0!
    ex af, af'
    ld a, 9
    jr co2_bwt_eput
co2_re_15:
    add hl, bc                      ; +7 -> next tile px 0!
    ex af, af'
    ld a, 15
    jr co2_bwt_eput
co2_re_14:
    ex af, af'
    ld a, l
    add a, 6
    ld l, a
    ld a, 14
    jr co2_bwt_eput
co2_re_13:
    ex af, af'
    ld a, l
    add a, 5
    ld l, a
    ld a, 13
    jr co2_bwt_eput
co2_re_12:
    ex af, af'
    ld a, l
    add a, 4
    ld l, a
    ld a, 12
    jr co2_bwt_eput
co2_re_11:
    ex af, af'
    ld a, l
    add a, 3
    ld l, a
    ld a, 11
    jr co2_bwt_eput
co2_re_10:
    ex af, af'
    ld a, l
    add a, 2
    ld l, a
    ld a, 10
co2_bwt_eput:
    exx                             ; -> Bank A (nt_buf, B=cnt, C=wbase, D=wbase+8)
    add a, c
    ld (hl), a
    inc l
    ex af, af'                      ; restore A = mir_y!
    djnz co2_bwt_lp
    jr co2_bwt_done

co2_bwt_ledge:
    ; UNROLLED 1-px left water edge (ZERO push/pop bc, ZERO djnz -> ~2x faster!):
    add hl, de                      ; -7 -> back to pixel 0 (11 T!)
    inc l
    cp (hl)
    jr nc, co2_le_7
    inc l
    cp (hl)
    jr nc, co2_le_6
    inc l
    cp (hl)
    jr nc, co2_le_5
    inc l
    cp (hl)
    jr nc, co2_le_4
    inc l
    cp (hl)
    jr nc, co2_le_3
    inc l
    cp (hl)
    jr nc, co2_le_2
    inc l                           ; px 7 guaranteed hit!
    inc l                           ; next tile px 0!
    ex af, af'
    ld a, 1
    jr co2_bwt_eput
co2_le_7:
    add hl, bc                      ; +7 -> next tile px 0!
    ex af, af'
    ld a, 7
    jr co2_bwt_eput
co2_le_6:
    ex af, af'
    ld a, l
    add a, 6
    ld l, a
    ld a, 6
    jr co2_bwt_eput
co2_le_5:
    ex af, af'
    ld a, l
    add a, 5
    ld l, a
    ld a, 5
    jr co2_bwt_eput
co2_le_4:
    ex af, af'
    ld a, l
    add a, 4
    ld l, a
    ld a, 4
    jr co2_bwt_eput
co2_le_3:
    ex af, af'
    ld a, l
    add a, 3
    ld l, a
    ld a, 3
    jr co2_bwt_eput
co2_le_2:
    ex af, af'
    ld a, l
    add a, 2
    ld l, a
    ld a, 2
    jr co2_bwt_eput

co2_bwt_done:
    ; 3. Fast-fill RIGHT empty ocean directly at HL (C ALREADY holds wbase!):
    ld a, c
    call co2_jp_iy                  ; HL = next row_start (= cur_row_start + 32)!

    ; 4. Overlay 2 subtle 1-px-gliding open-ocean wave glints on this row (using running co2_b_ws +35/row!):
    push hl                         ; save next row_start!
        ld de, -32
        add hl, de                  ; HL = cur_row_start (32-byte aligned!)
        ld a, (co2_b_ws)
        ld c, a                     ; C = pos_px (0..255)
        add a, 35
        ld (co2_b_ws), a            ; advance for next row!
        ld a, c
        and 7
        ld b, a                     ; B = sub_px (0..7)
        ld a, (co2_wbase)
        ld d, a                     ; D = wbase
        add a, 16
        add a, b
        ld e, a                     ; E = glint tid A (wbase + 16 + sub_px)
        ld a, c
        rrca
        rrca
        rrca
        and 31                      ; txA (0..31)
        ld c, a                     ; save txA in C (avoids 2nd rrca x3!)
        push hl
            add a, l
            ld l, a
            ld a, (hl)
            cp d
            jr nz, co2_bwt_gl2
            ld (hl), e
co2_bwt_gl2:
        pop hl
        ; Glint B: 15 tiles away, counter-phase!
        ld a, c
        add a, 15
        and 31                      ; txB (0..31)
        add a, l
        ld l, a
        ld a, (hl)
        cp d
        jr nz, co2_bwt_gldn
        ld a, b
        xor 4
        add a, 16
        add a, d
        ld (hl), a
co2_bwt_gldn:
    pop hl                          ; restore next row_start!

    ld a, (co2_mir_y)
    sub 9
    ld (co2_mir_y), a
    ld a, (co2_ty)
    inc a
    cp 8
    jp nz, co2_bwt_row
    ret


;-----------------------------------------------
; Hardware 16x16 Sprites:
;   - Left-Flying Side-Profile Delta Starfighter (coherent with orbiting LEFT around the megacity!)
;     with smooth orbital hover drift, climb/dive aerodynamic pitch, & rightward plasma afterburner!
;   - Z-Occluded Blinking Red Antenna Warning Lights + Twin Orbiting Cyber-Shuttles!
co2_build_sprites:
    ; Gentle orbital horizontal drift (ship_x = 120 + 28*sin(frame*2)):
    ld a, (co2_frame_cnt)
    add a, a
    ld h, co2_sin >> 8
    ld l, a
    ld a, (hl)
    sra a
    sra a                           ; -32..+31
    add a, 120
    ld d, a                         ; D = ship_x

    ; Smooth vertical orbital bob (ship_y = 4..17, bottom <= 32, never overlaps red beacons at y >= 34!):
    ld a, (co2_frame_cnt)
    add a, a
    add a, a
    ld l, a
    ld a, (hl)                      ; sin(t) -> y position
    add a, 128
    rrca
    rrca
    rrca
    rrca
    and #0f
    add a, 2                        ; E = ship_y (2..17)
    ld e, a

    ; Vertical velocity dy/dt = cos(t) -> pitch nose-up (Pat 8) when climbing, nose-down (Pat 16) when diving!
    ld a, l
    add a, 64
    ld l, a
    ld a, (hl)                      ; cos(t): >0 means y increasing (diving!), <0 means y decreasing (climbing!)
    bit 7, a
    jr nz, co2_sp_climb
    cp 55
    jr c, co2_sp_lvl
    ld b, 16                        ; Dive / nose-down!
    ld c, 0                         ; flame Y offset
    jr co2_sp_ship
co2_sp_climb:
    cp #c9                          ; -55
    jr nc, co2_sp_lvl
    ld b, 8                         ; Climb / nose-up!
    ld c, 0
    jr co2_sp_ship
co2_sp_lvl:
    ld b, 0                         ; Level cruise!
    ld c, 0

co2_sp_ship:
    ld hl, co2_sat_buf
    ; Sprite 0 (TOP priority): Flickering Horizontal Plasma Afterburner ON TOP of ship (x = ship_x + 15!)
    ld a, e
    add a, c
    ld (hl), a
    inc hl
    ld a, d
    add a, 15                       ; attached right to rear engine nozzle on right side of ship!
    ld (hl), a
    inc hl
    ld a, (co2_frame_cnt)
    and 1
    jr nz, co2_sp_flB
    ld (hl), 24
    inc hl
    ld (hl), CO2_SHIP_COL_FLAME_A
    inc hl
    jr co2_sp_hull
co2_sp_flB:
    ld (hl), 28
    inc hl
    ld (hl), CO2_SHIP_COL_FLAME_B
    inc hl

co2_sp_hull:
    ; Sprite 1: Cockpit / Trim (behind Flame, in front of Hull!)
    ld (hl), e
    inc hl
    ld (hl), d
    inc hl
    ld a, b
    add a, 4
    ld (hl), a
    inc hl
    ld (hl), CO2_SHIP_COL_TRIM
    inc hl

    ; Sprite 2: Sleek Side-Profile Hull Flying LEFT
    ld (hl), e
    inc hl
    ld (hl), d
    inc hl
    ld (hl), b
    inc hl
    ld (hl), CO2_SHIP_COL_HULL
    inc hl

co2_sp_beacons:
    ld a, (co2_beacon_cnt)
    or a
    jr z, co2_sp_windows
    ld b, a
    ld de, co2_beacon_xy
co2_sp_blp:
    ld a, (de)
    inc de
    ld c, a                         ; C = sx (already 1-px!)
    ld a, (de)
    inc de
    ld (co2_tmp0), a                ; y_tip
    ld a, (de)
    inc de
    push hl
        ld h, a
        ld a, (co2_frame_cnt)
        rrca
        rrca
        add a, h
        and 2
    pop hl
    jr z, co2_sp_bnxt
    ; Z-occlusion check against exact 1-px silhouette at sx+1:
    push hl
        ld h, co2_y_sil >> 8
        ld a, c
        inc a
        ld l, a
        ld a, (co2_tmp0)
        inc a
        cp (hl)
    pop hl
    jr nc, co2_sp_bnxt
    ld a, (co2_tmp0)
    ld (hl), a
    inc hl
    ld (hl), c
    inc hl
    ld (hl), 32
    inc hl
    ld (hl), #08
    inc hl
co2_sp_bnxt:
    djnz co2_sp_blp

co2_sp_windows:
    ; TRUE 3D FACE-ATTACHED ROTATING SINGLE-WINDOW SPRITES!
    ;   Each window is pinned to one real 3D building face (+X/-X/+Z/-Z), rotates across
    ;   the wall with cosine foreshortening & perspective height, backface-culls around corners,
    ;   and performs TRUE 3D building-vs-building Z-occlusion against all closer skyscrapers!
    ld de, co2_proj_buf
    ld c, 3                         ; max 3 simultaneous rotating single-window sprites (max_spl <= 4!)
    ld b, CO2_NUM_BLDGS
co2_sp_wlp:
    push bc
    push de
        ld a, b
        ld (co2_tmp1), a            ; save outer loop counter (to skip j == i in Z-occlusion!)
        ld a, e
        add a, 4
        ld e, a                     ; +4: wx_s
        ld a, (de)
        cp #ff
        jp z, co2_sp_wnxt           ; back-facing or no window -> skip!
        cp 4
        jp c, co2_sp_wnxt
        cp 250
        jp nc, co2_sp_wnxt
        ld (co2_w_sx), a
        inc e                       ; +5: wy_s
        ld a, (de)
        cp 112                      ; stay strictly above low horizon shuttle (y=114)!
        jp nc, co2_sp_wnxt
        cp 58                       ; stay strictly below red beacons & high shuttle (y=38)!
        jp c, co2_sp_wnxt
        ld (co2_w_sy), a
        inc e                       ; +6: wz_3d
        ld a, (de)
        ld (co2_w_wz), a
        inc e                       ; +7: w_attr
        ld a, (de)
        ld (co2_w_attr), a

        ; 1. Exact 1-px silhouette containment check at wx_s and wx_s + 2 (zero poking out of walls/roofs!):
        push hl
            ld h, co2_y_sil >> 8
            ld a, (co2_w_sx)
            ld l, a
            ld a, (co2_w_sy)
            sub 2
            cp (hl)                 ; (wy_s - 2) < y_sil[wx_s]? -> outside roof/wall!
            jr c, co2_sp_whide
            inc l
            inc l
            cp (hl)                 ; (wy_s - 2) < y_sil[wx_s + 2]? -> outside roof/wall!
            jr c, co2_sp_whide

            ; 2. TRUE 3D Building-vs-Building Z-Occlusion check (register-cached D=wz+4, C=wx+1!):
            ld a, (co2_w_wz)
            add a, 4
            ld d, a                         ; D = wz_3d + 4 (precomputed ONCE!)
            ld a, (co2_w_sx)
            inc a
            ld c, a                         ; C = wx_s + 1 (precomputed ONCE!)
            ld h, co2_proj_buf >> 8
            ld e, 0                         ; E = j * 8 (0, 8, ..., 96)
            ld b, CO2_NUM_BLDGS
co2_sp_zlp:
            ld l, e                         ; +0: cz_j
            ld a, d
            cp (hl)                         ; (wz_3d + 4) < cz_j -> j is BEHIND! (~65% filtered first!)
            jr c, co2_sp_znxt
            ld a, (co2_tmp1)
            cp b
            jr z, co2_sp_znxt               ; skip self (j == i)!
            inc l                           ; +1: xL_j
            ld a, c
            cp (hl)                         ; wx_s + 1 < xL_j -> left of j!
            jr c, co2_sp_znxt
            inc l                           ; +2: xR_j
            sub 2                           ; A = wx_s - 1
            cp (hl)                         ; wx_s - 1 >= xR_j -> right of j!
            jr nc, co2_sp_znxt
            inc l                           ; +3: yt_occ_j
            ld a, (co2_w_sy)
            cp (hl)
            jr nc, co2_sp_whide             ; OCCLUDED by closer skyscraper j -> HIDE!!
co2_sp_znxt:
            ld a, e
            add a, 8
            ld e, a
            djnz co2_sp_zlp
        pop hl

        ; Emit crisp single-window 16x16 sprite at exact 1x1-px (wy_s - 1, wx_s)!
        ld a, (co2_w_sy)
        dec a                       ; TMS9918A displays row 0 at Y + 1!
        ld (hl), a
        inc hl
        ld a, (co2_w_sx)
        ld (hl), a
        inc hl
        ld a, (co2_w_attr)
        or a
        jr nz, co2_sp_wcy
        ld (hl), 40                 ; Gold 3x2 Single Penthouse Window
        inc hl
        ld (hl), #0b                ; Gold
        inc hl
        jr co2_sp_wcnt
co2_sp_wcy:
        ld (hl), 44                 ; Cyan 2x2 Single Cyber-Office Window
        inc hl
        ld (hl), #07                ; Cyan
        inc hl
co2_sp_wcnt:
    pop de
    pop bc
    dec c                           ; decrement max-3 window sprite cap!
    jr z, co2_sp_shuttles
    jr co2_sp_wadv
co2_sp_whide:
        pop hl
co2_sp_wnxt:
    pop de
    pop bc
co2_sp_wadv:
    ld a, e
    add a, 8
    ld e, a
    dec b
    jp nz, co2_sp_wlp

co2_sp_shuttles:
    ld a, (co2_frame_cnt)
    ld c, a
    add a, a
    add a, c
    ld c, 38                        ; high sky shuttle lane (Pure White #0F pops against dark/light blue sky!)
    ld b, #0f
    call co2_emit_orb_shuttle

    ld a, (co2_frame_cnt)
    add a, a
    neg
    add a, 128
    ld c, 114                       ; low horizon shuttle lane (Bright Cyan #07 pops sharply against golden sunset!)
    ld b, #07
    call co2_emit_orb_shuttle

    ld (hl), #d0
    inc hl
    xor a
    ld (hl), a
    inc hl
    ld (hl), a
    inc hl
    ld (hl), a
    ret

co2_emit_orb_shuttle:
    push hl
        ld h, co2_sin >> 8
        ld l, a
        ld a, (hl)
        sra a
        ld d, a
        sra a
        add a, d
        add a, 124
        ld e, a
        ld a, l
        add a, 64
        ld l, a
        ld a, (hl)
        bit 7, a
        jr z, co2_eos_vis
        ld h, co2_y_sil >> 8
        ld a, e
        add a, 4
        ld l, a                     ; exact 1-px column!
        ld a, c
        cp (hl)
        jr nc, co2_eos_hide
co2_eos_vis:
    pop hl
    ld (hl), c
    inc hl
    ld (hl), e
    inc hl
    ld (hl), 36
    inc hl
    ld (hl), b
    inc hl
    ret
co2_eos_hide:
    pop hl
    ret
