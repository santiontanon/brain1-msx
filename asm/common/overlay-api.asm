;===============================================================================
; Shared Fixed Overlay API & RAM Map (asm/common/overlay-api.asm)
;
; Included by:
;   - asm/main.asm (defines the resident jump table at #4018 & demo_sin_table at #4100)
;   - asm/overlays/ovl-*.asm (with DEMO_OVERLAY=1 -> resolves shared calls via #4018!)
;
; Zero circular dependencies: overlays assemble in 1 pass, compress with java/zx0,
; and asm/main.asm incbins build/ovl-*.zx0 cleanly!
;===============================================================================

DEMO_STACK:             equ #f380   ; MSX BIOS work area starts at #F380 (128 B stack: #F300..#F37F)
DEMO_EFFECT_RAM:        equ #c000   ; 256-byte page-aligned shared effect overlay (#C000..#F17F = 12,672 B!)
DEMO_GLOBAL_RAM:        equ #f180   ; Persistent global demo & sound RAM (#F180..#F2FF = 384 B)
DEMO_RG1SAV:            equ #f3e0   ; MSX BIOS VDP R1 shadow register

;-----------------------------------------------
; Fixed Resident API Jump Table (#4018..#405F, 3 B per entry):
DEMO_API_BASE:          equ #4018
DEMO_SIN_ADDR:          equ #4100   ; 256-byte page-aligned shared sine table (#4100..#41FF)

IFDEF DEMO_OVERLAY
DEMO_INTEGRATED:        equ 1
VDP_DATA:               equ #98
VDP_CTRL:               equ #99
PSG_REGS:               equ #a0
PSG_DATA:               equ #a1

vdp_write_reg:          equ DEMO_API_BASE + 0
vdp_set_write_addr:     equ DEMO_API_BASE + 3
vdp_fill_vram:          equ DEMO_API_BASE + 6
vdp_copy_fast:          equ DEMO_API_BASE + 9
clear_memory:           equ DEMO_API_BASE + 12
clear_memory_a:         equ DEMO_API_BASE + 15
dzx0:                   equ DEMO_API_BASE + 18
fade_wait_frames:       equ DEMO_API_BASE + 21
ship_upload_patterns:   equ DEMO_API_BASE + 24
ship_start_approach:    equ DEMO_API_BASE + 27
ship_step_approach:     equ DEMO_API_BASE + 30
demo_wait_vblank:       equ DEMO_API_BASE + 33
demo_set_vblank_hook:   equ DEMO_API_BASE + 36
demo_set_tick_hook:     equ DEMO_API_BASE + 39
demo_clear_hooks:       equ DEMO_API_BASE + 42
play_music_adjusting_tempo: equ DEMO_API_BASE + 45
stop_music:             equ DEMO_API_BASE + 48
demo_sin_table:         equ DEMO_SIN_ADDR
ENDIF

;-----------------------------------------------
; Fixed Overlay RAM Unpack Addresses & Entry Points:

; Overlay 0: Traced Letters ("BRAIN GAMES PRESENTS") — RAM vars #C000..#C05D
OVL_TL_BASE:            equ #c100
OVL_TL_INIT:            equ OVL_TL_BASE + 0
OVL_TL_RENDER:          equ OVL_TL_BASE + 3
OVL_TL_PRESENT:         equ OVL_TL_BASE + 6

; Overlay 1: Brain3D3 (Fly-IN & Fly-OUT Keep-A) — RAM vars #C000..#D563
OVL_B3P_BASE:           equ #d600
OVL_B3P_INIT_FLYIN:     equ OVL_B3P_BASE + 0
OVL_B3P_INIT_OUT_A:     equ OVL_B3P_BASE + 3
OVL_B3P_UPDATE:         equ OVL_B3P_BASE + 6
OVL_B3P_UPLOAD:         equ OVL_B3P_BASE + 9
OVL_B3P_VBLANK_SWAP:    equ OVL_B3P_BASE + 12
OVL_B3P_TICK_60HZ:      equ OVL_B3P_BASE + 15
OVL_B3P_SMAP_A_PTR:     equ OVL_B3P_BASE + 18   ; dw b3p_smap_A (used by morph_a!)
OVL_B3P_PAT_PTR:        equ OVL_B3P_BASE + 20   ; dw b3p_static_patterns (used by morph_a!)
OVL_B3P_CLR0:           equ #2000               ; Brain3D3 Screen 1 Color Table 0
OVL_B3P_CLR1:           equ #2040               ; Brain3D3 Screen 1 Color Table 1

; Overlay 2: BRAIN 1 Living Red/Blue Steam Code + Schedules — RAM vars #C000..#E7D8
;   (Unpacks at #E800 before init and again right after fade-from-white!)
OVL_B1S_BASE:           equ #e800
OVL_B1S_INIT_WHITE:     equ OVL_B1S_BASE + 0    ; HL = ptr to 6-B ROM art table [pg, steam_tex, evap]
OVL_B1S_RENDER:         equ OVL_B1S_BASE + 3
OVL_B1S_PRESENT:        equ OVL_B1S_BASE + 6

; Overlay 3: Path A Morph ("A" -> Triangle -> 32 Dots) — RAM vars #C000..#C40F
;   (Unpacks at #C500 so brain3d3 static 'A' data at #D600 stays intact!)
OVL_MA_BASE:            equ #c500
OVL_MA_RUN:             equ OVL_MA_BASE + 0

; Overlay 4a/4b: Tunnel8 Boot Init (#C000) + Dot Plotters & Shape Tables (#E800..#F0D6)
OVL_T8I_BASE:           equ #c000   ; Stage 1 boot overlay inside empty t8_pat_buf (#C000..#C7FF)!
OVL_T8I_INIT:           equ OVL_T8I_BASE + 0
OVL_T8D_BASE:           equ #e800
OVL_T8D_UNOCC_1X1:      equ OVL_T8D_BASE + 0
OVL_T8D_OCC_1X1:        equ OVL_T8D_BASE + 3
OVL_T8D_UNOCC_2X2:      equ OVL_T8D_BASE + 6
OVL_T8D_OCC_2X2:        equ OVL_T8D_BASE + 9
OVL_T8D_UNOCC_3X3:      equ OVL_T8D_BASE + 12
OVL_T8D_OCC_3X3:        equ OVL_T8D_BASE + 15
OVL_T8D_PAIR_1X1:       equ OVL_T8D_BASE + 18
OVL_T8D_PAIR_2X2:       equ OVL_T8D_BASE + 21
OVL_T8D_PAIR_3X3:       equ OVL_T8D_BASE + 24
OVL_T8D_SYM_AXIAL:      equ OVL_T8D_BASE + 27
OVL_T8D_DOT_PTRS:       equ OVL_T8D_BASE + 30   ; 20 B: t8_dot_ptrs
OVL_T8D_SYM_PTRS:       equ OVL_T8D_BASE + 50   ; 20 B: t8_sym_ptrs
OVL_T8D_DEPTH_COLOR:    equ OVL_T8D_BASE + 70   ; 64 B: t8_depth_color
OVL_T8D_DEPTH_SIZE:     equ OVL_T8D_BASE + 134  ; 64 B: t8_depth_size
OVL_T8D_CURVE_W:        equ OVL_T8D_BASE + 198  ; 64 B: t8_curve_w
OVL_T8D_DR_RET:         equ #e457   ; t8_dot_ram + (t8_dr_ret - t8_dot_rom_start)
OVL_T8D_SQ_CALL1:       equ #e4cd   ; t8_dot_ram + (t8_sq_call1 - t8_dot_rom_start) + 1

; Overlay 5a/5b: Blazing Sun 2-Stage Boot-Init Overlays (100% of procedural generators ZX0-packed!)
OVL_SUN_INIT1_BASE:     equ #c000   ; Stage 1 (#C000..#CE00 inside empty #C000..#DDFF)
OVL_SUN_INIT1_RAM:      equ OVL_SUN_INIT1_BASE + 0  ; Pure-RAM geometry, embers & #D000..#DFFF tileset
OVL_SUN_INIT1_VRAM:     equ OVL_SUN_INIT1_BASE + 3  ; Fast VRAM upload (after ship exit & blanking!)
OVL_SUN_INIT2_BASE:     equ #ea00   ; Stage 2 (#EA00..#EF00; limb_tbl @ #EA00 runs LAST into #EE00..#EFFF!)
OVL_SUN_INIT2_RUN:      equ OVL_SUN_INIT2_BASE + 0

; Overlay 6: Full-Screen 60 FPS Screen 1 Bayer Plasma — RAM vars #C000..#DB0E!
OVL_PLASMA_BASE:        equ #dc00   ; ~1,120 B overlay (#DC00..#E065)
OVL_PLASMA_INIT:        equ OVL_PLASMA_BASE + 0
OVL_PLASMA_UPDATE:      equ OVL_PLASMA_BASE + 3
OVL_PLASMA_PRESENT:     equ OVL_PLASMA_BASE + 6
OVL_PLASMA_PRES_RDY:    equ OVL_PLASMA_BASE + 9
OVL_PLASMA_ADVANCE:     equ OVL_PLASMA_BASE + 12

; Overlay 7 + Shared Font: 60 Hz Vertical Sprite Scroller (coexists with Plasma in #E080..#EFFF!)
OVL_VSCROLL_BASE:       equ #e080   ; Code + scrolltext (#E080..#E37F)
OVL_VSCROLL_RAM:        equ #e380   ; Scroller RAM state (#E380..#E42B, 171 B)
OVL_FONT_BASE:          equ #e600   ; Shared 40-glyph 2-layer font (#E600..#EFFF, 2,560 B)
OVL_VS_INIT:            equ OVL_VSCROLL_BASE + 0
OVL_VS_UPDATE:          equ OVL_VSCROLL_BASE + 3
OVL_VS_PRESENT:         equ OVL_VSCROLL_BASE + 6
OVL_VS_IS_DONE:         equ OVL_VSCROLL_BASE + 9

; Overlay 8a/8b: 60 FPS Orbiting Solar Eclipse + 3-Ch Music Visualizer (RAM #C000..#E745!)
OVL_EC_INIT_BASE:       equ #c000   ; Stage 1 (#C000..#D8BF: VRAM ray banks + 12 dodecahedron frames!)
OVL_EC_INIT1:           equ OVL_EC_INIT_BASE + 0
OVL_EC_RUN_BASE:        equ #e780   ; Stage 2 + 60 FPS Runtime (#E780..#F17F = 2,560 B!)
OVL_EC_INIT2:           equ OVL_EC_RUN_BASE + 0
OVL_EC_RENDER:          equ OVL_EC_RUN_BASE + 3
OVL_EC_PRESENT:         equ OVL_EC_RUN_BASE + 6
OVL_EC_LATCH:           equ OVL_EC_RUN_BASE + 9
OVL_EC_SET_DIM:         equ OVL_EC_RUN_BASE + 12

; Overlay 9: Sideways-Scrolling 80s Neon Grid (Parallax3) — RAM vars #C000..#CF9F!
OVL_P3_BASE:            equ #d000   ; ~2,000 B overlay (#D000..#D800; > 6 KB headroom below #F180!)
OVL_P3_INIT:            equ OVL_P3_BASE + 0
OVL_P3_UPDATE:          equ OVL_P3_BASE + 3
OVL_P3_UPLOAD:          equ OVL_P3_BASE + 6
OVL_P3_PRESENT:         equ OVL_P3_BASE + 9
OVL_P3_MAP_SPR_LUT:     equ OVL_P3_BASE + 12
OVL_P3_CT_PTR:          equ OVL_P3_BASE + 15    ; dw parallax3_color_table
OVL_P3_SAT_PTR:         equ OVL_P3_BASE + 17    ; dw parallax3_spratr_buf

; Overlay 10: 30 FPS True 1x1-Pixel 3D Orbiting Megacity (CityOrbit2) — RAM vars #C000..#D2C9!
OVL_CO2_BASE:           equ #d300   ; ~6.5 KB overlay (#D300..#EC7E; > 1.2 KB headroom below #F180!)
OVL_CO2_INIT:           equ OVL_CO2_BASE + 0
OVL_CO2_RENDER:         equ OVL_CO2_BASE + 3
OVL_CO2_PRESENT:        equ OVL_CO2_BASE + 6

; Overlay 11: Full-Screen 256x192 JIT Halftone Rotozoomer (Rotozoom2) — RAM vars #C000..#EB04!
OVL_ROTO2_BASE:         equ #eb10   ; ~1.5 KB overlay (#EB10..#F17F)
OVL_ROTO2_INIT:         equ OVL_ROTO2_BASE + 0
OVL_ROTO2_UPDATE:       equ OVL_ROTO2_BASE + 3
OVL_ROTO2_PRESENT:      equ OVL_ROTO2_BASE + 6
OVL_ROTO2_ACTIVE_PAL:   equ OVL_ROTO2_BASE + 9

; Overlay 12a/12b: 60 FPS Animated MegaBrain + Bottom Pixel Wipe + Sine Copper Scroller (#E800..#F17F)
OVL_MB2_BASE:           equ #e800   ; RAM vars + shared Layer-2 font live in #C000..#E7FF!
OVL_MB2_INIT:           equ OVL_MB2_BASE + 0    ; Stage 1: unpack art, clouds, masks, shared font & sprites!
OVL_MB2_PAINT_CLOUDS:   equ OVL_MB2_BASE + 0    ; Stage 2: paint initial 13 cloud rows while blanked!
OVL_MB2_RENDER:         equ OVL_MB2_BASE + 3
OVL_MB2_PRESENT:        equ OVL_MB2_BASE + 6
OVL_MB2_IS_DONE:        equ OVL_MB2_BASE + 9

; Overlay 13: CRT "Switching the TV Off" Finale + PSG SFX (#C000, full RAM free!)
OVL_TVOFF_BASE:         equ #c000
OVL_TVOFF_RUN:          equ OVL_TVOFF_BASE + 0  ; A = VBlanks/sec (60 NTSC / 50 PAL)
