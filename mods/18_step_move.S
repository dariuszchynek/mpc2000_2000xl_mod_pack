/* STEP - Move Event - assembly source sections (Classic and XL).
 * Source only: no firmware, no original bytes, no build recipe. Sections of one feature are
 * not independent firmware patches; native hooks, placement and relocation must be supplied
 * separately for the exact target image. Each source file is preceded by a marker comment
 * with its file name; .include directives are replaced in place by the included file.
 * Where a table of original bytes was needed to verify a target image it is omitted here.
 */
/* ======== MPC2000 Classic (OS 1.72) ======== */
/* ---- step_move.S ---- */
/* Classic — STEP MOVE: SHIFT soft-key row of STEP EDIT gets
 * F5 "MOVE", which opens a native-style "Move Event" window:
 *     Time=bbb.bb.tt          (time of the selected event, read only)
 *     Move to:bbb.bb.tt       (editable; cursor starts on the ticks)
 *     F4 CLOSE (inverse)      F5 DO IT (framed)
 * DO IT moves the event (all its bytes; a NOTE VAR / REGIONS prefix moves
 * with its note) to the new time through the native step-edit routines,
 * clamps the target to the last tick of the sequence, relocates Now to the
 * new time and leaves the STEP cursor on the moved event.
 *
 * Own segment MODULE_CS (layout.inc; : 5F5B, linear 0x5F5B0, the free
 * block after track_mute_key).  Offsets in the segment = offsets from
 * module_start (absolute constants, no relocation).  Native targets use the
 * fixed runtime segments EXE main 0000, EXE 0FE8 and EXE DS 1F31.
 *
 * Native facts (EXE 1.72 = swing EXE in every byte used; README_PL.md):
 *  STEP screen: list of the events at Now (DS:1D40 bar, 1D42 tick in bar,
 *    1D48 ticks per beat, 1D46 beats per bar) of the current track in the
 *    row table DS:5986 (8 B rows: far pointer to the event, draw, field);
 *    cursor row DS:5973 (0..4) + scroll DS:5972, 0:8366 = row pointer.
 *  SHIFT key-down on STEP = slot DS:0DC8 = 0:84A9: when the cursor is on an
 *    event it draws F4 EDIT, F5 " " (empty), F6 CANCEL and binds F5 to the
 *    no-op 0:0EC0 (int 68 at 0:84E2).  That is the hook site.
 *  Sequence = gap buffer of 6-byte records (pointers normalized, offset<16):
 *    before part DS:1D0C:0000 .. 1D14:1D12, after part 1D10:1D0E .. FF.
 *    C0 = bar marker (+1 bar, +3 numerator, +4 denominator), C1 tempo,
 *    0x80|tr sysex block up to a C2 record, 0x40|tr channel event, a 0x40
 *    record with (+3 & F0) = 80 is a NOTE VAR prefix of the next note
 *    (12 B pair), 00|tr note.  Word +1: tick in bar in bits 0..10; bits
 *    11..15 are event data.  Byte +5 bit 7 = deleted (dropped when the gap
 *    passes the record, 0FE8:92C3).
 *  0:9CD5 flag the event at ES:SI deleted (with its prefix/note), sets the
 *    modified flag DS:0B1D; 0:9D43 drops it (gap past Now, back to Now);
 *  0FE8:71C9 locate Now = AX bar, CX tick (bar clamped to DS:1D3E);
 *  0:A045 BX bytes -> hole ES:DI after the events at Now (0:A0CD memory
 *    test: on failure it jumps to the error screen, never returns);
 *  0:9E83 full STEP redraw (cursor row 0); 0:DE26 / 0:DE2F native numeric
 *    field (wheel, digits + ENTER) on a far variable ES:AX, max CX, min DX,
 *    near change callback BX, near re-bind callback BP after digit entry;
 *    0:06B3 = `mov bx,0EB0; call 0627; ret` dispatches slot DS:0EB0 (the
 *    SHIFT key-up slot) and is the near re-bind callback of this module;
 *    0:046B = retf (near-return trampoline).
 *
 * 1. Boot stage `install` (far-jumped from the tail of the previous stage,
 *    in track_mute_key 5F45:003C, instead of `jmp 3000:0010`):
 *    verifies the exact EXE bytes in `checks` (builder-generated
 *    checks.inc), then writes the RAM hook at EXE main:84E2 (8 B:
 *    `int 68 0EC0; int 69 81FC` -> `jmp far sm_shift_row; nop x3`).
 *    Mismatch: nothing written, status E002, boot continues.  All registers
 *    and flags preserved, then jmp far 3000:0010.
 * 2. sm_shift_row: draws F5 "MOVE" (style 1, like EDIT), binds F5 to
 *    sm_open (far, this segment), F6 to 0:81FC (the displaced int 69),
 *    returns to 0:84EA.
 * 3. sm_open .. sm_doit: the window (see README_PL.md).
 */
.intel_syntax noprefix
.code16
.arch i186
.text
/* .include "layout.inc" inlined from layout.inc */
/* ---- layout.inc ---- */
.equ MODULE_CS,0x5f5b

/* ---- end layout.inc ---- */
.global module_start, install, sm_shift_row, sm_open, sm_bind, sm_left, sm_right, sm_rebind
.global sm_redraw, sm_close, sm_doit, sm_size, sm_clamp, sm_sig, sm_target, code_end
.global status, uses, moves, last, active, field, opair, orow, oscroll, otpb, snum, stpb, nrow
.global obar, otick, osize, optr, tbar, tbeat, ttick, sigbar, nbar, ntick, nptr, bad_at
.global buf, checks, patch_bytes, module_end

