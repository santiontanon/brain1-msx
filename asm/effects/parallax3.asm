;-----------------------------------------------
; Parallax3 Effect — Sideways-Scrolling 80s Perspective Neon Grid (MSX1 Screen 1)
;
; Uses all 7 Screen 1 Pattern Banks in 16 KB VRAM + Double-Buffered Name Tables:
;   Bank 0..6 (Reg 4 = 0,1,2,4,5,6,7): 7 horizontal phase shifts (f/7 of period)
;   Double-buffered Name Tables: #1800 (Reg 2 = 6) & #1C00 (Reg 2 = 7)
;   Relocated Color Table: #1F00 (Reg 3 = #7C)
;   Sprite Attribute Table: #1B00 (Reg 5 = #36)
;   Sprite Pattern Table: #0000 (Reg 6 = 0, sharing tiles 2..3 of Bank 0)
;
; Scene (24 rows x 32 tiles = 256 x 192 px):
;   Rows  0..10 : 3-depth parallax starfield + 64x56 segmented sunset sun
;                 (stars pass cleanly BEHIND the sun)
;   Row  11     : Glowing magenta horizon laser beam + sun base
;   Rows 12..23 : Full 256x96 3D perspective neon grid scrolling SIDEWAYS (left)
;                 around a fixed central vanishing point, with static 1/z
;                 horizontal neon lines and 4 depth color bands
;                 (Magenta -> Electric Blue -> Neon Cyan -> Bright White).
;                 100% procedurally generated on the Z80 at boot!
;   Sprites 0..11: Fast foreground parallax sparkles & neon streaks
;-----------------------------------------------

PARALLAX3_NAMTBL_A:     equ #1800       ; VDP Reg 2 = 6
PARALLAX3_NAMTBL_B:     equ #1c00       ; VDP Reg 2 = 7
PARALLAX3_CLRTBL:       equ #1f00       ; VDP Reg 3 = #7C (#7C * #40 = #1F00)
PARALLAX3_SPT_DEMO:     equ #1800       ; VDP Reg 6 = 3 (unused #1F20..#1FDF inside skipped Bank 3!)
PARALLAX3_SPR_SPK_VRAM: equ #1fa0       ; pat 244 (16x16 sparkle star) & pat 248 (16x16 neon streak)
PARALLAX3_PAT_SPARKLE:  equ 244
PARALLAX3_PAT_STREAK:   equ 248

PARALLAX3_TILE_BLANK:   equ 0
PARALLAX3_TILE_STAR_0:  equ 8           ; Groups 1..3 (tiles 8..31)
PARALLAX3_TILE_SUN_MIN: equ 32          ; Tiles >= 32 are sun/horizon (occlude stars)
PARALLAX3_TILE_HORIZON: equ 56          ; Group 7 (tile 56)

; Sideways grid step speed: advance 1 bank every N frames (1=fast 60Hz, 2=smooth 30Hz)
PARALLAX3_ANIM_SPEED:   equ 2

; Division-free 7-phase perspective geometry (8.8 fixed point):
;   u(y) = #0260 (2.375px) + y * #0012 (0.0703px)
;   grid period s(y) = 7 * u(y) -> 16.625px at horizon, 63.4px at bottom (9.1px/step)
PARALLAX3_U0:           equ #0260
PARALLAX3_DU:           equ #0012


