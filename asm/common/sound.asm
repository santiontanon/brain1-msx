;-----------------------------------------------
; sound.asm will go to page 0 (so that it can be called from anywhere)
; sound-internal.asm will go to the music page (to save space in page 0)


;-----------------------------------------------
; input:
; - hl: ptr to song
; - a: MUSIC_tempo. This is assumed to be the tempo for 50Hz machines. If we are in a 60Hz machine,
;      this method will try to adjust it.
play_music_adjusting_tempo:
IF MUSIC_60HZ_FRAME_SKIP = 0
    ld (MUSIC_original_tempo), a
    ld e, a
    ld a, (isComputer50HzOr60Hz)
    or a
    jr z, play_music_adjusting_tempo_continue
    ld a, e
    cp 16
    jr z, play_music_adjusting_tempo_16
    cp 14
    jr z, play_music_adjusting_tempo_14
    cp 12
    jr z, play_music_adjusting_tempo_12
    cp 10
    jr z, play_music_adjusting_tempo_10
    cp 8
    jr z, play_music_adjusting_tempo_8
    cp 7
    jr z, play_music_adjusting_tempo_7
    cp 6
    jr z, play_music_adjusting_tempo_6
    cp 5
    jr z, play_music_adjusting_tempo_5
    cp 4
    jr z, play_music_adjusting_tempo_4
    jr play_music_adjusting_tempo_continue
play_music_adjusting_tempo_16:
    ld e, 19
    jr play_music_adjusting_tempo_continue
play_music_adjusting_tempo_14:
    ld e, 17
    jr play_music_adjusting_tempo_continue
play_music_adjusting_tempo_12:
    ld e, 14
    jr play_music_adjusting_tempo_continue
play_music_adjusting_tempo_10:
    ld e, 12
    jr play_music_adjusting_tempo_continue
play_music_adjusting_tempo_8:
    ld e, 10
    jr play_music_adjusting_tempo_continue
play_music_adjusting_tempo_7:
    ld e, 8
    jr play_music_adjusting_tempo_continue
play_music_adjusting_tempo_6:
    ld e, 7
    jr play_music_adjusting_tempo_continue
play_music_adjusting_tempo_5:
    ld e, 6
    jr play_music_adjusting_tempo_continue
play_music_adjusting_tempo_4:
    ld e, 5
play_music_adjusting_tempo_continue:
    ld a, e
ENDIF
    ld (MUSIC_tempo), a
    push hl
        call stop_music
    pop hl
    ld a, 1
    di
        ld (MUSIC_play), a
        ld (MUSIC_pointer), hl
        ld (MUSIC_start_pointer), hl
IF MUSIC_USE_REPEAT = 1
        ld hl, MUSIC_repeat_stack
        ld (MUSIC_repeat_stack_ptr), hl
ENDIF
    ei
    ret


;-----------------------------------------------
stop_music:
    ld hl, beginning_of_sound_variables_except_tempo
    ld bc, (end_of_sound_variables - beginning_of_sound_variables_except_tempo) - 1
    di
    call clear_memory
    ld a, PSG_MIXER_TONE_ONLY_ALL
    ld (PSG_registers + 7), a
IF MUSIC_USE_HW_ENV = 1
    ld a, #ff
    ld (PSG_last_R13), a
    ld (PSG_registers + 13), a
ENDIF
    call clear_PSG_volume
    ei
    ret


IFNDEF DEMO_INTEGRATED
;-----------------------------------------------
ResumeMusic:
    ld a, (MUSIC_start_pointer + 1)
    or a
    ret z  ; there was no music playing anyway
    ld a, 1
    ld (MUSIC_play), a
    ret


;-----------------------------------------------
PauseMusic:
    xor a
    ld (MUSIC_play), a
    ; jp clear_PSG_volume
ENDIF


;-----------------------------------------------
; silences all 3 channels of the PSG (both shadow registers and hardware)
clear_PSG_volume:
    di
    xor a
    ld (PSG_registers + 8), a
    ld (PSG_registers + 9), a
    ld (PSG_registers + 10), a
    ld e, a
    ld a, 8
    fast_WRTPSG_macro
    ld a, 9
    fast_WRTPSG_macro
    ld a, 10
    fast_WRTPSG_macro
    ei
    ret


IFNDEF DEMO_INTEGRATED
;-----------------------------------------------
; Starts playing an SFX
; arguments:
; - a: SFX priority
; - hl: pointer to the SFX to play
play_SFX_with_high_priority:
    ld a, SFX_PRIORITY_HIGH
play_SFX_with_priority:
    push hl
        ld hl, SFX_priority
        cp (hl)
    pop hl
    ret m
    di
        ld (SFX_pointer), hl
        ld (SFX_priority), a
        xor a
        ; silence music ch 3 while SFX owns it (preserving ch 3's instrument)
        ld (MUSIC_ch_state + 2 * MUSIC_CH_STRUCT_SIZE + CH_ACTIVE), a
    ei
    ret
ENDIF


;-----------------------------------------------
; Music player update routine (called 50 or 60 times / sec from custom_interrupt,
; which already pushed af, bc, de and hl)
update_music_skip:
    dec a
    ld (MUSIC_tempo_counter), a
    call update_sound_handle_instruments
    jr update_sound_run_sfx_and_flush

update_sound_no_music:
    ld a, (SFX_priority)
    or a
    ret z
    xor a
    ld (MUSIC_time_step_required), a
    ld hl, (SFX_pointer)
    call update_sound_internal
    ld (SFX_pointer), hl
    jp flush_PSG_registers


update_sound:
IF MUSIC_60HZ_FRAME_SKIP = 1
    ld a, (isComputer50HzOr60Hz)
    or a
    jr z, update_sound_no_60hz_skip
    ld a, (MUSIC_60hz_counter)
    inc a
    cp 6
    jr nz, update_sound_save_60hz_cnt
    xor a
    ld (MUSIC_60hz_counter), a
    ret
update_sound_save_60hz_cnt:
    ld (MUSIC_60hz_counter), a
update_sound_no_60hz_skip:
ENDIF
    ld a, (MUSIC_play)
    or a
    jr z, update_sound_no_music
IF MUSIC_USE_INLINE_DRUMS = 1
    call restore_inline_drums
ENDIF
    ld a, (MUSIC_tempo_counter)
    or a
    jr nz, update_music_skip
    ld (MUSIC_time_step_required), a  ; a == 0 here
    ld (MUSIC_ch_retriggered), a
    ld hl, (MUSIC_pointer)
    call update_sound_internal
    ld (MUSIC_pointer), hl
    ld a, (MUSIC_tempo)
    ld (MUSIC_tempo_counter), a
    ld a, (MUSIC_play)
    or a
    jr z, update_sound_run_sfx_and_flush
    ld a, (MUSIC_ch_retriggered)
    cp #07
    call nz, update_sound_handle_instruments_row
update_sound_run_sfx_and_flush:
IF MUSIC_USE_INLINE_DRUMS = 1
    call update_inline_drums
ENDIF
    ld a, (SFX_priority)
    or a
    jp z, flush_PSG_registers
    xor a
    ld (MUSIC_time_step_required), a
    ld hl, (SFX_pointer)
    call update_sound_internal
    ld (SFX_pointer), hl
    jp flush_PSG_registers
