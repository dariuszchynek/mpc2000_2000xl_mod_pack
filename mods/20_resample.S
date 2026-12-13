/* RESAMPLE - assembly source sections (Classic).
 * Source only: no firmware, no original bytes, no build recipe. Sections of one feature are
 * not independent firmware patches; native hooks, placement and relocation must be supplied
 * separately for the exact target image. Each source file is preceded by a marker comment
 * with its file name; .include directives are replaced in place by the included file.
 * Where a table of original bytes was needed to verify a target image it is omitted here.
 */
/* ======== MPC2000 Classic (OS 1.72) ======== */
/* ---- resample.S ---- */
/* MPC2000 Classic — RESAMPLE (mods 2.0, resample01).
 *
 * PROGRAM ASSIGN, cursor on "Snd:" of the note line, OPEN WINDOW -> window "Resample":
 *     Velocity:127        1..127 (native byte editor)
 *         Gate: 1000ms    10..30000, pad hold time: used by looped sounds and NOTE OFF overlap
 *     F4 CANCEL / OPEN WINDOW: back to ASSIGN     F5 DO IT: render
 * DO IT: 1) stops the sequence (native STOP key slot, only when the transport runs),
 *        2) renders on the CPU what the DSP would play for this note (TUNE, transpose, sound
 *           tune, velocity, attack/decay/decay mode, mixer level/pan, HPF for FREQ 101..200;
 *           no LPF) into a NEW sound "<name>R" (R2..R9 when taken; when the suffix does not fit
 *           after the name it replaces the first characters).  The note keeps its sound.
 * Bit-exact reference: model.py.  Formulas: analysis/resample_classic/VOICE_PARAMS_PL.md.
 *
 * Segment MODULE_CS = 5400: code + initialised data at linear 0x54000 (released C03 area),
 * state and DMA buffers at offset DATA_OFF = linear 0x610B0 (free module reserve, 16-aligned,
 * DMA page 6).  One static SYS patch (build.py):
 *   3000:5013/5016  operands of "push 0B7Ch; push 5E34h" in the Snd field editor 3000:5012
 *                   -> OPEN WINDOW slot of the Snd field = MODULE_CS:rs_open
 */
.intel_syntax noprefix
.code16
.arch i186
.text
.equ MODULE_CS,   0x5400                 /* code: linear 0x54000 (released C03 area) */
.equ DATA_OFF,    0xd0b0                 /* state: linear 0x610B0 (module reserve), same segment */

.macro fcall seg, ip
    .byte 0x9a
    .word \ip, \seg
.endm
.macro fjmp seg, ip
    .byte 0xea
    .word \ip, \seg
.endm
/* near EXE main function (segment 0), returns through 0:046B retf */
.macro maincall ip
    push cs
    push offset .Lmain_ret_\@-module_start
    push 0x046b
    push 0
    push \ip
    retf
.Lmain_ret_\@:
.endm

/* SYS DS 491A */
.equ SYS_DS,      0x491a
.equ D_FIELD,     0x1dd2                 /* ASSIGN cursor field, 5 = Snd */
.equ D_PROG,      0x9d12                 /* far current program */
.equ D_NOTE,      0x8ce0                 /* current note 35..98 */
.equ D_MIXFLAG,   0x9d71                 /* STEREO mixer source: 0 program, else global */
.equ D_MIXGLOB,   0x9da0
.equ D_CC7,       0x9d78
.equ D_DIGIT,     0x8caa
.equ D_ERR,       0x039e
.equ D_MSG_PTR,   0x305e
.equ D_MSG_HIDE,  0x2e33
.equ D_POOL,      0x5184
.equ D_POOL_HEAD, 0x56a2
.equ POOL_COUNT,  130
.equ T_PITCH,     0x07f8                 /* R[t], t = 0 here, -240..240 */
.equ T_TIME,      0x09da
.equ T_PSIN,      0x0aa4
.equ T_CUT,       0x0b6e
/* EXE DS 1F31 */
.equ EXE_DS,      0x1f31
.equ X_SLOT_STOP, 0x0e10
.equ X_NOSLOT,    0x0ec0
.equ X_MS,        0x1070
/* window */
.equ VAL_X,       112
.equ Y_VEL,       22
.equ Y_GATE,      35
.equ GATE_MIN,    10
.equ GATE_MAX,    30000
/* render */
.equ K_RATE,      0x57db
.equ KILL_RATE,   3000
.equ BLOCK,       16
.equ CACHE,       32

module_start:

/* ===== OPEN WINDOW on the Snd field (far, event dispatcher). */
rs_open:
    push ds
    pusha
    push es
    push SYS_DS
    pop ds
    cmp byte ptr [D_FIELD], 5
    jne .Lopen_out
    call rec_ptr                         /* ES:BX = note record, CF = none */
    jc .Lopen_out
    mov ax, es:[bx]
    or ax, es:[bx+2]
    jz .Lopen_out                        /* Snd: OFF */
    fcall 0x3b7c, 0x62c4                 /* stop audition (as the native ASSIGN windows) */
    mov byte ptr cs:[w_line-module_start], 0
    push cs
    push offset w_events-module_start
    fcall 0x3000, 0x1ede
    call rs_setup
.Lopen_out:
    pop es
    popa
    pop ds
    retf

/* DS = 491A.  ES:BX = record of the current note, CF=1 when there is no program / bad note. */
rec_ptr:
    les bx, [D_PROG]
    mov ax, es
    or ax, bx
    jz .Lrec_none
    xor ax, ax
    mov al, [D_NOTE]
    sub ax, 35
    cmp ax, 63
    ja .Lrec_none
    imul ax, ax, 29
    add bx, ax
    add bx, 30
    clc
    ret
.Lrec_none:
    stc
    ret

/* Bind the native editor of the current line.  DS = 491A. */
rs_setup:
    push cs
    cmp byte ptr cs:[w_line-module_start], 0
    jne .Lsetup_gate
    push offset v_vel-module_start
    push 1
    push 127
    push 3
    push VAL_X
    push Y_VEL
    push 0
    push 0
    push 0
    push 0
    fcall 0x3b7c, 0x333e                 /* unsigned byte editor */
    ret
.Lsetup_gate:
    push offset v_gate-module_start
    push GATE_MIN
    push GATE_MAX
    push 5
    push VAL_X
    push Y_GATE
    push 0
    push 0
    push 0
    push 0
    fcall 0x3b7c, 0x32c8                 /* unsigned word editor (as "Time:") */
    mov byte ptr [D_DIGIT], 2            /* DATA wheel steps 100 ms */
    ret

rs_up:
    push ds
    push SYS_DS
    pop ds
    cmp byte ptr cs:[w_line-module_start], 0
    je .Lkey_done
    mov byte ptr cs:[w_line-module_start], 0
    jmp .Lkey_setup
rs_down:
    push ds
    push SYS_DS
    pop ds
    cmp byte ptr cs:[w_line-module_start], 0
    jne .Lkey_done
    mov byte ptr cs:[w_line-module_start], 1
.Lkey_setup:
    pusha
    push es
    call rs_setup
    pop es
    popa
.Lkey_done:
    pop ds
    retf

/* Event 32h: frame, labels, values, native highlight. */
rs_draw:
    push ds
    push SYS_DS
    pop ds
    pusha
    push es
    push cs
    push offset w_list-module_start
    fcall 0x3000, 0x1e0e
    push VAL_X
    push Y_VEL
    push 0
    xor ax, ax
    mov al, cs:[v_vel-module_start]
    push ax
    push 3
    fcall 0x3b7c, 0x01e0
    push VAL_X
    push Y_GATE
    push 0
    push word ptr cs:[v_gate-module_start]
    push 5
    fcall 0x3b7c, 0x01e0
    fcall 0x3b7c, 0x2df0
    pop es
    popa
    pop ds
    retf

/* F5 DO IT.  Leaves through 3000:5478 (ASSIGN entry, cursor stays on Snd). */
rs_doit:
    push ds
    pusha
    push es
    call stop_transport
    jc .Ldoit_back
    push SYS_DS
    pop ds
    call rs_job
.Ldoit_back:
    pop es
    popa
    pop ds
    fjmp 0x3000, 0x5478

