/* Sorted file list with folder icons - assembly source sections (Classic).
 * Source only: no firmware, no original bytes, no build recipe. Sections of one feature are
 * not independent firmware patches; native hooks, placement and relocation must be supplied
 * separately for the exact target image. Each source file is preceded by a marker comment
 * with its file name; .include directives are replaced in place by the included file.
 * Where a table of original bytes was needed to verify a target image it is omitted here.
 */
/* ======== MPC2000 Classic (OS 1.72) ======== */
/* ---- file_sort.S ---- */
/* Classic — FILE SORT: sorted LOAD list / FILE LIST + folder icon.
 *
 * Lives in the shared folder segment 5521 (C04/C05/C07/C10/C16), in the
 * block freed by (5521:6D40.., linear 0x5BF50..).  BASE comes from
 * layout.inc.  Every reference to this module's own data is an absolute
 * equate (BASE + label - blob_start), every reference to old code is a
 * section-relative alias, so the object has no relocations.
 *
 * Enumeration (INT 2C BL=02/03/16 for FAT media, owned by C04):
 *   C04 keeps `cursor` = logical directory slot.  This module only changes
 *   which slot comes next.  A table of records
 *     class(1) name(16) ext(3) slot(2, big endian)  = 22 B
 *   is built by one pass over the directory (C04 entry_at + acceptable_entry
 *   + expand_entry, i.e. exactly the entries C04 would return) and sorted
 *   with shell sort on 22-byte keys (repe cmpsb; the slot makes keys unique).
 *   Classes: 0 '..', 1 ALL, 2 APS, 3 folders, 4 SND/WAV, 5 everything else
 *   (user decision 01.10.2026: ALL files before APS files).
 *   More than CAP entries -> `overflow`: original C04 order (unchanged code).
 *   Rebuild when: table never built, cursor=FFFF at BL=02 (reset, folder
 *   change, C05 mkdir/rename/rmdir, SCSI remount), drive/cwd/partition
 *   differ, or `dirty` (any INT 2C service except read-only ones).
 *
 * Folder icon (display only; the 20-byte record keeps "<DIR>"):
 *   LOAD File field: EXE main:E201 (7-byte clear op) -> far jmp load_field,
 *   installed lazily from the INT 2C entry hook after a preimage check.
 *   FILE LIST rows: C10 capture_row 5521:40E4 -> capture_wrap.
 *   Icon 7x7 is ORed into the current LCD plane (DS:16E2); the name is drawn
 *   2 cells to the right with INT 2B op 14 (registers CL/CH/DX:SI/AH);
 *   "<DIR>" stays in cells 15..19.
 */
.intel_syntax noprefix
.code16
.arch i186
.text
/* .include "layout.inc" inlined from layout.inc */
/* ---- layout.inc ---- */
.equ BASE,0x6d40
.equ CAP,512

/* ---- end layout.inc ---- */
.global blob_start, blob_end, code_end, sort_first, sort_next, sort_prev
.global dirty_check, capture_wrap, load_field, table, ptrs