.macro fcall seg, ip
    .byte 0x9a
    .word \ip, \seg
.endm
.macro fjmp seg, ip
    .byte 0xea
    .word \ip, \seg
.endm
/* near call into EXE main: the callee's `ret` lands on 0:046B `retf` */
.macro nearcall ip
    push cs
    push offset .Lnr\@ - module_start
    push 0x046b
    fjmp 0x0000, \ip
.Lnr\@:
.endm

.equ BUF_BYTES, 240
.equ V_STATUS,  status - module_start
.equ V_CHECKS,  checks - module_start
.equ V_PATCH,   patch_bytes - module_start
.equ V_BAD,     bad_at - module_start
/* EXE main 0000 */
.equ SITE_HOOK,   0x84e2                 /* 8 bytes replaced */
.equ SITE_BACK,   0x84ea
.equ F6_CANCEL,   0x81fc
.equ NOP_HANDLER, 0x0ec0
.equ N_FLAG_DEL,  0x9cd5
.equ N_DROP,      0x9d43
.equ N_INSERT,    0xa045
.equ N_REDRAW,    0x9e83
.equ N_PRE_MAIN,  0xa12a
.equ N_FIELD1,    0xde26                 /* DE62 + [785C]=1 (typed value - 1) */
.equ N_FIELD0,    0xde2f                 /* DE62 + [785C]=0 */
.equ N_REBIND_CB, 0x06b3                 /* dispatch slot 0EB0 */
.equ N_DIGIT_DRAW,0xe02a                 /* redraw slot while digits are typed */
/* EXE DS 1F31 */
.equ D_ROW,     0x5973
.equ D_SCROLL,  0x5972
.equ D_ROWS,    0x5986
.equ D_BEFORE_SEG, 0x1d0c
.equ D_AFTER_OFF,  0x1d0e
.equ D_AFTER_SEG,  0x1d10
.equ D_GAP_OFF,    0x1d12
.equ D_GAP_SEG,    0x1d14
.equ D_LEN,     0x1d3e                   /* bars in the sequence */
.equ D_BAR,     0x1d40
.equ D_TICK,    0x1d42
.equ D_NUM,     0x1d46
.equ D_TPB,     0x1d48
.equ D_SCANBAR, 0x1d4a
.equ D_BUSY,    0x1d8c
.equ D_RESERVE, 0x63de
.equ D_MODIFIED,0x0b1d
.equ D_WHEEL_MOD,0x0b1e                  /* ORed into 0B1D by every wheel step (0:0865) */
.equ D_SELECT,  0x5a68                   /* STEP selection mode */
.equ D_STEP_REC,0x5a79                   /* step recording in progress */
.equ S_F5,      0x0d94
.equ S_F6,      0x0d98
.equ S_UP,      0x0ddc
.equ S_DOWN,    0x0de0
.equ S_REDRAW,  0x0e44
.equ S_PRE_MAIN,0x0e4c
.equ S_SHIFT_UP,0x0eb0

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
    mov si, V_CHECKS
.Lcheck:
    lodsw
    mov es, ax                           /* EXE segment (0000 or 0FE8) */
    lodsw
    mov di, ax                           /* offset */
    lodsw
    mov cx, ax                           /* length, 0 = end of table */
    jcxz .Lcheck_ok
    repe cmpsb
    jne .Linstall_bad
    jmp .Lcheck
.Lcheck_ok:
    xor ax, ax
    mov es, ax
    mov si, V_PATCH
    mov di, SITE_HOOK
    mov cx, 8
    rep movsb
    mov word ptr [V_STATUS], 0x600d
    jmp .Linstall_out
.Linstall_bad:
    dec di
    mov [V_BAD], di                      /* first foreign byte (diagnostic) */
    mov [V_BAD + 2], es
    mov word ptr [V_STATUS], 0xe002      /* foreign bytes: hook not written */
.Linstall_out:
    pop es
    pop ds
    popa
    popf
    fjmp 0x3000, 0x0010                  /* native SYS entry */

/* ===== EXE main:84E2 (jmp far) inside 0:84A9 (SHIFT row), DS=1F31 ===== */
sm_shift_row:
    int 0x2b
    .byte 0x68, 5, 1
    .asciz "MOVE"
    mov word ptr [S_F5], offset sm_open - module_start
    mov [S_F5 + 2], cs
    mov word ptr [S_F6], F6_CANCEL       /* displaced `int 69 / 81FC` */
    mov word ptr [S_F6 + 2], 0
    fjmp 0x0000, SITE_BACK

/* ===== F5 MOVE (slot 0D94 via dispatcher 0:0627), DS=1F31 ===== */
sm_open:
    cmp byte ptr [D_BUSY], 0
    jne .Lopen_out
    cmp byte ptr [D_STEP_REC], 0         /* native STEP windows refuse too (0:8669, 0:9D5C) */
    jne .Lopen_out
    mov al, [D_ROW]                      /* = 0:8366 */
    add al, [D_SCROLL]
    shl al, 3
    xor ah, ah
    add ax, D_ROWS
    mov si, ax
    les di, [si]
    mov ax, es
    or ax, di
    jz .Lopen_out
    cmp byte ptr es:[di], 0xff
    je .Lopen_out
    call sm_size
    jnc .Lopen_size
    mov byte ptr cs:[last - module_start], 4
.Lopen_out:
    retf
