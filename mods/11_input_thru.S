/* Input Thru + PLAY / STOP on RECORD - assembly source sections (Classic and XL).
 * Source only: no firmware, no original bytes, no build recipe. Sections of one feature are
 * not independent firmware patches; native hooks, placement and relocation must be supplied
 * separately for the exact target image. Each source file is preceded by a marker comment
 * with its file name; .include directives are replaced in place by the included file.
 * Where a table of original bytes was needed to verify a target image it is omitted here.
 */
/* ======== MPC2000 Classic (OS 1.72) ======== */
/* ---- thru.S ---- */
/* Classic FORMAT R4 + RECORD transport. File-resident cave; no arena expansion.
 * ADC DMA2 owns a private 256-word ring. DMA3 is yielded to PCM work.
 * MONITOR uses 29/31, leaving native TRIM 21/23 independent.
 */
.intel_syntax noprefix
.code16
.arch i186
.text
/* .include "layout.inc" inlined from layout.inc */
/* ---- layout.inc ---- */
.equ MODULE_CS,23177
.equ LAZY_CS,25182
.equ LAZY_INSTALL,0
.equ HOOK_COUNT,19
.equ RING_PHYS_LO,44544

/* ---- end layout.inc ---- */
.global module_start,module_end,code_end,install,mode_entry,leave_record
.global open_window,dma_read,dma_write,idle,dma3_buffer
.global enabled,draft,owned,running,ring,hook_table
.macro fc seg,ip
 .byte 0x9a
 .word \ip,\seg
.endm
.macro fj seg,ip
 .byte 0xea
 .word \ip,\seg
.endm
.macro nc ip
 mov ax,\ip
 call native_near
.endm
module_start:
install:
 pushf
 cli
 pusha
 push ds
 push es
 push cs
 pop ds
 cld
 mov bx,offset hook_table-module_start
 mov bp,HOOK_COUNT
verify:
 mov es,[bx]
 mov di,[bx+2]
 xor cx,cx
 mov cl,[bx+4]
 mov si,[bx+5]
 repe cmpsb
 jne bad
 add bx,9
 dec bp
 jnz verify
 mov bx,offset hook_table-module_start
 mov bp,HOOK_COUNT
apply:
 mov es,[bx]
 mov di,[bx+2]
 xor cx,cx
 mov cl,[bx+4]
 mov si,[bx+7]
 rep movsb
 add bx,9
 dec bp
 jnz apply
 pop es
 pop ds
 popa
 popf
 fj LAZY_CS,LAZY_INSTALL
bad:
 cli
 hlt
 jmp bad
/* Near SYS functions return via the existing RETF at 3000:73AE. */
native_near:
 push cs
 push offset near_return-module_start
 push 0x73ae
 push 0x3000
 push ax
 retf
near_return:
 ret

/* Installed by the finalizer at SYS 1F55 (periodic BL=1 dispatch).
 * DS=491A, AX is the native timer value. RECORD substitutes SYS callbacks
 * 1E0C (no-op), 7300 (threshold), 7326 (capture end) for AUX 21EA.
 * Run the missing voice timers before those callbacks. KEEP already uses
 * AUX 21EA, so the segment check prevents servicing it twice.
 * Keep the original callback argument and return-register semantics.
 */
record_tick:
 push ax
 cmp byte ptr cs:[record_active-module_start],0
 je record_tick_callback
 cmp word ptr [0x4efa],0x3000
 jne record_tick_callback
 push ax
 fc 0x3b7c,0x21ea
 pop ax
record_tick_callback:
 .byte 0xff,0x1e,0xf8,0x4e /* CALL FAR [DS:4EF8], original dispatch */
 add sp,2
 retf

mode_entry:
 push ds
 push 0x491a
 pop ds
 cmp byte ptr cs:[owned-module_start],0
 je mode_native
 /* PCM may leave DMA3 unmasked at TC; do not phase-sync a frozen ring. */
 call quiesce_dma3
 nc 0x6ef2
 mov word ptr cs:[owned-module_start],0 /* owned + running are adjacent */
 mov al,0xfb
 call release_voices
mode_native:
 /* Retire old note ownership before reserving the ADC/monitor channels.
  * Native entry repeats this stop, now respecting these reservations. */
 fc 0x3b7c,0x27cc
 call reserve_voices
 mov byte ptr cs:[record_active-module_start],1
 pop ds
 fj 0x3000,0x6a62

/* AL keep mask / AH set mask: touch only our ownership bit (0x04).
 * Native RECORD monitor setup also writes DSP 1..8 when IB-M208P is present
 * (3000:6DA8..6E8B). Those voices must stay out of the note allocator too,
 * including while persistent THRU reuses native 6D50 outside RECORD.
 * Reserve the complete stereo/mono superset for the whole ownership period.
 * High bitmap A001 = 16,29,31; low bitmap 0001/01FF = 0 / 0..8.
 * Bounded 32-entry update; preserve registers and the caller's interrupt flag.
 */
release_voices:
 xor ah,ah
 jmp update_voices
reserve_voices:
 mov ax,0x04ff
