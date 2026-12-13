/* LPF / HPF (FREQ 0-200) - assembly source sections (Classic and XL).
 * Source only: no firmware, no original bytes, no build recipe. Sections of one feature are
 * not independent firmware patches; native hooks, placement and relocation must be supplied
 * separately for the exact target image. Each source file is preceded by a marker comment
 * with its file name; .include directives are replaced in place by the included file.
 * Where a table of original bytes was needed to verify a target image it is omitted here.
 */
/* ======== MPC2000 Classic (OS 1.72) ======== */
/* ---- hpf.inc ---- */
.equ H_SOURCE_MAX,130
.equ H_SIZE, 22
.equ H_COUNT, 32
/* Constants must precede instruction operands: GAS Intel syntax treats a
 * forward absolute symbol as a memory operand, even after .equ resolves it.
 * FREQ 0..200. Source PCM and program/sample ownership are unchanged.
 * Cache records: source+1:u16, source generation:u32, inverse handle:u16,
 * inverse generation:u32, PCM epoch:u32, allocation words:u32, used:u16.
 */
/* TRIM completes native drawing only after its edit callback has committed.
 * Synchronise HPF here so a destructive edit is ready before leaving TRIM. */
/* Discard mutates PCM in place. Complete the hard stop before its DMA
 * starts, including voice 0, which the native PCM transfer engine uses. */
hpf_discard:
 push ds
 mov cx, 0x491a
 mov ds, cx
 pushf
 pusha
 push es
 mov byte ptr cs:[hpf_quiet_done-module_start], 0
 call hpf_quiet
 mov byte ptr cs:[hpf_busy-module_start], 0
 pop es
 popa
 popf
 fj 0x3b7c, 0x94f0

hpf_trim_render:
 fc 0x3b7c, 0x820a
 call hpf_scan_plain
 retf

hpf_params_render:
 fc 0x53b0, 0x4fc4
 pushf
 pusha
 push ds
 push 0x1f31
 pop ds
 mov ax, cs
 cmp [0x0e4a], ax
 jne .Hbind_idle
 cmp word ptr [0x0e48], offset hpf_idle-module_start
 je .Hidle_bound
.Hbind_idle:
 mov bx, [0x0e48]
 mov cs:[hpf_old_idle-module_start], bx
 mov bx, [0x0e4a]
 mov cs:[hpf_old_idle-module_start+2], bx
 mov [0x0e4a], ax
 mov word ptr [0x0e48], offset hpf_idle-module_start
.Hidle_bound:
 pop ds
 popa
 popf
 call hpf_scan_plain
 retf

/* Numeric field redraws need not redraw PARAMS. Preserve its native idle
 * callback and prepare a missing selected sound at the next foreground idle. */
hpf_idle:
 pushf
 push ax
 mov ax, cs:[hpf_old_idle-module_start]
 or ax, cs:[hpf_old_idle-module_start+2]
 pop ax
 jz .Hidle_empty_callback
 popf
 cmp word ptr cs:[hpf_old_idle-module_start+2], 0
 jne .Hidle_far_callback
 /* EXE callbacks use a near RET when their segment is zero. */
 push cs
 push offset .Hidle_callback_done-module_start
 push 0x046b
 push 0
 push word ptr cs:[hpf_old_idle-module_start]
 retf
.Hidle_far_callback:
 call dword ptr cs:[hpf_old_idle-module_start]
 jmp .Hidle_callback_done
.Hidle_empty_callback:
 popf
.Hidle_callback_done:
 pushf
 pusha
 push ds
 push es
 push 0x491a
 pop ds
 xor ax, ax
 mov al, [0x8ce0]
 sub al, 35
 cmp al, 63
 ja .Hidle_done
 imul di, ax, 29
 les bx, [0x9d12]
 mov ax, es
 cmp ax, 0x6a00
 jb .Hidle_done
 cmp ax, 0xa000
 jae .Hidle_done
 cmp bx, 0xf8a2
 ja .Hidle_done
 add bx, di
 add bx, 30
 cmp byte ptr es:[bx+0x12], 100
 jbe .Hidle_done
 les si, es:[bx]
 mov ax, es
 or ax, si
 jz .Hidle_done
 call hpf_lookup
 jnc .Hidle_done
 call hpf_scan_plain
.Hidle_done:
 pop es
 pop ds
 popa
 popf
 retf

/* Called at foreground PARAMS/MAIN redraw, only while transport stopped. */
/* Interactive redraw/idle: scope the banner mode to this scan only.
 * MAIN preparation after loading keeps the existing counted banner.
 * Preserve flags and the previous mode, including nested foreground calls. */
hpf_scan_plain:
 push word ptr cs:[hpf_plain_banner-module_start]
 mov word ptr cs:[hpf_plain_banner-module_start],1
 call hpf_scan
 pop word ptr cs:[hpf_plain_banner-module_start]
 ret

hpf_scan:
 pushf
 pusha
 push ds
 push es
 cmp byte ptr cs:[hpf_scan_lock-module_start], 0
 jne .Hscan_done
 push 0x1f31 /* The native transport predicate belongs to EXE data. */
 pop ds
 maincall 0x1775
 jnz .Hscan_done
 mov byte ptr cs:[hpf_scan_lock-module_start], 1
 mov byte ptr cs:[hpf_quiet_done-module_start], 0
 push 0x491a
 pop ds
 mov bx, offset hpf_cache-module_start
 mov cx, H_COUNT
.Hclear_used:
 mov word ptr cs:[bx+20], 0
 add bx, H_SIZE
 loop .Hclear_used
 call hpf_progress_begin
.Hprogress_pass:
 xor di, di
.Hprogram:
 les bx, [di+0x9cb2]
 mov ax, es
 cmp ax, 0x6a00
 jb .Hprogram_next
 cmp ax, 0xa000
 jae .Hprogram_next
 cmp bx, 0xf8a2
 ja .Hprogram_next
 cmp word ptr es:[bx], 2
 jbe .Hprogram_next
 add bx, 30
 mov cx, 64
.Hnote:
 cmp byte ptr es:[bx+0x12], 100
 jbe .Hnote_endpoint
 cmp byte ptr es:[bx+0x12], 200
 ja .Hnote_next
 push cx
 push di
 push bx
 push es
 les si, es:[bx]
 mov ax, es
 or ax, si
 jz .Hno_sound
 cmp word ptr cs:[hpf_progress_pass-module_start],0
 jne .Hprogress_prepare
 call hpf_progress_plan
 jmp .Hprepared
.Hprogress_prepare:
 call hpf_prepare
 jmp .Hprepared
.Hno_sound:
 clc /* Preserve a requested setting before a sample is assigned. */
.Hprepared:
 pop es
 pop bx
 pop di
 pop cx
 jnc .Hnote_next
 /* Failed preparation never presents an unfiltered note as working HPF. */
 mov byte ptr es:[bx+0x12], 100
 push ds
 push 0x1f31
 pop ds
 mov byte ptr [0x0b12], 1
 pop ds
 inc word ptr cs:[hpf_prepare_failures-module_start]
jmp .Hnote_next
.Hnote_endpoint:
 push bx
 push es
 les si, es:[bx]
 mov ax, es
 or ax, si
 jz .Hendpoint_no_cache
 call hpf_lookup
 jc .Hendpoint_no_cache
 mov word ptr cs:[bx+20], 1
.Hendpoint_no_cache:
 pop es
 pop bx
.Hnote_next:
 add bx, 29
 loop .Hnote
.Hprogram_next:
 add di, 4
 cmp di, 24*4
 jb .Hprogram
 inc word ptr cs:[hpf_progress_pass-module_start]
 cmp word ptr cs:[hpf_progress_pass-module_start],1
 je .Hprogress_pass
 mov bx, offset hpf_cache-module_start
 mov cx, H_COUNT