.Lopen_size:
    mov cs:[osize - module_start], cx
    mov cs:[optr - module_start], di
    mov cs:[optr - module_start + 2], es
    mov ax, [D_BAR]
    mov cs:[obar - module_start], ax
    mov cs:[tbar - module_start], ax
    mov ax, [D_TICK]
    mov cs:[otick - module_start], ax
    mov bl, [D_TPB]
    or bl, bl
    jnz .Lopen_tpb
    mov bl, 96                           /* never 0 after 0FE8:9581; guard */
.Lopen_tpb:
    mov cs:[otpb - module_start], bl
    div bl                               /* tick / ticks-per-beat */
    mov cs:[tbeat - module_start], al
    mov byte ptr cs:[tbeat - module_start + 1], 0
    mov cs:[ttick - module_start], ah
    mov byte ptr cs:[ttick - module_start + 1], 0
    mov al, [D_ROW]
    mov cs:[orow - module_start], al
    mov al, [D_SCROLL]
    mov cs:[oscroll - module_start], al
    mov word ptr cs:[sigbar - module_start], 0xffff
    mov byte ptr cs:[field - module_start], 2     /* ticks, like the photo */
    mov byte ptr cs:[last - module_start], 0
    mov byte ptr cs:[nrow - module_start], 0xff
    inc word ptr cs:[uses - module_start]
    int 0x50                             /* new page: all slots reset */
    mov byte ptr [D_WHEEL_MOD], 0        /* wheel does not mark the sequence modified */
    mov byte ptr [D_SELECT], 0           /* as the native Insert Event window (0:9DC0) */
    mov word ptr [S_PRE_MAIN], N_PRE_MAIN /* MAIN leaves STEP natively */
    mov word ptr [S_PRE_MAIN + 2], 0
    int 0x67                             /* F4 CLOSE */
    .word sm_close - module_start
    int 0x68                             /* F5 DO IT */
    .word sm_doit - module_start
    int 0x5b                             /* OPEN WINDOW = CLOSE */
    .word sm_close - module_start
    int 0x5d                             /* redraw */
    .word sm_redraw - module_start
    mov word ptr [S_SHIFT_UP], offset sm_rebind - module_start
    mov [S_SHIFT_UP + 2], cs
    mov byte ptr cs:[active - module_start], 1
    call sm_bind
    retf

/* Bind the cursor keys and the native numeric field of the current
   sub-field (0 bar, 1 beat, 2 tick).  DS=1F31. */
sm_bind:
    call sm_clamp
    int 0x60                             /* cursor left */
    .word sm_left - module_start
    int 0x61                             /* cursor right */
    .word sm_right - module_start
    mov word ptr [S_UP], NOP_HANDLER
    mov word ptr [S_UP + 2], 0
    mov word ptr [S_DOWN], NOP_HANDLER
    mov word ptr [S_DOWN + 2], 0
    push cs
    pop es
    mov bx, NOP_HANDLER                  /* change callback: none */
    xor dx, dx                           /* min */
    mov bp, N_REBIND_CB
    mov al, cs:[field - module_start]
    cmp al, 1
    jb .Lbind_bar
    je .Lbind_beat
    xor cx, cx
    mov cl, cs:[stpb - module_start]
    dec cx
    mov ax, offset ttick - module_start
    nearcall N_FIELD0
    ret
.Lbind_beat:
    xor cx, cx
    mov cl, cs:[snum - module_start]
    dec cx
    mov ax, offset tbeat - module_start
    nearcall N_FIELD1
    ret
.Lbind_bar:
    mov cx, [D_LEN]
    jcxz .Lbind_bar_max
    dec cx
.Lbind_bar_max:
    mov ax, offset tbar - module_start
    nearcall N_FIELD1
    ret

sm_left:
    cmp byte ptr cs:[field - module_start], 0
    je .Lleft_out
    dec byte ptr cs:[field - module_start]
    call sm_bind
.Lleft_out:
    retf
sm_right:
    cmp byte ptr cs:[field - module_start], 2
    je .Lright_out
    inc byte ptr cs:[field - module_start]
    call sm_bind
.Lright_out:
    retf

/* Slot 0EB0: native near callback after digit entry (0:E00A -> BP=0:06B3)
   and SHIFT key-up.  E00A restored only the offset of the redraw slot, so
   the slot is bound again.  SHIFT key-up during digit entry is ignored. */
sm_rebind:
    cmp word ptr [S_REDRAW], N_DIGIT_DRAW
    jne .Lrebind
    cmp word ptr [S_REDRAW + 2], 0
    je .Lrebind_out
.Lrebind:
    int 0x5d
    .word sm_redraw - module_start
    call sm_bind
.Lrebind_out:
    retf

/* Redraw slot 0E44 (main loop, after every key).  DS=1F31. */
sm_redraw:
    call sm_clamp
    int 0x2b
    .byte 0x04                           /* main plane */
    int 0x2b
    .byte 0x76, 0x10, 0x02, 0xd8, 0x3a   /* native window, as Paste Event */
    .asciz "Move Event"
    int 0x2b
    .byte 0x0e, 0x5a, 0x14
    .asciz "Time="
    mov ax, cs:[obar - module_start]
    mov cx, cs:[otick - module_start]
    mov dl, cs:[otpb - module_start]
    int 0x2b
    .byte 0x9c, 0x78, 0x14               /* bbb.bb.tt */
    int 0x2b
    .byte 0x0e, 0x48, 0x1e
    .asciz "Move to:"
    call sm_target
    int 0x2b
    .byte 0x9c, 0x78, 0x1e
    int 0x2b
    .byte 0x68, 4, 2                     /* inverse, like native CLOSE */
    .asciz "CLOSE"
    int 0x2b
    .byte 0x68, 5, 1                     /* framed, like native DO IT */
    .asciz "DO IT"
    mov al, cs:[field - module_start]
    cmp al, 1
    jb .Lcursor_bar
    je .Lcursor_beat
    int 0x2b
    .byte 0x62, 0xa1, 0x1d, 0x0d, 0x09
    retf
