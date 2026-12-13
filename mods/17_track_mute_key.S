/* SHIFT + FULL LEVEL - Track Mute - assembly source sections (Classic).
 * Source only: no firmware, no original bytes, no build recipe. Sections of one feature are
 * not independent firmware patches; native hooks, placement and relocation must be supplied
 * separately for the exact target image. Each source file is preceded by a marker comment
 * with its file name; .include directives are replaced in place by the included file.
 * Where a table of original bytes was needed to verify a target image it is omitted here.
 */
/* ======== MPC2000 Classic (OS 1.72) ======== */
/* ---- track_mute_key.S ---- */
/* Classic — TRACK MUTE KEY: SHIFT + FULL LEVEL opens the MAIN
 * Track Mute window ("Press pads to Track ON/OFF") from any screen.
 *
 * Own segment MODULE_CS (layout.inc; : 5F45, linear 0x5F450, the zero
 * block after double_stop).  Offsets in the segment = offsets from
 * module_start (absolute constants, no relocation).  Native targets use the
 * fixed runtime segments EXE main 0000 and EXE DS 1F31, like the other mods.
 *
 * Native facts (EXE 1.72, identical in the swing EXE; see README_PL.md):
 *   key-down 0:0523 (BX = 84cc, [SP] = 0:0485), SHIFT held flag DS:0B14
 *   (set by key-down 13h at 0:05CD, cleared by key-up 0:06A9 and by the
 *   handler-table reset 0:0DFB = INT 50 at every screen change);
 *   FULL LEVEL = code 26h -> event A4h -> slot DS:0E20 = 0:099E
 *   `xor byte [0D37],7Fh` (LED port 14Ah follows DS:0D37 in 0:0A23);
 *   MAIN = code 0Bh -> pre-hook slot DS:0E4C, then event 50h -> slot DS:0DCC
 *   (0:0FF2 on almost every screen); MAIN redraw slot DS:0E44 = 0:10C0;
 *   MAIN field "On:" = 0:6F49 (cursor rect A1,19), binds OPEN WINDOW slot
 *   DS:0DD0 = 0:6FBE = Track Mute window (pads toggle tracks, F6 CLOSE).
 *   0:0623 = `call 0627; retf` (far entry of the slot dispatcher),
 *   0:046B = `retf` (near-return trampoline, as REGIONS uses it).
 *
 * 1. Boot stage `install` (far-jumped from the tail of the previous stage,
 *    in double_stop 5F37:003B, instead of `jmp 3000:0010`): verifies
 *    the exact EXE bytes listed in `checks`, then writes the RAM hook at
 *    EXE main:0529 (7 B: `cmp byte [0B14],0; je 0564` -> `jmp far
 *    key_hook; nop; nop`).  Mismatch: nothing written, status E002, boot
 *    continues.  All registers and flags preserved, then jmp far 3000:0010.
 *
 * 2. key_hook (main loop, DS=1F31, IF=1, BX=84cc): replays the displaced
 *    SHIFT test.  SHIFT not held -> 0:0564 (native).  SHIFT held and code is
 *    not FULL LEVEL -> 0:0530 (native SHIFT path).  SHIFT held and FULL
 *    LEVEL -> tm_action, then the key is consumed (jmp far to the `ret` at
 *    0:0522 -> key reader 0:0485).  The FULL LEVEL handler 0:099E does not
 *    run, so DS:0D37 and its LED stay as they were.
 *
 * 3. tm_action (main loop context, same as a native key handler):
 *    a. native MAIN key-down: 0:0523 with BX=840B (re-enters key_hook, which
 *       passes code 0Bh through) -> pre-hook slot 0E4C, slot 0DCC
 *       (normally 0:0FF2 = go to MAIN) through the dispatcher 0:0627;
 *    b. only if the MAIN screen is now active (redraw slot 0E44 = 0:10C0):
 *       native field routine 0:6F49 (cursor onto "On:", binds 0DD0=6FBE);
 *    c. only if 0DD0 = 0:6FBE: OPEN WINDOW through the dispatcher
 *       (0:0623 with BX=0DD0), i.e. exactly what the OPEN WINDOW key does
 *       there, without the key-held flag 0B1A;
 *    d. DS:0B14 = 1 again (SHIFT is still held; INT 50 cleared the flag),
 *       so another FULL LEVEL with SHIFT held is again the shortcut.
 *    The window opener 0:6FBE itself refuses while REC/OVERDUB is armed
 *    (0:1CA1), like the native path.
 */
.intel_syntax noprefix
.code16
.arch i186
.text
/* .include "layout.inc" inlined from layout.inc */
/* ---- layout.inc ---- */
.equ MODULE_CS,0x5f45
.equ FULL_LEVEL_CODE,0x26

/* ---- end layout.inc ---- */
.global module_start, install, key_hook, tm_action, code_end
.global status, uses, last_result, checks, patch_bytes, module_end

.macro fcall seg, ip
    .byte 0x9a
    .word \ip, \seg
.endm
.macro fjmp seg, ip
    .byte 0xea
    .word \ip, \seg
.endm