.Hgc:
 cmp word ptr cs:[bx], 0
 je .Hgc_next
 cmp word ptr cs:[bx+20], 0
 jne .Hgc_next
 call hpf_drop
.Hgc_next:
 add bx, H_SIZE
 loop .Hgc
 mov byte ptr cs:[hpf_busy-module_start], 0
 mov byte ptr cs:[hpf_scan_lock-module_start], 0
 call hpf_hide_initializing
.Hscan_done:
 pop es
 pop ds
 popa
 popf
 ret

hpf_quiet:
 mov byte ptr cs:[hpf_busy-module_start], 1
 cmp byte ptr cs:[hpf_quiet_done-module_start], 0
 jne .Hquiet_ret
 call regions_quiet
 /* Native stop ramps for three ticks. PCM can be freed/reused immediately
    below, so zero the envelope now before DMA or any allocation release. */
 push bx
 xor bx, bx
.Hquiet_hard:
 cmp byte ptr [bx+0x9a4e], 0
 jne .Hquiet_next
 pushf
 cli
 call hpf_kill
 popf
.Hquiet_next:
 inc bx
 cmp bx, 32
 jb .Hquiet_hard
 pop bx
 mov byte ptr cs:[hpf_quiet_done-module_start], 1
.Hquiet_ret:
 ret

/* BX=row; CF clear if both handles still belong to this cache entry. */
hpf_valid:
 push ax
 push si
 mov ax, cs:[bx]
 test ax, ax
 jz .Hinvalid
 dec ax
 cmp ax, 130
 jae .Hinvalid
 mov si, ax
 shl si, 2
 mov ax, cs:[si+pool_generations-module_start]
 cmp ax, cs:[bx+2]
 jne .Hinvalid
 mov ax, cs:[si+pool_generations-module_start+2]
 cmp ax, cs:[bx+4]
 jne .Hinvalid
 /* Discard can shrink a live allocation without changing its handle or
    generation. Bounds-only edits leave this allocation extent unchanged. */
 mov ax, cs:[bx]
 dec ax
 imul si, ax, 10
 mov ax, [si+0x5188]
 cmp ax, cs:[bx+16]
 jne .Hinvalid
 mov ax, [si+0x518a]
 cmp ax, cs:[bx+18]
 jne .Hinvalid
 call hpf_destination_valid
 jc .Hinvalid
 mov ax, cs:[hpf_epoch-module_start]
 cmp ax, cs:[bx+12]
 jne .Hinvalid
 mov ax, cs:[hpf_epoch-module_start+2]
 cmp ax, cs:[bx+14]
 jne .Hinvalid
 pop si
 pop ax
 clc
 ret
.Hinvalid:
 pop si
 pop ax
 stc
 ret
hpf_destination_valid:
 mov si, cs:[bx+6]
 cmp si, 130
 jae .Hdst_bad
 shl si, 2
 mov ax, cs:[si+pool_generations-module_start]
 cmp ax, cs:[bx+8]
 jne .Hdst_bad
 mov ax, cs:[si+pool_generations-module_start+2]
 cmp ax, cs:[bx+10]
 jne .Hdst_bad
 clc
 ret
.Hdst_bad:
 stc
 ret

/* ES:SI source -> BX=row, CF. No allocation/DMA in this lookup. */
hpf_lookup:
 push ax
 push cx
 mov ax, es:[si+0x30]
 inc ax
 mov bx, offset hpf_cache-module_start
 mov cx, H_COUNT
.Hlookup:
 cmp ax, cs:[bx]
 jne .Hlookup_next
 call hpf_valid
 jnc .Hlookup_good
.Hlookup_next:
 add bx, H_SIZE
 loop .Hlookup
 pop cx
 pop ax
 stc
 ret
.Hlookup_good:
 pop cx
 pop ax
 clc
 ret

/* Release only an inverse allocation whose generation still matches.
 * Source pointers are never freed. Stop voices before releasing their PCM. */
hpf_drop:
 pusha
 cmp word ptr cs:[bx], 0
 je .Hdrop_done
 call hpf_destination_valid
 jc .Hdrop_clear
 call hpf_quiet
 mov ax, cs:[bx+6]
 mov word ptr cs:[bx], 0
 fc PCM_CS, PCM_pcm_release
 jmp .Hdrop_done
.Hdrop_clear:
 mov word ptr cs:[bx], 0
.Hdrop_done:
 popa
 ret

/* ES:SI source; synchronous foreground-only inversion in 16-word chunks.
 * Cache key is allocator generation plus conservative PCM write epoch.
 */
hpf_prepare:
 call hpf_lookup
 jc .Hprepare_new
 mov word ptr cs:[bx+20], 1
 clc
 ret
.Hprepare_new:
 call hpf_initializing
 push bp
 mov bp, sp
 sub sp, 24
 pusha
 push ds
 push es
 mov ax, es:[si+0x30]
 mov [bp-2], ax
 fc PCM_CS, PCM_pcm_resolve
 jc .Hprepare_bad
 mov [bp-4], ax
 mov [bp-6], dx
 mov [bp-8], bx
 mov [bp-10], cx
 mov bx, offset hpf_cache-module_start
 mov cx, H_COUNT
.Hslot:
 cmp word ptr cs:[bx], 0
 je .Hslot_ok
 call hpf_valid
 jc .Hslot_replace
 add bx, H_SIZE
 loop .Hslot
 jmp .Hprepare_bad
.Hslot_replace:
 call hpf_drop
.Hslot_ok:
 mov [bp-12], bx
 call hpf_quiet
 mov ax, [bp-8]
 mov dx, [bp-10]
 fc PCM_CS, PCM_pcm_allocate
 jc .Hprepare_bad
 mov [bp-14], ax
 fc PCM_CS, PCM_pcm_resolve
 jc .Hprepare_release
 mov [bp-16], ax
 mov [bp-18], dx
 push 0x491a
 pop ds
.Hcopy:
 mov ax, 16
 cmp word ptr [bp-10], 0
 jne .Hchunk
 cmp [bp-8], ax
 jae .Hchunk
 mov ax, [bp-8]
.Hchunk:
 test ax, ax
 jz .Hpublish
 mov [bp-20], ax
 pushf
 cli
 push word ptr [bp-6]
 push word ptr [bp-4]
 push ds
 push 0x9f24
 push ax
 fc 0x3b7c, 0x0ffa
 mov si, 0x9f24
 mov cx, [bp-20]
.Hnegate:
 mov ax, [si]
 neg ax
 jno .Hnegated
 mov ax, 0x7fff /* -32768 has no positive signed-16 representation. */
.Hnegated:
 mov [si], ax
 add si, 2
 loop .Hnegate
 push word ptr [bp-18]
 push word ptr [bp-16]
 push ds
 push 0x9f24
 push word ptr [bp-20]
 fc 0x3b7c, 0x0fdc
 popf
 mov ax, [bp-20]
 add [bp-4], ax
 adc word ptr [bp-6], 0
 add [bp-16], ax
 adc word ptr [bp-18], 0
 sub [bp-8], ax
 sbb word ptr [bp-10], 0
 mov ax, [bp-8]
 or ax, [bp-10]
 jnz .Hcopy
.Hpublish:
 mov bx, [bp-12]
 mov si, [bp-2]
 mov ax, si
 inc ax
 mov cs:[bx], ax
 shl si, 2
 mov ax, cs:[si+pool_generations-module_start]
 mov cs:[bx+2], ax
 mov ax, cs:[si+pool_generations-module_start+2]
 mov cs:[bx+4], ax
 mov si, [bp-14]
 mov cs:[bx+6], si
 shl si, 2
 mov ax, cs:[si+pool_generations-module_start]
 mov cs:[bx+8], ax
 mov ax, cs:[si+pool_generations-module_start+2]
 mov cs:[bx+10], ax
 mov ax, cs:[hpf_epoch-module_start]
 mov cs:[bx+12], ax
 mov ax, cs:[hpf_epoch-module_start+2]
 mov cs:[bx+14], ax
 mov si, [bp-2]
 imul si, si, 10
 mov ax, [si+0x5188]
 mov cs:[bx+16], ax
 mov ax, [si+0x518a]
 mov cs:[bx+18], ax
 mov word ptr cs:[bx+20], 1
 inc word ptr cs:[hpf_copies-module_start]
 inc word ptr cs:[hpf_progress_done-module_start]
 pop es
 pop ds
 popa
 leave
 clc
 ret