/* Step 1 of DO IT: stop the sequence like the STOP key (slot 1F31:0E10 through the EXE
 * dispatcher 0:0627), only when the transport runs (predicate 0:1775).  CF=1: still running. */
stop_transport:
    push ds
    push EXE_DS
    pop ds
    maincall 0x1775
    jz .Lst_ok
    cmp word ptr [X_SLOT_STOP], X_NOSLOT
    je .Lst_busy
    mov bx, X_SLOT_STOP
    maincall 0x0627
    push EXE_DS
    pop ds
    mov si, [X_MS]
    mov di, 0                            /* poll limit independent of the timer */
.Lst_wait:
    maincall 0x1775
    jz .Lst_ok
    mov ax, [X_MS]
    sub ax, si
    cmp ax, 300
    jae .Lst_busy
    dec di
    jnz .Lst_wait
.Lst_busy:
    stc
    pop ds
    ret
.Lst_ok:
    clc
    pop ds
    ret

/* ===== the job.  DS = 491A.  Clobbers everything but DS. */
rs_job:
    call gather                          /* note, program, mixer and sound fields -> CS */
    jc .Ljob_ret
    call plan                            /* CF=1: the note is silent, nothing to render */
    jc .Ljob_ret
    call pick_name                       /* CF=1: error code in [D_ERR] */
    jc .Ljob_error
    fcall 0x3b7c, 0x27cc                 /* soft-stop all voices (as native sound edits) */
    push word ptr [D_MSG_PTR+2]
    push word ptr [D_MSG_PTR]
    fcall 0x3000, 0x1e0e                 /* "processing..." */
    push cs
    push offset lok-module_start
    fcall 0x3b7c, 0x78b2                 /* default sound record */
    push ds
    push cs
    pop ds
    push cs
    pop es
    cld
    mov si, offset nm-module_start
    mov di, offset lok-module_start
    mov cx, 17
    rep movsb                            /* name, 16 + 00 */
    mov al, [pl_stout-module_start]
    mov [lok-module_start+0x13], al
    mov ax, [pl_N-module_start]
    mov dx, [pl_N-module_start+2]
    mov [lok-module_start+0x18], ax      /* end */
    mov [lok-module_start+0x1a], dx
    mov [lok-module_start+0x1c], ax      /* length per plane */
    mov [lok-module_start+0x1e], dx
    pop ds
    push cs
    push offset lok-module_start+0x30
    push dx
    push ax
    xor ax, ax
    mov al, cs:[pl_stout-module_start]
    push ax
    fcall 0x3b7c, 0x1278                 /* allocate; [D_ERR] = 1 when memory is short */
    test ax, ax
    jz .Ljob_fail
    mov bx, cs:[lok-module_start+0x30]
    imul bx, bx, 10
    mov ax, [bx+D_POOL]
    mov cs:[d_base-module_start], ax
    mov ax, [bx+D_POOL+2]
    mov cs:[d_base-module_start+2], ax
    call render_all
    sub sp, 0x36
    mov di, sp
    push ss
    pop es
    push ds
    push cs
    pop ds
    mov si, offset lok-module_start
    mov cx, 27
    cld
    rep movsw
    pop ds
    fcall 0x3b7c, 0x7566                 /* add the sound (record by value) */
    or ax, dx
    jnz .Ljob_done
    push word ptr cs:[lok-module_start+0x30]
    fcall 0x3000, 0x25ca                 /* free the fresh block (top: no hole) */
    mov word ptr [D_ERR], 9
.Ljob_fail:
    push ds
    push D_MSG_HIDE
    fcall 0x3000, 0x1e0e
.Ljob_error:
    fcall 0x3b7c, 0x0ab0                 /* native message for [D_ERR] */
    ret
.Ljob_done:
    push ds
    push D_MSG_HIDE
    fcall 0x3000, 0x1e0e
.Ljob_ret:
    ret

/* DS = 491A.  Copies the inputs of plan() to CS.
 * CF=1: no record / Snd OFF / the sound PCM is not a live RAM block. */
gather:
    call rec_ptr
    jc .Lg_ret
    mov al, es:[bx+0x05]
    mov cs:[r_mode-module_start], al
    mov al, es:[bx+0x0a]
    mov cs:[r_overlap-module_start], al
    mov ax, es:[bx+0x0d]
    mov cs:[r_tune-module_start], ax
    mov al, es:[bx+0x0f]
    mov cs:[r_attack-module_start], al
    mov al, es:[bx+0x10]
    mov cs:[r_decay-module_start], al
    mov al, es:[bx+0x11]
    mov cs:[r_dmode-module_start], al
    mov al, es:[bx+0x12]
    mov cs:[r_freq-module_start], al
    mov al, es:[bx+0x13]
    mov cs:[r_reson-module_start], al
    mov al, es:[bx+0x14]
    mov cs:[r_fatt-module_start], al
    mov al, es:[bx+0x15]
    mov cs:[r_fdec-module_start], al
    mov al, es:[bx+0x16]
    mov cs:[r_famt-module_start], al
    mov al, es:[bx+0x17]
    mov cs:[r_vlev-module_start], al
    mov al, es:[bx+0x18]
    mov cs:[r_vatt-module_start], al
    mov al, es:[bx+0x19]
    mov cs:[r_vstart-module_start], al
    mov al, es:[bx+0x1a]
    mov cs:[r_vfreq-module_start], al
    mov al, es:[bx+0x1c]
    mov cs:[r_vpitch-module_start], al
    les si, es:[bx]                      /* ES:SI = sound header (record +0) */
    mov ax, es
    or ax, si
    jz .Lg_bad
    /* sound header */
    push ds
    push cs
    pop ds
    mov al, es:[si+0x11]
    mov [s_level-module_start], al
    mov al, es:[si+0x12]
    mov [s_tune-module_start], al
    mov al, es:[si+0x13]
    mov [s_stereo-module_start], al
    mov al, es:[si+0x24]
    mov [s_loopon-module_start], al
    mov ax, es:[si+0x30]
    mov [s_handle-module_start], ax
    mov di, offset s_start-module_start
    mov cx, 8                            /* start, end, length, loop length: 4 dwords */
.Lg_copy:
    mov ax, es:[si+0x14]
    mov [di], ax
    add si, 2
    add di, 2
    loop .Lg_copy
    pop ds
    /* program: transpose byte, mixer record */
    xor ax, ax
    mov al, [D_NOTE]
    sub ax, 35
    imul di, ax, 6
    les bx, [D_PROG]
    mov al, es:[bx+0x1d]
    mov cs:[p_trans-module_start], al
    cmp byte ptr [D_MIXFLAG], 0
    je .Lg_progmix
    push ds
    pop es
    mov bx, D_MIXGLOB
    jmp .Lg_mix
.Lg_progmix:
    add bx, 0x75e
.Lg_mix:
    mov al, es:[bx+di]
    mov cs:[m_level-module_start], al
    mov al, es:[bx+di+1]
    cmp al, 100
    jbe .Lg_pan
    mov al, 50
.Lg_pan:
    mov cs:[m_pan-module_start], al
    mov al, [D_CC7]
    mov cs:[m_cc7-module_start], al
    /* PCM block: live, RAM */
    mov ax, cs:[s_handle-module_start]
    cmp ax, POOL_COUNT
    jae .Lg_bad
    mov bx, [D_POOL_HEAD]
    mov cx, POOL_COUNT
.Lg_find:
    cmp bx, POOL_COUNT
    jae .Lg_bad
    cmp bx, ax
    je .Lg_found
    imul di, bx, 10
    mov bx, [di+D_POOL+8]
    loop .Lg_find
.Lg_bad:
    stc
.Lg_ret:
    ret
.Lg_found:
    imul di, ax, 10
    mov ax, [di+D_POOL]
    mov dx, [di+D_POOL+2]
    test dh, 0x01                        /* ROM / flash sound */
    jnz .Lg_bad
    mov cs:[s_base-module_start], ax
    mov cs:[s_base-module_start+2], dx
    mov ax, cs:[s_len-module_start]
    or ax, cs:[s_len-module_start+2]
    jz .Lg_bad
    clc
    ret

/* ===== plan(): model.py plan().  DS = 491A (tables); results to CS.  CF=1: silent. */
plan:
    xor bx, bx
    mov bl, cs:[v_vel-module_start]
    cmp bl, 1
    jae .Lp_v1
    mov bl, 1
