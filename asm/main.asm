;===============================================================================
;  BRAIN 1 — First-Generation MSX1 Demoscene Production (asm/main.asm)
;  Target hardware: MSX1 (Z80A @ 3.58 MHz, TMS9918A 16 KB VRAM, AY-3-8910 PSG, 16 KB RAM)
;  Target ROM: 48 KB flat linear ROM (#0000..#BFFF; Page 0 ZX0 data via CALSLT, header at #4000!)
;===============================================================================

    include "common/constants.asm"
    include "common/overlay-api.asm"

;-----------------------------------------------
; Clean-Start Scene Jump Table IDs (change DEMO_START_SCENE to jump ahead when testing!):
SCENE_TRACEDLETTERS:    equ 0       ; "BRAIN GAMES PRESENTS" vector trace (no music)
SCENE_BRAIN3D_IN:       equ 1       ; 3D "BRAIN" letters fly IN (<= 2 at once) + thud SFX + dust (no music)
SCENE_BRAIN1_STEAM:     equ 2       ; White flash -> fade into BRAIN 1 + techno2_trance_v2 + 6s steam
SCENE_BRAIN3D_OUT_A:    equ 3       ; White flash -> fade into BRAIN -> B,R,I,N fly OUT (<= 2); A stays!
SCENE_MORPH_TUNNEL:     equ 4       ; Path A morph (A -> Tri -> 32 dots) -> seamless tunnel8 (cx=131)!
SCENE_SUN:              equ 5       ; 3D Rotating Blazing Sun + 8s -> Side-View Ship Flyby + dark_reactor2!
SCENE_PLASMA:           equ 6       ; Full-Screen Locked 60 FPS Screen 1 Bayer Plasma + Left VScroller!
SCENE_ROTOZOOM:         equ 7       ; Full-Screen 256x192 JIT Halftone BRAIN 1 Rotozoomer (dark_reactor2)!
SCENE_ECLIPSE:          equ 8       ; 60 FPS Orbiting 3D Dodecahedron Solar Eclipse + 3-Ch Visualizer!
SCENE_PARALLAX3:        equ 9       ; 80s Sideways-Scrolling Neon Grid + song2_neon_horizon + Ship Cruise!
SCENE_CITYORBIT2:       equ 10      ; 30 FPS True 1x1-Pixel 3D Orbiting Megacity + Sunset Ocean!
SCENE_MEGABRAIN2:       equ 11      ; 60 FPS MegaBrain Citadel + 4s -> Wipe -> Sine Copper Scroller!
SCENE_TVOFF:            equ 12      ; 1980s CRT "Switching the TV Off" + PSG SFX + 5s pause -> restart!

DEMO_START_SCENE:       equ SCENE_TRACEDLETTERS

SONG_TEMPO_TRANCE:      equ 4       ; 50 Hz base tempo for techno2_trance_v2 (auto-skipped on 60 Hz!)
SONG_TEMPO_REACTOR:     equ 5       ; 50 Hz base tempo for techno_dark_reactor2_v3 (125 BPM dark techno!)
SONG_TEMPO_HORIZON:     equ 6       ; 50 Hz base tempo for song2_neon_horizon_v2 (125 BPM 80s synthwave!)
SONG_TEMPO_DUB:         equ 6       ; 50 Hz base tempo for inline5_dub_minimal_4ch_v3 (125 BPM dub minimal!)
SUN_SCENE_FRAMES:       equ 240     ; ~8.0 s roaring 3D Blazing Sun @ locked 30.00 FPS before ship flyby!
EC_SCENE_FRAMES:        equ 480     ; 8.0 s live 60.00 FPS Solar Eclipse + 3-Ch Music Visualizer!
EC_FADE_STEPS:          equ 5       ; 5 dimming steps (1..5 -> pure #1 Pitch Black!)
EC_FADE_STEP_FRAMES:    equ 18      ; 18 frames (0.30 s) per dim step -> 1.50 s smooth live fade-out!
MUSIC_FADE_VBLANKS_EC:  equ 8       ; 8 VBlanks/step -> 113 VBlanks (~1.88 s NTSC / ~2.26 s PAL)
P3_FADE_STEP_FRAMES:    equ 12      ; 12 frames (0.20 s) per perceptual fade step -> 0.80 s smooth live fade!
P3_SOLO_FRAMES:         equ 210     ; 3.5 s solo 80s neon grid before spaceship enters from left (+1.0 s!)
P3_CLRTBL_VRAM:         equ #1f00   ; Parallax3 Screen 1 Color Table VRAM address (R3 = #7C)
CO2_SCENE_FRAMES:       equ 304     ; ~1.19 full orbits (~15.2 s @ 20 FPS NTSC, +~2.4 s!)
ROTO2_FADEIN_STEP_VB:   equ 4       ; 4 steps x 4 VBlanks = 16 VBlanks (0.27 s crisp fade-in on centered BRAIN 1!)
ROTO2_HOLD_VBLANKS:     equ 60      ; 1.00 s exact centered magnified BRAIN 1 hold before rotozooming!
ROTO2_SOLO_FRAMES:      equ 200     ; ~12.5 s full-screen Dots halftone BRAIN 1 rotozoom (cycles 4 palettes!)
ROTO2_FADEOUT_STEP_FR:  equ 7       ; 4 steps x 7 frames = 28 frames (~1.92 s synced w/ 1.88 s music fade!)
MUSIC_FADE_VBLANKS_ROTO: equ 8      ; 8 VBlanks/step -> 113 VBlanks (~1.88 s NTSC, synced w/ fade-out!)
DEMO_INTEGRATED:        equ 1       ; Strip standalone test ISRs/inits & share demo_sin_table
DEMO_PAGE0_ROM:         equ 1       ; Enable 48 KB flat Page 0 (#0000..#3FFF) CALSLT auto-routing in dzx0!
DEMO_MUSIC_FADE:        equ 1       ; Enable zero-spike fade hook inside flush_PSG_registers
MUSIC_FADE_MAX_ATTEN:   equ 15      ; Full AY-3-8910 4-bit attenuation -> silence
MUSIC_FADE_HW_VOL:      equ 14      ; Software-volume fallback for HW-envelope (#10) channels
MUSIC_FADE_VBLANKS_SHIP: equ 9      ; 9 VBlanks/step -> 127 VBlanks (~2.12 s NTSC -> 0.00 s sun gap!)
PSG_REG_MIXER:          equ 7       ; AY-3-8910 R7 mixer register
PSG_REG_VOL_A:          equ 8       ; AY-3-8910 R8..R10 channel A/B/C volume registers
PSG_REG_ENV_LO:         equ 11      ; AY-3-8910 R11..R13 hardware envelope registers
B3P_STEP_MIN_VB:        equ 2       ; locked 30.00 FPS NTSC (2/2) / 25.00 FPS PAL (2/2) constant speed!
B1S_CT_MID_VRAM:        equ #2800   ; Middle Third Color Table VRAM address
B1S_CT_BOT_VRAM:        equ #3000   ; Bottom Third Color Table VRAM address
B1S_FADE_CT_BUF:        equ #e800   ; 2,048 B (#E800..#EFFF) scratch above b1s_ram_end (preserves steam banks!)
B1S_FADE_LUT_PAGE:      equ #f0     ; 256-byte lut256 page (#F000..#F0FF, 128 B below DEMO_GLOBAL_RAM!)
B1S_FADE_LUT_BLACK:     equ (B1S_FADE_LUT_PAGE << 8) | FADE_BYTE_BLACK
B1S_SCENE_UPDATES:      equ 150     ; ~5.0 s live steam @ locked 30.00 FPS NTSC (150 x 2 VBlanks)


;===============================================================================
; Page 0 (#0000..#3FFF, 16 KB): ZX0 Overlays & Compressed Art (accessed via CALSLT!)
;   NOTE: Must NOT start with "AB" header (cartridge header lives at #4000 only!).
;         Includes an 8-byte IM1 VBlank handler at #0038 so 60 Hz music plays cleanly
;         with ZERO audio stutter even during large Page 0 decompressions!
;===============================================================================
    org #0000

page0_start:
decompress_from_page0_internal:
    ld hl, (page0_arg_src)
    ld de, (page0_arg_dst)
    ei                              ; allow 60 Hz music ISR via #0038 -> demo_isr_ram!
    call dzx0_direct                ; run resident Page 1 dzx0 directly (zero code duplication!)
    di                              ; CALSLT expects di while restoring BIOS into Page 0
    ret

    ds #0038 - $
page0_im1_handler:
    push af
        in a, (VDP_CTRL)            ; acknowledge TMS9918A VBlank IRQ (mirrors BIOS #0038)
    pop af
    jp demo_isr_ram                 ; persistent RAM ISR (ends with pop..ei..ret -> resumes dzx0!)

    ; Compressed Art & ZX0 RAM Code Overlays (auto-routed transparently by dzx0!):
B1S_ART_ONLY: equ 1
    include "data/brain1-steam-data.asm"

demo_overlays_start:
ovl_tracedletters_zx0:
    incbin "../build/ovl-tracedletters.zx0"
ovl_brain3d3_zx0:
    incbin "../build/ovl-brain3d3.zx0"
ovl_brain1_steam_zx0:
    incbin "../build/ovl-brain1-steam.zx0"
ovl_eclipse_run_zx0:
    incbin "../build/ovl-eclipse-run.zx0"
ovl_tunnel8_init_zx0:
    incbin "../build/ovl-tunnel8-init.zx0"
ovl_sun_init1_zx0:
    incbin "../build/ovl-sun-init1.zx0"
ovl_sun_init2_zx0:
    incbin "../build/ovl-sun-init2.zx0"
ovl_plasma_zx0:
    incbin "../build/ovl-plasma.zx0"
ovl_vscroll_zx0:
    incbin "../build/ovl-vscroll.zx0"
ovl_vscroll_font_zx0:
    incbin "../build/ovl-vscroll-font.zx0"
ovl_eclipse_init_zx0:
    incbin "../build/ovl-eclipse-init.zx0"
ovl_rotozoom2_zx0:
    incbin "../build/ovl-rotozoom2.zx0"
demo_overlays_end:

page0_used_end:
    ds #4000 - $                    ; Pad Page 0 cleanly to 16 KB right before #4000 header!


;===============================================================================
; Page 1 & 2 ROM Header (#4000..#BFFF, 32 KB -> 48 KB total linear MSX1 ROM!)
;===============================================================================
    org #4000

    db "AB"                         ; MSX ROM signature
    dw Execute                      ; Entry point
    db 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    db 'ASCII16'

;-----------------------------------------------
; Fixed Resident API Jump Table (#4018..#404A, shared by all ZX0 RAM overlays!):
    ds DEMO_API_BASE - $
    jp vdp_write_reg                ; #4018
    jp vdp_set_write_addr           ; #401B
    jp vdp_fill_vram                ; #401E
    jp vdp_copy_fast                ; #4021
    jp clear_memory                 ; #4024
    jp clear_memory_a               ; #4027
    jp dzx0                         ; #402A
    jp fade_wait_frames             ; #402D
    jp ship_upload_patterns         ; #4030
    jp ship_start_approach          ; #4033
    jp ship_step_approach           ; #4036
    jp demo_wait_vblank             ; #4039
    jp demo_set_vblank_hook         ; #403C
    jp demo_set_tick_hook           ; #403F
    jp demo_clear_hooks             ; #4042
    jp play_music_adjusting_tempo   ; #4045
    jp stop_music                   ; #4048


;===============================================================================
; Cold Boot & Global Initialization (fits cleanly inside #404B..#40FF!)
;===============================================================================
Execute:
    di
        ld sp, DEMO_STACK
        ld a, RET_OPCODE
        ld (HKEY), a
        ld (TIMI), a
    ei

    ; Clear persistent global RAM (#F180..end_of_global_ram):
    ld hl, DEMO_GLOBAL_RAM
    ld bc, (end_of_global_ram - DEMO_GLOBAL_RAM) - 1
    call clear_memory

    call SETPAGES32K

    call CheckIf60Hz                ; 0 = 50 Hz PAL, 1 = 60 Hz NTSC
    ld (isComputer50HzOr60Hz), a

    xor a
    ld (CLIKSW), a
    ld (BAKCLR), a
    ld (BDRCLR), a
    call CHGCLR

    call stop_music
    call demo_clear_hooks
    call demo_setup_isr

;-----------------------------------------------
; Jump straight to DEMO_START_SCENE (makes testing later scenes effortless!):
demo_launch_start:
    ld a, DEMO_START_SCENE
    add a, a
    ld l, a
    ld h, 0
    ld de, demo_scene_jump_table
    add hl, de
    ld e, (hl)
    inc hl
    ld d, (hl)
    ex de, hl
    jp (hl)

demo_scene_jump_table:
    dw demo_seq_tracedletters       ; SCENE_TRACEDLETTERS (0)
    dw demo_seq_brain3d_in          ; SCENE_BRAIN3D_IN    (1)
    dw demo_seq_brain1_steam        ; SCENE_BRAIN1_STEAM  (2)
    dw demo_seq_brain3d_out_a       ; SCENE_BRAIN3D_OUT_A (3)
    dw demo_seq_morph_tunnel        ; SCENE_MORPH_TUNNEL  (4)
    dw demo_seq_sun                 ; SCENE_SUN           (5)
    dw demo_seq_plasma              ; SCENE_PLASMA        (6)
    dw demo_seq_rotozoom            ; SCENE_ROTOZOOM      (7)
    dw demo_seq_eclipse             ; SCENE_ECLIPSE       (8)
    dw demo_seq_parallax3           ; SCENE_PARALLAX3     (9)
    dw demo_seq_cityorbit2          ; SCENE_CITYORBIT2    (10)
    dw demo_seq_megabrain2          ; SCENE_MEGABRAIN2    (11)
    dw demo_seq_tvoff               ; SCENE_TVOFF         (12)

;-----------------------------------------------
; Page-Aligned Fixed Shared 256-Byte Sine Table (#4100..#41FF):
    ds DEMO_SIN_ADDR - $
    include "common/sin-table.asm"


;===============================================================================
; Master Demo Sequence (each label is a clean entry point for jump-ahead testing!)
;===============================================================================
demo_seq_tracedletters:
    call scene_tracedletters

demo_seq_brain3d_in:
    call scene_brain3d_in
    call scene_flash_b3d_to_white

demo_seq_brain1_steam:
    call scene_brain1_steam

demo_seq_brain3d_out_a:
    call scene_brain3d_out_keep_a
    xor a                           ; A = 0: seamless zero-blank handoff from solo 'A'!
    jr demo_seq_morph_tunnel_go

demo_seq_morph_tunnel:
    ld a, 1                         ; A = 1: cold jump-ahead start (init Screen 1 & draw 'A'!)
demo_seq_morph_tunnel_go:
    call scene_morph_and_tunnel

demo_seq_sun:
    call scene_sun

demo_seq_plasma:
    call scene_plasma

demo_seq_rotozoom:
    call scene_rotozoom

demo_seq_eclipse:
    call scene_eclipse

demo_seq_parallax3:
    call scene_parallax3

demo_seq_cityorbit2:
    call scene_cityorbit2

demo_seq_megabrain2:
    call scene_megabrain2

demo_seq_tvoff:
    call scene_tvoff

    ; Cleanly restart BRAIN 1 from the beginning after the 5-second black pause!
    jp demo_launch_start


;===============================================================================
; Scene 0: "BRAIN GAMES PRESENTS" Vector Trace (no music)
;===============================================================================
scene_tracedletters:
    call stop_music
    call demo_clear_hooks
    call demo_init_screen2_blanked

    ; Clear effect overlay RAM & unpack tracedletters ZX0 code overlay (#C100):
    ld bc, (tl_ram_end - DEMO_EFFECT_RAM) - 1
    call demo_clear_effect_ram
    ld hl, ovl_tracedletters_zx0
    ld de, OVL_TL_BASE
    call dzx0

    call OVL_TL_INIT

    ; Install VBlank presenter hook BEFORE turning display on:
    ld hl, OVL_TL_PRESENT
    call demo_set_vblank_hook
    call demo_display_on

scene_tl_loop:
    call OVL_TL_RENDER
    ld a, (tl_done)
    or a
    jr nz, scene_tl_exit
    call demo_wait_vblank
    jr scene_tl_loop

scene_tl_exit:
    call demo_clear_hooks
    ret


;===============================================================================
; Scene 1: 3D "BRAIN" Letters Fly IN (<= 2 active) + Impact THUD SFX + Dust (no music)
;===============================================================================
scene_brain3d_in:
    call stop_music
    call demo_clear_hooks

    ; Clear effect overlay RAM & unpack brain3d3 ZX0 code+data+logo overlay (#D600):
    ld bc, (b3p_ram_end - DEMO_EFFECT_RAM) - 1
    call demo_clear_effect_ram
    ld hl, ovl_brain3d3_zx0
    ld de, OVL_B3P_BASE
    call dzx0

    ; Init Screen 1, static aligned BRAIN tiles, dust sprites, LUTs, & Fly-IN trajectories (returns blanked):
    call OVL_B3P_INIT_FLYIN

    ; Install frame-swap VBlank hook + 60 Hz tick hook (PSG thud + dust sprites!) before display ON:
    ld hl, OVL_B3P_VBLANK_SWAP
    call demo_set_vblank_hook
    ld hl, OVL_B3P_TICK_60HZ
    call demo_set_tick_hook
    call demo_display_on

    call scene_b3d_run_paced_loop
    call demo_clear_hooks
    call stop_music                 ; ensure PSG silenced cleanly on exit
    ret

; Shared constant-velocity 30.00 FPS NTSC (2/2) loop for Fly-IN and Fly-OUT Keep-A:
scene_b3d_run_paced_loop:
scene_b3i_loop:
    ld a, (interrupt_cycle)
    ld (b3p_frame_start), a

    call OVL_B3P_UPDATE
    call OVL_B3P_UPLOAD
    call demo_wait_vblank

    ; Constant-velocity frame pacing (wait until >= B3P_STEP_MIN_VB VBlanks elapsed):
scene_b3i_pace:
    ld a, (interrupt_cycle)
    ld hl, b3p_frame_start
    sub (hl)
    cp B3P_STEP_MIN_VB
    jr nc, scene_b3i_paced
    halt
    jr scene_b3i_pace
scene_b3i_paced:
    ld a, (b3p_done)
    or a
    jr z, scene_b3i_loop
    ret


;-----------------------------------------------
; Screen 1 BRAIN Flash Helpers (shared active CLR0/CLR1 selector):
scene_flash_b3d_to_white:
    call scene_b3d_prep_fade
    jp fade_s1_to_white

scene_fade_b3d_from_white:
    call scene_b3d_prep_fade
    jp fade_s1_from_white

scene_b3d_prep_fade:
    ld a, (b3p_active_buf)
    or a
    ld de, OVL_B3P_CLR0
    jr z, scene_bpf_ok
    ld de, OVL_B3P_CLR1
scene_bpf_ok:
    ld hl, b3p_clrtbl_buf
    ld a, FADE_COLOR_BLACK
    ld b, FADE_S1_STEP_DELAY
    ret


;===============================================================================
; Scene 2: White Flash -> Fade Into BRAIN 1 (w/ Frame 0 Steam!) -> techno2_trance_v2 + 8s Steam -> White
;===============================================================================
scene_brain1_steam:
    call demo_clear_hooks
    call stop_music

    ; 1. Switch cleanly to blanked Screen 2 with solid #F White backdrop (0 black glitch!):
    call demo_init_screen2_white

    ; 2. Clear overlay RAM, unpack brain1-steam ZX0 code overlay (#E800), build steam banks & paint frame 0!
    ld bc, (b1s_ram_end - DEMO_EFFECT_RAM) - 1
    call demo_clear_effect_ram
    ld hl, ovl_brain1_steam_zx0
    ld de, OVL_B1S_BASE
    call dzx0
    ld hl, b1s_art_ptrs
    call OVL_B1S_INIT_WHITE

    ; 3. Turn display ON (seamless #F white!) & fade straight into BRAIN 1 + frame 0 steam!
    ;    (Fade uses #E800..#F0FF scratch freely while prebuilt steam banks #C000..#E7D8 stay 100% intact!)
    call demo_display_on
    call scene_b1s_fade_from_white

    ; 4. Re-unpack brain1-steam code overlay (#E800, ~2.5 ms!), drop techno2_trance_v2, & ignite live steam!
    ld hl, ovl_brain1_steam_zx0
    ld de, OVL_B1S_BASE
    call dzx0

    ld a, SONG_TEMPO_TRANCE
    ld hl, music_techno2_trance
    call play_music_adjusting_tempo

    ld hl, OVL_B1S_PRESENT
    call demo_set_vblank_hook

    ld bc, B1S_SCENE_UPDATES
scene_b1s_loop:
    push bc
        call OVL_B1S_RENDER
        call demo_wait_vblank
    pop bc
    dec bc
    ld a, b
    or c
    jr nz, scene_b1s_loop

    ; 5. Clear VBlank VDP hook & fade smoothly back to blinding #F White (music keeps pumping!)
    call demo_clear_hooks
    jp scene_b1s_fade_to_white

b1s_art_ptrs:
    dw b1s_pg_mb_comp, b1s_steam_tex_comp, b1s_evap_comp

; 4-step Fade From/To White for BRAIN 1 (streams split Mid/Bot CT via #E800 scratch + #F000 lut256):
scene_b1s_fade_from_white:
    ld ix, fade_white_lut_3
    ld iy, FADE_LUT_STRIDE_NEG
    jr scene_b1s_fade_run

scene_b1s_fade_to_white:
    ld ix, fade_white_lut_1
    ld iy, FADE_LUT_STRIDE_POS

scene_b1s_fade_run:
    call scene_b1s_fade_step_wait
    call scene_b1s_fade_step_wait
    call scene_b1s_fade_step_wait
    jr scene_b1s_fade_apply_step

scene_b1s_fade_step_wait:
    call scene_b1s_fade_apply_step
    ld a, FADE_S2_STEP_DELAY
    call fade_wait_frames
    push iy
    pop bc
    add ix, bc
    ret

scene_b1s_fade_apply_step:
    push ix
        push ix
        pop hl
        ld a, B1S_FADE_LUT_PAGE
        call fade_build_lut256
    pop ix
    halt
    ld a, (ix + FADE_COLOR_BLACK)
    ld b, 7
    call vdp_write_reg
    ld a, (B1S_FADE_LUT_BLACK)
    ld hl, FADE_S2_CT_BASE
    call fade_s2_fill_tile_safe
    ld hl, b1s_ct_mid_comp
    ld de, B1S_FADE_CT_BUF
    call dzx0
    ld hl, B1S_FADE_CT_BUF
    ld de, B1S_CT_MID_VRAM
    ld c, FADE_S2_TOP_PAGES
    ld a, B1S_FADE_LUT_PAGE
    call fade_s2_ct_stream
    ld hl, b1s_ct_bot_comp
    ld de, B1S_FADE_CT_BUF
    call dzx0
    ld hl, B1S_FADE_CT_BUF
    ld de, B1S_CT_BOT_VRAM
    ld c, FADE_S2_TOP_PAGES
    ld a, B1S_FADE_LUT_PAGE
    jp fade_s2_ct_stream


;===============================================================================
; Scene 3: Fade From White -> 5 "BRAIN" Letters -> B, R, I, N Fly OUT (<= 2 at once), "A" Remains!
;===============================================================================
scene_brain3d_out_keep_a:
    call demo_clear_hooks

    ; If jumped here directly via DEMO_START_SCENE, start techno2_trance_v2 automatically:
    ld a, (MUSIC_play)
    or a
    jr nz, scene_b3oa_music_ok
    ld a, SONG_TEMPO_TRANCE
    ld hl, music_techno2_trance
    call play_music_adjusting_tempo
scene_b3oa_music_ok:
    ; Clear effect overlay RAM, unpack brain3d3 ZX0 overlay (#D600), & init Screen 1 "BRAIN" behind white!
    ld bc, (b3p_ram_end - DEMO_EFFECT_RAM) - 1
    call demo_clear_effect_ram
    ld hl, ovl_brain3d3_zx0
    ld de, OVL_B3P_BASE
    call dzx0
    call OVL_B3P_INIT_OUT_A

    ; Turn display ON (seamless #F pure white!), fade smoothly into gleaming white "BRAIN" on #1 black:
    call demo_display_on
    call scene_fade_b3d_from_white

    ; Install frame-swap VBlank hook (no tick hook -> music keeps pumping uninterrupted!) & fly out B,R,I,N!
    ld hl, OVL_B3P_VBLANK_SWAP
    call demo_set_vblank_hook
    call scene_b3d_run_paced_loop

    call demo_clear_hooks
    ret


;===============================================================================
; Scene 4: Path A Morph ("A" -> Triangle -> 32 Dots) -> Seamless 3D Tunnel8 (cx = 131!)
;   input: A = 0 for seamless handoff from Scene 3, 1 for cold jump-ahead start
;===============================================================================
scene_morph_and_tunnel:
    push af
        call demo_clear_hooks
        ld a, (MUSIC_play)
        or a
        jr nz, scene_mt_music_ok
        ld a, SONG_TEMPO_TRANCE
        ld hl, music_techno2_trance
        call play_music_adjusting_tempo
scene_mt_music_ok:
    pop af

    ; 1. Unpack morph_a ZX0 overlay (#C500); on cold jump-ahead (A=1), also unpack brain3d3 (#D600) for static 'A'!
    push af
        or a
        jr z, scene_mt_b3_ready
        ld hl, ovl_brain3d3_zx0
        ld de, OVL_B3P_BASE
        call dzx0
scene_mt_b3_ready:
        ld hl, ovl_morph_a_zx0
        ld de, OVL_MA_BASE
        call dzx0
    pop af
    call OVL_MA_RUN

    ; 2. Zero-blank seamless handoff: clear RAM, unpack & run tunnel8 init (#C000), clear #C000..#CAFF,
    ;    & unpack tunnel8 dot plotters + shape tables (#E800)!
    ld bc, (t8_ram_end - DEMO_EFFECT_RAM) - 1
    call demo_clear_effect_ram
    ld hl, ovl_tunnel8_init_zx0
    ld de, OVL_T8I_BASE
    call dzx0
    call OVL_T8I_INIT
    ld bc, (2048 + 768) - 1
    call demo_clear_effect_ram
    ld hl, ovl_tunnel8_dots_zx0
    ld de, OVL_T8D_BASE
    call dzx0

    ; 3. Install atomic VBlank 768 B NT blast + ship SAT hook & fly through Triangle -> Circle!
    ld hl, scene_t8_vblank
    call demo_set_vblank_hook

scene_t8_loop:
    call t8_update
    call t8_upload_hidden_pat_clr
    call ship_update_tunnel
    call demo_wait_vblank
    ld a, (t8_done)
    or a
    jr z, scene_t8_loop

    ; 4. Tunnel complete: clear VBlank hook, start smooth music fade-out & non-blocking 60 FPS ship exit!
    ;    (Returns immediately while ship banks off-screen & music fades -> Scene 5 precomputes in parallel!)
    call demo_clear_hooks
    ld a, MUSIC_FADE_VBLANKS_SHIP
    call demo_music_fade_start
    jp ship_exit_start

scene_t8_vblank:
    call t8_vblank_blast_and_swap
    jp ship_blast_sat_vblank


;===============================================================================
; Scene 5: 3D Rotating Blazing Sun + 360-deg Roaring Flame Corona + techno_dark_reactor2_v3
;===============================================================================
scene_sun:
    ; 1. Clear full sun RAM (#C000..sun_ram_end = #F0C1; ship_* lives safely at #F24D+!):
    ;    Do NOT blank Screen 2 or clear tick hook yet so Scene 4's ship finishes banking off-screen!
    ld bc, (sun_ram_end - DEMO_EFFECT_RAM) - 1
    call demo_clear_effect_ram

    ; 2. Stage 1 PURE-RAM precompute (#C000 -> #E000 geometry, #F000 embers, #D000..#DFFF tileset!)
    ;    Overlaps with ship_exit_tick (60 FPS) AND techno2_trance_v2 fade-out (0 VRAM writes here!):
    ld hl, ovl_sun_init1_zx0
    ld de, OVL_SUN_INIT1_BASE
    call dzx0
    call OVL_SUN_INIT1_RAM

    ; 3. Wait for ship exit (if still finishing), clear hooks, blank black Screen 2 & blast VRAM!
    call ship_exit_wait
    call demo_clear_hooks
    call demo_init_screen2_blanked
    call OVL_SUN_INIT1_VRAM

    ; Upload side-view spaceship sprite patterns (128 B -> #3880, pat 16..28) for end-of-scene flyby!
    ld hl, ship_side_pats
    ld de, SHIP_SIDE_SPG_VRAM
    ld bc, SHIP_SIDE_BYTES
    call vdp_copy_fast
    xor a
    ld (ship_flyby_active), a

    ; 4. Stage 2 boot-init overlay (#EA00 -> #D000 LUT, #C000..#CFFF textures, #EE00 limb table LAST!):
    ld hl, ovl_sun_init2_zx0
    ld de, OVL_SUN_INIT2_BASE
    call dzx0
    call OVL_SUN_INIT2_RUN

    ; 5. Copy 95-B corona SMC loop & pre-render NT0 + NT1 Frame 0 behind blanked black screen:
    call sun_init_runtime

    ; 6. Ensure previous song fade-out (if still finishing) completes cleanly before dropping dark_reactor2!
    call demo_music_fade_wait

    ; 7. Install VBlank presenter, start techno_dark_reactor2_v3, & snap display ON simultaneously!
    ld hl, sun_vblank_present
    call demo_set_vblank_hook
    ld a, SONG_TEMPO_REACTOR
    ld hl, music_dark_reactor
    call play_music_adjusting_tempo
    call demo_display_on

    ; 8. Render ~8.0 s (240 fr @ 30 FPS) of roaring Blazing Sun, then sweep side-view ship L -> R!
    ld bc, SUN_SCENE_FRAMES
scene_sun_loop:
    push bc
        call sun_render_frame
        call demo_wait_vblank
    pop bc
    dec bc
    ld a, b
    or c
    jr nz, scene_sun_loop

    call ship_flyby_start
scene_sun_flyby_loop:
    call sun_render_frame
    call demo_wait_vblank
    ld a, (ship_flyby_active)
    or a
    jr nz, scene_sun_flyby_loop

    call demo_clear_hooks
    ret


;===============================================================================
; Scene 6: Full-Screen Locked 60 FPS Screen 1 Bayer Plasma (Fire of the Star!)
;===============================================================================
scene_plasma:
    call demo_clear_hooks

    ; On cold jump-ahead (DEMO_START_SCENE = SCENE_PLASMA), start techno_dark_reactor2_v3:
    ld a, (MUSIC_play)
    or a
    jr nz, scene_pl_music_ok
    ld a, SONG_TEMPO_REACTOR
    ld hl, music_dark_reactor
    call play_music_adjusting_tempo
scene_pl_music_ok:

    ; 1. Clear plasma RAM (#C000..plasma_ram_end = #DB0E), unpack ZX0 plasma overlay (#DC00), & init!
    ;    (plasma_init blanks cleanly to #1 Black Screen 1, precomputes fields (~0.7s) & blasts Frame 0!)
    ld bc, (plasma_ram_end - DEMO_EFFECT_RAM) - 1
    call demo_clear_effect_ram
    ld hl, ovl_plasma_zx0
    ld de, OVL_PLASMA_BASE
    call dzx0
    call OVL_PLASMA_INIT

    ; 2. Pre-unpack vscroll overlay (#E060) & shared 40-glyph font (#E600) while still blanked (~10 ms)!
    ;    (Reuses #E200..#EA8F freed after plasma_init -> ZERO frame drop when scroller ignites at 4.0 s!)
    ld hl, ovl_vscroll_zx0
    ld de, OVL_VSCROLL_BASE
    call dzx0
    ld hl, ovl_vscroll_font_zx0
    ld de, OVL_FONT_BASE
    call dzx0

    ; 3. Ignite locked 60.00 FPS left-edge vertical sprite scroller IMMEDIATELY as plasma starts!
    ;    2-phase cadence keeps BOTH NTSC & PAL 100% locked (zero frame drops!):
    ;      - Frame A (Heavy): vscroll + 2x-speed plasma update -> Even VB blasts SAT + NT (92% VB)!
    ;      - Frame B (Light): vscroll update + off-screen glyph upload -> Odd VB blasts SAT only (14.6% VB)!
    xor a
    ld (plasma_frame_ready), a
    call OVL_VS_INIT
    ld hl, scene_plasma_vs_vblank
    call demo_set_vblank_hook
    call demo_display_on

scene_plasma_vs_loop:
    ; Frame A (Heavy: 60 Hz scroller step + 2x-velocity plasma render; all slots ODD -> ZERO glyph wraps here!):
    call OVL_VS_UPDATE
    call OVL_PLASMA_ADVANCE
    call OVL_PLASMA_UPDATE
    call demo_wait_vblank
    call OVL_VS_IS_DONE
    or a
    jr nz, scene_pl_vs_done

    ; Frame B (Light: 60 Hz scroller step only; all slots EVEN -> 100% of 64 B glyph uploads happen here!):
    call OVL_VS_UPDATE
    call demo_wait_vblank
    call OVL_VS_IS_DONE
    or a
    jr z, scene_plasma_vs_loop

scene_pl_vs_done:
    call demo_clear_hooks
    ret

scene_plasma_vs_vblank:
    call OVL_VS_PRESENT             ; 128 B SAT FIRST inside VBlank (~2,100 T MSX1)
    jp OVL_PLASMA_PRES_RDY          ; Even VBlank only: 640 B fast VBlank NT + 128 B active-display-safe tail!


;===============================================================================
; Scene 7: 60 FPS Orbiting Solar Eclipse + 3-Ch Visualizer -> Live Fade-Out -> 2s Music Fade
;===============================================================================
scene_eclipse:
    call demo_clear_hooks

    ; On cold jump-ahead (DEMO_START_SCENE = SCENE_ECLIPSE), start techno_dark_reactor2_v3:
    ld a, (MUSIC_play)
    or a
    jr nz, scene_ec_music_ok
    ld a, SONG_TEMPO_REACTOR
    ld hl, music_dark_reactor
    call play_music_adjusting_tempo
scene_ec_music_ok:

    ; 1. Clear eclipse RAM (#C000..ec_ram_end), unpack Stage 1 init overlay (#C000) & build VRAM + 3D moon:
    ld bc, (ec_ram_end - DEMO_EFFECT_RAM) - 1
    call demo_clear_effect_ram
    ld hl, ovl_eclipse_init_zx0
    ld de, OVL_EC_INIT_BASE
    call dzx0
    call OVL_EC_INIT1

    ; 2. Unpack Stage 2 + 60 FPS runtime overlay (#E780) & build quad2px + render/blast Frame 0:
    ld hl, ovl_eclipse_run_zx0
    ld de, OVL_EC_RUN_BASE
    call dzx0
    call OVL_EC_INIT2

    ; 3. Install atomic VBlank presenter + 60 Hz 3-ch beat/volume latch & snap display ON!
    ld hl, OVL_EC_PRESENT
    call demo_set_vblank_hook
    ld hl, OVL_EC_LATCH
    call demo_set_tick_hook
    call demo_display_on

    ; 4. Run 8.0 s (480 frames @ locked 60.00 FPS) of live 3-channel audio-reactive eclipse:
    ld bc, EC_SCENE_FRAMES
    call scene_ec_run_frames

    ; 5. Smooth live rotating fade-out (dim 1 -> 5 over 1.50 s -> seamless pure #1 Pitch Black!):
    ld a, 1
scene_ec_fade_lp:
    push af
        call OVL_EC_SET_DIM
        ld bc, EC_FADE_STEP_FRAMES
        call scene_ec_run_frames
    pop af
    inc a
    cp EC_FADE_STEPS + 1
    jr nz, scene_ec_fade_lp

    ; 6. Screen is now pure #1 Black -> clear hooks & start ~2 s music fade-out!
    ;    (Returns immediately so Scene 8 overlaps parallax3_init with the fade for zero dead air!)
    call demo_clear_hooks
    ld a, MUSIC_FADE_VBLANKS_EC
    jp demo_music_fade_start

scene_ec_run_frames:
    push bc
        call OVL_EC_RENDER
        call demo_wait_vblank
    pop bc
    dec bc
    ld a, b
    or c
    jr nz, scene_ec_run_frames
    ret


;===============================================================================
; Scene 8: 80s Sideways-Scrolling Neon Grid (Parallax3) + song2_neon_horizon + Ship Cruise!
;===============================================================================
scene_parallax3:
    call demo_clear_hooks

    ; 1. Clear parallax3 RAM (#C000..p3_ram_end), unpack ovl-parallax3 (#D000) & prebuild 7 VRAM banks!
    ;    (Runs blanked on black while Scene 7's 2 s music fade finishes cleanly in background!)
    ld bc, (p3_ram_end - DEMO_EFFECT_RAM) - 1
    call demo_clear_effect_ram
    ld hl, ovl_parallax3_zx0
    ld de, OVL_P3_BASE
    call dzx0
    call OVL_P3_INIT

    ; Upload 16x16 side-view spaceship sprite patterns (128 B -> #1F20, pat 228..240 in skipped Bank 3!)
    ld hl, ship_side_pats
    ld de, SHIP_P3_SPG_VRAM
    ld bc, SHIP_SIDE_BYTES
    call vdp_copy_fast

    ; 2. Wait for Scene 7's music fade (if still finishing) -> drop song2_neon_horizon_v2 & snap ON (black)!
    call demo_music_fade_wait
    ld hl, OVL_P3_PRESENT
    call demo_set_vblank_hook
    ld a, SONG_TEMPO_HORIZON
    ld hl, music_neon_horizon
    call play_music_adjusting_tempo
    call demo_display_on

    ; 3. Smooth live scrolling fade-IN from pure #1 Black (fade_black_lut_3 -> 2 -> 1 -> fade_id_lut):
    ld ix, fade_black_lut_3
    ld de, FADE_LUT_STRIDE_POS
    call scene_p3_fade_live

    ; 4. Play 2.5 s (150 frames @ 60 FPS) of solo 80s neon grid:
    ld bc, P3_SOLO_FRAMES
    call scene_p3_run_frames

    ; 5. Side-view spaceship glides in from left, cruises center ~4 s, & boosts off right edge!
    call ship_p3_start
scene_p3_ship_lp:
    call OVL_P3_UPDATE
    ld de, (OVL_P3_SAT_PTR)
    call ship_p3_step
    push af
        call OVL_P3_UPLOAD
        call demo_wait_vblank
    pop af
    or a
    jr nz, scene_p3_ship_lp

    ; 6. Smooth live scrolling fade-OUT to pure #1 Black (fade_black_lut_1 -> 2 -> 3 -> 4):
    ld ix, fade_black_lut_1
    ld de, FADE_LUT_STRIDE_NEG
    call scene_p3_fade_live

    call demo_clear_hooks
    ret

; Run 4 live-scrolling perceptual fade steps (IX = first 16-B LUT, DE = +16 fade-in or -16 fade-out):
scene_p3_fade_live:
    ld b, FADE_STEP_COUNT
scene_p3_fl_lp:
    push bc
    push de
    push ix
        call OVL_P3_MAP_SPR_LUT     ; dim/brighten 12 foreground sparkles via LUT IX!
        ld hl, (OVL_P3_CT_PTR)
        ld de, P3_CLRTBL_VRAM
        ld a, FADE_COLOR_BLACK
        call fade_s1_apply_lut      ; update 32-B Screen 1 Color Table (#1F00) active-display-safe!
        ld bc, P3_FADE_STEP_FRAMES
        call scene_p3_run_frames
    pop ix
    pop de
    add ix, de
    pop bc
    djnz scene_p3_fl_lp
    ret

; Run BC frames of live 60 FPS Parallax3 scrolling:
scene_p3_run_frames:
    push bc
        call OVL_P3_UPDATE
        call OVL_P3_UPLOAD
        call demo_wait_vblank
    pop bc
    dec bc
    ld a, b
    or c
    jr nz, scene_p3_run_frames
    ret


;===============================================================================
; Scene 9: 30 FPS True 1x1-Pixel 3D Orbiting Megacity + Shimmering Sunset Ocean
;===============================================================================
scene_cityorbit2:
    call demo_clear_hooks

    ; If cold-jumped via DEMO_START_SCENE, start song2_neon_horizon_v2 cleanly:
    ld a, (MUSIC_play)
    or a
    jr nz, scene_co2_unpack
    ld a, SONG_TEMPO_HORIZON
    ld hl, music_neon_horizon
    call play_music_adjusting_tempo

scene_co2_unpack:
    ; 1. Clear cityorbit2 RAM (#C000..co2_ram_end), unpack ovl-cityorbit2 (#D300) & init Screen 2!
    ld bc, (co2_ram_end - DEMO_EFFECT_RAM) - 1
    call demo_clear_effect_ram
    ld hl, ovl_cityorbit2_zx0
    ld de, OVL_CO2_BASE
    call dzx0
    call OVL_CO2_INIT

    ; 2. Install atomic 71.7%-VBlank presenter hook & reveal Frame 0 cleanly:
    ld hl, OVL_CO2_PRESENT
    call demo_set_vblank_hook
    call demo_display_on

    ; 3. Orbit 1 full 360-deg revolution (256 frames @ locked 30.00 FPS NTSC):
    ld bc, CO2_SCENE_FRAMES
scene_co2_lp:
    push bc
        call OVL_CO2_RENDER
        call demo_wait_vblank
    pop bc
    dec bc
    ld a, b
    or c
    jr nz, scene_co2_lp

    ; 4. Cut cleanly to pure #1 Black & fade song2_neon_horizon_v2 (~1.9 s in parallel w/ Scene 11 init)!
    call demo_clear_hooks
    call demo_init_screen2_blanked
    ld a, MUSIC_FADE_VBLANKS_ROTO
    jp demo_music_fade_start


;===============================================================================
; Scene 7: Full-Screen 256x192 JIT Halftone BRAIN 1 Rotozoomer (runs under dark_reactor2!)
;===============================================================================
scene_rotozoom:
    call demo_clear_hooks

    ; If cold-jumped via DEMO_START_SCENE, start techno_dark_reactor2_v3 cleanly:
    ld a, (MUSIC_play)
    or a
    jr nz, scene_roto2_unpack
    ld a, SONG_TEMPO_REACTOR
    ld hl, music_dark_reactor
    call play_music_adjusting_tempo

scene_roto2_unpack:
    ; 1. Clear rotozoom2 RAM (#C000..roto2_ram_end), unpack ovl-rotozoom2 (#EB10) & build 4 banks!
    ld bc, (roto2_ram_end - DEMO_EFFECT_RAM) - 1
    call demo_clear_effect_ram
    ld hl, ovl_rotozoom2_zx0
    ld de, OVL_ROTO2_BASE
    call dzx0
    ld hl, roto2_tex_packed_bin
    call OVL_ROTO2_INIT

    ; Blank active Screen 1 Color Table 0 (#1F00, 32 B) to pure #11 Black for seamless fade-in:
    ld hl, P3_CLRTBL_VRAM
    ld bc, FADE_S1_CT_LEN
    ld a, FADE_BYTE_BLACK
    call vdp_fill_vram

    ; 2. Install atomic 768-B VBlank blaster & snap display ON (invisible pure black):
    ld hl, OVL_ROTO2_PRESENT
    call demo_set_vblank_hook
    call demo_display_on

    ; 3. Fast static perceptual fade-IN on centered, magnified BRAIN 1 (0.27 s) + exact 1.0 s hold!
    xor a                           ; A = 0: pal 0 (#1F00), do not freeze timer
    call OVL_ROTO2_ACTIVE_PAL       ; HL = roto2_pal_synthwave, DE = #1F00
    ld ix, fade_black_lut_3
    ld b, FADE_STEP_COUNT
scene_roto2_fi_lp:
    push bc
    push hl
    push de
    push ix
        ld a, FADE_COLOR_BLACK
        call fade_s1_apply_lut
        ld a, ROTO2_FADEIN_STEP_VB  ; fade_wait_frames takes count in A!
        call fade_wait_frames
    pop ix
    pop de
    pop hl
    pop bc
    push de
        ld de, FADE_LUT_STRIDE_POS
        add ix, de
    pop de
    djnz scene_roto2_fi_lp

    ld a, ROTO2_HOLD_VBLANKS        ; Hold crisp magnified centered BRAIN 1 for EXACTLY 1.00 s (60 VBs)!
    call fade_wait_frames

    ; 4. Smoothly launch into full-screen Dots halftone rotozooming (cycles all 4 palettes!):
    ld bc, ROTO2_SOLO_FRAMES
    call scene_roto2_run_frames

    ; 5. Smooth live rotating visual fade-OUT to pure #1 Black (maintains dark_reactor2 into Eclipse!):
    ld ix, fade_black_lut_1
    ld de, FADE_LUT_STRIDE_NEG
    ld b, ROTO2_FADEOUT_STEP_FR
    ld a, 1                         ; A = 1: freeze palette timer during fade-out!
    call scene_roto2_fade_live

    call demo_clear_hooks
    jp demo_init_screen2_blanked

; Run 4 live-rotating perceptual Screen 1 fade steps on active rotozoom2 palette:
;   Input: IX = first 16-B LUT, DE = LUT stride, B = frames/step, A = freeze flag
scene_roto2_fade_live:
    push bc
    push de
    push ix
        call OVL_ROTO2_ACTIVE_PAL   ; HL = 32-B source pal, DE = VRAM CT (#1F00/#1F40/#1F80/#1FC0)
    pop ix
    pop iy                          ; IY = LUT stride (+16/-16)
    pop bc                          ; B = frames/step
    ld c, b                         ; C = frames/step
    ld b, FADE_STEP_COUNT
scene_roto2_fl_lp:
    push bc
    push hl
    push de
    push ix
    push iy
        push bc
            ld a, FADE_COLOR_BLACK
            call fade_s1_apply_lut  ; updates 32-B active Color Table atomically on VBlank!
        pop bc
        ld b, 0
        call scene_roto2_run_frames ; runs C live rotozoom frames!
    pop iy
    pop ix
    pop de
    pop hl
    pop bc
    push de
        push iy
        pop de
        add ix, de
    pop de
    djnz scene_roto2_fl_lp
    ret

; Run BC frames of full-screen 256x192 halftone rotozooming:
scene_roto2_run_frames:
    push bc
        call OVL_ROTO2_UPDATE
        call demo_wait_vblank
    pop bc
    dec bc
    ld a, b
    or c
    jr nz, scene_roto2_run_frames
    ret


;===============================================================================
; Scene 11: 60 FPS MegaBrain Citadel + 4.0 s Hold -> Wipe -> Sine Copper Scroller
;           + inline5_dub_minimal_4ch_v3 (reuses shared 40-glyph font from Page 0!)
;===============================================================================
mb2_art_ptrs:
    dw mb_ct_comp
    dw mb_pg_comp
    dw mb_clouds_comp
    dw mb_mask_comp
    dw ovl_vscroll_font_zx0
    dw mb2_demo_credits

; Credits scrolltext (allowed chars in shared 40-glyph font: A-Z, 0-9, ! ? . - and space!):
mb2_demo_credits:
    db "     BRAIN 1 - A FIRST-GEN MSX DEMO BY BRAIN GAMES!   -   "
    db "CODE BY SANTI ONTANON AND GEMINI NEON   -   "
    db "ARTWORK BY NANO BANANA   -   "
    db "MUSIC BY GEMINI NEON   -   "
    db "ROM SIZE 48KB!  -  "
    db "THANKS FOR WATCHING!!     "
    db 0

scene_megabrain2:
    call demo_clear_hooks
    call demo_init_screen2_blanked

    ; 1. Stage 1 boot overlay (#E800): unpack art, clouds, masks, shared 40-glyph font, & spark sprites!
    ld bc, (mb2_ram_end - DEMO_EFFECT_RAM) - 1
    call demo_clear_effect_ram
    ld hl, ovl_megabrain2_init_zx0
    ld de, OVL_MB2_BASE
    call dzx0
    ld hl, mb2_art_ptrs
    call OVL_MB2_INIT

    ; 2. Stage 2 runtime overlay (#E800): unpack over Stage 1 & paint initial 13 sky rows blanked!
    ld hl, ovl_megabrain2_zx0
    ld de, OVL_MB2_BASE
    call dzx0
    call OVL_MB2_PAINT_CLOUDS

    ; 3. Wait for Scene 10's song2_neon_horizon_v2 fade-out -> drop inline5_dub_minimal_4ch_v3 & snap ON!
    call demo_music_fade_wait
    ld hl, OVL_MB2_PRESENT
    call demo_set_vblank_hook
    xor a
    ld (demo_psg_latch), a
    ld a, SONG_TEMPO_DUB
    ld hl, music_dub_minimal
    call play_music_adjusting_tempo
    call demo_display_on

    ; 3. Run 60.00 FPS: 4.0 s full-screen MegaBrain -> 0.8 s bottom pixel wipe -> sine scroller!
scene_mb2_lp:
    di
        ld a, (demo_psg_latch)
        ld b, a
        xor a
        ld (demo_psg_latch), a
    ei
    ld a, b
    call OVL_MB2_RENDER
    call demo_wait_vblank
    call OVL_MB2_IS_DONE
    or a
    jr z, scene_mb2_lp

    call demo_clear_hooks
    jp stop_music                   ; leave live Screen 2 MegaBrain visible for CRT TV-off collapse!


;===============================================================================
; Scene 12: Authentic 1980s CRT "Switching the TV Off" + PSG Power-Down SFX + 5s Pause
;===============================================================================
scene_tvoff:
    call demo_clear_hooks
    call stop_music

    ld hl, ovl_tvoff_zx0
    ld de, OVL_TVOFF_BASE
    call dzx0

    ; Pass exact VBlanks/second (60 NTSC or 50 PAL) for accurate 5.0 s pause:
    ld a, (isComputer50HzOr60Hz)
    or a
    ld a, 50
    jr z, scene_tvoff_go
    ld a, 60
scene_tvoff_go:
    call OVL_TVOFF_RUN
    jp demo_init_screen2_blanked


;===============================================================================
; Shared Demo Runtime Helpers (VDP, VBlank Hook, Overlay RAM)
;===============================================================================

; Initialize standard universal MSX1 Screen 2 blanked with #1 Black backdrop (R1=#A2, IRQ on):
demo_init_screen2_blanked:
    ld a, FADE_COLOR_BLACK
    jr demo_init_screen2_with_r7

; Initialize standard universal MSX1 Screen 2 blanked with #F White backdrop (0 glitch flash!):
demo_init_screen2_white:
    ld a, FADE_COLOR_WHITE

; Shared Screen 2 blanked setup (A = R7 backdrop color; never calls BIOS INIT32 so 0 flash glitch!):
demo_init_screen2_with_r7:
    ld b, 7                         ; Set R7 backdrop FIRST so blanking stays exact target color!
    call vdp_write_reg
    ld a, #a2                       ; R1: 16KB, BLANKED, IRQ on, 16x16 sprites
    ld (DEMO_RG1SAV), a
    ld b, 1
    call vdp_write_reg
    ld a, #02                       ; R0: Screen 2 (M3=1)
    ld b, 0
    call vdp_write_reg
    ld a, #06                       ; R2: Name Table = #1800
    ld b, 2
    call vdp_write_reg
    ld a, #ff                       ; R3: Color Table = #2000 (full 6 KB, universal Screen 2)
    ld b, 3
    call vdp_write_reg
    ld a, #03                       ; R4: Pattern Table = #0000 (full 6 KB, universal Screen 2)
    ld b, 4
    call vdp_write_reg
    ld a, #36                       ; R5: Sprite Attribute Table = #1B00
    ld b, 5
    call vdp_write_reg
    ld a, #07                       ; R6: Sprite Pattern Table = #3800
    ld b, 6
    jp vdp_write_reg

; Enable Screen 2 display (R1=#E2, 16x16 sprites, IRQ on):
demo_display_on:
    ld a, #e2
    ld (DEMO_RG1SAV), a
    ld b, 1
    jp vdp_write_reg

; Clear (BC + 1) bytes of effect overlay RAM starting at DEMO_EFFECT_RAM (#C000):
demo_clear_effect_ram:
    ld hl, DEMO_EFFECT_RAM
    jp clear_memory

; Auto-routed Page 0 (#0000..#3FFF) ZX0 decompressor via MSX BIOS CALSLT (100% documented Z80A!):
;   Input: HL = Page 0 compressed source (#0000..#3FFF), DE = RAM destination (#C000..#F17F)
decompress_from_page0:
    ld (page0_arg_src), hl
    ld (page0_arg_dst), de
    push ix
    push iy
        ld a, (ROM_slot)
        push af
        pop iy                      ; IYh = ROM_slot (100% documented Z80A; no ld iyh,a!)
        ld ix, decompress_from_page0_internal
        call CALSLT
    pop iy
    pop ix
    ei
    ret

; Install a per-scene VBlank callback (HL = address; runs BEFORE update_sound when demo_frame_ready=1):
demo_set_vblank_hook:
    di
        ld (demo_vblank_hook), hl
        xor a
        ld (demo_frame_ready), a
    ei
    ret

; Install a per-scene 60 Hz tick callback (HL = address; runs EVERY VBlank BEFORE update_sound!):
demo_set_tick_hook:
    di
        ld (demo_tick_hook), hl
    ei
    ret

; Reset BOTH VBlank swap hook and 60 Hz tick hook to safe no-ops:
demo_clear_hooks:
    ld hl, demo_vblank_noop
    di
        ld (demo_vblank_hook), hl
        ld (demo_tick_hook), hl
        xor a
        ld (demo_frame_ready), a
    ei
    ret

demo_vblank_noop:
    ret

; Indirect call helper (called from RAM ISR to invoke HL):
demo_call_hl:
    jp (hl)

; Signal VBlank presenter ready & wait for next VBlank interrupt:
demo_wait_vblank:
    ld a, 1
    ld (demo_frame_ready), a
demo_wait_vb_lp:
    halt
    ld a, (demo_frame_ready)
    or a
    jr nz, demo_wait_vb_lp
    ret

; Copy relocatable master ISR to persistent RAM & install TIMI hook:
demo_setup_isr:
    ld hl, demo_isr_rom_start
    ld de, demo_isr_ram
    ld bc, demo_isr_rom_end - demo_isr_rom_start
    ldir
    ld a, JP_OPCODE
    di
        ld (TIMI), a
        ld hl, demo_isr_ram
        ld (TIMI + 1), hl
    ei
    ret

; Relocatable Master VBlank ISR (runs in persistent RAM; NO internal jp instructions!):
demo_isr_rom_start:
    push af
    push bc
    push de
    push hl
    push ix
    push iy
        ld hl, interrupt_cycle
        inc (hl)

        ; Run scene's VBlank hook BEFORE update_sound when main loop has a frame ready:
        ld a, (demo_frame_ready)
        or a
        jr z, demo_isr_skip_hook
        xor a
        ld (demo_frame_ready), a
        ld hl, (demo_vblank_hook)
        call demo_call_hl
demo_isr_skip_hook:
        ; Run scene's 60 Hz tick hook (e.g. PSG SFX, 60 Hz sprite dust/scrollers) BEFORE update_sound:
        ld hl, (demo_tick_hook)
        call demo_call_hl

        call demo_music_fade_tick
        call update_sound
        ; Latch PSG channel retriggers for music-reactive effects:
        ld a, (MUSIC_ch_retriggered)
        ld hl, demo_psg_latch
        or (hl)
        ld (hl), a
    pop iy
    pop ix
    pop hl
    pop de
    pop bc
    pop af
    ei
    ret
demo_isr_rom_end:


;===============================================================================
; Reusable Zero-Spike Non-Blocking PSG Music Fade-Out
;===============================================================================

; Start smooth background PSG fade-out (input: A = VBlanks per attenuation step):
demo_music_fade_start:
    ld d, a
    ld a, (MUSIC_play)
    or a
    ret z                           ; Nothing playing -> leave fade inactive
    di
        ld a, d
        ld (demo_music_fade_step), a
        ld a, 1                     ; Begin attenuation step 1 on the very next VBlank
        ld (demo_music_fade_cnt), a
        xor a
        ld (demo_music_fade_atten), a
    ei
    ret

; Block cleanly until an active background music fade completes, then reset sound RAM:
demo_music_fade_wait:
    ld a, (demo_music_fade_step)
    or a
    ret z
demo_mfw_lp:
    halt
    ld a, (demo_music_fade_step)
    or a
    jr nz, demo_mfw_lp
    jp stop_music

; ISR pre-pass (runs BEFORE update_sound): steps attenuation counter; silences PSG & halts
; music cleanly at step 15 before update_sound runs (zero full-volume spike!).
demo_music_fade_tick:
    ld a, (demo_music_fade_step)
    or a
    ret z                           ; Fade inactive (fast path: 27 T)

    ld hl, demo_music_fade_cnt
    dec (hl)
    ret nz
    ld (hl), a                      ; Reload VBlank step countdown
    ld hl, demo_music_fade_atten
    inc (hl)
    ld a, (hl)
    cp MUSIC_FADE_MAX_ATTEN
    ret c

    ; Attenuation reached 15 -> silence PSG R8..R10 immediately & stop playback before update_sound:
    xor a
    ld (MUSIC_play), a
    ld (SFX_priority), a
    ld (demo_music_fade_step), a
    ld (demo_music_fade_atten), a
    ld (PSG_registers + PSG_REG_VOL_A), a
    ld (PSG_registers + PSG_REG_VOL_A + 1), a
    ld (PSG_registers + PSG_REG_VOL_A + 2), a
    ld b, a                         ; B = 0 (silence)
    ld c, PSG_DATA
    ld a, PSG_REG_VOL_A
    out (PSG_REGS), a
    out (c), b
    inc a
    out (PSG_REGS), a
    out (c), b
    inc a
    out (PSG_REGS), a
    out (c), b
    ret

; Replacement PSG flush invoked directly by flush_PSG_registers when fading is active:
; writes attenuated R8..R10 & adjusted R7 ONCE (never writes un-attenuated full volume to PSG!).
demo_flush_psg_faded:
    ; 1. Flush R0..R6 (tone periods & noise period) straight from PSG_registers[0..6]:
    ld hl, PSG_registers
    ld c, PSG_DATA
    xor a
    rept 7
        out (PSG_REGS), a
        outi
        inc a
    endm

    ; 2. Compute & write attenuated R8..R10 (HW-env #10 -> decaying square-wave fallback):
    ld a, (demo_music_fade_atten)
    ld d, a                         ; D = current attenuation (0..14)
    ld e, (hl)                      ; E = live R7 mixer byte (bits 6..7 preserved)
    inc hl                          ; HL = PSG_registers + 8
    ld b, #01                       ; B = channel tone-disable bit mask (ch0=#01, ch1=#02, ch2=#04)
    ld c, PSG_REG_VOL_A             ; C = PSG volume register (8, 9, 10)
demo_fpf_ch_lp:
    ld a, (hl)
    bit 4, a                        ; AY-3-8910 hardware-envelope mode (#10)?
    jr z, demo_fpf_sw_vol
    ld a, b
    cpl
    and e
    ld e, a                         ; Re-enable channel tone bit in R7 for square fallback
    ld a, MUSIC_FADE_HW_VOL
demo_fpf_sw_vol:
    sub d
    jr nc, demo_fpf_wvol
    xor a                           ; Clamp volume to 0
demo_fpf_wvol:
    push af
        ld a, c
        out (PSG_REGS), a
    pop af
    out (PSG_DATA), a
    inc hl
    inc c
    sla b                           ; #01 -> #02 -> #04 -> #08
    bit 3, b
    jr z, demo_fpf_ch_lp

    ; 3. Write final R7 mixer byte ONCE:
    ld a, PSG_REG_MIXER
    out (PSG_REGS), a
    ld a, e
    out (PSG_DATA), a

    ; 4. Flush R11, R12 (and R13 if dirty); HL is already PSG_registers + 11:
    ld c, PSG_DATA
    ld a, PSG_REG_ENV_LO
    out (PSG_REGS), a
    outi
    inc a
    out (PSG_REGS), a
    outi
IF MUSIC_USE_HW_ENV = 1
    ld a, (PSG_last_R13)
    cp (hl)
    ret z
    ld a, (hl)
    ld (PSG_last_R13), a
    ld a, PSG_REG_ENV_LO + 2
    out (PSG_REGS), a
    outi
ENDIF
    ret


;===============================================================================
; Shared Common Libraries & Effect Modules
;===============================================================================
    include "common/auxiliar.asm"
    include "common/vdp.asm"
    include "common/dzx0.asm"
    include "common/fade.asm"
    include "common/sound.asm"
    include "common/sound-internal.asm"
    include "data/sound-tables.asm"

    ; Resident Shared & Partial Effect Modules (Pages 1–2; ZX0 overlays & art live in Page 0!):
    include "effects/spaceship.asm"
    include "data/spaceship-data.asm"
    include "effects/tunnel8.asm"
    include "effects/sun-runtime.asm"

    ; Additional ZX0 Overlays overflowing Page 0 (auto-routed transparently by dzx0!):
ovl_morph_a_zx0:
    incbin "../build/ovl-morph-a.zx0"
ovl_tvoff_zx0:
    incbin "../build/ovl-tvoff.zx0"
ovl_parallax3_zx0:
    incbin "../build/ovl-parallax3.zx0"
ovl_cityorbit2_zx0:
    incbin "../build/ovl-cityorbit2.zx0"
ovl_tunnel8_dots_zx0:
    incbin "../build/ovl-tunnel8-dots.zx0"
roto2_tex_packed_bin:
    incbin "data/rotozoom_tex_256.bin"
ovl_megabrain2_init_zx0:
    incbin "../build/ovl-megabrain2-init.zx0"
ovl_megabrain2_zx0:
    incbin "../build/ovl-megabrain2.zx0"
MB_ART_ONLY: equ 1
    include "data/megabrain-data.asm"


;===============================================================================
; Locked Demo Songs (all 4 final songs included to track real ROM budget!)
;===============================================================================
demo_songs_start:
music_techno2_trance:
    incbin "data/techno2_trance_v2.bin"
music_dark_reactor:
    incbin "data/techno_dark_reactor2_v3.bin"
music_neon_horizon:
    incbin "data/song2_neon_horizon_v2.bin"
music_dub_minimal:
    incbin "data/inline5_dub_minimal_4ch_v3.bin"
demo_songs_end:

demo_rom_used_end:

    ds #c000 - $                    ; Pad Pages 1–2 cleanly -> exact 48 KB flat MSX1 ROM (#0000..#BFFF)


;===============================================================================
; RAM Map: Effect Overlays (#C000..#F17F) + Persistent Global RAM (#F180..#F2FF)
;===============================================================================

; --- Overlay 0: Traced Letters ("BRAIN GAMES PRESENTS") ---
    org DEMO_EFFECT_RAM
    include "effects/tracedletters-ram.asm"
tl_ram_end:

; --- Overlay 1: Brain 3D (Fly-IN & Fly-OUT shared 3D polygon engine!) ---
    org DEMO_EFFECT_RAM
    include "effects/brain3d3-ram.asm"
b3p_ram_end:

; --- Overlay 2: BRAIN 1 Living Red/Blue Volumetric Steam ---
    org DEMO_EFFECT_RAM
    include "effects/brain1-steam-ram.asm"
b1s_ram_end:

; --- Overlay 3: Path A Morph ("A" -> Triangle Outline -> 32 Dots) ---
    org DEMO_EFFECT_RAM
    include "effects/morph_a-ram.asm"
ma_ram_end:

; --- Overlay 4: Tunnel8 (32-Dot Portal-Occluded Triangle -> Square -> Star -> Circle!) ---
    org DEMO_EFFECT_RAM
    include "effects/tunnel8-ram.asm"
t8_ram_end:

; --- Overlay 5: 3D Rotating Blazing Sun + 360-deg Corona + 30-Star 3D Parallax ---
    org DEMO_EFFECT_RAM
    include "effects/sun-ram.asm"
sun_ram_end:

; --- Overlay 6: Full-Screen 60 FPS Screen 1 Bayer Plasma ---
    org DEMO_EFFECT_RAM
    include "effects/plasma-ram.asm"
plasma_ram_end:

; --- Overlay 7: 60 FPS Orbiting Solar Eclipse + 3-Ch Music Visualizer ---
    org DEMO_EFFECT_RAM
    include "effects/eclipse-ram.asm"
ec_ram_end:

; --- Overlay 8: Sideways-Scrolling 80s Neon Grid (Parallax3) ---
    org DEMO_EFFECT_RAM
    include "effects/parallax3-ram.asm"
p3_ram_end:

; --- Overlay 9: 30 FPS True 1x1-Pixel 3D Orbiting Megacity (CityOrbit2) ---
    org DEMO_EFFECT_RAM
    include "effects/cityorbit2-ram.asm"
co2_ram_end:

; --- Overlay 10: Full-Screen 256x192 JIT Halftone Rotozoomer (Rotozoom2) ---
    org DEMO_EFFECT_RAM
    include "effects/rotozoom2-ram.asm"
roto2_ram_end:

; --- Overlay 11: 60 FPS MegaBrain Citadel + Wipe + Sine Copper Scroller ---
    org DEMO_EFFECT_RAM
    include "effects/megabrain2-ram.asm"
mb2_ram_end:

; --- Persistent Global Demo & Sound RAM (never cleared between scenes!) ---
    org DEMO_GLOBAL_RAM
    include "common/sound-ram.asm"

demo_isr_ram:           ds virtual (demo_isr_rom_end - demo_isr_rom_start)
demo_vblank_hook:       ds virtual 2
demo_tick_hook:         ds virtual 2
dzx0t_last_offset_tmp:  ds virtual 2
demo_frame_ready:       ds virtual 1
demo_psg_latch:         ds virtual 1
interrupt_cycle:        ds virtual 1
isComputer50HzOr60Hz:   ds virtual 1
ROM_slot:               ds virtual 1
RAM_slot:               ds virtual 1
page0_arg_src:          ds virtual 2
page0_arg_dst:          ds virtual 2
keyboard_state:         ds virtual 1
keyboard_clicks:        ds virtual 1
keyboard_state_prev:    ds virtual 1
current_song_ptr:       ds virtual 2
demo_music_fade_step:   ds virtual 1
demo_music_fade_cnt:    ds virtual 1
demo_music_fade_atten:  ds virtual 1
ship_sat_buf:           ds virtual 13
ship_x:                 ds virtual 1
ship_y:                 ds virtual 1
ship_pose:              ds virtual 1
ship_tick:              ds virtual 1
ship_exit_frame:        ds virtual 1
ship_exit_active:       ds virtual 1
ship_flyby_active:      ds virtual 1
ship_flyby_x:           ds virtual 2
end_of_global_ram:
