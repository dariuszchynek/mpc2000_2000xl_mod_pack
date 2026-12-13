/* Lazy chop - assembly source sections (Classic and XL).
 * Source only: no firmware, no original bytes, no build recipe. Sections of one feature are
 * not independent firmware patches; native hooks, placement and relocation must be supplied
 * separately for the exact target image. Each source file is preceded by a marker comment
 * with its file name; .include directives are replaced in place by the included file.
 * Where a table of original bytes was needed to verify a target image it is omitted here.
 */
/* ======== MPC2000 Classic (OS 1.72) ======== */
/* ---- lazy.inc ---- */
/* Classic LAZY: draft boundaries are playable without publishing a map.
 * New pads only capture DSP position; existing pads trigger native playback.
 * No allocation, DMA or map commit in the pad callback. */
.equ M_LAZY,106
lazy_owns:
 cmp byte ptr cs:[editor_active-module_start],1
 jne .Llazy_not_owned
 cmp byte ptr cs:[lazy_mode-module_start],1
 jne .Llazy_not_owned
 cmp si,cs:[editor_source-module_start]
 jne .Llazy_not_owned
 push ax
 mov ax,es
 cmp ax,cs:[editor_source-module_start+2]
 pop ax
 jne .Llazy_not_owned
 clc
 ret
.Llazy_not_owned:
 stc
 ret
lazy_count:
 mov al,cs:[bx+C_COUNT]
 call lazy_owns
 jc .Llazy_count_done
 mov al,cs:[editor_count-module_start]
.Llazy_count_done:
 ret
lazy_layout:
 call lazy_owns
 jc .Llazy_layout_done
 xor ch,ch
 mov cl,[bp-0x46]
 mov di,cx
 shl di,2
 add di,offset editor_points-module_start
.Llazy_layout_done:
 ret
lazy_base_capture:
 pushf
 call lazy_owns
 jc .Llazy_base_done
 mov cs:[lazy_base-module_start],ax
 mov cs:[lazy_base-module_start+2],dx
.Llazy_base_done:
 popf
 ret
lazy_capture:
 pushf
 cmp byte ptr cs:[lazy_playing-module_start],1
 jne .Llazy_capture_pending
 cmp cl,cs:[lazy_voice-module_start]
 jne .Llazy_capture_pending
 mov byte ptr cs:[lazy_playing-module_start],0
.Llazy_capture_pending:
 cmp byte ptr cs:[lazy_pending-module_start],1
 jne .Llazy_capture_done
 cmp byte ptr es:[bx+3],4
 jne .Llazy_capture_done
 mov cs:[lazy_voice-module_start],cl
 /* Follow the last descriptor until hpf_finish closes this emission.
    Stereo/HPF voices have independent PCM bases but equal slice offsets. */
 pusha
 xor ax,ax
 mov al,cs:[editor_region-module_start]
 mov si,ax
 shl si,2
 mov ax,es:[bx+22]
 mov dx,es:[bx+24]
 sub ax,cs:[si+editor_points-module_start]
 sbb dx,cs:[si+editor_points-module_start+2]
 mov cs:[lazy_base-module_start],ax
 mov cs:[lazy_base-module_start+2],dx
 popa
 mov byte ptr cs:[lazy_playing-module_start],1
.Llazy_capture_done:
 popf
 ret
lazy_stop:
 cmp byte ptr cs:[lazy_mode-module_start],1
 jne .Llazy_stop_done
 call regions_quiet
 mov byte ptr cs:[lazy_playing-module_start],0
 mov byte ptr cs:[lazy_pending-module_start],0
.Llazy_stop_done:
 ret
lazy_leave:
 call lazy_stop
 mov byte ptr cs:[lazy_mode-module_start],0
 ret
lazy_clean:
 call lazy_stop
 pusha
 push es
 les si,cs:[editor_source-module_start]
 mov ax,es:[si+0x14]
 mov dx,es:[si+0x16]
 mov cs:[editor_points-module_start],ax
 mov cs:[editor_points-module_start+2],dx
 mov ax,es:[si+0x18]
 mov dx,es:[si+0x1a]
 mov cs:[editor_points-module_start+4],ax
 mov cs:[editor_points-module_start+6],dx
 mov byte ptr cs:[editor_count-module_start],1
 mov byte ptr cs:[editor_region-module_start],0
 call editor_fill_tail
 mov byte ptr cs:[editor_dirty-module_start],1
 mov byte ptr cs:[editor_redraw-module_start],1
 mov byte ptr cs:[editor_status-module_start],0
 mov byte ptr cs:[editor_after-module_start],0
 mov byte ptr [0x0b12],1
 pop es
 popa
 retf
