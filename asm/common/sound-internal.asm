;-----------------------------------------------
; Flushes the PSG_register array to the PSG.
; - R0 to R12 are always flushed (unrolled for direct MSX port speed).
; - R13 only when dirty.
flush_PSG_registers:
IFDEF DEMO_MUSIC_FADE
    ld a, (demo_music_fade_step)
    or a
    jp nz, demo_flush_psg_faded
ENDIF
    ld hl, PSG_registers
    ld c, PSG_DATA
    xor a
    rept 12
        out (PSG_REGS), a
        outi
        inc a
    endm
    out (PSG_REGS), a
    outi
IF MUSIC_USE_HW_ENV = 1
    ld a, (PSG_last_R13)
    cp (hl)
    ret z
    ld a, (hl)
    ld (PSG_last_R13), a
    ld a, 13
    out (PSG_REGS), a
    outi
ENDIF
    ret


;-----------------------------------------------
; Unified envelope stream reader (#ff = hold, #fe <n> = loop back n bytes)
; input:
; - de: stream pointer
; output:
; - carry = 0 if held (#ff); de unchanged
; - carry = 1 if value read: a = value, de = next pointer
; preserves: bc, ix
read_env_stream:
    ld a, (de)
IF _MUSIC_USE_ENV_LOOP = 1
    cp ENV_CMD_LOOP
    jr c, read_env_stream_val  ; < #fe -> data byte (carry = 1)
    ret nz  ; #ff -> hold (carry = 0)
    inc de
    ld a, (de)  ; backward byte offset (1 - 255)
    cpl  ; -(n + 1) relative to de = #fe + 1
    ld l, a
    ld h, #ff
    add hl, de
    ex de, hl
    ld a, (de)
    scf
ELSE
    cp ENV_CMD_HOLD
    ret nc  ; #ff -> hold (carry = 0); < #ff -> carry = 1
ENDIF
read_env_stream_val:
    inc de
    ret


IF _MUSIC_USE_ADD_SIGNED = 1
;-----------------------------------------------
; Helper: hl = clamp(hl + sign_extend(a), 1, 4095)
; input:
; - hl = unsigned 12-bit base period
; - a = signed 8-bit offset (-128 - +125)
; output:
; - hl = clamped 12-bit period (1 - 4095)
; preserves: bc, ix
add_signed_a_to_hl:
    ld e, a
    add a, a  ; sign bit -> carry
    sbc a, a  ; #ff if negative, #00 if non-negative
    ld d, a
    add hl, de
    bit 7, h  ; underflow below 0?
    jr nz, add_signed_a_to_hl_min
    ld a, h
    or l
    jr z, add_signed_a_to_hl_min  ; zero?
    ld a, h
    cp #10  ; >= 4096 (#1000)?
    ret c
    ld hl, #0fff
    ret
add_signed_a_to_hl_min:
    ld hl, 1
    ret
ENDIF


IF _MUSIC_USE_DIV16 = 1
;-----------------------------------------------
; Unsigned 16-bit / 8-bit division: hl = hl / c (0 <= hl <= 65535, 1 <= c <= 128)
; Uses a fast right-shift path when c is a power of 2 (1, 2, 4, 8, 16, 32, 64, 128).
; input:
; - hl = dividend (0 - 65535)
; - c = divisor (1 - 128)
; output:
; - hl = quotient
; preserves: c, de, ix
; modifies: af, b
div_hl16_by_c:
    ld a, c
    dec a
    and c
    jr nz, div_hl16_by_c_general
    ld a, c
div_hl16_by_c_pow2_loop:
    rrca
    ret c
    srl h
    rr l
    jr div_hl16_by_c_pow2_loop
div_hl16_by_c_general:
    xor a
    ld b, 16
div_hl16_by_c_loop:
    add hl, hl
    rla
    cp c
    jr c, div_hl16_by_c_skip
    sub c
    inc l
div_hl16_by_c_skip:
    djnz div_hl16_by_c_loop
    ret
ENDIF


IF MUSIC_USE_GLIDE = 1
;-----------------------------------------------
; Helper: apply exponential period glide for channel IX (caller verified a = CH_GLIDE_DIV >= 2):
;   if CH_LAST_PERIOD != 0:
;       hl = hl + trunc((CH_LAST_PERIOD - hl) / a)
;   Updates CH_FLAG_GLIDE_BIT in CH_ACTIVE (cleared when converged, set while still gliding).
; input:
; - hl = target 12-bit period (1 - 4095)
; - a = glide divisor (2 - 128)
; - ix = channel struct
; output:
; - hl = glided 12-bit period (1 - 4095)
; preserves: bc, ix
apply_glide_ch:
    push bc  ; preserve b (channel index) and c (CH_ACTIVE flags)
        ld c, a  ; c = divisor (2 - 128)
        ld e, (ix + CH_LAST_PERIOD_L)
        ld d, (ix + CH_LAST_PERIOD_H)
        ld a, d
        or e
        jr z, apply_glide_converged  ; first note on channel -> snap to target
        push hl  ; save target period
            ex de, hl  ; hl = prev, de = target
            or a
            sbc hl, de  ; hl = prev - target
            jr z, apply_glide_same  ; already converged
            jr nc, apply_glide_pos  ; prev > target
            ; prev < target: negate hl -> abs_diff = target - prev
            xor a
            sub l
            ld l, a
            ld a, 0
            sbc a, h
            ld h, a
            call div_hl16_by_c  ; hl = (target - prev) / D
            ld a, h
            or l
            jr z, apply_glide_same  ; quotient == 0 -> converged to target
            ex de, hl
        pop hl  ; hl = target
            or a
            sbc hl, de  ; hl = target - quotient
            jr apply_glide_active
apply_glide_pos:
            call div_hl16_by_c  ; hl = (prev - target) / D
            ld a, h
            or l
            jr z, apply_glide_same  ; quotient == 0 -> converged to target
        pop de  ; de = target
            add hl, de  ; hl = target + quotient
apply_glide_active:
        set CH_FLAG_GLIDE_BIT, (ix + CH_ACTIVE)
    pop bc
    ret
apply_glide_same:
        pop hl
apply_glide_converged:
        res CH_FLAG_GLIDE_BIT, (ix + CH_ACTIVE)
    pop bc
    ret
ENDIF


IF MUSIC_USE_PORTAMENTO = 1
;-----------------------------------------------
; Initialize geometric note-space portamento (8.8 fixed point):
; input:
; - a = duration ticks (1 - 127)
; - e = target note index (0 - 127)
; - ix = channel struct
; preserves: b, ix
init_portamento_slide:
    set CH_FLAG_PORTA_BIT, (ix + CH_ACTIVE)
    ld (ix + CH_SLIDE_REM), a
    ld (ix + CH_SLIDE_TGT), e
    ld c, a  ; c = N (1 - 127)
    ld h, e
    ld l, 0  ; hl = target << 8
    ld e, (ix + CH_SLIDE_POS_L)
    ld d, (ix + CH_SLIDE_POS_H)  ; de = current 8.8 pos
    or a
    sbc hl, de  ; hl = signed delta = (target << 8) - cur_pos
    jr z, init_porta_store_step
    push bc  ; preserve b (channel)
        jr nc, init_porta_pos
        ; Negative delta: negate hl, divide with rounding, negate quotient
        xor a
        sub l
        ld l, a
        ld a, 0
        sbc a, h
        ld h, a
        ld a, c
        srl a
        ADD_HL_A
        call div_hl16_by_c
        xor a
        sub l
        ld l, a
        ld a, 0
        sbc a, h
        ld h, a
        jr init_porta_pop
init_porta_pos:
        ld a, c
        srl a
        ADD_HL_A
        call div_hl16_by_c
init_porta_pop:
    pop bc
init_porta_store_step:
    ld (ix + CH_SLIDE_STEP_L), l
    ld (ix + CH_SLIDE_STEP_H), h
    ret


;-----------------------------------------------
; Advance portamento by 1 tick for channel IX (caller verified CH_SLIDE_REM > 0)
; input:
; - ix = channel struct
; output:
; - hl = interpolated 12-bit base period
; preserves: bc, ix
step_portamento_ch:
    dec (ix + CH_SLIDE_REM)
    jr z, step_porta_finish
    ld l, (ix + CH_SLIDE_POS_L)
    ld h, (ix + CH_SLIDE_POS_H)
    ld e, (ix + CH_SLIDE_STEP_L)
    ld d, (ix + CH_SLIDE_STEP_H)
    add hl, de
    ld (ix + CH_SLIDE_POS_L), l
    ld (ix + CH_SLIDE_POS_H), h
    jr lookup_frac_period
step_porta_finish:
    res CH_FLAG_PORTA_BIT, (ix + CH_ACTIVE)
    ld h, (ix + CH_SLIDE_TGT)
    ld l, 0
    ld (ix + CH_SLIDE_POS_L), l
    ld (ix + CH_SLIDE_POS_H), h
    ; fall through into lookup_frac_period

; Convert 8.8 note position hl to 12-bit period:
;   period = P0 - ((P0 - P1) * frac) >> 8
; input:
; - h = note index (0 - 127)
; - l = fractional part (0 - 255)
; output:
; - hl = interpolated 12-bit period
; preserves: bc, ix
lookup_frac_period:
    push bc  ; preserve b (channel) and c (dirty flag)
        ld a, h
        add a, a  ; a = note_index * 2
        ld c, l  ; c = frac (0 - 255)
        ld hl, note_period_table
        ADD_HL_A
        ld d, (hl)  ; P0 MSB (coarse)
        inc l  ; note_period_table is 2-aligned
        ld e, (hl)  ; P0 LSB (fine)
        ld a, c
        or a
        jr z, lookup_frac_exact  ; frac == 0 -> exact P0
        inc hl  ; P1 MSB (2k+2)
        inc hl  ; P1 LSB (2k+3)
        ld a, e
        sub (hl)  ; a = P0 - P1 (0 - 192 < 256)
        push de  ; save P0
            ld h, a  ; h = delta (multiplier in bits 15 - 8)
            ld l, 0
            ld d, l
            ld e, c  ; de = frac (0 - 255)
            ld b, 8
lookup_frac_mul_loop:
            add hl, hl
            jr nc, lookup_frac_mul_skip
            add hl, de
lookup_frac_mul_skip:
            djnz lookup_frac_mul_loop
            ld e, h  ; e = (delta * frac) >> 8
            ld d, 0
        pop hl  ; hl = P0
        or a
        sbc hl, de  ; hl = P0 - ((delta * frac) >> 8)
    pop bc
    ret
lookup_frac_exact:
        ex de, hl  ; hl = P0
    pop bc
    ret
ENDIF


;-----------------------------------------------
IF _MUSIC_USE_CH_MIXER_TABLES = 1
; Per-channel R7 mixer bit masks: [clear_mask, tone_disable_bit, noise_disable_bit]
ch_mixer_table:
    db #f6, #01, #08  ; ch 0
    db #ed, #02, #10  ; ch 1
    db #db, #04, #20  ; ch 2
ENDIF


IF MUSIC_USE_MIXER_ENV = 1
;-----------------------------------------------
; Apply encoded 1-byte mixer step to channel b (0 - 2) in PSG_registers[7] (and R6 if noise ON):
; Encoding: bit 7 = hw_env, bit 6 = noise_on, bit 5 = tone_on, bits 4 - 0 = noise_period
; input:
; - a = encoded mixer byte
; - b = channel (0 - 2)
; preserves: bc, ix
apply_mixer_step_ch:
IF _MUSIC_USE_MIXER_CUR = 1
    ld (ix + CH_MIXER_CUR), a
ENDIF
    ld e, a
    ld a, b
    add a, a
    add a, b
    ld hl, ch_mixer_table
    ADD_HL_A
    ld a, (PSG_registers + 7)
    and (hl)
    inc hl
    bit 5, e  ; tone ON?
    jr nz, apply_mixer_tone_on
    or (hl)  ; tone OFF
apply_mixer_tone_on:
    inc hl
    bit 6, e  ; noise ON?
    jr nz, apply_mixer_noise_on
    or (hl)  ; noise OFF
    jr apply_mixer_store_r7
apply_mixer_noise_on:
    ld d, a
    ld a, (SFX_priority)
    or a
    jr nz, apply_mixer_restore_r7  ; Game/music SFX owns R6 noise period
    ld a, e
    and #1f
    ld (PSG_registers + 6), a
apply_mixer_restore_r7:
    ld a, d
apply_mixer_store_r7:
    or PSG_MIXER_IO_MASK
    ld (PSG_registers + 7), a
    ret
ENDIF


IF MUSIC_USE_HW_ENV = 1
;-----------------------------------------------
; Update AY-3-8910 hardware envelope (R11, R12, R13, and R8 - R10 bit 4) for channel b (0 - 2):
; Reads current channel period from PSG_registers[b*2 - b*2+1], computes round(period / div) + offset.
; When channel is in normal volume mode (CH_MIXER_CUR bit 7 == 0), restores CH_LAST_VOL to R8 - R10.
; input:
; - b = channel (0 - 2)
; - ix = channel struct
; preserves: bc, ix
update_hw_env_ch_checked:
    ld hl, PSG_registers + 8
    ld a, b
    add a, l
    ld l, a
IF MUSIC_USE_MIXER_ENV = 1
    bit 7, (ix + CH_MIXER_CUR)
    jr nz, update_hw_env_ch_active
    ; Leaving or outside HW env mode -> ensure R8 - R10 holds normal volume (bit 4 = 0):
    ld a, (ix + CH_LAST_VOL)
    ld (hl), a
    ret
update_hw_env_ch_active:
ENDIF
    ; Enable hardware envelope mode (bit 4 = 1) on R8 - R10:
    ld (hl), PSG_VOL_HW_ENV_BIT
    ; Read channel's current 12-bit tone period from PSG_registers[b*2 - b*2+1]:
    ld hl, PSG_registers
    ld a, b
    add a, a
    add a, l
    ld l, a
    ld e, (hl)
    inc l
    ld d, (hl)
    ex de, hl  ; hl = current 12-bit tone period
    push bc  ; preserve b (channel index)
        ld c, (ix + CH_HW_ENV_DIV)
        ld a, c
        srl a
        ADD_HL_A  ; round to nearest: (period + div/2) / div
        call div_hl16_by_c
IF MUSIC_USE_HW_ENV_OFFSET = 1
        ld a, (ix + CH_HW_ENV_OFF_CUR)
        call add_signed_a_to_hl  ; adds signed offset and clamps to 1 - 4095
ELSE
        ld a, h
        or l
        jr nz, update_hw_env_ch_nz
        inc l  ; clamp >= 1
update_hw_env_ch_nz:
ENDIF
        ld (PSG_registers + 11), hl  ; R11 (fine) + R12 (coarse)
        ld a, (ix + CH_HW_ENV_SHAPE)
        ld (PSG_registers + 13), a  ; R13 (cached by flush_PSG_registers!)
    pop bc
    ret
ENDIF


IF _MUSIC_USE_BASE_PERIOD = 1
;-----------------------------------------------
; Applies pitch offset (if enabled) + glide (if enabled) to hl and stores to PSG_registers[b*2 - b*2+1]
; input:
; - hl = 12-bit base period
; - b = channel (0 - 2)
; - ix = channel struct
; - a = signed pitch offset (when MUSIC_USE_PITCH_ENV = 1 and _MUSIC_USE_PITCH_CACHE = 0)
; preserves: bc, ix
apply_and_store_period_ch:
IF MUSIC_USE_PITCH_ENV = 1
IF _MUSIC_USE_PITCH_CACHE = 1
    ld a, (ix + CH_PITCH_OFF)
ENDIF
    or a
    call nz, add_signed_a_to_hl
ENDIF
IF MUSIC_USE_GLIDE = 1
    ld a, (ix + CH_GLIDE_DIV)
    cp 2
    call nc, apply_glide_ch
    ld (ix + CH_LAST_PERIOD_L), l
    ld (ix + CH_LAST_PERIOD_H), h
ENDIF
    ex de, hl
    ; fall through into write_psg_ch_period
ENDIF
;-----------------------------------------------
; Writes 12-bit period de (d = coarse, e = fine) to PSG_registers[b*2 - b*2+1]
; input:
; - b = channel (0 - 2)
; - de = period (d = coarse, e = fine)
; preserves: bc, de, ix
write_psg_ch_period:
    ld hl, PSG_registers
    ld a, b
    add a, a
    add a, l
    ld l, a
    ld (hl), e  ; fine (R0/R2/R4)
    inc l
    ld (hl), d  ; coarse (R1/R3/R5)
    ret


;-----------------------------------------------
; Applies volume attenuation (if enabled), caches CH_LAST_VOL, and writes PSG_registers[8 + b]
; input:
; - a = raw envelope volume (0 - 15)
; - b = channel (0 - 2)
; - ix = channel struct
; preserves: bc, ix
write_psg_ch_vol:
IF MUSIC_USE_SET_VOLUME = 1
    sub (ix + CH_VOLUME)
    jr nc, write_psg_ch_vol_ok
    xor a
write_psg_ch_vol_ok:
ENDIF
IF MUSIC_USE_HW_ENV = 1
    ld (ix + CH_LAST_VOL), a
ENDIF
    ld hl, PSG_registers + 8
    ld e, a
    ld a, b
    add a, l
    ld l, a
    ld (hl), e
    ret


;-----------------------------------------------
; Helper: hl += a * MUSIC_CH_STRUCT_SIZE
; input:
; - hl = base pointer
; - a = channel index (0 - 2)
; output:
; - hl = base pointer + a * MUSIC_CH_STRUCT_SIZE
; preserves: bc, de
add_hl_ch_stride:
    or a
    ret z
    push bc
        ld bc, MUSIC_CH_STRUCT_SIZE
add_hl_ch_stride_loop:
        add hl, bc
        dec a
        jr nz, add_hl_ch_stride_loop
    pop bc
    ret


;-----------------------------------------------
; Row-tick wrapper for update_sound_handle_instruments: skips channels retriggered on this row
; input:
; - a = 3-bit mask of channels retriggered on this row (0 - 6)
update_sound_handle_instruments_row:
    or a
    jr z, update_sound_handle_instruments
    ld l, a  ; l = retriggered mask (bits 0 - 2)
    bit 0, l
    jr z, update_sound_row_no_ch0
    ld a, (MUSIC_ch_state + CH_ACTIVE)
    ld d, a
    xor a
    ld (MUSIC_ch_state + CH_ACTIVE), a
update_sound_row_no_ch0:
    bit 1, l
    jr z, update_sound_row_no_ch1
    ld a, (MUSIC_ch_state + MUSIC_CH_STRUCT_SIZE + CH_ACTIVE)
    ld e, a
    xor a
    ld (MUSIC_ch_state + MUSIC_CH_STRUCT_SIZE + CH_ACTIVE), a
update_sound_row_no_ch1:
    bit 2, l
    jr z, update_sound_row_no_ch2
    ld a, (MUSIC_ch_state + 2 * MUSIC_CH_STRUCT_SIZE + CH_ACTIVE)
    ld h, a
    xor a
    ld (MUSIC_ch_state + 2 * MUSIC_CH_STRUCT_SIZE + CH_ACTIVE), a
update_sound_row_no_ch2:
    push de
    push hl
        call update_sound_handle_instruments
    pop hl
    pop de
    bit 0, l
    jr z, update_sound_row_rest_no_ch0
    ld a, d
    ld (MUSIC_ch_state + CH_ACTIVE), a
update_sound_row_rest_no_ch0:
    bit 1, l
    jr z, update_sound_row_rest_no_ch1
    ld a, e
    ld (MUSIC_ch_state + MUSIC_CH_STRUCT_SIZE + CH_ACTIVE), a
update_sound_row_rest_no_ch1:
    bit 2, l
    ret z
    ld a, h
    ld (MUSIC_ch_state + 2 * MUSIC_CH_STRUCT_SIZE + CH_ACTIVE), a
    ret


;-----------------------------------------------
; Single looped per-channel instrument updater (handles Ch 0, 1, 2 into PSG_registers)
update_sound_handle_instruments:
    push ix
        ld ix, MUSIC_ch_state
        ld b, 0  ; b = channel index (0 - 2)
        jr update_sound_handle_ch_check_active
update_sound_handle_ch_loop:
        cp 2
        jr nz, update_sound_handle_ch_check_active
        ld a, (SFX_priority)
        or a
        jp nz, update_sound_handle_ch_done  ; SFX owns ch 3 (last channel)
update_sound_handle_ch_check_active:
        ld a, (ix + CH_ACTIVE)
        or a
        jp z, update_sound_handle_ch_next
IF _MUSIC_USE_PERIOD_DIRTY = 1
            dec a  ; clear bit 0 (CH_FLAG_ACTIVE -> 0 = period_dirty false)
ENDIF
            ld c, a  ; c = active-feature flags (bits 1 - 7) + period_dirty (bit 0)
IF MUSIC_USE_PORTAMENTO = 1
            bit CH_FLAG_PORTA_BIT, c
            jr z, update_sound_handle_ch_no_porta
            call step_portamento_ch  ; hl = interpolated base period
            ld (ix + CH_BASE_PERIOD_L), l
            ld (ix + CH_BASE_PERIOD_H), h
            set CH_FLAG_PERIOD_DIRTY_BIT, c
update_sound_handle_ch_no_porta:
ENDIF
IF MUSIC_USE_ARPEGGIOS = 1
            bit CH_FLAG_ARP_BIT, c
            jr z, update_sound_handle_ch_no_arp
IF MUSIC_USE_ARP_SPEED = 1
            ld a, (ix + CH_ARP_CNT)
            or a
            jr z, update_sound_handle_ch_arp_go
            dec a
            ld (ix + CH_ARP_CNT), a
            jr update_sound_handle_ch_no_arp
update_sound_handle_ch_arp_go:
            ld a, (ix + CH_ARP_SPEED)
            ld (ix + CH_ARP_CNT), a
ENDIF
            ld e, (ix + CH_ARP_PTR_L)
            ld d, (ix + CH_ARP_PTR_H)
            call read_env_stream
            jr c, update_sound_handle_ch_arp_val
            res CH_FLAG_ARP_BIT, (ix + CH_ACTIVE)
            jr update_sound_handle_ch_no_arp
update_sound_handle_ch_arp_val:
            ld (ix + CH_ARP_PTR_L), e
            ld (ix + CH_ARP_PTR_H), d
            add a, (ix + CH_BASE_NOTE)
            ld hl, note_period_table
            ADD_HL_A
            ld d, (hl)  ; MSB (coarse)
            inc l  ; note_period_table is 2-aligned
            ld e, (hl)  ; LSB (fine)
IF _MUSIC_USE_BASE_PERIOD = 1
            ld (ix + CH_BASE_PERIOD_L), e
            ld (ix + CH_BASE_PERIOD_H), d
            set CH_FLAG_PERIOD_DIRTY_BIT, c
ELSE
            call write_psg_ch_period
ENDIF
update_sound_handle_ch_no_arp:
ENDIF
IF MUSIC_USE_PITCH_ENV = 1
            bit CH_FLAG_PITCH_BIT, c
            jr z, update_sound_handle_ch_no_pitch
            ld e, (ix + CH_PITCH_PTR_L)
            ld d, (ix + CH_PITCH_PTR_H)
            call read_env_stream
            jr c, update_sound_handle_ch_pitch_val
            res CH_FLAG_PITCH_BIT, (ix + CH_ACTIVE)
            jr update_sound_handle_ch_no_pitch
update_sound_handle_ch_pitch_val:
            ld (ix + CH_PITCH_PTR_L), e
            ld (ix + CH_PITCH_PTR_H), d
            xor PITCH_OFFSET_BIAS
IF _MUSIC_USE_PITCH_CACHE = 1
            ld (ix + CH_PITCH_OFF), a
            set CH_FLAG_PERIOD_DIRTY_BIT, c
update_sound_handle_ch_no_pitch:
ENDIF
ENDIF
IF _MUSIC_USE_BASE_PERIOD = 1
IF _MUSIC_USE_PERIOD_DIRTY = 1
IF MUSIC_USE_GLIDE = 1
            ld a, c
            and CH_FLAG_PERIOD_DIRTY | CH_FLAG_GLIDE
            jr z, update_sound_handle_ch_done_period
ELSE
            bit CH_FLAG_PERIOD_DIRTY_BIT, c
            jr z, update_sound_handle_ch_done_period
ENDIF
ENDIF
            ld l, (ix + CH_BASE_PERIOD_L)
            ld h, (ix + CH_BASE_PERIOD_H)
            call apply_and_store_period_ch
IF _MUSIC_USE_PERIOD_DIRTY = 1
update_sound_handle_ch_done_period:
ELSE
update_sound_handle_ch_no_pitch:
ENDIF
ENDIF
IF MUSIC_USE_MIXER_ENV = 1
            bit CH_FLAG_MIXER_BIT, c
            jr z, update_sound_handle_ch_done_mixer
            ld e, (ix + CH_MIXER_PTR_L)
            ld d, (ix + CH_MIXER_PTR_H)
            call read_env_stream
            jr c, update_sound_handle_ch_mixer_val
            res CH_FLAG_MIXER_BIT, (ix + CH_ACTIVE)
            jr update_sound_handle_ch_done_mixer
update_sound_handle_ch_mixer_val:
            ld (ix + CH_MIXER_PTR_L), e
            ld (ix + CH_MIXER_PTR_H), d
            call apply_mixer_step_ch
update_sound_handle_ch_done_mixer:
ENDIF
            ld d, (ix + CH_ENV_PTR_H)
            ld a, d
            or a
            jr z, update_sound_handle_ch_done_vol
IF MUSIC_USE_VOL_SPEED = 1
            bit CH_FLAG_VOL_SPEED_BIT, c
            jr z, update_sound_handle_ch_vol_read
            ld a, (ix + CH_VOL_CNT)
            or a
            jr z, update_sound_handle_ch_vol_go
            dec a
            ld (ix + CH_VOL_CNT), a
            jr update_sound_handle_ch_done_vol
update_sound_handle_ch_vol_go:
            ld a, (ix + CH_VOL_SPEED)
            ld (ix + CH_VOL_CNT), a
update_sound_handle_ch_vol_read:
ENDIF
            ld e, (ix + CH_ENV_PTR_L)
            call read_env_stream
            jr c, update_sound_handle_ch_vol_val
            ld (ix + CH_ENV_PTR_H), 0
            jr update_sound_handle_ch_done_vol
update_sound_handle_ch_vol_val:
            ld (ix + CH_ENV_PTR_L), e
            ld (ix + CH_ENV_PTR_H), d
            call write_psg_ch_vol
update_sound_handle_ch_done_vol:
IF MUSIC_USE_HW_ENV = 1
            bit CH_FLAG_HW_ENV_BIT, c
            jr z, update_sound_handle_ch_done_hw
IF MUSIC_USE_HW_ENV_OFFSET = 1
            ld d, (ix + CH_HW_ENV_OFF_PTR_H)
            ld a, d
            or a
            jr z, update_sound_handle_ch_no_hwoff
            ld e, (ix + CH_HW_ENV_OFF_PTR_L)
            call read_env_stream
            jr nc, update_sound_handle_ch_no_hwoff
            ld (ix + CH_HW_ENV_OFF_PTR_L), e
            ld (ix + CH_HW_ENV_OFF_PTR_H), d
            xor PITCH_OFFSET_BIAS
            ld (ix + CH_HW_ENV_OFF_CUR), a
update_sound_handle_ch_no_hwoff:
ENDIF
            call update_hw_env_ch_checked
update_sound_handle_ch_done_hw:
ENDIF
update_sound_handle_ch_next:
        inc b
        ld a, b
        cp 3
        jr z, update_sound_handle_ch_done
        ld de, MUSIC_CH_STRUCT_SIZE
        add ix, de
        jp update_sound_handle_ch_loop
update_sound_handle_ch_done:
    pop ix
    ret


;-----------------------------------------------
; Bytecode command jump table (matches sound-constants.asm order for IDs >= 1):
music_cmd_table:
    dw update_sound_SET_INSTRUMENT  ; #01
    dw update_sound_PLAY_INSTRUMENT_CH1  ; #02
    dw update_sound_PLAY_INSTRUMENT_CH2  ; #03
    dw update_sound_PLAY_INSTRUMENT_CH3  ; #04
    dw update_sound_GOTO  ; #05
    dw update_sound_SFX_END  ; #06
    dw stop_music  ; #07
IF MUSIC_USE_SFX = 1
    dw update_sound_PLAY_SFX
ENDIF
IF MUSIC_USE_REPEAT = 1
    dw update_sound_REPEAT
    dw update_sound_END_REPEAT
ENDIF
IF MUSIC_USE_SET_VOLUME = 1
    dw sound_update_set_volume1
    dw sound_update_set_volume2
    dw sound_update_set_volume3
ENDIF
IF MUSIC_USE_TRANSPOSE = 1
    dw update_sound_TRANSPOSE_UP
    dw update_sound_CLEAR_TRANSPOSE
ENDIF
IF MUSIC_USE_PLAY_SONG = 1
    dw update_sound_PLAY_SONG
ENDIF
IF MUSIC_USE_PORTAMENTO = 1
    dw update_sound_SLIDE
ENDIF
IF MUSIC_USE_INLINE_DRUMS = 1
    dw update_sound_PLAY_INLINE_DRUM
ENDIF
IF MUSIC_USE_EVENT = 1
    dw update_sound_EVENT
ENDIF


;-----------------------------------------------
; Bytecode interpreter loop:
update_sound_WRTPSG:
    and #0f  ; PSG register (0 - 13)
    ld e, (hl)
    inc hl
    cp 7
    jr nz, update_sound_WRTPSG_not_r7
    ; Preserve MSX joystick I/O direction bits (bit 7 = 1, bit 6 = 0)
    ld a, e
    and #3f
    or PSG_MIXER_IO_MASK
    ld (PSG_registers + 7), a
    jr update_sound_internal_loop
update_sound_WRTPSG_not_r7:
    ; If writing volume 0 to R8/R9/R10, mark channel inactive so music silence stays silent
    cp 8
    jr c, update_sound_WRTPSG_store
    cp 11
    jr nc, update_sound_WRTPSG_store
    inc e
    dec e
    jr nz, update_sound_WRTPSG_store
    ld d, a
    push hl
        sub 8
        ld hl, MUSIC_ch_state + CH_ACTIVE
        call add_hl_ch_stride
        ld (hl), 0
    pop hl
    ld a, d
update_sound_WRTPSG_store:
    push hl
        ld hl, PSG_registers
        add a, l
        ld l, a
        ld (hl), e
    pop hl
    ; fall through into update_sound_internal_loop

update_sound_internal_loop:
    ld a, (MUSIC_time_step_required)
    or a
    ret nz
update_sound_internal:
    ld a, (hl)
    inc hl
    bit 6, a
    jr z, update_sound_internal_no_time_step
    ld (MUSIC_time_step_required), a  ; non-zero
update_sound_internal_no_time_step:
    or a
    jp p, update_sound_WRTPSG  ; bit 7 == 0 -> raw PSG shadow register write
    and #3f  ; command ID (0 - N)
    ret z  ; 0 = MUSIC_CMD_SKIP
    add a, a
    ld de, music_cmd_table - 2
    ADD_DE_A
    ex de, hl
    ld c, (hl)
    inc hl
    ld b, (hl)
    ex de, hl
    push bc
    ret


;-----------------------------------------------
; Command handlers:
update_sound_SET_INSTRUMENT:
    ld d, (hl)  ; instrument descriptor offset
    inc hl
    ld a, (hl)  ; channel (0 - 2)
    inc hl
    push hl
        ld hl, MUSIC_ch_state + CH_INSTRUMENT
        call add_hl_ch_stride
        ld (hl), d
    pop hl
    jp update_sound_internal_loop


update_sound_GOTO:
    ld e, (hl)
    inc hl
    ld d, (hl)
    ld hl, (MUSIC_start_pointer)
    add hl, de
    jp update_sound_internal_loop


IF MUSIC_USE_REPEAT = 1
update_sound_REPEAT:
    ld a, (hl)
    inc hl
    ex de, hl
    ld hl, (MUSIC_repeat_stack_ptr)
    ld (hl), a
    inc hl
    ld (hl), e
    inc hl
    ld (hl), d
    inc hl
    ld (MUSIC_repeat_stack_ptr), hl
    ex de, hl
    jp update_sound_internal_loop


update_sound_END_REPEAT:
    push ix
        ld ix, (MUSIC_repeat_stack_ptr)
        ld a, (ix - 3)
        dec a
        jr z, update_sound_END_REPEAT_POP
        ld (ix - 3), a
        ld l, (ix - 2)
        ld h, (ix - 1)
    pop ix
    jp update_sound_internal_loop
update_sound_END_REPEAT_POP:
        dec ix
        dec ix
        dec ix
        ld (MUSIC_repeat_stack_ptr), ix
    pop ix
    jp update_sound_internal_loop
ENDIF


update_sound_SFX_END:
    xor a
    ld (SFX_priority), a
    ; Restore ONLY ch 3 mixer bits (tone ON, noise OFF), preserving ch 1 & ch 2 and MSX IO bits
    ld a, (PSG_registers + 7)
    and #db
    or #20
    ld (PSG_registers + 7), a
    ret


IF MUSIC_USE_SFX = 1
update_sound_PLAY_SFX:
    ld e, (hl)  ; offset into music_sfx_table (id * 2)
    inc hl
    ld a, (SFX_priority)
    cp SFX_PRIORITY_MUSIC + 1
    jp nc, update_sound_internal_loop  ; higher-priority Game SFX active
    push hl
        ld hl, music_sfx_table
        ld a, e
        ADD_HL_A
        ld e, (hl)
        inc hl
        ld d, (hl)
        ld (SFX_pointer), de
        ld a, SFX_PRIORITY_MUSIC
        ld (SFX_priority), a
        xor a
        ld (MUSIC_ch_state + 2 * MUSIC_CH_STRUCT_SIZE + CH_ACTIVE), a
    pop hl
    jp update_sound_internal_loop
ENDIF


IF MUSIC_USE_SET_VOLUME = 1
sound_update_set_volume1:
    ld a, (hl)
    ld (MUSIC_ch_state + CH_VOLUME), a
    inc hl
    jp update_sound_internal_loop
sound_update_set_volume2:
    ld a, (hl)
    ld (MUSIC_ch_state + MUSIC_CH_STRUCT_SIZE + CH_VOLUME), a
    inc hl
    jp update_sound_internal_loop
sound_update_set_volume3:
    ld a, (hl)
    ld (MUSIC_ch_state + 2 * MUSIC_CH_STRUCT_SIZE + CH_VOLUME), a
    inc hl
    jp update_sound_internal_loop
ENDIF


IF MUSIC_USE_TRANSPOSE = 1
update_sound_TRANSPOSE_UP:
    ld a, (MUSIC_transpose)
    add a, 2
update_sound_TRANSPOSE_UP_entry:
    ld (MUSIC_transpose), a
    jp update_sound_internal_loop

update_sound_CLEAR_TRANSPOSE:
    xor a
    jr update_sound_TRANSPOSE_UP_entry
ENDIF


IF MUSIC_USE_PLAY_SONG = 1
update_sound_PLAY_SONG:
    ; Hook for PAKET chunked/sub-song chaining (tempo byte + song_table offset)
    inc hl
    inc hl
    ret
ENDIF


IF MUSIC_USE_PORTAMENTO = 1
update_sound_SLIDE:
    ld a, (hl)  ; channel (0 - 2)
    inc hl
    ld d, (hl)  ; ticks (1 - 127) | (#80 if same-instrument legato)
    inc hl
    push hl
        ld hl, MUSIC_ch_state + CH_PENDING_SLIDE
        call add_hl_ch_stride
        ld (hl), d
    pop hl
    jp update_sound_internal_loop
ENDIF


IF MUSIC_USE_EVENT = 1
update_sound_EVENT:
    ld a, (hl)  ; event value (0 - 255)
    inc hl
    ld (MUSIC_event), a
    jp update_sound_internal_loop
ENDIF


IF MUSIC_USE_INLINE_DRUMS = 1
IF MUSIC_INLINE_DRUMS_ANY_CH = 0
;-----------------------------------------------
; Layout A: Inline drums on Channel 3 only (5 bytes RAM)
update_sound_PLAY_INLINE_DRUM:
    ld e, (hl)  ; offset into music_sfx_table (id * 2)
    inc hl
    ld a, (SFX_priority)
    or a
    jp nz, update_sound_internal_loop  ; Game/music SFX owns ch 3
    push hl
        ld hl, music_sfx_table
        ld a, e
        ADD_HL_A
        ld e, (hl)
        inc hl
        ld d, (hl)
        ld (INLINE_DRUM_PTR), de
    pop hl
    jp update_sound_internal_loop

restore_inline_drums:
    ld a, (INLINE_DRUM_PTR + 1)
    or a
    ret z
    ld a, (SFX_priority)
    or a
    jr z, restore_inline_drums_go
    xor a
    ld (INLINE_DRUM_PTR + 1), a
    ret
restore_inline_drums_go:
    ld hl, (INLINE_SAVED_PER)
    ld (PSG_registers + 4), hl
    ld a, (INLINE_SAVED_VOL)
    ld (PSG_registers + 10), a
    ret

update_inline_drums:
    ld hl, (INLINE_DRUM_PTR)
    ld a, h
    or a
    ret z
    ld a, (SFX_priority)
    or a
    jr z, update_inline_drums_go
    xor a
    ld (INLINE_DRUM_PTR + 1), a
    ret
update_inline_drums_go:
    ld de, (PSG_registers + 4)
    ld (INLINE_SAVED_PER), de
    ld a, (PSG_registers + 10)
    ld (INLINE_SAVED_VOL), a
update_inline_drums_loop:
    ld a, (hl)
    inc hl
    or a
    jp m, update_inline_drums_cmd
    ld c, a  ; bit 6 = TIME_STEP_FLAG, bits 3 - 0 = reg
    ld e, (hl)
    inc hl
    and #0f
    cp 7
    jr nz, update_inline_drums_not_r7
    ld a, e
    and #24  ; isolate ch 3 tone (bit 2) & noise (bit 5)
    ld d, a
    ld a, (PSG_registers + 7)
    and #db
    or d
    or PSG_MIXER_IO_MASK
    ld (PSG_registers + 7), a
    jr update_inline_drums_check_step
update_inline_drums_not_r7:
    push hl
        ld hl, PSG_registers
        add a, l
        ld l, a
        ld (hl), e
    pop hl
update_inline_drums_check_step:
    bit 6, c
    jr z, update_inline_drums_loop
    ld (INLINE_DRUM_PTR), hl
    ret
update_inline_drums_cmd:
    and #3f
    jr nz, update_inline_drums_end
    ld (INLINE_DRUM_PTR), hl
    ret
update_inline_drums_end:
    xor a
    ld (INLINE_DRUM_PTR + 1), a
    ld hl, (INLINE_SAVED_PER)
    ld (PSG_registers + 4), hl
    ld a, (INLINE_SAVED_VOL)
    ld (PSG_registers + 10), a
IF MUSIC_USE_MIXER_ENV = 1
    ld a, (MUSIC_ch_state + 2 * MUSIC_CH_STRUCT_SIZE + CH_ACTIVE)
    or a
    jr z, update_inline_drums_end_tone
    push ix
        ld ix, MUSIC_ch_state + 2 * MUSIC_CH_STRUCT_SIZE
        ld a, (ix + CH_MIXER_CUR)
        ld b, 2
        call apply_mixer_step_ch
    pop ix
    ret
update_inline_drums_end_tone:
ENDIF
    ld a, (PSG_registers + 7)
    and #db
    or #20
    ld (PSG_registers + 7), a
    ret
ELSE
;-----------------------------------------------
; Layout B: Inline drums on any channel 0 - 2 (remaps Ch C drum registers)

update_sound_PLAY_INLINE_DRUM:
    ld c, (hl)  ; channel (0 - 2)
    inc hl
    ld e, (hl)  ; offset into music_sfx_table (id * 2)
    inc hl
    ld a, c
    cp 2
    jr nz, update_sound_PLAY_INLINE_DRUM_go
    ld a, (SFX_priority)
    or a
    jp nz, update_sound_internal_loop
update_sound_PLAY_INLINE_DRUM_go:
    push hl
        ld hl, music_sfx_table
        ld a, e
        ADD_HL_A
        ld e, (hl)
        inc hl
        ld d, (hl)
        ld hl, MUSIC_ch_state + CH_INLINE_PTR_L
        ld a, c
        call add_hl_ch_stride
        ld (hl), e
        inc hl
        ld (hl), d
    pop hl
    jp update_sound_internal_loop

;-----------------------------------------------
; Restores saved period and volume for channel b into PSG_registers
; input:
; - b = channel (0 - 2)
; - ix = channel struct
; preserves: bc, ix
restore_inline_drum_ch_psg:
    ld e, (ix + CH_SAVED_PER_L)
    ld d, (ix + CH_SAVED_PER_H)
    call write_psg_ch_period
    ld hl, PSG_registers + 8
    ld a, b
    add a, l
    ld l, a
    ld a, (ix + CH_SAVED_VOL)
    ld (hl), a
    ret

restore_inline_drums:
    ld a, (MUSIC_ch_state + CH_INLINE_PTR_H)
    ld hl, MUSIC_ch_state + MUSIC_CH_STRUCT_SIZE + CH_INLINE_PTR_H
    or (hl)
    ld hl, MUSIC_ch_state + 2 * MUSIC_CH_STRUCT_SIZE + CH_INLINE_PTR_H
    or (hl)
    ret z
    push ix
        ld ix, MUSIC_ch_state
        ld b, 0
restore_inline_drums_loop:
        ld a, (ix + CH_INLINE_PTR_H)
        or a
        jr z, restore_inline_drums_next
        ld a, b
        cp 2
        jr nz, restore_inline_drums_ch
        ld a, (SFX_priority)
        or a
        jr z, restore_inline_drums_ch
        ld (ix + CH_INLINE_PTR_H), 0
        jr restore_inline_drums_done
restore_inline_drums_ch:
        call restore_inline_drum_ch_psg
restore_inline_drums_next:
        inc b
        ld a, b
        cp 3
        jr z, restore_inline_drums_done
        ld de, MUSIC_CH_STRUCT_SIZE
        add ix, de
        jr restore_inline_drums_loop
restore_inline_drums_done:
    pop ix
    ret

update_inline_drums:
    ld a, (MUSIC_ch_state + CH_INLINE_PTR_H)
    ld hl, MUSIC_ch_state + MUSIC_CH_STRUCT_SIZE + CH_INLINE_PTR_H
    or (hl)
    ld hl, MUSIC_ch_state + 2 * MUSIC_CH_STRUCT_SIZE + CH_INLINE_PTR_H
    or (hl)
    ret z
    push ix
        ld ix, MUSIC_ch_state
        ld b, 0
update_inline_drums_ch_loop:
        ld h, (ix + CH_INLINE_PTR_H)
        ld a, h
        or a
        jp z, update_inline_drums_ch_next
        ld a, b
        cp 2
        jr nz, update_inline_drums_ch_go
        ld a, (SFX_priority)
        or a
        jr z, update_inline_drums_ch_go
        ld (ix + CH_INLINE_PTR_H), 0
        jp update_inline_drums_ch_done
update_inline_drums_ch_go:
        ; Save channel b's music period & volume:
        push hl
            ld hl, PSG_registers
            ld a, b
            add a, a
            add a, l
            ld l, a
            ld a, (hl)
            ld (ix + CH_SAVED_PER_L), a
            inc l
            ld a, (hl)
            ld (ix + CH_SAVED_PER_H), a
            ld hl, PSG_registers + 8
            ld a, b
            add a, l
            ld l, a
            ld a, (hl)
            ld (ix + CH_SAVED_VOL), a
        pop hl
        ld l, (ix + CH_INLINE_PTR_L)
update_inline_drums_b_loop:
        ld a, (hl)
        inc hl
        or a
        jp m, update_inline_drums_b_cmd
        ld c, a
        ld e, (hl)
        inc hl
        and #0f
        cp 10
        jr nz, update_inline_drums_b_not10
        ld a, b
        add a, 8
        jr update_inline_drums_b_write
update_inline_drums_b_not10:
        cp 6
        jr nz, update_inline_drums_b_not6
        ld a, (SFX_priority)
        or a
        jr nz, update_inline_drums_b_step  ; Game SFX owns R6 noise
        ld a, e
        ld (PSG_registers + 6), a
        jr update_inline_drums_b_step
update_inline_drums_b_not6:
        cp 7
        jr nz, update_inline_drums_b_not7
        ; Remap Ch C tone (bit 2) & noise (bit 5) into channel b's mixer bits:
        push hl
            ld a, b
            add a, a
            add a, b
            ld hl, ch_mixer_table
            ADD_HL_A
            ld a, (PSG_registers + 7)
            and (hl)
            inc hl
            bit 2, e
            jr z, update_inline_drums_b_ton
            or (hl)
update_inline_drums_b_ton:
            inc hl
            bit 5, e
            jr z, update_inline_drums_b_noi
            or (hl)
update_inline_drums_b_noi:
            or PSG_MIXER_IO_MASK
            ld (PSG_registers + 7), a
        pop hl
        jr update_inline_drums_b_step
update_inline_drums_b_not7:
        cp 4
        jr nz, update_inline_drums_b_not4
        ld a, b
        add a, a
        jr update_inline_drums_b_write
update_inline_drums_b_not4:
        cp 5
        jr nz, update_inline_drums_b_write
        ld a, b
        add a, a
        inc a
update_inline_drums_b_write:
        push hl
            ld hl, PSG_registers
            add a, l
            ld l, a
            ld (hl), e
        pop hl
update_inline_drums_b_step:
        bit 6, c
        jp z, update_inline_drums_b_loop
        ld (ix + CH_INLINE_PTR_L), l
        ld (ix + CH_INLINE_PTR_H), h
        jr update_inline_drums_ch_next
update_inline_drums_b_cmd:
        and #3f
        jr nz, update_inline_drums_b_end
        ld (ix + CH_INLINE_PTR_L), l
        ld (ix + CH_INLINE_PTR_H), h
        jr update_inline_drums_ch_next
update_inline_drums_b_end:
        ld (ix + CH_INLINE_PTR_H), 0
        call restore_inline_drum_ch_psg
IF MUSIC_USE_MIXER_ENV = 1
        ld a, (ix + CH_ACTIVE)
        or a
        jr z, update_inline_drums_b_end_tone
        ld a, (ix + CH_MIXER_CUR)
        call apply_mixer_step_ch
        jr update_inline_drums_ch_next
update_inline_drums_b_end_tone:
ENDIF
        ld a, b
        add a, a
        add a, b
        ld hl, ch_mixer_table
        ADD_HL_A
        ld a, (PSG_registers + 7)
        and (hl)
        inc hl
        inc hl
        or (hl)
        ld (PSG_registers + 7), a
update_inline_drums_ch_next:
        inc b
        ld a, b
        cp 3
        jr z, update_inline_drums_ch_done
        ld de, MUSIC_CH_STRUCT_SIZE
        add ix, de
        jp update_inline_drums_ch_loop
update_inline_drums_ch_done:
    pop ix
    ret
ENDIF
ENDIF


update_sound_PLAY_INSTRUMENT_CH3:
    ld a, (SFX_priority)
    cp SFX_PRIORITY_LOW
    jp nc, update_sound_PLAY_INSTRUMENT_IGNORE
    or a
    jr z, update_sound_PLAY_INSTRUMENT_CH3_go
    ; Stop lower-priority music SFX on ch 3 and restore ch 3 tone mixer bit
    xor a
    ld (SFX_priority), a
    ld a, (PSG_registers + 7)
    and #db
    or #20
    ld (PSG_registers + 7), a
update_sound_PLAY_INSTRUMENT_CH3_go:
    ld a, 2
    jr update_sound_PLAY_INSTRUMENT
update_sound_PLAY_INSTRUMENT_CH2:
    ld a, 1
    jr update_sound_PLAY_INSTRUMENT
update_sound_PLAY_INSTRUMENT_CH1:
    xor a

; input:
; - a = channel (0 - 2)
; - hl = ptr to note index*2 in song stream
update_sound_PLAY_INSTRUMENT:
    ld c, (hl)  ; note index * 2
    inc hl
    push hl
    push ix
        ld b, a  ; b = channel (0 - 2)
        ld hl, MUSIC_ch_state
        call add_hl_ch_stride
        push hl
        pop ix
IF MUSIC_USE_TRANSPOSE = 1
        ld a, (MUSIC_transpose)
        add a, c
        ld c, a
ENDIF
IF MUSIC_USE_ARPEGGIOS = 1
        ld (ix + CH_BASE_NOTE), c
ENDIF
IF MUSIC_USE_PORTAMENTO = 1
        ld d, (ix + CH_PENDING_SLIDE)
        ld (ix + CH_PENDING_SLIDE), 0
        ld e, (ix + CH_ACTIVE)
        ld a, e
        or a
        jr z, update_sound_PLAY_INSTRUMENT_no_legato
        bit 7, d  ; explicit slide(N) on same instrument while active?
        jr z, update_sound_PLAY_INSTRUMENT_no_legato
        ; True legato slide(N): slide pitch smoothly without re-triggering vol/arp/pitch
        ; (channel is NOT marked retriggered; update_sound_handle_instruments steps slide & envelopes right after)
        ld a, c
        srl a
        ld e, a  ; e = target note index (0 - 127)
        ld a, d
        and #7f  ; a = slide ticks (1 - 127)
        call init_portamento_slide
        jp update_sound_PLAY_INSTRUMENT_exit
update_sound_PLAY_INSTRUMENT_no_legato:
        ld a, d
        and #7f
        ld d, a  ; d = pending slide ticks (0 - 127), e = was_active (0/1)
        push de
ENDIF
        ; Look up instrument descriptor: hl = instrument_descriptor_table + CH_INSTRUMENT * INSTR_DESC_SIZE
IF (INSTR_DESC_SIZE & (INSTR_DESC_SIZE - 1)) = 0
        ld l, (ix + CH_INSTRUMENT)
        ld h, 0
IF INSTR_DESC_SIZE >= 2
        add hl, hl
ENDIF
IF INSTR_DESC_SIZE >= 4
        add hl, hl
ENDIF
IF INSTR_DESC_SIZE >= 8
        add hl, hl
ENDIF
IF INSTR_DESC_SIZE >= 16
        add hl, hl
ENDIF
        ld de, instrument_descriptor_table
        add hl, de
ELSE
        ld hl, instrument_descriptor_table
        ld a, (ix + CH_INSTRUMENT)
        or a
        jr z, update_sound_PLAY_INSTRUMENT_desc_ok
        ld de, INSTR_DESC_SIZE
update_sound_PLAY_INSTRUMENT_desc_loop:
        add hl, de
        dec a
        jr nz, update_sound_PLAY_INSTRUMENT_desc_loop
update_sound_PLAY_INSTRUMENT_desc_ok:
ENDIF
        ; Bulk-copy descriptor into channel struct offsets 0..(INSTR_DESC_SIZE - 1):
        push bc
            push ix
            pop de
            ld bc, INSTR_DESC_SIZE
            ldir
        pop bc
        ld (ix + CH_ACTIVE), CH_FLAG_ACTIVE
        ; Mark channel b as retriggered on this row so update_sound_handle_instruments skips it:
        ld a, b
        inc a
        cp 3
        jr nz, update_sound_PLAY_INSTRUMENT_mark_row
        inc a  ; 3 -> 4 (bit 2 for ch 2)
update_sound_PLAY_INSTRUMENT_mark_row:
        ld hl, MUSIC_ch_retriggered
        or (hl)
        ld (hl), a
IF MUSIC_USE_VOL_SPEED = 1
        ld a, (ix + CH_VOL_SPEED)
        ld (ix + CH_VOL_CNT), a
        or a
        jr z, update_sound_PLAY_INSTRUMENT_no_vol_spd
        set CH_FLAG_VOL_SPEED_BIT, (ix + CH_ACTIVE)
update_sound_PLAY_INSTRUMENT_no_vol_spd:
ENDIF
IF MUSIC_USE_ARPEGGIOS = 1
IF MUSIC_USE_ARP_SPEED = 1
        ld a, (ix + CH_ARP_SPEED)
        ld (ix + CH_ARP_CNT), a
ENDIF
        ld a, (ix + CH_ARP_PTR_H)
        or a
        jr z, update_sound_PLAY_INSTRUMENT_no_arp0
        set CH_FLAG_ARP_BIT, (ix + CH_ACTIVE)
        ld d, a
        ld e, (ix + CH_ARP_PTR_L)
        ld a, (de)  ; tick 0 is always a data byte
        inc de
        ld (ix + CH_ARP_PTR_L), e
        ld (ix + CH_ARP_PTR_H), d
        add a, c
        ld c, a
update_sound_PLAY_INSTRUMENT_no_arp0:
ENDIF
        ; Write initial note period into PSG_registers[b*2 - b*2+1]:
IF MUSIC_USE_PORTAMENTO = 1
        pop hl  ; h = pending_ticks, l = was_active
        ld a, l  ; was_active?
        or a
        jr z, update_sound_PLAY_INSTRUMENT_porta_snap
        ld a, h  ; explicit pending_ticks?
        or a
        jr nz, update_sound_PLAY_INSTRUMENT_porta_go
        ld a, (ix + CH_PORTA_TICKS)  ; instrument default portamento?
        or a
        jr z, update_sound_PLAY_INSTRUMENT_porta_snap
update_sound_PLAY_INSTRUMENT_porta_go:
        ld d, a
        ld a, c
        srl a
        ld e, a  ; e = target note index (0 - 127)
        ld a, d  ; a = duration ticks (1 - 127)
        call init_portamento_slide
        call step_portamento_ch  ; hl = tick-0 interpolated base period
        ld d, h
        ld e, l
        jr update_sound_PLAY_INSTRUMENT_period_ready
update_sound_PLAY_INSTRUMENT_porta_snap:
        ld (ix + CH_SLIDE_REM), 0
        ld a, c
        srl a
        ld (ix + CH_SLIDE_POS_H), a
        ld (ix + CH_SLIDE_POS_L), 0
ENDIF
        ld hl, note_period_table
        ld a, c
        ADD_HL_A
        ld d, (hl)  ; MSB (coarse)
        inc l  ; note_period_table is 2-aligned
        ld e, (hl)  ; LSB (fine)
IF MUSIC_USE_PORTAMENTO = 1
update_sound_PLAY_INSTRUMENT_period_ready:
ENDIF
IF _MUSIC_USE_BASE_PERIOD = 1
        ld (ix + CH_BASE_PERIOD_L), e
        ld (ix + CH_BASE_PERIOD_H), d
        ld h, d
        ld l, e  ; hl = base period
IF MUSIC_USE_PITCH_ENV = 1
        ld a, (ix + CH_PITCH_PTR_H)
        or a
        jr z, update_sound_PLAY_INSTRUMENT_no_pitch0
        set CH_FLAG_PITCH_BIT, (ix + CH_ACTIVE)
        ld d, a
        ld e, (ix + CH_PITCH_PTR_L)
        ld a, (de)  ; tick 0 is always a data byte
        inc de
        ld (ix + CH_PITCH_PTR_L), e
        ld (ix + CH_PITCH_PTR_H), d
        xor PITCH_OFFSET_BIAS
IF _MUSIC_USE_PITCH_CACHE = 1
        ld (ix + CH_PITCH_OFF), a
        jr update_sound_PLAY_INSTRUMENT_pitch0_done
update_sound_PLAY_INSTRUMENT_no_pitch0:
        ld (ix + CH_PITCH_OFF), 0
update_sound_PLAY_INSTRUMENT_pitch0_done:
ELSE
        jr update_sound_PLAY_INSTRUMENT_pitch0_done
update_sound_PLAY_INSTRUMENT_no_pitch0:
        xor a
update_sound_PLAY_INSTRUMENT_pitch0_done:
ENDIF
ENDIF
        call apply_and_store_period_ch
ELSE
        call write_psg_ch_period
ENDIF
IF MUSIC_USE_MIXER_ENV = 1
        ld d, (ix + CH_MIXER_PTR_H)
        ld a, d
        or a
        jr z, update_sound_PLAY_INSTRUMENT_mixer_tone
        set CH_FLAG_MIXER_BIT, (ix + CH_ACTIVE)
        ld e, (ix + CH_MIXER_PTR_L)
        ld a, (de)  ; tick 0 is always a data byte
        inc de
        ld (ix + CH_MIXER_PTR_L), e
        ld (ix + CH_MIXER_PTR_H), d
        jr update_sound_PLAY_INSTRUMENT_mixer_apply
update_sound_PLAY_INSTRUMENT_mixer_tone:
        ld a, MIXER_BYTE_TONE
update_sound_PLAY_INSTRUMENT_mixer_apply:
        call apply_mixer_step_ch
ENDIF
        ; Read tick-0 volume, store next ptr, apply attenuation, write PSG_registers[8+b]:
        ld e, (ix + CH_ENV_PTR_L)
        ld d, (ix + CH_ENV_PTR_H)
        ld a, (de)  ; tick 0 is always a data byte
        inc de
        ld (ix + CH_ENV_PTR_L), e
        ld (ix + CH_ENV_PTR_H), d
        call write_psg_ch_vol
IF MUSIC_USE_HW_ENV = 1
        ld a, (ix + CH_HW_ENV_SHAPE)
        inc a
        jr z, update_sound_PLAY_INSTRUMENT_done_hw
        set CH_FLAG_HW_ENV_BIT, (ix + CH_ACTIVE)
IF MUSIC_USE_HW_ENV_OFFSET = 1
        ld d, (ix + CH_HW_ENV_OFF_PTR_H)
        ld a, d
        or a
        jr z, update_sound_PLAY_INSTRUMENT_no_hwoff0
        ld e, (ix + CH_HW_ENV_OFF_PTR_L)
        ld a, (de)  ; tick 0 is always a data byte
        inc de
        ld (ix + CH_HW_ENV_OFF_PTR_L), e
        ld (ix + CH_HW_ENV_OFF_PTR_H), d
        xor PITCH_OFFSET_BIAS
        jr update_sound_PLAY_INSTRUMENT_hwoff0_set
update_sound_PLAY_INSTRUMENT_no_hwoff0:
        xor a
update_sound_PLAY_INSTRUMENT_hwoff0_set:
        ld (ix + CH_HW_ENV_OFF_CUR), a
ENDIF
        call update_hw_env_ch_checked
update_sound_PLAY_INSTRUMENT_done_hw:
ENDIF
update_sound_PLAY_INSTRUMENT_exit:
    pop ix
    pop hl
    jp update_sound_internal_loop

update_sound_PLAY_INSTRUMENT_IGNORE:
    inc hl
    jp update_sound_internal_loop


;-----------------------------------------------
; Direct PSG register write macro (used only for silence/init; runtime uses flush_PSG_registers)
; input:
; - a = PSG register
; - e = value
PSG_REGS: equ #a0
PSG_DATA: equ #a1
fast_WRTPSG_macro: macro
    out (PSG_REGS), a
    ld a, e
    out (PSG_DATA), a
endm
