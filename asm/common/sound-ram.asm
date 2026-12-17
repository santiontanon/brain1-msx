; sound variables:
MUSIC_tempo:                        ds virtual 1
IF MUSIC_60HZ_FRAME_SKIP = 0
MUSIC_original_tempo:               ds virtual 1  ; tempo that was requested before adjusting it for 50/60Hz.
ENDIF
beginning_of_sound_variables_except_tempo:
MUSIC_play:                         ds virtual 1
MUSIC_tempo_counter:                ds virtual 1
MUSIC_ch_state:                     ds virtual 3 * MUSIC_CH_STRUCT_SIZE
MUSIC_start_pointer:                ds virtual 2  ; ptr to the beginning of the song
SFX_pointer:                        ds virtual 2
MUSIC_pointer:                      ds virtual 2
IF MUSIC_USE_REPEAT = 1
MUSIC_repeat_stack_ptr:             ds virtual 2
MUSIC_repeat_stack:                 ds virtual 4*3
ENDIF
SFX_priority:                       ds virtual 1  ; the SFX from the game have more priority than those triggered by music
MUSIC_time_step_required:           ds virtual 1
MUSIC_ch_retriggered:               ds virtual 1  ; 3-bit mask of channels retriggered on current row tick
IF MUSIC_USE_TRANSPOSE = 1
MUSIC_transpose:                    ds virtual 1
ENDIF
IF MUSIC_USE_EVENT = 1
MUSIC_event:                        ds virtual 1  ; sync event byte written by event(N) in song
ENDIF
IF MUSIC_USE_INLINE_DRUMS = 1
IF MUSIC_INLINE_DRUMS_ANY_CH = 0
INLINE_DRUM_PTR:                    ds virtual 2  ; Layout A (ch 3 only): active inline drum ptr (0 = idle)
INLINE_SAVED_PER:                   ds virtual 2  ; ch 3 saved tone period
INLINE_SAVED_VOL:                   ds virtual 1  ; ch 3 saved volume
ENDIF
ENDIF
; 16-byte aligned so PSG_registers + offset (0..13) never carries out of L:
    ds virtual (((($-1)/#0010)+1)*#0010-$)
PSG_registers:                      ds virtual 14 ; 14-byte PSG shadow buffer (R0..R13)
IF MUSIC_USE_HW_ENV = 1
PSG_last_R13:                       ds virtual 1  ; cached R13 value (#FF = dirty)
ENDIF
IF MUSIC_60HZ_FRAME_SKIP = 1
MUSIC_60hz_counter:                 ds virtual 1  ; 0..5 counter for 1-in-6 skip on 60Hz NTSC MSX
ENDIF
end_of_sound_variables: