/* Sampling Mode (SP1200 / S900) - assembly source sections (Classic and XL).
 * Source only: no firmware, no original bytes, no build recipe. Sections of one feature are
 * not independent firmware patches; native hooks, placement and relocation must be supplied
 * separately for the exact target image. Each source file is preceded by a marker comment
 * with its file name; .include directives are replaced in place by the included file.
 * Where a table of original bytes was needed to verify a target image it is omitted here.
 */
/* ======== MPC2000 Classic (OS 1.72) ======== */
/* ---- lofi_window.S ---- */
/* Classic — LO-FI WINDOW ("Sampling Mode") for samples RECORDED on the MPC.
 *
 * RECORD screen (SHIFT+4) stays native.  OPEN WINDOW with the cursor on the native "Mode:" field
 * (MONO L / MONO R / STEREO, cursor field 1) opens the window "Sampling Mode" (same frame, title and
 * soft-key style as the INPUT THRU window, which opens from "Monitor:"):
 *        Preset:OFF               OFF | SP1200 | S900 (DATA / +/-)
 *   Sample Rate:44100Hz           8000..44100; editable only when Preset is not OFF
 *   F2 BACK (discard)   F5 DO IT (commit)   cursor up/down between the lines; OPEN WINDOW = BACK
 * Changing Preset sets the rate: OFF 44100, SP1200 26040, S900 30000.  The rate field is the
 * native word editor: DATA wheel +/-100 Hz (digit cursor on the hundreds), digits + ENTER, clamped.
 * Committed state lives until power-off (cold boot: OFF / 44100), not saved.
 *
 * Processing (same safe point as , 3000:7741): after every finished recording, before KEEP or
 * RETRY, when the committed Preset is not OFF; native "processing..." meanwhile; header unchanged.
 *   SP1200: sample-and-hold at R on the 44.1 kHz grid (R = 26040 is bit-identical to ) and
 *           12-bit truncation;
 *   S900:   +4 dB cubic soft clip (table), 4th-order Butterworth low-pass fc = 0.45 R
 *           (coefficients interpolated from a 500 Hz grid), 12-bit rounding.
 *   Exact definitions: model.py (bit-exact reference, selftest over R).
 *
 * Own segment MODULE_CS (layout.inc; 6020, linear 0x60200).  No boot stage.  SYS patches:
 *   3B7C:7DB8  (native RECORD OPEN WINDOW handler 7DB2, after DS = 491A): jmp far lw_open
 *   3000:7741  (end of recording, call 3B7C:0610): call far lofi_finalize
 */
.intel_syntax noprefix
.code16
.arch i186
.text
/* .include "layout.inc" inlined from layout.inc */
/* ---- layout.inc ---- */
.equ MODULE_CS,0x6020

/* ---- end layout.inc ---- */
.global module_start, lw_open, lw_setup, lw_up, lw_down, lw_back, lw_doit, lw_draw, lw_preset_cb
.global lofi_finalize, lofi_job, lofi_process, lofi_channel, s900_coefs, s900_word, sat14, code_end
.global c_preset, c_rate, d_preset, d_rate, w_line, w_events, w_leave, w_list, preset_text
.global lf_count, lf_status, lf_handle, lf_base, lf_alloc, lf_len, lf_stereo, lf_words, lf_mode
.global lf_rate, lf_take, lf_acc, lf_held, ch_addr, ch_left, ch_n, lf_planes
.global s9_coef, s9_sign, s9_s0, s9_s1, s9_s2, s9_u0, s9_u1, s9_u2, s9_z1, s9_z2
.global sc_table, coef_table, buf, module_end

.macro fcall seg, ip
    .byte 0x9a
    .word \ip, \seg
.endm
.macro fjmp seg, ip
    .byte 0xea
    .word \ip, \seg
.endm

/* SYS DS 491A */
.equ SYS_DS,      0x491a
.equ D_FIELD,     0x2dda                 /* RECORD cursor field, 1 = Mode */
.equ D_REC_STATE, 0x9d2e                 /* 0 = idle RECORD screen */
.equ D_LEAVE_PTR, 0x2e7a                 /* RECORD event 34h pointer (INPUT THRU replaces it at boot) */
.equ D_DIGIT,     0x8caa                 /* native editor digit position (step 10^n) */
.equ D_MSG_PTR,   0x305e
.equ D_MSG_HIDE,  0x2e33
.equ D_POOL,      0x5184
.equ D_POOL_HEAD, 0x56a2
.equ POOL_COUNT,  130
/* window layout */
.equ VAL_X,       112                    /* values; colons of both labels end here */
.equ Y_PRESET,    22
.equ Y_RATE,      35
.equ RATE_MIN,    8000
.equ RATE_MAX,    44100
/* S900 coefficient grid */
.equ GRID0,       8000
.equ GRID_STEP,   500
.equ BLOCK,       16
.equ Q_MASK,      0xfff0

module_start:

/* ===== 3B7C:7DB8 jmp far (was: push cx; push 3030h; call 3000:1EDE...).  Native RECORD
 * OPEN WINDOW handler 3B7C:7DB2 (also reached from INPUT THRU for fields other than Monitor).
 * DS = CX = 491A, caller DS pushed.  Cursor on Mode and RECORD idle: our window. */
lw_open:
    cmp byte ptr [D_FIELD], 1
    jne .Lopen_native
    cmp byte ptr [D_REC_STATE], 0
    jne .Lopen_native
    mov al, cs:[c_preset-module_start]
    mov cs:[d_preset-module_start], al
    mov ax, cs:[c_rate-module_start]
    mov cs:[d_rate-module_start], ax
    mov byte ptr cs:[w_line-module_start], 0
    mov ax, [D_LEAVE_PTR]                /* MAIN etc.: same exit handler as the RECORD screen */
    mov cs:[w_leave-module_start], ax
    mov ax, [D_LEAVE_PTR+2]
    mov cs:[w_leave-module_start+2], ax
    push cs
    push offset w_events-module_start
    fcall 0x3000, 0x1ede                 /* bind (01 = reset all events first) */
    call lw_setup
    fjmp 0x3b7c, 0x7dc1                  /* native: pop ds; retf */
.Lopen_native:
    push cx
    push 0x3030
    fcall 0x3000, 0x1ede                 /* native "Sound memory" window */
    fjmp 0x3b7c, 0x7dc1

/* Bind the native editor of the current line.  DS = 491A. */
lw_setup:
    cmp byte ptr cs:[w_line-module_start], 0
    jne .Lsetup_rate
    push cs
    push offset d_preset-module_start
    push 2                               /* max */
    push VAL_X
    push Y_PRESET
    push 7                               /* 6 characters highlighted */
    push cs
    push offset lw_preset_cb-module_start
    fcall 0x3b7c, 0x3878
    ret
.Lsetup_rate:
    push cs
    push offset d_rate-module_start
    push RATE_MIN
    push RATE_MAX
    push 5                               /* digits */
    push VAL_X
    push Y_RATE
    push 0                               /* default highlight */
    push 0
    push 0                               /* no change callback */
    push 0
    fcall 0x3b7c, 0x32c8                 /* native unsigned word editor (as "Time:") */
    mov byte ptr [D_DIGIT], 2            /* DATA wheel steps 100 Hz */
    ret

/* Editor change callback of Preset (far, from 3B7C:2EC8): rate := preset default. */
lw_preset_cb:
    push ax
    push bx
    xor bx, bx
    mov bl, cs:[d_preset-module_start]
    cmp bl, 2
    jbe .Lcb_ok
    xor bl, bl
.Lcb_ok:
    shl bx, 1
    mov ax, cs:[bx+default_rate-module_start]
    mov cs:[d_rate-module_start], ax
    pop bx
    pop ax
    retf

/* Window events (far).  Cursor up / down between the lines; Sample Rate only when Preset != OFF. */
lw_up:
    push ds
    push SYS_DS
    pop ds
    cmp byte ptr cs:[w_line-module_start], 0
    je .Lkey_done
    mov byte ptr cs:[w_line-module_start], 0
    jmp .Lkey_setup
lw_down:
    push ds
    push SYS_DS
    pop ds
    cmp byte ptr cs:[w_line-module_start], 0
    jne .Lkey_done
    cmp byte ptr cs:[d_preset-module_start], 0
    je .Lkey_done
    mov byte ptr cs:[w_line-module_start], 1
.Lkey_setup:
    pusha
    push es
    call lw_setup
    pop es
    popa