.equ V_STATUS,  status - module_start
.equ V_USES,    uses - module_start
.equ V_LAST,    last_result - module_start
.equ V_CHECKS,  checks - module_start
.equ V_PATCH,   patch_bytes - module_start
.equ R_AFTER_MAIN,  .Lafter_main - module_start
.equ R_AFTER_FIELD, .Lafter_field - module_start
/* EXE main segment 0000 */
.equ SITE_HOOK,   0x0529                 /* 7 bytes replaced */
.equ RET_NEAR,    0x0522                 /* c3 (end of 0:04DE) */
.equ KEY_DOWN,    0x0523                 /* native key-down entry */
.equ CONT_SHIFT,  0x0530                 /* SHIFT held path */
.equ CONT_PLAIN,  0x0564                 /* SHIFT not held path */
.equ RETF_TRAMP,  0x046b                 /* retf */
.equ DISPATCH_F,  0x0623                 /* call 0627; retf */
.equ FIELD_ON,    0x6f49                 /* MAIN field "On:" */
.equ WIN_TRACKS,  0x6fbe                 /* Track Mute window opener */
.equ MAIN_REDRAW, 0x10c0                 /* MAIN redraw (slot 0E44) */
/* EXE DS 1F31 */
.equ EXE_DS,      0x1f31
.equ F_SHIFT,     0x0b14
.equ F_WINDOW,    0x14d3                 /* Track Mute window open */
.equ SLOT_WIN,    0x0dd0                 /* OPEN WINDOW (event 54h) */
.equ SLOT_REDRAW, 0x0e44
.equ MAIN_KEY,    0x840b                 /* key-down pair: 84h, code 0Bh */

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
    xor ax, ax
    mov es, ax                           /* EXE main segment */
    mov si, V_CHECKS
.Lcheck:
    lodsw
    mov di, ax                           /* EXE main offset */
    lodsb
    xor ah, ah
    mov cx, ax                           /* length, 0 = end of table */
    jcxz .Lcheck_ok
    repe cmpsb
    jne .Linstall_bad
    jmp .Lcheck
.Lcheck_ok:
    mov si, V_PATCH
    mov di, SITE_HOOK
    mov cx, 7
    rep movsb
    mov word ptr [V_STATUS], 0x600d
    jmp .Linstall_out
.Linstall_bad:
    mov word ptr [V_STATUS], 0xe002      /* foreign bytes: hook not written */
.Linstall_out:
    pop es
    pop ds
    popa
    popf
    fjmp 0x3000, 0x0010                  /* native SYS entry */

/* ===== EXE main:0529 (far jmp), DS=1F31, BX=84cc, [SP]=0:0485 ===== */
key_hook:
    cmp byte ptr [F_SHIFT], 0            /* displaced `cmp byte [0B14],0` */
    je .Lplain
    cmp bl, FULL_LEVEL_CODE
    je .Lshortcut
    fjmp 0x0000, CONT_SHIFT
.Lplain:
    fjmp 0x0000, CONT_PLAIN              /* displaced `je 0564` */
.Lshortcut:
    call tm_action
    fjmp 0x0000, RET_NEAR                /* consumed: ret -> 0:0485 */

/* SHIFT + FULL LEVEL.  Main-loop context.  Preserves all registers. */
tm_action:
    pusha
    push ds
    push es
    inc word ptr cs:[V_USES]
    mov byte ptr cs:[V_LAST], 0
    /* a. native MAIN key-down (pre-hook 0E4C, slot 0DCC via 0:0627) */
    push cs
    push R_AFTER_MAIN
    push RETF_TRAMP
    mov ax, MAIN_KEY & 0xff
    mov bx, MAIN_KEY
    fjmp 0x0000, KEY_DOWN
.Lafter_main:
    push EXE_DS
    pop ds
    cmp word ptr [SLOT_REDRAW], MAIN_REDRAW
    jne .Ldone
    cmp word ptr [SLOT_REDRAW + 2], 0
    jne .Ldone
    or byte ptr cs:[V_LAST], 1           /* MAIN screen active */
    /* b. cursor onto the "On:" field (native field routine) */
    push cs
    push R_AFTER_FIELD
    push RETF_TRAMP
    fjmp 0x0000, FIELD_ON
.Lafter_field:
    push EXE_DS
    pop ds
    cmp word ptr [SLOT_WIN], WIN_TRACKS
    jne .Ldone
    cmp word ptr [SLOT_WIN + 2], 0
    jne .Ldone
    or byte ptr cs:[V_LAST], 2           /* OPEN WINDOW bound to 0:6FBE */
    /* c. OPEN WINDOW through the native slot dispatcher */
    mov bx, SLOT_WIN
    fcall 0x0000, DISPATCH_F
    push EXE_DS
    pop ds
    cmp byte ptr [F_WINDOW], 0
    je .Ldone
    or byte ptr cs:[V_LAST], 4           /* window open */
.Ldone:
    push EXE_DS
    pop ds
    mov byte ptr [F_SHIFT], 1            /* d. SHIFT still held */
    pop es
    pop ds
    popa
    ret

code_end:
/* ===== state and constants ===== */
.balign 2, 0
status:      .word 0                     /* 600D hook installed, E002 preimage mismatch */
uses:        .word 0                     /* shortcut count (diagnostic) */
last_result: .byte 0                     /* bit0 MAIN active, bit1 WIN=6FBE, bit2 window open */
             .byte 0
/* Exact EXE main bytes verified before the hook is written: {offset, length, bytes}.
 * Identical in the original 1.72 EXE and the swing EXE. */
checks:
/* original bytes omitted: the installer verifies the user's own file; they are not reproduced here */
.balign 2, 0
patch_bytes:
    .byte 0xea
    .word key_hook - module_start, MODULE_CS
    .byte 0x90, 0x90
.balign 16, 0
module_end:

/* ---- end track_mute_key.S ---- */