.Hprepare_release:
 mov ax, [bp-14]
 fc PCM_CS, PCM_pcm_release
.Hprepare_bad:
 pop es
 pop ds
 popa
 leave
 stc
 ret

/* Native write ABI entry. Imports/destructive writes invalidate caches;
 * our own inverse-copy writes leave the source epoch unchanged. */
hpf_pcm_write:
 pushf
 cmp byte ptr cs:[hpf_busy-module_start], 0
 jne .Hwrite_native
 add word ptr cs:[hpf_epoch-module_start], 1
 adc word ptr cs:[hpf_epoch-module_start+2], 0
.Hwrite_native:
 popf
 push bp
 mov bp, sp
 push di
 push si
 fj 0x3b7c, 0x0fe1

/* Native filter calculator: map HP branch before signed byte arithmetic. */
hpf_filter_value:
 mov al, es:[bx+0x12]
 cmp al, 100
 jbe .Hfilter_native
 sub al, 100
 cmp al, 99
 jbe .Hfilter_native
 mov al, 99
.Hfilter_native:
 mov cx, ax
 retf

/* Outer native voice frame: HP enabled=-50, inverse-source delta=-54/-52.
 * REGIONS prepares its descriptor first. Never invert PCM from this path. */
hpf_voice_start:
 push cs
 call voice_start
 mov byte ptr [bp-0x50], 0
 mov word ptr [bp-0x58], 0xffff
 mov word ptr [bp-0x56], 0xffff
 mov word ptr [bp-0x5c], 0xffff
 mov word ptr [bp-0x5a], 0xffff
 pushf
 pusha
 push es
 cmp byte ptr cs:[hpf_busy-module_start], 0
 jne .Hvoice_silent
 les si, [bp+0x0e]
 mov al, es:[si+0x12]
 cmp al, 100
 jbe .Hvoice_done
 cmp al, 200
 ja .Hvoice_silent
 les si, [bp-6]
 call hpf_lookup
 jc .Hvoice_missing
 mov ax, cs:[bx+6]
 imul di, ax, 10
 mov ax, [di+0x5184]
 mov dx, [di+0x5186]
 mov bx, es:[si+0x30]
 imul di, bx, 10
 sub ax, [di+0x5184]
 sbb dx, [di+0x5186]
 mov [bp-0x54], ax
 mov [bp-0x52], dx
 mov byte ptr [bp-0x50], 1
 jmp .Hvoice_done
.Hvoice_missing:
 inc word ptr cs:[hpf_missed_notes-module_start]
.Hvoice_silent:
 mov word ptr [bp-0xc], 0
 mov word ptr [bp-0xa], 0
.Hvoice_done:
 pop es
 popa
 popf
 mov ax, [bp-0xc]
 mov dx, [bp-0xa]
 retf

/* Each native mono/stereo plane becomes A and B. This wrapper receives
 * the unchanged five-word native 25c2 argument frame and cleans it once.
 * Local descriptor is 0x3c bytes; native code sees exactly its original ABI.
 */
hpf_emit:
 cmp byte ptr [bp-0x50], 2
 jne .Hemit_check
 retf 10
.Hemit_check:
 cmp byte ptr [bp-0x50], 1
 je .Hemit_pair
 fj 0x3b7c, 0x25c2
.Hemit_pair:
 push bp
 mov bp, sp
 sub sp, 0x50
 pushf
 pusha
 push ds
 push es
 /* Copy the native descriptor before either branch mutates it. */
 lds si, [bp+0x0c]
 push ss
 pop es
 lea di, [bp-0x50]
 mov cx, 0x3c/2
 cld
 rep movsw
 push 0x491a
 pop ds
 mov bx, [bp] /* outer native frame */
 mov ax, ss:[bx-0x54]
 mov [bp-0x10], ax
 mov ax, ss:[bx-0x52]
 mov [bp-0x0e], ax
 /* Allocate and reserve both channels before exposing either branch. */
 pushf
 cli
 xor cx, cx
 xor bx, bx
.Hcount_available:
 push cs
 call wave_voice_available
 jnz .Hcount_next
 inc cx
.Hcount_next:
 inc bx
 cmp bx, 32
 jb .Hcount_available
 cmp word ptr [bp+2], 0x2dc8
 jne .Hcount_mono
 cmp cx, 4
 jb .Hemit_no_channels
.Hcount_mono:
 cmp cx, 2
 jb .Hemit_no_channels
 push word ptr [bp+0x0a]
 fc 0x3b7c, 0x2214
 mov [bp-0x0c], ax
 mov bx, ax
 mov byte ptr [bx+0x9a4e], 1
 push word ptr [bp+0x0a]
 fc 0x3b7c, 0x2214
 mov [bp-0x0a], ax
 mov bx, ax
 mov byte ptr [bx+0x9a4e], 1
 popf
 /* A retains source address/pitch/gain/envelope; force open filter. */
 mov ax, [bp-0x0c]
 mov [bp-0x50], al
 mov ax, [0x0c36]
 mov [bp-0x28], ax
 mov word ptr [bp-0x2a], 0
 and ax, 0x3ff8
 shl ax, 1
 mov [bp-0x26], ax
 mov [bp-0x22], ax
 mov word ptr [bp-0x24], 0
 call hpf_emit_local
 /* Restore complete native B descriptor and translate three PCM addresses. */
 push ds
 lds si, [bp+0x0c]
 push ss
 pop es
 lea di, [bp-0x50]
 mov cx, 0x3c/2
 rep movsw
 pop ds
 mov ax, [bp-0x0a]
 mov [bp-0x50], al
 mov byte ptr [bp-0x4b], 0 /* B must not MONO-choke the newly started A. */
 mov ax, [bp-0x10]
 mov dx, [bp-0x0e]
 add [bp-0x3a], ax
 adc [bp-0x38], dx
 add [bp-0x36], ax
 adc [bp-0x34], dx
 add [bp-0x32], ax
 adc [bp-0x30], dx
 call hpf_emit_local
 pushf
 cli
 mov bx, [bp-0x0c]
 mov ax, [bp-0x0a]
 mov si, ax
 inc al
 mov cs:[bx+hpf_pairs-module_start], al
 mov ax, bx
 inc al
 mov cs:[si+hpf_pairs-module_start], al
 /* Keep both planes reserved until the outer note finishes. In
    particular, a stereo right plane must not steal its new left plane. */
 mov di, [bp]
 cmp word ptr [bp+2], 0x2dc8
 jne .Hsave_last_pair
 mov ss:[di-0x58], bx
 mov ss:[di-0x56], si
 jmp .Hsaved_pair
.Hsave_last_pair:
 mov ss:[di-0x5c], bx
 mov ss:[di-0x5a], si
.Hsaved_pair:
 popf
 jmp .Hemit_done
.Hemit_no_channels:
 popf
 mov bx, [bp]
 mov byte ptr ss:[bx-0x50], 2
 inc word ptr cs:[hpf_missed_notes-module_start]
.Hemit_done:
 pop es
 pop ds
 popa
 popf
 leave
 retf 10
hpf_emit_local:
 push ss
 lea ax, [bp-0x50]
 push ax
 push word ptr [bp+0x0a]
 push word ptr [bp+8]
 push word ptr [bp+6]
 fc 0x3b7c, 0x25c2
 ret

