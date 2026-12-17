;-----------------------------------------------
; Auto-generated feature flags, instrument IDs, and SFX IDs:
IFNDEF SOUND_CONFIG_INCLUDED
    include "../data/sound-config.asm"
ENDIF

;-----------------------------------------------
; Unified envelope stream terminators & encoding constants:
ENV_CMD_HOLD:               equ #ff  ; hold previous value forever
ENV_CMD_LOOP:               equ #fe  ; followed by 1-byte backward offset (1..255)
PITCH_OFFSET_BIAS:          equ #80  ; signed offset stored as (offset + 128) in 0..253
MIXER_BYTE_TONE:            equ #20  ; default mixer byte: tone ON, noise OFF, hw_env OFF
ENV_SHAPE_NONE:             equ #ff  ; instrument does not use AY-3-8910 hardware envelope
PSG_VOL_HW_ENV_BIT:         equ #10  ; R8..R10 bit 4: select hardware envelope volume mode
; Per-channel active-feature bitmask (stored in CH_ACTIVE; 0 = inactive):
CH_FLAG_ACTIVE:             equ #01  ; bit 0: channel active (cleared to 0 in C to track period_dirty)
CH_FLAG_PERIOD_DIRTY_BIT:   equ 0
CH_FLAG_PERIOD_DIRTY:       equ #01
CH_FLAG_PORTA_BIT:          equ 1
CH_FLAG_ARP_BIT:            equ 2
CH_FLAG_PITCH_BIT:          equ 3
CH_FLAG_GLIDE_BIT:          equ 4
CH_FLAG_GLIDE:              equ #10
CH_FLAG_MIXER_BIT:          equ 5
CH_FLAG_HW_ENV_BIT:         equ 6
CH_FLAG_VOL_SPEED_BIT:      equ 7
_MUSIC_USE_ENV_LOOP:        equ MUSIC_USE_ARPEGGIOS | MUSIC_USE_PITCH_ENV | MUSIC_USE_VOL_LOOP | MUSIC_USE_MIXER_ENV | MUSIC_USE_HW_ENV_OFFSET
_MUSIC_USE_BASE_PERIOD:     equ MUSIC_USE_PITCH_ENV | MUSIC_USE_GLIDE | MUSIC_USE_PORTAMENTO
_MUSIC_USE_PITCH_CACHE:     equ MUSIC_USE_PITCH_ENV & (MUSIC_USE_ARPEGGIOS | MUSIC_USE_GLIDE | MUSIC_USE_PORTAMENTO)
_MUSIC_USE_PERIOD_DIRTY:    equ (MUSIC_USE_ARPEGGIOS & _MUSIC_USE_BASE_PERIOD) | MUSIC_USE_GLIDE | MUSIC_USE_PORTAMENTO
_MUSIC_USE_DIV16:           equ MUSIC_USE_GLIDE | MUSIC_USE_PORTAMENTO | MUSIC_USE_HW_ENV
_MUSIC_USE_ADD_SIGNED:      equ MUSIC_USE_PITCH_ENV | MUSIC_USE_HW_ENV_OFFSET
_MUSIC_USE_CH_MIXER_TABLES: equ MUSIC_USE_MIXER_ENV | (MUSIC_USE_INLINE_DRUMS & MUSIC_INLINE_DRUMS_ANY_CH)
_MUSIC_USE_MIXER_CUR:       equ MUSIC_USE_MIXER_ENV & (MUSIC_USE_HW_ENV | MUSIC_USE_INLINE_DRUMS)

;-----------------------------------------------
; PSG mixer defaults (MSX requires bit 7 = 1, bit 6 = 0 for joystick I/O ports):
PSG_MIXER_IO_MASK:          equ #80
PSG_MIXER_TONE_ONLY_ALL:    equ #b8  ; 10_111_000 (all 3 channels tone on, noise off)