/* ---- C04/C07R1/C10 entry points (offsets in segment 5521) ---- */
.set ENUM_FORWARD,  blob_start - BASE + 0x0600
.set BOUNDARY,      blob_start - BASE + 0x0614
.set ENUM_SUCCESS,  blob_start - BASE + 0x062A
.set SERVICE_ERROR, blob_start - BASE + 0x0634
.set ACCEPTABLE,    blob_start - BASE + 0x0644
.set ENTRY_AT,      blob_start - BASE + 0x0676
.set EXPAND_ENTRY,  blob_start - BASE + 0x089D
.set PREV_LOOP,     blob_start - BASE + 0x05EF
.set FS_RESUME,     blob_start - BASE + 0x0254
.set CAPTURE_BODY,  blob_start - BASE + 0x40E7
/* C04 state */
.equ MAIN_SEGMENT, 0x2204
.equ INSTALLED,    0x224C
.equ DRIVE,        0x224D
.equ CWD,          0x2250
.equ CURSOR,       0x2256
.equ PARTITION,    0x2268
.equ ENTRY,        0x2294
.equ NAME,         0x22B4
/* native main data segment */
.equ RECORD,       0x78C9
.equ PLANE,        0x16E2
.equ REC_SIZE,     22
/* own data (absolute offsets in 5521) */
.equ V_VALID,    BASE + valid - blob_start
.equ V_DIRTY,    BASE + dirty - blob_start
.equ V_OVERFLOW, BASE + overflow - blob_start
.equ V_COUNT,    BASE + count - blob_start
.equ V_KEY,      BASE + key - blob_start
.equ V_LCD,      BASE + lcd_state - blob_start
.equ V_GAP,      BASE + gap - blob_start
.equ V_GAPIX,    BASE + gap_index - blob_start
.equ V_I,        BASE + idx - blob_start
.equ GAPS,       BASE + gaps - blob_start
.equ WHITELIST,  BASE + whitelist - blob_start
.equ ICON,       BASE + icon_bits - blob_start
.equ TABLE,      BASE + table - blob_start
.equ PTRS,       BASE + ptrs - blob_start
.equ LOAD_FIELD, BASE + load_field - blob_start

blob_start:

/* ===== enumeration (entered by near JMP from C04; C04 frame active,
 * DS=CS, CLD/STI done; must end in a C04 exit path) ===== */

/* 5521:05C8 — media_check and geometry already succeeded. */
sort_first:
    cmp word ptr [CURSOR], 0xffff
    je .Lfirst_build
    call table_current
    je .Lfirst_ready
.Lfirst_build:
    call build
.Lfirst_ready:
    mov word ptr [CURSOR], 0xffff          /* C04: empty list -> error */
    cmp byte ptr [V_OVERFLOW], 0
    jne .Lfirst_native
    xor bx, bx
    jmp step_forward
.Lfirst_native:
    xor ax, ax
    jmp ENUM_FORWARD

/* 5521:05DC */
sort_next:
    mov ax, [CURSOR]
    cmp ax, 0xffff
    je .Lnext_error
    call table_current
    je .Lnext_ready
    call build
.Lnext_ready:
    cmp byte ptr [V_OVERFLOW], 0
    jne .Lnext_native
    mov ax, [CURSOR]
    call find_pos
    jc .Lnext_native
    inc bx
    jmp step_forward
.Lnext_native:
    mov ax, [CURSOR]
    inc ax
    jz .Lnext_error
    jmp ENUM_FORWARD
.Lnext_error:
    jmp SERVICE_ERROR

/* 5521:05EC */
sort_prev:
    mov ax, [CURSOR]
    cmp ax, 0xffff
    je .Lprev_native
    call table_current
    je .Lprev_ready
    call build
.Lprev_ready:
    cmp byte ptr [V_OVERFLOW], 0
    jne .Lprev_native
    mov ax, [CURSOR]
    call find_pos
    jc .Lprev_native
    jmp .Lprev_step
.Lprev_native:
    mov ax, [CURSOR]
    jmp PREV_LOOP

/* BX = position to try, moving down; stale entries are skipped. */
.Lprev_step:
    or bx, bx
    jz .Lprev_boundary
    dec bx
    call slot_at
    call ENTRY_AT
    jc .Lprev_boundary
    cmp byte ptr [ENTRY], 0
    je .Lprev_step
    call ACCEPTABLE
    jc .Lprev_step
    jmp ENUM_SUCCESS
.Lprev_boundary:
    jmp BOUNDARY

/* BX = first position to try, moving up. */
step_forward:
    cmp bx, [V_COUNT]
    jae .Lforward_boundary
    call slot_at
    call ENTRY_AT
    jc .Lforward_boundary
    cmp byte ptr [ENTRY], 0
    je .Lforward_skip
    call ACCEPTABLE
    jc .Lforward_skip
    jmp ENUM_SUCCESS
.Lforward_skip:
    inc bx
    jmp step_forward
.Lforward_boundary:
    jmp BOUNDARY

/* BX = position -> AX = slot of that sorted record. */
slot_at:
    push si
    mov si, bx
    shl si, 1
    mov si, [si+PTRS]
    mov ax, [si+20]
    xchg al, ah
    pop si
    ret