lazy_enter:
 mov byte ptr cs:[lazy_mode-module_start],1
 jmp lazy_clean
/* BL = zero-based physical pad. CF=1 consumes the event without a note. */
lazy_pad:
 cmp bl,cs:[editor_count-module_start]
 jb .Llazy_replay
 jne .Llazy_consume
 cmp bl,16
 jae .Llazy_consume
 cmp byte ptr cs:[lazy_playing-module_start],1
 jne .Llazy_consume
 pushf
 cli
 pusha
 push ds
 push es
 push 0x491a
 pop ds
 xor ax,ax
 mov al,cs:[lazy_voice-module_start]
 imul si,ax,18
 cmp byte ptr [si+0x9a6e],0xff
 je .Llazy_cut_done
 out 0x80,ax
 in ax,0x82
 shr ax,12
 mov cx,ax
 in ax,0x84
 mov bx,ax
 in ax,0x86
 and ax,15
 mov dx,ax
 mov ax,bx
.rept 4
 shl ax,1
 rcl dx,1
.endr
 or ax,cx
 sub ax,cs:[lazy_base-module_start]
 sbb dx,cs:[lazy_base-module_start+2]
 jc .Llazy_cut_done
 xor bx,bx
 mov bl,cs:[editor_count-module_start]
 shl bx,2
 /* Strict forward order; reject cuts closer than 16 PCM words. */
 mov si,ax
 mov di,dx
 sub si,cs:[bx+editor_points-module_start-4]
 sbb di,cs:[bx+editor_points-module_start-2]
 jc .Llazy_cut_done
 test di,di
 jnz .Llazy_cut_room
 cmp si,16
 jb .Llazy_cut_done
.Llazy_cut_room:
 mov si,cs:[bx+editor_points-module_start]
 mov di,cs:[bx+editor_points-module_start+2]
 sub si,ax
 sbb di,dx
 jc .Llazy_cut_done
 test di,di
 jnz .Llazy_cut_publish
 cmp si,16
 jb .Llazy_cut_done
.Llazy_cut_publish:
 mov si,cs:[bx+editor_points-module_start]
 mov di,cs:[bx+editor_points-module_start+2]
 mov cs:[bx+editor_points-module_start+4],si
 mov cs:[bx+editor_points-module_start+6],di
 mov cs:[bx+editor_points-module_start],ax
 mov cs:[bx+editor_points-module_start+2],dx
 mov al,cs:[editor_count-module_start]
 mov cs:[editor_region-module_start],al
 inc byte ptr cs:[editor_count-module_start]
 mov byte ptr cs:[editor_dirty-module_start],1
 mov byte ptr cs:[editor_redraw-module_start],1
 push 0x1f31
 pop es
 mov byte ptr es:[0x0b12],1
.Llazy_cut_done:
 pop es
 pop ds
 popa
 popf
.Llazy_consume:
 stc
 ret
.Llazy_replay:
 call lazy_stop
 mov cs:[editor_region-module_start],bl
 mov byte ptr cs:[editor_after-module_start],0
 mov byte ptr cs:[editor_redraw-module_start],1
 mov byte ptr [0x0b12],1
 mov byte ptr cs:[lazy_pending-module_start],1
 clc
 ret

/* ---- end lazy.inc ---- */

/* ---- lazy_data.inc ---- */
.balign 2
lazy_base: .long 0
lazy_mode: .byte 0
lazy_playing: .byte 0
lazy_pending: .byte 0
lazy_voice: .byte 0xff

/* ---- end lazy_data.inc ---- */

/* ======== MPC2000XL (OS 1.20) ======== */
/* xl_lazy_chop: assembly unit 100. */
.if MOD_UNIT == 100
/* These two files are .include d by regions.S (REGIONS module, CS=MOD_CS) and need its symbols
 * (editor_*, M_*, lazy_* state in data.inc, compact_runtime_*). Not an independent module. */
.intel_syntax noprefix
.code16
.arch i186
.text
/* ---- lazy.inc ---- */
/* XL LAZY: draft boundaries are playable without publishing a map.
 * New pads only capture DSP position; existing pads trigger native playback.
 * No allocation, DMA or map commit in the pad callback. */
