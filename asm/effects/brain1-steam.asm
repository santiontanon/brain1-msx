;-----------------------------------------------
; 60.00 FPS BRAIN 1 Living Red/Blue Volumetric Steam Scene (brain1-steam.asm)
;
; Architecture:
;   - 100% Universal Standard MSX1 Screen 2 (R0=#02, R1=#E2, R3=#FF, R4=#03, RG1SAV=#E2)
;   - Top Third (Rows 0..7) is pure #1 Black; Middle + Bottom Thirds (Rows 8..23) unpack
;     from ZX0 (art/brain1-floor-chrome-msx.png w/ BRAIN aligned to exact 8x8 tile bounds!)
;   - 52 BRAIN letter tiles (Rows 10..13, cols 7..9/11..13/15..17/19/21..23) stay 100% static!
;   - 83 active non-letter steam tiles (Rows 9..13 = y=72..111: 32 solid + 51 dome-rim tiles;
;     25 empty outer tiles skipped) animate at LOCKED 60.00 FPS NTSC & 50.00 FPS PAL!
;   - Dual-layer 1x1-pixel Bayer-dithered rising + sine-swaying volumetric plumes:
;       * Layer A: rises @ 20 px/s (+1 every 3 frames) w/ gentle S-curve horizontal sway
;       * Layer B: rises @ 30 px/s (+1 every 2 frames) w/ opposite turbulence counter-sway
;       * Left (cols 0..15, Red #6/#8) & Right (cols 16..31, Blue #4/#5) use uncorrelated
;         phase offsets (+19 / +37) so red & blue plumes billow completely independently!
;       * Boot pre-shifts 8 horizontal sub-pixel banks (column-major 16 cols x 72 B) so runtime
;         needs ZERO bit-shifting and ZERO vertical wrap checks (>= 37 T active VRAM gap safe!)
;   - ALL 32 hardware sprites remain 100% FREE!
;-----------------------------------------------

B1S_SAT_ADDR:       equ #1b00
B1S_ROW_CNT:        equ 5           ; Rows 9..13 (y = 72..111)
B1S_FIRST_PG_HI:    equ #09         ; VRAM #0900 = Row 9 Pattern Table
B1S_COL_STRIDE:     equ 72          ; 64 vertical scanlines + 8 wrap copy bytes per col
B1S_BANK_SIZE:      equ 16 * B1S_COL_STRIDE  ; 1,152 B per horizontal shift bank
B1S_RIGHT_OFF_A:    equ 19          ; vertical phase offset for Right Blue Layer A
B1S_RIGHT_OFF_B:    equ 37          ; vertical phase offset for Right Blue Layer B
B1S_LAYER_B_YOFF:   equ 29          ; vertical decorrelation between Layer A and Layer B
B1S_LAYER_B_XOFF:   equ 7           ; horizontal decorrelation between Layer A and Layer B


;-----------------------------------------------
; Initialize BRAIN 1 Steam Scene (call while display is blanked!):
;   - b1s_init:                  standalone full init (#11 top CT, blasts #2800/#3000 CT, builds steam, presents frame 0)
;   - b1s_init_white_with_steam: fade-ready init (#FF full CT for blinding white flash, builds ALL 8 steam banks
;                                AND paints frame 0 of procedural steam into VRAM PG while blanked white -> 0 ms gap after fade!)
;   - b1s_init_steam_banks:      builds 8 pre-shifted steam banks in pure RAM & stages frame 0
IFNDEF DEMO_INTEGRATED
b1s_init:
    call b1s_init_art_common

    ; Clear Top Third tile 0 CT (#2000..#2007 = #11; entire Top Third NT maps to tile 0!) & blast Mid + Bot CT:
    ld hl, #2000
    call vdp_set_write_addr
    ld a, #11
    ld de, 8
    call b1s_fill_vram_init

    ld hl, b1s_ct_mid_comp
    ld de, b1s_unpack_buf
    call dzx0
    ld hl, #2800
    call vdp_set_write_addr
    ld hl, b1s_unpack_buf
    ld de, 2048
    call b1s_blast_vram_init

    ld hl, b1s_ct_bot_comp
    ld de, b1s_unpack_buf
    call dzx0
    ld hl, #3000
    call vdp_set_write_addr
    ld hl, b1s_unpack_buf
    ld de, 2048
    call b1s_blast_vram_init

    call b1s_init_steam_banks
    jp b1s_present_vblank
ENDIF

b1s_init_white_with_steam:
IFDEF DEMO_OVERLAY
    ; Copy 6-byte ROM art pointer table [pg_mb_comp, steam_tex_comp, evap_comp] into overlay RAM:
    ld de, b1s_ovl_art_ptrs
    ld bc, 6
    ldir
ENDIF
    call b1s_init_art_common

    ; Fill Top Third tile 0 CT (#2000..#2007) & Mid+Bot CT (#2800..#37FF) with #FF pure white!
    ld hl, #2000
    call vdp_set_write_addr
    ld a, #ff
    ld de, 8
    call b1s_fill_vram_init
    ld hl, #2800
    call vdp_set_write_addr
    ld a, #ff
    ld de, 4096
    call b1s_fill_vram_init

    ; Prebuild ALL 8 pre-shifted steam banks & paint frame 0 into VRAM PG right now behind white!
    call b1s_init_steam_banks
    jp b1s_present_vblank

b1s_init_art_common:
    ; 1. Program Name Table (#1800..#1AFF):
    ;    - Top Third (#1800..#18FF): ALL tile 0 (pure solid backdrop -> fading Top Third needs only 8 B!)
    ;    - Middle & Bottom Thirds (#1900..#1AFF): 1-to-1 identity 0..255 x 2
    ld hl, #1800
    call vdp_set_write_addr
    xor a
    ld b, 0
b1s_in_nt_top:
    out (VDP_DATA), a
    djnz b1s_in_nt_top
    ld c, 2
b1s_in_nt_th:
    xor a
    ld b, 0
b1s_in_nt_lp:
    out (VDP_DATA), a
    inc a
    djnz b1s_in_nt_lp
    dec c
    jr nz, b1s_in_nt_th

    ; 2. Clear Top Third tile 0 PG (#0000..#0007 = #00; all 256 Top Third cells use tile 0!):
    ld hl, #0000
    call vdp_set_write_addr
    xor a
    ld de, 8
    call b1s_fill_vram_init

    ; 3. Unpack Middle + Bottom Pattern Table (4,096 B) -> VRAM #0800..#17FF:
IFDEF DEMO_OVERLAY
    ld hl, (b1s_ovl_pg_ptr)
ELSE
    ld hl, b1s_pg_mb_comp
ENDIF
    ld de, b1s_unpack_buf
    call dzx0
    ld hl, #0800
    call vdp_set_write_addr
    ld hl, b1s_unpack_buf
    ld de, 4096
    call b1s_blast_vram_init

    ; 4. Hide all hardware sprites (SAT[0] = #D0):
    ld hl, B1S_SAT_ADDR
    call vdp_set_write_addr
    ld a, #d0
    out (VDP_DATA), a
    ret

b1s_init_steam_banks:
    ; 1. Unpack evaporation dome rim masks (240 B) -> b1s_evap_buf:
IFDEF DEMO_OVERLAY
    ld hl, (b1s_ovl_evap_ptr)
ELSE
    ld hl, b1s_evap_comp
ENDIF
    ld de, b1s_evap_buf
    call dzx0

    ; 2. Unpack 128x64 raw row-major steam texture (1,024 B) -> b1s_tex_tmp (#DC00..#DFFF),
    ;    transpose into column-major Shift 0 (#C000..#C47F), then generate Shifts 1..7!
IFDEF DEMO_OVERLAY
    ld hl, (b1s_ovl_tex_ptr)
ELSE
    ld hl, b1s_steam_tex_comp
ENDIF
    ld de, b1s_tex_tmp
    call dzx0
    call b1s_build_shift_banks

    ; 3. Initialize motion counters & stage initial steam frame in pure RAM:
    xor a
    ld (b1s_frame_cnt), a
    ld (b1s_frame_ready), a
    ld (b1s_scroll_a), a
    ld (b1s_scroll_a_div), a
    ld (b1s_scroll_b), a
    ld (b1s_wave_a), a
    ld a, 96
    ld (b1s_wave_b), a
    jp b1s_render_frame


b1s_fill_vram_init:
    ld b, a
b1s_fvi_lp:
    ld a, b
    out (VDP_DATA), a
    dec de
    ld a, d
    or e
    jr nz, b1s_fvi_lp
    ret

b1s_blast_vram_init:
    ld c, VDP_DATA
b1s_bvi_lp:
    outi
    dec de
    ld a, d
    or e
    jr nz, b1s_bvi_lp
    ret


;-----------------------------------------------
; Build 8 Pre-Shifted Column-Major Steam Banks (Shifts 0..7 @ #C000..#E3FF):
;   - Shift 0 transposed from row-major b1s_tex_tmp (16 B x 64 @ #DC00) -> #C000 (16 cols x 72 B)
;   - Shifts 1..7 each rotate the previous shift RIGHT by 1 pixel across the 16 circular columns!
b1s_build_shift_banks:
    ; Step A: Transpose b1s_tex_tmp (16 cols x 64 rows) -> Shift 0 (#C000, 16 cols x 72 B):
    ld de, b1s_steam_banks          ; DE = destination col 0 in Shift 0
    ld c, 0                         ; C = col index 0..15
b1s_bsb_c0:
    ld h, b1s_tex_tmp >> 8
    ld l, c                         ; HL = &b1s_tex_tmp[0][col]
    push de                         ; save start of col c (for 8-byte wrap copy!)
    ld b, 64
b1s_bsb_r0:
    ld a, (hl)
    ld (de), a
    inc de
    ld a, l
    add a, 16
    ld l, a
    jr nc, b1s_bsb_nc0
    inc h
b1s_bsb_nc0:
    djnz b1s_bsb_r0
    ; Copy first 8 rows of this col into wrap slots 64..71:
    pop hl                          ; HL = start of col c in Shift 0
    push bc
    ld bc, 8
    ldir                            ; DE now points cleanly to start of col (c + 1)!
    pop bc
    inc c
    ld a, c
    cp 16
    jr nz, b1s_bsb_c0

    ; Step B: Generate Shifts s = 1..7 by rotating Shift (s-1) RIGHT by 1 pixel!
    ;   For each row y = 0..71, rotate the 16 column bytes at offset (col * 72 + y)!
    ld hl, b1s_steam_banks          ; HL = src bank (Shift s-1)
    ld de, b1s_steam_banks + B1S_BANK_SIZE ; DE = dst bank (Shift s)
    ld a, 7                         ; 7 shifts to generate (1..7)
b1s_bsb_sh_lp:
    push af
    push hl
    push de
    ld b, B1S_COL_STRIDE            ; 72 rows (includes the 8 wrap copy rows!)
b1s_bsb_row_lp:
    push bc
    push hl
    push de
    ; Seed carry from bit 0 of col 15 (src + 15 * 72 = src + 1080):
    push hl
    ld bc, 15 * B1S_COL_STRIDE
    add hl, bc
    ld a, (hl)
    rrca                            ; Carry = bit 0 of col 15!
    pop hl
    ld b, 16
b1s_bsb_rot16:
    ld a, (hl)
    rra                             ; shift right through Carry -> bit 0 becomes new Carry!
    ld (de), a
    push af                         ; save Carry across 16-bit pointer additions!
    ld a, l
    add a, B1S_COL_STRIDE
    ld l, a
    jr nc, b1s_bsb_hnc
    inc h
b1s_bsb_hnc:
    ld a, e
    add a, B1S_COL_STRIDE
    ld e, a
    jr nc, b1s_bsb_dnc
    inc d
b1s_bsb_dnc:
    pop af                          ; restore Carry!
    djnz b1s_bsb_rot16
    pop de
    pop hl
    inc hl                          ; next row y + 1 in src bank
    inc de                          ; next row y + 1 in dst bank
    pop bc
    djnz b1s_bsb_row_lp
    pop de                          ; DE = current dst bank (becomes next src bank!)
    pop hl
    ld h, d
    ld l, e                         ; HL = old dst bank
    ld bc, B1S_BANK_SIZE
    ex de, hl
    add hl, bc                      ; next dst bank = old dst + 1,152
    ex de, hl
    pop af
    dec a
    jr nz, b1s_bsb_sh_lp
    ret


;-----------------------------------------------
; Active-Display 60.00 FPS Dual-Layer Rising + Swaying Volumetric Steam Renderer:
b1s_render_frame:
    ; 1. Advance independent upward scroll & S-curve sway counters:
    ld hl, b1s_frame_cnt
    inc (hl)

    ; Layer A: +1 upward every 3 frames (20.0 px/s lazy main billows!)
    ld a, (b1s_scroll_a_div)
    inc a
    cp 3
    jr c, b1s_rf_adiv_ok
    xor a
    ld (b1s_scroll_a_div), a
    ld a, (b1s_scroll_a)
    inc a
    and 63
    ld (b1s_scroll_a), a
    jr b1s_rf_chk_b
b1s_rf_adiv_ok:
    ld (b1s_scroll_a_div), a

b1s_rf_chk_b:
    ; Layer B: +1 upward every 2 frames (30.0 px/s curling wisps!) + Wave A every 2 frames:
    ld a, (b1s_frame_cnt)
    rrca
    jr c, b1s_rf_wb
    ld a, (b1s_scroll_b)
    inc a
    and 63
    ld (b1s_scroll_b), a
    ld hl, b1s_wave_a
    inc (hl)
b1s_rf_wb:
    ; Wave B: -1 every frame (counter-flowing horizontal turbulence!)
    ld hl, b1s_wave_b
    dec (hl)

    ; 2. Walk all 5 steam rows (r = 0..4 -> Rows 9..13), writing 656 B into pure-RAM b1s_stage_buf!
    ld hl, b1s_stage_buf
    ld (b1s_stage_ptr), hl
    ld ix, b1s_evap_buf             ; IX walks rim evaporation masks in exact schedule order!
    xor a                           ; A = row index r (0..4)
b1s_row_lp:
    push af
    call b1s_render_one_row
    pop af
    inc a
    cp B1S_ROW_CNT
    jr nz, b1s_row_lp
    ret


; Render 1 tile row (A = r in 0..4 -> Screen Row 9+r):
b1s_render_one_row:
    ld c, a                         ; C = r (0..4)
    add a, B1S_FIRST_PG_HI
    ld (b1s_cur_row_hi), a

    ; Look up row schedule pointer -> IY:
    ld a, c
    add a, a
    ld l, a
    ld h, 0
    ld de, b1s_row_sched_ptrs
    add hl, de
    ld e, (hl)
    inc hl
    ld d, (hl)
    push de
    pop iy

    ; Compute row's sine sway for Layer A (wave_a + r * 36) & Layer B (wave_b + r * 52):
    ;   r * 36: lookup from tiny 5-entry table!
    ld l, c
    ld h, 0
    ld de, b1s_row_ph_a
    add hl, de
    ld a, (b1s_wave_a)
    add a, (hl)
    call b1s_lookup_sway            ; sway_a (0..15 px RIGHT!)
    ld d, a
    rrca
    rrca
    rrca
    and 1
    neg                             ; 0 or -1 (shifting RIGHT by 8 px samples col - 1!)
    and 15
    ld (b1s_col_off_a), a           ; col_off_a = (- (sway_a >> 3)) & 15 (0 or 15!)
    ld a, d
    and 7                           ; shift_a = sway_a & 7 (0..7)
    add a, a
    ld l, a
    ld h, 0
    ld de, b1s_bank_ptrs
    add hl, de
    ld e, (hl)
    inc hl
    ld d, (hl)                      ; DE = bank_a base
    ; Save bank_a_end = bank_a + B1S_BANK_SIZE (1,152 = #0480) for fast contiguous +64 wrap:
    ld hl, B1S_BANK_SIZE
    add hl, de
    ld (b1s_a_end_lo), hl
    ; Compute ya_L = (r*8 + scroll_a) & 63 and ya_R = (ya_L + 19) & 63:
    ld a, c
    add a, a
    add a, a
    add a, a
    ld b, a                         ; B = r * 8
    ld a, (b1s_scroll_a)
    add a, b
    and 63
    ld l, a
    ld h, 0
    add hl, de
    ld (b1s_bank_a_L), hl
    ld a, (b1s_scroll_a)
    add a, b
    add a, B1S_RIGHT_OFF_A
    and 63
    ld l, a
    ld h, 0
    add hl, de
    ld (b1s_bank_a_R), hl

    ; Layer B sway (wave_b + r * 52):
    ld l, c
    ld h, 0
    ld de, b1s_row_ph_b
    add hl, de
    ld a, (b1s_wave_b)
    add a, (hl)
    call b1s_lookup_sway            ; sway_b (0..15 px RIGHT!)
    ld d, a
    rrca
    rrca
    rrca
    and 1
    neg                             ; 0 or -1 (shifting RIGHT by 8 px samples col - 1!)
    add a, B1S_LAYER_B_XOFF
    and 15
    ld (b1s_col_off_b), a           ; col_off_b = (7 - (sway_b >> 3)) & 15!
    ld a, d
    and 7                           ; shift_b = sway_b & 7
    add a, a
    ld l, a
    ld h, 0
    ld de, b1s_bank_ptrs
    add hl, de
    ld e, (hl)
    inc hl
    ld d, (hl)                      ; DE = bank_b base
    ; Save bank_b_end = bank_b + B1S_BANK_SIZE (1,152 = #0480) for fast contiguous +64 wrap:
    ld hl, B1S_BANK_SIZE
    add hl, de
    ld (b1s_b_end_lo), hl
    ; Compute yb_L = (r*8 + scroll_b + 29) & 63 and yb_R = (yb_L + 37) & 63:
    ld a, (b1s_scroll_b)
    add a, b
    add a, B1S_LAYER_B_YOFF
    and 63
    ld l, a
    ld h, 0
    add hl, de
    ld (b1s_bank_b_L), hl
    ld a, (b1s_scroll_b)
    add a, b
    add a, B1S_LAYER_B_YOFF + B1S_RIGHT_OFF_B
    and 63
    ld l, a
    ld h, 0
    add hl, de
    ld (b1s_bank_b_R), hl

    ; --- Pure-RAM Contiguous-Run Tile Schedule Loop (0 VDP writes in active display!) ---
    ld bc, (b1s_stage_ptr)          ; BC = staging buffer write pointer!
b1s_tile_lp:
    ld a, (iy+0)
    inc iy
    cp #ff
    jr nz, b1s_tile_go
    ld (b1s_stage_ptr), bc          ; save stage ptr for next row!
    ret

b1s_tile_go:
    ld (b1s_cur_entry), a
    bit 6, a
    jr nz, b1s_new_run              ; bit 6 = 1 -> new contiguous run (seek A/B ptrs)

    ; --- FAST CONTIGUOUS TILE (DE += 64 mod 1152, HL += 64 mod 1152; BC preserved!) ---
    ld a, e
    add a, 64
    ld e, a
    jr nc, b1s_step_anc
    inc d
b1s_step_anc:
    ld a, (b1s_a_end_hi)
    cp d
    jr c, b1s_step_aw
    jr nz, b1s_step_b
    ld a, (b1s_a_end_lo)
    cp e
    jr z, b1s_step_aw
    jr nc, b1s_step_b
b1s_step_aw:
    ld a, e
    sub B1S_BANK_SIZE & #ff
    ld e, a
    ld a, d
    sbc a, B1S_BANK_SIZE >> 8
    ld d, a

b1s_step_b:
    ld a, l
    add a, 64
    ld l, a
    jr nc, b1s_step_bnc
    inc h
b1s_step_bnc:
    ld a, (b1s_b_end_hi)
    cp h
    jr c, b1s_step_bw
    jr nz, b1s_emit_tile
    ld a, (b1s_b_end_lo)
    cp l
    jr z, b1s_step_bw
    jr nc, b1s_emit_tile
b1s_step_bw:
    ld a, l
    sub B1S_BANK_SIZE & #ff
    ld l, a
    ld a, h
    sbc a, B1S_BANK_SIZE >> 8
    ld h, a
    jr b1s_emit_tile

    ; --- NEW CONTIGUOUS RUN (24x/frame): compute initial DE/HL ptrs (0 VDP access!) ---
b1s_new_run:
    ld (b1s_stage_ptr), bc
    and #1f                         ; A = start_tx (0..31)
    ld c, a                         ; C = start_tx
    ld a, (b1s_col_off_a)
    add a, c
    and 15
    add a, a
    ld l, a
    ld h, 0
    ld de, b1s_col_offs
    add hl, de
    ld e, (hl)
    inc hl
    ld d, (hl)                      ; DE = colA * 72
    bit 4, c                        ; tx >= 16 (Right Blue side)?
    jr nz, b1s_use_right
    ld hl, (b1s_bank_a_L)
    add hl, de
    push hl
    ld a, (b1s_col_off_b)
    add a, c
    and 15
    add a, a
    ld l, a
    ld h, 0
    ld de, b1s_col_offs
    add hl, de
    ld e, (hl)
    inc hl
    ld d, (hl)
    ld hl, (b1s_bank_b_L)
    add hl, de
    pop de
    ld bc, (b1s_stage_ptr)
    jr b1s_emit_tile

b1s_use_right:
    ld hl, (b1s_bank_a_R)
    add hl, de
    push hl
    ld a, (b1s_col_off_b)
    add a, c
    and 15
    add a, a
    ld l, a
    ld h, 0
    ld de, b1s_col_offs
    add hl, de
    ld e, (hl)
    inc hl
    ld d, (hl)
    ld hl, (b1s_bank_b_R)
    add hl, de
    pop de
    ld bc, (b1s_stage_ptr)

b1s_emit_tile:
    ld a, (b1s_cur_entry)
    bit 7, a
    jr nz, b1s_emit_rim

b1s_emit_solid:
    ; --- Solid interior steam tile -> pure RAM b1s_stage_buf via BC ---
    rept 8
        ld a, (de)
        inc de
        or (hl)
        inc hl
        ld (bc), a
        inc bc
    endm
    jp b1s_tile_lp

b1s_emit_rim:
    ; --- Dome-rim evaporating steam tile -> pure RAM b1s_stage_buf via BC ---
    ld a, (de)
    inc de
    or (hl)
    inc hl
    and (ix+0)
    ld (bc), a
    inc bc
    ld a, (de)
    inc de
    or (hl)
    inc hl
    and (ix+1)
    ld (bc), a
    inc bc
    ld a, (de)
    inc de
    or (hl)
    inc hl
    and (ix+2)
    ld (bc), a
    inc bc
    ld a, (de)
    inc de
    or (hl)
    inc hl
    and (ix+3)
    ld (bc), a
    inc bc
    ld a, (de)
    inc de
    or (hl)
    inc hl
    and (ix+4)
    ld (bc), a
    inc bc
    ld a, (de)
    inc de
    or (hl)
    inc hl
    and (ix+5)
    ld (bc), a
    inc bc
    ld a, (de)
    inc de
    or (hl)
    inc hl
    and (ix+6)
    ld (bc), a
    inc bc
    ld a, (de)
    inc de
    or (hl)
    inc hl
    and (ix+7)
    ld (bc), a
    inc bc

    push bc
    ld bc, 8
    add ix, bc
    pop bc
    jp b1s_tile_lp


;-----------------------------------------------
; Atomic 100% Tear-Free VBlank Fast-OUTI Presenter (~12.0k T Z80 / ~85% of NTSC VBlank!):
;   Blasts all 82 steam tiles (656 B across 24 contiguous runs) @ 16 T/B before update_sound!
b1s_present_vblank:
    ld hl, b1s_stage_buf
    ld c, VDP_DATA
    jp b1s_vb_blast_runs

b1s_vb_emit_8:
    rept 8
        outi
    endm
b1s_vb_emit_7:
    rept 8
        outi
    endm
b1s_vb_emit_6:
    rept 8
        outi
    endm
b1s_vb_emit_5:
    rept 8
        outi
    endm
b1s_vb_emit_4:
    rept 8
        outi
    endm
b1s_vb_emit_3:
    rept 8
        outi
    endm
b1s_vb_emit_2:
    rept 8
        outi
    endm
b1s_vb_emit_1:
    rept 8
        outi
    endm
    ret


;-----------------------------------------------
; Static Lookup Tables:
b1s_row_ph_a:
    db 0, 16, 32, 48, 64

b1s_row_ph_b:
    db 0, 24, 48, 72, 96

b1s_bank_ptrs:
    dw b1s_steam_banks + (0 * B1S_BANK_SIZE)
    dw b1s_steam_banks + (1 * B1S_BANK_SIZE)
    dw b1s_steam_banks + (2 * B1S_BANK_SIZE)
    dw b1s_steam_banks + (3 * B1S_BANK_SIZE)
    dw b1s_steam_banks + (4 * B1S_BANK_SIZE)
    dw b1s_steam_banks + (5 * B1S_BANK_SIZE)
    dw b1s_steam_banks + (6 * B1S_BANK_SIZE)
    dw b1s_steam_banks + (7 * B1S_BANK_SIZE)

b1s_col_offs:
    dw  0 * B1S_COL_STRIDE,  1 * B1S_COL_STRIDE,  2 * B1S_COL_STRIDE,  3 * B1S_COL_STRIDE
    dw  4 * B1S_COL_STRIDE,  5 * B1S_COL_STRIDE,  6 * B1S_COL_STRIDE,  7 * B1S_COL_STRIDE
    dw  8 * B1S_COL_STRIDE,  9 * B1S_COL_STRIDE, 10 * B1S_COL_STRIDE, 11 * B1S_COL_STRIDE
    dw 12 * B1S_COL_STRIDE, 13 * B1S_COL_STRIDE, 14 * B1S_COL_STRIDE, 15 * B1S_COL_STRIDE

IFDEF DEMO_OVERLAY
b1s_ovl_art_ptrs:
b1s_ovl_pg_ptr:     dw 0
b1s_ovl_tex_ptr:    dw 0
b1s_ovl_evap_ptr:   dw 0
ENDIF

; Input: A = phase (0..255); Output: A = smooth 0..15 horizontal sine sway (derived from demo_sin_table!):
b1s_lookup_sway:
    ld l, a
    ld h, 0
IFDEF DEMO_INTEGRATED
    ld de, demo_sin_table
    add hl, de
    ld a, (hl)
    add a, #80                      ; signed -127..+127 -> unsigned 1..255
    rrca
    rrca
    rrca
    rrca
    and #0f                         ; 0..15 smooth sine oscillation!
    ret
ELSE
    ld de, b1s_sin_sway
    add hl, de
    ld a, (hl)
    ret

; 256-entry smooth sine sway table (0..15 px horizontal oscillation):
b1s_sin_sway:
    db  8, 8, 8, 8, 8, 8, 9, 9, 9, 9, 9,10,10,10,10,10
    db 10,11,11,11,11,11,11,12,12,12,12,12,12,12,13,13
    db 13,13,13,13,13,14,14,14,14,14,14,14,14,14,14,14
    db 15,15,15,15,15,15,15,15,15,15,15,15,15,15,15,15
    db 15,15,15,15,15,15,15,15,15,15,15,15,15,15,15,15
    db 15,14,14,14,14,14,14,14,14,14,14,14,13,13,13,13
    db 13,13,13,12,12,12,12,12,12,12,11,11,11,11,11,11
    db 10,10,10,10,10,10, 9, 9, 9, 9, 9, 8, 8, 8, 8, 8
    db  8, 7, 7, 7, 7, 7, 6, 6, 6, 6, 6, 5, 5, 5, 5, 5
    db  5, 4, 4, 4, 4, 4, 4, 3, 3, 3, 3, 3, 3, 3, 2, 2
    db  2, 2, 2, 2, 2, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1
    db  0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    db  0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    db  0, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 2, 2, 2, 2
    db  2, 2, 2, 3, 3, 3, 3, 3, 3, 3, 4, 4, 4, 4, 4, 4
    db  5, 5, 5, 5, 5, 5, 6, 6, 6, 6, 6, 7, 7, 7, 7, 7
ENDIF
