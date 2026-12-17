;-----------------------------------------------
; Authentic 1980s CRT "Switching the TV Off" Finale + AY-3-8910 Power-Down SFX (tvoff.asm)
;   Runs directly over the live Screen 2 MegaBrain image (1-to-1 identity NT, zero flash!):
;     Phase 1 (11 fr): Symmetric top+bottom collapse into a blazing 2-px horizontal white scanline (y=95..96)
;                      + crisp PSG mechanical switch click & high-voltage flyback discharge whine!
;     Phase 2 (10 fr): Horizontal beam pinches symmetrically from 256 px -> 4x2 glowing center dot
;                      as the flyback whine sweeps down & decays!
;     Phase 3 (24 fr): Center phosphor dot cools White -> Cyan -> Light Blue -> Dark Blue -> Pitch Black!
;     Phase 4 (5.0 s): Pure black silence (300 VBs NTSC / 250 VBs PAL) before cleanly restarting demo!
;-----------------------------------------------

TVO_NT_BASE:        equ #1800
TVO_PG_MID:         equ #0800       ; Middle Third Pattern Table (Rows 8..15; Row 11 = #0800 + 96*8 = #0B00!)
TVO_CT_MID:         equ #2800       ; Middle Third Color Table   (Row 11 = #2B00, Row 12 = #2C00!)
TVO_ROW11_PG:       equ #0b00       ; y = 88..95 (tile IDs 96..127 in Middle Third)
TVO_ROW11_CT:       equ #2b00
TVO_ROW12_PG:       equ #0c00       ; y = 96..103 (tile IDs 128..159 in Middle Third)
TVO_ROW12_CT:       equ #2c00
TVO_SAT_ADDR:       equ #1b00
TVO_BLANK_TID:      equ 0           ; Tile 0 in each third (zeroed & colored #11 Black for instant row wipe!)
TVO_PAUSE_SECS:     equ 5

tvoff_run:
    ; 0. Hide all hardware sprites immediately & ensure tile 0 in all 3 thirds is pure #1 Black:
    ld hl, TVO_SAT_ADDR
    ld bc, 1
    ld a, #d0
    call vdp_fill_vram

    ld hl, #0000
    call tvo_clear_tile0
    ld hl, #0800
    call tvo_clear_tile0
    ld hl, #1000
    call tvo_clear_tile0

    ; Fire PSG mechanical TV power-switch click (short noise burst on Ch C) + flyback whine on Ch A!
    ld hl, tvo_psg_init
    ld b, TVO_PSG_INIT_CNT
tvo_pi_lp:
    ld d, (hl)
    inc hl
    ld e, (hl)
    inc hl
    call tvo_psg_wr
    djnz tvo_pi_lp

    ; 1. Phase 1: Vertical Collapse — wipe outer rows top (0..10) & bottom (23..13) to pure black
    ;    while flashing the collapsing inner edge rows white!
    xor a                           ; A = top row r (0..10)
tvo_p1_lp:
    push af
        halt
        ; Silence mechanical click after frame 0, then sweep CRT flyback whine pitch down!
        or a
        jr z, tvo_p1_nocut
        ld de, #0a00                ; Ch C click OFF after 1 frame (16 ms crisp click!)
        call tvo_psg_wr
        ld de, #073e                ; Tone A ON only
        call tvo_psg_wr
tvo_p1_nocut:
        pop af
        push af
        add a, a
        add a, a
        add a, #28                  ; sweep pitch smoothly down (#28 -> #50)
        ld e, a
        ld d, 0
        call tvo_psg_wr

        ; Wipe top row r -> tile 0 (#1 Black) in Name Table:
        pop af
        push af
        call tvo_wipe_nt_row

        ; Wipe symmetric bottom row (23 - r) -> tile 0 (#1 Black) in Name Table:
        pop af
        push af
        ld b, a
        ld a, 23
        sub b
        call tvo_wipe_nt_row

        ; Flash BOTH shrinking inner edge rows (r + 1) & (22 - r) blinding white if r < 10:
        pop af
        push af
        cp 10
        jr nc, tvo_p1_nobl
        inc a
        call tvo_flash_edge_row
        pop af
        push af
        ld b, a
        ld a, 22
        sub b
        call tvo_flash_edge_row
tvo_p1_nobl:
    pop af
    inc a
    cp 11
    jr nz, tvo_p1_lp

    ; 2. Snap remaining center Rows 11..12 into a blazing 2-px horizontal white CRT scanline (y=95..96)!
    halt
    ; Wipe Row 11 & Row 12 patterns to a crisp horizontal beam:
    ;   Row 11 (y=88..95): py 0..6 = #00, py 7 (y=95) = #FF (Color: py 6=#71 halo, py 7=#F1 white!)
    ;   Row 12 (y=96..103): py 0 (y=96) = #FF, py 1..7 = #00 (Color: py 0=#F1 white, py 1=#71 halo!)
    ld hl, TVO_ROW11_PG
    ld de, tvo_beam_r11_pg
    call tvo_fill_32_tiles
    ld hl, TVO_ROW11_CT
    ld de, tvo_beam_r11_ct
    call tvo_fill_32_tiles
    ld hl, TVO_ROW12_PG
    ld de, tvo_beam_r12_pg
    call tvo_fill_32_tiles
    ld hl, TVO_ROW12_CT
    ld de, tvo_beam_r12_ct
    call tvo_fill_32_tiles

    ; Hold full-width white scanline 2 VBlanks while flyback whine drops!
    ld a, 2
    call fade_wait_frames

    ; 3. Phase 2: Horizontal Pinch — collapse the 32-tile scanline symmetrically from edges -> center (cols 15..16)!
    ;    Shrinks faster at edges (2 cols/frame) and slows gracefully near center dot!
    ld b, 0                         ; B = outer column index to extinguish (0..14)
    ld c, 11                        ; C = decaying Ch A flyback volume (11 -> 2)
tvo_p2_lp:
    halt
    ; Pitch sweep + volume decay on Ch A (tvo_psg_wr & tvo_blank_sym_col preserve BC!):
    ld a, b
    add a, a
    add a, a
    add a, a
    add a, #54                      ; sweeping down (#54 -> #C4)
    ld e, a
    ld d, 0
    call tvo_psg_wr
    ld a, c
    cp 2
    jr c, tvo_p2_vok
    dec c
tvo_p2_vok:
    ld d, 8
    ld e, c
    call tvo_psg_wr

    ; Blank columns B and (31 - B) in Rows 11 & 12 NT!
    call tvo_blank_sym_col

    ; For outer cols (B < 10), wipe a 2nd pair immediately for snappy authentic CRT acceleration!
    ld a, b
    cp 10
    jr nc, tvo_p2_one
    inc b
    call tvo_blank_sym_col
tvo_p2_one:
    inc b
    ld a, b
    cp 15
    jr c, tvo_p2_lp

    ; 4. Phase 3: Center Phosphor Dot Pinch (cols 15 & 16 -> 4x2 -> 2x2 -> 1x1) & Cool-Down Decay!
    ;    Silence PSG flyback cleanly as the beam finishes collapsing into the glowing dot!
    ld de, #0800
    call tvo_psg_wr
    ld de, #073f
    call tvo_psg_wr

    ld ix, tvo_dot_frames
    ld b, TVO_DOT_STEPS
tvo_p3_lp:
    push bc
        halt
        ; Write left half (col 15, tiles 111 & 143) + right half (col 16, tiles 112 & 144) on PG & CT:
        ld a, (ix + 0)              ; left-col pattern byte (e.g. #03 -> #01 -> #00)
        ld e, (ix + 1)              ; right-col pattern byte (e.g. #C0 -> #80 -> #00)
        ld hl, TVO_ROW11_PG + (15 * 8) + 7
        call tvo_poke_dot_plane
        ld a, (ix + 2)              ; color byte (#F1 -> #71 -> #51 -> #11)
        ld e, a
        ld hl, TVO_ROW11_CT + (15 * 8) + 7
        call tvo_poke_dot_plane

        ld a, (ix + 3)              ; VBlanks to hold this cooling stage
        call fade_wait_frames
        ld de, 4
        add ix, de
    pop bc
    djnz tvo_p3_lp

    ; 5. Phase 4: Clean Pitch-Black 5.0-Second Pause (300 VBs @ 60 Hz NTSC / 250 VBs @ 50 Hz PAL)!
    ;    Input A from caller = VBlanks per second (60 for NTSC, 50 for PAL)
    ld b, TVO_PAUSE_SECS
tvo_p4_lp:
    push bc
        ld a, (tvo_hz_vbs)
        call fade_wait_frames
    pop bc
    djnz tvo_p4_lp
    ret


;-----------------------------------------------
; Helpers (all interrupt-safe & TMS9918A >= 29 T safe!):

; Write PSG register D = value E (interrupt-safe):
tvo_psg_wr:
    di
        ld a, d
        out (PSG_REGS), a
        ld a, e
        out (PSG_DATA), a
    ei
    ret

; Clear tile 0 (8 B PG = #00, 8 B CT = #11) for third base HL (#0000/#0800/#1000):
; (vdp_fill_vram preserves HL!)
tvo_clear_tile0:
    ld bc, 8
    xor a
    call vdp_fill_vram
    ld de, #2000
    add hl, de
    ld bc, 8
    ld a, #11
    jp vdp_fill_vram

; Wipe 32-byte Name Table row A (0..23) to TVO_BLANK_TID (0):
tvo_wipe_nt_row:
    ld l, a
    ld h, 0
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl
    add hl, hl                      ; HL = row * 32
    ld de, TVO_NT_BASE
    add hl, de
    ld bc, 32
    xor a
    jp vdp_fill_vram

; Flash Screen 2 Color Table of row A (1..22) to blinding white (#FF) for 1 frame before it collapses!
; Protects Tile 0 CT (first 8 B of rows 0, 8, 16) so wiped NT rows stay pure #11 Black!
tvo_flash_edge_row:
    ld d, a
    add a, #20
    ld h, a
    ld l, 0                         ; HL = #2000 + row * 256 (each tile row in Screen 2 = 256 B!)
    ld bc, 256
    ld a, d
    and 7
    jr nz, tvo_fer_go
    ld l, 8                         ; Skip Tile 0 CT (#2000/#2800/#3000) so wiped rows stay #11 Black!
    ld bc, 248
tvo_fer_go:
    ld a, #ff
    jp vdp_fill_vram

; Fill 32 consecutive tiles (256 B) at VRAM HL using 8-byte pattern/color template DE:
tvo_fill_32_tiles:
    call vdp_set_write_addr
    ld b, 32
tvo_f32_t:
    push bc
    push de
        ld b, 8
tvo_f32_b:
        ld a, (de)
        inc de
        out (VDP_DATA), a           ; loop = 35 T Z80 >= 29 T TMS9918A safe!
        djnz tvo_f32_b
    pop de
    pop bc
    djnz tvo_f32_t
    ret

; Blank symmetric columns B and (31 - B) in Rows 11 & 12 of Name Table to tile 0 (preserves BC):
tvo_blank_sym_col:
    ld a, b
    call tvo_blank_beam_col
    ld a, 31
    sub b
; Blank column A (0..31) in Rows 11 & 12 of Name Table to tile 0 (preserves BC):
tvo_blank_beam_col:
    ld l, a
    ld h, 0
    ld de, TVO_NT_BASE + (11 * 32)
    add hl, de
    xor a
    call tvo_poke_byte
    ld de, 32
    add hl, de
    xor a
    jp tvo_poke_byte

; Write A to col 15 (HL) & E to col 16 (HL+8) on Row 11, and identically on Row 12 (HL+#F9 / HL+#101):
tvo_poke_dot_plane:
    call tvo_poke_pair
    ld bc, #00f1                    ; (#0B7F+8)+#00F1 = #0C78; (#2B7F+8)+#00F1 = #2C78!
    add hl, bc
tvo_poke_pair:
    call tvo_poke_byte
    ld bc, 8
    add hl, bc
    push af
        ld a, e
        call tvo_poke_byte
    pop af
    ret

; Write single byte A to VRAM address HL (preserves HL, DE, BC):
tvo_poke_byte:
    push af
        call vdp_set_write_addr
    pop af
    out (VDP_DATA), a
    ret


;-----------------------------------------------
; Data Tables (compact!)
TVO_PSG_INIT_CNT:   equ 6
tvo_psg_init:
    db 6, 3                         ; R6  = noise period 3 (crisp mechanical snap)
    db 7, #1e                       ; R7  = Tone A ON + Noise C ON
    db 10, 15                       ; R10 = Ch C vol 15 (loud switch click!)
    db 0, #28                       ; R0  = Ch A fine period #28 (~2.8 kHz CRT flyback whistle!)
    db 1, 0                         ; R1  = Ch A coarse period 0
    db 8, 12                        ; R8  = Ch A vol 12

tvo_hz_vbs:
    db 60                           ; patched at entry by OVL_TVOFF_RUN (60 NTSC / 50 PAL)

tvo_beam_r11_pg:
    db #00, #00, #00, #00, #00, #00, #00, #ff
tvo_beam_r11_ct:
    db #11, #11, #11, #11, #11, #11, #11, #f1
tvo_beam_r12_pg:
    db #ff, #00, #00, #00, #00, #00, #00, #00
tvo_beam_r12_ct:
    db #f1, #11, #11, #11, #11, #11, #11, #11

; Phosphor center dot cooling table: [left_mask, right_mask, color_byte, hold_vblanks]
TVO_DOT_STEPS:      equ 6
tvo_dot_frames:
    db #07, #e0, #f1,  3            ; 6x2 blazing white spot
    db #03, #c0, #f1,  4            ; 4x2 bright white phosphor core
    db #01, #80, #f1,  4            ; 2x2 crisp white pinpoint
    db #01, #80, #71,  5            ; 2x2 cooling cyan phosphor glow
    db #01, #00, #51,  5            ; 1x2 dim blue afterglow
    db #00, #00, #11,  2            ; 0x0 pitch black!