lazy_owns:
 cmp byte ptr cs:[editor_active-module_start],1
 jne .Llazy_not_owned
 cmp byte ptr cs:[lazy_mode-module_start],1
 jne .Llazy_not_owned
 cmp si,cs:[editor_source-module_start]
 jne .Llazy_not_owned
 push ax
 mov ax,es
 cmp ax,cs:[editor_source-module_start+2]
 pop ax
 jne .Llazy_not_owned
 clc
 ret
.Llazy_not_owned:
 stc
 ret
lazy_count:
 mov al,cs:[bx+M_COUNT]
 call lazy_owns
 jc .Llazy_count_done
 mov al,cs:[editor_count-module_start]
.Llazy_count_done:
 ret
lazy_layout:
 call lazy_owns
 jc .Llazy_layout_done
 mov bx,offset editor_points-module_start-M_POINTS
 add bx,ax
.Llazy_layout_done:
 ret
lazy_finish_api:
 mov byte ptr cs:[lazy_pending-module_start],0
 retf
regions_editor_busy:
 cmp byte ptr cs:[editor_active-module_start],0
 retf
lazy_capture_hook:
 call lazy_capture
 mov al,es:[bx+1]
 mov cl,es:[bx]
 retf
lazy_capture:
 pushf
 cmp byte ptr cs:[lazy_playing-module_start],1
 jne .Llazy_capture_pending
 cmp cl,cs:[lazy_voice-module_start]
 jne .Llazy_capture_pending
 mov byte ptr cs:[lazy_playing-module_start],0
.Llazy_capture_pending:
 cmp byte ptr cs:[lazy_pending-module_start],1
 jne .Llazy_capture_done
 cmp byte ptr es:[bx+5],4
 jne .Llazy_capture_done
 mov cs:[lazy_voice-module_start],cl
 /* Follow the last descriptor until the runtime dispatcher closes this emission.
    Stereo/HPF voices have independent PCM bases but equal slice offsets. */
 pusha
 xor ax,ax
 mov al,cs:[editor_region-module_start]
 mov si,ax
 shl si,2
 mov ax,es:[bx+24]
 mov dx,es:[bx+26]
 sub ax,cs:[si+editor_points-module_start]
 sbb dx,cs:[si+editor_points-module_start+2]
 mov cs:[lazy_base-module_start],ax
 mov cs:[lazy_base-module_start+2],dx
 popa
 mov byte ptr cs:[lazy_playing-module_start],1
.Llazy_capture_done:
 popf
 ret
lazy_stop:
 cmp byte ptr cs:[lazy_mode-module_start],1
 jne .Llazy_stop_done
 call compact_runtime_quiet
 mov byte ptr cs:[lazy_playing-module_start],0
 mov byte ptr cs:[lazy_pending-module_start],0
.Llazy_stop_done:
 ret
lazy_leave:
 call lazy_stop
 mov byte ptr cs:[lazy_mode-module_start],0
 ret
lazy_clean:
 call lazy_stop
 pusha
 push es
 les si,cs:[editor_source-module_start]
 mov ax,es:[si+0x26]
 mov dx,es:[si+0x28]
 mov cs:[editor_points-module_start],ax
 mov cs:[editor_points-module_start+2],dx
 mov ax,es:[si+0x2a]
 mov dx,es:[si+0x2c]
 mov cs:[editor_points-module_start+4],ax
 mov cs:[editor_points-module_start+6],dx
 mov byte ptr cs:[editor_count-module_start],1
 mov byte ptr cs:[editor_region-module_start],0
 call editor_fill_tail
 mov byte ptr cs:[editor_dirty-module_start],1
 mov byte ptr cs:[editor_redraw-module_start],1
 mov byte ptr cs:[editor_status-module_start],0
 mov byte ptr cs:[editor_after-module_start],0
 call compact_runtime_signal
 pop es
 popa
 retf
lazy_enter:
 mov byte ptr cs:[lazy_mode-module_start],1
 jmp lazy_clean