;-----------------------------------------------
; Initializes Screen 1 with 7 pattern banks, procedurally generates all 7
; sideways-scroll phases of the 256x96 neon grid + stars + sunset sun.
parallax3_init:
IFDEF DEMO_OVERLAY
    ; Universal blanked Screen 1 setup with #1 Black border (zero BIOS call, IRQ ON, 16x16 sprites!)
    ld a, #01
    ld b, 7
    call vdp_write_reg          ; Reg 7 = #01 -> Black border FIRST (zero flash!)
    ld a, #a2
    ld (DEMO_RG1SAV), a
    ld b, 1
    call vdp_write_reg          ; Reg 1 = #A2 -> blanked, 16K, IRQ ON, 16x16 sprites
    xor a
    ld b, 0
    call vdp_write_reg          ; Reg 0 = 0   -> Screen 1
    ld a, 6
    ld b, 2
    call vdp_write_reg          ; Reg 2 = 6   -> Name Table A (#1800)
    ld a, #7c
    ld b, 3
    call vdp_write_reg          ; Reg 3 = #7C -> Color Table (#1F00)
    xor a
    ld b, 4
    call vdp_write_reg          ; Reg 4 = 0   -> Pattern Bank 0 (#0000)
    ld a, #36
    ld b, 5
    call vdp_write_reg          ; Reg 5 = #36 -> Sprite Attrs (#1B00)
    ld a, 3
    ld b, 6
    call vdp_write_reg          ; Reg 6 = 3   -> Sprite Patterns (#1800 -> free #1F20..#1FDF!)

    ; 1. Start with pure #11 Black Color Table at #1F00 so Scene 8 can fade IN smoothly from black!
    ld hl, PARALLAX3_CLRTBL
    ld bc, 32
    ld a, #11
    call vdp_fill_vram

    ; Upload 16x16 sparkle (pat 244 @ #1FA0) & streak (pat 248 @ #1FC0) into skipped Bank 3 tail!
    ld hl, PARALLAX3_SPR_SPK_VRAM
    ld bc, 64
    xor a
    call vdp_fill_vram
    ld hl, parallax3_sprite_patterns
    ld de, PARALLAX3_SPR_SPK_VRAM
    ld bc, 8
    call vdp_copy_fast
    ld hl, parallax3_sprite_patterns + 8
    ld de, PARALLAX3_SPR_SPK_VRAM + 32
    ld bc, 8
    call vdp_copy_fast
ELSE
    ld a, COLOR_WHITE
    ld (FORCLR), a
    ld a, COLOR_BLACK
    ld (BAKCLR), a
    ld (BDRCLR), a
    call INIT32
    call DISSCR

    ; Configure custom 7-bank Screen 1 VRAM layout:
    ld a, 6
    ld b, 2
    call vdp_write_reg          ; Reg 2 = 6   -> Name Table A (#1800)
    ld a, #7c
    ld b, 3
    call vdp_write_reg          ; Reg 3 = #7C -> Color Table (#1F00)
    xor a
    ld b, 4
    call vdp_write_reg          ; Reg 4 = 0   -> Pattern Bank 0 (#0000)
    ld a, #36
    ld b, 5
    call vdp_write_reg          ; Reg 5 = #36 -> Sprite Attrs (#1B00)
    xor a
    ld b, 6
    call vdp_write_reg          ; Reg 6 = 0   -> Sprite Patterns (#0000)

    ; 1. Upload 32-byte Color Table to #1F00
    ld hl, parallax3_color_table
    ld de, PARALLAX3_CLRTBL
    ld bc, 32
    call vdp_copy_fast
ENDIF

    ; 2. Clear upper-half Name Table mirror and draw Horizon (Row 11) + Sun (Rows 5..11)
    ld hl, parallax3_sky_namtbl
    ld bc, 384 - 1
    call clear_memory
    call parallax3_draw_sun_and_horizon

    ; 3. Build upper-half patterns (tiles 0..63 = 512 B) and upload to all 7 banks
    call parallax3_gen_sky_patterns

    ; 4. Procedurally generate all 7 sideways-scroll banks of the 12-row neon grid
    ;    (fills VRAM banks 0..6 tiles 64..255 AND parallax3_floor_namtbls in RAM!)
    call parallax3_gen_grid

    ; 5. Reset sky scroll positions, animation state, and sprites
    ld hl, parallax3_sky_pos
    ld bc, (PARALLAX3_SKY_ROWS * 2) - 1
    call clear_memory

    xor a
    ld (parallax3_page), a
    ld (parallax3_bank_idx), a
    ld (parallax3_next_bank), a
    ld a, PARALLAX3_ANIM_SPEED
    ld (parallax3_anim_cnt), a

    ld hl, parallax3_spr_init_pos
    ld de, parallax3_spr_pos
    ld bc, PARALLAX3_NUM_SPRITES * 2
    ldir
IFDEF DEMO_INTEGRATED
    ; Hide 3 top-priority ship slots (0..2) initially at Y=208, copy 12 sparkles into slots 3..14!
    ld hl, parallax3_spratr_buf
    ld b, 3
parallax3_hide_ship3:
    ld (hl), 208
    inc hl
    xor a
    ld (hl), a
    inc hl
    ld (hl), a
    inc hl
    ld (hl), a
    inc hl
    djnz parallax3_hide_ship3
    ld hl, parallax3_spr_init_atr
    ld de, parallax3_spratr_buf + PARALLAX3_SHIP_SPR_OFF
    ld bc, (PARALLAX3_NUM_SPRITES * 4) + 1
    ldir
    ; Patch 12 sparkle pattern IDs (2 -> 244, 3 -> 248) & dim to #1 Black for smooth fade-in!
    ld hl, parallax3_spratr_buf + PARALLAX3_SHIP_SPR_OFF + 2
    ld b, PARALLAX3_NUM_SPRITES
parallax3_patch_sp:
    ld a, (hl)
    cp 2
    ld a, PARALLAX3_PAT_SPARKLE
    jr z, parallax3_psp_ok
    ld a, PARALLAX3_PAT_STREAK
parallax3_psp_ok:
    ld (hl), a
    inc hl
    ld (hl), #01                ; start pitch black during fade-in!
    inc hl
    inc hl
    inc hl
    djnz parallax3_patch_sp
ELSE
    ld hl, parallax3_spr_init_atr
    ld de, parallax3_spratr_buf
    ld bc, (PARALLAX3_NUM_SPRITES * 4) + 1
    ldir
ENDIF

    ; 6. Render Frame 0 sky/sprites and initialize BOTH Name Tables (#1800 and #1C00)
    call parallax3_update_sky
    call parallax3_update_sprites

    ; Upload Rows 0..11 (384 B) + Bank 0 Floor Rows 12..23 (384 B) to NAMTBL A
    ld hl, parallax3_sky_namtbl
    ld de, PARALLAX3_NAMTBL_A
    ld bc, 384
    call vdp_copy_fast
    ld hl, parallax3_floor_namtbls
    ld de, PARALLAX3_NAMTBL_A + 384
    ld bc, 384
    call vdp_copy_fast

    ; Also initialize NAMTBL B (so Row 11 is permanently in both Name Tables!)
    ld hl, parallax3_sky_namtbl
    ld de, PARALLAX3_NAMTBL_B
    ld bc, 384
    call vdp_copy_fast
    ld hl, parallax3_floor_namtbls
    ld de, PARALLAX3_NAMTBL_B + 384
    ld bc, 384
    call vdp_copy_fast

    ld hl, parallax3_spratr_buf
    ld de, SPRATR1
    ld bc, PARALLAX3_SAT_LEN
    call vdp_copy_fast

IFNDEF DEMO_OVERLAY
    call ENASCR
ENDIF
    ret


;-----------------------------------------------
; Advances sky stars, foreground sprites, and computes next sideways-scroll bank.
parallax3_update:
    call parallax3_update_sky
    call parallax3_update_sprites

    ; Step sideways grid bank every PARALLAX3_ANIM_SPEED frames
    ld hl, parallax3_anim_cnt
    dec (hl)
    ret nz
    ld (hl), PARALLAX3_ANIM_SPEED
    ld a, (parallax3_next_bank)
    inc a
    cp PARALLAX3_NUM_BANKS
    jr c, parallax3_next_bank_ok
    xor a
parallax3_next_bank_ok:
    ld (parallax3_next_bank), a
    ret


;-----------------------------------------------
; Uploads updated Sky (Rows 0..10, 352 B) and next bank's Floor (Rows 12..23, 384 B)
; into whichever VRAM Name Table is currently hidden, safely during active display.
parallax3_upload_hidden_namtbl:
    ; Select hidden Name Table base in DE (#1C00 if page==0, #1800 if page==1)
    ld a, (parallax3_page)
    or a
    jr nz, parallax3_hidden_is_a
    ld de, PARALLAX3_NAMTBL_B
    jr parallax3_upload_do
parallax3_hidden_is_a:
    ld de, PARALLAX3_NAMTBL_A
parallax3_upload_do:
    ; 1. Upload top 11 rows (352 bytes = 256 + 96) to hidden_namtbl + 0
    push de
        ex de, hl
        call vdp_set_write_addr
        ld hl, parallax3_sky_namtbl
        ld c, VDP_DATA
        ld b, 0                 ; 256 bytes
parallax3_up_sky1:
        outi                    ; 16 T
        nop                     ;  4 T
        jr nz, parallax3_up_sky1 ; 12 T -> 32 T-states
        ld b, 96                ; 96 bytes (total 352 B)
parallax3_up_sky2:
        outi                    ; 16 T
        nop                     ;  4 T
        jr nz, parallax3_up_sky2 ; 12 T -> 32 T-states
    pop de

    ; 2. Upload Rows 12..23 (384 bytes = 256 + 128) for parallax3_next_bank to hidden + 384
    ld hl, 384
    add hl, de
    call vdp_set_write_addr

    ; Compute source = parallax3_floor_namtbls + next_bank * 384
    ld a, (parallax3_next_bank)
    ld hl, parallax3_floor_nt_ptrs
    add a, a
    ADD_HL_A
    ld e, (hl)
    inc hl
    ld d, (hl)
    ex de, hl                   ; HL = source floor Name Table (384 bytes)

    ld c, VDP_DATA
    ld b, 0                     ; 256 bytes
parallax3_up_flr1:
    outi                        ; 16 T
    nop                         ;  4 T
    jr nz, parallax3_up_flr1    ; 12 T -> 32 T-states
    ld b, 128                   ; 128 bytes (total 384 B)
parallax3_up_flr2:
    outi                        ; 16 T
    nop                         ;  4 T
    jr nz, parallax3_up_flr2    ; 12 T -> 32 T-states
    ret


;-----------------------------------------------
; Call immediately after HALT (start of VBlank):
; Atomically flips BOTH VDP Reg 2 (Name Table) AND VDP Reg 4 (Pattern Bank)
; inside a single di..ei block so floor tile indices always match their bank,
; then uploads the 49-byte Sprite Attribute Table.
parallax3_present:
    ; Compute new page & Reg 2 value in D
    ld a, (parallax3_page)
    xor 1
    ld (parallax3_page), a
    add a, 6                    ; 6 -> #1800, 7 -> #1C00
    ld d, a

    ; Look up Reg 4 value for next_bank in E
    ld a, (parallax3_next_bank)
    ld (parallax3_bank_idx), a
    ld hl, parallax3_bank_regs
    ADD_HL_A
    ld e, (hl)

    ; Atomic VDP Reg 2 + Reg 4 flip + fast VBlank SAT blast (zero EI inside ISR!):
IFDEF DEMO_OVERLAY
    ld a, d
    out (VDP_CTRL), a
    ld a, #82                   ; VDP Reg 2
    out (VDP_CTRL), a
    ld a, e
    out (VDP_CTRL), a
    ld a, #84                   ; VDP Reg 4
    out (VDP_CTRL), a
    xor a
    out (VDP_CTRL), a
    ld a, (SPRATR1 >> 8) | #40
    out (VDP_CTRL), a
    ld hl, parallax3_spratr_buf
    ld c, VDP_DATA
    ld b, PARALLAX3_SAT_LEN
    otir
    ret
ELSE
    di
        ld a, d
        out (VDP_CTRL), a
        ld a, #82               ; VDP Reg 2
        out (VDP_CTRL), a
        ld a, e
        out (VDP_CTRL), a
        ld a, #84               ; VDP Reg 4
        out (VDP_CTRL), a
    ei

    ; Upload Sprite Attribute Table
    ld hl, parallax3_spratr_buf
    ld de, SPRATR1
    ld bc, (PARALLAX3_NUM_SPRITES * 4) + 1
    jp vdp_copy_fast
ENDIF


;===============================================
; Boot-Time Scene & Procedural Grid Generators
;===============================================

;-----------------------------------------------
; Draws static Horizon (Row 11) and 64x56 Synthwave Sun (Rows 5..11, cols 12..19)
; into parallax3_sky_namtbl.
parallax3_draw_sun_and_horizon:
    ld hl, parallax3_sky_namtbl + (11 * 32)
    ld bc, 32 - 1
    ld a, PARALLAX3_TILE_HORIZON
    call clear_memory_a

    ld hl, parallax3_sun_namtbl
    ld de, parallax3_sky_namtbl + (5 * 32) + 12
    ld b, 7
parallax3_draw_sun_row:
    push bc
        push de
            ld bc, 8
            ldir
        pop de
        ex de, hl
        ld bc, 32
        add hl, bc
        ex de, hl
    pop bc
    djnz parallax3_draw_sun_row
    ret


;-----------------------------------------------
; Builds tiles 0..63 (512 bytes) in parallax3_sky_pat_buf and uploads identically
; to all 7 VRAM Pattern Banks.
parallax3_gen_sky_patterns:
    ld hl, parallax3_sky_pat_buf
    ld bc, 512 - 1
    call clear_memory

    ; Sprite patterns at tiles 2..3 (used via Reg 6 = 0)
    ld hl, parallax3_sprite_patterns
    ld de, parallax3_sky_pat_buf + (2 * 8)
    ld bc, 16
    ldir

    ; Procedurally generate 3 star groups (tiles 8..31)
    ld hl, parallax3_star_row_masks
    ld de, parallax3_sky_pat_buf + (PARALLAX3_TILE_STAR_0 * 8)
    ld b, 3
parallax3_gen_star_grp:
    push bc
        ld c, (hl)
        inc hl
        push hl
            ld h, #01
            ld b, 8
parallax3_gen_star_shift:
            push bc
                ld l, c
                ld b, 8
parallax3_gen_star_line:
                rrc l
                ld a, 0
                jr nc, parallax3_gen_star_zero
                ld a, h
parallax3_gen_star_zero:
                ld (de), a
                inc de
                djnz parallax3_gen_star_line
                sla h
            pop bc
            djnz parallax3_gen_star_shift
        pop hl
    pop bc
    djnz parallax3_gen_star_grp

    ; Horizon tile (56) and Sun tiles (Groups 4..7)
    ld hl, parallax3_horizon_pattern
    ld de, parallax3_sky_pat_buf + (PARALLAX3_TILE_HORIZON * 8)
    ld bc, 8
    ldir

    ld hl, parallax3_sun_tiles_g4
    ld de, parallax3_sky_pat_buf + (32 * 8)
    ld bc, 7 * 8
    ldir

    ld hl, parallax3_sun_tiles_g5
    ld de, parallax3_sky_pat_buf + (40 * 8)
    ld bc, 6 * 8
    ldir

    ld hl, parallax3_sun_tiles_g6
    ld de, parallax3_sky_pat_buf + (48 * 8)
    ld bc, 6 * 8
    ldir

    ld hl, parallax3_sun_tiles_g7
    ld de, parallax3_sky_pat_buf + (57 * 8)
    ld bc, 3 * 8
    ldir

    ; Upload 512 bytes to all 7 VRAM Pattern Banks
    ld ix, parallax3_bank_addrs
    ld b, PARALLAX3_NUM_BANKS
parallax3_upload_sky_banks:
    push bc
        ld e, (ix + 0)
        ld d, (ix + 1)
        ld hl, parallax3_sky_pat_buf
        ld bc, 512
        call vdp_copy_fast
        inc ix
        inc ix
    pop bc
    djnz parallax3_upload_sky_banks
    ret


;-----------------------------------------------
; Procedurally generates all 7 sideways-scroll banks of the 12-row neon grid!
; For each bank f = 0..6:
;   - Streams allocated tiles (64..255) directly into bank f's VRAM
;   - Populates bank f's 384-byte Floor Name Table in parallax3_floor_namtbls
parallax3_gen_grid:
    push ix
    push iy
        xor a
        ld (parallax3_gen_bank), a
        ld hl, parallax3_floor_namtbls
        ld (parallax3_gen_nt_ptr), hl

parallax3_gen_bank_loop:
        ; Look up bank_addr, rf, and lf for current bank f
        ld a, (parallax3_gen_bank)
        ld hl, parallax3_bank_addrs
        add a, a
        ADD_HL_A
        ld e, (hl)
        inc hl
        ld d, (hl)
        ld (parallax3_gen_bank_addr), de

        ld a, (parallax3_gen_bank)
        ld hl, parallax3_bank_rf
        ADD_HL_A
        ld a, (hl)
        ld (parallax3_gen_rf), a

        ld a, (parallax3_gen_bank)
        ld hl, parallax3_bank_lf
        ADD_HL_A
        ld a, (hl)
        ld (parallax3_gen_lf), a

        ; Reset scanline unit step u0 = PARALLAX3_U0 (#0260) for Row 0
        ld hl, PARALLAX3_U0
        ld (parallax3_gen_u0), hl

        xor a
        ld (parallax3_gen_row_idx), a

parallax3_gen_row_loop:
        ; Reset tile ID at Screen 1 depth color band boundaries
        ld a, (parallax3_gen_row_idx)
        ld hl, parallax3_band_reset
        ADD_HL_A
        ld a, (hl)
        or a
        jr z, parallax3_gen_no_reset
        ld (parallax3_gen_next_tid), a
parallax3_gen_no_reset:
        ; Clear 256-byte row canvas
        ld hl, parallax3_row_canvas
        ld bc, 256 - 1
        call clear_memory

        ; Draw connected sideways-shifted diagonal lines for dy = 0..7
        xor a
        ld (parallax3_gen_dy), a
parallax3_gen_dy_loop:
        ; u1 = u0 + DU
        ld hl, (parallax3_gen_u0)
        ld de, PARALLAX3_DU
        add hl, de
        ld (parallax3_gen_u1), hl

        ; s0 = 7 * u0, s1 = 7 * u1
        ld de, (parallax3_gen_u0)
        ld a, 7
        call parallax3_mul_de_a
        ld (parallax3_gen_s0), hl

        ld de, (parallax3_gen_u1)
        ld a, 7
        call parallax3_mul_de_a
        ld (parallax3_gen_s1), hl

        ; --- RIGHT HALF: x = 128 + off, off in 0..127, start = rf * u ---
        ld de, (parallax3_gen_u0)
        ld a, (parallax3_gen_rf)
        call parallax3_mul_de_a
        ld (parallax3_gen_off0), hl

        ld de, (parallax3_gen_u1)
        ld a, (parallax3_gen_rf)
        call parallax3_mul_de_a
        ld (parallax3_gen_off1), hl

parallax3_gen_right_loop:
        ld hl, (parallax3_gen_off0)
        bit 7, h                ; hi(off0) < 128 ?
        jr nz, parallax3_gen_right_done

        ld b, h                 ; B = xa (0..127)
        ld a, (parallax3_gen_off1 + 1)
        cp b                    ; hi(off1) > xa ?
        jr z, parallax3_gen_r_eq
        jr c, parallax3_gen_r_eq
        dec a
        cp 128
        jr c, parallax3_gen_r_ok
        ld a, 127
        jr parallax3_gen_r_ok
parallax3_gen_r_eq:
        ld a, b
parallax3_gen_r_ok:
        ld c, a                 ; C = xb (xa <= C <= 127)
parallax3_gen_r_span:
        ld a, b
        add a, 128              ; x = 128 + off
        call parallax3_plot_x
        ld a, b
        cp c
        jr z, parallax3_gen_r_next
        inc b
        jr parallax3_gen_r_span
parallax3_gen_r_next:
        ld hl, (parallax3_gen_off0)
        ld de, (parallax3_gen_s0)
        add hl, de
        ld (parallax3_gen_off0), hl
        ld hl, (parallax3_gen_off1)
        ld de, (parallax3_gen_s1)
        add hl, de
        ld (parallax3_gen_off1), hl
        jr parallax3_gen_right_loop

parallax3_gen_right_done:
        ; --- LEFT HALF: x = 128 - off, off in 1..128, start = lf * u ---
        ld de, (parallax3_gen_u0)
        ld a, (parallax3_gen_lf)
        call parallax3_mul_de_a
        ld (parallax3_gen_off0), hl

        ld de, (parallax3_gen_u1)
        ld a, (parallax3_gen_lf)
        call parallax3_mul_de_a
        ld (parallax3_gen_off1), hl

parallax3_gen_left_loop:
        ld hl, (parallax3_gen_off0)
        ld a, h
        cp 129                  ; hi(off0) <= 128 ?
        jr nc, parallax3_gen_left_done

        ld b, h                 ; B = xa (1..128)
        ld a, (parallax3_gen_off1 + 1)
        cp b                    ; hi(off1) > xa ?
        jr z, parallax3_gen_l_eq
        jr c, parallax3_gen_l_eq
        dec a
        cp 129
        jr c, parallax3_gen_l_ok
        ld a, 128
        jr parallax3_gen_l_ok
parallax3_gen_l_eq:
        ld a, b
parallax3_gen_l_ok:
        ld c, a                 ; C = xb (xa <= C <= 128)
parallax3_gen_l_span:
        ld a, 128
        sub b                   ; x = 128 - off (0..127)
        call parallax3_plot_x
        ld a, b
        cp c
        jr z, parallax3_gen_l_next
        inc b
        jr parallax3_gen_l_span
parallax3_gen_l_next:
        ld hl, (parallax3_gen_off0)
        ld de, (parallax3_gen_s0)
        add hl, de
        ld (parallax3_gen_off0), hl
        ld hl, (parallax3_gen_off1)
        ld de, (parallax3_gen_s1)
        add hl, de
        ld (parallax3_gen_off1), hl
        jr parallax3_gen_left_loop

parallax3_gen_left_done:
        ; u0 = u1 for next scanline
        ld hl, (parallax3_gen_u1)
        ld (parallax3_gen_u0), hl

        ld hl, parallax3_gen_dy
        inc (hl)
        ld a, (hl)
        cp 8
        jp nz, parallax3_gen_dy_loop

        ; --- Allocate tile IDs & write 32 bytes into this bank's Floor Name Table ---
        ld a, (parallax3_gen_next_tid)
        ld (parallax3_gen_row_tid0), a
        ld c, a                 ; C = empty_tid
        inc a
        ld b, a                 ; B = next_tid for non-empty tiles

        ld de, (parallax3_gen_nt_ptr)
        push de                 ; save row start ptr for VRAM streaming!
        ld hl, parallax3_row_canvas
        ld a, 32
parallax3_alloc_col_loop:
        push af
            ld a, (hl)
            inc hl
            or (hl)
            inc hl
            or (hl)
            inc hl
            or (hl)
            inc hl
            or (hl)
            inc hl
            or (hl)
            inc hl
            or (hl)
            inc hl
            or (hl)
            inc hl
            or a
            jr z, parallax3_alloc_empty
            ld a, b
            ld (de), a
            inc b
            jr parallax3_alloc_next
parallax3_alloc_empty:
            ld a, c
            ld (de), a
parallax3_alloc_next:
            inc de
        pop af
        dec a
        jr nz, parallax3_alloc_col_loop

        ; Save updated next_tid and advanced nt_ptr (+32)
        ld a, b
        ld (parallax3_gen_next_tid), a
        ld (parallax3_gen_nt_ptr), de

        ; --- Stream this row's tiles into current bank's VRAM (with static hmask) ---
        pop iy                  ; IY = start of this row's 32-byte Name Table entry
        ld a, (parallax3_gen_row_idx)
        ld hl, parallax3_hlines
        ADD_HL_A
        ld a, (hl)
        ld (parallax3_gen_hmask), a

        ; VRAM address = bank_addr + row_tid0 * 8
        ld a, (parallax3_gen_row_tid0)
        ld l, a
        ld h, 0
        add hl, hl
        add hl, hl
        add hl, hl
        ld de, (parallax3_gen_bank_addr)
        add hl, de
        call vdp_set_write_addr

        ; 1. Stream empty/hline-only tile (row_tid0)
        ld a, (parallax3_gen_hmask)
        ld d, a
        ld b, 8
parallax3_stream_empty:
        rrc d
        ld a, 0
        jr nc, parallax3_stream_empty_out
        ld a, #ff
parallax3_stream_empty_out:
        out (VDP_DATA), a
        djnz parallax3_stream_empty

        ; 2. Stream all non-empty diagonal tiles in column order 0..31
        ld hl, parallax3_row_canvas
        ld a, (parallax3_gen_row_tid0)
        ld e, a                 ; E = empty_tid
        ld c, 32
parallax3_stream_col_loop:
        ld a, (iy + 0)
        cp e
        jr z, parallax3_stream_col_skip
        ld a, (parallax3_gen_hmask)
        ld d, a
        ld b, 8
parallax3_stream_byte:
        ld a, (hl)
        inc hl
        rrc d
        jr nc, parallax3_stream_byte_out
        ld a, #ff
parallax3_stream_byte_out:
        out (VDP_DATA), a
        djnz parallax3_stream_byte
        jr parallax3_stream_col_next
parallax3_stream_col_skip:
        ld a, l
        add a, 8
        ld l, a
        jr nc, parallax3_stream_col_next
        inc h
parallax3_stream_col_next:
        inc iy
        dec c
        jr nz, parallax3_stream_col_loop

        ; Next floor row (0..11)
        ld hl, parallax3_gen_row_idx
        inc (hl)
        ld a, (hl)
        cp PARALLAX3_GRID_ROWS
        jp nz, parallax3_gen_row_loop

        ; Next sideways-scroll bank (0..6)
        ld hl, parallax3_gen_bank
        inc (hl)
        ld a, (hl)
        cp PARALLAX3_NUM_BANKS
        jp nz, parallax3_gen_bank_loop
    pop iy
    pop ix
    ret


;-----------------------------------------------
; Helper: HL = DE * A (for A in 0..7)
; preserves: de
parallax3_mul_de_a:
    ld hl, 0
    or a
    ret z
    ld b, a
parallax3_mul_de_a_loop:
    add hl, de
    djnz parallax3_mul_de_a_loop
    ret


;-----------------------------------------------
; Plots pixel X = A (0..255) on scanline (parallax3_gen_dy) in parallax3_row_canvas.
; preserves: bc, de
parallax3_plot_x:
    push bc
    push de
        ld d, a                 ; D = x
        and 7
        ld e, a                 ; E = x & 7
        ld a, d
        rrca
        rrca
        rrca
        and #1f                 ; A = col = x >> 3 (0..31)
        ld l, a
        ld h, 0
        add hl, hl              ; * 2
        add hl, hl              ; * 4
        add hl, hl              ; * 8
        ld a, (parallax3_gen_dy)
        add a, l
        ld l, a
        ld bc, parallax3_row_canvas
        add hl, bc
        push hl
            ld hl, parallax3_bitmask_r
            ld a, e
            ADD_HL_A
            ld a, (hl)
        pop hl
        or (hl)
        ld (hl), a
    pop de
    pop bc
    ret


;===============================================
; Per-Frame Sky & Sprite Updaters
;===============================================

;-----------------------------------------------
; Updates and draws all 11 sky star rows (Rows 0..10), passing cleanly behind the sun!
parallax3_update_sky:
    push ix
    push iy
        ld ix, parallax3_sky_desc
        ld iy, parallax3_sky_pos
        ld de, parallax3_sky_namtbl
        ld b, PARALLAX3_SKY_ROWS
parallax3_sky_row_loop:
        push bc
            ; 1. Erase previous 4 stars (preserving sun tiles >= 32)
            ld a, (iy + 1)
            rrca
            rrca
            rrca
            and #1f
            ld c, a

            ld a, (ix + 3)
            sub c
            and #1f
            ld l, a
            ld h, 0
            add hl, de
            ld a, (hl)
            cp PARALLAX3_TILE_SUN_MIN
            jr nc, parallax3_erase_skip0
            ld (hl), PARALLAX3_TILE_BLANK
parallax3_erase_skip0:

            ld a, (ix + 4)
            sub c
            and #1f
            ld l, a
            ld h, 0
            add hl, de
            ld a, (hl)
            cp PARALLAX3_TILE_SUN_MIN
            jr nc, parallax3_erase_skip1
            ld (hl), PARALLAX3_TILE_BLANK
parallax3_erase_skip1:

            ld a, (ix + 5)
            sub c
            and #1f
            ld l, a
            ld h, 0
            add hl, de
            ld a, (hl)
            cp PARALLAX3_TILE_SUN_MIN
            jr nc, parallax3_erase_skip2
            ld (hl), PARALLAX3_TILE_BLANK
parallax3_erase_skip2:

            ld a, (ix + 6)
            sub c
            and #1f
            ld l, a
            ld h, 0
            add hl, de
            ld a, (hl)
            cp PARALLAX3_TILE_SUN_MIN
            jr nc, parallax3_erase_skip3
            ld (hl), PARALLAX3_TILE_BLANK
parallax3_erase_skip3:

            ; 2. Advance 8.8 scroll position
            ld a, (iy + 0)
            add a, (ix + 0)
            ld (iy + 0), a
            ld a, (iy + 1)
            adc a, (ix + 1)
            ld (iy + 1), a

            ; 3. Compute new star tile ID and tile column offset
            ld c, a
            and 7
            add a, (ix + 2)
            ld b, a

            ld a, c
            rrca
            rrca
            rrca
            and #1f
            ld c, a

            ; 4. Stamp 4 stars onto blank sky tiles only
            ld a, (ix + 3)
            sub c
            and #1f
            ld l, a
            ld h, 0
            add hl, de
            ld a, (hl)
            or a
            jr nz, parallax3_stamp_skip0
            ld (hl), b
parallax3_stamp_skip0:

            ld a, (ix + 4)
            sub c
            and #1f
            ld l, a
            ld h, 0
            add hl, de
            ld a, (hl)
            or a
            jr nz, parallax3_stamp_skip1
            ld (hl), b
parallax3_stamp_skip1:

            ld a, (ix + 5)
            sub c
            and #1f
            ld l, a
            ld h, 0
            add hl, de
            ld a, (hl)
            or a
            jr nz, parallax3_stamp_skip2
            ld (hl), b
parallax3_stamp_skip2:

            ld a, (ix + 6)
            sub c
            and #1f
            ld l, a
            ld h, 0
            add hl, de
            ld a, (hl)
            or a
            jr nz, parallax3_stamp_skip3
            ld (hl), b
parallax3_stamp_skip3:

            ld hl, 32
            add hl, de
            ex de, hl
            ld bc, 7
            add ix, bc
            inc iy
            inc iy
        pop bc
        dec b
        jp nz, parallax3_sky_row_loop
    pop iy
    pop ix
    ret


;-----------------------------------------------
; Updates 12 foreground hardware sprites
parallax3_update_sprites:
    push ix
        ld hl, parallax3_spr_desc
        ld de, parallax3_spr_pos
        ld ix, parallax3_spratr_buf + PARALLAX3_SHIP_SPR_OFF + 1
        ld b, PARALLAX3_NUM_SPRITES
parallax3_spr_loop:
        ld a, (de)
        sub (hl)
        ld (de), a
        inc hl
        inc de
        ld a, (de)
        sbc a, (hl)
        ld (de), a
        ld (ix + 0), a
        inc hl
        inc de
        inc ix
        inc ix
        inc ix
        inc ix
        djnz parallax3_spr_loop
    pop ix
    ret


;===============================================
; Compact ROM Data Tables
;===============================================

; 7 Pattern Bank VDP Reg 4 values, VRAM addresses, and phase multipliers
parallax3_bank_regs:
    db 0, 1, 2, 4, 5, 6, 7

parallax3_bank_addrs:
    dw #0000, #0800, #1000, #2000, #2800, #3000, #3800

; Sideways shift left by f/7 period: rf = (7-f)%7, lf = f (or 7 for f=0)
parallax3_bank_rf:
    db 0, 6, 5, 4, 3, 2, 1
parallax3_bank_lf:
    db 7, 1, 2, 3, 4, 5, 6

; Precomputed pointers to each bank's 384-byte Floor Name Table in RAM
parallax3_floor_nt_ptrs:
    dw parallax3_floor_namtbls + (0 * 384)
    dw parallax3_floor_namtbls + (1 * 384)
    dw parallax3_floor_namtbls + (2 * 384)
    dw parallax3_floor_namtbls + (3 * 384)
    dw parallax3_floor_namtbls + (4 * 384)
    dw parallax3_floor_namtbls + (5 * 384)
    dw parallax3_floor_namtbls + (6 * 384)

; Tile ID reset at the start of each Screen 1 depth color band (rows 0..11)
parallax3_band_reset:
    db  64,   0,   0            ; Band 0 (Rows 12..14): tiles  64..143 (Magenta)
    db 144,   0,   0,   0       ; Band 1 (Rows 15..18): tiles 144..207 (Blue)
    db 208,   0,   0            ; Band 2 (Rows 19..21): tiles 208..239 (Cyan)
    db 240,   0                 ; Band 3 (Rows 22..23): tiles 240..255 (White)

; Pixel bitmasks: 1 << (7 - (x & 7))
parallax3_bitmask_r:
    db #80, #40, #20, #10, #08, #04, #02, #01

; Static 1/z perspective horizontal neon grid lines across Rows 12..23
; Scanlines: y = [0, 4, 9, 15, 24, 36, 55, 89]
parallax3_hlines:
    db #11, #82, #00, #01, #10, #00, #80, #00, #00, #00, #00, #02

; Screen 1 Color Table (32 bytes at #1F00: FG/BG nibbles)
parallax3_color_table:
    db #11                      ; Group  0 (0..7):    Blank & sprite patterns
    db #41                      ; Group  1 (8..15):   Far stars (Dark Blue / Black)
    db #71                      ; Group  2 (16..23):  Mid stars (Cyan / Black)
    db #f1                      ; Group  3 (24..31):  Near stars (White / Black)
    db #b1                      ; Group  4 (32..39):  Sun top (Yellow / Black)
    db #91                      ; Group  5 (40..47):  Sun upper-mid (Light Red / Black)
    db #81                      ; Group  6 (48..55):  Sun lower-mid (Red / Black)
    db #d1                      ; Group  7 (56..63):  Horizon & sun base (Purple / Black)
    ; Grid Band 0 (Groups 8..17, tiles 64..143): Rows 12..14 — Neon Magenta
    db #d1, #d1, #d1, #d1, #d1, #d1, #d1, #d1, #d1, #d1
    ; Grid Band 1 (Groups 18..25, tiles 144..207): Rows 15..18 — Electric Blue
    db #51, #51, #51, #51, #51, #51, #51, #51
    ; Grid Band 2 (Groups 26..29, tiles 208..239): Rows 19..21 — Neon Cyan
    db #71, #71, #71, #71
    ; Grid Band 3 (Groups 30..31, tiles 240..255): Rows 22..23 — Bright White
    db #f1, #f1

; Star scanline bitmasks (3 depth groups)
parallax3_star_row_masks:
    db #08                      ; Group 1: Far star (1px at y=3)
    db #60                      ; Group 2: Mid star (2px vertical at y=5..6)
    db #06                      ; Group 3: Near star (2px vertical at y=1..2)

; Horizon beam tile (tile 56): crisp 1px magenta laser horizon on bottom scanline
parallax3_horizon_pattern:
    db #00, #00, #00, #00, #00, #00, #00, #ff

; Synthwave Segmented Sun tiles (64x56 px, 22 unique tiles across Groups 4..7)
parallax3_sun_tiles_g4:
    db #00, #00, #00, #00, #00, #03, #0f, #3f  ; tile 32
    db #00, #00, #00, #00, #3f, #ff, #ff, #ff  ; tile 33
    db #00, #00, #00, #00, #fc, #ff, #ff, #ff  ; tile 34
    db #00, #00, #00, #00, #00, #c0, #f0, #fc  ; tile 35
    db #00, #03, #07, #0f, #3f, #7f, #7f, #ff  ; tile 36
    db #ff, #ff, #ff, #ff, #ff, #ff, #ff, #ff  ; tile 37
    db #00, #c0, #e0, #f0, #fc, #fe, #fe, #ff  ; tile 38

parallax3_sun_tiles_g5:
    db #01, #03, #07, #07, #0f, #0f, #00, #1f  ; tile 40
    db #ff, #ff, #ff, #ff, #ff, #ff, #00, #ff  ; tile 41
    db #80, #c0, #e0, #e0, #f0, #f0, #00, #f8  ; tile 42
    db #3f, #3f, #3f, #3f, #00, #00, #7f, #7f  ; tile 43
    db #ff, #ff, #ff, #ff, #00, #00, #ff, #ff  ; tile 44
    db #fc, #fc, #fc, #fc, #00, #00, #fe, #fe  ; tile 45

parallax3_sun_tiles_g6:
    db #7f, #7f, #7f, #00, #00, #7f, #7f, #7f  ; tile 48
    db #ff, #ff, #ff, #00, #00, #ff, #ff, #ff  ; tile 49
    db #fe, #fe, #fe, #00, #00, #fe, #fe, #fe  ; tile 50
    db #7f, #00, #00, #00, #3f, #3f, #3f, #00  ; tile 51
    db #ff, #00, #00, #00, #ff, #ff, #ff, #00  ; tile 52
    db #fe, #00, #00, #00, #fc, #fc, #fc, #00  ; tile 53

parallax3_sun_tiles_g7:
    db #00, #00, #0f, #07, #00, #00, #00, #ff  ; tile 57
    db #00, #00, #ff, #ff, #00, #00, #00, #ff  ; tile 58
    db #00, #00, #f0, #e0, #00, #00, #00, #ff  ; tile 59

; Sun Name Table map (7 rows x 8 cols at Rows 5..11, cols 12..19)
parallax3_sun_namtbl:
    db  0,  0, 32, 33, 34, 35,  0,  0  ; Row 5
    db  0, 36, 37, 37, 37, 37, 38,  0  ; Row 6
    db 40, 41, 41, 41, 41, 41, 41, 42  ; Row 7
    db 43, 44, 44, 44, 44, 44, 44, 45  ; Row 8
    db 48, 49, 49, 49, 49, 49, 49, 50  ; Row 9
    db 51, 52, 52, 52, 52, 52, 52, 53  ; Row 10
    db 57, 58, 58, 58, 58, 58, 58, 59  ; Row 11

; Sky star row descriptors (11 rows x 7 bytes): speed_lo, speed_hi, base_tile, col0..col3
parallax3_sky_desc:
    db #24, #00,  8,  2, 11, 19, 27     ; Row  0: Far
    db #58, #00, 16,  5, 14, 22, 30     ; Row  1: Mid
    db #b0, #00, 24,  1,  9, 17, 25     ; Row  2: Near
    db #30, #00,  8,  7, 15, 23, 31     ; Row  3: Far
    db #70, #00, 16,  3, 12, 20, 28     ; Row  4: Mid
    db #c8, #00, 24,  0,  8, 18, 26     ; Row  5: Near (passes behind sun!)
    db #2c, #00,  8,  4, 10, 21, 29     ; Row  6: Far
    db #64, #00, 16,  2,  9, 22, 30     ; Row  7: Mid
    db #a0, #00, 24,  6, 11, 20, 27     ; Row  8: Near
    db #38, #00,  8,  1,  8, 23, 31     ; Row  9: Far
    db #78, #00, 16,  5, 10, 21, 28     ; Row 10: Mid

; Hardware Sprite Patterns (placed at tiles 2 & 3 of Bank 0, used via Reg 6 = 0)
parallax3_sprite_patterns:
    db #00, #20, #70, #20, #00, #00, #00, #00  ; Pattern 2: 3x3 sparkle star
    db #00, #00, #00, #f0, #00, #00, #00, #00  ; Pattern 3: 4px neon streak

; Foreground sprite speeds (12 x 2 bytes): speed_lo, speed_hi
parallax3_spr_desc:
    db #20, #01                 ; Sprite  0 (y=  6): sky sparkle
    db #60, #01                 ; Sprite  1 (y= 14): sky sparkle
    db #a0, #01                 ; Sprite  2 (y= 22): sky sparkle
    db #e0, #01                 ; Sprite  3 (y= 30): sky sparkle
    db #40, #01                 ; Sprite  4 (y= 38): sky sparkle
    db #80, #01                 ; Sprite  5 (y= 44): sky sparkle (above sun)
    db #00, #02                 ; Sprite  6 (y=102): far neon spark
    db #80, #02                 ; Sprite  7 (y=118): mid-far spark
    db #40, #03                 ; Sprite  8 (y=134): mid spark
    db #00, #04                 ; Sprite  9 (y=150): mid-near streak
    db #c0, #04                 ; Sprite 10 (y=166): near streak
    db #80, #05                 ; Sprite 11 (y=182): foreground streak

; Initial sprite positions (12 x 2 bytes): frac, x
parallax3_spr_init_pos:
    db 0,  28
    db 0, 164
    db 0,  82
    db 0, 218
    db 0, 120
    db 0, 244
    db 0,  48
    db 0, 186
    db 0,  96
    db 0, 204
    db 0,  34
    db 0, 152

; Initial Sprite Attribute Table (12 x 4 bytes: Y, X, pattern=2|3, color + #d0)
parallax3_spr_init_atr:
    db   6,  28, 2, COLOR_WHITE
    db  14, 164, 2, COLOR_LIGHT_BLUE
    db  22,  82, 2, COLOR_YELLOW
    db  30, 218, 2, COLOR_WHITE
    db  38, 120, 2, COLOR_LIGHT_BLUE
    db  44, 244, 2, COLOR_YELLOW
    db 102,  48, 2, COLOR_PURPLE
    db 118, 186, 2, COLOR_LIGHT_BLUE
    db 134,  96, 3, COLOR_LIGHT_BLUE
    db 150, 204, 3, COLOR_WHITE
    db 166,  34, 3, COLOR_YELLOW
    db 182, 152, 3, COLOR_WHITE
    db #d0