update_voices:
 pushf
 cli
 push bx
 push cx
 push dx
 mov bx,0x9a6e
 mov dx,0xa001
 mov cx,32
voice_mask_loop:
 dec bx
 shl dx,1
 jnc voice_mask_next
 and [bx],al
 or [bx],ah
voice_mask_next:
 cmp cl,17
 jne voice_mask_continue
 mov dx,1
 cmp byte ptr [0x03c7],0
 je voice_mask_continue
 mov dx,0x01ff
voice_mask_continue:
 loop voice_mask_loop
 pop dx
 pop cx
 pop bx
 popf
 ret

leave_record:
 mov byte ptr cs:[record_active-module_start],0
 push ds
 push 0x491a
 pop ds
 cmp byte ptr cs:[enabled-module_start],1
 jne leave_native
 cmp byte ptr [0x9d7d],0
 je leave_native
 cmp byte ptr [0x9d40],0
 je leave_native
 cmp byte ptr [0x9d2e],0
 jne leave_native
 /* Digital clock loss outside RECORD has no native callback: fail closed. */
 cmp byte ptr [0x9d7b],0
 jne leave_native
 pusha
 push es
 nc 0x6ece
 nc 0x6fec
 /* Move DMA2 off the shared scratch BEFORE returning to any other screen. */
 push 4
 fc 0x3b7c,0x1d48
 mov al,2
 call ring_dma
 mov ax,0x55
 mov dx,0xc03a
 out dx,al
 push 4
 fc 0x3b7c,0x1d6e
 call reserve_voices
 mov word ptr cs:[owned-module_start],1 /* owned=1, running=0 */
 call timestamp
 push 1
 fc 0x3b7c,0x0152
 push 0x3b7c
 push 0x21ea
 fc 0x3000,0x1f6f
 add sp,4
 mov byte ptr [0x0610],1
 pop es
 popa
 pop ds
 retf
leave_native:
 /* Do not return ADC channels to notes until native DMA shutdown finishes. */
 fc 0x3000,0x7524
 mov al,0xfb
 call release_voices
 pop ds
 retf

/* Native MONITOR uses 1..8 only with the optional output card. */
stop_card_monitors:
 cmp byte ptr [0x03c7],0
 jne stop_card_native
 fj 0x3000,0x6eef
stop_card_native:
 mov si,1
 mov ax,si
 fj 0x3000,0x6ee4

/* The sequencer IRQ also selects DSP voices. Keep each ADC position
 * read indivisible, restoring the caller's IF; never mask around a wait. */
capture_start_position:
 fc 0x3b7c,0x1814
 pushf
 cli
 xor ax,ax
 out 0x80,ax
 in ax,0x82
 shr ax,12
 mov cx,ax
 in ax,0x84
 shl ax,4
 or cx,ax
 mov [0x9d3a],cx
 popf
 fj 0x3000,0x6d17
capture_end_position:
 pushf
 cli
 nc 0x7076
 popf
 or ax,ax
 fj 0x3000,0x732b

/* DMA count is in words (native 03FF for the 2048-byte host ring). */
ring_dma:
 mov dx,0xc031
 out dx,al
 push cs
 push offset ring-module_start
 fc 0x3000,0x29be
 mov ax,255
 mov dx,0xc032
 out dx,ax
 ret

dma3_buffer:
 cmp byte ptr cs:[owned-module_start],1
 jne dma3_native
 mov al,3
 call ring_dma
 fj 0x3000,0x6b30
dma3_native:
 push ds
 push 0x9f24
 fc 0x3000,0x29be
 mov ax,0x3ff
 mov dx,0xc032
 out dx,ax
 fj 0x3000,0x6b30

/* Preserve flags, registers and caller DS for both native PCM entry points. */
dma_read:
 call suspend
 mov bx,0x456f
 fj 0x3000,0x04ce
dma_write:
 call suspend
 mov bx,0x494f
 fj 0x3000,0x04ce
suspend:
 pushf
 pusha
 push ds
 push es
 push 0x491a
 pop ds
 cmp byte ptr cs:[owned-module_start],1
 jne suspended
 cmp byte ptr cs:[running-module_start],0
 je stamp
 /* Stop every monitor owner, including IB-M208P 1..8, before PCM reuses
  * the DSP input buffer. Our existing 6EDF hook skips the card if absent. */
 nc 0x6ece
 call quiesce_dma3
 mov byte ptr cs:[running-module_start],0
stamp:
 call timestamp
suspended:
 pop es
 pop ds
 popa
 popf
 ret
/* Discard the monitor stream before native PCM owns DMA3. Unlike RECORD
 * finalization, no phase/address snapshot or terminal count is needed.
 * 6FEC masks the channel before its TC wait and can wait forever when a
 * freshly restarted ring has not wrapped. Keep only native command ACK. */
quiesce_dma3:
 push 8
 fc 0x3b7c,0x1d48
 xor ax,ax
 out 0x88,ax
quiesce_ack:
 in al,0x88
 test al,0x80
 jnz quiesce_ack
 ret

timestamp:
 push es
 push 0x1f31
 pop es
 mov ax,es:[0x1070]
 mov cs:[last_pcm-module_start],ax
 pop es
 ret

