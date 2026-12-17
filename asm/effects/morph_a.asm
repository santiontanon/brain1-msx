;-----------------------------------------------
; Path A Morph: Static "A" -> Glowing Triangle Outline -> 32 Tunnel Dots (morph_a.asm)
;
; Architecture:
;   - Operates directly in Screen 1 Buffer 0 (NT0=#1800, PAT0=#0000, CLR0=#1F00, SAT=#1B00),
;     matching tunnel8's Buffer 0 so t8_init_demo hands off with ZERO blanking & ZERO jump!
;   - Reuses static 'A' patterns directly from b3p_smap_A / b3p_static_patterns (0 dup art!)
;   - 3 visual beats (~1.9 s total, music plays uninterrupted at 60 Hz):
;       1) Laser Outline Trace: bright spark sprite traces (131,78)->(144,114)->(118,114)->(131,78)
;       2) Outline Flash + 4-step Bayer Interior Dissolve of 'A' -> crisp hollow triangle outline
;       3) Path A Strobe & Quantize (White -> Cyan -> Blue -> Dark Blue #41) -> exact 32 dots of
;          t8_shape_tri @ z64=56, (131,96)!
;   - All VRAM writes paced >= 32 T Z80 (>= 36 T MSX1) with DI/EI latch-safe addressing!
;-----------------------------------------------

MA_BOX_TX:          equ 14              ; screen tile X origin (x = 112)
MA_BOX_TY:          equ 9               ; screen tile Y origin (y = 72)
MA_TID_BASE:        equ 64              ; 30 tiles: 64..93 (Color Table groups 8..11!)
MA_PAT_VRAM:        equ MA_TID_BASE * 8 ; #0200 in PAT0 (#0000)
MA_NT_VRAM:         equ #1800           ; Buffer 0 Name Table (matches T8_NAM_A!)
MA_CLR_VRAM:        equ #1f00           ; Buffer 0 Color Table (matches T8_CLR_A!)
MA_SAT_VRAM:        equ #1b00           ; SAT (matches T8_SAT / SPRATR1!)
MA_SPG_VRAM:        equ #3800           ; Sprite Pattern Table (R6 = #07)

MA_TRACE_PX_STEP:   equ 3               ; 3 perimeter pixels plotted per VBlank (~34 frames)
MA_FLASH_WAIT:      equ 3               ; frames per cyan/white flash pulse
MA_DISSOLVE_WAIT:   equ 6               ; frames per Bayer interior dissolve step
MA_HOLD_TRI_WAIT:   equ 10              ; hold frames on crisp solid white triangle outline
MA_QUANT_WAIT:      equ 9               ; frames per Path A outline->dots strobe step


;-----------------------------------------------
; Run Complete Path A Morph (call right after scene_brain3d_out_keep_a, or standalone clean start!):
; input: A = 0 if Screen 1 already shows 'A' (seamless handoff), 1 if cold-starting (clears NT0!)
morph_a_run:
    push af
        ; 1. Clear all 4 x 256 B RAM buffers (#C000..#C3FF):
        ld hl, ma_a_buf
        ld bc, 1024 - 1
        call clear_memory

        ; 2. Populate ma_a_buf from b3p_smap_A + b3p_static_patterns (bx=1..3, by=1..4 in 5x6 box):
        call ma_copy_static_a

        ; 3. Populate ma_dot_buf with exact 32 dots of t8_shape_tri @ z64=56, (131,96):
        call ma_build_32_dots

        ; 4. Copy ma_a_buf -> ma_work_buf (starting image = exact white 'A'!):
        ld hl, ma_a_buf
        ld de, ma_work_buf
        ld bc, MA_BUF_BYTES
        ldir

        ; 5. Upload laser-spark (pat 0 @ #3800) & spaceship sprites (pats 4..43 @ #3820), hide SAT:
        ld hl, MA_SPG_VRAM
        call vdp_set_write_addr
        ld hl, ma_spark_pat
        ld b, 32
        call ma_out_safe_b
        call ship_upload_patterns
        ld a, #d0
        ld (ma_sat_buf), a
        call ma_upload_sat

        ; 6. Prepare Buffer 0 invisibly: blank tile 0, upload initial 'A' to PAT0 #0200, CLR0 = #F1:
        ld hl, #0000
        ld bc, 8
        xor a
        call vdp_fill_vram
        call ma_upload_canvas
        ld a, #f1
        call ma_set_box_color
    pop af
    or a
    jr z, ma_seamless_nt

    ; Cold jump-ahead start: set Screen 1 regs blanked, clear full NT0, stamp 5x6 box, display ON!
    di
        ld a, #a2
        ld (#f3e0), a
        out (VDP_CTRL), a
        ld a, #81
        out (VDP_CTRL), a
        xor a
        out (VDP_CTRL), a
        ld a, #80
        out (VDP_CTRL), a
        ld a, #01
        out (VDP_CTRL), a
        ld a, #87
        out (VDP_CTRL), a
    ei
    ld hl, MA_NT_VRAM
    ld bc, 768
    xor a
    call vdp_fill_vram
    call ma_stamp_nt_box
    call ma_activate_buf0
    ld a, #e2
    ld (#f3e0), a
    ld b, 1
    call vdp_write_reg
    jr ma_beat1_trace

ma_seamless_nt:
    ; Seamless handoff from Scene 3: stamp 5x6 box into NT0 & flip atomically to Buffer 0 at VBlank!
    ; (Also clear only rows 10..13 outside the 5x6? Already 0 from Scene 3 — 'A' was inside cols 15..17!)
    halt
    call ma_stamp_nt_box
    call ma_activate_buf0

    ; --- BEAT 1: Trace glowing tight isosceles trapezoid clockwise around 'A' with spark sprite! ---
    ;   (16,8)->(23,8)->(31,39)->(8,39)->(16,8) [screen (128,80)->(135,80)->(143,111)->(120,111) — 100% flush!]
ma_beat1_trace:
    ld hl, ma_trap_verts
    ld a, 4
ma_b1_lp:
    push af
        ld b, (hl)
        inc hl
        ld c, (hl)
        inc hl
        ld d, (hl)
        inc hl
        ld e, (hl)
        dec hl
        push hl
            call ma_trace_edge
        pop hl
    pop af
    dec a
    jr nz, ma_b1_lp

    ; Hide spark sprite as soon as perimeter closes:
    ld a, #d0
    ld (ma_sat_buf), a
    halt
    call ma_upload_sat

    ; --- BEAT 2: Outline Flash + 4-Step Bayer Interior Dissolve of 'A' ---
    ld a, #71                       ; Electric Cyan flash!
    call ma_set_box_color
    ld a, MA_FLASH_WAIT
    call fade_wait_frames
    ld a, #f1                       ; Blinding White flash!
    call ma_set_box_color
    ld a, MA_FLASH_WAIT
    call fade_wait_frames

    ; Dissolve 'A' interior using 4 Bayer masks while keeping ma_tri_buf 100% solid!
    ld ix, ma_bayer_masks
    ld b, 4
ma_dissolve_lp:
    push bc
        ld hl, ma_a_buf
        ld de, ma_tri_buf
        call ma_composite_and_upload
        ld a, MA_DISSOLVE_WAIT
        call fade_wait_frames
        ld de, 4
        add ix, de
    pop bc
    djnz ma_dissolve_lp

    ; Hold pure glowing solid white triangle outline briefly before Path A quantize!
    ld a, MA_HOLD_TRI_WAIT
    call fade_wait_frames

    ; --- BEAT 3: Path A "Strobe & Quantize" + Spaceship Approach From Bottom (60 FPS ease-out!) ---
    call ship_start_approach
    ld ix, ma_quant_masks
    ld iy, ma_quant_colors
    ld b, 4
ma_quant_lp:
    push bc
        ld a, (iy + 0)
        inc iy
        call ma_set_box_color
        ld hl, ma_tri_buf
        ld de, ma_dot_buf
        call ma_composite_and_upload
        push ix
        push iy
            ld b, MA_QUANT_WAIT
ma_qship_lp:
            push bc
                halt
                call ship_step_approach
            pop bc
            djnz ma_qship_lp
        pop iy
        pop ix
        ld de, 4
        add ix, de
    pop bc
    djnz ma_quant_lp
    ret


;-----------------------------------------------
; Copy static 'A' (3x4 tiles from b3p_smap_A) into ma_a_buf at bx=1..3, by=1..4:
ma_copy_static_a:
IFDEF DEMO_OVERLAY
    ld hl, (OVL_B3P_SMAP_A_PTR)
    ld de, 4
    add hl, de                      ; 12 tile IDs (3 cols x 4 rows)
ELSE
    ld hl, b3p_smap_A + 4           ; 12 tile IDs (3 cols x 4 rows)
ENDIF
    ld c, 0                         ; C = row 0..3 (by = C + 1)
ma_csa_row:
    ld b, 0                         ; B = col 0..2 (bx = B + 1)
ma_csa_col:
    ld a, (hl)
    inc hl
    push hl
    push bc
        ; Source pattern = b3p_static_patterns + (tid - B3P_STATIC_TILE_START) * 8:
        sub B3P_STATIC_TILE_START
        ld l, a
        ld h, 0
        add hl, hl
        add hl, hl
        add hl, hl
IFDEF DEMO_OVERLAY
        ld de, (OVL_B3P_PAT_PTR)
ELSE
        ld de, b3p_static_patterns
ENDIF
        add hl, de                  ; HL = source 8 B pattern
        push hl
            ; Dest tile index = (C + 1) * 5 + (B + 1):
            ld a, c
            inc a
            ld e, a
            add a, a
            add a, a
            add a, e                ; (C + 1) * 5
            add a, b
            inc a                   ; + (B + 1)
            ld l, a
            ld h, 0
            add hl, hl
            add hl, hl
            add hl, hl              ; * 8
            ld de, ma_a_buf
            add hl, de
            ex de, hl               ; DE = dest in ma_a_buf
        pop hl
        ld bc, 8
        ldir
    pop bc
    pop hl
    inc b
    ld a, b
    cp 3
    jr nz, ma_csa_col
    inc c
    ld a, c
    cp 4
    jr nz, ma_csa_row
    ret


;-----------------------------------------------
; Plot the exact 32 dots of t8_shape_tri @ z64=56, (131,96) into ma_dot_buf:
ma_build_32_dots:
    ld hl, ma_tri_dots_32
    ld b, 32
ma_b32_lp:
    push bc
        ld b, (hl)                  ; lx (0..39)
        inc hl
        ld c, (hl)                  ; ly (0..47)
        inc hl
        push hl
            ld a, ma_dot_buf >> 8
            call ma_plot_px_buf
        pop hl
    pop bc
    djnz ma_b32_lp
    ret


;-----------------------------------------------
; Bresenham edge tracer: draws (B=x0, C=y0) -> (D=x1, E=y1) into BOTH ma_tri_buf & ma_work_buf
; with animated laser-spark sprite riding the tip!
ma_trace_edge:
    ld a, b
    ld (ma_cur_x), a
    ld a, c
    ld (ma_cur_y), a
    ld a, d
    ld (ma_end_x), a
    ld a, e
    ld (ma_end_y), a

    ; dx = |x1 - x0|, sx = +1 or -1:
    ld a, d
    sub b
    ld h, 1
    jr nc, ma_te_dxok
    neg
    ld h, #ff
ma_te_dxok:
    ld (ma_dx), a
    ld a, h
    ld (ma_sx), a

    ; dy = |y1 - y0|, sy = +1 or -1:
    ld a, e
    sub c
    ld h, 1
    jr nc, ma_te_dyok
    neg
    ld h, #ff
ma_te_dyok:
    ld (ma_dy), a
    ld a, h
    ld (ma_sy), a

    ; err = dx - dy (signed 16-bit):
    ld a, (ma_dx)
    ld l, a
    ld h, 0
    ld a, (ma_dy)
    ld e, a
    ld d, 0
    or a
    sbc hl, de
    ld (ma_err), hl
    xor a
    ld (ma_step_cnt), a

ma_te_lp:
    ; Plot current pixel (ma_cur_x, ma_cur_y) into ma_tri_buf & ma_work_buf:
    ld a, (ma_cur_x)
    ld b, a
    ld a, (ma_cur_y)
    ld c, a
    push bc
        ld a, ma_tri_buf >> 8
        call ma_plot_px_buf
    pop bc
    ld a, ma_work_buf >> 8
    call ma_plot_px_buf

    ; Every MA_TRACE_PX_STEP pixels (or at endpoint), update spark sprite & upload canvas!
    ld hl, ma_step_cnt
    inc (hl)
    ld a, (hl)
    cp MA_TRACE_PX_STEP
    jr c, ma_te_no_show
    xor a
    ld (hl), a
    call ma_show_trace_frame

ma_te_no_show:
    ; Reached endpoint?
    ld a, (ma_cur_x)
    ld hl, ma_end_x
    cp (hl)
    jr nz, ma_te_step
    ld a, (ma_cur_y)
    ld hl, ma_end_y
    cp (hl)
    jr nz, ma_te_step
    jp ma_show_trace_frame

ma_te_step:
    ; e2 = err * 2:
    ld hl, (ma_err)
    add hl, hl                      ; HL = e2
    ; Check e2 > -dy  <=>  e2 + dy > 0:
    push hl
        ld a, (ma_dy)
        ld e, a
        ld d, 0
        add hl, de                  ; HL = e2 + dy
        bit 7, h
        jr nz, ma_te_skip_x         ; negative -> skip X
        ld a, h
        or l
        jr z, ma_te_skip_x          ; zero -> skip X
        ; err -= dy; cur_x += sx:
        ld hl, (ma_err)
        or a
        sbc hl, de
        ld (ma_err), hl
        ld a, (ma_sx)
        ld hl, ma_cur_x
        add a, (hl)
        ld (hl), a
ma_te_skip_x:
    pop hl
    ; Check e2 < dx  <=>  e2 - dx < 0:
    ld a, (ma_dx)
    ld e, a
    ld d, 0
    or a
    sbc hl, de                      ; HL = e2 - dx
    bit 7, h
    jr z, ma_te_lp                  ; >= 0 -> skip Y
    ; err += dx; cur_y += sy:
    ld hl, (ma_err)
    add hl, de
    ld (ma_err), hl
    ld a, (ma_sy)
    ld hl, ma_cur_y
    add a, (hl)
    ld (hl), a
    jr ma_te_lp

ma_show_trace_frame:
    ; Position 16x16 spark sprite centered on (112 + cur_x, 72 + cur_y):
    ld a, (ma_cur_y)
    add a, (MA_BOX_TY * 8) - 8 - 1  ; -1 for TMS9918A Y+1 hardware offset!
    ld (ma_sat_buf + 0), a
    ld a, (ma_cur_x)
    add a, (MA_BOX_TX * 8) - 8
    ld (ma_sat_buf + 1), a
    xor a
    ld (ma_sat_buf + 2), a          ; pattern 0
    ld a, #07                       ; Electric Cyan glow!
    ld (ma_sat_buf + 3), a
    ld a, #d0
    ld (ma_sat_buf + 4), a
    halt
    call ma_upload_sat
    jp ma_upload_canvas


;-----------------------------------------------
; Plot 1 pixel at local (B=lx 0..39, C=ly 0..47) into 256-B-aligned canvas page A:
ma_plot_px_buf:
    push af                         ; save canvas page hi
        ; tile_idx = (ly >> 3) * 5 + (lx >> 3):
        ld a, c
        rrca
        rrca
        rrca
        and #07
        ld d, a
        add a, a
        add a, a
        add a, d                    ; (ly >> 3) * 5
        ld d, a
        ld a, b
        rrca
        rrca
        rrca
        and #07
        add a, d                    ; tile_idx (0..29)
        add a, a
        add a, a
        add a, a                    ; tile_idx * 8 (0..232)
        ld d, a
        ld a, c
        and 7
        or d                        ; byte offset (0..239)
        ld l, a
        ; Bitmask = #80 >> (lx & 7):
        ld a, b
        and 7
        ld e, a
        ld a, #80
        jr z, ma_pp_m0
ma_pp_sh:
        rrca
        dec e
        jr nz, ma_pp_sh
ma_pp_m0:
        ld e, a                     ; E = pixel bitmask
    pop af
    ld h, a                         ; HL = exact byte inside canvas page!
    ld a, (hl)
    or e
    ld (hl), a
    ret


;-----------------------------------------------
; Composite ma_work_buf[i] = (src1[i] & mask[i & 3]) | src2[i] (240 B) & upload at VBlank:
; input: HL = src1 (page-aligned), DE = src2 (page-aligned), IX = 4-byte row mask
ma_composite_and_upload:
    ld bc, ma_work_buf              ; BC = dest
    ld a, MA_BUF_BYTES              ; 240 bytes
ma_cau_lp:
    push af
        ld a, l
        and 3
        push hl
            push ix
            pop hl
            ADD_HL_A
            ld a, (hl)              ; A = mask[y & 3]
        pop hl
        and (hl)                    ; src1[i] & mask
        ex de, hl
        or (hl)                     ; | src2[i]
        ex de, hl
        ld (bc), a
        inc hl
        inc de
        inc bc
    pop af
    dec a
    jr nz, ma_cau_lp
    halt
    jp ma_upload_canvas


;-----------------------------------------------
; VDP Upload & Buffer-0 Helpers (all >= 32 T Z80 / >= 36 T MSX1 active-display safe!):
ma_upload_canvas:
    ld hl, MA_PAT_VRAM
    call vdp_set_write_addr
    ld hl, ma_work_buf
    ld b, MA_BUF_BYTES
ma_out_safe_b:
    ld c, VDP_DATA
ma_osb_lp:
    outi                            ; 16 (18)
    nop                             ;  4 ( 5)
    jr nz, ma_osb_lp                ; 12 (13) -> 32 T Z80 (36 T MSX1 >= 29 T safe!)
    ret

ma_upload_sat:
    ld hl, MA_SAT_VRAM
    call vdp_set_write_addr
    ld hl, ma_sat_buf
    ld b, 5
    jr ma_out_safe_b

ma_set_box_color:
    push af
        ld hl, MA_CLR_VRAM
        call vdp_set_write_addr
    pop af
    ld b, 32
ma_sbc_lp:
    out (VDP_DATA), a               ; 11 (12)
    nop                             ;  4 ( 5)
    nop                             ;  4 ( 5)
    djnz ma_sbc_lp                  ; 13 (14) -> 32 T Z80 (36 T MSX1)
    ret

ma_stamp_nt_box:
    ld d, MA_TID_BASE
    ld e, 0                         ; row 0..5
    ld hl, MA_NT_VRAM + (MA_BOX_TY * 32) + MA_BOX_TX
ma_snb_row:
    push hl
        call vdp_set_write_addr
        ld b, MA_COLS
ma_snb_col:
        ld a, d
        out (VDP_DATA), a           ; 11 (12)
        inc d                       ;  4 ( 5)
        nop                         ;  4 ( 5)
        djnz ma_snb_col             ; 13 (14) -> 32 T Z80 (36 T MSX1)
    pop hl
    ld bc, 32
    add hl, bc
    inc e
    ld a, e
    cp MA_ROWS
    jr nz, ma_snb_row
    ret

ma_activate_buf0:
    di
        ld a, 6                     ; R2: NT0 = #1800
        out (VDP_CTRL), a
        ld a, #82
        out (VDP_CTRL), a
        ld a, #7c                   ; R3: CLR0 = #1F00 (matches T8_CLR_A!)
        out (VDP_CTRL), a
        ld a, #83
        out (VDP_CTRL), a
        xor a                       ; R4: PAT0 = #0000 (matches T8_PAT_A!)
        out (VDP_CTRL), a
        ld a, #84
        out (VDP_CTRL), a
        ld a, #36                   ; R5: SAT = #1B00 (matches T8_SAT!)
        out (VDP_CTRL), a
        ld a, #85
        out (VDP_CTRL), a
        ld a, #07                   ; R6: SPG = #3800
        out (VDP_CTRL), a
        ld a, #86
        out (VDP_CTRL), a
    ei
    ret


;-----------------------------------------------
; Compact Static Tables (~112 B total!):
ma_bayer_masks:
    db #ff, #aa, #ff, #55           ; 75%
    db #aa, #55, #aa, #55           ; 50%
    db #88, #00, #22, #00           ; 25%
    db #00, #00, #00, #00           ;  0% (only crisp triangle outline remains!)

ma_quant_masks:
    db #ee, #ff, #bb, #ff           ; 75% outline + 32 dots
    db #aa, #55, #aa, #55           ; 50% dashed + 32 dots
    db #88, #00, #22, #00           ; 25% sparse + 32 dots
    db #00, #00, #00, #00           ;  0% -> EXACT 32 dots of t8_shape_tri @ z64=56!

ma_quant_colors:
    db #f1, #71, #51, #41           ; White -> Electric Cyan -> Electric Blue -> Dark Blue (#41 = t8 depth 56!)

; Closed 4-vertex isosceles trapezoid perimeter matching static 'A' pixel-for-pixel (local lx=x-112, ly=y-72):
ma_trap_verts:
    db 16,  8, 23,  8, 31, 39,  8, 39, 16,  8

; Exact 32 local (lx, ly) coordinates inside 5x5 canvas (x=112+lx, y=72+ly) matching
; t8_shape_tri isosceles trapezoid @ z64=56 (scale=83/256), center (131, 95) bit-for-bit!
ma_tri_dots_32:
    db 27, 25, 28, 28, 29, 30, 29, 33, 30, 36, 31, 39, 28, 39, 25, 39
    db 22, 39, 20, 39, 17, 39, 14, 39, 11, 39,  8, 39,  9, 36,  9, 33
    db 10, 30, 11, 28, 12, 25, 19,  8, 23,  8, 24, 11, 25, 14, 25, 17
    db 26, 19, 26, 22, 16,  8, 12, 22, 13, 19, 13, 17, 14, 14, 15, 11

; 16x16 Glowing Laser-Tip Starburst Sprite (32 B):
ma_spark_pat:
    db #00,#00,#00,#01,#01,#03,#07,#1f,#7f,#1f,#07,#03,#01,#01,#00,#00
    db #00,#00,#00,#00,#00,#80,#c0,#f0,#fc,#f0,#c0,#80,#00,#00,#00,#00
