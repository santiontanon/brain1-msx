;-----------------------------------------------
; Reusable MSX1 (TMS9918A) VDP helper routines
;-----------------------------------------------

VDP_DATA: equ #98
VDP_CTRL: equ #99


;-----------------------------------------------
; Writes a value to a VDP register (interrupt-safe)
; input:
; - a: value to write
; - b: register number (0..7)
; modifies: af
vdp_write_reg:
    di
        out (VDP_CTRL), a
        ld a, b
        or #80
        out (VDP_CTRL), a
    ei
    ret


;-----------------------------------------------
; Sets the VDP VRAM write address (interrupt-safe)
; input:
; - hl: 14-bit VRAM address (#0000..#3fff)
; modifies: af
vdp_set_write_addr:
    di
        ld a, l
        out (VDP_CTRL), a
        ld a, h
        or #40
        out (VDP_CTRL), a
    ei
    ret


;-----------------------------------------------
; Copies BC bytes from RAM (HL) to VRAM (DE) at full speed.
; NOTE: Only call while screen is blanked (DISSCR) or during VBlank
; for small transfers (uses OUTI at ~16-28 T-states/byte).
; input:
; - hl: source RAM/ROM address
; - de: destination VRAM address
; - bc: byte count (1..16384)
; modifies: af, bc, de, hl
vdp_copy_fast:
    push hl
        ex de, hl
        call vdp_set_write_addr
    pop hl
    ld a, b
    ld b, c
    ld c, VDP_DATA
    or a
    jr z, vdp_copy_fast_last
    ld d, a
    ld a, b
    or a
    jr z, vdp_copy_fast_256
vdp_copy_fast_rem:
    outi
    jr nz, vdp_copy_fast_rem
vdp_copy_fast_256:
    ld b, 0
vdp_copy_fast_page:
    outi
    jr nz, vdp_copy_fast_page
    dec d
    jr nz, vdp_copy_fast_256
    ret
vdp_copy_fast_last:
    outi
    jr nz, vdp_copy_fast_last
    ret


;-----------------------------------------------
; Copies 768 bytes (a full Screen 1/2 Name Table) from RAM (HL) to VRAM (DE)
; safely during active display (>= 32 T-states between consecutive VRAM writes).
; input:
; - hl: source RAM address (768 bytes)
; - de: destination VRAM address
; modifies: af, bc, de, hl
vdp_copy_namtbl_safe:
    push hl
        ex de, hl
        call vdp_set_write_addr
    pop hl
    ld c, VDP_DATA
    ld d, 3
    ld b, 0
vdp_copy_namtbl_safe_loop:
    outi                        ; 16 T
    nop                         ;  4 T
    jr nz, vdp_copy_namtbl_safe_loop  ; 12 T -> 32 T-states between writes
    dec d
    jr nz, vdp_copy_namtbl_safe_loop
    ret


;-----------------------------------------------
; Fills BC bytes of VRAM starting at HL with value A.
; Safe during active display or blanked screen.
; input:
; - hl: destination VRAM address
; - bc: byte count (1..16384)
; - a: fill byte
; modifies: af, bc, d
vdp_fill_vram:
    ld d, a
    call vdp_set_write_addr
    ld a, d
vdp_fill_vram_loop:
    out (VDP_DATA), a           ; 11 T
    dec bc                      ;  6 T
    ld d, a                     ;  4 T
    ld a, b                     ;  4 T
    or c                        ;  4 T
    ld a, d                     ;  4 T
    jr nz, vdp_fill_vram_loop   ; 12 T -> 45 T-states
    ret