idle:
 pushf
 pusha
 push ds
 push es
 /* RECORD and its windows reset the event table. The armed/capture/KEEP
  * tables inherit it. Bind transport without enabling sequencer REC/OD. */
 cmp byte ptr cs:[record_active-module_start],1
 jne transport_bound
 push cs
 pop ds
 push 0x1f31
 pop es
 mov ax,0x0ec0
 mov es:[0x0e08],ax /* sequencer REC stays disabled */
 mov es:[0x0e0c],ax /* sequencer OVERDUB stays disabled */
 cmp es:[0x0e10],ax
 jne transport_bound
 mov si,offset transport_keys-module_start
 cmp byte ptr es:[0x1d86],0
 je bind_transport
 add si,12
bind_transport:
 mov di,0x0e10
 mov cx,6
 cld
 rep movsw
transport_bound:
 cmp byte ptr cs:[owned-module_start],1
 jne idle_done
 cmp byte ptr cs:[running-module_start],0
 jne idle_done
 /* Only restart after an idle interval without PCM entry. Native page idle
  * runs afterwards and will suspend again before doing any new PCM work. */
 push 0x1f31
 pop ds
 mov ax,[0x1070]
 sub ax,cs:[last_pcm-module_start]
 cmp ax,100
 jb idle_done
 push 0x491a
 pop ds
 /* Start DMA3 at ring base only while DMA2 is 128..255 bytes ahead.
  * A bounded poll per idle avoids hanging on absent ADC/digital clocks. */
 mov al,2
 mov dx,0xc031
 out dx,al
 mov dx,0xc034
 in ax,dx
 sub ax,RING_PHYS_LO
 cmp ax,128
 jb idle_done
 cmp ax,256
 jae idle_done
 nc 0x6ab2
 /* Disable expansion-output monitor replication just for this setup. */
 xor ax,ax
 xchg al,[0x03c7]
 push ax
 nc 0x6d50
 pop ax
 mov [0x03c7],al
 mov byte ptr cs:[running-module_start],1
idle_done:
 pop es
 pop ds
 popa
 popf
 mov bx,0x0e48
 /* Native 0627 is NEAR: use its RETF seam, not a direct far call. */
 push cs
 push offset idle_return-module_start
 push 0x046b
 push 0
 push 0x0627
 retf
idle_return:
 retf

open_window:
 push ds
 push 0x491a
 pop ds
 cmp byte ptr [0x2dda],2
 jne window_native
 mov al,cs:[enabled-module_start]
 mov cs:[draft-module_start],al
 push cs
 push offset window_events-module_start
 fc 0x3000,0x1ede
 /* Native byte editor binds +/- and wheel to draft only. */
 push cs
 push offset draft-module_start
 push 1
 push 145
 push 26
 push 4
 push cs
 push offset draw_value-module_start
 fc 0x3b7c,0x3878
 pop ds
 retf
window_native:
 pop ds
 fj 0x3b7c,0x7db2
commit:
 mov al,cs:[draft-module_start]
 mov cs:[enabled-module_start],al
cancel:
 mov byte ptr cs:[resume_record-module_start],1
 fj 0x3000,0x776e

/* Window close redraws/rebinds RECORD but keeps its active ADC/DMA. */
record_setup:
 cmp byte ptr cs:[resume_record-module_start],1
 jne record_setup_native
 mov byte ptr cs:[resume_record-module_start],0
 fj 0x3000,0x67a4
record_setup_native:
 push di
 nc 0x6ef2
 xor ax,ax
 fj 0x3000,0x678c
draw:
 push ds
 push 0x491a
 pop ds
 push cs
 push offset window_drawing-module_start
 fc 0x3000,0x1e0e
 push cs
 call draw_value
 fc 0x3b7c,0x2df0 /* Native active-value inverse highlight. */
 pop ds
 retf
draw_value:
 push ds
 push 0x491a
 pop ds
 xor ax,ax
 mov al,cs:[draft-module_start]
 shl ax,2
 add ax,0x2d92
 push 145
 push 26
 push ds
 push ax
 fc 0x3b7c,0x016a
 pop ds
 retf
code_end:
enabled: .byte 0
draft: .byte 0
owned: .byte 0
running: .byte 0
.if running-owned != 1
 .error "owned/running must stay adjacent for word state updates"
.endif
last_pcm: .word 0
resume_record: .byte 0
record_active: .byte 0
transport_keys:
 .word 0x3102,0,0x315c,0,0x317d,0
 .word 0x3248,0,0x3233,0,0x0ec0,0
window_events:
 .byte 1
 .word 0,0
 .byte 0x03
 .word cancel-module_start,MODULE_CS
 .byte 0x06
 .word commit-module_start,MODULE_CS
 .byte 0x15
 .word cancel-module_start,MODULE_CS
 .byte 0x32
 .word draw-module_start,MODULE_CS
 .byte 0x34
 .word leave_record-module_start,MODULE_CS
 .byte 0
 .word 0,0