.Lp_v1:
    cmp bl, 127
    jbe .Lp_v2
    mov bl, 127
.Lp_v2:
    mov cs:[q_v-module_start], bx
    /* pitch */
    mov al, cs:[r_vpitch-module_start]
    cbw
    imul bx
    mov cx, 127
    idiv cx
    mov si, ax                           /* trunc(V*VP/127) */
    add si, cs:[r_tune-module_start]
    mov al, cs:[s_tune-module_start]
    cbw
    add si, ax
    mov al, cs:[p_trans-module_start]
    mov ah, 0
    cmp al, 0xff
    jne .Lp_tr1
    mov ax, -36
    jmp .Lp_tr3
.Lp_tr1:
    cmp al, 0x47
    jbe .Lp_tr2
    xor ax, ax
    jmp .Lp_tr3
.Lp_tr2:
    sub ax, 35
.Lp_tr3:
    imul ax, ax, 10
    add si, ax                           /* t */
    cmp si, -360
    jge .Lp_t1
    mov si, -360
.Lp_t1:
    cmp si, 360
    jle .Lp_t2
    mov si, 360
.Lp_t2:
    cmp si, -240
    jge .Lp_t3
    lea bx, [si+120]
    shl bx, 1
    mov ax, [bx+T_PITCH]
    shr ax, 1
    jmp .Lp_step
.Lp_t3:
    cmp si, 240
    jle .Lp_t4
    lea bx, [si-120]
    shl bx, 1
    mov ax, [bx+T_PITCH]
    shl ax, 1
    jnc .Lp_t5
    mov ax, 0x7fff
.Lp_t5:
    cmp ax, 0x7fff
    jbe .Lp_step
    mov ax, 0x7fff
    jmp .Lp_step
.Lp_t4:
    mov bx, si
    shl bx, 1
    mov ax, [bx+T_PITCH]
.Lp_step:
    mov cs:[pl_step-module_start], ax
    /* peak: Lv = (12700 + (V-127)*VL)/100; P = ((Lv*SL) << 16)/50801 */
    mov ax, cs:[q_v-module_start]
    sub ax, 127
    xor cx, cx
    mov cl, cs:[r_vlev-module_start]
    imul cx
    add ax, 12700
    cwd
    mov cx, 100
    idiv cx
    xor cx, cx
    mov cl, cs:[s_level-module_start]
    mul cx                               /* Lv*SL <= 32385 */
    mov dx, ax
    xor ax, ax
    mov cx, 50801
    div cx
    cmp ax, 0x7fff
    jbe .Lp_p
    mov ax, 0x7fff
.Lp_p:
    test ax, ax
    jz .Lp_silent
    mov cs:[pl_P-module_start], ax
    /* A_ms, D_ms, start offset */
    mov ax, 128
    sub ax, cs:[q_v-module_start]
    mov cs:[q_128v-module_start], ax
    mov dl, cs:[r_vatt-module_start]
    call tidx_v                          /* AX = T[((128-V)*VA)/127] */
    mov cx, ax
    mov al, cs:[r_attack-module_start]
    call tval
    add ax, cx
    mov cs:[q_ams-module_start], ax      /* A_ms */
    mov al, cs:[r_decay-module_start]
    call tval
    mov cs:[q_dms-module_start], ax      /* D_ms */
    mov dl, cs:[r_vstart-module_start]
    call tidx_v
    mov bx, 441
    mul bx
    xor cx, cx
    mov bx, 10
    call udiv32                          /* start_off */
    add ax, cs:[s_start-module_start]
    adc dx, cs:[s_start-module_start+2]
    mov cs:[pl_start-module_start], ax
    mov cs:[pl_start-module_start+2], dx
    mov bx, cs:[s_end-module_start]
    mov cx, cs:[s_end-module_start+2]
    mov cs:[pl_end-module_start], bx
    mov cs:[pl_end-module_start+2], cx
    /* lim = min(end, length) */
    mov di, cs:[s_len-module_start]
    mov bp, cs:[s_len-module_start+2]
    cmp bp, cx
    jb .Lp_lim
    ja .Lp_lim_end
    cmp di, bx
    jb .Lp_lim
.Lp_lim_end:
    mov di, bx
    mov bp, cx
.Lp_lim:
    mov cs:[pl_lim-module_start], di
    mov cs:[pl_lim-module_start+2], bp
    /* loop */
    mov byte ptr cs:[pl_loop-module_start], 0
    mov word ptr cs:[pl_looplen-module_start], 0
    mov word ptr cs:[pl_looplen-module_start+2], 0
    cmp byte ptr cs:[s_loopon-module_start], 0
    je .Lp_noloop
    mov di, cs:[s_looplen-module_start]
    mov bp, cs:[s_looplen-module_start+2]
    mov si, di
    or si, bp
    jz .Lp_noloop
    cmp bp, cx                           /* loop_len = min(loop_len, end) */
    jb .Lp_ll
    ja .Lp_ll_end
    cmp di, bx
    jbe .Lp_ll
.Lp_ll_end:
    mov di, bx
    mov bp, cx
.Lp_ll:
    mov si, di
    or si, bp
    jz .Lp_noloop
    mov cs:[pl_looplen-module_start], di
    mov cs:[pl_looplen-module_start+2], bp
    mov byte ptr cs:[pl_loop-module_start], 1
.Lp_noloop:
    /* end <= start -> silent; len_ms = 10*(end-start)/441 - (loop ? 0 : 30) */
    sub bx, ax
    sbb cx, dx
    jc .Lp_silent
    mov ax, bx
    or ax, cx
    jz .Lp_silent
    mov ax, bx
    mov dx, cx
    mov bx, 10
    call mul32
    xor cx, cx
    mov bx, 441
    call udiv32
    cmp byte ptr cs:[pl_loop-module_start], 0
    jne .Lp_len
    sub ax, 30
    sbb dx, 0
    jc .Lp_silent
.Lp_len:
    mov bx, ax
    or bx, dx
    jz .Lp_silent
    /* play_ms = (len_ms << 12)/step */
    mov cx, 12
.Lp_shl:
    shl ax, 1
    rcl dx, 1
    loop .Lp_shl
    xor cx, cx
    mov bx, cs:[pl_step-module_start]
    call udiv32
    mov cs:[q_play-module_start], ax
    mov cs:[q_play-module_start+2], dx
    /* Ps = P*step */
    mov ax, cs:[pl_P-module_start]
    mul word ptr cs:[pl_step-module_start]
    mov cs:[q_ps-module_start], ax
    mov cs:[q_ps-module_start+2], dx
    /* rA */
    mov ax, cs:[q_ams-module_start]
    test ax, ax
    jnz .Lp_ra1
    mov ax, cs:[pl_P-module_start]
    jmp .Lp_ra2
.Lp_ra1:
    call rate_ms                         /* AX = max(1, round(Ps/(K*ms))), saturated 16 bit */
.Lp_ra2:
    cmp ax, cs:[pl_P-module_start]
    jbe .Lp_ra3
    mov ax, cs:[pl_P-module_start]
.Lp_ra3:
    mov cs:[pl_rA-module_start], ax
    /* rD */
    mov ax, cs:[q_dms-module_start]
    test ax, ax
    jnz .Lp_rd1
    mov ax, 0x7fff
    jmp .Lp_rd2
.Lp_rd1:
    call rate_ms
.Lp_rd2:
    mov cs:[pl_rD-module_start], ax
    /* a_ms, d_ms */
    mov ax, cs:[pl_P-module_start]
    shl ax, 1
    xor dx, dx
    div word ptr cs:[pl_rA-module_start]
    xor dx, dx
    mov cx, 11
    div cx
    mov cs:[q_a-module_start], ax
    mov ax, cs:[pl_P-module_start]
    shl ax, 1
    xor dx, dx
    div word ptr cs:[pl_rD-module_start]
    xor dx, dx
    div cx
    mov cs:[q_d-module_start], ax
    cmp byte ptr cs:[pl_loop-module_start], 0
    jne .Lp_rdclamp
    /* one-shot fitting (play_ms is small in both branches) */
    mov bx, cs:[q_play-module_start]
    cmp word ptr cs:[q_play-module_start+2], 0
    jne .Lp_rdclamp
    cmp ax, bx
    jbe .Lp_fit2
    mov cs:[q_d-module_start], bx        /* d_ms = play_ms, a_ms = 0, rA = P */
    mov word ptr cs:[q_a-module_start], 0
    mov ax, cs:[pl_P-module_start]
    mov cs:[pl_rA-module_start], ax
    mov ax, bx
    call rate_ms_z
    mov cs:[pl_rD-module_start], ax
    jmp .Lp_rdclamp
