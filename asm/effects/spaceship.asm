;-----------------------------------------------
; Reusable Banking 80s Delta Spaceship Sprite Controller (asm/effects/spaceship.asm)
;
; Hardware sprite budget: strictly 3 sprites (Cockpit + Hull + Flickering Afterburner)
;   -> max_spl <= 3, leaving >= 1 sprite/scanline headroom!
; Sprite patterns loaded at VRAM #3820 (pattern IDs 4..35, leaving pat 0 at #3800 free):
;   Pose 0 (Level)      : Hull = pat  4, Trim = pat  8
;   Pose 1 (Bank Left)  : Hull = pat 12, Trim = pat 16
;   Pose 2 (Bank Right) : Hull = pat 20, Trim = pat 24
;   Afterburner Flames  : Flame A = pat 28, Flame B = pat 32
;
; Edit art/spaceship-sprites.png (96x16) and run `python3 tools/convert_spaceship.py`
; to customize both sprite pixels AND colors!
;-----------------------------------------------

SHIP_SPG_VRAM:          equ #3820       ; VRAM Sprite Pattern dest (pat ID 4..35)
SHIP_SAT_VRAM:          equ #1b00       ; VRAM SAT address (matches R5=#36)
SHIP_PAT_BASE:          equ 4           ; first 16x16 pattern ID for Level Hull
SHIP_PAT_FLAME_A:       equ 28          ; Afterburner Flame A pattern ID
SHIP_PAT_FLAME_B:       equ 32          ; Afterburner Flame B pattern ID
SHIP_SAT_LEN:           equ 13          ; 3 sprites x 4 B + #D0 sentinel

SHIP_POSE_LEVEL:        equ 0
SHIP_POSE_BANK_L:       equ 1
SHIP_POSE_BANK_R:       equ 2

SHIP_CENTER_X:          equ 123         ; 131 - 8 (aligned dead-center with tunnel & 'A'!)
SHIP_START_Y:           equ 190         ; initial Y peeking smoothly from bottom edge
SHIP_EASE_Y:            equ 150         ; decelerate from 2 px/fr -> 1 px/fr above this Y
SHIP_CRUISE_Y:          equ 134         ; poised flight altitude entering & inside tunnel
SHIP_BANK_THRESH:       equ 8           ; |t8_frame_bx| threshold for left/right banking
SHIP_EXIT_CLIMB_FRAMES: equ 8           ; frames before starting upward banking climb

SHIP_SIDE_SPG_VRAM:     equ #3880       ; VRAM Sprite Pattern dest in Scene 5 (pat IDs 16, 20, 24, 28)
SHIP_SIDE_PAT_HULL:     equ 16
SHIP_SIDE_PAT_TRIM:     equ 20
SHIP_SIDE_PAT_FLAME_A:  equ 24
SHIP_SIDE_PAT_FLAME_B:  equ 28
SHIP_SIDE_FLAME_XOFF:   equ -12         ; align right edge of Cells 6-7 cleanly to Cell 3 tail (x=4)
SHIP_FLYBY_START_XOFF:  equ 16          ; screen x = -16 (completely off left edge via Early Clock!)
SHIP_FLYBY_END_XOFF:    equ 300         ; screen x = 268 (ship + trailing flame cleanly off right edge!)
SHIP_FLYBY_SPEED:       equ 3           ; +3 px per 30 FPS sun frame (~3.2 s smooth full sweep)
SHIP_FLYBY_Y_BASE:      equ 144         ; swoops cleanly across lower-mid foreground of sun
SHIP_SPR_HIDE_Y:        equ 208         ; off-screen Y hide sentinel (keeps subsequent SAT sprites alive!)