window_drawing:
 .byte 0x22,12,2,224,58
 .asciz "INPUT THRU"
 .byte 2,7,43,26
 .asciz "Input thru:"
 .byte 7,67,39
 .asciz "Analog input only"
 .byte 0x1a,2,1
 .asciz "BACK"
 .byte 0x1a,5,1
 .asciz "DO IT"
 .byte 0
/* .include "hooks.inc" inlined from hooks.inc */
/* ---- hooks.inc ---- */
hook_table:
.word 12288,27900
.byte 5
.word before_0-module_start,after_0-module_start
.word 12288,29478
.byte 5
.word before_1-module_start,after_1-module_start
.word 12288,28383
.byte 5
.word before_2-module_start,after_2-module_start
.word 12288,26502
.byte 6
.word before_3-module_start,after_3-module_start
.word 18714,1482
.byte 4
.word before_4-module_start,after_4-module_start
.word 18714,11863
.byte 4
.word before_5-module_start,after_5-module_start
.word 18714,11898
.byte 4
.word before_6-module_start,after_6-module_start
.word 18714,12357
.byte 4
.word before_7-module_start,after_7-module_start
.word 12288,1218
.byte 6
.word before_8-module_start,after_8-module_start
.word 12288,1224
.byte 6
.word before_9-module_start,after_9-module_start
.word 0,1095
.byte 6
.word before_10-module_start,after_10-module_start
.word 12288,27424
.byte 16
.word before_11-module_start,after_11-module_start
.word 12288,28051
.byte 1
.word before_12-module_start,after_12-module_start
.word 12288,28145
.byte 1
.word before_13-module_start,after_13-module_start
.word 12288,28229
.byte 1
.word before_14-module_start,after_14-module_start
.word 12288,28322
.byte 1
.word before_15-module_start,after_15-module_start
.word 12288,28343
.byte 1
.word before_16-module_start,after_16-module_start
.word 12288,28368
.byte 1
.word before_17-module_start,after_17-module_start
.word 12288,28376
.byte 1
.word before_18-module_start,after_18-module_start
before_0:
.byte 154,20,24,124,59
after_0:
.byte 0xea
.word capture_start_position-module_start,MODULE_CS
before_1:
.byte 232,77,253,11,192
after_1:
.byte 0xea
.word capture_end_position-module_start,MODULE_CS
before_2:
.byte 190,1,0,139,198
after_2:
.byte 0xea
.word stop_card_monitors-module_start,MODULE_CS
before_3:
.byte 87,232,104,7,51,192
after_3:
.byte 0xea
.word record_setup-module_start,MODULE_CS
.fill 1,1,0x90
before_4:
.byte 98,106,0,48
after_4:
.word mode_entry-module_start,MODULE_CS
before_5:
.byte 178,125,124,59
after_5:
.word open_window-module_start,MODULE_CS
before_6:
.byte 36,117,0,48
after_6:
.word leave_record-module_start,MODULE_CS
.set before_7,before_6
.set after_7,after_6
before_8:
.byte 183,69,179,111,235,6
after_8:
.byte 0xea
.word dma_read-module_start,MODULE_CS
.fill 1,1,0x90
before_9:
.byte 183,73,179,79,235,0
after_9:
.byte 0xea
.word dma_write-module_start,MODULE_CS
.fill 1,1,0x90
before_10:
.byte 187,72,14,232,218,1
after_10:
.byte 0x9a
.word idle-module_start,MODULE_CS
.fill 1,1,0x90
before_11:
/* original bytes omitted: the installer verifies the user's own file; they are not reproduced here */
    .space 16, 0
after_11:
.byte 0xea
.word dma3_buffer-module_start,MODULE_CS
.fill 11,1,0x90
before_12:
.byte 21
after_12:
.byte 29
before_13:
.byte 23
after_13:
.byte 31
.set before_14,before_12
.set after_14,after_12
.set before_15,before_12
.set after_15,after_12
.set before_16,before_13
.set after_16,after_13
.set before_17,before_12
.set after_17,after_12
.set before_18,before_13
.set after_18,after_13

/* ---- end hooks.inc ---- */
.balign 16,0
ring:
 .space 512,0
module_end:

/* ---- end thru.S ---- */

/* ---- finalize.S ---- */
.code16
.intel_syntax noprefix
.section .text
.global dsp_atomic, pcm_write_gate, module_end
.macro fj cs, ip
 .byte 0xea
 .word \ip, \cs
.endm
.org 4, 0
# Native writer already saved BP and DI. Flags go below DI, without moving BP.
dsp_atomic:
 pushf
 cli
 mov di, word ptr [bp+6]
 mov bx, word ptr [bp+8]
 fj 0x3b7c, 0x165c
# Called only at the three write sites inside native PCM copy routines.
# BP still belongs to the copy routine; [BP+2/+4] is its FAR caller.
# Exact capture caller allowlist, independent of current screen / THRU state.
pcm_write_gate:
 pushf
 cmp word ptr [bp+4], 0x3000
 jne ordinary_write
 cmp word ptr [bp+2], 0x7151
 je capture_write
 cmp word ptr [bp+2], 0x719d
 je capture_write
 cmp word ptr [bp+2], 0x71b8
 je capture_write
 cmp word ptr [bp+2], 0x71e0
 je capture_write
 cmp word ptr [bp+2], 0x71fb
 je capture_write
 cmp word ptr [bp+2], 0x7266
 je capture_write