/* Stop both members using the same native three-tick volume ramp. */
hpf_stop:
 push bp
 mov bp, sp
 pushf
 cli
 pusha
 mov bx, [bp+6]
 cmp bx, 32
 jae .Hstop_single
 xor ax, ax
 mov al, cs:[bx+hpf_pairs-module_start]
 mov byte ptr cs:[bx+hpf_pairs-module_start], 0
 test ax, ax
 jz .Hstop_single
 dec ax
 mov si, ax
 mov byte ptr cs:[si+hpf_pairs-module_start], 0
 push ax
 push cs
 call hpf_stop_original
.Hstop_single:
 push word ptr [bp+6]
 push cs
 call hpf_stop_original
 popa
 popf
 pop bp
 retf 2
hpf_stop_original:
 push bp
 mov bp, sp
 push si
 mov si, [bp+6]
 fj 0x3b7c, 0x2817

/* Allocator return: retire any former pair before reusing its member.
 * Native allocator stores its selected channel in DS:0c46. */
hpf_allocated:
 pushf
 pusha
 xor bx, bx
 mov bl, [0x0c46]
 xor ax, ax
 mov al, cs:[bx+hpf_pairs-module_start]
 mov byte ptr cs:[bx+hpf_pairs-module_start], 0
 test ax, ax
 jz .Hallocated_done
 dec ax
 mov si, ax
 mov byte ptr cs:[si+hpf_pairs-module_start], 0
 push bx
 mov bx, si
 call hpf_kill
 pop bx
 call hpf_kill
.Hallocated_done:
 popa
 popf
 mov al, [0x0c46]
 cbw
 pop si
 pop di
 fj 0x3b7c, 0x23aa
hpf_kill:
 push ax
 push bx
 push cx
 push si
 mov si, bx
 push bx
 push cs
 call hpf_stop_original
 mov ax, si
 or ah, 3
 out 0x80, ax
 xor ax, ax
 out 0x8c, ax
 /* Commit zero through the timed envelope registers. Atomic clear alone
    does not retire the playback cursor in the Classic DSP model. */
 out 0x82, ax
 out 0x84, ax
 pop si
 pop cx
 pop bx
 pop ax
 ret

/* Native Saving banner command. Draw only when a new inverse is needed.
 * Returning to native foreground dispatch repaints the underlying page. */
hpf_initializing:
 pushf
 pusha
 push ds
 push es
 push 0x1f31
 pop ds
 cmp byte ptr cs:[hpf_plain_banner-module_start],0
 jne .Hinitializing_plain
 pusha
 mov ax,cs:[hpf_progress_done-module_start]
 mov di,offset hpf_progress_done_text-module_start
 call hpf_progress_number
 mov ax,cs:[hpf_progress_total-module_start]
 mov di,offset hpf_progress_total_text-module_start
 call hpf_progress_number
 popa
 int 0x2b
 .byte 0x20
 .ascii "   INITIALIZING HPF "
hpf_progress_done_text: .ascii "  0"
 .ascii "/"
hpf_progress_total_text: .ascii "  0"
 .asciz "    "
 jmp .Hinitializing_drawn
.Hinitializing_plain:
 int 0x2b
 .byte 0x20
 .asciz "       INITIALIZING HPF"
.Hinitializing_drawn:
 mov byte ptr cs:[hpf_banner_shown-module_start], 1
 pop es
 pop ds
 popa
 popf
 ret
hpf_hide_initializing:
 cmp byte ptr cs:[hpf_banner_shown-module_start], 0
 je .Hbanner_hidden
 push ds
 push 0x1f31
 pop ds
 /* Native transient-message dismiss: clear overlay and refresh LCD. */
 auxcall 0x405b
 mov byte ptr cs:[hpf_banner_shown-module_start], 0
 pop ds
.Hbanner_hidden:
 ret

/* Native 16 LEVELS restores an eight-character NOTE VAR field. Remove
 * its final cell from all LCD layers after drawing seven-char REGIONS. */
hpf_trim_regions_cell:
 pusha
 push ds
 push 0x1f31
 pop ds
 mov bx, 0xdd90+25*32+14
 mov dx, 3
.Hlabel_plane:
 mov cx, 9
.Hlabel_row:
 and byte ptr [bx], 0xe0
 and byte ptr [bx+1], 0x7f
 add bx, 32
 loop .Hlabel_row
 add bx, 1920-9*32
 dec dx
 jnz .Hlabel_plane
 pop ds
 popa
 ret

hpf_freq_display:
 xor ax, ax
 mov al, es:[si+0x12]
 retf

hpf_freq_editor:
 push 200
 push 3
 push 0x00a4
 push 25
 fj 0x3000, 0x5824

/* End of complete native note (both stereo planes). Release reservations
 * together, or retire every prepared member on an incomplete admission. */
hpf_finish:
 mov byte ptr cs:[lazy_pending-module_start],0
 pushf
 cli
 pusha
 /* Finish all allocator bookkeeping before issuing any key-on. */
 mov si, -0x5c
.Hfinish_member:
 mov bx, [bp+si]
 cmp bx, 32
 jae .Hfinish_next
 mov byte ptr [bx+0x9a4e], 0
 cmp byte ptr [bp-0x50], 2
 jne .Hfinish_next
 call hpf_kill
.Hfinish_next:
 add si, 2
 cmp si, -0x54
 jb .Hfinish_member
 cmp byte ptr [bp-0x50], 1
 jne .Hfinish_restore
 /* Read/mask the shared control word once, exactly as native 1606 does.
    DX stays ready for both pairs; no read, call or branch splits A/B. */
 in ax, 0x88
 and al, 0x7f
 or ah, 1
 mov dx, ax
 mov ax, [bp-0x5c]
 mov bx, [bp-0x5a]
 call hpf_start_pair
 mov ax, [bp-0x58]
 mov bx, [bp-0x56]
 call hpf_start_pair
.Hfinish_restore:
 popa
 popf
 cmp byte ptr [bp-0x50], 0
 jne .Hfinish_aborted
 fj 0x3b7c, 0x1606
.Hfinish_aborted:
 retf

/* AX=A channel, BX=B channel, DX=prepared native key-on control word. */
hpf_start_pair:
 cmp ax, 32
 jae .Hpair_not_prepared
 cmp bx, 32
 jae .Hpair_not_prepared
 or ah, 7
 or bh, 7
 out 0x80, ax
 mov ax, dx
hpf_pair_first_keyon:
 out 0x88, ax
 mov ax, bx
 out 0x80, ax
 mov ax, dx
hpf_pair_second_keyon:
 out 0x88, ax
.Hpair_not_prepared:
 ret
hpf_unbind_idle:
 pushf
 push ax
 push ds
 push 0x1f31
 pop ds
 mov ax, cs
 cmp [0x0e4a], ax
 jne .Hunbound
 cmp word ptr [0x0e48], offset hpf_idle-module_start
 jne .Hunbound
 mov ax, cs:[hpf_old_idle-module_start]
 mov [0x0e48], ax
 mov ax, cs:[hpf_old_idle-module_start+2]
 mov [0x0e4a], ax
.Hunbound:
 pop ds
 pop ax
 popf
 ret
hpf_progress_begin:
 push es
 push cs
 pop es
 mov di,offset hpf_progress_state-module_start
 xor ax,ax
 mov cx,(6+(H_SOURCE_MAX+7)/8+1)/2
 rep stosw
 pop es
 ret
/* Count each missing PCM source once across every program and pad. */
hpf_progress_plan:
 pusha
 call hpf_lookup
 jnc .Hplan_done
 mov ax,es:[si+0x30]
 cmp ax,H_SOURCE_MAX
 jae .Hplan_done
 mov bx,ax
 shr bx,3
 and al,7
 mov cl,al
 mov al,1
 shl al,cl
 test cs:[bx+hpf_progress_seen-module_start],al
 jnz .Hplan_done
 or cs:[bx+hpf_progress_seen-module_start],al
 inc word ptr cs:[hpf_progress_total-module_start]