.Lcursor_beat:
    int 0x2b
    .byte 0x62, 0x8f, 0x1d, 0x0d, 0x09
    retf
.Lcursor_bar:
    int 0x2b
    .byte 0x62, 0x77, 0x1d, 0x13, 0x09
    retf

/* F4 CLOSE / OPEN WINDOW: native STEP redraw, cursor row as before. */
sm_close:
    mov byte ptr cs:[last - module_start], 5
sm_close_quiet:
    mov byte ptr cs:[active - module_start], 0
    nearcall N_REDRAW
    mov al, cs:[orow - module_start]
    mov [D_ROW], al
    mov al, cs:[oscroll - module_start]
    mov [D_SCROLL], al
    retf

/* F5 DO IT. */
sm_doit:
    call sm_clamp
    call sm_target
    mov cs:[nbar - module_start], ax
    mov cs:[ntick - module_start], cx
    cmp ax, cs:[obar - module_start]
    jne .Ldoit_move
    cmp cx, cs:[otick - module_start]
    jne .Ldoit_move
    mov byte ptr cs:[last - module_start], 2      /* same time: nothing to do */
    jmp sm_close_quiet
.Ldoit_move:
    /* Same test as 0:A0CD, with 2 extra paragraphs (gap pointer rounding
       after the delete), done before anything is changed. */
    mov bx, cs:[osize - module_start]
    shr bx, 4
    add bx, 3
    add bx, [D_GAP_SEG]
    mov ax, [D_AFTER_SEG]
    sub ax, bx
    jb .Ldoit_nomem
    cmp ax, [D_RESERVE]
    jae .Ldoit_room
.Ldoit_nomem:
    mov byte ptr cs:[last - module_start], 3
    jmp sm_close_quiet
.Ldoit_room:
    push ds
    lds si, cs:[optr - module_start]
    push cs
    pop es
    mov di, offset buf - module_start
    mov cx, cs:[osize - module_start]
    cld
    rep movsb
    pop ds
    les si, cs:[optr - module_start]
    nearcall N_FLAG_DEL                  /* bit 7 of +5 (prefix + note) */
    nearcall N_DROP                      /* gap over Now: record dropped */
    mov ax, cs:[nbar - module_start]
    mov cx, cs:[ntick - module_start]
    fcall 0x0fe8, 0x71c9                 /* Now = target */
    mov bx, cs:[osize - module_start]
    nearcall N_INSERT                    /* ES:DI = hole after events at Now */
    mov cs:[nptr - module_start], di
    mov cs:[nptr - module_start + 2], es
    push ds
    push cs
    pop ds
    mov si, offset buf - module_start
    mov cx, cs:[osize - module_start]
    cld
    rep movsb
    pop ds
    les di, cs:[nptr - module_start]
    mov cx, cs:[ntick - module_start]
    mov ax, es:[di + 1]
    and ax, 0xf800
    or ax, cx
    mov es:[di + 1], ax
    cmp byte ptr cs:[opair - module_start], 0
    je .Ldoit_written
    mov ax, es:[di + 7]                  /* the note after its prefix */
    and ax, 0xf800
    or ax, cx
    mov es:[di + 7], ax
.Ldoit_written:
    mov byte ptr [D_MODIFIED], 1
    mov ax, [D_BAR]
    mov [D_SCANBAR], ax
    inc word ptr cs:[moves - module_start]
    mov byte ptr cs:[last - module_start], 1
    mov byte ptr cs:[active - module_start], 0
    nearcall N_REDRAW                    /* list rebuilt at the new Now */
    mov si, D_ROWS
    xor cx, cx
.Ldoit_find:
    mov ax, [si]
    or ax, [si + 2]
    jz .Ldoit_out
    mov ax, [si]
    cmp ax, cs:[nptr - module_start]
    jne .Ldoit_next
    mov ax, [si + 2]
    cmp ax, cs:[nptr - module_start + 2]
    je .Ldoit_found
.Ldoit_next:
    add si, 8
    inc cx
    cmp cx, 20
    jb .Ldoit_find
.Ldoit_out:
    retf
.Ldoit_found:
    mov cs:[nrow - module_start], cl
    mov byte ptr [D_SCROLL], 0
    cmp cl, 4
    jbe .Ldoit_row
    sub cl, 4
    mov [D_SCROLL], cl
    mov cl, 4
.Ldoit_row:
    mov [D_ROW], cl
    retf

/* ES:DI event -> CX bytes (6, 12 for a prefix + note, sysex block up to
   its C2 record), opair; CF = longer than the buffer. */
sm_size:
    mov byte ptr cs:[opair - module_start], 0
    mov cx, 6
    mov al, es:[di]
    and al, 0xc0
    cmp al, 0x80
    je .Lsize_sysex
    cmp al, 0x40
    jne .Lsize_ok
    mov al, es:[di + 3]
    and al, 0xf0
    cmp al, 0x80
    jne .Lsize_ok
    mov byte ptr cs:[opair - module_start], 1
    mov cx, 12