ordinary_write:
 popf
 fj 0x3b7c, 0x0fdc
capture_write:
 popf
 # Existing HPF native prologue AFTER its POPF; do not consume caller stack.
 fj 0x625e, 0x269f
.balign 2, 0
module_end:

/* ---- end finalize.S ---- */

/* ---- thru_fix.S ---- */
/* MPC2000 Classic — INPUT THRU: stop the running monitor without native DMA2 TC wait.
 *
 * Hardware report (diag_hang03): HANG.Wait at 6FC9:0013 — native 3000:6FB2 waited
 * forever for DMA2 terminal count while THRU was running outside RECORD
 * (owned=1, running=1, record_active=0, RECORD phase 0).  THRU mode_entry reached
 * 6FB2 through `nc 0x6ef2`.  DMA2 then runs on the private 256-word THRU ring;
 * the RECORD setup that follows (6786 -> 6F0C) reprograms DMA2 from scratch
 * (mask, 9F24 base, 03FF count, mode 55, ADC start, unmask), so a ring-phase
 * stop is not needed.  thru_stop does what 6EF2 does without any unbounded wait:
 *   6ECE (monitor voices off) ; 3B7C:061A(32h) ; if [9D40]:
 *   mask DMA2 (3B7C:1D48(4)) ; [9D40]=0 ; codec C0 = (shadow & FFE3) | 20h  (= 6FD1..6FEA)
 * DMA3 is already quiesced by THRU (masked, port 88 = 0) before this point.
 * Block (classic_modular06): 59DD:0000 (linear 0x59DD0, free part of the old hole 0x59D88-0x5A000
 * after GRID block C 0x59D88-0x59DCB).  The code is position independent (CS-relative); only the
 * three THRU site patches carry the block segment (package rules, see build_package.py).
 * Was 60FE:0000 (linear 0x60FE0) in classic_thru_fix03; that area is GRID state (A2) now.
 *
 * fix02 (user report: click at the start of a sample after TRIM DISCARD with THRU ON,
 * none with THRU OFF): THRU quiesce_dma3 (5A89:023F) masked DMA3 at an arbitrary word of
 * the input stream.  It now stops DMA3 like native 3B7C:1814 / 3000:6FEC: wait for the
 * 2-word phase boundary (C034 bit 1 set -> clear), mask channel 3 under CLI, autoinit off,
 * port 88h = 0, DSP ack.  Every wait is bounded; a missing phase still stops the stream.
 */
.intel_syntax noprefix
.code16
.arch i186
.text
.global module_start, module_end, thru_stop, leave_fix, quiesce_entry

.equ THRU_SEG, 0x5a89
.equ THRU_OWNED, 0x03b2           /* owned, running adjacent (word) */
.equ HANG_SEG, 0x60d9
.equ HANG_IP, 0x01d2              /* diag_hang `hang`: AX = id, never returns.  classic_thru_fix03
                                     used 0x01D0 = last 2 bytes of the preceding JMP FAR (decodes as
                                     ADD [BX+SI],DH before reaching `hang`); build_package.py checks
                                     this value against the assembled HANG symbol. */
.equ LIMIT_HI, 0x0040

.macro fj seg, ip
 .byte 0xea
 .word \ip, \seg
.endm
.macro fc seg, ip
 .byte 0x9a
 .word \ip, \seg
.endm

module_start:

/* FAR, DS = 491A.  Replaces `nc 0x6ef2` in THRU mode_entry (5A89:008A). */
thru_stop:
 push es
 /* Near 3000:6ECE through the existing RETF seam at 3000:73AE. */
 push cs
 push offset 1f-module_start
 push 0x73ae
 push 0x3000
 push 0x6ece
 retf
1:
 mov ax, 0x32
 fc 0x3b7c, 0x061a
 cmp byte ptr [0x9d40], 0
 je 2f
 push 4
 fc 0x3b7c, 0x1d48
 mov byte ptr [0x9d40], 0
 fc 0x3b7c, 0x00d4
 and ax, 0xffe3
 or al, 0x20
 fc 0x3b7c, 0x00ce
2:
 pop es
 retf

/* FAR, DS = 491A.  Replaces `call 3000:7524` in THRU leave_native (5A89:0169).
 * With THRU running, tear it down like mode_entry first; native 7524 then finds
 * [9D40]=0 and skips its DMA waits.  Tail-jumps to 7524 (its RETF returns to THRU). */
leave_fix:
 push es
 push THRU_SEG
 pop es
 cmp byte ptr es:[THRU_OWNED], 0
 pop es
 je 3f
 call quiesce_sync                /* THRU quiesce, phase-synced */
 push cs                          /* FAR frame for thru_stop (RETF) */
 call thru_stop
 push es
 push THRU_SEG
 pop es
 mov word ptr es:[THRU_OWNED], 0
 pop es
3:
 fj 0x3000, 0x7524