.Hplan_done:
 popa
 clc
 ret
/* AX=0..256, CS:DI=three character decimal field; blank leading zeros. */
hpf_progress_number:
 mov dl,100
 div dl
 xchg al,ah
 mov dl,ah
 add dl,'0'
 cmp dl,'0'
 jne .Hhundreds
 mov dl,' '
.Hhundreds:
 mov cs:[di],dl
 aam 10
 add ax,0x3030
 cmp dl,' '
 jne .Htens
 cmp ah,'0'
 jne .Htens
 mov ah,' '
.Htens:
 xchg al,ah
 mov cs:[di+1],ax
 ret
hpf_code_end:

/* ---- end hpf.inc ---- */

/* ---- hpf_data.inc ---- */
.balign 2
hpf_epoch: .long 1
hpf_busy: .byte 0
hpf_banner_shown: .byte 0
hpf_scan_lock: .byte 0
hpf_quiet_done: .byte 0
hpf_pairs: .fill 32,1,0
.balign 2
hpf_cache: .fill H_COUNT*H_SIZE,1,0
hpf_prepare_failures: .word 0
hpf_missed_notes: .word 0
hpf_copies: .word 0

.balign 2
hpf_old_idle: .long 0

.equ H_SOURCE_MAX,130
.balign 2
hpf_progress_state:
hpf_progress_pass: .word 0
hpf_progress_total: .word 0
hpf_progress_done: .word 0
hpf_progress_seen: .fill (H_SOURCE_MAX+7)/8,1,0
.balign 2

/* Outside progress_state: hpf_progress_begin must not reset this mode. */
.balign 2
hpf_plain_banner: .word 0

/* ---- end hpf_data.inc ---- */

/* ======== MPC2000XL (OS 1.20) ======== */
/* xl_hpf: assembly unit 101. */
.if MOD_UNIT == 101
/* ---- hpf.S ---- */
/* Private HPF code, state and PCM transfer buffer. */
/* ---- platform.inc ---- */
.intel_syntax noprefix
.code16
.arch i186
.text
/* ---- ram_layout.inc ---- */
.equ HPF_RAM_OFF,19360
.equ REGIONS_RAM_OFF,14928
.equ RUNTIME_RAM_OFF,6512
.equ RAM_SEG,30720
.equ RAM_WORDS,1944
.equ INIT_EDITOR_COUNT,2755
.equ INIT_COUNT_RETURN,3386
.equ INIT_EDITOR_PREVIEW_PAD,2766
.equ INIT_LAZY_VOICE,3397
.equ UI_DS,0x2275
.equ SEQ_DS,0x0fe7
.equ SYS_DS,0x582b
.macro fc seg,ip
 .byte 0x9a
 .word \ip,\seg
.endm
.macro fj seg,ip
 .byte 0xea
 .word \ip,\seg
.endm
/* ---- hpf_ports.inc ---- */
.equ RUNTIME_CS,30345
.equ RT_runtime_scan,58
.equ RT_runtime_editor_busy,63
.equ RT_runtime_voice_available,68
.equ RT_runtime_dma_read,73
.equ RT_runtime_dma_write,78
.equ RT_runtime_signal,83
.equ RT_runtime_quiet,103
.equ RT_runtime_generation_bx,0
.equ RT_runtime_generation_di,6
.equ RT_runtime_generation_bump,12
.equ RT_runtime_pcm_begin,98
.global module_start,module_end,code_end
module_start:
/* ---- hpf.inc ---- */
.equ H_SOURCE_MAX,256
/* XL-native port of the complete subtractive HPF. Addresses are XL bindings.
 * Cache entries: source node:u16, generation:u16, allocation words:u32,
 * inverse PCM word address:u32. The reserved top arena is invisible to SND. */
.equ H_COUNT,32
.equ H_SIZE,12
.equ H_ENABLE,-0x54
.equ H_DELTA,-0x58
.equ H_PAIRS,-0x60
hpf_trim_render:
 fc 0x4e16,0x9e82
 call hpf_bind_idle
 call hpf_scan_plain
 retf
hpf_params_render:
 fc 0x3e19,0x9e5a
 call hpf_bind_idle
 call hpf_scan_plain
 retf
hpf_bind_idle:
 pushf
 pusha
 push ds
 push SEQ_DS
 pop ds
 mov ax,cs
 cmp [0x310e],ax
 jne .Hbind
 cmp word ptr [0x310c],offset hpf_idle-module_start
 je .Hbound
.Hbind:
 mov ax,[0x310c]
 mov cs:[hpf_old_idle-module_start],ax
 mov ax,[0x310e]
 mov cs:[hpf_old_idle-module_start+2],ax
 mov ax,[0x3110]
 mov cs:[hpf_old_idle-module_start+4],ax
 mov word ptr [0x310c],offset hpf_idle-module_start
 mov [0x310e],cs
 mov word ptr [0x3110],SYS_DS
.Hbound:
 pop ds
 popa
 popf
 ret
hpf_unbind_idle:
 pushf
 pusha
 push ds
 push SEQ_DS
 pop ds
 mov ax,cs
 cmp [0x310e],ax
 jne .Hunbound
 cmp word ptr [0x310c],offset hpf_idle-module_start
 jne .Hunbound
 mov ax,cs:[hpf_old_idle-module_start]
 mov [0x310c],ax
 mov ax,cs:[hpf_old_idle-module_start+2]
 mov [0x310e],ax
 mov ax,cs:[hpf_old_idle-module_start+4]
 mov [0x3110],ax
.Hunbound:
 pop ds
 popa
 popf
 ret
hpf_idle:
 pushf
 pusha
 push ds
 push es
 mov ax,cs:[hpf_old_idle-module_start]
 or ax,cs:[hpf_old_idle-module_start+2]
 jz .Hidle_scan
 mov ds,cs:[hpf_old_idle-module_start+4]
 call dword ptr cs:[hpf_old_idle-module_start]
.Hidle_scan:
 call hpf_scan_plain
 pop es
 pop ds
 popa
 popf
 retf
hpf_source_valid:
 mov ax,es
 cmp ax,SYS_DS
 jne .Hbad_source
 cmp si,0x991a
 jb .Hbad_source
 cmp si,0xd71a
 jae .Hbad_source
 test byte ptr es:[si+0x0d],1
 jnz .Hbad_source
 mov ax,si
 sub ax,0x991a
 xor dx,dx
 mov cx,62
 div cx
 test dx,dx
 jnz .Hbad_source
 shl ax,1
 mov di,ax
 clc
 ret
.Hbad_source:
 stc
 ret
/* ES:SI -> row BX, CF. All callers save working registers. */
hpf_lookup:
 cmp byte ptr cs:[hpf_dirty-module_start],0
 jne .Hlookup_bad
 call hpf_source_valid
 jc .Hlookup_bad
 mov bx,offset hpf_cache-module_start
 mov cx,H_COUNT
.Hlookup_next:
 cmp cs:[bx],si
 jne .Hlookup_skip
 call hpf_valid
 jnc .Hlookup_return
.Hlookup_skip:
 add bx,H_SIZE
 loop .Hlookup_next
.Hlookup_bad:
 stc
 ret
.Hlookup_return:
 clc
 ret
/* BX row, SI source, DI source generation index. */
hpf_valid:
 fc RUNTIME_CS,RT_runtime_generation_di
 cmp cs:[bx+2],ax
 jne .Hvalid_bad
 mov ax,es:[si+0x0e]
 cmp cs:[bx+4],ax
 jne .Hvalid_bad
 mov ax,es:[si+0x10]
 cmp cs:[bx+6],ax
 jne .Hvalid_bad
 clc
 ret
.Hvalid_bad:
 stc
 ret
