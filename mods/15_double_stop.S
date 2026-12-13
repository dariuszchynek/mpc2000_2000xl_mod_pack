/* Double STOP - assembly source sections (Classic and XL).
 * Source only: no firmware, no original bytes, no build recipe. Sections of one feature are
 * not independent firmware patches; native hooks, placement and relocation must be supplied
 * separately for the exact target image. Each source file is preceded by a marker comment
 * with its file name; .include directives are replaced in place by the included file.
 * Where a table of original bytes was needed to verify a target image it is omitted here.
 */
/* ======== MPC2000 Classic (OS 1.72) ======== */
/* ---- double_stop.S ---- */
/* Classic — DOUBLE STOP: STOP twice within 0.5 s kills all voices.
 *
 * Own segment MODULE_CS (layout.inc; : 5F37, linear 0x5F370, in the
 * zero block left after file_sort).  Offsets in the segment = offsets from
 * module_start, so every own reference is `label - module_start` (absolute
 * constant, no relocation).  Native targets use fixed runtime segments
 * (SYS 3000/3B7C, EXE main 0000, EXE DS 1F31), like all other mods.
 *
 * 1. Boot stage `install` (far-jumped from the tail of the last installer,
 *    in the full set ADAPTER 625E:004C, instead of `jmp 3000:0010`):
 *    verifies the exact 22 bytes EXE main:05FA..060F, then writes the RAM
 *    hook at EXE main:0606 (6 B: `pop bx; cmp bl,20h; jae 060D` ->
 *    `jmp far key_hook; nop`).  Mismatch: nothing is written, status E001,
 *    boot continues (the feature is just absent).  All registers and flags
 *    are preserved, then `jmp far 3000:0010` (native SYS entry).
 *
 * 2. key_hook (main loop, DS=1F31, IF=1): reached after the key-down
 *    dispatcher 0:05FA..0603 has looked up the event (DS:0D52[code]) and
 *    called the bound handler (0:0627).  BL = event offset.  When BL is the
 *    event of the STOP key (DS:0D52+1E, 0x94 in 1.72) the native handler has
 *    ALREADY run (first STOP stops the sequencer exactly as before).
 *    Timing uses the EXE 1 kHz tick DS:1070 (TCU0 count 1000 at 1 MHz,
 *    incremented by the timer ISR 0FE8:000C).  A STOP less than 500 ticks
 *    after the previous STOP kills all voices and disarms; otherwise it
 *    (re)arms.  Then the displaced `cmp bl,20h / jae` is replayed by far
 *    jumps to 0:060C (ret) or 0:060D.
 *
 * 3. kill_voices: for v = 0..31: PUSHF/CLI, far call 3B7C:27DE(v), POPF.
 *    27DE is the native per-voice stop used by 3B7C:27CC (all-voice stop at
 *    RECORD entry, RETRY/KEEP, before previews) and by REGIONS (625E:012D,
 *    same CLI loop).  27DE calls 3B7C:2810 (HPF hook: pair partner stopped
 *    too) and parks the voice; both skip voices with a nonzero reservation
 *    byte DS(491A):9A4E+v (INPUT THRU bit 04 on 0/16/29/31 and 1..8 with
 *    IB-M208P; native bits 01/02).  2810 clears 56CE/570E/574E, so C17's
 *    live-voice count (570E != 0) drops; C17 limit_pending is only nonzero
 *    inside a Note On, never in the main loop.
 */
.intel_syntax noprefix
.code16
.arch i186
.text
/* .include "layout.inc" inlined from layout.inc */
/* ---- layout.inc ---- */
.equ MODULE_CS,0x5f37
.equ WINDOW_TICKS,500

/* ---- end layout.inc ---- */
.global module_start, install, key_hook, stop_pressed, kill_voices, code_end
.global status, armed, last_stop, last_gap, stop_count, kill_count
.global expected, patch_bytes, module_end

.macro fcall seg, ip
    .byte 0x9a
    .word \ip, \seg
.endm
.macro fjmp seg, ip
    .byte 0xea
    .word \ip, \seg
.endm

/* own data (offsets in MODULE_CS) */
.equ V_STATUS,   status - module_start
.equ V_ARMED,    armed - module_start
.equ V_LAST,     last_stop - module_start
.equ V_GAP,      last_gap - module_start
.equ V_STOPS,    stop_count - module_start
.equ V_KILLS,    kill_count - module_start
.equ V_EXPECTED, expected - module_start
.equ V_PATCH,    patch_bytes - module_start
.equ EXPECTED_LEN, patch_bytes - expected
/* EXE (main segment 0000, data segment 1F31) */
.equ SITE_CONTEXT, 0x05fa                /* expected bytes start here */
.equ SITE_HOOK,    0x0606                /* 6 bytes replaced */
.equ RET_LOW,      0x060c                /* ret (event < 20h) */
.equ RET_HIGH,     0x060d                /* cmp bl,45h ... */
.equ TICKS,        0x1070                /* DS:1070, 1 ms */
.equ STOP_EVENT,   0x0d52 + 0x1e         /* DS:0D52[STOP key code 1Eh] */