.Lp_fit2:
    mov dx, cs:[q_a-module_start]
    add dx, ax
    jc .Lp_fit3
    cmp dx, bx
    jbe .Lp_rdclamp
.Lp_fit3:
    sub bx, ax
    mov cs:[q_a-module_start], bx        /* a_ms = play_ms - d_ms; rD from a_ms [sic] */
    mov ax, bx
    call rate_ms_z
    mov cs:[pl_rD-module_start], ax
.Lp_rdclamp:
    cmp word ptr cs:[pl_rD-module_start], 0x7fff
    jbe .Lp_sched
    mov word ptr cs:[pl_rD-module_start], 0x7fff
.Lp_sched:
    call schedule
    call mixer
    call hpf_plan
    clc
    ret
.Lp_silent:
    stc
    ret

/* AL = index (clamped to 100) -> AX = T[index].  DS = 491A.  Keeps CX, DX. */
tval:
    push bx
    xor bx, bx
    mov bl, al
    cmp bl, 100
    jbe .Ltv
    mov bl, 100
.Ltv:
    shl bx, 1
    mov ax, [bx+T_TIME]
    pop bx
    ret
/* DL = velocity amount -> AX = T[((128-V)*DL)/127].  Keeps CX. */
tidx_v:
    push cx
    xor ax, ax
    mov al, dl
    mul word ptr cs:[q_128v-module_start]
    mov cx, 127
    div cx
    call tval
    pop cx
    ret
/* AX = ms (> 0) -> AX = max(1, round(Ps/(K*ms))) saturated to 0xFFFF.  rate_ms_z: ms = 0 -> 7FFF */
rate_ms_z:
    test ax, ax
    jnz rate_ms
    mov ax, 0x7fff
    ret
rate_ms:
    push bx
    push cx
    mov bx, K_RATE
    mul bx                               /* DX:AX = K*ms */
    mov bx, ax
    mov cx, dx                           /* den */
    shr dx, 1
    rcr ax, 1                            /* den/2 */
    add ax, cs:[q_ps-module_start]
    adc dx, cs:[q_ps-module_start+2]
    call udiv32
    test dx, dx
    jz .Lrm1
    mov ax, 0xffff
.Lrm1:
    test ax, ax
    jnz .Lrm2
    inc ax
.Lrm2:
    pop cx
    pop bx
    ret

/* schedule (model.py "schedule in 10 ms ticks").  Uses q_a, q_d, q_play, v_gate. */
schedule:
    mov ax, cs:[v_gate-module_start]
    xor dx, dx
    mov bx, 10
    div bx
    inc ax
    mov cs:[q_noff-module_start], ax     /* note_off tick */
    mov al, cs:[r_mode-module_start]
    and al, 3
    cmp al, 3
    je .Ls_dstart
    cmp byte ptr cs:[r_dmode-module_start], 1
    jne .Ls_end
.Ls_dstart:
    mov ax, cs:[q_a-module_start]
    add ax, 5
    xor dx, dx
    mov bx, 10
    div bx
    cmp ax, 2
    jae .Ls_ds1
    mov ax, 2
.Ls_ds1:
    mov cs:[q_dec-module_start], ax
    mov word ptr cs:[q_dec-module_start+2], 0
    mov ax, cs:[q_a-module_start]
    add ax, cs:[q_d-module_start]
    add ax, 5
    xor dx, dx
    div bx
    cmp ax, 1
    jae .Ls_ds2
    mov ax, 1
.Ls_ds2:
    mov cs:[q_stop-module_start], ax
    mov word ptr cs:[q_stop-module_start+2], 0
    cmp byte ptr cs:[pl_loop-module_start], 0
    jne .Ls_noff
    cmp byte ptr cs:[r_overlap-module_start], 2
    jne .Ls_ticks
.Ls_noff:
    mov ax, cs:[q_noff-module_start]     /* stop = min(stop, note_off) */
    cmp word ptr cs:[q_stop-module_start+2], 0
    jne .Ls_noff1
    cmp ax, cs:[q_stop-module_start]
    jae .Ls_ticks
.Ls_noff1:
    mov cs:[q_stop-module_start], ax
    mov word ptr cs:[q_stop-module_start+2], 0
    jmp .Ls_ticks
.Ls_end:
    cmp byte ptr cs:[pl_loop-module_start], 0
    je .Ls_oneshot
    mov ax, cs:[q_noff-module_start]     /* loop, DECAY END */
    mov cs:[q_dec-module_start], ax
    mov word ptr cs:[q_dec-module_start+2], 0
    mov ax, cs:[q_d-module_start]
    add ax, 5
    xor dx, dx
    mov bx, 10
    div bx
    cmp ax, 2
    jae .Ls_l1
    mov ax, 2
.Ls_l1:
    add ax, cs:[q_noff-module_start]
    mov cs:[q_stop-module_start], ax
    mov word ptr cs:[q_stop-module_start+2], 0
    jmp .Ls_ticks
.Ls_oneshot:
    mov ax, cs:[q_play-module_start]     /* dec = max(2, (play - d + 5)/10) */
    mov dx, cs:[q_play-module_start+2]
    sub ax, cs:[q_d-module_start]
    sbb dx, 0
    add ax, 5
    adc dx, 0
    xor cx, cx
    mov bx, 10
    call udiv32
    call max2_dx
    mov cs:[q_dec-module_start], ax
    mov cs:[q_dec-module_start+2], dx
    mov ax, cs:[q_play-module_start]     /* stop = max(1, (play + 5)/10) */
    mov dx, cs:[q_play-module_start+2]
    add ax, 5
    adc dx, 0
    xor cx, cx
    mov bx, 10
    call udiv32
    test dx, dx
    jnz .Ls_o1
    test ax, ax
    jnz .Ls_o1
    inc ax
.Ls_o1:
    mov cs:[q_stop-module_start], ax
    mov cs:[q_stop-module_start+2], dx
    cmp byte ptr cs:[r_overlap-module_start], 2
    je .Ls_noff
.Ls_ticks:
    /* dec_s, stop_s; att_n = min; dec_n = stop_s - att_n; N = stop_s + kill_n */
    mov ax, cs:[q_dec-module_start]
    mov dx, cs:[q_dec-module_start+2]
    mov bx, 441
    call mul32
    mov si, ax
    mov di, dx                           /* dec_s */
    mov ax, cs:[q_stop-module_start]
    mov dx, cs:[q_stop-module_start+2]
    call mul32                           /* stop_s */
    mov cs:[pl_N-module_start], ax
    mov cs:[pl_N-module_start+2], dx
    cmp di, dx
    jb .Ls_t1
    ja .Ls_t2
    cmp si, ax
    jbe .Ls_t1
.Ls_t2:
    mov si, ax
    mov di, dx
.Ls_t1:
    mov cs:[pl_attn-module_start], si
    mov cs:[pl_attn-module_start+2], di
    sub ax, si
    sbb dx, di
    mov cs:[pl_decn-module_start], ax
    mov cs:[pl_decn-module_start+2], dx
    mov ax, cs:[pl_P-module_start]       /* kill_n = (P*256 + 2999)/3000 */
    mov dx, ax
    shr dx, 8
    shl ax, 8
    add ax, KILL_RATE-1
    adc dx, 0
    xor cx, cx
    mov bx, KILL_RATE
    call udiv32
    add cs:[pl_N-module_start], ax
    adc cs:[pl_N-module_start+2], dx
    ret
max2_dx:
    test dx, dx
    jnz .Lm2
    cmp ax, 2
    jae .Lm2
    mov ax, 2
.Lm2:
    ret