/* AX = slot -> BX = position, CF=1 when absent. */
find_pos:
    push cx
    push dx
    push si
    mov dx, ax
    xchg dl, dh
    mov cx, [V_COUNT]
    xor bx, bx
.Lfind_loop:
    jcxz .Lfind_absent
    mov si, bx
    shl si, 1
    mov si, [si+PTRS]
    cmp [si+20], dx
    je .Lfind_found
    inc bx
    dec cx
    jmp .Lfind_loop
.Lfind_absent:
    stc
    jmp .Lfind_done
.Lfind_found:
    clc
.Lfind_done:
    pop si
    pop dx
    pop cx
    ret

/* ZF=1 when the table is valid, clean and belongs to this directory. */
table_current:
    push cx
    push si
    push di
    push es
    cmp byte ptr [V_VALID], 1
    jne .Lcurrent_done
    cmp byte ptr [V_DIRTY], 0
    jne .Lcurrent_done
    call key_pointers
    mov cx, 7
    repe cmpsb
.Lcurrent_done:
    pop es
    pop di
    pop si
    pop cx
    ret

/* SI = live key parts (drive, cwd, partition) in a scratch copy, DI = key. */
key_pointers:
    push ax
    mov al, [DRIVE]
    mov [V_KEY+7], al
    mov ax, [CWD]
    mov [V_KEY+8], ax
    mov ax, [PARTITION]
    mov [V_KEY+10], ax
    mov ax, [PARTITION+2]
    mov [V_KEY+12], ax
    push ds
    pop es
    mov si, V_KEY+7
    mov di, V_KEY
    pop ax
    ret

/* One pass over the current directory, then shell sort.  Preserves AX
 * (callers keep the cursor in memory, not in registers anyway). */
build:
    pusha
    push es
    mov byte ptr [V_VALID], 0
    mov byte ptr [V_OVERFLOW], 0
    mov word ptr [V_COUNT], 0
    mov di, TABLE
    xor ax, ax
.Lbuild_loop:
    call ENTRY_AT
    jc .Lbuild_done
    cmp byte ptr [ENTRY], 0
    je .Lbuild_done
    call ACCEPTABLE
    jc .Lbuild_next
    cmp word ptr [V_COUNT], CAP
    jae .Lbuild_overflow
    call classify                      /* DL = class */
    push ax
    push di
    push dx
    call EXPAND_ENTRY                  /* NAME = 16 + '.' + 3; ES=DS */
    pop dx
    pop di
    pop ax
    mov bx, [V_COUNT]
    shl bx, 1
    mov [bx+PTRS], di
    mov [di], dl
    mov si, NAME
    push di
    inc di
    mov cx, 16
    rep movsb
    inc si                             /* skip '.' (or 'D' of <DIR>) */
    mov cx, 3
    rep movsb
    mov [di], ah                       /* slot, big endian */
    mov [di+1], al
    pop di
    add di, REC_SIZE
    inc word ptr [V_COUNT]
.Lbuild_next:
    inc ax
    jnz .Lbuild_loop
.Lbuild_done:
    call shell_sort
    jmp .Lbuild_finish
.Lbuild_overflow:
    mov byte ptr [V_OVERFLOW], 1
.Lbuild_finish:
    call key_pointers                  /* copy live key into V_KEY */
    mov cx, 7
    rep movsb
    mov byte ptr [V_DIRTY], 0
    mov byte ptr [V_VALID], 1
    pop es
    popa
    ret

/* AX = slot, ENTRY = raw 32-byte entry -> DL = class. */
classify:
    mov dl, 0
    cmp word ptr [CWD], 0
    je .Lclass_not_parent
    or ax, ax
    jz .Lclass_done                    /* synthetic '..' */
.Lclass_not_parent:
    mov dl, 3
    test byte ptr [ENTRY+11], 0x10
    jnz .Lclass_done
    mov dl, 1
    cmp word ptr [ENTRY+8], 0x4c41     /* "AL" */
    jne .Lclass_aps
    cmp byte ptr [ENTRY+10], 'L'
    je .Lclass_done
