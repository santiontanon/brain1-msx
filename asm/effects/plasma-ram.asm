;-----------------------------------------------
; RAM variables for Full-Screen 60 FPS Screen 1 Plasma (demo-plasma.rom)
;
; IMPORTANT: Include FIRST at org #c000 so all tables are page/row aligned:
;   - plasma_field1     #C000..#CBFF (3,072 B: 48 rows x 64 B circular radial field)
;   - plasma_field2     #CC00..#D7FF (3,072 B: 48 rows x 64 B elliptical/swirl field)
;   - plasma_namtbl_buf #D800..#DAFF (  768 B: 24 rows x 32 B Screen 1 Name Table mirror)
;   - plasma_sin        #DB00..#DBFF (  256 B: signed -127..+127 sine LUT)
;   - plasma_row_ram    #DC00..#DD00 (  257 B: 32x unrolled self-modifying row renderer!)
;   - plasma state + relocated VBlank ISR (#DD01..)
;-----------------------------------------------

; #C000..#CBFF: 48 x 64 circular radial sine field (values 0..127, 64-byte aligned rows!)
plasma_field1:          ds virtual 3072

; #CC00..#D7FF: 48 x 64 elliptical + diagonal interference field (values 0..127)
plasma_field2:          ds virtual 3072

; #D800..#DAFF: 768 B Screen 1 Name Table mirror (blasted in VBlank via 12x64 OUTI!)
plasma_namtbl_buf:      ds virtual 768

; #DB00..#DBFF: 256 B page-aligned signed sine table (-127..+127; reuses demo_sin_table in demo.rom!)
IFDEF DEMO_INTEGRATED
plasma_sin:             equ demo_sin_table
ELSE
plasma_sin:             ds virtual 256
ENDIF

; #DB00.. (in demo.rom) / #DC00.. (standalone): Animation phases & handshake flag
plasma_t1:              ds virtual 1
plasma_t2:              ds virtual 1
plasma_t3:              ds virtual 1
plasma_t4:              ds virtual 1
plasma_t5:              ds virtual 1
plasma_t_cycle:         ds virtual 1
plasma_frame_ready:     ds virtual 1
plasma_x1:              ds virtual 1
plasma_y1:              ds virtual 1
plasma_x2:              ds virtual 1
plasma_y2:              ds virtual 1
plasma_row_phase:       ds virtual 1
plasma_f1_row_lo:       ds virtual 1
plasma_f1_row_hi:       ds virtual 1
IFNDEF DEMO_INTEGRATED
plasma_isr_ram:         ds virtual 48   ; custom VBlank ISR (~38 B)
ENDIF