/* mixer: L/R bytes (3000:3374), gains (g*16384 + 90)/180, stereo out.  DS = 491A. */
mixer:
    mov al, cs:[m_level-module_start]
    imul byte ptr cs:[m_cc7-module_start]
    cwd
    mov cx, 127
    idiv cx
    mov si, ax                           /* si */
    xor bx, bx
    mov bl, cs:[m_pan-module_start]
    shl bx, 1
    mov ax, [bx+T_PSIN]
    mul si
    mov al, ah
    xor ah, ah
    mov cs:[pl_R-module_start], ax
    mov bx, 200
    sub bl, cs:[m_pan-module_start]
    sub bl, cs:[m_pan-module_start]
    mov ax, [bx+T_PSIN]
    mul si
    mov al, ah
    xor ah, ah
    mov cs:[pl_L-module_start], ax
    call gq
    mov cs:[pl_gL-module_start], ax
    mov ax, cs:[pl_R-module_start]
    call gq
    mov cs:[pl_gR-module_start], ax
    mov al, cs:[s_stereo-module_start]
    test al, al
    jnz .Lmx_st
    cmp byte ptr cs:[m_pan-module_start], 50
    je .Lmx_set
.Lmx_st:
    mov al, 1
.Lmx_set:
    mov cs:[pl_stout-module_start], al
    ret
gq:
    mov cx, 16384
    mul cx
    add ax, 90
    adc dx, 0
    mov cx, 180
    div cx
    ret

/* HPF plan (FREQ 101..200).  DS = 491A. */
hpf_plan:
    mov byte ptr cs:[h_on-module_start], 0
    mov al, cs:[r_freq-module_start]
    cmp al, 100
    jbe .Lh_ret
    mov byte ptr cs:[h_on-module_start], 1
    sub al, 100
    cmp al, 99
    jbe .Lh_f
    mov al, 99
.Lh_f:
    xor ah, ah
    mov si, ax                           /* F */
    mov al, cs:[r_vfreq-module_start]
    mul byte ptr cs:[q_v-module_start]
    xor dx, dx
    mov cx, 127
    div cx
    add ax, si
    cmp ax, 100
    jbe .Lh_s
    mov ax, 100
.Lh_s:
    mov si, ax                           /* s */
    mov bl, cs:[r_famt-module_start]
    xor bh, bh
    add ax, bx
    cmp ax, 100
    jbe .Lh_t
    mov ax, 100
.Lh_t:
    mov di, ax                           /* t */
    mov ax, si
    mov ah, al
    xor al, al
    mov cs:[h_s88-module_start], ax
    mov ax, di
    mov ah, al
    xor al, al
    mov cs:[h_t88-module_start], ax
    sub di, si                           /* delta */
    mov al, cs:[r_reson-module_start]
    and ax, 15
    mov cs:[h_reso-module_start], ax
    mov byte ptr cs:[h_env-module_start], 0
    mov byte ptr cs:[h_fall-module_start], 0
    mov word ptr cs:[h_incup-module_start], 0
    mov word ptr cs:[h_incdn-module_start], 0
    test di, di
    jz .Lh_ret
    mov ax, 1095
    mul di
    shr dx, 1
    rcr ax, 1
    mov bp, ax                           /* 1095*delta/2 */
    mov al, cs:[r_fatt-module_start]
    call tval
    mov si, ax                           /* T[FA] */
    call hpf_rate
    mov cs:[h_env-module_start], al
    mov ax, si
    call hpf_inc
    mov cs:[h_incup-module_start], ax
    mov ax, si                           /* fdec_s = (max(1,T[FA])/10 + 2)*441 */
    test ax, ax
    jnz .Lh_fd
    inc ax
.Lh_fd:
    xor dx, dx
    mov bx, 10
    div bx
    add ax, 2
    mov bx, 441
    mul bx
    mov cs:[h_fdec-module_start], ax
    mov cs:[h_fdec-module_start+2], dx
    mov al, cs:[r_fdec-module_start]
    call tval
    mov si, ax
    call hpf_rate
    mov cs:[h_fall-module_start], al
    mov ax, si
    call hpf_inc
    mov cs:[h_incdn-module_start], ax
.Lh_ret:
    ret
/* SI = T -> AL = ((1095*delta/2)/max(1,T) != 0).  BP = 1095*delta/2. */
hpf_rate:
    mov cx, si
    test cx, cx
    jnz .Lhr
    inc cx
.Lhr:
    mov ax, bp
    xor dx, dx
    div cx
    test ax, ax
    mov al, 0
    jz .Lhr_z
    inc al
.Lhr_z:
    ret
/* AX = T, DI = delta -> AX = T == 0 ? 0 : max(1, delta*40960/(T*441)) */
hpf_inc:
    test ax, ax
    jz .Lhi_ret
    mov bx, 441
    mul bx
    mov bx, ax
    mov cx, dx
    mov ax, 40960
    mul di
    call udiv32
    test ax, ax
    jnz .Lhi_ret
    inc ax
.Lhi_ret:
    ret

/* ===== helpers */
/* DX:AX * BX -> DX:AX (low 32 bits) */
mul32:
    push si
    mov si, ax
    mov ax, dx
    mul bx
    xchg ax, si
    mul bx
    add dx, si
    pop si
    ret
/* DX:AX / CX:BX -> DX:AX (unsigned, CX:BX > 0, < 2^31) */
udiv32:
    push bp
    push si
    push di
    xor si, si
    xor di, di
    mov bp, 32
.Lud:
    shl ax, 1
    rcl dx, 1
    rcl si, 1
    rcl di, 1
    cmp di, cx
    jb .Lud_no
    ja .Lud_sub
    cmp si, bx
    jb .Lud_no
.Lud_sub:
    sub si, bx
    sbb di, cx
    inc ax
.Lud_no:
    dec bp
    jnz .Lud
    pop di
    pop si
    pop bp
    ret

/* ===== pick_name: nm = name + suffix, first free of R, R2..R9.  DS = 491A.
 * CF=1: [D_ERR] set (8 all taken, 9 directory full). */
pick_name:
    mov word ptr cs:[q_k-module_start], 1
.Ln_try:
    call make_name
    push cs
    push offset nm-module_start
    push 1
    fcall 0x3b7c, 0xb1fe
    test ax, ax
    jnz .Ln_ok
    cmp word ptr [D_ERR], 8
    jne .Ln_err
    inc word ptr cs:[q_k-module_start]
    cmp word ptr cs:[q_k-module_start], 9
    jbe .Ln_try
    mov word ptr [D_ERR], 8
.Ln_err:
    stc
    ret
.Ln_ok:
    clc
    ret
/* nm := source name (16, spaces) with suffix "R" / "Rk" after the last non-space,
 * or over the first characters when it does not fit. */
make_name:
    push ds
    call rec_ptr                         /* re-read the sound pointer */
    les si, es:[bx]
    push es
    pop ds
    push cs
    pop es
    mov di, offset nm-module_start
    mov cx, 16
    cld
.Lmn_copy:
    lodsb
    test al, al
    jnz .Lmn_ch
    mov al, ' '
    dec si                               /* keep padding with spaces after 00 */
.Lmn_ch:
    stosb
    loop .Lmn_copy
    mov byte ptr es:[di], 0
    push cs
    pop ds
    mov bx, 15                           /* last non-space */
.Lmn_last:
    cmp byte ptr [nm-module_start+bx], ' '
    jne .Lmn_found
    dec bx
    jns .Lmn_last
.Lmn_found:
    inc bx                               /* first free position (0..16) */
    mov cx, 1
    cmp word ptr [q_k-module_start], 1
    je .Lmn_len
    inc cx
.Lmn_len:
    mov ax, bx
    add ax, cx
    cmp ax, 16
    jbe .Lmn_put
    xor bx, bx                           /* does not fit: replace the first characters */
.Lmn_put:
    mov byte ptr [nm-module_start+bx], 'R'
    cmp cx, 1
    je .Lmn_done
    mov al, [q_k-module_start]
    add al, '0'
    mov [nm-module_start+bx+1], al
.Lmn_done:
    pop ds
    ret