.Lkey_done:
    pop ds
    retf

/* F5 DO IT: commit.  F2 BACK / OPEN WINDOW: discard.  Both close through native 3000:776E
 * (window close: RECORD screen redraw 761C), like the INPUT THRU and Sound memory windows. */
lw_doit:
    push ax
    mov al, cs:[d_preset-module_start]
    mov cs:[c_preset-module_start], al
    mov ax, cs:[d_rate-module_start]
    cmp byte ptr cs:[c_preset-module_start], 0
    jne .Ldoit_rate
    mov ax, RATE_MAX
.Ldoit_rate:
    mov cs:[c_rate-module_start], ax
    pop ax
lw_back:
    fjmp 0x3000, 0x776e

/* Event 32h (redraw, every main-loop pass): frame, labels, values, native highlight. */
lw_draw:
    push ds
    push SYS_DS
    pop ds
    pusha
    push es
    push cs
    push offset w_list-module_start
    fcall 0x3000, 0x1e0e
    push VAL_X
    push Y_PRESET
    push cs
    xor ax, ax
    mov al, cs:[d_preset-module_start]
    cmp al, 2
    jbe .Ldraw_ok
    xor al, al
.Ldraw_ok:
    shl ax, 3
    add ax, offset preset_text-module_start
    push ax
    fcall 0x3b7c, 0x016a
    push VAL_X
    push Y_RATE
    push 0
    push word ptr cs:[d_rate-module_start]
    push 5
    fcall 0x3b7c, 0x01e0                 /* number, 5 digits (as Pre-rec / Free memory) */
    fcall 0x3b7c, 0x2df0                 /* native inverse highlight of the active field */
    pop es
    popa
    pop ds
    retf

/* ===== 3000:7741 call far (was call 3B7C:0610), end of a recording (3000:7722).
 * BP = frame of 7722, sound struct at SS:BP-36h.  DS = 491A. */
lofi_finalize:
    cmp byte ptr cs:[c_preset-module_start], 0
    je .Lfin_native
    pusha
    push es
    push ss
    pop es
    lea si, [bp-0x36]
    mov ax, es:[si+0x30]
    mov cs:[lf_handle-module_start], ax
    mov ax, es:[si+0x1c]
    mov cs:[lf_len-module_start], ax
    mov ax, es:[si+0x1e]
    mov cs:[lf_len-module_start+2], ax
    mov al, es:[si+0x13]
    mov cs:[lf_stereo-module_start], al
    call lofi_job
    pop es
    popa
.Lfin_native:
    fjmp 0x3b7c, 0x0610                  /* native, returns to 3000:7746 */

/* Native "processing..." around the conversion.  DS = 491A.  Clobbers all general registers. */
lofi_job:
    mov al, cs:[c_preset-module_start]
    mov cs:[lf_mode-module_start], al
    mov ax, cs:[c_rate-module_start]
    cmp ax, RATE_MIN                     /* defensive clamp, the editor already clamps */
    jae .Ljob_min
    mov ax, RATE_MIN
.Ljob_min:
    cmp ax, RATE_MAX
    jbe .Ljob_max
    mov ax, RATE_MAX
.Ljob_max:
    mov cs:[lf_rate-module_start], ax
    mov bx, RATE_MAX
    sub bx, ax
    mov cs:[lf_take-module_start], bx
    call s900_coefs
    push word ptr [D_MSG_PTR+2]
    push word ptr [D_MSG_PTR]
    fcall 0x3000, 0x1e0e
    call lofi_process
    push ds
    push D_MSG_HIDE
    fcall 0x3000, 0x1e0e
    ret

/* S900 coefficients for lf_rate: c = T[i] + trunc((T[i+1] - T[i]) * f / 500). */
s900_coefs:
    push ds
    push cs
    pop ds
    mov ax, [lf_rate-module_start]
    sub ax, GRID0
    xor dx, dx
    mov bx, GRID_STEP
    div bx                               /* AX = i (0..72), DX = f (0..499) */
    mov cx, dx
    imul si, ax, 12
    add si, offset coef_table-module_start
    mov di, offset s9_coef-module_start
    mov bp, 6
.Lcoef_next:
    mov ax, [si+12]
    sub ax, [si]
    imul cx                              /* DX:AX = d * f */
    idiv bx                              /* AX = trunc(d * f / 500) */
    add ax, [si]
    mov [di], ax
    add si, 2
    add di, 2
    dec bp
    jnz .Lcoef_next
    pop ds
    ret

/* DS = 491A.  lf_status: 1 done, 2 handle not live, 3 empty (as ). */
lofi_process:
    mov word ptr cs:[lf_planes-module_start], 0
    mov ax, cs:[lf_handle-module_start]
    cmp ax, POOL_COUNT
    jae .Lproc_bad
    mov bx, [D_POOL_HEAD]
    mov cx, POOL_COUNT
.Lproc_find:
    cmp bx, POOL_COUNT
    jae .Lproc_bad
    cmp bx, ax
    je .Lproc_found
    imul di, bx, 10
    mov bx, [di+D_POOL+8]
    loop .Lproc_find
.Lproc_bad:
    mov word ptr cs:[lf_status-module_start], 2
    ret
.Lproc_found:
    imul di, ax, 10
    mov ax, [di+D_POOL]
    mov cs:[lf_base-module_start], ax
    mov ax, [di+D_POOL+2]
    mov cs:[lf_base-module_start+2], ax
    mov ax, [di+D_POOL+4]
    mov cs:[lf_alloc-module_start], ax
    mov ax, [di+D_POOL+6]
    mov cs:[lf_alloc-module_start+2], ax
    mov ax, cs:[lf_len-module_start]
    or ax, cs:[lf_len-module_start+2]
    jnz .Lproc_left
    mov word ptr cs:[lf_status-module_start], 3
    ret
.Lproc_left:
    mov ax, cs:[lf_base-module_start]
    mov dx, cs:[lf_base-module_start+2]
    mov bx, cs:[lf_len-module_start]
    mov cx, cs:[lf_len-module_start+2]
    call lofi_plane
    cmp byte ptr cs:[lf_stereo-module_start], 1
    jne .Lproc_done
    mov ax, cs:[lf_len-module_start]
    mov dx, cs:[lf_len-module_start+2]
    add ax, 15
    adc dx, 0
    and al, 0xf0
    mov bx, cs:[lf_alloc-module_start]
    mov cx, cs:[lf_alloc-module_start+2]
    sub bx, ax
    sbb cx, dx
    jc .Lproc_done
    mov si, bx
    or si, cx
    jz .Lproc_done
    add ax, cs:[lf_base-module_start]
    adc dx, cs:[lf_base-module_start+2]
    mov bx, cs:[lf_len-module_start]
    mov cx, cs:[lf_len-module_start+2]
    call lofi_plane_limit
.Lproc_done:
    mov word ptr cs:[lf_status-module_start], 1
    inc word ptr cs:[lf_count-module_start]
    ret

lofi_plane:
    push ax
    push dx
    mov ax, cs:[lf_alloc-module_start]
    mov dx, cs:[lf_alloc-module_start+2]
    call lofi_min
    pop dx
    pop ax
    jmp lofi_channel
lofi_plane_limit:
    push ax
    push dx
    push bx
    push cx
    mov bx, cs:[lf_base-module_start]
    mov cx, cs:[lf_base-module_start+2]
    add bx, cs:[lf_alloc-module_start]
    adc cx, cs:[lf_alloc-module_start+2]
    sub bx, ax
    sbb cx, dx
    mov ax, bx
    mov dx, cx
    pop cx
    pop bx
    call lofi_min
    pop dx
    pop ax
    jmp lofi_channel

lofi_min:
    cmp cx, dx
    jb .Lmin_keep
    ja .Lmin_take
    cmp bx, ax
    jbe .Lmin_keep
.Lmin_take:
    mov bx, ax
    mov cx, dx
.Lmin_keep:
    ret

/* DX:AX = wave word address, CX:BX = words.  One plane; state reset per plane. */
lofi_channel:
    mov cs:[ch_addr-module_start], ax
    mov cs:[ch_addr-module_start+2], dx
    mov cs:[ch_left-module_start], bx
    mov cs:[ch_left-module_start+2], cx
    mov ax, cs:[lf_take-module_start]
    mov cs:[lf_acc-module_start], ax     /* acc = take: the first word is taken */
    mov word ptr cs:[lf_held-module_start], 0
    inc word ptr cs:[lf_planes-module_start]
    push ds
    push cs
    pop ds                               /* DS = CS for the buffer and state */
    push es
    push cs
    pop es
    mov di, offset s9_s0-module_start
    mov cx, 8                            /* s0 s1 s2 u0 u1 u2 z1 z2 */
    xor ax, ax
    cld
    rep stosw
    pop es