/* JMP target replacing THRU quiesce_dma3 body (5A89:023F, reached by a NEAR call);
 * continues at its RET (5A89:0250). */
quiesce_entry:
 call quiesce_sync
 fj THRU_SEG, 0x0250

/* Stop the THRU input stream on DMA3 (private ring, base 16-byte aligned) at a
 * 2-word phase boundary, as native 1814 does for RECORD, then DSP stream off. */
quiesce_sync:
 push bx
 push cx
 mov dx, 0xc031
 mov al, 3
 out dx, al
 pushf
 cli
 /* Already masked (THRU suspended): no phase to wait for (as native 6FEC). */
 mov dx, 0xc03f
 in al, dx
 test al, 8
 jnz 8f
 mov dx, 0xc034
 xor cx, cx
6:
 in ax, dx
 test al, 2
 jnz 7f
 loop 6b
 jmp 8f
7:
 xor cx, cx
9:
 in ax, dx
 test al, 2
 jz 8f
 loop 9b
8:
 mov dx, 0xc03f
 in al, dx
 or al, 8
 out dx, al
 popf
 mov dx, 0xc03a
 in al, dx
 and al, 0xe3
 out dx, al
 xor ax, ax
 out 0x88, ax
 call ack
 pop cx
 pop bx
 ret

/* Bounded DSP command ack (port 88h bit 7), HANG id 024A. */
ack:
 push bx
 push bp
 xor bx, bx
 xor bp, bp
4:
 in al, 0x88
 test al, 0x80
 jz 5f
 add bx, 1
 adc bp, 0
 cmp bp, LIMIT_HI
 jb 4b
 mov ax, 0x024a
 fj HANG_SEG, HANG_IP
5:
 pop bp
 pop bx
 ret

.balign 2, 0
module_end:

/* ---- end thru_fix.S ---- */

/* ======== MPC2000XL (OS 1.20) ======== */
/* xl_input_thru: assembly unit 102. */
.if MOD_UNIT == 102
/* ---- thru.S ---- */
/* XL persistent analog monitoring. Static hooks; private word-DMA ring.
 * DS is native SYS at hardware boundaries. Ring is never a PCM scratch alias.
 * Layout and UI imports are generated at build time.
 */
.intel_syntax noprefix
.code16
.arch i186
.text
/* ---- thru_layout.inc ---- */
.equ MODULE_CS,30292
.equ RING_PHYS_HI,7
.equ RING_PHYS_LO,32768
.global module_start,module_end,code_end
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
module_start:
/* BL=1 dispatch, DS=582B, AX=timestamp. Native 6474 is zero only
 * between RECORD entry and cleanup. KEEP/default 3928 already services
 * the 128 voice timers. Preserve the original callback's argument/AX.
 */
record_tick:
 push ax
 cmp byte ptr [0x6474],0
 jne record_tick_callback
 cmp word ptr [0x8170],0x3928
 je record_tick_callback
 push ax
 sys 0x3928
 pop ax
record_tick_callback:
 .byte 0xff,0x1e,0x70,0x81 /* CALL FAR [DS:8170] */
 add sp,2
 retf
mode_entry:
 push ds
 push 0x582b
 pop ds
 cmp byte ptr cs:[owned-module_start],0
 je .Lentry
 call quiet
 sys 0xb018
 mov word ptr cs:[owned-module_start],0
 mov al,0xfb
 call release
.Lentry:
 sys 0x39ee
 call reserve
 fj 0x3e19,0xa5fd
release:
 and [0xd7fe],al
 and [0xd80e],al
 and [0xd81b],al
 and [0xd81d],al
 ret
reserve:
 mov al,4
 or [0xd7fe],al
 or [0xd80e],al
 or [0xd81b],al
 or [0xd81d],al
 ret
leave_record:
 push ds
 push 0x582b
 pop ds
 cmp byte ptr cs:[enabled-module_start],1
 jne .Lnative_leave
 cmp byte ptr [0xd7ce],0
 je .Lnative_leave
 cmp byte ptr [0xd7cc],0
 jne .Lnative_leave
 mov ax,[0x8b46]
 or ax,ax
 je .Lready_leave
 cmp ax,3
 jne .Lnative_leave
 /* Native capture completion stopped ADC before transferring the sample. */
 sys 0xaf16
.Lready_leave:
 cmp word ptr [0x8b58],0
 je .Lnative_leave
 pusha
 push es
 sys 0xb242
 call quiet
 /* Mask ADC before replacing the native host address and word count. */
 mov dx,0xc03f
 in al,dx
 or al,4
 out dx,al
 mov al,2
 call ring_dma
 mov dx,0xc03a
 mov al,0x55
 out dx,al
 mov dx,0xc03f
 in al,dx
 and al,0xfb
 out dx,al
 call reserve
 mov word ptr cs:[owned-module_start],1
 call stamp
 pop es
 popa
 /* Native tail frees the unused recording allocation and restores callback. */
 fj 0x3e19,0xa96d
.Lnative_leave:
 push cs
 call native_cleanup
 mov al,0xfb
 call release
 pop ds
 retf
native_cleanup:
 push ds
 fj 0x3e19,0xa954
