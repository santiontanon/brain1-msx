;-----------------------------------------------
; Reusable 60 Hz 16x16 Vertical Sprite Text Scroller RAM (~390 B total!)
;   Drop-in compatible with ANY sprite-free effect (plasma, plasma2, metaballs, rotozoom2, brain3d3)!
;-----------------------------------------------

; 256-byte page-aligned signed sine table (-127..+127; reuses demo_sin_table in demo.rom!):
IFDEF DEMO_INTEGRATED
vs_sin_tab:             equ demo_sin_table
ELSE
    ds virtual (((($-1)/#0100)+1)*#0100-$)
vs_sin_tab:             ds virtual 256
ENDIF

; 11-slot vertical ring buffer (pitch = 20 px, modulus = 220 -> screen_Y = Y - 18 = -18..+201, ZERO pop-in!):
vs_slot_y:              ds virtual 11   ; logical Y in 0..219 per slot
vs_slot_active:         ds virtual 11   ; 0 = space (hidden), 1 = visible 3-sprite glyph!

; Hardware SAT staging buffer (max 32 sprites x 4 B = 128 B + 1 B #D0 safety = 129 B):
vs_sat_buf:             ds virtual 132

; Runtime scroller state:
vs_text_ptr:            ds virtual 2    ; pointer into null-terminated ASCII scrolltext
vs_text_start:          ds virtual 2    ; start pointer for seamless loop wrap
vs_base_x:              ds virtual 1    ; center X column for ribbon (e.g. 120 center, 18 left, 216 right)
vs_wave_phase:          ds virtual 1    ; 60 Hz sinusoidal wave phase
vs_col_div:             ds virtual 1    ; divider for smooth copper color cycling
vs_col_phase:           ds virtual 1    ; slow vertical copper-bar color cycling phase
vs_upload_slot:         ds virtual 1    ; #FF = none, 0..10 = slot needing 64 B glyph upload
vs_upload_glyph:        ds virtual 1    ; glyph index 0..39 to upload into vs_upload_slot
vs_sat_len:             ds virtual 1    ; exact active SAT byte count (1..121)
vs_cur_slot:            ds virtual 1    ; temp loop index
vs_sat_y_tmp:           ds virtual 1
vs_sat_x_tmp:           ds virtual 1
IFDEF DEMO_INTEGRATED
vs_end_slots:           ds virtual 1    ; trailing empty slots scrolled after null terminator (0..VS_SLOTS)
vs_done:                ds virtual 1    ; 1 once last glyph scrolled cleanly off top of screen!
ELSE
vs_isr_ram:             ds virtual 64   ; relocated VBlank ISR (standalone wrapper)
ENDIF