.Lch_next:
    mov ax, [ch_left-module_start]
    mov dx, [ch_left-module_start+2]
    mov cx, ax
    or cx, dx
    jz .Lch_done
    mov cx, BLOCK
    test dx, dx
    jnz .Lch_size
    cmp ax, cx
    jae .Lch_size
    mov cx, ax
.Lch_size:
    mov [ch_n-module_start], cx
    les di, dword ptr [ch_addr-module_start]
    mov si, offset buf-module_start
    mov dx, 0x1000
    pushf
    cli
    fcall 0x3000, 0x04c2
    popf
    mov si, offset buf-module_start
    mov cx, [ch_n-module_start]
    cmp byte ptr [lf_mode-module_start], 2
    je .Lch_s900
    /* SP1200: S&H at R + 12-bit truncation (loop, constants from lf_take / lf_rate) */
    mov bp, [lf_acc-module_start]
    mov dx, [lf_held-module_start]
    mov bx, [lf_take-module_start]
    mov di, [lf_rate-module_start]
.Lch_word:
    cmp bp, bx
    jb .Lch_hold
    sub bp, bx
    mov dx, [si]
    and dx, Q_MASK
    jmp .Lch_store
.Lch_hold:
    add bp, di
.Lch_store:
    mov [si], dx
    add si, 2
    loop .Lch_word
    mov [lf_acc-module_start], bp
    mov [lf_held-module_start], dx
    jmp .Lch_write
.Lch_s900:
    mov ax, [si]
    call s900_word
    mov [si], ax
    add si, 2
    loop .Lch_s900
.Lch_write:
    mov cx, [ch_n-module_start]
    les di, dword ptr [ch_addr-module_start]
    mov si, offset buf-module_start
    mov dx, 0x1000
    pushf
    cli
    fcall 0x3000, 0x04c8
    popf
    mov ax, [ch_n-module_start]
    add [ch_addr-module_start], ax
    adc word ptr [ch_addr-module_start+2], 0
    sub [ch_left-module_start], ax
    sbb word ptr [ch_left-module_start+2], 0
    add [lf_words-module_start], ax
    adc word ptr [lf_words-module_start+2], 0
    jmp .Lch_next
.Lch_done:
    pop ds
    ret

/* S900, one word.  DS = CS.  AX = input -> AX = output (multiple of 16).
 * Clobbers BX, DX, DI, BP; SI and CX preserved.  Half-scale signals inside. */
s900_word:
    cwd
    mov [s9_sign-module_start], dx
    xor ax, dx
    sub ax, dx                           /* |x|, 0..8000h */
    mov bx, ax
    shr bx, 7
    shl bx, 1
    and ax, 127
    mov dx, [bx+sc_table-module_start+2]
    mov bx, [bx+sc_table-module_start]
    sub dx, bx                           /* table step 0..255 (model.py checks) */
    mul dl
    shr ax, 7
    add ax, bx
    mov dx, [s9_sign-module_start]
    xor ax, dx
    sub ax, dx                           /* s */
    mov [s9_s0-module_start], ax
    /* biquad 1: acc = B10 (s + s2) + 2 B10 s1 - A11 u1 - A12 u2 */
    add ax, [s9_s2-module_start]
    imul word ptr [s9_coef-module_start]
    mov bp, ax
    mov di, dx
    mov ax, [s9_s1-module_start]
    shl ax, 1                            /* 2 s1: |s1| <= 14746, no overflow */
    imul word ptr [s9_coef-module_start]
    add bp, ax
    adc di, dx
    mov ax, [s9_u1-module_start]
    imul word ptr [s9_coef-module_start+2]
    sub bp, ax
    sbb di, dx
    mov ax, [s9_u2-module_start]
    imul word ptr [s9_coef-module_start+4]
    sub bp, ax
    sbb di, dx
    call sat14
    mov [s9_u0-module_start], ax
    /* biquad 2: acc = B20 (u + u2) + 2 B20 u1 - A21 z1 - A22 z2 */
    add ax, [s9_u2-module_start]
    imul word ptr [s9_coef-module_start+6]
    mov bp, ax
    mov di, dx
    mov ax, [s9_u1-module_start]
    imul word ptr [s9_coef-module_start+6]
    add bp, ax
    adc di, dx
    add bp, ax                           /* + B20 u1 a second time = 2 B20 u1 (|u1| may be 16384) */
    adc di, dx
    mov ax, [s9_z1-module_start]
    imul word ptr [s9_coef-module_start+8]
    sub bp, ax
    sbb di, dx
    mov ax, [s9_z2-module_start]
    imul word ptr [s9_coef-module_start+10]
    sub bp, ax
    sbb di, dx
    call sat14
    mov dx, [s9_z1-module_start]
    mov [s9_z2-module_start], dx
    mov [s9_z1-module_start], ax
    mov dx, [s9_u1-module_start]
    mov [s9_u2-module_start], dx
    mov dx, [s9_u0-module_start]
    mov [s9_u1-module_start], dx
    mov dx, [s9_s1-module_start]
    mov [s9_s2-module_start], dx
    mov dx, [s9_s0-module_start]
    mov [s9_s1-module_start], dx
    add ax, 4
    and ax, 0xfff8
    cmp ax, 16376
    jle .Ls9_q
    mov ax, 16376
.Ls9_q:
    shl ax, 1
    ret

/* DI:BP = acc -> AX = clamp(floor((acc + 8192) / 16384), -16384, 16383) */
sat14:
    add bp, 8192
    adc di, 0
    cmp di, 4096
    jge .Lsat_pos
    cmp di, -4096
    jl .Lsat_neg
    mov ax, bp
    shr ax, 14
    shl di, 2
    or ax, di
    ret
.Lsat_pos:
    mov ax, 16383
    ret
.Lsat_neg:
    mov ax, -16384
    ret

code_end:
/* window: event table (code, far handler), patched 34h at open */
.balign 2, 0
w_events:
    .byte 0x01
    .word 0, 0
    .byte 0x03                           /* F2 BACK */
    .word lw_back-module_start, MODULE_CS
    .byte 0x06                           /* F5 DO IT */
    .word lw_doit-module_start, MODULE_CS
    .byte 0x15                           /* OPEN WINDOW = BACK */
    .word lw_back-module_start, MODULE_CS
    .byte 0x18                           /* cursor up */
    .word lw_up-module_start, MODULE_CS
    .byte 0x19                           /* cursor down */
    .word lw_down-module_start, MODULE_CS
    .byte 0x32                           /* redraw */
    .word lw_draw-module_start, MODULE_CS
    .byte 0x34                           /* leave (MAIN ...): RECORD's handler, copied at open */
w_leave:
    .word 0x7524, 0x3000
    .byte 0
    .word 0, 0
/* window: draw list (INT 2E, as the INPUT THRU window) */
w_list:
    .byte 0x22, 12, 2, 224, 58
    .asciz "Sampling Mode"
    .byte 2
    .byte 7, VAL_X-42, Y_PRESET
    .asciz "Preset:"
    .byte 7, VAL_X-72, Y_RATE
    .asciz "Sample Rate:"
    .byte 7, VAL_X+30, Y_RATE
    .asciz "Hz"
    .byte 0x1a, 2, 1
    .asciz "BACK"
    .byte 0x1a, 5, 1
    .asciz "DO IT"
    .byte 0
preset_text:
    .asciz "OFF   "
    .byte 0
    .asciz "SP1200"
    .byte 0
    .asciz "S900  "
    .byte 0
.balign 2, 0
default_rate:
    .word 44100, 26040, 30000
c_preset:  .byte 0                       /* committed: 0 OFF (cold boot), 1 SP1200, 2 S900 */
d_preset:  .byte 0                       /* window draft */
c_rate:    .word 44100                   /* committed Sample Rate */
d_rate:    .word 44100
w_line:    .byte 0                       /* 0 Preset, 1 Sample Rate */
lf_mode:   .byte 0                       /* mode of the running job */
lf_rate:   .word 0
lf_take:   .word 0                       /* 44100 - R */
lf_count:  .word 0                       /* sounds converted */
lf_status: .word 0                       /* last: 1 done, 2 handle not live, 3 empty */
lf_handle: .word 0
lf_planes: .word 0
lf_base:   .long 0
lf_alloc:  .long 0
lf_len:    .long 0
lf_words:  .long 0
lf_stereo: .byte 0
           .byte 0