/* ===== render.  DS = 491A on entry/exit. */
render_all:
    push ds
    push cs
    pop ds
    mov ax, [d_base-module_start]
    mov dx, [d_base-module_start+2]
    mov [r_out-module_start], ax
    mov [r_out-module_start+2], dx
    mov ax, [s_base-module_start]
    mov dx, [s_base-module_start+2]
    mov bx, [pl_gL-module_start]
    call render_plane
    cmp byte ptr [pl_stout-module_start], 0
    je .Lra_done
    /* right output plane: d_base + wyr16(N) */
    mov ax, [pl_N-module_start]
    mov dx, [pl_N-module_start+2]
    add ax, 15
    adc dx, 0
    and al, 0xf0
    add ax, [d_base-module_start]
    adc dx, [d_base-module_start+2]
    mov [r_out-module_start], ax
    mov [r_out-module_start+2], dx
    mov ax, [s_base-module_start]
    mov dx, [s_base-module_start+2]
    cmp byte ptr [s_stereo-module_start], 0
    je .Lra_r
    mov bx, [s_len-module_start]         /* right source plane: base + wyr16(length) */
    mov cx, [s_len-module_start+2]
    add bx, 15
    adc cx, 0
    and bl, 0xf0
    add ax, bx
    adc dx, cx
.Lra_r:
    mov bx, [pl_gR-module_start]
    call render_plane
.Lra_done:
    pop ds
    ret

/* DS = CS.  DX:AX = source plane base, BX = gain, r_out = destination.  model.py render_plane(). */
render_plane:
    mov [r_src-module_start], ax
    mov [r_src-module_start+2], dx
    mov [r_gain-module_start], bx
    mov ax, [pl_start-module_start]
    mov [r_ipos-module_start], ax
    mov ax, [pl_start-module_start+2]
    mov [r_ipos-module_start+2], ax
    xor ax, ax
    mov [r_frac-module_start], ax
    mov [r_env-module_start], ax
    mov [r_env-module_start+2], ax
    mov [h_b32-module_start], ax
    mov [h_b32-module_start+2], ax
    mov [h_l32-module_start], ax
    mov [h_l32-module_start+2], ax
    mov [h_b16-module_start], ax
    mov [h_l16-module_start], ax
    mov [r_k-module_start], ax
    mov [r_loop0-module_start], ax
    mov byte ptr [r_cvalid-module_start], 0
    mov ax, [pl_N-module_start]
    mov [r_nleft-module_start], ax
    mov ax, [pl_N-module_start+2]
    mov [r_nleft-module_start+2], ax
    mov ax, [pl_rA-module_start]         /* inc_a = rA << 5, dec_d = rD << 5 */
    xor dx, dx
    mov cx, 5
.Lrp_sh:
    shl ax, 1
    rcl dx, 1
    loop .Lrp_sh
    mov [r_inca-module_start], ax
    mov [r_inca-module_start+2], dx
    mov ax, [pl_rD-module_start]
    xor dx, dx
    mov cx, 5
.Lrp_sh2:
    shl ax, 1
    rcl dx, 1
    loop .Lrp_sh2
    mov [r_decd-module_start], ax
    mov [r_decd-module_start+2], dx
    mov ax, [pl_P-module_start]          /* P256 */
    mov dx, ax
    shr dx, 8
    shl ax, 8
    mov [r_p256-module_start], ax
    mov [r_p256-module_start+2], dx
    /* phases */
    mov byte ptr [r_phase-module_start], 0
    mov ax, [pl_attn-module_start]
    mov dx, [pl_attn-module_start+2]
    mov bx, ax
    or bx, dx
    jnz .Lrp_ph
    mov byte ptr [r_phase-module_start], 1
    mov ax, [pl_decn-module_start]
    mov dx, [pl_decn-module_start+2]
    mov bx, ax
    or bx, dx
    jnz .Lrp_ph
    mov byte ptr [r_phase-module_start], 2
.Lrp_ph:
    mov [r_left-module_start], ax
    mov [r_left-module_start+2], dx
    /* loop0 = S(end - loop_len) */
    cmp byte ptr [pl_loop-module_start], 0
    je .Lrp_l0
    mov ax, [pl_end-module_start]
    mov dx, [pl_end-module_start+2]
    sub ax, [pl_looplen-module_start]
    sbb dx, [pl_looplen-module_start+2]
    cmp dx, [pl_lim-module_start+2]
    jb .Lrp_l0r
    ja .Lrp_l0
    cmp ax, [pl_lim-module_start]
    jae .Lrp_l0
.Lrp_l0r:
    add ax, [r_src-module_start]
    adc dx, [r_src-module_start+2]
    mov cx, 1
    mov si, offset cache-module_start
    call dma_read
    mov ax, [cache-module_start]
    mov [r_loop0-module_start], ax
.Lrp_l0:
    /* filter state */
    cmp byte ptr [h_on-module_start], 0
    je .Lrp_loop
    mov ax, [h_s88-module_start]
    mov [h_idx-module_start], ax
    mov byte ptr [h_fph-module_start], 3
    cmp byte ptr [h_env-module_start], 0
    je .Lrp_fc
    mov byte ptr [h_fph-module_start], 0
    cmp word ptr [h_incup-module_start], 0
    jne .Lrp_fc
    mov ax, [h_t88-module_start]
    mov [h_idx-module_start], ax
    mov byte ptr [h_fph-module_start], 1
.Lrp_fc:
    mov ax, [h_fdec-module_start]
    mov [h_fcount-module_start], ax
    mov ax, [h_fdec-module_start+2]
    mov [h_fcount-module_start+2], ax
.Lrp_loop:
    mov ax, [r_nleft-module_start]
    or ax, [r_nleft-module_start+2]
    jz .Lrp_tail
    cmp word ptr [r_k-module_start], 0
    jne .Lrp_sample
    cmp byte ptr [h_on-module_start], 0
    je .Lrp_sample
    call filter_block
.Lrp_sample:
    call one_sample                      /* AX = output word */
    mov bx, [r_k-module_start]
    shl bx, 1
    mov [bx+outbuf-module_start], ax
    inc word ptr [r_k-module_start]
    sub word ptr [r_nleft-module_start], 1
    sbb word ptr [r_nleft-module_start+2], 0
    cmp word ptr [r_k-module_start], BLOCK
    jne .Lrp_loop
    call flush_out
    jmp .Lrp_loop
.Lrp_tail:
    mov bx, [r_k-module_start]
    test bx, bx
    jz .Lrp_ret
.Lrp_zero:
    shl bx, 1                            /* zero the words [N, wyr16(N)) of the plane */
    mov word ptr [bx+outbuf-module_start], 0
    shr bx, 1
    inc bx
    cmp bx, BLOCK
    jb .Lrp_zero
    call flush_out
.Lrp_ret:
    ret

/* DS = CS.  Write outbuf (16 words) to r_out, advance. */
flush_out:
    mov ax, [r_out-module_start]
    mov dx, [r_out-module_start+2]
    mov cx, BLOCK
    mov si, offset outbuf-module_start
    push es
    mov es, dx
    mov di, ax
    mov dx, 0x1000
    pushf
    cli
    fcall 0x3000, 0x04c8
    popf
    pop es
    add word ptr [r_out-module_start], BLOCK
    adc word ptr [r_out-module_start+2], 0
    mov word ptr [r_k-module_start], 0
    ret
/* DS = CS.  DX:AX = wave address, CX words (<= 16), SI = host buffer. */
dma_read:
    push es
    mov es, dx
    mov di, ax
    mov dx, 0x1000
    pushf
    cli
    fcall 0x3000, 0x04c2
    popf
    pop es
    ret

/* DS = CS.  f = cutoff(idx) and the filter envelope step (model.py, every 16 samples). */
filter_block:
    push ds
    push SYS_DS
    pop ds
    mov ax, cs:[h_idx-module_start]
    xor bx, bx
    mov bl, ah
    cmp bl, 100
    jb .Lfb_i
    mov ax, [T_CUT+200]
    jmp .Lfb_f
.Lfb_i:
    shl bx, 1
    mov cx, [bx+T_CUT+2]
    sub cx, [bx+T_CUT]
    mov dl, al
    xor dh, dh
    mov ax, cx
    imul dx
    mov al, ah                           /* (d*fr) >> 8: d*fr < 2^23 */
    mov ah, dl
    add ax, [bx+T_CUT]