.Lclass_aps:
    mov dl, 2
    cmp word ptr [ENTRY+8], 0x5041     /* "AP" */
    jne .Lclass_snd
    cmp byte ptr [ENTRY+10], 'S'
    je .Lclass_done
.Lclass_snd:
    mov dl, 4
    cmp word ptr [ENTRY+8], 0x4e53     /* "SN" */
    jne .Lclass_wav
    cmp byte ptr [ENTRY+10], 'D'
    je .Lclass_done
.Lclass_wav:
    cmp word ptr [ENTRY+8], 0x4157     /* "WA" */
    jne .Lclass_other
    cmp byte ptr [ENTRY+10], 'V'
    je .Lclass_done
.Lclass_other:
    mov dl, 5
.Lclass_done:
    ret

/* Shell sort of PTRS[0..count) by 22-byte record keys (Ciura gaps). */
shell_sort:
    push ds
    pop es
    mov word ptr [V_GAPIX], GAPS
.Lgap_next:
    mov si, [V_GAPIX]
    add word ptr [V_GAPIX], 2
    mov ax, [si]
    or ax, ax
    jz .Lsort_done
    cmp ax, [V_COUNT]
    jae .Lgap_next
    mov [V_GAP], ax
    mov [V_I], ax
.Li_loop:
    mov ax, [V_I]
    cmp ax, [V_COUNT]
    jae .Lgap_next
    mov bx, ax
    shl bx, 1                          /* BX = j*2 */
    mov dx, [bx+PTRS]                  /* DX = t */
    mov bp, [V_GAP]
    shl bp, 1                          /* BP = gap*2 */
.Lj_loop:
    cmp bx, bp
    jb .Lj_store
    mov si, bx
    sub si, bp
    mov si, [si+PTRS]                  /* SI = P[j-gap] */
    push si
    mov di, dx
    mov cx, REC_SIZE
    repe cmpsb
    pop si
    jbe .Lj_store                      /* P[j-gap] <= t */
    mov [bx+PTRS], si
    sub bx, bp
    jmp .Lj_loop
.Lj_store:
    mov [bx+PTRS], dx
    inc word ptr [V_I]
    jmp .Li_loop
.Lsort_done:
    ret

/* ===== INT 2C entry hook (5521:38A1, replaces `jmp 0254`).
 * Stack: flags, AX, DS (caller's) pushed by C07R1; DS=CS. ===== */
dirty_check:
    call lcd_install
    push si
    push cx
    mov si, WHITELIST
    mov cx, 11
.Lwhite:
    cmp bl, [si]
    je .Lwhite_hit
    inc si
    loop .Lwhite
    mov byte ptr [V_DIRTY], 1
.Lwhite_hit:
    pop cx
    pop si
    jmp FS_RESUME

/* One-time RAM hook of the LOAD File field clear op (EXE main:E201). */
lcd_install:
    cmp byte ptr [V_LCD], 0
    jne .Linstall_ret
    pushf
    push ax
    push es
    cmp byte ptr [INSTALLED], 1
    jne .Linstall_out
    mov es, [MAIN_SEGMENT]
    cmp byte ptr es:[0xe201], 0xea
    je .Linstall_ours
    cmp word ptr es:[0xe201], 0x2bcd
    jne .Linstall_bad
    cmp word ptr es:[0xe203], 0x1e60
    jne .Linstall_bad
    cmp word ptr es:[0xe205], 0x7809
    jne .Linstall_bad
    cmp byte ptr es:[0xe207], 0x07
    jne .Linstall_bad
    cli
    mov word ptr es:[0xe202], LOAD_FIELD
    mov es:[0xe204], cs
    mov word ptr es:[0xe206], 0x9090
    mov byte ptr es:[0xe201], 0xea
    mov byte ptr [V_LCD], 1
    jmp .Linstall_out
.Linstall_ours:
    cmp word ptr es:[0xe202], LOAD_FIELD
    jne .Linstall_bad
    mov ax, cs
    cmp es:[0xe204], ax
    jne .Linstall_bad
    mov byte ptr [V_LCD], 1
    jmp .Linstall_out