/* BL = zero-based physical pad. CF=1 consumes the event without a note. */
lazy_pad:
 cmp bl,cs:[editor_count-module_start]
 jb .Llazy_replay
 jne .Llazy_consume
 cmp bl,16
 jae .Llazy_consume
 cmp byte ptr cs:[lazy_playing-module_start],1
 jne .Llazy_consume
 pushf
 cli
 pusha
 push ds
 push es
 push SYS_DS
 pop ds
 xor ax,ax
 mov al,cs:[lazy_voice-module_start]
 imul si,ax,20
 cmp byte ptr [si+0x960a],0xff
 je .Llazy_cut_done
 out 0x80,ax
 in ax,0x82
 shr ax,12
 mov cx,ax
 in ax,0x84
 mov bx,ax
 in ax,0x86
 and ax,15
 mov dx,ax
 mov ax,bx
.rept 4
 shl ax,1
 rcl dx,1
.endr
 or ax,cx
 sub ax,cs:[lazy_base-module_start]
 sbb dx,cs:[lazy_base-module_start+2]
 jc .Llazy_cut_done
 xor bx,bx
 mov bl,cs:[editor_count-module_start]
 shl bx,2
 /* Strict forward order; reject cuts closer than 16 PCM words. */
 mov si,ax
 mov di,dx
 sub si,cs:[bx+editor_points-module_start-4]
 sbb di,cs:[bx+editor_points-module_start-2]
 jc .Llazy_cut_done
 test di,di
 jnz .Llazy_cut_room
 cmp si,16
 jb .Llazy_cut_done
.Llazy_cut_room:
 mov si,cs:[bx+editor_points-module_start]
 mov di,cs:[bx+editor_points-module_start+2]
 sub si,ax
 sbb di,dx
 jc .Llazy_cut_done
 test di,di
 jnz .Llazy_cut_publish
 cmp si,16
 jb .Llazy_cut_done
.Llazy_cut_publish:
 mov si,cs:[bx+editor_points-module_start]
 mov di,cs:[bx+editor_points-module_start+2]
 mov cs:[bx+editor_points-module_start+4],si
 mov cs:[bx+editor_points-module_start+6],di
 mov cs:[bx+editor_points-module_start],ax
 mov cs:[bx+editor_points-module_start+2],dx
 mov al,cs:[editor_count-module_start]
 mov cs:[editor_region-module_start],al
 inc byte ptr cs:[editor_count-module_start]
 mov byte ptr cs:[editor_dirty-module_start],1
 mov byte ptr cs:[editor_redraw-module_start],1
 call compact_runtime_signal
.Llazy_cut_done:
 pop es
 pop ds
 popa
 popf
.Llazy_consume:
 stc
 ret
.Llazy_replay:
 call lazy_stop
 mov cs:[editor_region-module_start],bl
 mov byte ptr cs:[editor_after-module_start],0
 mov byte ptr cs:[editor_redraw-module_start],1
 call compact_runtime_signal
 mov byte ptr cs:[lazy_pending-module_start],1
 clc
 ret
/* ---- editor_common.inc ---- */
editor_left:
 mov byte ptr cs:[editor_field-module_start], 0
 jmp editor_cursor_done
editor_right:
 mov byte ptr cs:[editor_field-module_start], 1
 jmp editor_cursor_done
editor_up:
 cmp byte ptr cs:[editor_region-module_start], 0
 je editor_cursor_done
 dec byte ptr cs:[editor_region-module_start]
 jmp editor_cursor_done
editor_down:
 mov al, cs:[editor_region-module_start]
 inc al
 cmp al, cs:[editor_count-module_start]
 jae editor_cursor_done
 inc byte ptr cs:[editor_region-module_start]
editor_cursor_done:
 mov byte ptr cs:[editor_after-module_start], 0
 mov byte ptr cs:[editor_redraw-module_start], 1
 call compact_runtime_signal
 retf

editor_even_points:
 pusha
 push es
 les si, cs:[editor_source-module_start]
 mov ax, es:[si+0x26]
 mov dx, es:[si+0x28]
 mov bx, es:[si+0x2a]
 mov cx, es:[si+0x2c]
 push cs
 pop es
 mov di, offset editor_points-module_start
 push cs
 call regions_split
 /* Select every second/fourth boundary from the exact 16-way division. */
 mov ax, 64
 xor dx, dx
 xor cx, cx
 mov cl, cs:[editor_count-module_start]
 div cx
 mov bx, ax
 mov si, offset editor_points-module_start
 mov di, si
 inc cx
.Leven_compact:
 mov ax, cs:[si]
 mov dx, cs:[si+2]
 mov es:[di], ax
 mov es:[di+2], dx
 add si, bx
 add di, 4
 loop .Leven_compact
 pop es
 popa
 call editor_fill_tail
 ret