hpf_invalidate:
 pushf
 cmp byte ptr cs:[hpf_busy-module_start],0
 jne .Hinvalidated
 cmp byte ptr cs:[hpf_dirty-module_start],0
 jne .Hinvalidated
 mov byte ptr cs:[hpf_dirty-module_start],1
 fc RUNTIME_CS,RT_runtime_quiet
.Hinvalidated:
 popf
 ret
hpf_reset:
 fc RUNTIME_CS,RT_runtime_quiet
 push es
 push cs
 pop es
 mov di,offset hpf_cache-module_start
 xor ax,ax
 mov cx,H_COUNT*H_SIZE/2
 rep stosw
 mov ax,cs:[hpf_arena_original-module_start]
 mov dx,cs:[hpf_arena_original-module_start+2]
 test dx,dx
 jz .Hreset_done
 mov [0x8fc6],ax
 mov [0x8fc8],dx
.Hreset_done:
 mov byte ptr cs:[hpf_dirty-module_start],0
 pop es
 ret
/* Foreground only. Reclaim/rebuild all inverse rows after destructive PCM
 * writes; START/END do not invalidate the allocation or copy. */
/* Interactive redraw/idle: scope the banner mode to this scan only.
 * MAIN preparation after loading keeps the existing counted banner.
 * Preserve flags and the previous mode, including nested foreground calls. */
hpf_scan_plain:
 push word ptr cs:[hpf_plain_banner-module_start]
 mov word ptr cs:[hpf_plain_banner-module_start],1
 call hpf_scan
 pop word ptr cs:[hpf_plain_banner-module_start]
 ret

hpf_scan:
 pushf
 pusha
 push ds
 push es
 cmp byte ptr cs:[hpf_busy-module_start],0
 jne .Hscan_done
 fc RUNTIME_CS,RT_runtime_editor_busy
 jne .Hscan_done
 push SEQ_DS
 pop ds
 cmp byte ptr [0x4371],0
 jne .Hscan_done
 push SYS_DS
 pop ds
 cmp byte ptr cs:[hpf_dirty-module_start],0
 jne .Hscan_reset
 mov bx,offset hpf_cache-module_start
 mov bp,H_COUNT
.Hcheck_rows:
 mov si,cs:[bx]
 test si,si
 jz .Hcheck_next
 push SYS_DS
 pop es
 call hpf_source_valid
 jc .Hscan_reset
 call hpf_valid
 jc .Hscan_reset
.Hcheck_next:
 add bx,H_SIZE
 dec bp
 jnz .Hcheck_rows
 jmp .Hscan_programs
.Hscan_reset:
 call hpf_reset
.Hscan_programs:
 call hpf_progress_begin
.Hprogress_pass:
 xor bp,bp
.Hprogram:
 xor di,di
.Hnote:
 push 0x65ae
 pop es
 imul bx,di,24
 add bx,bp
 cmp byte ptr es:[bx+30+0x0d],100
 jbe .Hnote_next
 cmp byte ptr es:[bx+30+0x0d],200
 ja .Hnote_next
 push bp
 push di
 push bx
 mov si,di
 shl si,2
 add si,bp
 les si,es:[si+0x7de]
 mov ax,es
 or ax,si
 jz .Hnote_empty
 cmp word ptr cs:[hpf_progress_pass-module_start],0
 jne .Hprogress_prepare
 call hpf_progress_plan
 jmp .Hnote_prepared
.Hprogress_prepare:
 call hpf_prepare
 jmp .Hnote_prepared
.Hnote_empty:
 clc
.Hnote_prepared:
 pop bx
 pop di
 pop bp
 jnc .Hnote_next
 push 0x65ae
 pop es
 mov byte ptr es:[bx+30+0x0d],100
 inc word ptr cs:[hpf_prepare_failures-module_start]
 fc RUNTIME_CS,RT_runtime_signal
.Hnote_next:
 inc di
 cmp di,64
 jb .Hnote
 add bp,0x99e
 cmp bp,24*0x99e
 jb .Hprogram
 inc word ptr cs:[hpf_progress_pass-module_start]
 cmp word ptr cs:[hpf_progress_pass-module_start],1
 je .Hprogress_pass
 cmp byte ptr cs:[hpf_busy-module_start],0
 je .Hscan_done
 mov byte ptr cs:[hpf_busy-module_start],0
 /* Native transient-message dismissal and foreground repaint. */
 int 0x8f
 .byte 1
 fc RUNTIME_CS,RT_runtime_signal
.Hscan_done:
 pop es
 pop ds
 popa
 popf
 ret
hpf_prepare:
 push bp
 mov bp,sp
 sub sp,20
 pusha
 push es
 mov [bp-2],si
 call hpf_lookup
 jnc .Hprepare_ok
 call hpf_source_valid
 jc .Hprepare_bad
 mov [bp-4],di
 mov bx,offset hpf_cache-module_start
 mov cx,H_COUNT
.Hslot:
 cmp word ptr cs:[bx],0
 je .Hslot_found
 add bx,H_SIZE
 loop .Hslot
 jmp .Hprepare_bad
.Hslot_found:
 mov [bp-6],bx
 cmp byte ptr cs:[hpf_busy-module_start],0
 jne .Hquiet_done
 mov byte ptr cs:[hpf_busy-module_start],1
 fc RUNTIME_CS,RT_runtime_quiet
.Hquiet_done:
 call hpf_initializing
 cmp word ptr cs:[hpf_arena_original-module_start+2],0
 jne .Harena_known
 mov ax,[0x8fc6]
 mov dx,[0x8fc8]
 mov cs:[hpf_arena_original-module_start],ax
 mov cs:[hpf_arena_original-module_start+2],dx
.Harena_known:
 mov ax,[0x8fc6]
 mov dx,[0x8fc8]
 sub ax,es:[si+0x0e]
 sbb dx,es:[si+0x10]
 jc .Hprepare_bad
 and ax,0xfff0
 mov [bp-8],ax
 mov [bp-10],dx
 fc 0x3e19,0x193e /* live native PCM high-water mark */
 cmp dx,[bp-10]
 ja .Hprepare_bad
 jb .Harena_space
 cmp ax,[bp-8]
 ja .Hprepare_bad
.Harena_space:
 mov si,[bp-2]
 push SYS_DS
 pop es
 mov ax,[bp-8]
 mov dx,[bp-10]
 mov [0x8fc6],ax
 mov [0x8fc8],dx
 mov bx,[bp-6]
 mov cs:[bx+8],ax
 mov cs:[bx+10],dx
 mov ax,es:[si+0x0a]
 mov dx,es:[si+0x0c]
 mov [bp-12],ax
 mov [bp-14],dx
 mov ax,es:[si+0x0e]
 mov dx,es:[si+0x10]
 mov [bp-16],ax
 mov [bp-18],dx
 mov cs:[bx+4],ax
 mov cs:[bx+6],dx
.Hcopy:
 mov cx,16
 cmp word ptr [bp-18],0
 jne .Hchunk
 cmp [bp-16],cx
 jae .Hchunk
 mov cx,[bp-16]
.Hchunk:
 test cx,cx
 jz .Hpublish
 mov [bp-20],cx
 pushf
 cli
 push 0x1000
 push cx
 push cs
 push offset hpf_dma-module_start
 push word ptr [bp-14]
 push word ptr [bp-12]
 fc RUNTIME_CS,RT_runtime_dma_read
 add sp,12
 mov cx,[bp-20]
 mov si,offset hpf_dma-module_start
.Hnegate:
 mov ax,cs:[si]
 neg ax
 jno .Hnegated
 mov ax,0x7fff