.Lsize_ok:
    clc
    ret
.Lsize_sysex:
    push di
    push es
.Lsize_chunk:
    add di, 6
    cmp di, 16
    jb .Lsize_norm
    sub di, 16
    mov ax, es
    inc ax
    mov es, ax
.Lsize_norm:
    add cx, 6
    cmp cx, BUF_BYTES
    ja .Lsize_long
    cmp byte ptr es:[di], 0xc2
    jne .Lsize_chunk
    pop es
    pop di
    clc
    ret
.Lsize_long:
    pop es
    pop di
    stc
    ret

/* Target within the sequence: bar <= bars - 1, beat < numerator,
   tick < ticks per beat of the target bar.  DS=1F31. */
sm_clamp:
    push ax
    push bx
    mov ax, [D_LEN]
    or ax, ax
    jz .Lclamp_len
    dec ax
.Lclamp_len:
    cmp cs:[tbar - module_start], ax
    jbe .Lclamp_bar
    mov cs:[tbar - module_start], ax
.Lclamp_bar:
    mov bx, cs:[tbar - module_start]
    call sm_sig
    mov al, cs:[snum - module_start]
    dec al
    cmp cs:[tbeat - module_start], al
    jbe .Lclamp_beat
    mov cs:[tbeat - module_start], al
.Lclamp_beat:
    mov al, cs:[stpb - module_start]
    dec al
    cmp cs:[ttick - module_start], al
    jbe .Lclamp_tick
    mov cs:[ttick - module_start], al
.Lclamp_tick:
    pop bx
    pop ax
    ret

/* BX bar -> snum (beats), stpb (ticks per beat), cached in sigbar.
   Now's bar: DS:1D46/1D48 (set by 0FE8:9581).  Other bars: the C0 marker
   in the gap buffer, clamped like 0FE8:9581.  Not found: 4/4. */
sm_sig:
    cmp bx, cs:[sigbar - module_start]
    jne .Lsig_new
    ret
.Lsig_new:
    push ax
    push cx
    push si
    push es
    cmp bx, [D_BAR]
    jne .Lsig_scan
    mov al, [D_NUM]
    mov ah, [D_TPB]
    jmp .Lsig_store
.Lsig_scan:
    jb .Lsig_before
    les si, [D_AFTER_OFF]                /* after part from Now, up to FF */
    xor cl, cl
    jmp .Lsig_loop
.Lsig_before:
    mov es, [D_BEFORE_SEG]               /* before part from the start */
    xor si, si
    mov cl, 1
.Lsig_loop:
    or cl, cl
    jz .Lsig_record
    mov ax, es
    cmp ax, [D_GAP_SEG]
    jne .Lsig_record
    cmp si, [D_GAP_OFF]
    je .Lsig_default                     /* end of the before part */
.Lsig_record:
    mov al, es:[si]
    cmp al, 0xff
    je .Lsig_default
    cmp al, 0xc0
    jne .Lsig_next
    mov ax, es:[si + 1]
    cmp ax, bx
    je .Lsig_found
    ja .Lsig_default
.Lsig_next:
    add si, 6
    cmp si, 16
    jb .Lsig_loop
    sub si, 16
    mov ax, es
    inc ax
    mov es, ax
    jmp .Lsig_loop
.Lsig_found:
    mov ax, es:[si + 3]                  /* al numerator, ah denominator */
    cmp ah, 4
    jb .Lsig_den4
    cmp ah, 0x21
    jb .Lsig_den
.Lsig_den4:
    mov ah, 4
.Lsig_den:
    or al, al
    jz .Lsig_num4
    cmp al, 0x21
    jb .Lsig_num
.Lsig_num4:
    mov al, 4
.Lsig_num:
    mov cl, ah
    mov ch, al
    mov ax, 0x180
    div cl                               /* 384 / denominator */
    mov ah, al
    mov al, ch
    jmp .Lsig_store
.Lsig_default:
    mov ax, 0x6004                       /* 4 beats of 96 ticks */
.Lsig_store:
    mov cs:[snum - module_start], al
    mov cs:[stpb - module_start], ah
    mov cs:[sigbar - module_start], bx
    pop es
    pop si
    pop cx
    pop ax
    ret

/* -> AX bar, CX tick in bar, DL ticks per beat of the Move to time. */
sm_target:
    mov al, cs:[tbeat - module_start]
    mul byte ptr cs:[stpb - module_start]
    add al, cs:[ttick - module_start]
    adc ah, 0
    mov cx, ax
    mov ax, cs:[tbar - module_start]
    mov dl, cs:[stpb - module_start]
    ret

code_end:
/* ===== state ===== */
.balign 2, 0
status:  .word 0                         /* 600D hook installed, E002 preimage mismatch */
uses:    .word 0                         /* Move Event windows opened */
moves:   .word 0                         /* events moved by DO IT */
last:    .byte 0                         /* 1 moved, 2 same time, 3 no memory, 4 too long, 5 CLOSE */
active:  .byte 0                         /* 1 while the window is open */
field:   .byte 0                         /* 0 bar, 1 beat, 2 tick */
opair:   .byte 0                         /* 1: NOTE VAR prefix + note (12 B) */
orow:    .byte 0
oscroll: .byte 0
otpb:    .byte 0
snum:    .byte 0
stpb:    .byte 0
nrow:    .byte 0                         /* list row of the moved event, FF none */
obar:    .word 0                         /* Time= (Now when opened) */
otick:   .word 0
osize:   .word 0
optr:    .word 0, 0                      /* event pointer when opened */
tbar:    .word 0                         /* Move to: bar (0-based), beat (0-based), tick */
tbeat:   .word 0
ttick:   .word 0
sigbar:  .word 0xffff
nbar:    .word 0                         /* time written by the last DO IT */
ntick:   .word 0
nptr:    .word 0, 0                      /* moved event pointer */
bad_at:  .word 0, 0                      /* first foreign EXE byte at boot */
buf:     .space BUF_BYTES, 0
/* Exact EXE bytes verified before the hook is written: {segment, offset,
   length, bytes} (checks.inc is generated by the builder from the pinned
   EXE; identical in the original 1.72 EXE and the swing EXE). */