; Scene 8 (Parallax3) 16x16 Side-View Ship Constants (SPT = #1800 -> #1F20..#1F9F!):
SHIP_P3_SPG_VRAM:       equ #1f20       ; VRAM dest in skipped Bank 3 (pat IDs 228, 232, 236, 240)
SHIP_P3_PAT_HULL:       equ 228
SHIP_P3_PAT_TRIM:       equ 232
SHIP_P3_PAT_FLAME_A:    equ 236
SHIP_P3_PAT_FLAME_B:    equ 240
SHIP_P3_CENTER_XOFF:    equ 152         ; screen x = 120 (dead-center in front of sunset sun!)
SHIP_P3_CRUISE_Y:       equ 88          ; poised right across the sunset sun & neon horizon!
SHIP_P3_HOVER_FRAMES:   equ 180         ; 180 x 2 = 360 frames (6.0 s hovering in center screen @ 60 FPS!)
SHIP_P3_STATE_IN:       equ 1           ; Act 1: glide smoothly in from left edge
SHIP_P3_STATE_HOVER:    equ 2           ; Act 2: cruise/hover in center screen
SHIP_P3_STATE_BOOST:    equ 3           ; Act 3: accelerate off right edge!


;-----------------------------------------------
; Upload all 8 spaceship 16x16 sprite patterns (256 B) -> VRAM #3820 (active-display safe >= 32 T Z80):
ship_upload_patterns:
    ld hl, SHIP_SPG_VRAM
    call vdp_set_write_addr
    ld hl, ship_sprite_pats
    ld c, VDP_DATA
    ld b, 0                         ; exact 256 bytes (SHIP_SPRITE_BYTES)
ship_up_lp:
    outi                            ; 16 (18)
    nop                             ;  4 ( 5)
    jr nz, ship_up_lp               ; 12 (13) -> 32 T Z80 (36 T MSX1 >= 29 T safe!)
    ret


;-----------------------------------------------
; Build 13-byte SAT in RAM (ship_sat_buf) from (ship_x, ship_y, ship_pose, ship_tick):
ship_build_sat:
    ld ix, ship_sat_buf
    ld a, (ship_y)
    ld e, a                         ; E = Y
    ld a, (ship_x)
    ld d, a                         ; D = X
    ld a, (ship_pose)
    ld c, a                         ; C = pose (0..3)

    ; Look up per-pose [trim_col, hull_col] from ship_pose_colors:
    add a, a
    ld l, a
    ld h, 0
    ld bc, ship_pose_colors
    add hl, bc
    ld b, (hl)                      ; B = trim_col (Cockpit, front Sprite 0)
    inc hl
    ld c, (hl)                      ; C = hull_col (Hull, Sprite 1)

    ; Compute hull_pat = SHIP_PAT_BASE + pose * 8:
    ld a, (ship_pose)
    add a, a
    add a, a
    add a, a
    add a, SHIP_PAT_BASE            ; A = hull_pat

    ; Sprite 1: Cockpit / Trim (behind Flame, in front of Hull)
    ld (ix + 4), e
    ld (ix + 5), d
    add a, 4                        ; trim_pat = hull_pat + 4
    ld (ix + 6), a
    ld (ix + 7), b

    ; Sprite 2: Main Delta Hull (back layer)
    ld (ix + 8), e
    ld (ix + 9), d
    sub 4                           ; hull_pat
    ld (ix + 10), a
    ld (ix + 11), c

    ; Sprite 0 (TOP priority): Flickering Afterburner Flame drawn ON TOP of ship!
    ld (ix + 0), e
    ld (ix + 1), d

    ld a, (ship_tick)
    and 2
    ld a, SHIP_PAT_FLAME_A
    ld c, SHIP_COL_FLAME_A
    jr z, ship_bs_fl
    ld a, SHIP_PAT_FLAME_B
    ld c, SHIP_COL_FLAME_B
ship_bs_fl:
    ld (ix + 2), a
    ld (ix + 3), c
    ld (ix + 12), #d0               ; End-of-SAT sentinel!
    ret


;-----------------------------------------------
; Fast VBlank SAT blast (13 B @ 16 T/B -> ~240 T Z80; call ONLY inside VBlank ISR!):
ship_blast_sat_vblank:
    ld a, SHIP_SAT_VRAM & #ff
    out (VDP_CTRL), a
    ld a, (SHIP_SAT_VRAM >> 8) | #40
    out (VDP_CTRL), a
    ld hl, ship_sat_buf
    ld c, VDP_DATA
    rept SHIP_SAT_LEN
        outi
    endm
    ret


;-----------------------------------------------
; Active-display-safe 13 B SAT upload (>= 32 T Z80 / >= 36 T MSX1):
ship_upload_sat_safe:
    ld hl, SHIP_SAT_VRAM
    call vdp_set_write_addr
    ld hl, ship_sat_buf
    ld c, VDP_DATA
    ld b, SHIP_SAT_LEN
ship_uss_lp:
    outi                            ; 16 (18)
    nop                             ;  4 ( 5)
    jr nz, ship_uss_lp              ; 12 (13) -> 32 T Z80 (36 T MSX1)
    ret


;-----------------------------------------------
; Act 1: Approach from bottom edge (y=190 -> 142 ease-out, x=123) during Morph Beat 3!
ship_start_approach:
    ld a, SHIP_CENTER_X
    ld (ship_x), a
    ld a, SHIP_START_Y
    ld (ship_y), a
    ld a, SHIP_POSE_LEVEL
    ld (ship_pose), a
    xor a
    ld (ship_tick), a
    call ship_build_sat
    jp ship_upload_sat_safe

ship_step_approach:
    ld hl, ship_tick
    inc (hl)
    ld a, (ship_y)
    cp SHIP_CRUISE_Y + 1
    jr c, ship_sa_done_y            ; already at SHIP_CRUISE_Y (142)
    cp SHIP_EASE_Y + 1
    jr c, ship_sa_slow
    dec a                           ; fast climb (-2 px/fr) while y > 158
ship_sa_slow:
    dec a                           ; smooth ease-out (-1 px/fr) to y = 142
    ld (ship_y), a
ship_sa_done_y:
    call ship_build_sat
    jp ship_upload_sat_safe


;-----------------------------------------------
; Act 2: Track winding tunnel8 curve (t8_frame_bx / t8_frame_by) & bank left/level/right!
ship_update_tunnel:
    ld hl, ship_tick
    inc (hl)
    inc (hl)                        ; brisk flame flicker at ~20 FPS tunnel cadence

    ; ship_x = SHIP_CENTER_X + (t8_frame_bx >> 1)  (105..141)
    ld a, (t8_frame_bx)
    ld c, a                         ; save signed bx in C
    sra a
    add a, SHIP_CENTER_X
    ld (ship_x), a

    ; ship_y = SHIP_CRUISE_Y + (t8_frame_by >> 2)  (135..149)
    ld a, (t8_frame_by)
    sra a
    sra a
    add a, SHIP_CRUISE_Y
    ld (ship_y), a

    ; Bank pose from signed t8_frame_bx (C):
    ld a, c
    bit 7, a
    jr nz, ship_ut_neg
    cp SHIP_BANK_THRESH
    ld a, SHIP_POSE_LEVEL
    jr c, ship_ut_setp
    ld a, SHIP_POSE_BANK_R
    jr ship_ut_setp
ship_ut_neg:
    neg
    cp SHIP_BANK_THRESH
    ld a, SHIP_POSE_LEVEL
    jr c, ship_ut_setp
    ld a, SHIP_POSE_BANK_L
ship_ut_setp:
    ld (ship_pose), a
    jp ship_build_sat


;-----------------------------------------------
; Act 3: Non-Blocking 60.00 FPS Right-Bank Breakaway Exit (ISR tick-hook driven!)
;   Frees ~99% of CPU immediately after tunnel ends so Scene 5 precomputes in parallel!
ship_exit_start:
    ld a, SHIP_POSE_BANK_R
    ld (ship_pose), a
    xor a
    ld (ship_exit_frame), a
    inc a
    ld (ship_exit_active), a
    ld hl, ship_exit_tick
    jp demo_set_tick_hook

; Wait cleanly if ship exit animation is still finishing, then clear tick hook:
ship_exit_wait:
    ld a, (ship_exit_active)
    or a
    ret z
ship_ew_lp:
    halt
    ld a, (ship_exit_active)
    or a
    jr nz, ship_ew_lp
    ret

; Runs once per VBlank inside demo_isr_ram (di active; blasts 13 B SAT in ~380 T!):
ship_exit_tick:
    ld a, (ship_exit_active)
    or a
    ret z
    ld hl, ship_tick
    inc (hl)
    ld hl, ship_exit_frame
    ld c, (hl)                      ; C = exit frame counter
    inc (hl)

    ; Accelerate smoothly right (+1 -> +2 -> +3 -> +4 -> +5 px/fr) & climb after frame 8:
    ld a, c
    cp SHIP_EXIT_CLIMB_FRAMES
    jr nc, ship_ebr_fast
    cp 4
    ld b, 1
    jr c, ship_ebr_move
    ld b, 2
    jr ship_ebr_move

ship_ebr_fast:
    cp 16
    ld b, 3
    jr c, ship_ebr_climb
    cp 24
    ld b, 4
    jr c, ship_ebr_climb
    ld b, 5
ship_ebr_climb:
    bit 0, c
    jr nz, ship_ebr_move
    ld hl, ship_y
    dec (hl)                        ; sleek upward-right banking arc!

ship_ebr_move:
    ld a, (ship_x)
    add a, b
    jr c, ship_ebr_gone             ; crossed x >= 256 -> hide sprites cleanly!
    ld (ship_x), a
    call ship_build_sat
    jp ship_blast_sat_vblank

ship_ebr_gone:
    xor a
    ld (ship_exit_active), a
    ld a, #d0
    ld (ship_sat_buf), a
    jp ship_blast_sat_vblank


;-----------------------------------------------
; Act 4: Scene 5 Side-View Left-to-Right Flyby Across the Blazing Sun!
;   Smooth Early-Clock entry (x = -16 -> 272) at top SAT priority (slots 0..2).
ship_flyby_start:
    ld hl, SHIP_FLYBY_START_XOFF
    ld (ship_flyby_x), hl
    ld a, 1
    ld (ship_flyby_active), a
    ret

; Called at start of sun_update_sprites (DE = sun_sat_buf):
;   If flyby active, steps ship right (+3 px/fr), emits 3 top-priority sprites -> advances DE by 12!
ship_sun_append_sat:
    ld a, (ship_flyby_active)
    or a
    ret z

    ; Advance 16-bit x_off = screen_x + 32:
    ld hl, (ship_flyby_x)
    ld bc, SHIP_FLYBY_SPEED
    add hl, bc
    ld (ship_flyby_x), hl
    ; Reached right-edge clear (x_off >= SHIP_FLYBY_END_XOFF = 304)?
    push hl
        ld bc, SHIP_FLYBY_END_XOFF
        or a
        sbc hl, bc
    pop hl
    jr c, ship_sfb_draw
    xor a
    ld (ship_flyby_active), a
    ret

ship_sfb_draw:
    ; Compute gentle orbital swoop Y = SHIP_FLYBY_Y_BASE + (sin(x_off) >> 4) -> B!
    push hl
        ld a, l
        ld h, demo_sin_table >> 8
        ld l, a
        ld a, (hl)
        sra a
        sra a
        sra a
        sra a
        add a, SHIP_FLYBY_Y_BASE
        ld b, a                     ; B = Y coordinate
    pop hl

    ; Sprite 0 (TOP priority): Flickering Horizontal Afterburner Flame ON TOP of ship!
    push hl
        push bc
            ld bc, SHIP_SIDE_FLAME_XOFF
            add hl, bc              ; HL = x_off - 12 (may wrap negative when x_off < 12 -> hidden!)
        pop bc
        ld a, (sun_frame)
        and #01
        jr z, ship_sfb_fa
        ld c, SHIP_SIDE_PAT_FLAME_B
        ld a, SHIP_SIDE_COL_FLAME_B
        jr ship_sfb_ef
ship_sfb_fa:
        ld c, SHIP_SIDE_PAT_FLAME_A
        ld a, SHIP_SIDE_COL_FLAME_A
ship_sfb_ef:
        call ship_emit_ec_spr
    pop hl

    ; Sprite 1: Side-View Cockpit/Trim
    ld c, SHIP_SIDE_PAT_TRIM
    ld a, SHIP_SIDE_COL_TRIM
    call ship_emit_ec_spr

    ; Sprite 2: Side-View Hull
    ld c, SHIP_SIDE_PAT_HULL
    ld a, SHIP_SIDE_COL_HULL
    jp ship_emit_ec_spr


;-----------------------------------------------
; Act 5: Scene 8 (Parallax3) Side-View Ship Sequence:
;   Left Entry -> 4s Center Cruise/Hover -> High-Speed Right Boost Exit!
;   Reuses ship_flyby_active (state 0..3), ship_flyby_x (16-bit x_off), ship_exit_frame (timer),
;   ship_tick (anim tick), & ship_emit_ec_spr (ZERO new RAM vars, ZERO duplicated clipping!).
ship_p3_start:
    ld hl, SHIP_FLYBY_START_XOFF
    ld (ship_flyby_x), hl
    ld a, SHIP_P3_STATE_IN
    ld (ship_flyby_active), a
    xor a
    ld (ship_exit_frame), a
    ld (ship_tick), a
    ret

; Step Scene 8 ship & write 3 top-priority sprites into DE (parallax3_spratr_buf):
;   Returns A = (ship_flyby_active) (0 once ship + flame cleanly cleared right edge!).
ship_p3_step:
    ld a, (ship_flyby_active)
    or a
    ret z
    ld hl, ship_tick
    inc (hl)
    cp SHIP_P3_STATE_HOVER
    jr z, ship_p3_hover
    jr nc, ship_p3_boost

    ; --- State 1: Smooth decelerating entry from left (x_off: 16 -> 152) ---
    ld hl, (ship_flyby_x)
    ld a, l
    cp SHIP_P3_CENTER_XOFF - 24
    ld bc, 2                        ; brisk entry (+2 px/fr)
    jr c, ship_p3_in_adv
    ld bc, 1                        ; smooth ease-out (+1 px/fr) into dead-center!
ship_p3_in_adv:
    add hl, bc
    ld (ship_flyby_x), hl
    ld a, l
    cp SHIP_P3_CENTER_XOFF
    jr c, ship_p3_emit
    ld hl, SHIP_P3_CENTER_XOFF
    ld (ship_flyby_x), hl
    ld a, SHIP_P3_STATE_HOVER
    ld (ship_flyby_active), a
    xor a
    ld (ship_exit_frame), a
    jr ship_p3_emit

    ; --- State 2: Hover/cruise center screen for 6.0 s (180 x 2 = 360 frames @ 60 FPS) ---
ship_p3_hover:
    ld a, (hl)                      ; HL already = ship_tick!
    inc hl                          ; HL = ship_exit_frame (ship_tick + 1)
    rrca                            ; odd frame -> carry set -> hold count (30 Hz timer!)
    ld a, (hl)
    jr c, ship_p3_hv_pos
    inc (hl)
    cp SHIP_P3_HOVER_FRAMES
    jr c, ship_p3_hv_pos
    ld a, SHIP_P3_STATE_BOOST
    ld (ship_flyby_active), a
    xor a
    ld (ship_exit_frame), a
    ld hl, SHIP_P3_CENTER_XOFF
    ld (ship_flyby_x), hl
    jr ship_p3_emit
ship_p3_hv_pos:
    ; Subtle forward/back throttle sway: x_off = 152 + (sin(t*2) >> 5) (±4 px!)
    add a, a
    ld h, demo_sin_table >> 8
    ld l, a
    ld a, (hl)
    sra a
    sra a
    sra a
    sra a
    sra a
    add a, SHIP_P3_CENTER_XOFF
    ld l, a
    ld h, 0
    jr ship_p3_emit

    ; --- State 3: Afterburner acceleration off right edge (+2 -> +3 -> +4 -> +5 -> +6 px/fr!) ---
ship_p3_boost:
    inc hl                          ; HL already = ship_tick -> ship_exit_frame!
    ld a, (hl)
    inc (hl)
    srl a
    srl a
    srl a                           ; boost_ramp = frame >> 3 (0, 1, 2, 3, 4...)
    cp 4
    jr c, ship_p3_b_ok
    ld a, 4
ship_p3_b_ok:
    add a, 2                        ; speed = 2..6 px/fr!
    ld c, a
    ld b, 0
    ld hl, (ship_flyby_x)
    add hl, bc
    ld (ship_flyby_x), hl
    push hl
        ld bc, SHIP_FLYBY_END_XOFF
        or a
        sbc hl, bc
    pop hl
    jr c, ship_p3_emit
    ; Cleanly past right edge -> hide 3 ship sprites & mark done!
    xor a
    ld (ship_flyby_active), a
    ld b, 3
ship_p3_hide:
    ld a, SHIP_SPR_HIDE_Y
    ld (de), a
    inc de
    xor a
    ld (de), a
    inc de
    ld (de), a
    inc de
    ld (de), a
    inc de
    djnz ship_p3_hide
    xor a
    ret

ship_p3_emit:
    ; Gentle vertical hover bob: Y = SHIP_P3_CRUISE_Y + (sin(ship_tick * 3) >> 4) (±8 px!)
    push hl
        ld a, (ship_tick)
        ld b, a
        add a, a
        add a, b                    ; tick * 3
        ld h, demo_sin_table >> 8
        ld l, a
        ld a, (hl)
        sra a
        sra a
        sra a
        sra a
        add a, SHIP_P3_CRUISE_Y
        ld b, a                     ; B = Y
    pop hl

    ; Sprite 0 (TOP priority): Flickering Horizontal Afterburner Flame ON TOP of ship!
    push hl
        push bc
            ld bc, SHIP_SIDE_FLAME_XOFF
            add hl, bc
        pop bc
        ld a, (ship_tick)
        and #02                     ; crisp 15 Hz afterburner flicker (2 frames A / 2 frames B!)
        jr z, ship_p3_fa
        ld c, SHIP_P3_PAT_FLAME_B
        ld a, SHIP_SIDE_COL_FLAME_B
        jr ship_p3_ef
ship_p3_fa:
        ld c, SHIP_P3_PAT_FLAME_A
        ld a, SHIP_SIDE_COL_FLAME_A
ship_p3_ef:
        call ship_emit_ec_spr
    pop hl

    ; Sprite 1: Side-View Cockpit/Trim (pat 232)
    ld c, SHIP_P3_PAT_TRIM
    ld a, SHIP_SIDE_COL_TRIM
    call ship_emit_ec_spr

    ; Sprite 2: Side-View Hull (pat 228)
    ld c, SHIP_P3_PAT_HULL
    ld a, SHIP_SIDE_COL_HULL
    call ship_emit_ec_spr
    ld a, (ship_flyby_active)
    ret

; Emit 1 MSX1 SAT sprite with exact Early-Clock clipping (HL = screen_x + 32, B = Y, C = pat, A = col, DE = SAT):
;   Preserves HL & B (and ship_tick!); advances DE by 4!
ship_emit_ec_spr:
    push hl
        ex af, af'                  ; stash color byte in A' (zero RAM clobber!)
        ; Check HL >= 288 (or wrapped negative >= 32768) -> hide off-screen!
        ld a, h
        or a
        jr z, ship_ec_lo
        dec a                       ; H == 1?
        jr nz, ship_ec_hide         ; H >= 2 (or negative wrap) -> hide!
        ld a, l
        cp 32                       ; 256..287 -> screen x = 224..255!
        jr nc, ship_ec_hide
        sub 32                      ; L - 32 (224..255)
        ld h, a                     ; H = SAT X (EC = 0 in A')
        jr ship_ec_wr

ship_ec_lo:
        ld a, l
        cp 32
        jr c, ship_ec_left
        sub 32                      ; screen x = 0..223, EC = 0 in A'
        ld h, a
        jr ship_ec_wr

ship_ec_left:
        ; 0 <= x_off < 32 -> screen x = -32..-1 via Early Clock bit (#80)!
        ld h, a                     ; SAT X = x_off (0..31)
        ex af, af'
        or #80                      ; Early Clock ON (-32 px!)
        ex af, af'
        jr ship_ec_wr

ship_ec_hide:
        ld a, SHIP_SPR_HIDE_Y
        ld (de), a
        inc de
        xor a
        ld (de), a
        inc de
        ld (de), a
        inc de
        ld (de), a
        inc de
    pop hl
    ret

ship_ec_wr:
        ld a, b                     ; SAT Y
        ld (de), a
        inc de
        ld a, h                     ; SAT X
        ld (de), a
        inc de
        ld a, c                     ; SAT Pattern ID
        ld (de), a
        inc de
        ex af, af'                  ; SAT Color | EC
        ld (de), a
        inc de
    pop hl
    ret