editor_even:
 cmp byte ptr cs:[lazy_mode-module_start],1
 je lazy_clean
 mov byte ptr cs:[editor_after-module_start], 0
 call editor_even_points
 jmp editor_changed
editor_count_action:
 cmp byte ptr cs:[lazy_mode-module_start],1
 je .Llazy_cycle_continue
 cmp byte ptr cs:[editor_count-module_start],4
 je lazy_enter
.Llazy_cycle_continue:
 call lazy_stop
 /* Keep the old draft if allocation fails: displayed and audible counts
    must not diverge after a failed automatic APPLY. */
 pusha
 push ds
 push es
 push cs
 pop ds
 push cs
 pop es
 mov si, offset editor_points-module_start
 mov di, offset editor_count_backup-module_start
 mov cx, 34
 rep movsw
 mov al, [editor_count-module_start]
 stosb
 mov al, [editor_region-module_start]
 stosb
 mov al, [editor_dirty-module_start]
 stosb
 mov al,[lazy_mode-module_start]
 stosb
 pop es
 pop ds
 popa
 cmp byte ptr cs:[lazy_mode-module_start],1
 jne .Llazy_standard_count
 mov byte ptr cs:[lazy_mode-module_start],0
 mov byte ptr cs:[editor_count-module_start],16
 jmp .Lcount_selected
.Llazy_standard_count:
 shr byte ptr cs:[editor_count-module_start], 1
 cmp byte ptr cs:[editor_count-module_start], 4
 jae .Lcount_selected
 mov byte ptr cs:[editor_count-module_start], 16
.Lcount_selected:
 mov al, cs:[editor_count-module_start]
 cmp cs:[editor_region-module_start], al
 jb .Lcount_region_ok
 dec al
 mov cs:[editor_region-module_start], al
.Lcount_region_ok:
 mov byte ptr cs:[editor_after-module_start], 0
 call editor_even_points
 mov byte ptr cs:[editor_dirty-module_start], 1
 call editor_apply
 jnc .Lcount_applied
 pusha
 push ds
 push es
 push cs
 pop ds
 push cs
 pop es
 mov si, offset editor_count_backup-module_start
 mov di, offset editor_points-module_start
 mov cx, 34
 rep movsw
 lodsb
 mov [editor_count-module_start], al
 lodsb
 mov [editor_region-module_start], al
 lodsb
 mov [editor_dirty-module_start], al
 lodsb
 mov [lazy_mode-module_start],al
 pop es
 pop ds
 popa
.Lcount_applied:
 mov byte ptr cs:[editor_redraw-module_start], 1
 call compact_runtime_signal
 retf

/* Unused boundaries mirror the last END; they never describe playable pads. */
editor_fill_tail:
 pusha
 xor bx, bx
 mov bl, cs:[editor_count-module_start]
 cmp bx,16
 jae .Ltail_done
 mov cx,16
 sub cx,bx
 shl bx, 2
 add bx, offset editor_points-module_start
 mov ax, cs:[bx]
 mov dx, cs:[bx+2]
.Ltail_next:
 add bx, 4
 mov cs:[bx], ax
 mov cs:[bx+2], dx
 loop .Ltail_next
.Ltail_done:
 popa
 ret
editor_zoom_action:
 inc byte ptr cs:[editor_zoom-module_start]
 cmp byte ptr cs:[editor_zoom-module_start], 4
 jb .Lzoom_ok
 mov byte ptr cs:[editor_zoom-module_start], 0
.Lzoom_ok:
 mov byte ptr cs:[editor_redraw-module_start], 1
 call compact_runtime_signal
 retf

/* SI points at the edited boundary. Bounds are strict and inclusive. */
editor_bounds:
 xor ax, ax
 mov al, cs:[editor_region-module_start]
 add al, cs:[editor_field-module_start]
 mov bx, ax
 shl bx, 2
 lea si, [bx+editor_points-module_start]
 xor dx, dx
 xor cx, cx
 test ax, ax
 jz .Lbound_min
 mov dx, cs:[si-4]
 mov cx, cs:[si-2]
 add dx, 1
 adc cx, 0
.Lbound_min:
 mov cs:[editor_min-module_start], dx
 mov cs:[editor_min-module_start+2], cx
 cmp al, cs:[editor_count-module_start]
 je .Lbound_outer
 mov dx, cs:[si+4]
 mov cx, cs:[si+6]
 sub dx, 1
 sbb cx, 0
 jmp .Lbound_max