lf_acc:    .word 0
lf_held:   .word 0
ch_n:      .word 0
ch_addr:   .long 0
ch_left:   .long 0
s9_coef:   .word 0, 0, 0, 0, 0, 0        /* B10 A11 A12 B20 A21 A22 for lf_rate */
s9_sign:   .word 0
s9_s0:     .word 0                       /* the 8 state words are cleared per plane */
s9_s1:     .word 0
s9_s2:     .word 0
s9_u0:     .word 0
s9_u1:     .word 0
s9_u2:     .word 0
s9_z1:     .word 0
s9_z2:     .word 0
sc_table:
/* .include "s900_table.inc" inlined from s900_table.inc */
/* ---- s900_table.inc ---- */
/* generated by lofi_window/model.py: S900 soft-clip table, half scale (do not edit) */
    .word 0, 101, 203, 304, 406, 507, 608, 710, 811, 912, 1014, 1115
    .word 1216, 1317, 1418, 1519, 1620, 1721, 1822, 1922, 2023, 2124, 2224, 2324
    .word 2425, 2525, 2625, 2725, 2825, 2924, 3024, 3123, 3223, 3322, 3421, 3520
    .word 3618, 3717, 3815, 3914, 4012, 4110, 4208, 4305, 4402, 4500, 4597, 4694
    .word 4790, 4887, 4983, 5079, 5175, 5270, 5365, 5461, 5555, 5650, 5744, 5839
    .word 5932, 6026, 6119, 6212, 6305, 6398, 6490, 6582, 6674, 6765, 6856, 6947
    .word 7038, 7128, 7218, 7308, 7397, 7486, 7574, 7663, 7751, 7838, 7925, 8012
    .word 8099, 8185, 8271, 8356, 8442, 8526, 8611, 8695, 8778, 8861, 8944, 9026
    .word 9108, 9190, 9271, 9352, 9432, 9512, 9592, 9671, 9749, 9827, 9905, 9982
    .word 10059, 10135, 10211, 10287, 10362, 10436, 10510, 10583, 10656, 10729, 10801, 10872
    .word 10943, 11014, 11084, 11153, 11222, 11290, 11358, 11425, 11492, 11558, 11624, 11689
    .word 11754, 11818, 11881, 11944, 12006, 12068, 12129, 12190, 12249, 12309, 12367, 12426
    .word 12483, 12540, 12596, 12652, 12707, 12761, 12815, 12868, 12921, 12972, 13024, 13074
    .word 13124, 13173, 13222, 13270, 13317, 13363, 13409, 13454, 13499, 13542, 13585, 13628
    .word 13669, 13710, 13750, 13790, 13828, 13866, 13903, 13940, 13976, 14011, 14045, 14078
    .word 14111, 14143, 14174, 14204, 14234, 14263, 14291, 14318, 14345, 14370, 14395, 14419
    .word 14442, 14465, 14486, 14507, 14527, 14546, 14564, 14581, 14598, 14614, 14629, 14642
    .word 14656, 14668, 14679, 14690, 14699, 14708, 14716, 14723, 14729, 14734, 14738, 14741
    .word 14744, 14745, 14745, 14746, 14746, 14746, 14746, 14746, 14746, 14746, 14746, 14746
    .word 14746, 14746, 14746, 14746, 14746, 14746, 14746, 14746, 14746, 14746, 14746, 14746
    .word 14746, 14746, 14746, 14746, 14746, 14746, 14746, 14746, 14746, 14746, 14746, 14746
    .word 14746, 14746, 14746, 14746, 14746, 14746

/* ---- end s900_table.inc ---- */
coef_table:
/* .include "s900_coef.inc" inlined from s900_coef.inc */
/* ---- s900_coef.inc ---- */
/* generated by lofi_window/model.py: S900 Q14 biquads, R = 8000 + 500 i (do not edit) */
    .word 725, -19645, 6162, 887, -24037, 11203   /* 8000 Hz */
    .word 802, -18947, 5773, 990, -23383, 10960   /* 8500 Hz */
    .word 882, -18260, 5403, 1097, -22719, 10725   /* 9000 Hz */
    .word 964, -17582, 5053, 1209, -22048, 10498   /* 9500 Hz */
    .word 1048, -16914, 4721, 1324, -21370, 10281   /* 10000 Hz */
    .word 1134, -16255, 4407, 1443, -20684, 10072   /* 10500 Hz */
    .word 1222, -15605, 4110, 1566, -19992, 9871   /* 11000 Hz */
    .word 1312, -14963, 3829, 1692, -19294, 9679   /* 11500 Hz */
    .word 1405, -14329, 3563, 1822, -18590, 9494   /* 12000 Hz */
    .word 1498, -13702, 3312, 1955, -17881, 9318   /* 12500 Hz */
    .word 1594, -13082, 3075, 2092, -17167, 9150   /* 13000 Hz */
    .word 1692, -12469, 2852, 2231, -16448, 8990   /* 13500 Hz */
    .word 1791, -11862, 2642, 2374, -15726, 8838   /* 14000 Hz */
    .word 1892, -11261, 2444, 2520, -14999, 8693   /* 14500 Hz */
    .word 1994, -10665, 2258, 2668, -14269, 8556   /* 15000 Hz */
    .word 2098, -10075, 2084, 2819, -13535, 8427   /* 15500 Hz */
    .word 2204, -9490, 1922, 2973, -12798, 8305   /* 16000 Hz */
    .word 2311, -8909, 1770, 3129, -12059, 8190   /* 16500 Hz */
    .word 2420, -8332, 1629, 3287, -11317, 8083   /* 17000 Hz */
    .word 2531, -7759, 1499, 3449, -10572, 7983   /* 17500 Hz */
    .word 2643, -7190, 1378, 3612, -9826, 7890   /* 18000 Hz */
    .word 2757, -6624, 1268, 3778, -9077, 7804   /* 18500 Hz */
    .word 2872, -6061, 1167, 3946, -8327, 7725   /* 19000 Hz */
    .word 2989, -5502, 1075, 4116, -7574, 7654   /* 19500 Hz */
    .word 3108, -4944, 993, 4288, -6821, 7589   /* 20000 Hz */
    .word 3229, -4389, 920, 4462, -6066, 7531   /* 20500 Hz */
    .word 3351, -3836, 856, 4639, -5310, 7480   /* 21000 Hz */
    .word 3475, -3285, 800, 4817, -4553, 7436   /* 21500 Hz */
    .word 3601, -2735, 754, 4997, -3796, 7399   /* 22000 Hz */
    .word 3728, -2187, 716, 5179, -3037, 7369   /* 22500 Hz */
    .word 3858, -1639, 686, 5363, -2279, 7345   /* 23000 Hz */
    .word 3989, -1092, 665, 5548, -1519, 7328   /* 23500 Hz */
    .word 4123, -546, 652, 5736, -760, 7318   /* 24000 Hz */
    .word 4258, 0, 648, 5925, 0, 7315   /* 24500 Hz */
    .word 4396, 546, 652, 6115, 760, 7318   /* 25000 Hz */
    .word 4535, 1092, 665, 6308, 1519, 7328   /* 25500 Hz */
    .word 4677, 1639, 686, 6502, 2279, 7345   /* 26000 Hz */
    .word 4822, 2187, 716, 6698, 3037, 7369   /* 26500 Hz */
    .word 4968, 2735, 754, 6895, 3796, 7399   /* 27000 Hz */
    .word 5117, 3285, 800, 7093, 4553, 7436   /* 27500 Hz */
    .word 5269, 3836, 856, 7294, 5310, 7480   /* 28000 Hz */
    .word 5423, 4389, 920, 7495, 6066, 7531   /* 28500 Hz */
    .word 5580, 4944, 993, 7699, 6821, 7589   /* 29000 Hz */
    .word 5740, 5502, 1075, 7903, 7574, 7654   /* 29500 Hz */
    .word 5903, 6061, 1167, 8109, 8327, 7725   /* 30000 Hz */
    .word 6069, 6624, 1268, 8316, 9077, 7804   /* 30500 Hz */
    .word 6238, 7190, 1378, 8525, 9826, 7890   /* 31000 Hz */
    .word 6410, 7759, 1499, 8735, 10572, 7983   /* 31500 Hz */
    .word 6586, 8332, 1629, 8946, 11317, 8083   /* 32000 Hz */
    .word 6766, 8909, 1770, 9158, 12059, 8190   /* 32500 Hz */
    .word 6949, 9490, 1922, 9372, 12798, 8305   /* 33000 Hz */
    .word 7136, 10075, 2084, 9586, 13535, 8427   /* 33500 Hz */
    .word 7327, 10665, 2258, 9802, 14269, 8556   /* 34000 Hz */
    .word 7522, 11261, 2444, 10019, 14999, 8693   /* 34500 Hz */
    .word 7722, 11862, 2642, 10237, 15726, 8838   /* 35000 Hz */
    .word 7926, 12469, 2852, 10456, 16448, 8990   /* 35500 Hz */
    .word 8135, 13082, 3075, 10675, 17167, 9150   /* 36000 Hz */
    .word 8350, 13702, 3312, 10896, 17881, 9318   /* 36500 Hz */
    .word 8569, 14329, 3563, 11117, 18590, 9494   /* 37000 Hz */
    .word 8794, 14963, 3829, 11339, 19294, 9679   /* 37500 Hz */
    .word 9025, 15605, 4110, 11562, 19992, 9871   /* 38000 Hz */
    .word 9262, 16255, 4407, 11785, 20684, 10072   /* 38500 Hz */
    .word 9505, 16914, 4721, 12009, 21370, 10281   /* 39000 Hz */
    .word 9755, 17582, 5053, 12233, 22048, 10498   /* 39500 Hz */
    .word 10012, 18260, 5403, 12457, 22719, 10725   /* 40000 Hz */
    .word 10276, 18947, 5773, 12682, 23383, 10960   /* 40500 Hz */
    .word 10548, 19645, 6162, 12906, 24037, 11203   /* 41000 Hz */
    .word 10828, 20354, 6574, 13131, 24683, 11456   /* 41500 Hz */
    .word 11117, 21075, 7007, 13355, 25319, 11718   /* 42000 Hz */
    .word 11414, 21808, 7465, 13579, 25945, 11989   /* 42500 Hz */
    .word 11721, 22554, 7948, 13803, 26559, 12269   /* 43000 Hz */
    .word 12039, 23313, 8458, 14026, 27162, 12559   /* 43500 Hz */
    .word 12367, 24087, 8995, 14248, 27752, 12858   /* 44000 Hz */
    .word 12706, 24875, 9563, 14470, 28329, 13166   /* 44500 Hz */