.balign 2, 0
checks:
/* original bytes omitted: the installer verifies the user's own file; they are not reproduced here */
.balign 2, 0
patch_bytes:
    .byte 0xea
    .word sm_shift_row - module_start, MODULE_CS
    .byte 0x90, 0x90, 0x90
.balign 16, 0
module_end:

/* ---- end step_move.S ---- */

/* ======== MPC2000XL (OS 1.20) ======== */
/* xl_step_move: assembly unit 110. */
.if MOD_UNIT == 110
/* ---- step_move.S ---- */
/* MPC2000XL - module step_move ("STEP edit: F5 MOVE").
 *
 * STEP edit screen (267B, DS 2275). Pressing SHIFT with the cursor on an event
 * starts the native selection mode (2275:1966 = 1); the native soft-key row is
 * then TC / COPY / DELETE / EDIT / (F5 empty) / CANCEL and the native F5 handler
 * returns immediately. This module draws "MOVE" on F5 in that row and opens a
 * native-style window "Move Event":
 *     Time=bbb.bb.tt        time of the event under the cursor (read-only)
 *     Move to:bbb.bb.tt     editable bar / beat / tick, cursor starts on tick
 *     F4 CLOSE  F5 DO IT
 * DO IT moves the event (all 8-byte records of the event, sysex groups
 * included) to the new time with the native delete (INT 78), locate (INT 87/0A)
 * and insert (INT 82) routines, so the list stays ordered by the native
 * gap-buffer logic. The step screen then shows the new time with the cursor on
 * the moved event. CLOSE returns without changes.
 *
 * Entries (all checked by build_step_move.py against 1.20 and ):
 *  267B:70F8 (10 B) label row, selection branch: CALL FAR sm_labels + 5 NOP
 *  267B:74A2 ( 9 B) SHIFT-press handler tail:    JMP FAR sm_shift + 4 NOP
 *  267B:8C2F ( 8 B) F5 handler of the STEP screen: JMP FAR sm_f5 + 3 NOP
 *
 * Native routines used (MPC2000XL OS 1.20):
 *  INT 8F inline display script (op 05 text, op 19 soft key, op 1C window)
 *  INT 96 / 97 / 98 bind key / key-release / SHIFT+key handler (inline key,ip,cs; DS = caller DS)
 *  INT A4 clear key bindings, INT B0 field highlight (+ digit entry box position)
 *  INT 7E numeric field editor (DATA wheel + digit keys, CX:SI variable, BL min, DX max, CS:DI callback)
 *  INT BE ticks DX:AX -> AX bar, DL beat, DH tick (sequence 0FE7:430A)
 *  INT 78 delete event ES:SI (whole sysex group), INT 82 insert empty 8-byte slot at the
 *  current time after the events already there (returns ES:DI), INT 85 current time DX:AX,
 *  INT 87 BL=0Ah locate to tick DX:AX (sequencer request, clamps to the sequence length)
 *  267B:192D (near) draw bbb.bb.tt at CL,CH; 267B:7C60 (near) rebuild visible rows;
 *  267B:75DC (far) cursor down in the event rows (CF=1 when on the empty end row);
 *  267B:6F9F (far) STEP screen key bindings (native window CLOSE); 267B:703F (far) mode exit;
 *  267B:8C37 native PASTE window (F5 outside selection mode); 267B:18DC = RETF (near-call bridge).
 *
 * Event record (8 bytes): +0 time bits 0-15, +2 low nibble time bits 16-19 (high nibble
 * preserved), +3 track, +4 status (<80h note, F0h sysex group header), +5..+7 data.
 * Sysex group: header F0h (+5 word = data length) followed by (len+15)/8 records, the last
 * one is the F8h trailer that carries the time again (INT 78 deletes the same amount).
 *
 * State lives in the BIN behind the code. During DO IT the records are staged in RAM
 * 7A00:0000-1FFF (free RAM 0x7A000-0x7BFFF of ; scratch, written before read).
 */
.intel_syntax noprefix
.code16
.arch i186
.text
.global module_start,module_end,code_end
.global sm_labels,sm_shift,sm_f5,sm_open,sm_left,sm_right,sm_field,sm_draw,sm_bbt,sm_norm
.global sm_doit,sm_close,sm_rows,sm_copy,sm_stamp,sm_tab
.global sm_ev,sm_t,sm_dest,sm_tbar,sm_tbt,sm_bar,sm_bt,sm_n,sm_f