module_start:

/* ===== boot stage ===== */
install:
    pushf
    cli
    pusha
    push ds
    push es
    push cs
    pop ds
    cld
    mov byte ptr [V_ARMED], 0
    xor ax, ax
    mov es, ax                           /* EXE main segment */
    mov si, V_EXPECTED
    mov di, SITE_CONTEXT
    mov cx, EXPECTED_LEN
    repe cmpsb
    jne .Linstall_bad
    mov si, V_PATCH
    mov di, SITE_HOOK
    mov cx, 6
    rep movsb
    mov word ptr [V_STATUS], 0x600d
    jmp .Linstall_out
.Linstall_bad:
    mov word ptr [V_STATUS], 0xe001      /* foreign bytes: hook not written */
.Linstall_out:
    pop es
    pop ds
    popa
    popf
    fjmp 0x3000, 0x0010                  /* native SYS entry (as ADAPTER) */

/* ===== EXE main:0606 (far jmp), DS=1F31, stack top = event offset ===== */
key_hook:
    pop bx                               /* displaced `pop bx` */
    cmp bl, byte ptr [STOP_EVENT]
    jne .Lkey_native
    call stop_pressed
.Lkey_native:
    cmp bl, 0x20                         /* displaced `cmp bl,20h / jae 060D` */
    jae .Lkey_high
    fjmp 0x0000, RET_LOW
.Lkey_high:
    fjmp 0x0000, RET_HIGH

/* STOP key-down after its native handler.  Preserves all registers. */
stop_pressed:
    push ax
    inc word ptr cs:[V_STOPS]
    mov ax, word ptr [TICKS]
    cmp byte ptr cs:[V_ARMED], 0
    je .Lstop_arm
    push ax
    sub ax, word ptr cs:[V_LAST]
    mov word ptr cs:[V_GAP], ax
    cmp ax, WINDOW_TICKS
    pop ax
    jae .Lstop_arm
    mov byte ptr cs:[V_ARMED], 0         /* pair consumed */
    inc word ptr cs:[V_KILLS]
    call kill_voices
    pop ax
    ret
.Lstop_arm:
    mov word ptr cs:[V_LAST], ax
    mov byte ptr cs:[V_ARMED], 1
    pop ax
    ret

/* Native stop of every voice 0..31; reserved voices are skipped by 27DE. */
kill_voices:
    pusha
    push ds
    push 0x491a
    pop ds
    xor si, si
.Lkill_loop:
    pushf
    cli
    push si
    fcall 0x3b7c, 0x27de                 /* retf 2 */
    popf
    inc si
    cmp si, 32
    jb .Lkill_loop
    pop ds
    popa
    ret

code_end:
/* ===== state and constants ===== */
.balign 2, 0
status:     .word 0                      /* 600D hook installed, E001 preimage mismatch */
armed:      .byte 0
            .byte 0
last_stop:  .word 0                      /* DS:1070 at the arming STOP */
last_gap:   .word 0                      /* ticks between the last two STOPs */
stop_count: .word 0                      /* STOP key-downs seen (diagnostic) */
kill_count: .word 0                      /* kills performed (diagnostic) */
/* EXE main:05FA..060F (1.72 original and swing EXE are identical here) */
expected:
/* original bytes omitted: the installer verifies the user's own file; they are not reproduced here */
patch_bytes:
    .byte 0xea
    .word key_hook - module_start, MODULE_CS
    .byte 0x90
module_end:

/* ---- end double_stop.S ---- */