/* ---- end s900_coef.inc ---- */
.balign 16, 0
buf:       .fill BLOCK*2, 1, 0           /* DMA host buffer, 16-byte aligned */
module_end:

/* ---- end lofi_window.S ---- */

/* ======== MPC2000XL (OS 1.20) ======== */
/* xl_sampling_mode: assembly unit 111. */
.if MOD_UNIT == 111
/* ---- lofi_window.S ---- */
/* MPC2000XL - module lofi_window ("Sampling Mode"), port of Classic .
 *
 * RECORD screen (SHIFT+4) stays native.  OPEN WINDOW with the cursor on the native "Mode:" field
 * (MONO L / MONO R / STEREO, field 1 = SYS DS:8B56) opens the window "Sampling Mode" (frame,
 * title and soft keys as the INPUT THRU window):
 *        Preset:OFF               OFF | SP1200 | S900 (DATA wheel / +/-)
 *   Sample Rate:44100Hz           8000..44100; editable only when Preset is not OFF
 *   F2 BACK (discard), F5 DO IT (commit), OPEN WINDOW = BACK, cursor up/down between the lines.
 * Changing Preset sets the rate: OFF 44100, SP1200 26040, S900 30000.  Sample Rate: DATA wheel
 * +/-100 Hz, digit keys + ENTER = exact value (clamped 8000..44100).  Committed state lives until
 * power-off (BIN image: OFF / 44100), not saved.  Other fields keep the native OPEN WINDOW
 * ("Sound memory"); "Monitor:" still opens INPUT THRU (its hook runs before this one).
 *
 * Processing after every finished recording (native 3E19:A890, record state 3: after the native
 * finalize 3E19:B69C, before the KEEP or RETRY screen 3E19:BA9C), foreground idle event, when the
 * committed Preset is not OFF.  Native "processing..." (35B0:2568) meanwhile.  Node header unchanged.
 *   SP1200: sample-and-hold at R on the 44.1 kHz grid + 12-bit truncation (bit-exact to Classic).
 *   S900:   +4 dB cubic soft clip (computed), 4th-order Butterworth low-pass fc = 0.45 R from a
 *           1 kHz coefficient grid, 12-bit rounding.  Exact definitions: model.py.
 *
 * Native hooks (checked by build_lofi_window.py):
 *   3E19:A947 (5 B, NOP / PUSH CS / CALL B94A "Sound memory") -> CALL FAR lw_open
 *   3E19:A890 (5 B, NOP / PUSH CS / CALL B69C record finalize) -> CALL FAR lofi_finalize
 * PCM: the lowest native transfer entries 35B0:0566 (read) / 35B0:056C (write) (INPUT THRU wraps
 * them), DS:SI = physical host buffer (bank:offset), ES:DI = wave word address, CX words,
 * DX = 1000h; the HPF write hook at 3E19:0034 is not used (the sound is new, no HPF cache).
 */
.intel_syntax noprefix
.code16
.arch i186
.text
.global module_start,module_end,code_end
.global lw_open,lw_bind,lw_draw,lw_up,lw_down,lw_inc,lw_dec,lw_digit,lw_enter,lw_doit,lw_close
.global lofi_finalize,lofi_channel,lofi_dma,s900_coefs,s900_word,sat14
.global c_preset,c_rate,d_preset,d_rate,w_line,t_len,t_val,lf_mode,lf_rate,lf_take,lf_count,lf_status
.global lf_len,lf_alloc,lf_base,lf_planes,ch_addr,ch_left,ch_n,lf_acc,lf_held
.global s9_coef,s9_sign,s9_s0,s9_s1,s9_s2,s9_u0,s9_u1,s9_u2,s9_z1,s9_z2,coef_table,buf
.global w_events,w_list,preset_text,default_rate

.macro fc seg,ip
 .byte 0x9a
 .word \ip,\seg
.endm
.macro fj seg,ip
 .byte 0xea
 .word \ip,\seg
.endm
.macro sys ip
 fc 0x3e19,\ip
.endm

.equ SYS_DS,0x582b
.equ D_FIELD,0x8b56                   /* RECORD cursor field, 1 = Mode */
.equ D_NODE,0x8b4a                    /* far ptr to the recorded sound node */
.equ N_BASE,0x0a                      /* node: PCM word address (dword) */
.equ N_ALLOC,0x0e                     /* node: words of both planes (dword) */
.equ N_STEREO,0x25
.equ N_LEN,0x2e                       /* node: words per plane (dword) */
.equ VAL_X,112
.equ Y_PRESET,22
.equ Y_RATE,35
.equ RATE_MIN,8000
.equ RATE_MAX,44100
.equ GRID0,8000
.equ GRID_STEP,1000
.equ BLOCK,16
.equ Q_MASK,0xfff0
.equ G2,51934
.equ HCLIP,22118
.equ CMAX,14746
.equ KCUBE,23973

module_start:

/* ===== 3E19:A947 CALL FAR (was PUSH CS / CALL B94A).  Native RECORD OPEN WINDOW after the
 * record cleanup A94E; DS = 582B.  Field Mode: our window, otherwise native "Sound memory". */
lw_open:
 cmp word ptr [D_FIELD],1
 je .Lopen
 fj 0x3e19,0xb94a
.Lopen:
 mov al,cs:[c_preset-module_start]
 mov cs:[d_preset-module_start],al
 mov ax,cs:[c_rate-module_start]
 mov cs:[d_rate-module_start],ax
 xor ax,ax
 mov cs:[w_line-module_start],al
 mov cs:[t_len-module_start],al
 push cs
 push offset w_events-module_start
 sys 0x0724
 add sp,4
lw_bind:
 int 0x96
 .word 0xb4,lw_dec-module_start,MOD_CS
 int 0x96
 .word 0xba,lw_inc-module_start,MOD_CS
 int 0x96
 .word 0x54,lw_enter-module_start,MOD_CS
 int 0xa0
 .word lw_digit-module_start,MOD_CS
 retf

