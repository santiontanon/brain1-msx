;-----------------------------------------------
; 60.00 FPS Choreographed MegaBrain + Bottom Pixel Wipe + Sine-Wave Scroller (megabrain2.asm)
;
; Sequence:
;   - Phase 0 (2.0s = 120 frames): Full-screen animated MegaBrain Citadel
;       * 2:1 parallax seamless storm clouds (Rows 1..11 @ 5.00 px/s, Rows 12..13 @ 2.50 px/s)
;       * 8-cable high-voltage sparks + socket starbursts (5 x 16x16 sprites, max_spl = 4)
;       * 12 twinkling pyramid/city lights
;   - Phase 1 (~0.8s = 48 frames): Smoothly wipes the bottom 1 pixel scanline at a time
;       from y=191 up to y=168 until the bottom 3 tile rows (Rows 21..23 = 24 px) are pure black!
;   - Phase 2 (2 frames): Silently seeds the 16-scanline shifting chrome Color Table
;       to Color Table #3500..#37FF while patterns are #00, then flips Rows 21..23 NT in VBlank!
;   - Phase 3 (Continuous 60.00 FPS): Launches a 100% tear-free beam-racing 1x1-pixel proportional
;       Sine-Wave Copper Scroller with dirty-column shifting Color Tables (exact demo-hscroll2 look!)
;       in the 96 cleared tiles (tiles 160..255 @ #1500..#17FF, Rows 21..23) while MegaBrain animates!
;       * VBlank fast-outi (16 T/B) blasts first 20 scroller cols (480 B) in VBlank (~78% VBlank);
;         active display finishes cols 20..31 + dirty CT right after ISR (~17k T BEFORE y=168)!
;       * Cloud updates run 2 frames/row (even: full RAM shift, odd: full-row VRAM upload w/ 2x faster
;         interleaved edge tiles) -> 3x faster clouds & LOCKED 60.00 FPS NTSC / 50.00 FPS PAL!
;-----------------------------------------------

MB2_SAT_ADDR:       equ #1b00
MB2_SPG_ADDR:       equ #3800

IFNDEF DEMO_INTEGRATED
MB2_HOLD_FRAMES:    equ 120         ; 2.0 seconds @ 60 Hz before bottom wipe begins
ELSE
MB2_HOLD_FRAMES:    equ 240         ; 4.0 seconds @ 60 Hz before bottom wipe begins!
MB2_SHARED_GLYPHS:  equ 40          ; 40 shared glyphs (A-Z, 0-9, ! ? . -) from ovl_vscroll_font_zx0!
ENDIF
MB2_WIPE_TOP_Y:     equ 168         ; clear y=191 down to y=168 (24 scanlines = 3 tile rows: Rows 21..23!)

MB2_NT_ROW21:       equ #1800 + (21 * 32)   ; #1AA0 (96 B = Rows 21, 22, 23)
MB2_PG_SC_ADDR:     equ #1000 + (160 * 8)   ; #1500 (tiles 160..255 = 768 B!)
MB2_CT_SC_ADDR:     equ #3000 + (160 * 8)   ; #3500 (tiles 160..255 CT = 768 B!)

MB2_VB_SC_COLS:     equ 24          ; cols 0..23 (576 B) blasted @ 16 T/B in VBlank -> locked 60.00 FPS!
MB2_PG_SC_ACT_ADDR: equ MB2_PG_SC_ADDR + (MB2_VB_SC_COLS * 24)  ; #16E0 (cols 20..31 = 288 B!)

MB2_COL_STEP:       equ 10          ; 10/256 cycle per 8-px col (~1.25 smooth waves across screen)
MB2_WAVE_SPD:       equ 254         ; -2/frame mod 256 (graceful 2.13s counter-flowing wave!)


IFNDEF DEMO_OVERLAY
    include "megabrain2-init.asm"
ENDIF


;-----------------------------------------------
; Active-Display 60.00 FPS Master Frame Renderer:
;   DEMO_INTEGRATED: input A = latched PSG channel retriggers (from demo_psg_latch)
mb2_render_frame:
IFNDEF DEMO_INTEGRATED
    di
        ld a, (mb2_psg_latch)
        ld (mb2_psg_frame), a
        xor a
        ld (mb2_psg_latch), a
    ei
ELSE
    ld (mb2_psg_frame), a
ENDIF

    ld hl, mb2_frame_cnt
    inc (hl)

    ld a, (mb2_phase_mode)
    cp 3
    jp z, mb2_run_phase3            ; Phase 3: Beam-racing sine scroller FIRST (ahead of y=168!)

    ; Phases 0, 1, 2: normal 1-row/frame MegaBrain clouds + phase controller + sprites!
    call mb2_step_clouds_full
    ld a, (mb2_phase_mode)
    or a
    jr z, mb2_run_phase0
    cp 1
    jr z, mb2_run_phase1
    jr mb2_run_phase2

; --- Phase 0: Hold full-screen MegaBrain for 2.0s (120 frames) ---
mb2_run_phase0:
    ld hl, mb2_phase_timer
    dec (hl)
    jp nz, mb2_rf_spr
    ; Transition to Phase 1 (bottom wipe y=191 down to y=168!):
    ld a, 1
    ld (mb2_phase_mode), a
    ld a, 191
    ld (mb2_wipe_y), a
    xor a
    ld (mb2_phase_timer), a
    jp mb2_rf_spr

; --- Phase 1: Clear bottom 1 pixel scanline at a time (every 2 frames -> sleek 0.8s curtain wipe!) ---
mb2_run_phase1:
    ld hl, mb2_phase_timer
    inc (hl)
    bit 0, (hl)                     ; wipe 1 pixel scanline every 2 frames!
    jr z, mb2_rf_spr
    ld a, (mb2_wipe_y)
    call mb2_wipe_scanline          ; clears 32 Pattern bytes (#00) & 32 Color bytes (#11) on scanline A!
    ld a, (mb2_wipe_y)
    cp MB2_WIPE_TOP_Y               ; just cleared y=168?
    jr z, mb2_p1_done
    dec a
    ld (mb2_wipe_y), a
    jr mb2_rf_spr
mb2_p1_done:
    ; All 24 bottom scanlines (Rows 21..23) are now pure #1 black! Enter Phase 2 (silent CT setup):
    ld a, 2
    ld (mb2_phase_mode), a
    xor a
    ld (mb2_phase_timer), a
    jr mb2_rf_spr

; --- Phase 2: Seed initial shifting 16-scanline chrome Color Table (#3500..#37FF) across 2 frames ---
;   (100% invisible because Rows 21..23 patterns are all #00 and every gradient byte has #1 black BG!)
mb2_run_phase2:
    ld a, (mb2_phase_timer)
    or a
    jr nz, mb2_p2_half2
    ; Frame 0 of Phase 2: precompute initial row_start[0..31] -> mb2_prev_rs & seed cols 0..15!
    call mb2_fill_cur_rs
    ld hl, mb2_cur_rs
    ld de, mb2_prev_rs
    ld bc, 32
    ldir
    ld de, MB2_CT_SC_ADDR           ; #3500 (col 0)
    ld hl, mb2_prev_rs
    ld a, 16
    call mb2_seed_n_ct_cols
    ld a, 1
    ld (mb2_phase_timer), a
    jr mb2_rf_spr
mb2_p2_half2:
    ; Frame 1 of Phase 2: seed cols 16..31 & arm VBlank 96 B Name Table flip -> start Phase 3!
    ld de, MB2_CT_SC_ADDR + 384     ; #3680 (col 16)
    ld hl, mb2_prev_rs + 16
    ld a, 16
    call mb2_seed_n_ct_cols
    ld a, 1
    ld (mb2_nt_arm), a
    ld a, 3
    ld (mb2_phase_mode), a
    jr mb2_rf_spr

; --- Phase 3: VBlank-Accelerated 60 FPS Shifting-Gradient Sine Scroller + 2-Frame MegaBrain Clouds! ---
mb2_run_phase3:
    ; 1. IMMEDIATELY finish cols 20..31 PG + dirty CT for the frame VBlank just started
    ;    (completes ~17k T BEFORE the VDP beam reaches y=168 -> 100% same-frame & zero-tear!):
    ld a, (mb2_sc_vb_arm)
    cp 2
    call z, mb2_sc_finish_active
    ; 2. Prepare next frame's 2px scroll + sine LUT + col 0 slot base in RAM & arm VBlank fast-outi:
    call mb2_sc_prepare_next
    ; 3. 2-frame cloud cycle (even: full RAM shift, odd: full-row VRAM upload -> 3x faster & tear-free!):
    call mb2_step_clouds_split

mb2_rf_spr:
    jp mb2_update_sprites


;-----------------------------------------------
; Clear 1 Horizontal Pixel Scanline (A = y in 168..191 = Bottom Third Rows 21..23) to Pure #1 Black!
;   Writes #00 to Pattern byte and #11 to Color byte for all 32 tiles on scanline y (>= 29 T safe!)
mb2_wipe_scanline:
    ld e, a
    and 7                           ; py = y & 7 (0..7)
    ld d, a
    ld a, e
    rrca
    rrca
    rrca
    and 7                           ; row_in_third = (y >> 3) & 7 (5, 6, or 7 for Rows 21, 22, 23)
    add a, #10                      ; Bottom Third PG high byte: #10 + row_in_third (#15, #16, or #17!)
    ld b, a                         ; B = PG high byte (#15/#16/#17)
    ld c, d                         ; C = py (0..7) -> starting lo byte for tx=0 (tx*8 + py)!
    ld e, 32                        ; 32 columns

mb2_ws_lp:
    ; Clear Pattern byte at (B << 8) + C to #00:
    di
        ld a, c
        out (VDP_CTRL), a
        ld a, b
        or #40
        out (VDP_CTRL), a
    ei
    nop                             ; ensure >= 29 T before data write!
    nop
    xor a
    out (VDP_DATA), a               ; Pattern byte = #00!

    ; Clear Color byte at ((B + #20) << 8) + C to #11:
    ld a, b
    add a, #20                      ; #35/#36/#37
    or #40
    ld d, a
    di
        ld a, c
        out (VDP_CTRL), a
        ld a, d
        out (VDP_CTRL), a
    ei
    nop
    nop
    ld a, #11
    out (VDP_DATA), a               ; Color byte = #11 (black on black)!

    ld a, c
    add a, 8                        ; next tile tx + 1!
    ld c, a
    dec e
    jr nz, mb2_ws_lp
    ret


;-----------------------------------------------
; Active-Display-Safe Seeding of A Columns of Shifting 16-Scanline Chrome Gradient (Phase 2):
;   Input: DE = VRAM CT col start (#3500 or #3680), HL = ptr to row_start array, A = column count
mb2_seed_n_ct_cols:
    ld (mb2_col_cnt), a
mb2_snc_lp:
    ld a, (hl)                      ; row_start (0..8)
    inc hl
    neg
    add a, 8                        ; dy = 8 - row_start
    add a, e                        ; lo = (DE + dy) & #FF, Carry = wrap!
    di
        out (VDP_CTRL), a
        ld a, d
        adc a, #40                  ; hi = ((DE + dy) >> 8) | #40
        out (VDP_CTRL), a
    ei
    push hl
    ld hl, mb2_grad_16
    ld c, VDP_DATA
    rept 15
        outi                        ; 16 T
        ld a, (hl)                  ;  7 T
        ld b, 0                     ;  7 T -> 30 T Z80 / 33 T real MSX1 >= 29 T safe!
    endm
    outi
    pop hl
    ld a, e
    add a, 24
    ld e, a
    jr nc, mb2_snc_nc
    inc d
mb2_snc_nc:
    ld a, (mb2_col_cnt)
    dec a
    ld (mb2_col_cnt), a
    jr nz, mb2_snc_lp
    ret


;-----------------------------------------------
; Single-Buffered Dirty-Column 16-Byte Shifting Color Table Update (avg 4 / max 8 cols/frame!):
;   Only updates columns whose row_start changed since last frame -> 100% same-frame sync w/ patterns!
mb2_update_dirty_ct:
    ld de, MB2_CT_SC_ADDR           ; #3500 (col 0)
    ld hl, mb2_cur_rs               ; #E200..#E21F (same page!)
    ld bc, mb2_prev_rs              ; #E220..#E23F (same page!)

mb2_ct_lp:
    ld a, (bc)                      ;  7 T: cached row_start
    cp (hl)                         ;  7 T: unchanged?
    jr z, mb2_ct_next               ; 12 T (fast skip for ~28/32 clean cols!)

    ; --- DIRTY COLUMN (~4 avg / 8 max): update cache & write 16 active letter scanlines ---
    ld a, (hl)
    ld (bc), a
    neg
    add a, 8                        ; dy = 8 - row_start
    add a, e
    di
        out (VDP_CTRL), a
        ld a, d
        adc a, #40
        out (VDP_CTRL), a
    ei
    push hl
    push bc
    ld hl, mb2_grad_16
    ld c, VDP_DATA
    rept 15
        outi                        ; 16 T
        ld a, (mb2_col_cnt)         ; 13 T -> EXACT 29 T Z80 / 32 T real MSX1 >= 29 T safe!
    endm
    outi
    pop bc
    pop hl

mb2_ct_next:
    inc l                           ;  4 T (same page #E200!)
    inc c                           ;  4 T (same page #E200!)
    ld a, e
    add a, 24
    ld e, a
    jr nc, mb2_ct_nc
    inc d
mb2_ct_nc:
    bit 5, l                        ;  8 T (mb2_cur_rs = #E200..#E21F -> #20!)
    jp z, mb2_ct_lp
    ret


; Populate mb2_cur_rs[0..31] from page-aligned mb2_sin_ram (#E100):
mb2_fill_cur_rs:
    ld h, mb2_sin_ram >> 8
    ld a, (mb2_wave_phase)
    ld l, a
    ld de, mb2_cur_rs
    ld b, 32
mb2_fcr_lp:
    ld a, (hl)
    ld (de), a
    inc e
    ld a, l
    add a, MB2_COL_STEP
    ld l, a
    djnz mb2_fcr_lp
    ret


;-----------------------------------------------
; Cloud Steppers:
;   - mb2_step_clouds_full  (Phases 0..2): 1 full row/frame (5.00 px/s storm, 2.50 px/s mist)
;   - mb2_step_clouds_split (Phase 3)    : splits shift (even) / upload (odd) -> 100% 60 FPS w/ scroller!
mb2_step_clouds_full:
    call mb2_pick_next_cloud_row    ; returns A = next row r (0..12)
    push af
    call mb2_shift_cloud_ram
    pop af
    jp mb2_upload_cloud_row

mb2_step_clouds_split:
    ; 2-frame cloud cycle in Phase 3 (3x faster than 6-frame, 0 intra-row tearing!):
    ;   even frame (0): pick next row & shift all 8 scanlines in RAM (~5.1k T)
    ;   odd  frame (1): upload entire row to VRAM w/ fast interleaved edge tiles (~6.2k-10.4k T)
    ld a, (mb2_cloud_half)
    xor 1
    ld (mb2_cloud_half), a
    jr z, mb2_scs_up
    call mb2_pick_next_cloud_row
    ld (mb2_cloud_pend_r), a
    jp mb2_shift_cloud_ram
mb2_scs_up:
    ld a, (mb2_cloud_pend_r)
    jp mb2_upload_cloud_row

mb2_pick_next_cloud_row:
    ld a, (mb2_band0_row)
    cp 11
    jr z, mb2_pnc_hor
    ld b, a
    inc a
    ld (mb2_band0_row), a
    ld a, b
    ret
mb2_pnc_hor:
    xor a
    ld (mb2_band0_row), a
    ld a, (mb2_band2_row)
    ld b, a
    xor 7                           ; toggle 11 <-> 12!
    ld (mb2_band2_row), a
    ld a, b
    ret


; Shift 1 Cloud Tile Row (A = r in 0..12) RIGHT by 1 pixel in RAM (~5,080 T):
mb2_shift_cloud_ram:
    add a, mb2_cloud_buf >> 8
    ld h, a
    ld b, 8
    xor a
mb2_scr_lp:
    ld c, a
    add a, 31
    ld l, a
    ld a, (hl)
    rrca
    ld l, c
    rept 31
        rr (hl)
        inc l
    endm
    rr (hl)
    ld a, c
    add a, 32
    djnz mb2_scr_lp
    ret


; Upload all visible sky & edge tiles of tile row A (0..12) from mb2_cloud_buf -> VRAM @ >= 29 T Z80!
mb2_upload_cloud_row:
    ld (mb2_cur_row), a
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    ld de, mb2_tile_kind
    add hl, de
    push hl
    pop ix

    xor a
    ld (mb2_vram_synced), a
    ld c, a                         ; C = col 0..31

mb2_uc_col_lp:
    ld a, (ix+0)
    inc ix
    or a
    jr nz, mb2_uc_vis
    xor a
    ld (mb2_vram_synced), a
    jp mb2_uc_next

mb2_uc_vis:
    push af
    ld a, (mb2_vram_synced)
    or a
    jr nz, mb2_uc_addr_ok
    ld a, c
    add a, a
    add a, a
    add a, a
    ld b, a
    ld a, (mb2_cur_row)
    inc a
    or #40
    di
        ld d, a
        ld a, b
        out (VDP_CTRL), a
        ld a, d
        out (VDP_CTRL), a
    ei
    ld a, 1
    ld (mb2_vram_synced), a
mb2_uc_addr_ok:
    pop af
    cp 1
    jr nz, mb2_uc_edge

    ld a, (mb2_cur_row)
    add a, mb2_cloud_buf >> 8
    ld h, a
    ld l, c
    ld de, 32
    rept 7
        ld a, (hl)
        out (VDP_DATA), a
        add hl, de                  ; EXACT 29 T Z80 / 32 T real MSX1 >= 29 T safe!
    endm
    ld a, (hl)
    out (VDP_DATA), a
    jr mb2_uc_next

mb2_uc_edge:
    ; Fast unrolled interleaved (mask, sbg) edge composite (~451 T/tile, 59 T >= 29 T VRAM safe!):
    sub 2
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl                      ; edge_id * 16
    ld de, mb2_edge_pairs
    add hl, de                      ; HL = &mb2_edge_pairs[edge_id * 16]
    ld a, (mb2_cur_row)
    add a, mb2_cloud_buf >> 8
    ld d, a
    ld e, c                         ; DE = &mb2_cloud_buf[r][0][tx]
    rept 7
        ld a, (de)                  ;  7 T: cloud byte
        and (hl)                    ;  7 T: & mask
        inc hl                      ;  6 T
        or (hl)                     ;  7 T: | sbg
        out (VDP_DATA), a           ; 11 T (59 T/write >= 29 T safe!)
        inc hl                      ;  6 T
        ld a, e                     ;  4 T
        add a, 32                   ;  7 T
        ld e, a                     ;  4 T
    endm
    ld a, (de)
    and (hl)
    inc hl
    or (hl)
    out (VDP_DATA), a

mb2_uc_next:
    inc c
    bit 5, c                        ; done all 32 cols (0..31 -> 32)?
    jp z, mb2_uc_col_lp
    ret


;-----------------------------------------------
; VBlank-Accelerated 60 FPS 4-Phase Zero-Shift Sine-Wave Copper Scroller (Rows 21..23 = #1500..#17FF):
;   1) mb2_sc_finish_active: immediately after VBlank finishes cols 0..19, blasts cols 20..31 (288 B)
;      + dirty 16 B CT (~17k T BEFORE VDP beam reaches y=168 -> 100% same-frame & tear-free!)
;   2) mb2_sc_prepare_next:  shifts next 2px into ring buffer, fills mb2_cur_rs, & arms VBlank!
mb2_sc_finish_active:
    ld a, MB2_PG_SC_ACT_ADDR & #ff
    di
        out (VDP_CTRL), a
        ld a, (MB2_PG_SC_ACT_ADDR >> 8) | #40
        out (VDP_CTRL), a
    ei
    ld hl, (mb2_act_slot_hl)
    ld de, mb2_cur_rs + MB2_VB_SC_COLS
    ld c, VDP_DATA
mb2_sc_col_lp:
    push hl                         ; 11 T: save 32-byte slot base
    ld a, (de)                      ;  7 T: row_start (0..8)
    inc e                           ;  4 T: next column
    add a, l                        ;  4 T: slot_lo + row_start (no carry!)
    ld l, a                         ;  4 T

    ; Blast 24 contiguous bytes (Rows 21, 22, 23 of col c) @ 32 T Z80 / 35 T MSX1 >= 29 T safe!
    ld b, 24
mb2_sc_out_lp:
    outi                            ; 16 T
    nop                             ;  4 T
    jr nz, mb2_sc_out_lp            ; 12 T -> 32 T Z80 / 35 T real MSX1 >= 29 T safe (-107 B RAM/ROM!)

    pop hl                          ; 10 T: restore slot base
    ld a, l                         ;  4 T
    add a, 32                       ;  7 T: next 32-byte ring slot
    ld l, a                         ;  4 T
    jr nc, mb2_sc_nw_h              ; 12 T (7/8 times!)
    inc h                           ;  4 T
    ld a, (mb2_vb_p_hi_end)         ; 13 T: p_hi + 4
    cp h                            ;  4 T
    jr nz, mb2_sc_nw_h              ; 12 T
    sub 4                           ;  7 T: wrap back to p_hi
    ld h, a                         ;  4 T
mb2_sc_nw_h:
    bit 5, e                        ;  8 T: done all 32 cols (#14..#1F -> #20)?
    jp z, mb2_sc_col_lp             ; 10 T
    jp mb2_update_dirty_ct

mb2_sc_prepare_next:
    call mb2_sc_shift_1px
    call mb2_sc_shift_1px

    ; Active ring buffer page high byte: D = (mb2_ring0 >> 8) + (mb2_sc_phase << 2)
    ld a, (mb2_sc_phase)
    add a, a
    add a, a
    add a, mb2_ring0 >> 8
    ld d, a

    ; Copy 16 B mb2_acc -> ring[phase][write_slot] + 8:
    ld a, (mb2_sc_head)
    dec a
    and 31
    rrca
    rrca
    rrca
    ld b, a
    and #e0
    add a, 8
    ld e, a
    ld a, b
    and #03
    add a, d
    push de
    ld d, a
    ld hl, mb2_acc
    ld bc, 16
    ldir
    pop de                          ; D = p_hi

    ; Precompute 32 column row_start values in mb2_cur_rs (#E200..#E21F) for upcoming VBlank:
    push de
    call mb2_fill_cur_rs
    pop de                          ; D = p_hi

    ; Save p_hi + 4 & col 0 ring slot base HL for VBlank fast-outi (16 T/B!):
    ld a, d
    add a, 4
    ld (mb2_vb_p_hi_end), a
    ld a, (mb2_sc_head)
    rrca
    rrca
    rrca
    ld b, a
    and #e0
    ld l, a                         ; L = (head & 7) << 5
    ld a, b
    and #03
    add a, d
    ld h, a                         ; H = p_hi + (head >> 3)
    ld (mb2_vb_slot_hl), hl

    ; Advance sub-tile horizontal phase (0..3), ring head, & sine-wave phase for NEXT frame:
    ld a, (mb2_sc_phase)
    inc a
    and 3
    ld (mb2_sc_phase), a
    jr nz, mb2_sc_nw
    ld a, (mb2_sc_head)
    inc a
    and 31
    ld (mb2_sc_head), a
mb2_sc_nw:
    ld a, (mb2_wave_phase)
    add a, MB2_WAVE_SPD
    ld (mb2_wave_phase), a

    ld a, 1
    ld (mb2_sc_vb_arm), a           ; arm VBlank to fast-outi cols 0..19!
    ret


mb2_sc_shift_1px:
    ld a, (mb2_cols_left)
    or a
    jr nz, mb2_ss_have
    call mb2_sc_load_glyph
mb2_ss_have:
    dec a
    ld (mb2_cols_left), a

    ld hl, mb2_in_col + 31
    ld de, mb2_acc + 15
    ld b, 16
mb2_ss_lp:
    sla (hl)
    dec l
    rl (hl)
    dec l
    ld a, (de)
    rla
    ld (de), a
    dec e
    djnz mb2_ss_lp
    ret

mb2_sc_load_glyph:
    ld hl, (mb2_text_ptr)
    ld a, (hl)
    or a
    jr nz, mb2_slg_ok
IFNDEF DEMO_INTEGRATED
    ld hl, (mb2_text_start)
    ld a, (hl)
mb2_slg_ok:
    inc hl
    ld (mb2_text_ptr), hl
ELSE
    ; Scroll 32 blank 8-px columns (256 px = full screen width) after null terminator so
    ; the final words always exit cleanly off the left edge before mb2_is_done triggers!
    ld hl, mb2_sc_done
    ld a, (hl)
    or a
    jr nz, mb2_slg_fdec
    ld a, 33                        ; 33 -> 32..1 (32 full blank cols!)
    ld (hl), a
    jr mb2_slg_fsp
mb2_slg_fdec:
    cp 1
    jr z, mb2_slg_fsp
    dec (hl)
mb2_slg_fsp:
    ld a, ' '
    jr mb2_slg_sp_go
mb2_slg_ok:
    inc hl
    ld (mb2_text_ptr), hl
mb2_slg_sp_go:
ENDIF

    call mb2_ascii_to_glyph
    cp #ff
    jr nz, mb2_slg_gl
    ld hl, mb2_in_col
    ld de, mb2_in_col + 1
    ld (hl), 0
    ld bc, 31
    ldir
    ld a, 8
    ret
mb2_slg_gl:
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
IFNDEF DEMO_INTEGRATED
    ld bc, hs_font_data
ELSE
    ld bc, mb2_font_ram
ENDIF
    add hl, bc
    ld de, mb2_in_col
    ld bc, 32
    push af
    ldir
    pop af
    ld l, a
    ld h, 0
IFNDEF DEMO_INTEGRATED
    ld bc, hs_glyph_w
ELSE
    ld bc, mb2_glyph_w
ENDIF
    add hl, bc
    ld a, (hl)
    ret

mb2_ascii_to_glyph:
    cp ' '
    jr z, mb2_ag_sp
    cp 'A'
    jr c, mb2_ag_num
    cp 'Z' + 1
    jr nc, mb2_ag_sp
    sub 'A'
    ret
mb2_ag_num:
    cp '0'
    jr c, mb2_ag_pun
    cp '9' + 1
    jr nc, mb2_ag_pun
    sub '0' - 26
    ret
mb2_ag_pun:
    ld hl, mb2_pun_tab
IFNDEF DEMO_INTEGRATED
    ld b, 12
ELSE
    ld b, 4
ENDIF
    ld c, 36
mb2_ag_plp:
    cp (hl)
    jr z, mb2_ag_pfnd
    inc hl
    inc c
    djnz mb2_ag_plp
mb2_ag_sp:
    ld a, #ff
    ret
mb2_ag_pfnd:
    ld a, c
    ret

mb2_pun_tab:
IFNDEF DEMO_INTEGRATED
    db "!?.,:-/'()+*"
ELSE
    db "!?.-"
ENDIF


;-----------------------------------------------
; Fast 8-bit Galois LFSR RNG & 5-Slot 8-Cable Electrical Spark Engine (max_spl <= 4!):
mb2_rng:
    ld a, (mb2_rng_seed)
    add a, a
    jr nc, mb2_rng_ok
    xor #1d
mb2_rng_ok:
    ld (mb2_rng_seed), a
    ret

mb2_update_sprites:
    ld ix, mb2_sparks
    ld iy, mb2_sat_buf
    ld b, 5

mb2_sp_lp:
    push bc
    ld a, (ix+2)
    or a
    jr z, mb2_sp_wait
    cp 1
    jr z, mb2_sp_travel

    dec (ix+3)
    jp nz, mb2_sp_draw_flash
    call mb2_next_cable_in_pool
    ld (ix+2), 0
    call mb2_rng
    and 15
    add a, 6
    ld (ix+3), a
    jp mb2_sp_next

mb2_sp_wait:
    ld a, (mb2_psg_frame)
    and 5
    jr z, mb2_sp_wdec
    ld a, (ix+3)
    cp 10
    jr nc, mb2_sp_wdec
    ld (ix+3), 1
mb2_sp_wdec:
    dec (ix+3)
    jp nz, mb2_sp_next
    ld (ix+2), 1
    ld (ix+1), 0
    ld (ix+4), 0
    jr mb2_sp_draw_travel

mb2_sp_travel:
    inc (ix+4)
    ld a, (ix+4)
    and 1
    jr nz, mb2_sp_draw_travel
    inc (ix+1)
    ld l, (ix+0)
    ld h, 0
    ld de, mb_cable_lens
    add hl, de
    ld a, (ix+1)
    cp (hl)
    jr c, mb2_sp_draw_travel
    dec a
    ld (ix+1), a
    ld (ix+2), 2
    ld (ix+3), 6
    jp mb2_sp_draw_flash

mb2_sp_draw_travel:
    call mb2_lookup_cable_xy
    ld a, e
    sub 9
    ld (iy+0), a
    ld a, d
    sub 8
    ld (iy+1), a
    ld a, (mb2_frame_cnt)
    add a, (ix+0)
    rrca
    and 3
    add a, a
    add a, a
    ld (iy+2), a
    ld a, (mb2_frame_cnt)
    add a, (ix+1)
    and 3
    ld a, #0f
    jr nz, mb2_sp_col_ok
    ld a, #07
mb2_sp_col_ok:
    ld (iy+3), a
    ld de, 4
    add iy, de
    jr mb2_sp_next

mb2_sp_draw_flash:
    call mb2_lookup_cable_xy
    ld a, e
    sub 9
    ld (iy+0), a
    ld a, d
    sub 8
    ld (iy+1), a
    ld a, (ix+3)
    and 1
    add a, a
    add a, a
    add a, 16
    ld (iy+2), a
    ld a, (ix+3)
    cp 3
    ld a, #0f
    jr nc, mb2_sp_fcol
    ld a, #07
mb2_sp_fcol:
    ld (iy+3), a
    ld de, 4
    add iy, de

mb2_sp_next:
    ld de, 6
    add ix, de
    pop bc
    dec b
    jp nz, mb2_sp_lp

    ld (iy+0), #d0
    ret

mb2_lookup_cable_xy:
    ld a, (ix+0)
    add a, a
    ld l, a
    ld h, 0
    ld de, mb_cable_ptrs
    add hl, de
    ld e, (hl)
    inc hl
    ld d, (hl)
    ld a, (ix+1)
    add a, a
    ld l, a
    ld h, 0
    add hl, de
    ld d, (hl)
    inc hl
    ld e, (hl)
    ret

mb2_next_cable_in_pool:
    ld a, (ix+5)
    cp 1
    jr z, mb2_nc_p1
    cp 2
    jr z, mb2_nc_p2
    ret
mb2_nc_p1:
    ld a, (ix+0)
    inc a
    cp 4
    jr c, mb2_nc_st
    ld a, 1
mb2_nc_st:
    ld (ix+0), a
    ret
mb2_nc_p2:
    ld a, (ix+0)
    cp 4
    ld a, 5
    jr z, mb2_nc_st
    ld a, 4
    jr mb2_nc_st


;-----------------------------------------------
; Atomic Tear-Free VBlank Present (~1,490 T normal / ~3,100 T on the single NT-flip transition frame!):
;   1) Uploads 24 B SAT (#1B00)
;   2) If armed at end of Phase 2, flips Rows 21..23 Name Table (96 B) to column-major tiles 160..255!
;   3) Updates 2 blinking pyramid/city lights (all 12 lights in Rows <= 20 — never collide w/ Rows 21..23!)
mb2_present_vblank:
    ld a, MB2_SAT_ADDR & #ff
    out (VDP_CTRL), a
    ld a, (MB2_SAT_ADDR >> 8) | #40
    out (VDP_CTRL), a
    ld hl, mb2_sat_buf
    ld c, VDP_DATA
    rept 24
        outi
    endm

    ; One-time atomic 96 B Name Table switch for Rows 21..23 (#1AA0) when wipe finishes:
    ;   Column-major tiles 160..255: row 0 = 160,163..253, row 1 = 161,164..254, row 2 = 162,165..255!
    ld a, (mb2_nt_arm)
    or a
    jr z, mb2_pv_lights
    xor a
    ld (mb2_nt_arm), a
    ld a, MB2_NT_ROW21 & #ff
    out (VDP_CTRL), a
    ld a, (MB2_NT_ROW21 >> 8) | #40
    out (VDP_CTRL), a
    ld d, 160
    ld e, 3
mb2_pv_nt_row:
    ld a, d
    ld b, 32
mb2_pv_nt_lp:
    out (VDP_DATA), a
    add a, 3
    djnz mb2_pv_nt_lp
    inc d
    dec e
    jr nz, mb2_pv_nt_row

mb2_pv_lights:
    call mb2_step_one_light
    call mb2_step_one_light

    ; Fast-outi first MB2_VB_SC_COLS (20) columns of scroller PG (480 B @ 16 T/B!) if armed:
    ld a, (mb2_sc_vb_arm)
    cp 1
    ret nz
    ld a, 2
    ld (mb2_sc_vb_arm), a           ; tell active display to finish cols 20..31 + dirty CT!

    ld a, MB2_PG_SC_ADDR & #ff
    out (VDP_CTRL), a
    ld a, (MB2_PG_SC_ADDR >> 8) | #40
    out (VDP_CTRL), a

    ld hl, (mb2_vb_slot_hl)
    ld de, mb2_cur_rs               ; #E200..#E213 (20 columns)
    ld c, VDP_DATA
mb2_pv_sc_lp:
    push hl
    ld a, (de)                      ; row_start (0..8)
    inc e
    add a, l
    ld l, a
    rept 24
        outi                        ; 16 T/B in VBlank (zero wait padding needed!)
    endm
    pop hl
    ld a, l
    add a, 32
    ld l, a
    jr nc, mb2_pv_sc_nw
    inc h
    ld a, (mb2_vb_p_hi_end)
    cp h
    jr nz, mb2_pv_sc_nw
    sub 4
    ld h, a
mb2_pv_sc_nw:
    ld a, e
    cp MB2_VB_SC_COLS
    jp nz, mb2_pv_sc_lp
    ld (mb2_act_slot_hl), hl        ; pass col 20 slot base to active display!
    ret

mb2_step_one_light:
    ld a, (mb2_light_idx)
    ld b, a
    inc a
    cp MB_LIGHT_CNT
    jr c, mb2_sl_idx_ok
    xor a
mb2_sl_idx_ok:
    ld (mb2_light_idx), a

    ld l, b
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    ld de, mb_lights_tab
    add hl, de
    push hl
    pop ix

    ld a, (mb2_frame_cnt)
    rrca
    rrca
    rrca
    and #1f
    ld c, a
    ld a, b
    add a, a
    add a, b
    add a, c
    and 7

    ld c, a
    ld a, (mb2_psg_frame)
    bit 1, a
    jr z, mb2_sl_w2
    ld a, c
    and 3
    jr z, mb2_sl_hi
mb2_sl_w2:
    ld a, c
    cp 5
    jr c, mb2_sl_on
    cp 6
    jr z, mb2_sl_hi
    ld d, (ix+3)
    ld e, (ix+6)
    jr mb2_sl_poke
mb2_sl_hi:
    ld d, (ix+2)
    ld e, (ix+5)
    jr mb2_sl_poke
mb2_sl_on:
    ld d, (ix+2)
    ld e, (ix+4)
mb2_sl_poke:
    ld a, (ix+0)
    out (VDP_CTRL), a
    ld a, (ix+1)
    or #40
    out (VDP_CTRL), a
    ld a, d
    out (VDP_DATA), a

    ld a, (ix+0)
    out (VDP_CTRL), a
    ld a, (ix+1)
    add a, #20
    or #40
    out (VDP_CTRL), a
    ld a, e
    out (VDP_DATA), a
    ret


; 16-Scanline 80s Chrome & Synthwave Sunset Gradient (moves vertically WITH the letters, identical to demo-hscroll2!):
mb2_grad_16:
    db #f1, #f1, #71, #71, #51, #f1, #71, #d1   ; Rows 0..7 (chrome sky + bright horizon glint)
    db #d1, #91, #b1, #b1, #a1, #81, #61, #61   ; Rows 8..15 (magenta -> gold -> blazing crimson)

IFNDEF DEMO_INTEGRATED
; 256-entry smooth 8-pixel arch sine table (0..8):
mb2_sin_tab:
    db 4,4,4,4,4,4,5,5,5,5,5,5,5,5,5,5
    db 6,6,6,6,6,6,6,6,6,6,6,6,7,7,7,7
    db 7,7,7,7,7,7,7,7,7,7,7,7,8,8,8,8
    db 8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8
    db 8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8
    db 8,8,8,8,8,7,7,7,7,7,7,7,7,7,7,7
    db 7,7,7,7,7,6,6,6,6,6,6,6,6,6,6,6
    db 6,5,5,5,5,5,5,5,5,5,5,4,4,4,4,4
    db 4,4,4,4,4,4,3,3,3,3,3,3,3,3,3,3
    db 2,2,2,2,2,2,2,2,2,2,2,2,1,1,1,1
    db 1,1,1,1,1,1,1,1,1,1,1,1,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,1,1,1,1,1,1,1,1,1,1,1
    db 1,1,1,1,1,2,2,2,2,2,2,2,2,2,2,2
    db 2,3,3,3,3,3,3,3,3,3,3,4,4,4,4,4
ENDIF