.Lfb_f:
    pop ds
    mov [h_f-module_start], ax
    mov al, [h_fph-module_start]
    cmp al, 0
    jne .Lfb_dn
    mov ax, [h_idx-module_start]
    add ax, [h_incup-module_start]
    cmp ax, [h_t88-module_start]
    jb .Lfb_up
    mov ax, [h_t88-module_start]
    mov byte ptr [h_fph-module_start], 1
.Lfb_up:
    mov [h_idx-module_start], ax
    jmp .Lfb_cnt
.Lfb_dn:
    cmp al, 2
    jne .Lfb_cnt
    mov ax, [h_idx-module_start]
    sub ax, [h_incdn-module_start]
    jc .Lfb_bottom
    cmp ax, [h_s88-module_start]
    ja .Lfb_dn1
.Lfb_bottom:
    mov ax, [h_s88-module_start]
    mov byte ptr [h_fph-module_start], 3
.Lfb_dn1:
    mov [h_idx-module_start], ax
.Lfb_cnt:
    cmp byte ptr [h_fph-module_start], 1
    ja .Lfb_ret
    cmp byte ptr [h_env-module_start], 0
    je .Lfb_ret
    sub word ptr [h_fcount-module_start], BLOCK
    sbb word ptr [h_fcount-module_start+2], 0
    mov ax, [h_fcount-module_start+2]
    test ax, ax
    js .Lfb_fall
    jnz .Lfb_ret
    cmp word ptr [h_fcount-module_start], 0
    jne .Lfb_ret
.Lfb_fall:
    cmp byte ptr [h_fall-module_start], 0
    je .Lfb_ret
    mov byte ptr [h_fph-module_start], 2
    cmp word ptr [h_incdn-module_start], 0
    jne .Lfb_ret
    mov ax, [h_s88-module_start]
    mov [h_idx-module_start], ax
    mov byte ptr [h_fph-module_start], 3
.Lfb_ret:
    ret

/* DS = CS.  One output sample -> AX; advances envelope and position. */
one_sample:
    /* --- source */
    mov ax, [r_ipos-module_start]
    mov dx, [r_ipos-module_start+2]
    xor si, si                           /* s0 */
    xor di, di                           /* s1 */
    cmp dx, [pl_end-module_start+2]
    jb .Los_in
    ja .Los_x
    cmp ax, [pl_end-module_start]
    jae .Los_x
.Los_in:
    cmp byte ptr [r_cvalid-module_start], 0
    je .Los_fill
    mov bx, ax
    mov cx, dx
    sub bx, [r_cbase-module_start]
    sbb cx, [r_cbase-module_start+2]
    jc .Los_fill
    jnz .Los_fill
    cmp bx, CACHE-1
    jb .Los_have
.Los_fill:
    call cache_fill
    xor bx, bx
    mov ax, [r_ipos-module_start]
    mov dx, [r_ipos-module_start+2]
.Los_have:
    shl bx, 1
    mov si, [bx+cache-module_start]
    add ax, 1
    adc dx, 0
    cmp dx, [pl_end-module_start+2]
    jb .Los_s1
    ja .Los_l0
    cmp ax, [pl_end-module_start]
    jb .Los_s1
.Los_l0:
    mov di, [r_loop0-module_start]
    jmp .Los_x
.Los_s1:
    mov di, [bx+cache-module_start+2]
.Los_x:
    /* x = (s0*(4096-frac) + s1*frac) >> 12 */
    mov ax, 4096
    sub ax, [r_frac-module_start]
    imul si
    mov bx, ax
    mov cx, dx
    mov ax, [r_frac-module_start]
    imul di
    add ax, bx
    adc dx, cx
    shr ax, 12
    shl dx, 4
    or ax, dx                            /* x */
    cmp byte ptr [h_on-module_start], 0
    je .Los_gain
    call hpf_sample
.Los_gain:
    /* e = ((env >> 8) * gain) >> 14;  out = sign(x) * min((|x| * e) >> 14, sat) */
    mov si, ax
    mov ax, [r_env-module_start]
    mov dx, [r_env-module_start+2]
    mov al, ah
    mov ah, dl                           /* env >> 8 (< 2^15) */
    mul word ptr [r_gain-module_start]
    shr ax, 14
    shl dx, 2
    or ax, dx                            /* e */
    mov cx, ax
    mov ax, si
    test ax, ax
    jns .Los_pos
    neg ax                               /* 8000h stays 8000h = 32768 unsigned */
.Los_pos:
    mul cx
    cmp dx, 0x2000
    jae .Los_sat
    shr ax, 14
    shl dx, 2
    or ax, dx
    test si, si
    jns .Los_out
    neg ax
    jmp .Los_out
.Los_sat:
    mov ax, 0x7fff
    test si, si
    jns .Los_out
    mov ax, 0x8000
.Los_out:
    push ax
    /* --- envelope */
    mov al, [r_phase-module_start]
    cmp al, 0
    jne .Los_e1
    mov ax, [r_env-module_start]
    mov dx, [r_env-module_start+2]
    add ax, [r_inca-module_start]
    adc dx, [r_inca-module_start+2]
    cmp dx, [r_p256-module_start+2]
    jb .Los_es
    ja .Los_ep
    cmp ax, [r_p256-module_start]
    jbe .Los_es
.Los_ep:
    mov ax, [r_p256-module_start]
    mov dx, [r_p256-module_start+2]
    jmp .Los_es
.Los_e1:
    mov ax, [r_env-module_start]
    mov dx, [r_env-module_start+2]
    cmp byte ptr [r_phase-module_start], 1
    jne .Los_e2
    sub ax, [r_decd-module_start]
    sbb dx, [r_decd-module_start+2]
    jmp .Los_ez
.Los_e2:
    sub ax, KILL_RATE
    sbb dx, 0
.Los_ez:
    jnc .Los_es
    xor ax, ax
    xor dx, dx
.Los_es:
    mov [r_env-module_start], ax
    mov [r_env-module_start+2], dx
    cmp byte ptr [r_phase-module_start], 2
    jae .Los_adv
    sub word ptr [r_left-module_start], 1
    sbb word ptr [r_left-module_start+2], 0
    mov ax, [r_left-module_start]
    or ax, [r_left-module_start+2]
    jnz .Los_adv
    inc byte ptr [r_phase-module_start]
    mov ax, [pl_decn-module_start]
    mov dx, [pl_decn-module_start+2]
    mov [r_left-module_start], ax
    mov [r_left-module_start+2], dx
    cmp byte ptr [r_phase-module_start], 1
    jne .Los_adv
    or ax, dx
    jnz .Los_adv
    mov byte ptr [r_phase-module_start], 2
.Los_adv:
    /* --- position */
    mov ax, [pl_step-module_start]
    mov bx, ax
    and bx, 0x0fff
    shr ax, 12
    add bx, [r_frac-module_start]
    cmp bx, 0x1000
    jb .Los_fr
    sub bx, 0x1000
    inc ax
.Los_fr:
    mov [r_frac-module_start], bx
    add [r_ipos-module_start], ax
    adc word ptr [r_ipos-module_start+2], 0
    cmp byte ptr [pl_loop-module_start], 0
    je .Los_ret
.Los_wrap:
    mov ax, [r_ipos-module_start]
    mov dx, [r_ipos-module_start+2]
    cmp dx, [pl_end-module_start+2]
    jb .Los_ret
    ja .Los_w1
    cmp ax, [pl_end-module_start]
    jb .Los_ret
.Los_w1:
    sub ax, [pl_looplen-module_start]
    sbb dx, [pl_looplen-module_start+2]
    mov [r_ipos-module_start], ax
    mov [r_ipos-module_start+2], dx
    jmp .Los_wrap
.Los_ret:
    pop ax
    ret

/* DS = CS.  cache := words [ipos, ipos+32) of the plane, zero at/after lim. */
cache_fill:
    push es
    push cs
    pop es
    mov di, offset cache-module_start
    mov cx, CACHE
    xor ax, ax
    cld
    rep stosw
    pop es
    mov ax, [r_ipos-module_start]
    mov dx, [r_ipos-module_start+2]
    mov [r_cbase-module_start], ax
    mov [r_cbase-module_start+2], dx
    mov byte ptr [r_cvalid-module_start], 1
    mov bx, [pl_lim-module_start]
    mov cx, [pl_lim-module_start+2]
    sub bx, ax
    sbb cx, dx
    jc .Lcf_ret                          /* ipos >= lim: zeros */
    jnz .Lcf_32
    cmp bx, CACHE
    jbe .Lcf_n