.Hnegated:
 mov cs:[si],ax
 add si,2
 loop .Hnegate
 push word ptr [bp-20]
 push cs
 push offset hpf_dma-module_start
 push word ptr [bp-10]
 push word ptr [bp-8]
 fc RUNTIME_CS,RT_runtime_dma_write
 add sp,10
 popf
 mov ax,[bp-20]
 add [bp-12],ax
 adc word ptr [bp-14],0
 add [bp-8],ax
 adc word ptr [bp-10],0
 sub [bp-16],ax
 sbb word ptr [bp-18],0
 jmp .Hcopy
.Hpublish:
 mov bx,[bp-6]
 mov si,[bp-2]
 mov cs:[bx],si
 mov di,[bp-4]
 fc RUNTIME_CS,RT_runtime_generation_di
 mov cs:[bx+2],ax
 inc word ptr cs:[hpf_copies-module_start]
 inc word ptr cs:[hpf_progress_done-module_start]
.Hprepare_ok:
 pop es
 popa
 leave
 clc
 ret
.Hprepare_bad:
 pop es
 popa
 leave
 stc
 ret
hpf_pcm_write:
 call hpf_invalidate
 enter 4,0
 push di
 fj 0x3e19,0x0039
hpf_pcm_move:
 call hpf_invalidate
 enter 10,0
 push si
 fj 0x3e19,0x022d
hpf_filter_value:
 mov al,es:[di+0x0d]
 cmp al,100
 jbe .Hfilter
 sub al,100
 cmp al,99
 jbe .Hfilter
 mov al,99
.Hfilter:
 xor ah,ah
 retf
hpf_voice_start:
 mov byte ptr [bp+H_ENABLE],0
 mov word ptr [bp+H_PAIRS],0xffff
 mov word ptr [bp+H_PAIRS+2],0xffff
 mov word ptr [bp+H_PAIRS+4],0xffff
 mov word ptr [bp+H_PAIRS+6],0xffff
 pushf
 pusha
 push es
 cmp byte ptr cs:[hpf_busy-module_start],0
 jne .Hsilent
 les si,[bp+0x0e]
 mov al,es:[si+0x0d]
 cmp al,100
 jbe .Hvoice_done
 cmp al,200
 ja .Hsilent
 les si,[bp-8]
 call hpf_lookup
 jc .Hmissing
 mov ax,cs:[bx+8]
 mov dx,cs:[bx+10]
 sub ax,es:[si+0x0a]
 sbb dx,es:[si+0x0c]
 mov [bp+H_DELTA],ax
 mov [bp+H_DELTA+2],dx
 mov byte ptr [bp+H_ENABLE],1
 jmp .Hvoice_done
.Hmissing:
 inc word ptr cs:[hpf_missed_notes-module_start]
.Hsilent:
 mov word ptr [bp-4],0
 mov word ptr [bp-2],0
.Hvoice_done:
 pop es
 popa
 popf
 retf
/* XL emit ABI: FAR descriptor at +6, three scalar words at +10,+12,+14.
 * Caller owns the ten argument bytes. Descriptor is 0x40 bytes. */
hpf_emit:
 cmp byte ptr [bp+H_ENABLE],2
 je .Hemit_return
 cmp byte ptr [bp+H_ENABLE],1
 je .Hemit_pair
 fj 0x35b0,0x25ac
.Hemit_return:
 retf
.Hemit_pair:
 push bp
 mov bp,sp
 sub sp,0x60
 pushf
 pusha
 push ds
 push es
 lds si,[bp+6]
 push ss
 pop es
 lea di,[bp-0x60]
 mov cx,0x20
 cld
 rep movsw
 push SYS_DS
 pop ds
 mov bx,[bp]
 mov ax,ss:[bx+H_DELTA]
 mov [bp-0x10],ax
 mov ax,ss:[bx+H_DELTA+2]
 mov [bp-0x0e],ax
 pushf
 cli
 xor cx,cx
 xor bx,bx
.Hcount:
 fc RUNTIME_CS,RT_runtime_voice_available
 jnz .Hcount_next
 inc cx
.Hcount_next:
 inc bx
 cmp bx,32
 jb .Hcount
 cmp word ptr [bp+2],0x3587 /* first stereo plane returns at 39087 */
 jne .Hmono_count
 cmp cx,4
 jb .Hno_channels
.Hmono_count:
 cmp cx,2
 jb .Hno_channels
 call hpf_allocate_local
 mov [bp-0x0c],ax
 call hpf_allocate_local
 mov [bp-0x0a],ax
 popf
 mov ax,[bp-0x0c]
 mov [bp-0x60],al
 /* Descriptor offsets 0x2a cutoff, 0x28 step, 0x2c/30 coefficients. */
 mov ax,[0x736] /* cutoff table 066e + 2*100 */
 mov [bp-0x36],ax
 mov word ptr [bp-0x38],0
 and ax,0x3ff8
 shl ax,1
 mov [bp-0x34],ax
 mov [bp-0x30],ax
 mov word ptr [bp-0x32],0
 call hpf_emit_local
 push ds
 lds si,[bp+6]
 push ss
 pop es
 lea di,[bp-0x60]
 mov cx,0x20
 rep movsw
 pop ds
 mov ax,[bp-0x0a]
 mov [bp-0x60],al
 mov byte ptr [bp-0x58],0 /* B does not MONO-choke A. */
 mov ax,[bp-0x10]
 mov dx,[bp-0x0e]
 add [bp-0x48],ax
 adc [bp-0x46],dx
 add [bp-0x44],ax
 adc [bp-0x42],dx
 add [bp-0x40],ax
 adc [bp-0x3e],dx
 call hpf_emit_local
 pushf
 cli
 mov bx,[bp-0x0c]
 mov si,[bp-0x0a]
 mov ax,si
 inc al
 mov cs:[bx+hpf_pairs-module_start],al
 mov ax,bx
 inc al
 mov cs:[si+hpf_pairs-module_start],al
 mov di,[bp]
 cmp word ptr [bp+2],0x3587
 jne .Hlast_pair
 mov ss:[di+H_PAIRS+4],bx
 mov ss:[di+H_PAIRS+6],si
 jmp .Hpair_saved
.Hlast_pair:
 mov ss:[di+H_PAIRS],bx
 mov ss:[di+H_PAIRS+2],si
.Hpair_saved:
 popf
 jmp .Hemit_done
.Hno_channels:
 popf
 mov bx,[bp]
 mov byte ptr ss:[bx+H_ENABLE],2
 inc word ptr cs:[hpf_missed_notes-module_start]
.Hemit_done:
 pop es
 pop ds
 popa
 popf
 leave
 retf
hpf_allocate_local:
 xor ax,ax
 mov al,[bp-0x5d]
 push ax
 mov al,[bp-0x5e]
 push ax
 fc 0x3e19,0x34f0
 add sp,4
 xor ah,ah
 mov bx,ax
 mov byte ptr [bx+0xd7fe],1
 ret
hpf_emit_local:
 push word ptr [bp+0x0e]
 push word ptr [bp+0x0c]
 push word ptr [bp+0x0a]
 push ss
 lea ax,[bp-0x60]
 push ax
 fc 0x35b0,0x25ac
 add sp,10
 ret
hpf_finish:
 pushf
 cli
 pusha
 mov si,H_PAIRS
.Hfinish_member:
 mov bx,[bp+si]
 cmp bx,32
 jae .Hfinish_next
 mov byte ptr [bx+0xd7fe],0
 cmp byte ptr [bp+H_ENABLE],2
 jne .Hfinish_next
 call hpf_kill
.Hfinish_next:
 add si,2
 cmp si,H_DELTA
 jb .Hfinish_member
 cmp byte ptr [bp+H_ENABLE],1
 jne .Hfinish_restore
 in ax,0x88
 and al,0x7f
 or ah,1
 mov dx,ax
 mov ax,[bp+H_PAIRS]
 mov bx,[bp+H_PAIRS+2]
 call hpf_start_pair
 mov ax,[bp+H_PAIRS+4]
 mov bx,[bp+H_PAIRS+6]
 call hpf_start_pair