/* ======== MPC2000XL (OS 1.20) ======== */
/* xl_double_stop: assembly unit 108. */
.if MOD_UNIT == 108
/* ---- double_stop.S ---- */
/* MPC2000XL - module double_stop ("Double STOP").
 *
 * First STOP: native behaviour, unchanged (the key is only timed).
 * Second STOP within 500 ms of the previous fresh STOP press: every DSP
 * channel 0..31 that is not reserved in SYS:D7FE is stopped through the
 * native single-voice stop 3E19:3A02 (-> 3E19:3A36, i.e. HPF hpf_stop when
 * the hpf module is installed), then the native STOP handler runs as usual.
 *
 * Entry: JMP FAR from native key-press dispatch 0000:3F54 (7 bytes replaced:
 *   ADD BX,3046 / CALL 3F5C; the RET at 0000:3F5B stays native).
 *   State there: DS=0FE7, BX=key slot offset (0..0x15F), AX=key code (=BX).
 * Exit: ADD BX,3046, PUSH 3F5B, JMP FAR 0000:3F5C, i.e. exactly the native
 *   CALL 3F5C / RET sequence (same stack frame for the screen handler).
 *
 * Native facts used (MPC2000XL OS 1.20, statically verified by the builder):
 * - Panel STOP (MCU code 1Eh) -> table 0FE7:0A7E -> slot offset 14Ah;
 *   handler far pointer at 0FE7:3046+14Ah = 0FE7:3190 (per screen).
 * - Fresh press path 0000:3EDC stores 0FE7:0B96 = 600 (auto-repeat delay,
 *   decremented every 1 ms). The repeat re-dispatch 0000:41DB only fires
 *   when 0B96 = 0, so 0B96 = 0 at 3F54 means "auto-repeat, not a press".
 * - 0FE7:0B8A: 16-bit millisecond counter, incremented by the 1 ms TCU IRQ
 *   (0000:084D -> 08B9 -> 08ED; TCKS=3 => 1 MHz, counter 1 period 1000).
 * - SYS:D7FE[32]: channel reservation (native 1/2, INPUT THRU 4 on channels
 *   0/16/29/31). 3A02/3A36 never touch a reserved channel; this module skips
 *   reserved channels entirely, so INPUT THRU channels are left untouched.
 * - 3E19:3A02(ch): 3A36 (state=3, fast release, timers cleared, owner FFh),
 *   then state=0 and DSP reset of the channel. Used natively by 3E19:39EE
 *   (all voices off on mode changes).
 *
 * Diagnostics: AX=channel, BX=D5D5h at the 3A02 call. The emulator harness
 * breakpoint at 3E19:3A36 ('observe') prints them ("STOP VOICE AW=00nn
 * BW=D5D5"). Native callers never pass BX=D5D5h deliberately.
 *
 * State lives in the BIN (2 words), not in the RAM block 0x78000+, so the
 * module needs neither ram_init nor any other mod module.
 */
.intel_syntax noprefix
.code16
.arch i186
.text
.global module_start,module_end,code_end
.global ds_key,ds_native,ds_stop,ds_kill,ds_last,ds_armed

.equ SEQ_DS,0x0fe7
.equ SYS_DS,0x582b
.equ KEY_STOP,0x14a
.equ KEY_BASE,0x3046
.equ KEY_REPEAT_DELAY,0x0b96
.equ MS_COUNTER,0x0b8a
.equ WINDOW_MS,500
.equ VOICE_RESERVED,0xd7fe
.equ VOICES,32
.equ KILL_MARK,0xd5d5
.equ NATIVE_RET,0x3f5b
.equ NATIVE_DISPATCH,0x3f5c

.macro fc seg,ip
 .byte 0x9a
 .word \ip,\seg
.endm
.macro fj seg,ip
 .byte 0xea
 .word \ip,\seg
.endm

module_start:
ds_key:
 cmp bx,KEY_STOP
 je ds_stop
ds_native:
 add bx,KEY_BASE
 push NATIVE_RET
 fj 0x0000,NATIVE_DISPATCH
ds_stop:
 push ds
 push ax
 push SEQ_DS
 pop ds
 cmp word ptr [KEY_REPEAT_DELAY],0
 je ds_done
 mov ax,[MS_COUNTER]
 push ax
 sub ax,cs:[ds_last-module_start]
 pop word ptr cs:[ds_last-module_start]
 cmp ax,WINDOW_MS
 jae ds_arm
 cmp byte ptr cs:[ds_armed-module_start],0
 je ds_arm
 mov byte ptr cs:[ds_armed-module_start],0
 call ds_kill
 jmp ds_done
ds_arm:
 mov byte ptr cs:[ds_armed-module_start],1
ds_done:
 pop ax
 pop ds
 jmp ds_native

ds_kill:
 pushf
 pusha
 push ds
 push es
 push SYS_DS
 pop ds
 xor si,si
ds_kill_voice:
 pushf
 cli
 cmp byte ptr [si+VOICE_RESERVED],0
 jne ds_kill_skip
 mov ax,si
 mov bx,KILL_MARK
 push si
 fc 0x3e19,0x3a02
 add sp,2
ds_kill_skip:
 popf
 inc si
 cmp si,VOICES
 jb ds_kill_voice
 pop es
 pop ds
 popa
 popf
 ret
code_end:
ds_last: .word 0
ds_armed: .byte 0
.balign 2,0
module_end:

.endif /* xl_double_stop */
