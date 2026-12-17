;-----------------------------------------------
; 60.00 FPS Animated MegaBrain + Wipe + Sine Scroller RAM (megabrain2-ram.asm)
;   - MUST start on a 256-byte page boundary (#C000)!
;   - mb2_cloud_buf (3,328 B @ #C000..#CCFF): 13 cloud tile rows (Rows 1..13) x 256 B/page!
;   - mb2_unpack_buf (6,144 B @ #CD00..#E4FF): boot ZX0 scratch buffer;
;       after init, holds mask tables (944 B @ #CD00..#D0AF) AND reuses #D100..#E2FF
;       for the entire 4-phase zero-shift sine-wave scroller (0 extra RAM!!)!
;   - Total Module RAM: ~9,580 B (leaves > 3,400 B free below #F380 incl. PSG music!)
;-----------------------------------------------

mb2_cloud_buf:      ds virtual 3328 ; #C000..#CCFF: 13 pages (Rows 1..13, 8 scanlines x 32 B each!)
mb2_unpack_buf:     ds virtual 6144 ; #CD00..#E4FF: boot ZX0 scratch (reused after init!)

; Post-init overlays inside mb2_unpack_buf (#CD00..#E4FF):
mb2_tile_kind:      equ mb2_unpack_buf                           ; #CD00..#CE9F (416 B)
mb2_edge_masks:     equ mb2_unpack_buf + 416                     ; #CEA0..#CFA7 (boot unpack only)
mb2_edge_sbgs:      equ mb2_unpack_buf + 416 + (MB_EDGE_CNT * 8) ; #CFA8..#D0AF (boot unpack only)
mb2_edge_pairs:     equ mb2_unpack_buf + 416                     ; #CEA0..#D0AF (528 B interleaved mask,sbg!)

; 4-Phase Zero-Shift Sine Scroller Buffers (page-aligned inside unused tail #D100..#E2FF!):
mb2_ring0:          equ mb2_unpack_buf + #0400  ; #D100..#D4FF (1,024 B: 32 cols x 32 B)
mb2_ring1:          equ mb2_unpack_buf + #0800  ; #D500..#D8FF (1,024 B)
mb2_ring2:          equ mb2_unpack_buf + #0c00  ; #D900..#DCFF (1,024 B)
mb2_ring3:          equ mb2_unpack_buf + #1000  ; #DD00..#E0FF (1,024 B)
mb2_sin_ram:        equ mb2_unpack_buf + #1400  ; #E100..#E1FF (256 B page-aligned sine LUT)
mb2_cur_rs:         equ mb2_unpack_buf + #1500  ; #E200..#E21F (32 B current row_start values)
mb2_prev_rs:        equ mb2_unpack_buf + #1520  ; #E220..#E23F (32 B cached VRAM CT row_start per col!)
mb2_in_col:         equ mb2_unpack_buf + #1540  ; #E240..#E25F (32 B incoming proportional glyph)
mb2_acc:            equ mb2_unpack_buf + #1560  ; #E260..#E26F (16 B sliding 8-px accumulator)

IFDEF DEMO_INTEGRATED
; In DEMO_INTEGRATED, pack state vars into unused #E270..#E2FF & shared Layer-2 font into #E300..#E7FF
; so OVL_MB2_BASE (#E800..#F17F) gets a full 2,432 B of contiguous RAM overlay space!
mb2_glyph_w:        equ mb2_unpack_buf + #1570  ; #E270..#E297 (40 B auto-measured glyph widths!)
mb2_sat_buf:        equ mb2_unpack_buf + #1598  ; #E298..#E2AF (24 B)
mb2_sparks:         equ mb2_unpack_buf + #15b0  ; #E2B0..#E2CD (30 B)
mb2_frame_cnt:      equ mb2_unpack_buf + #15ce
mb2_band0_row:      equ mb2_unpack_buf + #15cf
mb2_band2_row:      equ mb2_unpack_buf + #15d0
mb2_cloud_half:     equ mb2_unpack_buf + #15d1
mb2_cloud_pend_r:   equ mb2_unpack_buf + #15d2
mb2_light_idx:      equ mb2_unpack_buf + #15d3
mb2_vram_synced:    equ mb2_unpack_buf + #15d4
mb2_cur_row:        equ mb2_unpack_buf + #15d5
mb2_rng_seed:       equ mb2_unpack_buf + #15d6
mb2_psg_frame:      equ mb2_unpack_buf + #15d7
mb2_phase_mode:     equ mb2_unpack_buf + #15d8
mb2_phase_timer:    equ mb2_unpack_buf + #15d9
mb2_wipe_y:         equ mb2_unpack_buf + #15da
mb2_nt_arm:         equ mb2_unpack_buf + #15db
mb2_text_start:     equ mb2_unpack_buf + #15dc  ; 2 B
mb2_text_ptr:       equ mb2_unpack_buf + #15de  ; 2 B
mb2_cols_left:      equ mb2_unpack_buf + #15e0
mb2_sc_phase:       equ mb2_unpack_buf + #15e1
mb2_sc_head:        equ mb2_unpack_buf + #15e2
mb2_wave_phase:     equ mb2_unpack_buf + #15e3
mb2_col_cnt:        equ mb2_unpack_buf + #15e4
mb2_sc_vb_arm:      equ mb2_unpack_buf + #15e5
mb2_vb_p_hi_end:    equ mb2_unpack_buf + #15e6
mb2_vb_slot_hl:     equ mb2_unpack_buf + #15e7  ; 2 B
mb2_act_slot_hl:    equ mb2_unpack_buf + #15e9  ; 2 B
mb2_sc_done:        equ mb2_unpack_buf + #15eb  ; 1 = scrolltext completed!
mb2_font_ram:       equ mb2_unpack_buf + #1600  ; #E300..#E7FF (40 x 32 B = 1,280 B shared Layer-2 font!)
mb2_ram_used_pad:   ds virtual #0300            ; reserve #E500..#E7FF for mb2_font_ram!
ELSE
mb2_sat_buf:        ds virtual 24   ; 5 cable spark sprites x 4 B + #D0 terminator
mb2_sparks:         ds virtual 30   ; 5 cable spark entities x 6 B

; MegaBrain state:
mb2_frame_cnt:      ds virtual 1
mb2_band0_row:      ds virtual 1    ; 0..11 cloud cycle
mb2_band2_row:      ds virtual 1    ; 11 <-> 12 horizon mist toggle
mb2_cloud_half:     ds virtual 1    ; 0=shift RAM, 1=upload VRAM (used when scroller active!)
mb2_cloud_pend_r:   ds virtual 1    ; row shifted on even frame, uploaded on odd frame
mb2_light_idx:      ds virtual 1
mb2_vram_synced:    ds virtual 1
mb2_cur_row:        ds virtual 1
mb2_rng_seed:       ds virtual 1
mb2_psg_latch:      ds virtual 1
mb2_psg_frame:      ds virtual 1
mb2_frame_ready:    ds virtual 1

; Choreography state:
;   0 = Hold full-screen MegaBrain (120 frames = 2.0s NTSC)
;   1 = Pixel-by-pixel bottom wipe (y = 191 down to 168 = 24 scanlines / 3 tile rows!)
;   2 = Setup 96-tile Color Table (2 frames, invisible while patterns are #00!) + arm NT flip
;   3 = Active 60 FPS Beam-Racing Sine-Wave Copper Scroller in Rows 21..23!
mb2_phase_mode:     ds virtual 1
mb2_phase_timer:    ds virtual 1    ; hold countdown (120..0) / wipe tick / CT setup step
mb2_wipe_y:         ds virtual 1    ; current scanline being cleared (191 down to 168)
mb2_nt_arm:         ds virtual 1    ; 1 = blast 96 B column-major NT for Rows 21..23 in VBlank!

; Scroller state:
mb2_text_start:     ds virtual 2
mb2_text_ptr:       ds virtual 2
mb2_cols_left:      ds virtual 1
mb2_sc_phase:       ds virtual 1    ; 0..3 sub-tile horizontal phase (0,2,4,6 px)
mb2_sc_head:        ds virtual 1    ; 0..31 ring buffer leftmost slot
mb2_wave_phase:     ds virtual 1    ; 0..255 smooth sine-wave phase
mb2_col_cnt:        ds virtual 1
mb2_sc_vb_arm:      ds virtual 1    ; 0=off, 1=VBlank blast cols 0..19, 2=active finish cols 20..31 + CT
mb2_vb_p_hi_end:    ds virtual 1    ; ring buffer p_hi + 4 wrap boundary
mb2_vb_slot_hl:     ds virtual 2    ; col 0 ring slot base HL for VBlank fast-outi
mb2_act_slot_hl:    ds virtual 2    ; col 20 ring slot base HL passed from VBlank to active display

mb2_isr_ram:        ds virtual 64
ENDIF