.Hfinish_restore:
 popa
 popf
 cmp byte ptr [bp+H_ENABLE],0
 jne .Hfinish_done
 fj 0x3e19,0x0400
.Hfinish_done:
 retf
hpf_start_pair:
 cmp ax,32
 jae .Hpair_return
 cmp bx,32
 jae .Hpair_return
 or ah,7
 or bh,7
 out 0x80,ax
 mov ax,dx
hpf_pair_first_keyon:
 out 0x88,ax
 mov ax,bx
 out 0x80,ax
 mov ax,dx
hpf_pair_second_keyon:
 out 0x88,ax
.Hpair_return:
 ret
hpf_stop:
 push bp
 mov bp,sp
 pushf
 cli
 pusha
 mov bx,[bp+6]
 cmp bx,32
 jae .Hstop_single
 xor ax,ax
 mov al,cs:[bx+hpf_pairs-module_start]
 mov byte ptr cs:[bx+hpf_pairs-module_start],0
 test ax,ax
 jz .Hstop_single
 dec ax
 mov si,ax
 mov byte ptr cs:[si+hpf_pairs-module_start],0
 push ax
 push cs
 call hpf_stop_original
 add sp,2
.Hstop_single:
 push word ptr [bp+6]
 push cs
 call hpf_stop_original
 add sp,2
 popa
 popf
 pop bp
 retf
hpf_stop_original:
 push bp
 mov bp,sp
 push si
 mov si,[bp+6]
 fj 0x3e19,0x3a3d
hpf_allocated_early:
 mov al,[0x4d6]
 call hpf_retire_pair
 pop si
 pop di
 fj 0x3e19,0x3615
hpf_allocated_late:
 mov al,[bp-3]
 mov [0x4d6],al
 call hpf_retire_pair
 fj 0x3e19,0x36b1
hpf_retire_pair:
 pushf
 pusha
 xor ah,ah
 mov bx,ax
 xor ax,ax
 mov al,cs:[bx+hpf_pairs-module_start]
 mov byte ptr cs:[bx+hpf_pairs-module_start],0
 test ax,ax
 jz .Hretired
 dec ax
 mov si,ax
 mov byte ptr cs:[si+hpf_pairs-module_start],0
 push bx
 mov bx,si
 call hpf_kill
 pop bx
 call hpf_kill
.Hretired:
 popa
 popf
 ret
hpf_kill:
 pusha
 mov si,bx
 push bx
 push cs
 call hpf_stop_original
 add sp,2
 mov ax,si
 or ah,3
 out 0x80,ax
 xor ax,ax
 out 0x8c,ax
 out 0x82,ax
 out 0x84,ax
 popa
 ret
hpf_scan_api:
 call hpf_scan
 retf
hpf_invalidate_api:
 call hpf_invalidate
 retf
hpf_unbind_api:
 call hpf_unbind_idle
 retf
/* ---- hpf_progress.inc ---- */
hpf_progress_begin:
 push es
 push cs
 pop es
 mov di,offset hpf_progress_state-module_start
 xor ax,ax
 mov cx,(6+(H_SOURCE_MAX+7)/8+1)/2
 rep stosw
 pop es
 ret
/* Count each missing PCM source once across every program and pad. */
hpf_progress_plan:
 pusha
 call hpf_lookup
 jnc .Hplan_done
 call hpf_source_valid
 jc .Hplan_done
 mov ax,di
 shr ax,1
 mov bx,ax
 shr bx,3
 and al,7
 mov cl,al
 mov al,1
 shl al,cl
 test cs:[bx+hpf_progress_seen-module_start],al
 jnz .Hplan_done
 or cs:[bx+hpf_progress_seen-module_start],al
 inc word ptr cs:[hpf_progress_total-module_start]
.Hplan_done:
 popa
 clc
 ret
/* AX=0..256, CS:DI=three character decimal field; blank leading zeros. */
hpf_progress_number:
 mov dl,100
 div dl
 xchg al,ah
 mov dl,ah
 add dl,'0'
 cmp dl,'0'
 jne .Hhundreds
 mov dl,' '
.Hhundreds:
 mov cs:[di],dl
 aam 10
 add ax,0x3030
 cmp dl,' '
 jne .Htens
 cmp ah,'0'
 jne .Htens
 mov ah,' '
.Htens:
 xchg al,ah
 mov cs:[di+1],ax
 ret
hpf_initializing:
 pushf
 pusha
 push es
 cmp byte ptr cs:[hpf_plain_banner-module_start],0
 jne .Hinitializing_plain
 pusha
 mov ax,cs:[hpf_progress_done-module_start]
 mov di,offset hpf_progress_done_text-module_start
 call hpf_progress_number
 mov ax,cs:[hpf_progress_total-module_start]
 mov di,offset hpf_progress_total_text-module_start
 call hpf_progress_number
 popa
 int 0x8f
 .byte 6
 .ascii "   INITIALIZING HPF "
hpf_progress_done_text: .ascii "  0"
 .ascii "/"
hpf_progress_total_text: .ascii "  0"
 .asciz "    "
 jmp .Hinitializing_drawn
.Hinitializing_plain:
 int 0x8f
 .byte 6
 .asciz "   INITIALIZING HPF    "
.Hinitializing_drawn:
 pop es
 popa
 popf
 ret
code_end:
.balign 2
hpf_data_start:
/* ---- hpf_data.inc ---- */
.equ H_SOURCE_MAX,256
/* Boot-path state stays in the BIN: native 3E19:0034 (HPF invalidate)
   and 3E19:3A02->3A36 (hpf_stop) run during wave-memory detection, which
   uses RAM 0x78000-0x7C003 as its test buffer. */
.balign 2
hpf_busy: .byte 0
hpf_dirty: .byte 0
hpf_pairs: .fill 32,1,0
/* RAM-only state (not stored in MPC2KXL.BIN). HPF_RAM_OFF is the
   offset of its physical RAM block relative to this module base. */
.struct HPF_RAM_OFF
__ram_HPF_begin:
__ram_hpf_old_idle: .skip 6
__ram_hpf_arena_original: .skip 4
__ram_hpf_cache: .skip H_COUNT*H_SIZE
__ram_hpf_copies: .skip 2
__ram_hpf_prepare_failures: .skip 2
__ram_hpf_missed_notes: .skip 2
.balign 2
__ram_hpf_dma: .skip 32
.balign 2
__ram_hpf_progress_state: .skip 0
__ram_hpf_progress_pass: .skip 2
__ram_hpf_progress_total: .skip 2
__ram_hpf_progress_done: .skip 2
__ram_hpf_progress_seen: .skip (H_SOURCE_MAX+7)/8
.balign 2
__ram_hpf_plain_banner: .skip 2
.balign 16
__ram_HPF_end:
.text
.equ hpf_old_idle, module_start+__ram_hpf_old_idle
.equ hpf_arena_original, module_start+__ram_hpf_arena_original
.equ hpf_cache, module_start+__ram_hpf_cache
.equ hpf_copies, module_start+__ram_hpf_copies
.equ hpf_prepare_failures, module_start+__ram_hpf_prepare_failures
.equ hpf_missed_notes, module_start+__ram_hpf_missed_notes
.equ hpf_dma, module_start+__ram_hpf_dma
.equ hpf_progress_state, module_start+__ram_hpf_progress_state
.equ hpf_progress_pass, module_start+__ram_hpf_progress_pass
.equ hpf_progress_total, module_start+__ram_hpf_progress_total
.equ hpf_progress_done, module_start+__ram_hpf_progress_done
.equ hpf_progress_seen, module_start+__ram_hpf_progress_seen
.equ hpf_plain_banner, module_start+__ram_hpf_plain_banner
.equ HPF_RAM_BYTES, __ram_HPF_end-__ram_HPF_begin
.balign 4
module_end:

.endif /* xl_hpf */