;-----------------------------------------------
; Instrument descriptor layout & stride (fields gated by feature flags):
INSTR_DESC_VOL_PTR:         equ 0  ; 2 bytes: pointer to volume envelope stream
IF MUSIC_USE_VOL_SPEED = 1
INSTR_DESC_VOL_SPEED:       equ 2  ; 1 byte: tick divider (0 = every tick)
_INSTR_OFF_0:               equ 3
ELSE
_INSTR_OFF_0:               equ 2
ENDIF
IF MUSIC_USE_ARPEGGIOS = 1
INSTR_DESC_ARP_PTR:         equ _INSTR_OFF_0  ; 2 bytes: pointer to arpeggio stream (0 = none)
IF MUSIC_USE_ARP_SPEED = 1
INSTR_DESC_ARP_SPEED:       equ _INSTR_OFF_0 + 2  ; 1 byte: tick divider (0 = every tick)
_INSTR_OFF_1:               equ _INSTR_OFF_0 + 3
ELSE
_INSTR_OFF_1:               equ _INSTR_OFF_0 + 2
ENDIF
ELSE
_INSTR_OFF_1:               equ _INSTR_OFF_0
ENDIF
IF MUSIC_USE_PITCH_ENV = 1
INSTR_DESC_PITCH_PTR:       equ _INSTR_OFF_1  ; 2 bytes: pointer to biased pitch-offset stream (0 = none)
_INSTR_OFF_2:               equ _INSTR_OFF_1 + 2
ELSE
_INSTR_OFF_2:               equ _INSTR_OFF_1
ENDIF
IF MUSIC_USE_GLIDE = 1
INSTR_DESC_GLIDE_DIV:       equ _INSTR_OFF_2  ; 1 byte: exponential glide divisor (0/1 = off, 2..128)
_INSTR_OFF_3:               equ _INSTR_OFF_2 + 1
ELSE
_INSTR_OFF_3:               equ _INSTR_OFF_2
ENDIF
IF MUSIC_USE_PORTAMENTO = 1
INSTR_DESC_PORTA_TICKS:     equ _INSTR_OFF_3  ; 1 byte: default portamento ticks (0 = off, 1..127)
_INSTR_OFF_4:               equ _INSTR_OFF_3 + 1
ELSE
_INSTR_OFF_4:               equ _INSTR_OFF_3
ENDIF
IF MUSIC_USE_MIXER_ENV = 1
INSTR_DESC_MIXER_PTR:       equ _INSTR_OFF_4  ; 2 bytes: pointer to encoded mixer stream (0 = tone only)
_INSTR_OFF_5:               equ _INSTR_OFF_4 + 2
ELSE
_INSTR_OFF_5:               equ _INSTR_OFF_4
ENDIF
IF MUSIC_USE_HW_ENV = 1
INSTR_DESC_HW_ENV_SHAPE:    equ _INSTR_OFF_5  ; 1 byte: R13 shape (#08/#0a/#0c/#0e, or #ff = none)
INSTR_DESC_HW_ENV_DIV:      equ _INSTR_OFF_5 + 1  ; 1 byte: period divisor (1..128)
IF MUSIC_USE_HW_ENV_OFFSET = 1
INSTR_DESC_HW_ENV_OFF_PTR:  equ _INSTR_OFF_5 + 2  ; 2 bytes: biased signed envPeriodOffset stream ptr (0 = none)
_INSTR_OFF_6:               equ _INSTR_OFF_5 + 4
ELSE
_INSTR_OFF_6:               equ _INSTR_OFF_5 + 2
ENDIF
ELSE
_INSTR_OFF_6:               equ _INSTR_OFF_5
ENDIF
INSTR_DESC_SIZE:            equ _INSTR_OFF_6

;-----------------------------------------------
; Per-channel RAM struct layout (indexed via IX):
; First INSTR_DESC_SIZE bytes mirror instrument_descriptor_table verbatim for fast ldir on note-on:
CH_ENV_PTR_L:               equ INSTR_DESC_VOL_PTR  ; 2 bytes: volume envelope stream ptr
CH_ENV_PTR_H:               equ INSTR_DESC_VOL_PTR + 1
IF MUSIC_USE_VOL_SPEED = 1
CH_VOL_SPEED:               equ INSTR_DESC_VOL_SPEED  ; 1 byte: reload value (0 = every tick)
ENDIF
IF MUSIC_USE_ARPEGGIOS = 1
CH_ARP_PTR_L:               equ INSTR_DESC_ARP_PTR  ; 2 bytes: arpeggio stream ptr (0 = none)
CH_ARP_PTR_H:               equ INSTR_DESC_ARP_PTR + 1
IF MUSIC_USE_ARP_SPEED = 1
CH_ARP_SPEED:               equ INSTR_DESC_ARP_SPEED  ; 1 byte: reload value (0 = every tick)
ENDIF
ENDIF
IF MUSIC_USE_PITCH_ENV = 1
CH_PITCH_PTR_L:             equ INSTR_DESC_PITCH_PTR  ; 2 bytes: pitch-offset stream ptr (0 = none)
CH_PITCH_PTR_H:             equ INSTR_DESC_PITCH_PTR + 1
ENDIF
IF MUSIC_USE_GLIDE = 1
CH_GLIDE_DIV:               equ INSTR_DESC_GLIDE_DIV  ; 1 byte: exponential glide divisor (0/1 = off, 2..128)
ENDIF
IF MUSIC_USE_PORTAMENTO = 1
CH_PORTA_TICKS:             equ INSTR_DESC_PORTA_TICKS  ; 1 byte: instrument default portamento ticks (0..127)
ENDIF
IF MUSIC_USE_MIXER_ENV = 1
CH_MIXER_PTR_L:             equ INSTR_DESC_MIXER_PTR  ; 2 bytes: mixer stream ptr (0 = tone only)
CH_MIXER_PTR_H:             equ INSTR_DESC_MIXER_PTR + 1
ENDIF
IF MUSIC_USE_HW_ENV = 1
CH_HW_ENV_SHAPE:            equ INSTR_DESC_HW_ENV_SHAPE  ; 1 byte: R13 shape (#ff = none)
CH_HW_ENV_DIV:              equ INSTR_DESC_HW_ENV_DIV  ; 1 byte: period divisor (1..128)
IF MUSIC_USE_HW_ENV_OFFSET = 1
CH_HW_ENV_OFF_PTR_L:        equ INSTR_DESC_HW_ENV_OFF_PTR  ; 2 bytes: biased envPeriodOffset stream ptr (0 = none)
CH_HW_ENV_OFF_PTR_H:        equ INSTR_DESC_HW_ENV_OFF_PTR + 1
ENDIF
ENDIF

; Runtime-only per-channel fields (starting at INSTR_DESC_SIZE):
CH_INSTRUMENT:              equ INSTR_DESC_SIZE  ; 1 byte: index into instrument_descriptor_table
CH_ACTIVE:                  equ INSTR_DESC_SIZE + 1  ; 1 byte: 0 = silent/overridden, 1 = active note
_CH_OFF_0:                  equ INSTR_DESC_SIZE + 2
IF MUSIC_USE_VOL_SPEED = 1
CH_VOL_CNT:                 equ _CH_OFF_0  ; 1 byte: ticks remaining before next step
_CH_OFF_0B:                 equ _CH_OFF_0 + 1
ELSE
_CH_OFF_0B:                 equ _CH_OFF_0
ENDIF
IF MUSIC_USE_SET_VOLUME = 1
CH_VOLUME:                  equ _CH_OFF_0B  ; 1 byte: attenuation (0 = max, 15 = silent)
_CH_OFF_1:                  equ _CH_OFF_0B + 1
ELSE
_CH_OFF_1:                  equ _CH_OFF_0B
ENDIF
IF MUSIC_USE_ARPEGGIOS = 1
CH_BASE_NOTE:               equ _CH_OFF_1  ; 1 byte: note_period_table byte offset
IF MUSIC_USE_ARP_SPEED = 1
CH_ARP_CNT:                 equ _CH_OFF_1 + 1  ; 1 byte: ticks remaining before next step
_CH_OFF_2:                  equ _CH_OFF_1 + 2
ELSE
_CH_OFF_2:                  equ _CH_OFF_1 + 1
ENDIF
ELSE
_CH_OFF_2:                  equ _CH_OFF_1
ENDIF
IF _MUSIC_USE_BASE_PERIOD = 1
CH_BASE_PERIOD_L:           equ _CH_OFF_2  ; 2 bytes: un-offset 12-bit tone period
CH_BASE_PERIOD_H:           equ _CH_OFF_2 + 1
_CH_OFF_3:                  equ _CH_OFF_2 + 2
ELSE
_CH_OFF_3:                  equ _CH_OFF_2
ENDIF
IF _MUSIC_USE_PITCH_CACHE = 1
CH_PITCH_OFF:               equ _CH_OFF_3  ; 1 byte: cached signed pitch offset (for arp/glide+pitch combo)
_CH_OFF_4:                  equ _CH_OFF_3 + 1
ELSE
_CH_OFF_4:                  equ _CH_OFF_3
ENDIF
IF MUSIC_USE_GLIDE = 1
CH_LAST_PERIOD_L:           equ _CH_OFF_4  ; 2 bytes: last output 12-bit period (0 = none yet)
CH_LAST_PERIOD_H:           equ _CH_OFF_4 + 1
_CH_OFF_5:                  equ _CH_OFF_4 + 2
ELSE
_CH_OFF_5:                  equ _CH_OFF_4
ENDIF
IF MUSIC_USE_PORTAMENTO = 1
CH_PENDING_SLIDE:           equ _CH_OFF_5  ; 1 byte: pending slide(N) | (#80 if same-instrument legato)
CH_SLIDE_REM:               equ _CH_OFF_5 + 1  ; 1 byte: ticks remaining in active slide (0 = idle)
CH_SLIDE_TGT:               equ _CH_OFF_5 + 2  ; 1 byte: target note index (0..127)
CH_SLIDE_POS_L:             equ _CH_OFF_5 + 3  ; 2 bytes: 8.8 fixed-point current note index
CH_SLIDE_POS_H:             equ _CH_OFF_5 + 4
CH_SLIDE_STEP_L:            equ _CH_OFF_5 + 5  ; 2 bytes: signed 8.8 step per tick
CH_SLIDE_STEP_H:            equ _CH_OFF_5 + 6
_CH_OFF_6:                  equ _CH_OFF_5 + 7
ELSE
_CH_OFF_6:                  equ _CH_OFF_5
ENDIF
IF MUSIC_USE_INLINE_DRUMS = 1
IF MUSIC_INLINE_DRUMS_ANY_CH = 1
CH_INLINE_PTR_L:            equ _CH_OFF_6  ; 2 bytes: inline drum stream ptr (0 = idle)
CH_INLINE_PTR_H:            equ _CH_OFF_6 + 1
CH_SAVED_PER_L:             equ _CH_OFF_6 + 2  ; 2 bytes: saved channel tone period
CH_SAVED_PER_H:             equ _CH_OFF_6 + 3
CH_SAVED_VOL:               equ _CH_OFF_6 + 4  ; 1 byte: saved channel volume
_CH_OFF_7:                  equ _CH_OFF_6 + 5
ELSE
_CH_OFF_7:                  equ _CH_OFF_6
ENDIF
ELSE
_CH_OFF_7:                  equ _CH_OFF_6
ENDIF
IF _MUSIC_USE_MIXER_CUR = 1
CH_MIXER_CUR:               equ _CH_OFF_7  ; 1 byte: latest encoded mixer byte
_CH_OFF_8:                  equ _CH_OFF_7 + 1
ELSE
_CH_OFF_8:                  equ _CH_OFF_7
ENDIF
IF MUSIC_USE_HW_ENV = 1
CH_LAST_VOL:                equ _CH_OFF_8  ; 1 byte: cached normal volume
IF MUSIC_USE_HW_ENV_OFFSET = 1
CH_HW_ENV_OFF_CUR:          equ _CH_OFF_8 + 1  ; 1 byte: cached signed envPeriodOffset
_CH_OFF_9:                  equ _CH_OFF_8 + 2
ELSE
_CH_OFF_9:                  equ _CH_OFF_8 + 1
ENDIF
ELSE
_CH_OFF_9:                  equ _CH_OFF_8
ENDIF
MUSIC_CH_STRUCT_SIZE:       equ _CH_OFF_9

;-----------------------------------------------
; SFX priority levels:
SFX_PRIORITY_MUSIC:         equ 1  ; lowest priority (music drums)
SFX_PRIORITY_LOW:           equ 2
SFX_PRIORITY_HIGH:          equ 3

;-----------------------------------------------
; Bytecode command flags & auto-packed sequential opcodes:
MUSIC_CMD_FLAG:             equ #80
MUSIC_CMD_TIME_STEP_FLAG:   equ #40

MUSIC_CMD_SKIP:                 equ #00 + MUSIC_CMD_FLAG
MUSIC_CMD_SET_INSTRUMENT:       equ #01 + MUSIC_CMD_FLAG
MUSIC_CMD_PLAY_INSTRUMENT_CH1:  equ #02 + MUSIC_CMD_FLAG
MUSIC_CMD_PLAY_INSTRUMENT_CH2:  equ #03 + MUSIC_CMD_FLAG
MUSIC_CMD_PLAY_INSTRUMENT_CH3:  equ #04 + MUSIC_CMD_FLAG
MUSIC_CMD_GOTO:                 equ #05 + MUSIC_CMD_FLAG
SFX_CMD_END:                    equ #06 + MUSIC_CMD_FLAG
MUSIC_CMD_END:                  equ #07 + MUSIC_CMD_FLAG

_NEXT_CMD_0: equ #08
IF MUSIC_USE_SFX = 1
MUSIC_CMD_PLAY_SFX:             equ _NEXT_CMD_0 + MUSIC_CMD_FLAG
_NEXT_CMD_1: equ _NEXT_CMD_0 + 1
ELSE
_NEXT_CMD_1: equ _NEXT_CMD_0
ENDIF

IF MUSIC_USE_REPEAT = 1
MUSIC_CMD_REPEAT:               equ _NEXT_CMD_1 + MUSIC_CMD_FLAG
MUSIC_CMD_END_REPEAT:           equ _NEXT_CMD_1 + 1 + MUSIC_CMD_FLAG
_NEXT_CMD_2: equ _NEXT_CMD_1 + 2
ELSE
_NEXT_CMD_2: equ _NEXT_CMD_1
ENDIF

IF MUSIC_USE_SET_VOLUME = 1
MUSIC_CMD_SET_VOLUME1:          equ _NEXT_CMD_2 + MUSIC_CMD_FLAG
MUSIC_CMD_SET_VOLUME2:          equ _NEXT_CMD_2 + 1 + MUSIC_CMD_FLAG
MUSIC_CMD_SET_VOLUME3:          equ _NEXT_CMD_2 + 2 + MUSIC_CMD_FLAG
_NEXT_CMD_3: equ _NEXT_CMD_2 + 3
ELSE
_NEXT_CMD_3: equ _NEXT_CMD_2
ENDIF

IF MUSIC_USE_TRANSPOSE = 1
MUSIC_CMD_TRANSPOSE_UP:         equ _NEXT_CMD_3 + MUSIC_CMD_FLAG
MUSIC_CMD_CLEAR_TRANSPOSE:      equ _NEXT_CMD_3 + 1 + MUSIC_CMD_FLAG
_NEXT_CMD_4: equ _NEXT_CMD_3 + 2
ELSE
_NEXT_CMD_4: equ _NEXT_CMD_3
ENDIF

IF MUSIC_USE_PLAY_SONG = 1
MUSIC_CMD_PLAY_SONG:            equ _NEXT_CMD_4 + MUSIC_CMD_FLAG
_NEXT_CMD_5: equ _NEXT_CMD_4 + 1
ELSE
_NEXT_CMD_5: equ _NEXT_CMD_4
ENDIF

IF MUSIC_USE_PORTAMENTO = 1
MUSIC_CMD_SLIDE:                equ _NEXT_CMD_5 + MUSIC_CMD_FLAG
_NEXT_CMD_6: equ _NEXT_CMD_5 + 1
ELSE
_NEXT_CMD_6: equ _NEXT_CMD_5
ENDIF

IF MUSIC_USE_INLINE_DRUMS = 1
MUSIC_CMD_PLAY_INLINE_DRUM:     equ _NEXT_CMD_6 + MUSIC_CMD_FLAG
_NEXT_CMD_7: equ _NEXT_CMD_6 + 1
ELSE
_NEXT_CMD_7: equ _NEXT_CMD_6
ENDIF

IF MUSIC_USE_EVENT = 1
MUSIC_CMD_EVENT:                equ _NEXT_CMD_7 + MUSIC_CMD_FLAG
_NEXT_CMD_8: equ _NEXT_CMD_7 + 1
ELSE
_NEXT_CMD_8: equ _NEXT_CMD_7
ENDIF