/* Event 32h: frame, labels, soft keys (INT 2E list), values, inverse field. */
lw_draw:
 push cs
 push offset w_list-module_start
 sys 0x0662
 add sp,4
 xor bx,bx
 mov bl,cs:[d_preset-module_start]
 shl bx,3
 lea si,[bx+preset_text-module_start]
 mov dx,cs
 mov cx,Y_PRESET*256+VAL_X
 mov ah,6
 mov bl,5
 int 0x90
 mov ax,cs:[d_rate-module_start]
 cmp byte ptr cs:[t_len-module_start],0
 je .Ldraw_rate
 mov ax,cs:[t_val-module_start]
.Ldraw_rate:
 mov cx,Y_RATE*256+VAL_X
 mov bx,0x0508                        /* 5 digits, space padded */
 int 0x90
 mov cx,Y_PRESET*256+VAL_X
 mov al,37
 cmp byte ptr cs:[w_line-module_start],0
 je .Ldraw_hl
 mov ch,Y_RATE
 mov al,31
.Ldraw_hl:
 int 0xb0
 retf

/* Cursor up / down (events 18h / 19h); Sample Rate only when Preset != OFF. */
lw_up:
 mov byte ptr cs:[w_line-module_start],0
 jmp .Lno_typing
lw_down:
 cmp byte ptr cs:[d_preset-module_start],0
 je .Lno_typing
 mov byte ptr cs:[w_line-module_start],1
.Lno_typing:
 mov byte ptr cs:[t_len-module_start],0
 retf

/* DATA wheel (slots BAh / B4h, AX = detents).  Preset +-1 (sets the rate), rate +-100 Hz. */
lw_inc:
 mov dx,1
 jmp .Lwheel
lw_dec:
 mov dx,-1
.Lwheel:
 mov byte ptr cs:[t_len-module_start],0
 cmp byte ptr cs:[w_line-module_start],0
 jne .Lwheel_rate
 mov al,cs:[d_preset-module_start]
 add al,dl
 cmp al,2
 ja .Lwheel_done                      /* below 0 or above 2: unchanged */
 mov cs:[d_preset-module_start],al
 xor bx,bx
 mov bl,al
 shl bx,1
 mov ax,cs:[bx+default_rate-module_start]
 jmp .Lset_rate
.Lwheel_rate:
 or ax,ax
 jnz .Lwheel_n
 inc ax
.Lwheel_n:
 cmp ax,100
 jbe .Lwheel_mul
 mov ax,100
.Lwheel_mul:
 imul dx                              /* AX = +-detents */
 mov dx,100
 imul dx                              /* DX:AX = +-100 * detents */
 add ax,cs:[d_rate-module_start]
 adc dx,0                             /* unsigned rate + signed delta */
/* DX:AX = value (DX:AX may be signed 32 bit), clamp to 8000..44100 and store */
.Lclamp:
 or dx,dx
 js .Lclamp_min
 jnz .Lclamp_max
 cmp ax,RATE_MIN
 jb .Lclamp_min
 cmp ax,RATE_MAX
 jbe .Lset_rate
.Lclamp_max:
 mov ax,RATE_MAX
 jmp .Lset_rate
.Lclamp_min:
 mov ax,RATE_MIN
.Lset_rate:
 mov cs:[d_rate-module_start],ax
.Lwheel_done:
 retf

/* Digit keys (AX = 0..9): type up to 5 digits on the rate line; ENTER sets the exact value. */
lw_digit:
 cmp byte ptr cs:[w_line-module_start],0
 je .Lwheel_done
 cmp byte ptr cs:[t_len-module_start],5
 jae .Lwheel_done
 mov bx,ax
 mov ax,cs:[t_val-module_start]
 cmp byte ptr cs:[t_len-module_start],0
 jne .Ldigit_add
 xor ax,ax
.Ldigit_add:
 mov dx,10
 mul dx
 add ax,bx
 adc dx,0
 jz .Ldigit_store
 mov ax,0xffff                        /* > 65535: clamped at ENTER anyway */
.Ldigit_store:
 mov cs:[t_val-module_start],ax
 inc byte ptr cs:[t_len-module_start]
 retf
lw_enter:
 cmp byte ptr cs:[t_len-module_start],0
 je .Lwheel_done
 mov byte ptr cs:[t_len-module_start],0
 mov ax,cs:[t_val-module_start]
 xor dx,dx
 jmp .Lclamp

/* F5 DO IT: commit (OFF: rate 44100).  F2 BACK / OPEN WINDOW: discard.  Both close through the
 * native "Sound memory" close 3E19:B958 (re-enter RECORD, 3E19:A5F2). */
lw_doit:
 mov al,cs:[d_preset-module_start]
 mov cs:[c_preset-module_start],al
 mov ax,cs:[d_rate-module_start]
 cmp byte ptr cs:[c_preset-module_start],0
 jne .Ldoit_rate
 mov ax,RATE_MAX
.Ldoit_rate:
 mov cs:[c_rate-module_start],ax
lw_close:
 fj 0x3e19,0xb958

/* ===== 3E19:A890 CALL FAR (was PUSH CS / CALL B69C).  Record state 3, idle event, DS = 582B. */
lofi_finalize:
 sys 0xb69c                           /* native finalize: pre-record, layout, node +0E/+2E */
 cmp byte ptr cs:[c_preset-module_start],0
 je .Lfin_ret
 pusha
 push es
 mov al,cs:[c_preset-module_start]
 mov cs:[lf_mode-module_start],al
 mov ax,cs:[c_rate-module_start]
 cmp ax,RATE_MIN                      /* defensive clamp, the window already clamps */
 jae .Lfin_min
 mov ax,RATE_MIN
.Lfin_min:
 cmp ax,RATE_MAX
 jbe .Lfin_max
 mov ax,RATE_MAX
.Lfin_max:
 mov cs:[lf_rate-module_start],ax
 mov bx,RATE_MAX
 sub bx,ax
 mov cs:[lf_take-module_start],bx
 call s900_coefs
 push 0x3e19
 push 0x0012                          /* "..." */
 push 0x3e19
 push 0xe20a                          /* "processing" */
 fc 0x35b0,0x2568
 add sp,8
 int 0x8f                             /* show it now (LCD transfer) */
 .byte 1
 mov word ptr cs:[lf_status-module_start],2
 les bx,[D_NODE]
 mov ax,es
 or ax,bx
 jz .Lfin_done
 mov ax,es:[bx+N_LEN]
 mov dx,es:[bx+N_LEN+2]
 mov cs:[lf_len-module_start],ax
 mov cs:[lf_len-module_start+2],dx
 mov cx,ax
 or cx,dx
 jz .Lfin_empty
 mov cx,es:[bx+N_ALLOC]
 mov cs:[lf_alloc-module_start],cx
 mov cx,es:[bx+N_ALLOC+2]
 mov cs:[lf_alloc-module_start+2],cx
 cmp dx,cx                            /* L = min(L, allocation) */
 jb .Lfin_len
 ja .Lfin_cut
 cmp ax,cs:[lf_alloc-module_start]
 jbe .Lfin_len
.Lfin_cut:
 mov ax,cs:[lf_alloc-module_start]
 mov dx,cx
 mov cs:[lf_len-module_start],ax
 mov cs:[lf_len-module_start+2],dx
.Lfin_len:
 mov si,1
 cmp byte ptr es:[bx+N_STEREO],1
 jne .Lfin_planes
 shl ax,1                             /* stereo: 2 L must fit the node allocation */
 rcl dx,1
 jc .Lfin_planes
 cmp dx,cs:[lf_alloc-module_start+2]
 ja .Lfin_planes
 jb .Lfin_two
 cmp ax,cs:[lf_alloc-module_start]
 ja .Lfin_planes
.Lfin_two:
 inc si
.Lfin_planes:
 mov cs:[lf_planes-module_start],si
 mov ax,es:[bx+N_BASE]
 mov dx,es:[bx+N_BASE+2]
.Lfin_plane:
 mov cs:[lf_base-module_start],ax
 mov cs:[lf_base-module_start+2],dx
 call lofi_channel
 mov ax,cs:[lf_base-module_start]
 mov dx,cs:[lf_base-module_start+2]
 add ax,cs:[lf_len-module_start]
 adc dx,cs:[lf_len-module_start+2]
 dec word ptr cs:[lf_planes-module_start]
 jnz .Lfin_plane
 mov word ptr cs:[lf_status-module_start],1
 inc word ptr cs:[lf_count-module_start]
 jmp .Lfin_done