/* Mask DMA3 without RECORD's terminal-count/phase finalization. */
quiet:
 mov dx,0xc03f
 in al,dx
 or al,8
 out dx,al
 xor ax,ax
 out 0x88,ax
 xor cx,cx
.Lack:
 in al,0x88
 test al,0x80
 loopnz .Lack
 ret
ring_dma:
 mov dx,0xc031
 out dx,al
 push RING_PHYS_HI
 push RING_PHYS_LO
 sys 0x035e
 add sp,4
 mov ax,255
dma_count:
 mov dx,0xc032
 out dx,ax
 ret
dma3_buffer:
 cmp byte ptr cs:[owned-module_start],1
 jne .Lnative_ring
 /* Native entry selected channel 3 and still has AL=3. */
 call ring_dma
 jmp .Ldma_continue
.Lnative_ring:
 push 7
 push 0xf000
 sys 0x035e
 add sp,4
 mov ax,0x3ff
 call dma_count
.Ldma_continue:
 fj 0x3e19,0xb145
/* Lowest common PCM entrances, including native callers and HPF wrappers. */
dma_read:
 mov bx,0x456f
 jmp .Ldma_pcm
dma_write:
 mov bx,0x494f
.Ldma_pcm:
 call suspend
 fj 0x35b0,0x0572
suspend_api:
 call suspend
 retf
suspend:
 pushf
 pusha
 push ds
 push es
 push 0x582b
 pop ds
 cmp byte ptr cs:[owned-module_start],1
 jne .Lsuspend_done
 cmp byte ptr cs:[running-module_start],0
 je .Lstamp
 sys 0xb242
 call quiet
 mov byte ptr cs:[running-module_start],0
.Lstamp:
 call stamp
.Lsuspend_done:
 pop es
 pop ds
 popa
 popf
 ret
stamp:
 sys 0x0738
 mov cs:[last_pcm-module_start],ax
 ret
idle:
 pushf
 pusha
 push ds
 push es
 call transport
 /* Adjacent bytes: owned=1, running=0. */
 cmp word ptr cs:[owned-module_start],1
 jne .Lidle_done
 sys 0x0738
 sub ax,cs:[last_pcm-module_start]
 cmp ax,100
 jb .Lidle_done
 /* Single bounded phase check; absent ADC cannot stall the foreground. */
 mov dx,0xc031
 mov al,2
 out dx,al
 mov dx,0xc034
 in ax,dx
 sub ax,RING_PHYS_LO
 cmp ax,128
 jb .Lidle_done
 cmp ax,256
 jae .Lidle_done
 push 0x582b
 pop ds
 sys 0xb0d6
 push 0
 sys 0xb178
 add sp,2
 inc byte ptr cs:[running-module_start] /* guarded zero above */
.Lidle_done:
 pop es
 pop ds
 popa
 popf
 /* The builder binds an ABI-checked continuation here. */
/* ---- idle_continuation.inc ---- */
 mov bx,0x310c
 /* Invoke native NEAR dispatch through the established RETF seam. */
 push cs
 push offset idle_return-module_start
 push 0x42cd
 push 0
 push 0x3f76
 retf
idle_return:
 retf
capture_position:
 pushf
 cli
 sys 0x0634
 popf
 retf
/* Bind transport only while the native RECORD cleanup owns the view.
 * KEEP has its own sample-release owner. No sequence
 * REC/OVERDUB binding is exposed while recording an input sample.
 */
transport:
 push 0x0fe7
 pop ds
 cmp word ptr [0x312c],0x3e19
 jne .Ltransport_custom
 mov ax,[0x312a]
 cmp ax,0xbbb4
 je .Ltransport_bind
 cmp ax,0xa94e
 je .Ltransport_bind
.Ltransport_custom:
 cmp word ptr [0x312c],MODULE_CS
 jne .Ltransport_done
 cmp word ptr [0x312a],leave_record-module_start
 jne .Ltransport_done
.Ltransport_bind:
 push 0x2275
 pop ds
 int 0x9f
 .word 0,0,0,0,0x98ce,0x267b,0x9860,0x267b,0x9711,0x267b
 int 0x88
 push 0x0fe7
 pop ds
 or al,al
 jnz .Ltransport_playing
 mov word ptr [0x3190],0x9622
 ret
.Ltransport_playing:
 xor ax,ax
 mov [0x3196],ax
 mov [0x3198],ax
 mov [0x319c],ax
 mov [0x319e],ax
.Ltransport_done:
 ret
/* ---- thru_ui.inc ---- */
/* Register-only UI drawing and native event-resource ABI (SYS DS). */
open_window:
 push ds
 push 0x582b
 pop ds
 cmp word ptr [0x8b56],2
 je .Lthru_window
 fj 0x3e19,0xa942
.Lthru_window:
 mov al,cs:[enabled-module_start]
 mov cs:[draft-module_start],al
 push cs
 push offset window_events-module_start
 sys 0x0724
 add sp,4
 int 0x96
 .word 0xb4,decrease-module_start,MODULE_CS
 int 0x96
 .word 0xba,increase-module_start,MODULE_CS
 pop ds
 retf