.Lbound_outer:
 mov dx, cs:[editor_length-module_start]
 mov cx, cs:[editor_length-module_start+2]
.Lbound_max:
 mov cs:[editor_max-module_start], dx
 mov cs:[editor_max-module_start+2], cx
 ret
editor_increase:
 call editor_bounds
 call editor_digit_step
 mov ax, cs:[si]
 mov dx, cs:[si+2]
 add ax, bx
 adc dx, cx
 jmp editor_clamp
editor_decrease:
 call editor_bounds
 call editor_digit_step
 mov ax, cs:[si]
 mov dx, cs:[si+2]
 sub ax, bx
 sbb dx, cx
 jnc editor_clamp
 xor ax, ax
 xor dx, dx
editor_clamp:
 cmp dx, cs:[editor_max-module_start+2]
 ja .Lclamp_max
 jb .Lclamp_min_check
 cmp ax, cs:[editor_max-module_start]
 jbe .Lclamp_min_check
.Lclamp_max:
 mov ax, cs:[editor_max-module_start]
 mov dx, cs:[editor_max-module_start+2]
.Lclamp_min_check:
 cmp dx, cs:[editor_min-module_start+2]
 jb .Lclamp_min
 ja .Lclamp_store
 cmp ax, cs:[editor_min-module_start]
 jae .Lclamp_store
.Lclamp_min:
 mov ax, cs:[editor_min-module_start]
 mov dx, cs:[editor_min-module_start+2]
.Lclamp_store:
 mov cs:[si], ax
 mov cs:[si+2], dx
editor_changed:
 call editor_fill_tail
 mov byte ptr cs:[editor_dirty-module_start], 1
 mov byte ptr cs:[editor_redraw-module_start], 1
 call compact_runtime_signal
 mov byte ptr cs:[editor_status-module_start], 0
 retf

/* XL native TRIM contract: SHIFT + cursor selects a decimal digit.
   Each key event moves once; no Classic outer-ring detent protocol. */
editor_digit_right:
 cmp byte ptr cs:[editor_digit-module_start], 0
 je .Ldigit_done
 dec byte ptr cs:[editor_digit-module_start]
 jmp .Ldigit_redraw
editor_digit_left:
 cmp byte ptr cs:[editor_digit-module_start], 6
 jae .Ldigit_done
 inc byte ptr cs:[editor_digit-module_start]
.Ldigit_redraw:
 mov byte ptr cs:[editor_redraw-module_start], 1
 call compact_runtime_signal
.Ldigit_done:
 retf
editor_digit_step:
 xor bx, bx
 mov bl, cs:[editor_digit-module_start]
 shl bx, 2
 mov cx, cs:[bx+editor_powers-module_start+2]
 mov bx, cs:[bx+editor_powers-module_start]
 ret
editor_after_down:
 mov byte ptr cs:[editor_after-module_start], 1
 retf
editor_after_up:
 mov byte ptr cs:[editor_after-module_start], 0
 retf
editor_fader:
 cmp byte ptr cs:[editor_after-module_start], 1
 je .Lfader_edit
 retf
.Lfader_edit:
 cmp ax, 127
 jbe .Lfader_value_ok
 retf
.Lfader_value_ok:
 mov cs:[editor_fader_value-module_start], ax
 call editor_bounds
 mov ax, cs:[editor_max-module_start]
 mov dx, cs:[editor_max-module_start+2]
 sub ax, cs:[editor_min-module_start]
 sbb dx, cs:[editor_min-module_start+2]
 /* L <= 24 bits; multiply by a seven-bit fader without 32-bit overflow. */
 mov bx, cs:[editor_fader_value-module_start]
 mov cx, dx
 mul bx
 push ax
 push dx
 mov ax, cx
 mul bx
 mov cx, ax
 pop dx
 add dx, cx
 pop ax
 mov cx, 127
 call divide_u32_u16
 add ax, cs:[editor_min-module_start]
 adc dx, cs:[editor_min-module_start+2]
 jmp editor_clamp

/* DX:AX / CX -> DX:AX quotient, BX remainder. SI preserved. */
divide_u32_u16:
 push si
 mov si, ax
 mov ax, dx
 xor dx, dx
 div cx
 mov bx, ax
 mov ax, si
 div cx
 mov si, dx
 mov dx, bx
 mov bx, si
 pop si
 ret


.endif /* xl_lazy_chop */