.Linstall_bad:
    mov byte ptr [V_LCD], 2              /* foreign bytes: never touch */
.Linstall_out:
    pop es
    pop ax
    popf
.Linstall_ret:
    ret

/* ===== LCD (DS = native main data segment) ===== */

/* Far-jumped from EXE main:E201 inside the near LOAD-field routine. */
load_field:
    int 0x2b
    .byte 0x60, 30, 9, 120, 7          /* the displaced clear */
    call is_dir
    jne .Lfield_native
    push cx
    mov cx, 0x091e                     /* x=30, y=9 */
    call draw_dir_row
    pop cx
    push word ptr cs:[MAIN_SEGMENT]
    push 0xe20f                        /* native size display */
    retf
.Lfield_native:
    push word ptr cs:[MAIN_SEGMENT]
    push 0xe208                        /* native text op 1A at F008 */
    retf

/* C10 capture_row (near call from list_draw_core, followed by the inline
 * row draw `int 2b / 1a 40 yy c9 78`). */
capture_wrap:
    call capture_original
    push bp
    mov bp, sp
    pusha
    mov si, [bp+2]
    cmp word ptr cs:[si], 0x2bcd
    jne .Lwrap_out
    cmp word ptr cs:[si+2], 0x401a
    jne .Lwrap_out
    cmp word ptr cs:[si+5], RECORD
    jne .Lwrap_out
    call is_dir
    jne .Lwrap_out
    mov ch, cs:[si+4]
    mov cl, 0x40
    call draw_dir_row
    add word ptr [bp+2], 7             /* skip the native row draw */
.Lwrap_out:
    popa
    pop bp
    ret
capture_original:
    pushf
    pusha
    push es
    jmp CAPTURE_BODY

/* ZF=1 when DS:78C9 is a folder record (C07 "<DIR>" at 15..19). */
is_dir:
    cmp word ptr [RECORD+15], 0x443c
    jne .Lis_dir_ret
    cmp word ptr [RECORD+17], 0x5249
    jne .Lis_dir_ret
    cmp byte ptr [RECORD+19], '>'
.Lis_dir_ret:
    ret

/* CL = x, CH = y: icon, name (13 cells) at x+12, "<DIR>" at x+90. */
draw_dir_row:
    pusha
    call blit_icon
    mov dx, ds
    mov si, RECORD
    mov ah, 13
    add cl, 12
    int 0x2b
    .byte 0x14
    mov si, RECORD+15
    mov ah, 5
    add cl, 78
    int 0x2b
    .byte 0x14
    popa
    ret

/* OR the 7x7 icon at CL=x, CH=y into the current plane (DS:16E2). */
blit_icon:
    pusha
    xor bx, bx
    mov bl, cl
    shr bx, 3
    mov al, ch
    xor ah, ah
    shl ax, 5
    add bx, ax
    add bx, [PLANE]
    and cl, 7
    mov si, ICON
    mov dx, 7
.Lblit_row:
    mov ah, cs:[si]
    xor al, al
    shr ax, cl
    or [bx], ah
    or [bx+1], al
    inc si
    add bx, 32
    dec dx
    jnz .Lblit_row
    popa
    ret

code_end:
/* ===== constants and state ===== */
icon_bits: .byte 0x70, 0xfe, 0x82, 0x82, 0x82, 0x82, 0xfe
whitelist: .byte 0x02, 0x03, 0x04, 0x05, 0x06, 0x0e, 0x0f, 0x10, 0x11, 0x12, 0x16
.balign 2, 0
gaps: .word 301, 132, 57, 23, 10, 4, 1, 0
valid: .byte 0
dirty: .byte 0
overflow: .byte 0
lcd_state: .byte 0
count: .word 0
gap: .word 0
gap_index: .word 0
idx: .word 0
key: .space 14, 0                       /* 7 saved + 7 live scratch */
.balign 16, 0
table: .space CAP*REC_SIZE, 0
ptrs: .space CAP*2, 0
blob_end:

/* ---- end file_sort.S ---- */