.Lfin_empty:
 mov word ptr cs:[lf_status-module_start],3
.Lfin_done:
 pop es
 popa
.Lfin_ret:
 retf

/* S900 coefficients for lf_rate: c = T[i] + trunc((T[i+1] - T[i]) * f / 1000). */
s900_coefs:
 push ds
 push cs
 pop ds
 mov ax,[lf_rate-module_start]
 sub ax,GRID0
 xor dx,dx
 mov bx,GRID_STEP
 div bx                               /* AX = i (0..36), DX = f (0..999) */
 mov cx,dx
 imul si,ax,12
 add si,offset coef_table-module_start
 mov di,offset s9_coef-module_start
 mov bp,6
.Lcoef_next:
 mov ax,[si+12]
 sub ax,[si]
 imul cx
 idiv bx
 add ax,[si]
 mov [di],ax
 add si,2
 add di,2
 dec bp
 jnz .Lcoef_next
 pop ds
 ret

/* One plane at lf_base, lf_len words; state reset per plane.  DS = 582B on entry/exit. */
lofi_channel:
 push ds
 push cs
 pop ds
 mov ax,[lf_base-module_start]
 mov [ch_addr-module_start],ax
 mov ax,[lf_base-module_start+2]
 mov [ch_addr-module_start+2],ax
 mov ax,[lf_len-module_start]
 mov [ch_left-module_start],ax
 mov ax,[lf_len-module_start+2]
 mov [ch_left-module_start+2],ax
 mov ax,[lf_take-module_start]
 mov [lf_acc-module_start],ax         /* acc = take: the first word is taken */
 xor ax,ax
 mov [lf_held-module_start],ax
 push cs
 pop es
 mov di,offset s9_s0-module_start
 mov cx,8
 cld
 rep stosw
.Lch_next:
 mov ax,[ch_left-module_start]
 mov dx,[ch_left-module_start+2]
 mov cx,ax
 or cx,dx
 jz .Lch_done
 mov cx,BLOCK
 or dx,dx
 jnz .Lch_size
 cmp ax,cx
 jae .Lch_size
 mov cx,ax
.Lch_size:
 mov [ch_n-module_start],cx
 mov bx,0x0566                        /* read wave -> buf */
 call lofi_dma
 mov si,offset buf-module_start
 mov cx,[ch_n-module_start]
 cmp byte ptr [lf_mode-module_start],2
 je .Lch_s900
 mov bp,[lf_acc-module_start]
 mov dx,[lf_held-module_start]
 mov bx,[lf_take-module_start]
 mov di,[lf_rate-module_start]
.Lch_word:
 cmp bp,bx
 jb .Lch_hold
 sub bp,bx
 mov dx,[si]
 and dx,Q_MASK
 jmp .Lch_store
.Lch_hold:
 add bp,di
.Lch_store:
 mov [si],dx
 add si,2
 loop .Lch_word
 mov [lf_acc-module_start],bp
 mov [lf_held-module_start],dx
 jmp .Lch_write
.Lch_s900:
 mov ax,[si]
 call s900_word
 mov [si],ax
 add si,2
 loop .Lch_s900
.Lch_write:
 mov bx,0x056c                        /* write buf -> wave */
 call lofi_dma
 mov ax,[ch_n-module_start]
 add [ch_addr-module_start],ax
 adc word ptr [ch_addr-module_start+2],0
 sub [ch_left-module_start],ax
 sbb word ptr [ch_left-module_start+2],0
 jmp .Lch_next
.Lch_done:
 pop ds
 ret

/* BX = 0566h read / 056Ch write; ch_addr, ch_n; DS = CS.  One 16-word transfer under CLI. */
lofi_dma:
 mov [dma_ip-module_start],bx
 les di,dword ptr [ch_addr-module_start]
 mov cx,[ch_n-module_start]
 mov si,offset buf-module_start+MOD_PHYS_LO
 mov dx,0x1000
 push ds
 push MOD_BANK
 pop ds                               /* DS:SI = physical host buffer */
 pushf
 cli
 .byte 0x2e,0xff,0x1e                 /* CALL FAR CS:[dma_ip] */
 .word dma_ip-module_start
 popf
 pop ds
 ret

/* S900, one word.  DS = CS.  AX = input -> AX = output (multiple of 16).
 * Clobbers BX, DX, DI, BP; SI and CX preserved.  Half-scale signals inside. */
s900_word:
 cwd
 mov [s9_sign-module_start],dx
 xor ax,dx
 sub ax,dx                            /* a = |x|, 0..8000h */
 mov dx,G2
 mul dx
 mov ax,dx                            /* h = (a G2) >> 16 */
 cmp ax,HCLIP
 jae .Ls9_clip
 mov bx,ax
 mul ax
 shl ax,1
 rcl dx,1
 shl ax,1
 rcl dx,1                             /* u = h^2 >> 14 */
 mov ax,dx
 mul bx                               /* w = (u h) >> 16 = DX */
 mov ax,KCUBE
 mul dx
 shl ax,1
 rcl dx,1                             /* (w K) >> 15 */
 mov ax,bx
 sub ax,dx
 cmp ax,CMAX
 jbe .Ls9_clipped
.Ls9_clip:
 mov ax,CMAX
.Ls9_clipped:
 mov dx,[s9_sign-module_start]
 xor ax,dx
 sub ax,dx                            /* s */
 mov [s9_s0-module_start],ax
 /* biquad 1: acc = B10 (s + s2) + 2 B10 s1 - A11 u1 - A12 u2 */
 add ax,[s9_s2-module_start]
 imul word ptr [s9_coef-module_start]
 mov bp,ax
 mov di,dx
 mov ax,[s9_s1-module_start]
 shl ax,1                             /* 2 s1: |s1| <= 14746 */
 imul word ptr [s9_coef-module_start]
 add bp,ax
 adc di,dx
 mov ax,[s9_u1-module_start]
 imul word ptr [s9_coef-module_start+2]
 sub bp,ax
 sbb di,dx
 mov ax,[s9_u2-module_start]
 imul word ptr [s9_coef-module_start+4]
 sub bp,ax
 sbb di,dx
 call sat14
 mov [s9_u0-module_start],ax
 /* biquad 2: acc = B20 (u + u2) + 2 B20 u1 - A21 z1 - A22 z2 */
 add ax,[s9_u2-module_start]
 imul word ptr [s9_coef-module_start+6]
 mov bp,ax
 mov di,dx
 mov ax,[s9_u1-module_start]
 imul word ptr [s9_coef-module_start+6]
 add bp,ax
 adc di,dx
 add bp,ax                            /* 2 B20 u1 (|u1| may be 16384) */
 adc di,dx
 mov ax,[s9_z1-module_start]
 imul word ptr [s9_coef-module_start+8]
 sub bp,ax
 sbb di,dx
 mov ax,[s9_z2-module_start]
 imul word ptr [s9_coef-module_start+10]
 sub bp,ax
 sbb di,dx
 call sat14
 mov dx,[s9_z1-module_start]
 mov [s9_z2-module_start],dx
 mov [s9_z1-module_start],ax
 mov dx,[s9_u1-module_start]
 mov [s9_u2-module_start],dx
 mov dx,[s9_u0-module_start]
 mov [s9_u1-module_start],dx
 mov dx,[s9_s1-module_start]
 mov [s9_s2-module_start],dx
 mov dx,[s9_s0-module_start]
 mov [s9_s1-module_start],dx
 add ax,4
 and ax,0xfff8
 cmp ax,16376
 jle .Ls9_q
 mov ax,16376
.Ls9_q:
 shl ax,1
 ret

/* DI:BP = acc -> AX = clamp(floor((acc + 8192) / 16384), -16384, 16383) */
sat14:
 add bp,8192
 adc di,0
 cmp di,4096
 jge .Lsat_pos
 cmp di,-4096
 jl .Lsat_neg
 mov ax,bp
 shr ax,14
 shl di,2
 or ax,di
 ret
.Lsat_pos:
 mov ax,16383
 ret
.Lsat_neg:
 mov ax,-16384
 ret