.equ STEP_CS,0x267b
.equ SEQ_DS,0x0fe7
.equ BUF_SEG,0x7a00
.equ BUF_RECORDS,0x400
.equ EV_PTR,0x1920
.equ SEL,0x1966
.equ ROW_TOP,0x193c
.equ ROW_CUR,0x193e
.equ LAST_POS,0x1954
.equ SYSEX_SCROLL,0x1958
.equ SEQ_HEADER,0x430a
.equ NATIVE_RETF,0x18dc
.equ STEP_BIND,0x6f9f
.equ STEP_EXIT,0x703f
.equ NATIVE_PASTE,0x8c37
.equ ROWS,0x7c60
.equ CURSOR_DOWN,0x75dc
.equ DRAW_BBT,0x192d
.equ VALUE_X,0x7e
.equ TIME_Y,0x14
.equ MOVE_Y,0x1e

.macro fc seg,ip
 .byte 0x9a
 .word \ip,\seg
.endm
.macro fj seg,ip
 .byte 0xea
 .word \ip,\seg
.endm
/* near call into 267B: the target's RET lands on 267B:18DC (RETF) and comes back here */
.macro near267b ip
 push cs
 push offset .Lr\@-module_start
 push NATIVE_RETF
 push STEP_CS
 push \ip
 retf
.Lr\@:
.endm
.macro bind key,fn
 int 0x96
 .word \key,\fn-module_start,MOD_CS
.endm
.macro bindn key,ip
 int 0x96
 .word \key,\ip,STEP_CS
.endm

module_start:
/* 267B:70F8 selection-mode label row: native EDIT on F4, MOVE on F5. */
sm_labels:
 int 0x8f
 .byte 0x19,4,1
 .asciz "EDIT"
 int 0x8f
 .byte 0x19,5,1
 .asciz "MOVE"
 retf

/* 267B:74A2 SHIFT pressed on an event (selection just started): the native
   SHIFT-release binding, plus SHIFT+F5 -> MOVE while SHIFT is held. */
sm_shift:
 int 0x97
 .word 0x5a,STEP_BIND,STEP_CS
 int 0x98
 .word 0x78,sm_open-module_start,MOD_CS
 retf

/* 267B:8C2F STEP F5: selection mode -> MOVE, otherwise the native PASTE. */
sm_f5:
 cmp byte ptr [SEL],0
 jne sm_open
 fj STEP_CS,NATIVE_PASTE

/* Open the window. DS = 2275 (STEP screen data). */
sm_open:
 les si,[EV_PTR]
 mov ax,es
 or ax,si
 jz .Lfield_none
 mov cs:[sm_ev-module_start],si
 mov cs:[sm_ev-module_start+2],es
 mov ax,es:[si]
 mov dl,es:[si+2]
 and dx,0x0f
 mov cs:[sm_t-module_start],ax
 mov cs:[sm_t-module_start+2],dx
 mov cs:[sm_dest-module_start],ax
 mov cs:[sm_dest-module_start+2],dx
 int 0xbe
 mov cs:[sm_tbar-module_start],ax
 mov cs:[sm_tbt-module_start],dx
 mov cs:[sm_bar-module_start],ax
 mov cs:[sm_bt-module_start],dx
 int 0xa4
 bind 0xc0,sm_draw
 bindn 0x72,STEP_BIND
 bind 0x78,sm_doit
 bindn 0x84,STEP_BIND
 bindn 0xe4,STEP_EXIT
 bindn 0xea,STEP_BIND
 bind 0x8a,sm_left
 bind 0x90,sm_right
 mov al,2
 jmp sm_field

sm_left:
 mov al,cs:[sm_f-module_start]
 sub al,1
 jb .Lfield_none
 jmp sm_field
sm_right:
 mov al,cs:[sm_f-module_start]
 inc ax
 cmp al,3
 jae .Lfield_none
/* AL = field (0 bar, 1 beat, 2 tick): native numeric editor on the field variable. */
sm_field:
 mov cs:[sm_f-module_start],al
 cbw
 shl ax,3
 mov bx,ax
 mov si,cs:[bx+sm_tab-module_start]
 mov dx,cs:[bx+sm_tab-module_start+2]
 mov bl,cs:[bx+sm_tab-module_start+4]
 xor bh,bh
 mov cx,cs
 mov di,offset sm_norm-module_start
 int 0x7e
.Lfield_none:
 retf

/* Refresh (slot C0h). */
sm_draw:
 int 0x8f
 .byte 0x1c,3
 .asciz "Move Event"
 int 0x8f
 .byte 5,VALUE_X-30,TIME_Y
 .asciz "Time="
 int 0x8f
 .byte 5,VALUE_X-48,MOVE_Y
 .asciz "Move to:"
 int 0x8f
 .byte 0x19,4,2
 .asciz "CLOSE"
 int 0x8f
 .byte 0x19,5,1
 .asciz "DO IT"
 mov ax,cs:[sm_tbar-module_start]
 mov dx,cs:[sm_tbt-module_start]
 mov cx,TIME_Y*256+VALUE_X
 call sm_bbt
 mov ax,cs:[sm_bar-module_start]
 mov dx,cs:[sm_bt-module_start]
 mov cx,MOVE_Y*256+VALUE_X
 call sm_bbt
 mov al,cs:[sm_f-module_start]
 cbw
 shl ax,3
 mov bx,ax
 mov cl,cs:[bx+sm_tab-module_start+5]
 mov al,cs:[bx+sm_tab-module_start+6]
 mov ch,MOVE_Y
 int 0xb0
 retf
sm_bbt:
 near267b DRAW_BBT
 ret

/* INT 7E change callback (DS = 2275): clamp bar/beat/tick to the sequence,
   compute the destination tick, clamp it to length-1, re-derive bar/beat/tick. */