commit:
 mov al,cs:[draft-module_start]
 mov cs:[enabled-module_start],al
cancel:
 mov byte ptr cs:[resume_record-module_start],1
 fj 0x3e19,0xa836
record_setup:
 xor ax,ax
 xchg al,cs:[resume_record-module_start]
 or al,al
 jz .Lsetup_native
 retf
.Lsetup_native:
 fj 0x3e19,0xa632
decrease:
 xor ax,ax
 jmp .Lvalue
increase:
 mov al,1
.Lvalue:
 mov cs:[draft-module_start],al
 /* Full window repaint removes the previous inverse field before drawing. */
 jmp draw
draw:
 push cs
 push offset window_drawing-module_start
 sys 0x0662
 add sp,4
 mov si,offset off_text-module_start
 cmp byte ptr cs:[draft-module_start],0
 je .Ltext
 mov si,offset on_text-module_start
.Ltext:
 mov cx,0x1a91
 mov bx,5
 mov ah,80
 mov dx,cs
 int 0x90
 mov cx,0x1a91
 mov al,23
 int 0xb0
 retf
resume_record: .byte 0
window_events:
 .byte 1
 .word 0,0
 .byte 3
 .word cancel-module_start,MODULE_CS
 .byte 6
 .word commit-module_start,MODULE_CS
 .byte 0x15
 .word cancel-module_start,MODULE_CS
 .byte 0x32
 .word draw-module_start,MODULE_CS
 .byte 0x34
 .word leave_record-module_start,MODULE_CS
 .byte 0
 .word 0,0
window_drawing:
 .byte 2,0x22,12,2,224,58
 .asciz "INPUT THRU"
 .byte 7,43,26
 .asciz "Input thru:"
 .byte 0x1a,2,1
 .asciz "BACK"
 .byte 0x1a,5,1
 .asciz "DO IT"
 .byte 0
off_text: .asciz "OFF"
on_text: .asciz "ON"
code_end:
enabled: .byte 0
draft: .byte 0
owned: .byte 0
running: .byte 0
last_pcm: .word 0
.balign 4
module_end:

.endif /* xl_input_thru */
/* xl_input_thru_dsp_guard: assembly unit 103. */
.if MOD_UNIT == 103
/* ---- dsp_guard.S ---- */
/* Entered after SYS:046C's BP frame and PUSH DI, before its register loads.
 * The writer has no waits/calls and one exit at SYS:060C. Its patched exit
 * POPF / POP DI / LEAVE / RETF balances this saved flags word. Arguments
 * retain their original BP offsets. This covers native monitor setup/stop
 * as well as other callers while sequencer IRQ can select another DSP voice.
 */
.intel_syntax noprefix
.code16
.arch i186
.text
.global module_start,module_end,code_end
module_start:
 pushf
 cli
 mov di,[bp+12]
 mov bx,[bp+8]
 .byte 0xea
 .word 0x0476,0x3e19
code_end:
 .fill 3,1,0x90
module_end:

.endif /* xl_input_thru_dsp_guard */
/* xl_input_thru_dma3_fix: assembly unit 104. */
.if MOD_UNIT == 104
/* ---- fix.S ---- */
/* MPC2000XL — INPUT THRU: phase-synced DMA3 stop before PCM work (same as Classic fix03).
 *
 * user report: click at the start of a sample after TRIM DISCARD with THRU ON,
 * none with THRU OFF.  XL THRU `quiet` (7654:00EC) masks DMA3 at an arbitrary word of the
 * input stream, like Classic quiesce_dma3 did.  It now stops it as native XL does for
 * RECORD: if DMA3 is not masked yet, native 3E19:B062 (channel 3, CLI, bounded wait for
 * C034 bit 1 set -> clear, mask channel 3); then mask (idempotent), autoinit off (as B088),
 * port 88h = 0, DSP ack bounded by LOOPNE CX=0 as the original quiet.
 * Called NEAR from THRU; JMP target here, continues at quiet's RET (7654:00FF).
 * Block: 76DF:0000 (linear 0x76DF0, free BIN reserve 0x76DE4-0x77000).
 */
.intel_syntax noprefix
.code16
.arch i186
.text
.global module_start, module_end, quiet_sync

.macro fj seg, ip
 .byte 0xea
 .word \ip, \seg
.endm
.macro fc seg, ip
 .byte 0x9a
 .word \ip, \seg
.endm

module_start:
quiet_sync:
 mov dx, 0xc03f
 in al, dx
 test al, 8
 jnz 1f
 fc 0x3e19, 0xb062
1:
 mov dx, 0xc031
 mov al, 3
 out dx, al
 pushf
 cli
 mov dx, 0xc03f
 in al, dx
 or al, 8
 out dx, al
 popf
 mov dx, 0xc03a
 in al, dx
 and al, 0xe3
 out dx, al
 xor ax, ax
 out 0x88, ax
 xor cx, cx
2:
 in al, 0x88
 test al, 0x80
 loopnz 2b
 fj 0x7654, 0x00ff

.balign 2, 0
module_end:

.endif /* xl_input_thru_dma3_fix */