code_end:
/* window event table (INT 30 via 3E19:0724), as the INPUT THRU window */
w_events:
 .byte 1
 .word 0,0
 .byte 3                              /* F2 BACK */
 .word lw_close-module_start,MOD_CS
 .byte 6                              /* F5 DO IT */
 .word lw_doit-module_start,MOD_CS
 .byte 0x15                           /* OPEN WINDOW = BACK */
 .word lw_close-module_start,MOD_CS
 .byte 0x18                           /* cursor up */
 .word lw_up-module_start,MOD_CS
 .byte 0x19                           /* cursor down */
 .word lw_down-module_start,MOD_CS
 .byte 0x32                           /* redraw */
 .word lw_draw-module_start,MOD_CS
 .byte 0
 .word 0,0
/* window draw list (INT 2E via 3E19:0662), as the INPUT THRU window */
w_list:
 .byte 2,0x22,12,2,224,58
 .asciz "Sampling Mode"
 .byte 7,VAL_X-42,Y_PRESET
 .asciz "Preset:"
 .byte 7,VAL_X-72,Y_RATE
 .asciz "Sample Rate:"
 .byte 7,VAL_X+30,Y_RATE
 .asciz "Hz"
 .byte 0x1a,2,1
 .asciz "BACK"
 .byte 0x1a,5,1
 .asciz "DO IT"
 .byte 0
preset_text:
 .ascii "OFF   \0\0SP1200\0\0S900  \0\0"
default_rate:
 .word 44100,26040,30000
coef_table:
/* ---- s900_coef.inc ---- */
/* generated by xl/lofi_window/model.py: S900 Q14 biquads, R = 8000 + 1000 i (do not edit) */
 .word 725, -19645, 6162, 887, -24037, 11203   /* 8000 Hz */
 .word 882, -18260, 5403, 1097, -22719, 10725   /* 9000 Hz */
 .word 1048, -16914, 4721, 1324, -21370, 10281   /* 10000 Hz */
 .word 1222, -15605, 4110, 1566, -19992, 9871   /* 11000 Hz */
 .word 1405, -14329, 3563, 1822, -18590, 9494   /* 12000 Hz */
 .word 1594, -13082, 3075, 2092, -17167, 9150   /* 13000 Hz */
 .word 1791, -11862, 2642, 2374, -15726, 8838   /* 14000 Hz */
 .word 1994, -10665, 2258, 2668, -14269, 8556   /* 15000 Hz */
 .word 2204, -9490, 1922, 2973, -12798, 8305   /* 16000 Hz */
 .word 2420, -8332, 1629, 3287, -11317, 8083   /* 17000 Hz */
 .word 2643, -7190, 1378, 3612, -9826, 7890   /* 18000 Hz */
 .word 2872, -6061, 1167, 3946, -8327, 7725   /* 19000 Hz */
 .word 3108, -4944, 993, 4288, -6821, 7589   /* 20000 Hz */
 .word 3351, -3836, 856, 4639, -5310, 7480   /* 21000 Hz */
 .word 3601, -2735, 754, 4997, -3796, 7399   /* 22000 Hz */
 .word 3858, -1639, 686, 5363, -2279, 7345   /* 23000 Hz */
 .word 4123, -546, 652, 5736, -760, 7318   /* 24000 Hz */
 .word 4396, 546, 652, 6115, 760, 7318   /* 25000 Hz */
 .word 4677, 1639, 686, 6502, 2279, 7345   /* 26000 Hz */
 .word 4968, 2735, 754, 6895, 3796, 7399   /* 27000 Hz */
 .word 5269, 3836, 856, 7294, 5310, 7480   /* 28000 Hz */
 .word 5580, 4944, 993, 7699, 6821, 7589   /* 29000 Hz */
 .word 5903, 6061, 1167, 8109, 8327, 7725   /* 30000 Hz */
 .word 6238, 7190, 1378, 8525, 9826, 7890   /* 31000 Hz */
 .word 6586, 8332, 1629, 8946, 11317, 8083   /* 32000 Hz */
 .word 6949, 9490, 1922, 9372, 12798, 8305   /* 33000 Hz */
 .word 7327, 10665, 2258, 9802, 14269, 8556   /* 34000 Hz */
 .word 7722, 11862, 2642, 10237, 15726, 8838   /* 35000 Hz */
 .word 8135, 13082, 3075, 10675, 17167, 9150   /* 36000 Hz */
 .word 8569, 14329, 3563, 11117, 18590, 9494   /* 37000 Hz */
 .word 9025, 15605, 4110, 11562, 19992, 9871   /* 38000 Hz */
 .word 9505, 16914, 4721, 12009, 21370, 10281   /* 39000 Hz */
 .word 10012, 18260, 5403, 12457, 22719, 10725   /* 40000 Hz */
 .word 10548, 19645, 6162, 12906, 24037, 11203   /* 41000 Hz */
 .word 11117, 21075, 7007, 13355, 25319, 11718   /* 42000 Hz */
 .word 11721, 22554, 7948, 13803, 26559, 12269   /* 43000 Hz */
 .word 12367, 24087, 8995, 14248, 27752, 12858   /* 44000 Hz */
 .word 13056, 25679, 10163, 14690, 28892, 13485   /* 45000 Hz */
/* state (BIN image = power-on values) */
c_preset: .byte 0                     /* committed: 0 OFF, 1 SP1200, 2 S900 */
d_preset: .byte 0                     /* window draft */
w_line: .byte 0                       /* 0 Preset, 1 Sample Rate */
t_len: .byte 0                        /* digits typed (0 = not typing) */
lf_mode: .byte 0
.balign 2,0
c_rate: .word 44100
d_rate: .word 44100
t_val: .word 0
lf_rate: .word 0
lf_take: .word 0
lf_count: .word 0                     /* sounds converted */
lf_status: .word 0                    /* last: 1 done, 2 no node, 3 empty */
lf_planes: .word 0
dma_ip: .word 0,0x35b0
lf_acc: .word 0
lf_held: .word 0
ch_n: .word 0
lf_len: .long 0
lf_alloc: .long 0
lf_base: .long 0
ch_addr: .long 0
ch_left: .long 0
s9_coef: .word 0,0,0,0,0,0
s9_sign: .word 0
s9_s0: .word 0
s9_s1: .word 0
s9_s2: .word 0
s9_u0: .word 0
s9_u1: .word 0
s9_u2: .word 0
s9_z1: .word 0
s9_z2: .word 0
.balign 16,0
buf: .fill BLOCK*2,1,0                /* host DMA buffer, 16-aligned, one 64 KiB bank */
module_end:

.endif /* xl_sampling_mode */
/* sampling_mode_fixes: assembly unit 112. */
.if MOD_UNIT == 112
/* Two corrections made after lofi_window.S (unit 111) was finished. In the shipped image they are
 * byte patches (a 3-byte call site, a 5-byte hook retarget and two small routines); they are written
 * here as assembly. Addresses are module-relative (CS = 0x7762, file offset = 0x77620 + ip).
 * lofi_window.S itself is NOT changed by them.
 */
.intel_syntax noprefix
.code16
.arch i186
.text
.macro fc seg,ip
 .byte 0x9a
 .word \ip,\seg
.endm
.macro fj seg,ip
 .byte 0xea
 .word \ip,\seg
.endm
.equ lofi_finalize, 0x0198    /* routine of lofi_window.S */
.equ c_preset, 0x0730         /* committed preset byte of lofi_window.S (module offset) */

/* Fix 1 - Sample Rate number. INT 90 (BL=08) prints the 32-bit DX:AX; DX still held the module
 * segment after the Preset text was drawn, so the rate showed garbage letters.
 * In lw_draw (lofi_window.S) the instruction "mov bx,0x0508" (3 bytes, ip 0x0089, file 0x776A9)
 * is replaced by "call lw_rate_bx_dx0" (E8 24 07). */
.org 0x07B0                   /* file 0x77DD0 */
lw_rate_bx_dx0:
 mov bx, 0x0508
 xor dx, dx
 ret

/* Fix 2 - end of recording. lofi_finalize shows the native "processing..." message but never
 * closed it, so the KEEP / RETRY window drew into a hidden buffer. The end-of-recording hook
 * (file 0x48A20 = 3E19:A890, "call far 7762:0198" = lofi_finalize) now calls this routine instead
 * ("call far 7762:0980"): */
.org 0x0980                   /* file 0x77FA0 */
lw_finalize_close:
 push cs
 call lofi_finalize
 cmp byte ptr cs:[c_preset], 0
 je 1f                        /* preset OFF: native behaviour, nothing else */
 fj 0x3e19, 0x0c22            /* native close-message routine; its RETF returns to the hook caller */
1:
 retf

.endif /* sampling_mode_fixes */