sm_norm:
 push SEQ_DS
 pop es
 mov es,es:[SEQ_HEADER]
 mov bx,cs:[sm_bar-module_start]
 mov ax,es:[0x1a]
 cmp bx,ax
 jb .Lnorm_bar
 mov bx,ax
 dec bx
.Lnorm_bar:
 shl bx,2
 add bx,0x1500
 mov cl,es:[bx+3]
 mov ax,es:[bx+4]
 sub ax,es:[bx]
 div cl
 mov dx,cs:[sm_bt-module_start]
 cmp dl,al
 jb .Lnorm_beat
 mov dl,al
 dec dl
.Lnorm_beat:
 cmp dh,cl
 jb .Lnorm_tick
 mov dh,cl
 dec dh
.Lnorm_tick:
 mov al,dl
 mul cl
 add al,dh
 adc ah,0
 xor dx,dx
 add ax,es:[bx]
 adc dl,es:[bx+2]
 mov bx,es:[0x1c]
 mov cx,es:[0x1e]
 sub bx,1
 sbb cx,0
 cmp dx,cx
 jb .Lnorm_in
 ja .Lnorm_clamp
 cmp ax,bx
 jbe .Lnorm_in
.Lnorm_clamp:
 mov ax,bx
 mov dx,cx
.Lnorm_in:
 mov cs:[sm_dest-module_start],ax
 mov cs:[sm_dest-module_start+2],dx
 int 0xbe
 mov cs:[sm_bar-module_start],ax
 mov cs:[sm_bt-module_start],dx
 retf

/* F5 DO IT (DS = 2275). */
sm_doit:
 cld
 mov ax,cs:[sm_dest-module_start]
 mov dx,cs:[sm_dest-module_start+2]
 cmp ax,cs:[sm_t-module_start]
 jne .Ldo_move
 cmp dx,cs:[sm_t-module_start+2]
 jne .Ldo_move
sm_close:
 fj STEP_CS,STEP_BIND
.Ldo_move:
 les si,cs:[sm_ev-module_start]
 mov cx,1
 cmp byte ptr es:[si+4],0xf0
 jne .Ldo_count
 mov ax,es:[si+5]
 add ax,15
 jc sm_close
 shr ax,3
 inc ax
 mov cx,ax
 cmp cx,BUF_RECORDS
 ja sm_close
.Ldo_count:
 mov cs:[sm_n-module_start],cx
 /* stage the records, then stamp the new time on the header and the F8 trailer */
 push ds
 push es
 pop ds
 push BUF_SEG
 pop es
 xor di,di
 call sm_copy
 pop ds
 xor di,di
 call sm_stamp
 mov di,cs:[sm_n-module_start]
 dec di
 jz .Ldo_stamped
 shl di,3
 call sm_stamp
.Ldo_stamped:
 les si,cs:[sm_ev-module_start]
 int 0x78
 mov ax,cs:[sm_dest-module_start]
 mov dx,cs:[sm_dest-module_start+2]
 mov bl,0x0a
 int 0x87
 /* cursor on the empty end row of the destination time (as native INSERT) */
 xor ax,ax
 mov [SEL],al
 mov [ROW_TOP],ax
 mov [ROW_CUR],ax
 mov [SYSEX_SCROLL],ax
 mov [SYSEX_SCROLL+2],ax
 call sm_rows
.Ldo_down:
 fc STEP_CS,CURSOR_DOWN
 pushf
 call sm_rows
 popf
 jnc .Ldo_down
 mov cx,cs:[sm_n-module_start]
.Ldo_insert:
 push cx
 int 0x82
 pop cx
 loop .Ldo_insert
 push ds
 push BUF_SEG
 pop ds
 xor si,si
 mov cx,cs:[sm_n-module_start]
 call sm_copy
 pop ds
 /* keep the cursor: the refresh resets rows only when the time differs from 1954 */
 int 0x85
 mov [LAST_POS],ax
 mov [LAST_POS+2],dx
 jmp sm_close
sm_rows:
 near267b ROWS
 ret

/* CX records DS:SI -> ES:DI; 64 KiB segment steps as the native list code */
sm_copy:
 movsw
 movsw
 movsw
 movsw
 or si,si
 jnz .Lcopy_src
 mov ax,ds
 add ah,0x10
 mov ds,ax
.Lcopy_src:
 or di,di
 jnz .Lcopy_dst
 mov ax,es
 add ah,0x10
 mov es,ax
.Lcopy_dst:
 loop sm_copy
 ret

/* ES:DI record in the staging buffer: new time, high nibble of +2 kept */
sm_stamp:
 mov ax,cs:[sm_dest-module_start]
 mov es:[di],ax
 mov al,es:[di+2]
 and al,0xf0
 or al,cs:[sm_dest-module_start+2]
 mov es:[di+2],al
 ret

/* field table: variable, max, min, x, highlight width, pad */
sm_tab:
 .word sm_bar-module_start,999
 .byte 1,VALUE_X,0x13,0
 .word sm_bt-module_start,0x20
 .byte 1,VALUE_X+24,0x0d,0
 .word sm_bt-module_start+1,99
 .byte 0,VALUE_X+42,0x0d,0
code_end:
.balign 2,0
sm_ev: .word 0,0
sm_t: .word 0,0
sm_dest: .word 0,0
sm_tbar: .word 0
sm_tbt: .word 0
sm_bar: .word 0
sm_bt: .word 0
sm_n: .word 0
sm_f: .byte 0
.balign 2,0
module_end:

.endif /* xl_step_move */