.Lcf_32:
    mov bx, CACHE
.Lcf_n:
    test bx, bx
    jz .Lcf_ret
    add ax, [r_src-module_start]
    adc dx, [r_src-module_start+2]
    mov si, offset cache-module_start
    mov cx, bx
    cmp cx, BLOCK
    jbe .Lcf_one
    mov cx, BLOCK
.Lcf_one:
    push bx
    push ax
    push dx
    call dma_read
    pop dx
    pop ax
    pop bx
    sub bx, BLOCK
    jbe .Lcf_ret
    add ax, BLOCK
    adc dx, 0
    mov cx, bx
    mov si, offset cache-module_start+2*BLOCK
    call dma_read
.Lcf_ret:
    ret

/* DS = CS.  AX = x -> AX = sat16(x - l16) after one Chamberlin step (model.py). */
hpf_sample:
    mov [h_x-module_start], ax
    mov ax, [h_reso-module_start]
    imul word ptr [h_b16-module_start]
    sar dx, 1
    rcr ax, 1
    sar dx, 1
    rcr ax, 1
    sar dx, 1
    rcr ax, 1
    sar dx, 1
    rcr ax, 1
    mov bx, ax
    mov cx, dx
    mov ax, [h_x-module_start]
    cwd
    add bx, ax
    adc cx, dx
    mov ax, [h_l16-module_start]
    cwd
    sub bx, ax
    sbb cx, dx
    mov ax, [h_b16-module_start]
    cwd
    sub bx, ax
    sbb cx, dx
    call sat32                           /* AX = h */
    imul word ptr [h_f-module_start]
    add [h_b32-module_start], ax
    adc [h_b32-module_start+2], dx
    mov si, offset h_b32-module_start
    call clamp30                         /* AX = b16 */
    mov [h_b16-module_start], ax
    imul word ptr [h_f-module_start]
    add [h_l32-module_start], ax
    adc [h_l32-module_start+2], dx
    mov si, offset h_l32-module_start
    call clamp30
    mov [h_l16-module_start], ax
    cwd
    mov bx, ax
    mov cx, dx
    mov ax, [h_x-module_start]
    cwd
    sub ax, bx
    sbb dx, cx
    mov bx, ax
    mov cx, dx
    call sat32
    ret
/* CX:BX -> AX = sat16 */
sat32:
    mov ax, bx
    cwd
    cmp dx, cx
    je .Ls32_ret
    mov ax, 0x7fff
    test cx, cx
    jns .Ls32_ret
    mov ax, 0x8000
.Ls32_ret:
    ret
/* [SI] dword clamped to [-2^30, 2^30-1]; AX = value >> 15 */
clamp30:
    mov dx, [si+2]
    cmp dx, 0x3fff
    jle .Lc30_lo
    mov word ptr [si+2], 0x3fff
    mov word ptr [si], 0xffff
    jmp .Lc30_v
.Lc30_lo:
    cmp dx, -0x4000
    jge .Lc30_v
    mov word ptr [si+2], -0x4000
    mov word ptr [si], 0
.Lc30_v:
    mov ax, [si]
    mov dx, [si+2]
    shl ax, 1
    rcl dx, 1
    mov ax, dx
    ret

code_end:
/* ===== data */
.balign 2, 0
w_events:
    .byte 0x01
    .word 0, 0
    .byte 0x05                           /* F4 CANCEL = ASSIGN entry */
    .word 0x5478, 0x3000
    .byte 0x15                           /* OPEN WINDOW = CANCEL */
    .word 0x5478, 0x3000
    .byte 0x06                           /* F5 DO IT */
    .word rs_doit-module_start, MODULE_CS
    .byte 0x18
    .word rs_up-module_start, MODULE_CS
    .byte 0x19
    .word rs_down-module_start, MODULE_CS
    .byte 0x32
    .word rs_draw-module_start, MODULE_CS
    .byte 0x34                           /* leave: ASSIGN's exit (all ASSIGN windows) */
    .word 0x5d7a, 0x3b7c
    .byte 0
    .word 0, 0
w_list:
    .byte 0x22, 12, 2, 224, 58
    .asciz "Resample"
    .byte 2
    .byte 7, VAL_X-54, Y_VEL
    .asciz "Velocity:"
    .byte 7, VAL_X-30, Y_GATE
    .asciz "Gate:"
    .byte 7, VAL_X+30, Y_GATE
    .asciz "ms"
    .byte 0x1a, 4, 2
    .asciz "CANCEL"
    .byte 0x1a, 5, 1
    .asciz "DO IT"
    .byte 0
.balign 2, 0
v_gate:     .word 1000
v_vel:      .byte 127
w_line:     .byte 0
init_end:
/* ===== state: zero in the SYS image, written to linear 0x610B0 (build.py writes only
 * [0, init_end) and [DATA_OFF, module_end); the gap is not part of the module) */
.org DATA_OFF, 0
data_start:
nm:         .fill 18, 1, 0
/* inputs */
r_mode:     .byte 0
r_overlap:  .byte 0
r_attack:   .byte 0
r_decay:    .byte 0
r_dmode:    .byte 0
r_freq:     .byte 0
r_reson:    .byte 0
r_fatt:     .byte 0
r_fdec:     .byte 0
r_famt:     .byte 0
r_vlev:     .byte 0
r_vatt:     .byte 0
r_vstart:   .byte 0
r_vfreq:    .byte 0
r_vpitch:   .byte 0
p_trans:    .byte 0
m_level:    .byte 0
m_pan:      .byte 0
m_cc7:      .byte 0
s_level:    .byte 0
s_tune:     .byte 0
s_stereo:   .byte 0
s_loopon:   .byte 0
pl_loop:    .byte 0
pl_stout:   .byte 0
h_on:       .byte 0
h_env:      .byte 0
h_fall:     .byte 0
h_fph:      .byte 0
r_phase:    .byte 0
r_cvalid:   .byte 0
            .byte 0
r_tune:     .word 0
s_handle:   .word 0
s_start:    .long 0                      /* s_start, s_end, s_len, s_looplen: copied together */
s_end:      .long 0
s_len:      .long 0
s_looplen:  .long 0
s_base:     .long 0
d_base:     .long 0
/* plan */
q_v:        .word 0
q_128v:     .word 0
q_ams:      .word 0
q_dms:      .word 0
q_a:        .word 0
q_d:        .word 0
q_k:        .word 0
q_noff:     .word 0
q_play:     .long 0
q_ps:       .long 0
q_dec:      .long 0
q_stop:     .long 0
pl_step:    .word 0
pl_P:       .word 0
pl_rA:      .word 0
pl_rD:      .word 0
pl_L:       .word 0
pl_R:       .word 0
pl_gL:      .word 0
pl_gR:      .word 0
pl_start:   .long 0
pl_end:     .long 0
pl_lim:     .long 0
pl_looplen: .long 0
pl_attn:    .long 0
pl_decn:    .long 0
pl_N:       .long 0
h_s88:      .word 0
h_t88:      .word 0
h_reso:     .word 0
h_incup:    .word 0
h_incdn:    .word 0
h_fdec:     .long 0
/* render state */
r_src:      .long 0
r_out:      .long 0
r_ipos:     .long 0
r_cbase:    .long 0
r_env:      .long 0
r_inca:     .long 0
r_decd:     .long 0
r_p256:     .long 0
r_left:     .long 0
r_nleft:    .long 0
r_frac:     .word 0
r_gain:     .word 0
r_k:        .word 0
r_loop0:    .word 0
h_idx:      .word 0
h_f:        .word 0
h_x:        .word 0
h_b16:      .word 0
h_l16:      .word 0
h_fcount:   .long 0
h_b32:      .long 0
h_l32:      .long 0
lok:        .fill 0x36, 1, 0             /* new sound record (3B7C:78B2 defaults) */
.balign 16, 0
cache:      .fill CACHE*2, 1, 0          /* DMA host buffers, 16-byte aligned */
outbuf:     .fill BLOCK*2, 1, 0
module_end:

/* ---- end resample.S ---- */
