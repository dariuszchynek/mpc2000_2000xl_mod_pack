/* GRID VIEW - assembly source sections (Classic and XL).
 * Source only: no firmware, no original bytes, no build recipe. Sections of one feature are
 * not independent firmware patches; native hooks, placement and relocation must be supplied
 * separately for the exact target image. Each source file is preceded by a marker comment
 * with its file name; .include directives are replaced in place by the included file.
 * Where a table of original bytes was needed to verify a target image it is omitted here.
 */
/* ======== MPC2000 Classic (OS 1.72) ======== */
/* ---- grid.S ---- */
/* MPC2000 Classic (OS 1.72) — GRID VIEW (grid03 = grid02 + play view + F2 TRACK).
 *
 * grid10 (= grid09 + 16 LEVELS / REGIONS / Lazy chop, base classic_baza_lekka02):
 *   - 16 LEVELS on (DS:0D38): rows = levels 1..16 of the 16 LEVELS source note
 *     (DS:6367), level 1 at the bottom (gv_row):
 *       REG prefix (+3 = 84h, REGIONS / Lazy chop): row = region (+5, 0..15);
 *       NOTE VAR prefix (+3 = 80h..83h) while the 16 LEVELS Param is NOTE VAR
 *       (DS:636A = 1): row = first pad whose native level table value
 *       (0FE8:5DF4: TUNING DS:637D + 9 - DS:6369, other types DS:6396)
 *       equals +5;
 *       otherwise (no prefix, VELOCITY Param, value not in the table): row of
 *       the velocity in the native VELOCITY table DS:63A6 (largest entry
 *       <= velocity, below the first entry: level 1).
 *     Other notes of the track are not drawn ("+" in the panel).
 *     16 LEVELS off: rows = pads of the bank as before.
 *   - the prefix of a note = the record right before it in memory; for the
 *     first record of the after part of the gap buffer: the last record of
 *     the before part (gv_prefix).
 *   - pads in 16 LEVELS: second press of the same level in the cursor column
 *     deletes that event (level of the press: REGIONS = DS:634C, NOTE VAR =
 *     table row of DS:634B/634C, VELOCITY = table row of the velocity);
 *     otherwise the native insert (with the REGIONS hooks when installed).
 *   - events are handled as groups (prefix + note, 12 B): delete, MOVE,
 *     NUDGE, toggle (gv_grp, gv_kill compares the whole group).
 *   - selection = tick + note + row; panel box 3 shows "Rnn Vvvv" (REG) or
 *     "Lnn Vvvv" in 16 LEVELS.
 *   - module segment 5517 (all five free blocks D, C, A, A2, B reachable
 *     near); the boot stage is still entered at 6020:0000 (= 5517:B090,
 *     far jump to the stage body).
 *   - boot check: ranges hooked by REGIONS at runtime (0:0DE3, 0:8D92..,
 *     0:8F5E.., 0FE8:5D74..) accept two CRCs (native / REGIONS).
 *
 * grid09 (= grid08 + swing): GRID respects the native TIMING CORRECT Swing.
 *   - swung position of a column (gv_swing): the native rule of the step keys
 *     (STEP> 0FE8:7C00 -> 7F50 + 7F7E): delay DS:63E4 from the native routine
 *     0FE8:7F50 (called through its native far wrapper 0FE8:722D, as the
 *     TIMING CORRECT DO IT 0:27D8 does; with the MPC3000 swing EXE this
 *     includes its rounding), added to the start of every odd column of the
 *     bar when TC is 1/8 or 1/16 (DS:0B27 = 1 or 3); delay 0 otherwise.
 *     Clamped to the last tick of the bar.
 *   - pads: around every native pad-queue entry (press or release, 0:8DAC)
 *     Now on the start of a swung column is located to the swung position
 *     (gv_swnow) and back to the column start afterwards when Now is still
 *     there (gv_swback: no native auto step).  The native insert and the
 *     native release search (tick = DS:1D42) both see the swung Now.
 *   - MOVE: target = swung target column + (note tick - swung source column),
 *     clamped to the target column and the bar.
 *   - NUDGE, drawing, cursor, auto step snap: unchanged.
 *   - boot check: the range 0FE8:7F50 +21h (the native swing routine, the
 *     only checked range where the original 1.72 and the MPC3000 swing EXE
 *     differ) accepts two CRCs (table entry length bit 15).
 *
 * grid07 (= grid06 + count-in fix + left panel in framed boxes):
 *   - PLAY / PLAY START from GRID (also with REC / OVER DUB held): DS:14D1
 *     (native Track Mute screen flag) = 1 around the native MAIN PLAY call
 *     0:315C / 0:317D, the previous value restored when the call returns
 *     (count-in over, STOP in the count-in, MIDI sync wait).  The native
 *     count-in 0FE8:77A4 then skips the MAIN Now / BARS fields (0:178B at
 *     0FE8:77D5 / 77F3), so the GRID stays on the LCD.  Before the call the
 *     position box shows the count-in start (bar of Now, beat 1, tick 0).
 *   - left panel x 0..54 (x 55 free, grid from x 56), y 0..46: three boxes
 *     sharing their lines (INT 2B 5C), 1 px inside margins: position
 *     bbb.bb.tt; "TC", TC name, "Tr:nn" + pad bank + "+"; selected step N/V.
 *     The mode words (PLAY / REC / ODUB, MOVE) are gone; move mode = inverse
 *     F4 MOVE label.
 *
 * grid06 (= grid05 + constant grid width + auto selection + F5 NUDGE):
 *   - the grid is always 192 px wide, x 56..247 (left panel x 0..55).  Column
 *     v of the visible window spans [GX + v*192/NVIS, GX + (v+1)*192/NVIS)
 *     (gv_x / gv_colx), NVIS = columns of the bar, at most 64 (more columns:
 *     64-column window of 3 px that follows the cursor).  Edit and play mode
 *     use the same geometry.
 *   - edit mode: a cursor column with steps of the current track always has a
 *     selection (none -> the lowest pad row, as UP from nothing); F4 MOVE and
 *     F5 NUDGE are shown and work only with a selection (blank otherwise).
 *   - F5 NUDGE: window "Nudge", field Ticks -50..+50 (native field 0:DE2F on
 *     a byte 0..100 = value + 50; digits + ENTER = magnitude with the current
 *     sign), DO IT moves the selected note by that many ticks (across beats and
 *     bars, clamped to the sequence), the cursor column stays.
 *   - boot check table: CRC-16 (CCITT, init FFFF) per EXE range instead of the
 *     exact bytes (one table in block B; blocks C and D no longer used).
 *
 * grid03 additions (see README_PL.md of classic_grid03):
 *   PLAY / PLAY START in GRID (REC or OVER DUB held -> recording, as on MAIN):
 *     native step-edit exit 0:A12A, native MAIN REC/OVER DUB key-down
 *     0:30CE/30E8, native MAIN PLAY/PLAY START 0:315C/317D; the screen stays
 *     GRID in play mode (bar of the play position, playhead column, PLAY/REC/
 *     ODUB).  Transport slots while playing = native MAIN set 0:31BA.
 *     Stop (STOP key or native auto stop) -> Now = cursor before PLAY,
 *     native STEP entry 0:7974, GRID edit mode again.  MAIN: native MAIN.
 *   F2 TRACK (edit mode): window "Track" with the native numeric field
 *     0:DE26; DO IT = the native Trk field write + its callback 0:664A,
 *     STEP track flags refreshed as 0:79BD/7A32, native MAIN redraw 0:10C0
 *     (program sync of Per-Track Programs at 0:10FE), GRID again.
 *   Boot check table in three parts: block B, 0x59D88 and 0x5517C (grid06:
 *   one CRC table in block B only).
 *   The runtime arrays V_COL / V_CELLS overlay the block B part after boot.
 *
 * A second view of the STEP EDIT screen, like Grid Edit of the MPC2500:
 *   rows    = the 16 pads of the current pad bank (pad 1 at the bottom),
 *   columns = TC steps of the bar of Now (TC OFF is drawn and stepped as 1/16),
 *   cursor  = Now, always on a column start.
 * Entry: STEP screen, SHIFT held -> F6 shows "GRID"; SHIFT+F6 opens GRID.
 * Keys in GRID:
 *   LEFT/RIGHT, <STEP/STEP>   cursor one column (locate 0FE8:71C9), across bars
 *   <<BAR/BAR>>               native 0:A231 / 0:A207, then GRID is bound again
 *   UP/DOWN                   select an event of the cursor column (cycle)
 *   pads                      same note already in the column -> delete it
 *                             (the pad release is swallowed too), otherwise the
 *                             native step-record insert at Now (0:8DAC)
 *   F1 TC                     TC index +1 (OFF,1/8..1/32(3)), 0FE8:7211, 0:81B6
 *   F3 DELETE                 delete the selected event
 *   F4 MOVE                   move mode: LEFT/RIGHT move the selected event by
 *                             one column; F4 or ENTER ends it
 *   F6 STEP                   native STEP list (0:9E83)
 *   MAIN                      native (pre-MAIN 0:A12A)
 *
 * Segment MODULE_CS (layout.inc, grid10: 5517).  Offsets in the segment =
 * offsets from module_start (linear 0x55170).  Five free blocks:
 *   D  [000C, 00A0) = linear 0x5517C..0x55210: code3 (16 LEVELS rows);
 *   C  [4C18, 4E90) = linear 0x59D88..0x5A000: code4 (may stay empty);
 *   A  [B090, BC20) = linear 0x60200..0x60D90: boot stage + main code;
 *   A2 [BE6C, BF40) = linear 0x60FDC..0x610B0: small state (VA, zero image);
 *   B  [C0D0, CC16) = linear 0x61240..0x61D86: boot check table (CHECKS_OFF,
 *      overlaid by the arrays after boot; grid06: table + zeros up to
 *      ARRAYS_END), drawing and window code (code2).
 * The bytes between the blocks belong to other modules (RESAMPLE, C15, C17,
 * HANG watchdog 0x60D90, RESAMPLE state 0x610B0, ...) and are never written
 * (the builder writes D, C, A and B only; A2 stays zero in the image).
 * Native targets use the fixed runtime segments EXE main 0000, EXE 0FE8 and
 * EXE DS 1F31 (see README_PL.md and ROZPOZNANIE_PL.md).  8086/80186 only.
 */
.intel_syntax noprefix
.code16
.arch i186
.text
/* .include "layout.inc" inlined from layout.inc */
/* ---- layout.inc ---- */
.equ MODULE_CS,0x5517
.equ CHECKS_OFF,0xc0d0
.equ BLK_D,0xc
.equ BLK_C,0x4c18
.equ BLK_A,0xb090
.equ VA,0xbe70

/* ---- end layout.inc ---- */
.global module_start, install, tail, gv_shift, gv_shift_up, gv_enter, gv_bind, gv_labels
.global gv_idle, gv_redraw, gv_left, gv_right, gv_up, gv_down, gv_barl, gv_barr, gv_tc
.global gv_delete, gv_move, gv_enterkey, gv_exit, gv_nop, gv_kill, gv_moveby, gv_colscan
.global gv_cells, gv_snap, gv_follow, gv_neighbor, code_end, patch_bytes, region_a_end
.global checks, checks_end, code2, code2_end, module_end
.global gv_play, gv_playstart, gv_pbind, gv_pidle, gv_reopen, gv_pcells, gv_init
.global gv_trk, gv_tfield, gv_trebind, gv_tdraw, gv_tdo, gv_tclose
.global gv_colx, gv_x, gv_pick, gv_lab45, gv_reloc, gv_wopen, gv_wkeys
.global gv_nudge, gv_nfix, gv_nfield, gv_ndigit, gv_nenter, gv_nrebind, gv_ndraw, gv_ndo
.global gv_swing, gv_swnow, gv_swback
.global boot_entry, code3, code3_end, code4, code4_end, gv_row, gv_prefix, gv_vfind, gv_velrow
.global gv_plevel, gv_grp, gv_lvlet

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

/* ---- EXE main 0000 ---- */
.equ SITE_HOOK,   0x84a9                 /* call 8366; jne 84AF (5 B) */
.equ SITE_LEN,    5
.equ N_RET,       0x84ae                 /* native `ret` right after the hook site */
.equ N_NOP,       0x0ec0                 /* `ret` (empty slot) */
.equ N_ROWPTR,    0x8366                 /* STEP row pointer, ZF = no event */
.equ N_SHIFT_ROW, 0x84af                 /* native SHIFT row (EDIT, MOVE of step_move, CANCEL) */
.equ N_SHIFT_UP,  0x8501                 /* native SHIFT key-up after the row */
.equ N_CANCEL,    0x81fc                 /* STEP soft keys (F6 CANCEL of the SHIFT row) */
.equ N_PLAY,      0x9fc0                 /* F6 PLAY */
.equ N_IDLE,      0x7cf9                 /* STEP idle: pad queue, MIDI IN, Now */
.equ N_IDLE_NQ,   0x7cfc                 /* the same after `call 8D92` (pad queue drain) */
.equ N_PAD_ONE,   0x8dac                 /* one pad-queue entry, BL = read index */
.equ N_TRANSPORT, 0x7a6a                 /* transport + step key slots */
.equ N_LEN,       0x81b6                 /* note length from TC and DS:5A78 % */
.equ N_FLAG_DEL,  0x9cd5
.equ N_DROP,      0x9d43
.equ N_INSERT,    0xa045
.equ N_REDRAW,    0x9e83
.equ N_PRE_MAIN,  0xa12a
.equ N_BAR_BACK,  0xa231
.equ N_BAR_FWD,   0xa207
/* grid03: play view */
.equ N_MAIN,      0x102e                 /* MAIN entry (draws, binds; 0:1074/107E transport) */
.equ N_MREC,      0x30ce                 /* MAIN REC key-down: arm DS:1D8A (0FE8:7225) */
.equ N_MODUB,     0x30e8                 /* MAIN OVER DUB key-down: arm DS:1D8B (0FE8:7229) */
.equ N_MPLAY,     0x315c                 /* MAIN PLAY (0FE8:7219) */
.equ N_MPLAYST,   0x317d                 /* MAIN PLAY START (0FE8:721D) */
.equ N_MT_STOP,   0x2ff4                 /* MAIN transport + locate slots, stopped */
.equ N_MT_PLAY,   0x31ba                 /* MAIN transport slots while playing */
.equ N_TRK_USED,  0x674a                 /* mark track used + default name (MAIN idle 0:1668) */
.equ N_STEP_IN,   0x7974                 /* native STEP entry (MAIN F1) */
/* grid03: track window */
.equ N_WIN_IDLE,  0x7cea                 /* idle of the native STEP windows (0:9DB0) */
.equ N_FIELD1,    0xde26                 /* native numeric field, value shown + 1 */
.equ N_REBIND_CB, 0x06b3                 /* dispatch slot 0EB0 (re-bind after digits) */
.equ N_DIGIT_DRAW,0xe02a                 /* redraw slot while digits are typed */
.equ N_TRK_CB,    0x664a                 /* MAIN Trk field change callback */
/* grid06: nudge window */
.equ N_FIELD0,    0xde2f                 /* native numeric field, value shown as typed */
.equ N_DIGIT_GO,  0xdf3d                 /* first digit: 0E50 = E04A, 0DC4 = DF9E, redraw E02A */
.equ N_DIGIT_ENT, 0xdf9e                 /* ENTER of the digit entry: write, E00A -> BP */
.equ N_MAIN_DRAW, 0x10c0                 /* MAIN redraw (0:10FE = Per-Track Programs sync) */
/* ---- EXE 0FE8 (far) ---- */
.equ F_ADV,       0x71bd                 /* ES:SI past one event (sysex block to C2) */
.equ F_LOCATE,    0x71c9                 /* Now = AX bar, CX tick */
.equ F_TCSTEP,    0x7211                 /* DS:1D3A = step of TC */
.equ F_SWING,     0x722d                 /* grid09: far wrapper of 7F50: DS:1D3A = TC step, DS:63E4 = swing delay */
/* ---- EXE DS 1F31 ---- */
.equ D_REDRAW,    0x0b12
.equ D_MODIFIED,  0x0b1d
.equ D_TRACK,     0x0b21
.equ D_TC,        0x0b27
.equ D_QW,        0x0d32                 /* pad note queue write index */
.equ D_QR,        0x0d33                 /* read index */
.equ D_BANK,      0x0d36                 /* pad bank * 16 */
.equ D_LEVELS,    0x0d38                 /* 16 LEVELS on */
.equ D_TCNAMES,   0x150d
.equ D_AFTER,     0x1d0e                 /* after part of the gap buffer (off, seg) */
.equ D_GAP_SEG,   0x1d14
.equ D_BARS,      0x1d3e
.equ D_BAR,       0x1d40
.equ D_TICK,      0x1d42
.equ D_TPB,       0x1d48
.equ D_SCANBAR,   0x1d4a
.equ D_BUSY,      0x1d8c
.equ D_TCTAB,     0x1e36
.equ D_HELD,      0x597b                 /* step notes in progress */
.equ D_SELECT,    0x5a68                 /* STEP selection mode (native windows clear it) */
.equ D_PCT,       0x5a78
.equ D_STEP_REC,  0x5a79                 /* pads held in "as played" mode */
.equ D_RESERVE,   0x63de
.equ D_QUEUE,     0xd0d8
.equ D_BARLEN,    0xd1d8                 /* bar lengths, word per bar */
.equ PLANE,       0xdd90                 /* main LCD plane, 32 B per row */
.equ D_RECHELD,   0x0b17                 /* REC key held (0:0573) */
.equ D_ODHELD,    0x0b18                 /* OVER DUB key held (0:057D) */
.equ D_WHEEL_MOD, 0x0b1e
.equ D_SEQ,       0x1d0a                 /* sequence header segment */
.equ D_BEFORE,    0x1d0c                 /* segment of the first event */
.equ D_GAP,       0x1d12                 /* gap start = end of the before part (off, seg) */
.equ D_PLAYING,   0x1d86
.equ D_RECARM,    0x1d8a
.equ D_ODARM,     0x1d8b
.equ D_GAPFORM,   0x2081                 /* 1 = event list in gap form (0FE8:99B9) */
.equ D_MIDIWAIT,  0x204a                 /* waiting for MIDI start (0FE8:7668) */
.equ D_NEXTSQ,    0x1d8e                 /* sequence change pending: playback not in gap form */
.equ D_STEP_TF1,  0x596a                 /* STEP copy of the track flags (0:79CC) */
.equ D_STEP_ON,   0x596c
.equ D_STEP_TF2,  0x5979                 /* second copy (0:7A43) */
.equ D_NEWTRK,    0x63cb                 /* 1 = recorded into an unused track */
.equ D_MAINMODE,  0x14d3
.equ D_MUTESCR,   0x14d1                 /* grid07: Track Mute screen active (gates 0FE8:77CC / 77EA) */
.equ D_TCGRID,    0x1d3a                 /* grid09: TC step in ticks (written by 0FE8:7F71) */
.equ D_SWDELAY,   0x63e4                 /* grid09: swing delay in ticks (written by 0FE8:7F50) */
/* grid10: 16 LEVELS (native window 0:A8B0.., pad code 0FE8:5DC7..5E26, prefix writer 0:8FF8) */
.equ D_SRCNOTE,   0x6367                 /* 16 LEVELS source note (Note field) */
.equ D_LVKEY,     0x6369                 /* TUNING window: table start 637D + 9 - [6369] (0FE8:5E0F) */
.equ D_LVPARAM,   0x636a                 /* Param: 0 VELOCITY, 1 NOTE VAR, 2 REGIONS (mod) */
.equ D_VARTYPE,   0x634b                 /* variation type of the last pad (prefix +3 = 80h | type) */
.equ D_VARVAL,    0x634c                 /* variation value (prefix +5); REGIONS: pad = region */
.equ D_TUNETAB,   0x637d                 /* TUNING level values (25 B, 4..124) */
.equ D_DATAB,     0x6396                 /* DECAY / ATTACK (and FILTER, as 0FE8:5DF4) level values */
.equ D_VELTAB,    0x63a6                 /* VELOCITY level values 7, 15, .., 127 */
.equ S_F6,        0x0d98
.equ S_ENTER,     0x0dc4
.equ S_REDRAW,    0x0e44
.equ S_IDLE,      0x0e48
.equ S_PRE_MAIN,  0x0e4c
.equ S_SHIFT_UP,  0x0eb0
.equ S_DIGIT,     0x0e50                 /* digit key slot (AX = digit) */
/* ---- screen ---- */
.equ GX, 56                              /* grid06: grid x 56..247, always 192 px */
.equ GW, 192
.equ MAXVIS, 64                          /* GW / 3: visible columns at most (3 px each) */
.equ GY, 1                               /* row r (pad r+1) at y = GY + (15-r)*3, 2 px */
.equ CURH, 49
/* ---- state, region A2 (VA from layout.inc: linear 0x60FE0, as grid01..09) ---- */
.equ V_STATUS,  VA+0x00                  /* 600D hook written, E002 EXE preimage mismatch */
.equ V_BAD,     VA+0x02                  /* first foreign EXE byte (off, seg) */
.equ V_USES,    VA+0x06                  /* GRID entries */
.equ V_MOVES,   VA+0x08                  /* events moved */
.equ V_KILLS,   VA+0x0a                  /* events deleted (F3 + pads) */
.equ V_TOGGLES, VA+0x0c                  /* pad presses that deleted */
.equ V_ACTIVE,  VA+0x0e                  /* 1 after entry (diagnostic; MAIN does not clear it) */
.equ V_ROWFLAG, VA+0x0f                  /* SHIFT row shown at SHIFT key-down */
.equ V_MOVE,    VA+0x10                  /* move mode */
.equ V_HASSEL,  VA+0x11                  /* selection valid */
.equ V_SELIDX,  VA+0x12                  /* index in the column list, FF none */
.equ V_CLV,     VA+0x13                  /* grid10: 16 LEVELS flag of the cell cache (grid01..09: V_SELNOTE) */
.equ V_CHG,     VA+0x14
.equ V_OOB,     VA+0x15                  /* track has notes outside the bank in the bar */
.equ V_NCOL,    VA+0x16
.equ V_CTRK,    VA+0x17
.equ V_SELTICK, VA+0x18
.equ V_SELBAR,  VA+0x1a
.equ V_SELCS,   VA+0x1c                  /* column start of the selection */
.equ V_STEP,    VA+0x1e
.equ V_BLEN,    VA+0x20
.equ V_NCOLS,   VA+0x22
.equ V_W,       VA+0x24                  /* grid06: unused (column x from gv_x) */
.equ V_NVIS,    VA+0x26
.equ V_WS,      VA+0x28
.equ V_CC,      VA+0x2a
.equ V_CBAR,    VA+0x2c                  /* cache key of the cells before Now */
.equ V_CTICK,   VA+0x2e
.equ V_NA,      VA+0x30
.equ V_NC,      VA+0x32
.equ V_IBAR,    VA+0x34                  /* Now at the start of an idle pass */
.equ V_ITICK,   VA+0x36
.equ V_KCOL,    VA+0x38
.equ V_KTICK,   VA+0x3a
                                         /* VA+0x3c..0x3f: grid01..09 V_LPO / V_LPS, unused */
.equ V_NBAR,    VA+0x40
.equ V_NCS,     VA+0x42
.equ V_NTICK,   VA+0x44
.equ V_MSIZE,   VA+0x46
.equ V_PRE,     VA+0x48
.equ V_LAST,    VA+0x49                  /* 1 moved, 2 no target, 3 no memory, 4 deleted, 5 toggled */
.equ V_SELNOTE, VA+0x4a                  /* grid10: selection note and row (word, = V_COL +6) */
.equ V_SELROW,  VA+0x4b
                                         /* VA+0x4c..0x4f: unused (grid01..09 V_KBUF) */
.equ V_MBUF,    VA+0x50                  /* 12 B: event group (gv_kill, gv_reloc) */
.equ V_ROWNOTE, VA+0x5c                  /* 16 B: note of pad row r */
.equ V_SWALLOW, VA+0x6c                  /* 16 B: bit per note, swallow next release */
.equ V_KFOUND,  VA+0x7c                  /* last gv_kill found its event */
.equ V_PLAY,    VA+0x7e                  /* grid03: 1 = play mode */
.equ V_PBAR,    VA+0x80                  /* cursor (Now) before PLAY */
.equ V_PTICK,   VA+0x82
.equ V_PKBAR,   VA+0x84                  /* play redraw key: bar, column, gap size, arm */
.equ V_PKCOL,   VA+0x86
.equ V_PKGAP,   VA+0x88
.equ V_PKREC,   VA+0x8a
.equ V_TSEL,    VA+0x8c                  /* track window value (byte; +1 stays 0) */
.equ V_PLAYS,   VA+0x8e                  /* plays started from GRID */
.equ V_TRKS,    VA+0x90                  /* DO IT in the track window */
.equ V_TBAR,    VA+0x92                  /* grid06: bar of the moved note's target (V_NTICK) */
.equ V_NVAL,    VA+0x94                  /* nudge field byte: ticks + 50 (0..100) */
.equ V_NOLD,    VA+0x95                  /* 80h | value before ENTER of a digit entry, else 0 */
.equ V_NUDGES,  VA+0x96                  /* nudges done */
.equ V_SWBAR,   VA+0x98                  /* grid09: bar of the swung Now (gv_swnow) */
.equ V_SWCS,    VA+0x9a                  /* column start to return to */
.equ V_SWT,     VA+0x9c                  /* swung tick, FFFF = Now not moved */
.equ VA_END,    VA+0x9e
/* ---- arrays, region B ---- */
/* grid03: the arrays overlay the boot check table of block B (read once by
   the boot stage, never again; the arrays are always written before use).
   grid06: the CRC table is shorter than the arrays; code2 starts after them. */
.equ V_COL,     CHECKS_OFF               /* 16 x 12 B: note off, seg, tick, note, row, prefix off, seg */
.equ MAXCOL,    16
.equ COLSZ,     12
.equ V_CELLS,   CHECKS_OFF + COLSZ * MAXCOL /* MAXCELLS x 4 B: tick, note, row (grid10) */
.equ MAXCELLS,  112
.equ ARRAYS_END, V_CELLS + 4 * MAXCELLS

module_start:

/* ===== code3 (block D): grid10 16 LEVELS rows ===== */
.org BLK_D, 0
code3:

/* ES:SI note record (track checked by the caller) -> AL note, AH row
   (FF = not drawn).  16 LEVELS off: pad row of the bank (gv_rowof).  On:
   only the source note DS:6367; REG prefix -> region; NOTE VAR prefix with
   Param NOTE VAR -> native table row; otherwise the velocity row.
   BX, CX, DX, SI, DI, BP, ES kept. */
gv_row:
    mov al, es:[si + 4]
    and al, 0x7f
    cmp byte ptr [D_LEVELS], 0
    jne .Lrw_lv
    jmp gv_rowof
.Lrw_lv:
    mov ah, 0xff
    cmp al, [D_SRCNOTE]
    jne .Lrw_ret
    push dx
    push ax
    push bx
    push di
    call gv_prefix                       /* DX:DI = prefix, CF = none */
    jc .Lrw_vel
    push es
    mov es, dx
    mov ah, es:[di + 3]
    mov al, es:[di + 5]
    pop es
    mov dl, al
    cmp ah, 0x84                         /* REG (REGIONS / Lazy chop): region 0..15 */
    jne .Lrw_nv
    cmp dl, 16
    jb .Lrw_got
    mov dl, 0xff
    jmp .Lrw_got
.Lrw_nv:
    cmp ah, 0x83                         /* NOTE VAR 80h..83h only with Param NOTE VAR */
    ja .Lrw_vel
    cmp byte ptr [D_LVPARAM], 1
    jne .Lrw_vel
    call gv_vfind
    jnc .Lrw_got
.Lrw_vel:
    mov al, es:[si + 5]
    call gv_velrow
.Lrw_got:
    pop di
    pop bx
    pop ax
    mov ah, dl
    pop dx
.Lrw_ret:
    ret

code3_end:

/* ===== code4 (block C): grid10 prefix lookup ===== */
.org BLK_C, 0
code4:

/* ES:SI note record -> DX:DI = the record right before it (for the first
   record of the after part: the last record of the before part), CF = 1
   when that record is not a live NOTE VAR / REG prefix (40h|tr, +3 & F0h =
   80h, +5 bit 7 clear).  AL changed. */
gv_prefix:
    mov dx, es
    mov di, si
    cmp di, [D_AFTER]
    jne .Lpf_back
    cmp dx, [D_AFTER + 2]
    jne .Lpf_back
    mov di, [D_GAP]
    mov dx, [D_GAP + 2]
.Lpf_back:
    sub di, 6
    jnc .Lpf_chk
    add di, 16
    dec dx
.Lpf_chk:
    push es
    mov es, dx
    mov al, es:[di]
    and al, 0xc0
    cmp al, 0x40
    jne .Lpf_no
    mov al, es:[di + 3]
    and al, 0xf0
    cmp al, 0x80
    jne .Lpf_no
    test byte ptr es:[di + 5], 0x80      /* CF = 0 */
    jnz .Lpf_no
    pop es
    ret
.Lpf_no:
    pop es
    stc
    ret
code4_end:

/* ===== boot stage: the tail of step_move jumps to 6020:0000 = this ===== */
.org BLK_A, 0
boot_entry:
    fjmp MODULE_CS, install
install:
    pushf
    cli
    pusha
    push ds
    push es
    push cs
    pop ds
    cld
    mov si, CHECKS_OFF
.Lck:
    lodsw
    mov es, ax                           /* EXE segment (0000, 0FE8, 1F31) */
    lodsw
    mov di, ax
    lodsw
    mov cx, ax                           /* 0 = end of the table */
    jcxz .Lck_ok
    mov bp, ax                           /* grid09: bit 15 = a second accepted CRC follows */
    and ch, 0x7f
    mov bx, di                           /* range start (bad_at) */
    mov dx, 0xffff                       /* grid06: CRC-16 CCITT (poly 1021, init FFFF) */
.Lcrc:
    mov al, es:[di]
    inc di
    xor dh, al
    mov ah, 8
.Lcrc_bit:
    shl dx, 1
    jnc .Lcrc_nx
    xor dx, 0x1021
.Lcrc_nx:
    dec ah
    jnz .Lcrc_bit
    loop .Lcrc
    lodsw
    test bp, bp
    jns .Lck_one
    cmp ax, dx                           /* first accepted CRC (original 1.72 EXE) */
    lodsw                                /* second (MPC3000 swing EXE); lodsw keeps the flags */
    je .Lck
.Lck_one:
    cmp ax, dx
    je .Lck
    mov cs:[V_BAD], bx                   /* start of the foreign range */
    mov cs:[V_BAD + 2], es
    mov word ptr cs:[V_STATUS], 0xe002   /* nothing written, boot continues */
    jmp .Lck_out
.Lck_ok:
    push cs
    pop ds
    xor ax, ax
    mov es, ax
    mov si, offset patch_bytes - module_start
    mov di, SITE_HOOK
    mov cx, SITE_LEN
    rep movsb
    mov word ptr [V_STATUS], 0x600d
.Lck_out:
    pop es
    pop ds
    popa
    popf
tail:
    fjmp 0x3000, 0x0010                  /* native SYS entry */

/* ===== SHIFT key-down on STEP (jmp far from 0:84A9), near slot, DS=1F31 ===== */
gv_shift:
    nearcall N_ROWPTR                    /* = native `call 8366` */
    mov byte ptr cs:[V_ROWFLAG], 0
    jz .Lsh_grid
    mov byte ptr cs:[V_ROWFLAG], 1
    nearcall N_SHIFT_ROW                 /* native row, F5 MOVE (step_move), 0EB0 = 8501 */
.Lsh_grid:
    int 0x2b
    .byte 0x68, 6, 1
    .asciz "GRID"
    int 0x69                             /* F6 = GRID while SHIFT is held */
    .word gv_enter - module_start
    mov word ptr [S_SHIFT_UP], offset gv_shift_up - module_start
    mov [S_SHIFT_UP + 2], cs
    fjmp 0x0000, N_RET

/* ===== SHIFT key-up (slot 0EB0, far), DS=1F31 ===== */
gv_shift_up:
    mov ax, cs
    cmp word ptr [S_F6], offset gv_enter - module_start
    jne .Lsu_native
    cmp [S_F6 + 2], ax
    jne .Lsu_native
    mov word ptr [S_F6 + 2], 0
    cmp byte ptr cs:[V_ROWFLAG], 0
    je .Lsu_play
    mov word ptr [S_F6], N_CANCEL
    int 0x2b
    .byte 0x68, 6, 1
    .asciz "CANCEL"
    jmp .Lsu_native
.Lsu_play:
    mov word ptr [S_F6], N_PLAY
    int 0x2b
    .byte 0x68, 6, 1
    .asciz " PLAY "
.Lsu_native:
    cmp byte ptr cs:[V_ROWFLAG], 0
    je .Lsu_none
    nearcall N_SHIFT_UP
    /* grid02: 0:8501 writes only the offset (0EC0) of slot 0EB0; its segment was still CS */
    mov word ptr [S_SHIFT_UP + 2], 0
    retf
.Lsu_none:
    mov word ptr [S_SHIFT_UP], N_NOP
    mov word ptr [S_SHIFT_UP + 2], 0
    retf

/* ===== F6 with SHIFT held: enter GRID (slot 0D98, far), DS=1F31 ===== */
gv_enter:
    call gv_busy
    jc .Len_out
    cmp word ptr [D_BARS], 0
    je .Len_out
    inc word ptr cs:[V_USES]
    call gv_init
.Len_out:
    retf

/* Edit mode from scratch (entry, and again after play: gv_reopen). */
gv_init:
    mov byte ptr cs:[V_ACTIVE], 1
    xor ax, ax
    mov cs:[V_PLAY], al
    mov cs:[V_MOVE], al
    mov cs:[V_HASSEL], al
    mov [D_SELECT], al
    mov cs:[V_WS], ax
    dec ax
    mov cs:[V_SELIDX], al
    mov cs:[V_CBAR], ax
    push cs
    pop es
    mov di, V_SWALLOW
    mov cx, 8
    inc ax
    cld
    rep stosw
    call gv_snap
    jmp gv_bind

/* CF = native step edit busy (1D8C, notes in progress, pads held as played). */
gv_busy:
    cmp byte ptr [D_BUSY], 0
    jne .Lbusy
    cmp byte ptr [D_HELD], 0
    jne .Lbusy
    cmp byte ptr [D_STEP_REC], 0
    jne .Lbusy
    clc
    ret
.Lbusy:
    stc
    ret

/* All GRID slots (INT 50 first), soft keys, redraw request. */
gv_bind:
    int 0x50
    mov word ptr [S_PRE_MAIN], N_PRE_MAIN    /* segment 0000 from INT 50 */
    int 0x5d
    .word gv_redraw - module_start
    int 0x5c
    .word gv_idle - module_start
    int 0x64
    .word gv_tc - module_start
    int 0x65                             /* grid03: F2 TRACK */
    .word gv_trk - module_start
    int 0x66
    .word gv_delete - module_start
    int 0x67
    .word gv_move - module_start
    int 0x68                             /* grid06: F5 NUDGE */
    .word gv_nudge - module_start
    int 0x69
    .word gv_exit - module_start
    int 0x6c                             /* cursor left, right, up, down */
    .word gv_left - module_start, gv_right - module_start, gv_up - module_start, gv_down - module_start
    int 0x6e                             /* grid03: REC, OVER DUB, STOP, PLAY, PLAY START */
    .word gv_nop - module_start, gv_nop - module_start, gv_nop - module_start
    .word gv_play - module_start, gv_playstart - module_start
    int 0x6d                             /* <STEP, STEP>, -, <<BAR, BAR>> */
    .word gv_left - module_start, gv_right - module_start, gv_nop - module_start
    .word gv_barl - module_start, gv_barr - module_start
    mov word ptr [S_ENTER], offset gv_enterkey - module_start
    mov [S_ENTER + 2], cs
    call gv_labels
    mov byte ptr [D_REDRAW], 1
    ret

gv_labels:
    int 0x2b
    .byte 0x68, 1, 1
    .asciz "TC"
    int 0x2b
    .byte 0x68, 2, 1
    .asciz "TRACK"
    int 0x2b
    .byte 0x68, 6, 1
    .asciz "STEP"
/* grid06: F4 MOVE / F5 NUDGE only with a selection, blank otherwise.
   grid08: F3 DELETE likewise (gv_delete does nothing without a selection). */
gv_lab45:
    cmp byte ptr cs:[V_HASSEL], 0
    je .Llab_none
    int 0x2b
    .byte 0x68, 3, 1
    .asciz "DELETE"
    cmp byte ptr cs:[V_MOVE], 0
    jne .Llab_move
    int 0x2b
    .byte 0x68, 4, 1
    .asciz "MOVE"
    jmp .Llab_nudge
.Llab_move:
    int 0x2b
    .byte 0x68, 4, 2                     /* inverse while move mode is on */
    .asciz "MOVE"
.Llab_nudge:
    int 0x2b
    .byte 0x68, 5, 1
    .asciz "NUDGE"
    ret
.Llab_none:
    int 0x2b
    .byte 0x68, 3, 0
    .asciz " "
    int 0x2b
    .byte 0x68, 4, 0
    .asciz " "
    int 0x2b
    .byte 0x68, 5, 0
    .asciz " "
    ret

gv_nop:
    retf

/* ===== idle slot 0E48 (every main-loop pass), DS=1F31 ===== */
gv_idle:
    mov byte ptr cs:[V_CHG], 0
    mov ax, [D_BAR]
    mov cs:[V_IBAR], ax
    mov ax, [D_TICK]
    mov cs:[V_ITICK], ax
.Lq:
    mov bl, [D_QR]
    cmp bl, [D_QW]
    je .Lq_done
    mov byte ptr cs:[V_CHG], 1
    xor bh, bh
    mov ax, [bx + D_QUEUE]               /* AL velocity (0 = release), AH note */
    or al, al
    jz .Lq_off
    call gv_busy
    jc .Lq_native
    push ax
    call gv_colscan
    pop ax
    mov dl, 0xff                         /* grid10: row to match, FF = any (pad rows) */
    cmp byte ptr [D_LEVELS], 0
    je .Lq_scan
    call gv_plevel                       /* 16 LEVELS: DL = level of this press */
    jc .Lq_native
.Lq_scan:
    xor cx, cx
    mov cl, cs:[V_NCOL]
    jcxz .Lq_native
    mov si, V_COL
.Lq_find:
    cmp cs:[si + 6], ah
    jne .Lq_fnext
    cmp dl, 0xff
    je .Lq_toggle
    cmp cs:[si + 7], dl
    je .Lq_toggle
.Lq_fnext:
    add si, COLSZ
    loop .Lq_find
    jmp .Lq_native
.Lq_toggle:
    add byte ptr [D_QR], 2               /* entry consumed */
    call gv_bit
    or cs:[bx + V_SWALLOW], al
    mov bx, si
    call gv_grp                          /* grid10: prefix + note together */
    call gv_kill
    inc word ptr cs:[V_TOGGLES]
    mov byte ptr cs:[V_LAST], 5
    jmp .Lq
.Lq_off:
    call gv_bit
    test cs:[bx + V_SWALLOW], al
    jz .Lq_native
    not al
    and cs:[bx + V_SWALLOW], al
    add byte ptr [D_QR], 2               /* release of a deleting press: swallowed */
    jmp .Lq
.Lq_native:
    call gv_swnow                        /* grid09: Now = swung position of the column */
    mov bl, [D_QR]
    nearcall N_PAD_ONE
    call gv_swback                       /* grid09: back to the column start (no auto step) */
    jmp .Lq
.Lq_done:
    mov al, 0
    xchg al, [D_REDRAW]                  /* key redraw request kept aside */
    mov cs:[V_PRE], al
    nearcall N_IDLE_NQ                   /* grid05: MIDI IN, Now - without 0:8D92, so a pad that
                                            arrives now stays queued for GRID (no race) */
    mov al, [D_REDRAW]
    or al, cs:[V_CHG]
    jz .Lidle_keep
    call gv_follow
    call gv_bind                         /* native routines rebind STEP slots */
.Lidle_keep:
    mov al, cs:[V_PRE]
    or [D_REDRAW], al
    retf

/* AH note -> BX byte index in the swallow map, AL bit mask. */
gv_bit:
    mov bl, ah
    and bx, 0x7f
    mov cl, bl
    shr bx, 3
    and cl, 7
    mov al, 1
    shl al, cl
    ret

/* After native processing: a native auto step (STEP >, swing) may leave Now
   inside a column.  Forward but still in the same column -> next column,
   otherwise the column start. */
gv_follow:
    call gv_step
    mov ax, [D_BAR]
    mov cx, [D_TICK]
    cmp ax, cs:[V_IBAR]
    jne gv_snap
    cmp cx, cs:[V_ITICK]
    jbe gv_snap
    mov dx, cs:[V_ITICK]
    add dx, cs:[V_STEP]
    cmp cx, dx
    jae gv_snap
    mov cx, dx
    call gv_blen_ax
    cmp cx, bx
    jb .Lfo_loc
    inc ax
    xor cx, cx
    cmp ax, [D_BARS]
    jae gv_snap
.Lfo_loc:
    fcall 0x0fe8, F_LOCATE
    ret

/* Now -> last real bar, tick < bar length, column start (locate if needed). */
gv_snap:
    call gv_step
    mov ax, [D_BAR]
    mov cx, [D_TICK]
    mov dx, [D_BARS]
    or dx, dx
    jz .Lsn_out
    cmp ax, dx
    jb .Lsn_bar
    mov ax, dx
    dec ax
    mov cx, 0xffff
.Lsn_bar:
    call gv_blen_ax
    cmp cx, bx
    jb .Lsn_floor
    mov cx, bx
    dec cx
.Lsn_floor:
    push ax
    mov ax, cx
    xor dx, dx
    div word ptr cs:[V_STEP]
    mul word ptr cs:[V_STEP]
    mov cx, ax
    pop ax
    cmp ax, [D_BAR]
    jne .Lsn_loc
    cmp cx, [D_TICK]
    je .Lsn_out
.Lsn_loc:
    fcall 0x0fe8, F_LOCATE
.Lsn_out:
    ret

/* -> AX = V_STEP: ticks of the TC (DS:1E36 table), OFF -> 24 (1/16). */
gv_step:
    push bx
    mov bl, [D_TC]
    xor bh, bh
    mov ax, 24
    or bl, bl
    jz .Lst_out
    cmp bl, 6
    ja .Lst_out
    mov al, [bx + D_TCTAB]
    or al, al
    jnz .Lst_out
    mov al, 24
.Lst_out:
    mov cs:[V_STEP], ax
    pop bx
    ret

/* AX bar -> BX bar length in ticks (DS:D1D8 table, 0 -> 384); AX kept. */
gv_blen_ax:
    mov bx, ax
    shl bx, 1
    mov bx, [bx + D_BARLEN]
    or bx, bx
    jnz .Lbl_out
    mov bx, 384
.Lbl_out:
    ret

/* DL 0 left / 1 right: AX bar, CX tick of the neighbour column of Now;
   CF = none (start of bar 0 / last column of the last bar). */
gv_neighbor:
    call gv_step
    mov ax, [D_BAR]
    mov cx, [D_TICK]
    or dl, dl
    jz .Lnb_left
    add cx, cs:[V_STEP]
    call gv_blen_ax
    cmp cx, bx
    jb .Lnb_ok
    inc ax
    xor cx, cx
    cmp ax, [D_BARS]
    jb .Lnb_ok
    stc
    ret
.Lnb_left:
    jcxz .Lnb_prev
    sub cx, cs:[V_STEP]
    jae .Lnb_ok
    xor cx, cx
    jmp .Lnb_ok
.Lnb_prev:
    or ax, ax
    jz .Lnb_none
    dec ax
    call gv_blen_ax
    push ax
    mov ax, bx
    dec ax
    xor dx, dx
    div word ptr cs:[V_STEP]
    mul word ptr cs:[V_STEP]
    mov cx, ax
    pop ax
.Lnb_ok:
    clc
    ret
.Lnb_none:
    stc
    ret

/* ===== cursor / step keys (far slots), DS=1F31 ===== */
gv_left:
    mov dl, 0
    jmp gv_horiz
gv_right:
    mov dl, 1
gv_horiz:
    call gv_busy
    jc .Lho_out
    cmp byte ptr cs:[V_MOVE], 0
    jne .Lho_move
    call gv_neighbor
    jc .Lho_out
    fcall 0x0fe8, F_LOCATE
.Lho_out:
    retf
.Lho_move:
    call gv_moveby
    retf

gv_barl:
    call gv_busy
    jc .Lbar_out
    cmp byte ptr cs:[V_MOVE], 0
    jne .Lbar_out
    nearcall N_BAR_BACK
    jmp .Lbar_post
gv_barr:
    call gv_busy
    jc .Lbar_out
    cmp byte ptr cs:[V_MOVE], 0
    jne .Lbar_out
    nearcall N_BAR_FWD
.Lbar_post:
    call gv_snap
    call gv_bind                         /* 0:82E3 rebound the STEP soft keys */
.Lbar_out:
    retf

/* Selection belongs to the column it was made in; otherwise cleared. */
gv_selcheck:
    cmp byte ptr cs:[V_HASSEL], 0
    je .Lsc_clear
    mov ax, [D_BAR]
    cmp ax, cs:[V_SELBAR]
    jne .Lsc_clear
    mov ax, [D_TICK]
    cmp ax, cs:[V_SELCS]
    jne .Lsc_clear
    ret
.Lsc_clear:
    mov byte ptr cs:[V_HASSEL], 0
    mov byte ptr cs:[V_SELIDX], 0xff
gv_moveoff:
    cmp byte ptr cs:[V_MOVE], 0
    je .Lsc_out
    mov byte ptr cs:[V_MOVE], 0
    call gv_lab45
.Lsc_out:
    ret

/* ===== F3 DELETE (slot 0D8C), DS=1F31 ===== */
gv_delete:
    call gv_busy
    jc .Lde_out
    call gv_selcheck
    call gv_colscan
    mov al, cs:[V_SELIDX]
    cmp al, 0xff
    je .Lde_out
    xor ah, ah
    mov bl, COLSZ
    mul bl
    add ax, V_COL
    xchg ax, bx
    call gv_grp                          /* grid10: prefix + note together */
    call gv_kill
    mov byte ptr cs:[V_LAST], 4
    mov byte ptr cs:[V_HASSEL], 0
    mov byte ptr cs:[V_SELIDX], 0xff
    call gv_moveoff
.Lde_out:
    retf

/* ===== F4 MOVE (slot 0D90) / ENTER (slot 0DC4), DS=1F31 ===== */
gv_move:
    cmp byte ptr cs:[V_MOVE], 0
    jne gv_enterkey
    call gv_selcheck
    call gv_colscan
    cmp byte ptr cs:[V_SELIDX], 0xff
    je .Lmv_out
    mov byte ptr cs:[V_MOVE], 1
    call gv_lab45
.Lmv_out:
    retf
gv_enterkey:
    call gv_moveoff
    retf

/* ===== F1 TC (slot 0D84), DS=1F31 ===== */
gv_tc:
    call gv_busy
    jc .Ltc_out
    mov al, [D_TC]
    inc al
    cmp al, 7
    jb .Ltc_set
    xor al, al
.Ltc_set:
    mov [D_TC], al
    fcall 0x0fe8, F_TCSTEP
    mov al, [D_PCT]
    nearcall N_LEN
    call gv_snap
.Ltc_out:
    retf

/* ===== F6 STEP (slot 0D98), DS=1F31 ===== */
gv_exit:
    mov byte ptr cs:[V_ACTIVE], 0
    mov byte ptr cs:[V_MOVE], 0
    nearcall N_REDRAW                    /* 79E1 + 7AFC + 81FC: native STEP */
    retf

/* ES:SI advance past one event (native 0FE8:7CB6 via 71BD; AL, CX used). */
gv_adv:
    fcall 0x0fe8, F_ADV
    ret

/* ES:SI = [DS:1D0E], skipping the bar marker of Now's bar. */
gv_after:
    les si, [D_AFTER]
gv_skipc0:                               /* grid03: same from any ES:SI */
    cmp byte ptr es:[si], 0xc0
    jne .Laf_out
    mov ax, es:[si + 1]
    cmp ax, [D_BAR]
    jne .Laf_out
    call gv_adv
.Laf_out:
    ret

/* Pad notes of the current bank -> V_ROWNOTE[16] ([far 0000:00F0] + (r | DS:0D36)). */
gv_rows:
    push es
    xor ax, ax
    mov es, ax
    les si, es:[0x00f0]
    xor cx, cx
.Lro_loop:
    mov bl, cl
    or bl, [D_BANK]
    xor bh, bh
    mov al, es:[bx + si]
    mov bx, cx
    mov cs:[bx + V_ROWNOTE], al
    inc cx
    cmp cx, 16
    jb .Lro_loop
    pop es
    ret

/* AL note -> AH row 0..15 (first pad) or FF. */
gv_rowof:
    push bx
    xor bx, bx
.Lrw_loop:
    cmp cs:[bx + V_ROWNOTE], al
    je .Lrw_found
    inc bx
    cmp bx, 16
    jb .Lrw_loop
    mov ah, 0xff
    pop bx
    ret
.Lrw_found:
    mov ah, bl
    pop bx
    ret

/* Notes of the current track in the cursor column [Now, Now + step) ->
   V_COL list (pointers valid until the gap moves); resolves the selection. */
gv_colscan:
    call gv_rows
    call gv_step
    mov byte ptr cs:[V_NCOL], 0
    mov dx, [D_TICK]
    add dx, cs:[V_STEP]                  /* column end */
    mov di, V_COL
    call gv_after
.Lcs_loop:
    mov al, es:[si]
    cmp al, 0xff
    je .Lcs_done
    cmp al, 0xc0
    je .Lcs_done
    mov cx, es:[si + 1]
    and cx, 0x7ff
    cmp cx, dx
    jae .Lcs_done
    test byte ptr es:[si + 5], 0x80      /* deleted */
    jnz .Lcs_next
    test al, 0xc0                        /* prefixes and other events: skipped */
    jnz .Lcs_next
    and al, 0x3f
    cmp al, [D_TRACK]
    jne .Lcs_next
    cmp byte ptr cs:[V_NCOL], MAXCOL
    jae .Lcs_next
    mov cs:[di], si
    mov cs:[di + 2], es
    mov cs:[di + 4], cx
    call gv_row                          /* grid10: AL note, AH row (pads or 16 LEVELS) */
    mov cs:[di + 6], ax
    push dx
    push di
    call gv_prefix                       /* grid10: DX:DI = NOTE VAR / REG prefix of the note */
    mov ax, di
    pop di
    jnc .Lcs_pf
    xor ax, ax
    xor dx, dx                           /* segment 0 = no prefix */
.Lcs_pf:
    mov cs:[di + 8], ax
    mov cs:[di + 10], dx
    pop dx
    add di, COLSZ
    inc byte ptr cs:[V_NCOL]
.Lcs_next:
    call gv_adv
    jmp .Lcs_loop
.Lcs_done:
    mov byte ptr cs:[V_SELIDX], 0xff
    cmp byte ptr cs:[V_HASSEL], 0
    je .Lcs_out
    xor cx, cx
    mov di, V_COL
.Lcs_sel:
    cmp cl, cs:[V_NCOL]
    jae .Lcs_lost
    mov ax, cs:[di + 4]
    cmp ax, cs:[V_SELTICK]
    jne .Lcs_sel_next
    mov ax, cs:[di + 6]                  /* grid10: note and row */
    cmp ax, cs:[V_SELNOTE]
    jne .Lcs_sel_next
    mov cs:[V_SELIDX], cl
    ret
.Lcs_sel_next:
    add di, COLSZ
    inc cx
    jmp .Lcs_sel
.Lcs_lost:
    mov byte ptr cs:[V_HASSEL], 0
    call gv_moveoff
.Lcs_out:
    ret

/* BX = V_COL entry -> ES:SI = first record of the event (its NOTE VAR / REG
   prefix when it has one), CX = 6 or 12 bytes (grid10). */
gv_grp:
    les si, cs:[bx]
    mov cx, 6
    cmp word ptr cs:[bx + 10], 0
    je .Lgp_out
    les si, cs:[bx + 8]
    mov cl, 12
.Lgp_out:
    ret

/* Delete the event group ES:SI, CX bytes (gv_grp) of the cursor column:
   bytes saved to V_MBUF (V_MSIZE = CX), locate to its tick if it is not at
   Now, found again (same CX bytes), 0:9CD5 on the group start (a prefix
   also flags its note) + 0:9D43, locate back to the column start. */
gv_kill:
    mov cs:[V_MSIZE], cx
    push ds
    push es
    pop ds
    push cs
    pop es
    mov di, V_MBUF
    cld
    rep movsb
    pop ds
    mov ax, [D_TICK]
    mov cs:[V_KCOL], ax
    mov cx, cs:[V_MBUF + 1]
    and cx, 0x7ff
    mov cs:[V_KTICK], cx
    mov byte ptr cs:[V_KFOUND], 0
    cmp cx, ax
    je .Lki_find
    mov ax, [D_BAR]
    fcall 0x0fe8, F_LOCATE
.Lki_find:
    call gv_after
.Lki_loop:
    mov al, es:[si]
    cmp al, 0xff
    je .Lki_back
    cmp al, 0xc0
    je .Lki_back
    mov cx, es:[si + 1]
    and cx, 0x7ff
    cmp cx, cs:[V_KTICK]
    ja .Lki_back
    jb .Lki_next
    push si
    push ds
    mov di, si
    push cs
    pop ds
    mov si, V_MBUF
    mov cx, [V_MSIZE]
    repe cmpsb
    pop ds
    pop si
    je .Lki_found
.Lki_next:
    call gv_adv
    jmp .Lki_loop
.Lki_found:
    nearcall N_FLAG_DEL                  /* +5 bit 7, NOTE VAR pair, DS:0B1D = 1 */
    nearcall N_DROP                      /* gap over Now: dropped */
    inc word ptr cs:[V_KILLS]
    mov byte ptr cs:[V_KFOUND], 1
.Lki_back:
    mov cx, cs:[V_KCOL]
    cmp cx, [D_TICK]
    je .Lki_out
    mov ax, [D_BAR]
    fcall 0x0fe8, F_LOCATE
.Lki_out:
    ret

/* Move mode, DL 0 left / 1 right: the selected event (with its prefix) one
   column; the offset to the swung column position is kept (grid09; clamped
   to the target column and the bar).  Logic
   of step_move sm_doit: memory test, copy, native delete, locate, native
   hole 0:A045, bytes written back with the new tick. */
gv_moveby:
    push dx
    call gv_selcheck
    call gv_colscan
    pop dx
    mov al, cs:[V_SELIDX]
    cmp al, 0xff
    je .Lmb_out
    xor ah, ah
    mov bl, COLSZ
    mul bl
    add ax, V_COL
    push ax
    call gv_neighbor                     /* AX bar, CX column start */
    pop bx
    jc .Lmb_none
    mov cs:[V_NBAR], ax
    mov cs:[V_TBAR], ax                  /* grid06: note target bar = cursor bar */
    mov cs:[V_NCS], cx
    /* grid09: target = swung target column + (note tick - swung source column),
       clamped to the target column and the bar (no swing: as grid08) */
    push bx
    call gv_swing                        /* CX = swung target column */
    push cx
    mov ax, [D_BAR]
    mov cx, [D_TICK]
    call gv_swing                        /* CX = swung source column (Now) */
    pop dx
    pop bx
    push bx
    mov ax, cs:[bx + 4]
    sub ax, cx                           /* offset to the swung source (signed) */
    add dx, ax                           /* target tick */
    mov ax, cs:[V_NBAR]
    call gv_blen_ax                      /* BX = bar length */
    mov cx, cs:[V_NCS]
    add cx, cs:[V_STEP]                  /* column end */
    cmp cx, bx
    jbe .Lmb_end
    mov cx, bx
.Lmb_end:
    dec cx                               /* last tick of the column in the bar */
    cmp dx, cx
    jle .Lmb_lo
    mov dx, cx
.Lmb_lo:
    cmp dx, cs:[V_NCS]
    jge .Lmb_tick
    mov dx, cs:[V_NCS]
.Lmb_tick:
    pop bx
    mov cs:[V_NTICK], dx
/* grid06: BX = V_COL entry: the note (with its prefix) to (V_TBAR, V_NTICK),
   then the cursor to (V_NBAR, V_NCS), selection = the moved note.  Used by
   MOVE (gv_moveby) and NUDGE (gv_ndo). */
gv_reloc:
    call gv_grp                          /* grid10: ES:SI group, CX = 6 / 12 */
    /* same test as 0:A0CD with 2 extra paragraphs, before any change */
    mov dx, cx
    shr dx, 4
    add dx, 3
    add dx, [D_GAP_SEG]
    mov ax, [D_AFTER + 2]
    sub ax, dx
    jb .Lmb_nomem
    cmp ax, [D_RESERVE]
    jae .Lmb_room
.Lmb_nomem:
    mov byte ptr cs:[V_LAST], 3
    ret
.Lmb_room:
    call gv_kill                         /* group -> V_MBUF / V_MSIZE, deleted */
    cmp byte ptr cs:[V_KFOUND], 0
    je .Lmb_none                         /* not found again: nothing inserted */
    mov ax, cs:[V_TBAR]
    mov cx, cs:[V_NTICK]
    fcall 0x0fe8, F_LOCATE
    mov bx, cs:[V_MSIZE]
    nearcall N_INSERT                    /* ES:DI = hole after the events at Now */
    push ds
    push cs
    pop ds
    mov si, V_MBUF
    mov cx, cs:[V_MSIZE]
    push di
    cld
    rep movsb
    pop di
    pop ds
    mov cx, cs:[V_NTICK]
    mov ax, es:[di + 1]
    and ax, 0xf800
    or ax, cx
    mov es:[di + 1], ax
    cmp word ptr cs:[V_MSIZE], 12
    jne .Lmb_written
    mov ax, es:[di + 7]                  /* the note after its prefix */
    and ax, 0xf800
    or ax, cx
    mov es:[di + 7], ax
.Lmb_written:
    mov byte ptr [D_MODIFIED], 1
    mov ax, [D_BAR]
    mov [D_SCANBAR], ax
    mov ax, cs:[V_NBAR]
    mov cx, cs:[V_NCS]
    fcall 0x0fe8, F_LOCATE               /* cursor follows */
    mov ax, cs:[V_NTICK]
    mov cs:[V_SELTICK], ax
    mov ax, [D_BAR]
    mov cs:[V_SELBAR], ax
    mov ax, [D_TICK]
    mov cs:[V_SELCS], ax
    inc word ptr cs:[V_MOVES]
    mov byte ptr cs:[V_LAST], 1
.Lmb_out:
    ret
.Lmb_none:
    mov byte ptr cs:[V_LAST], 2
    ret

/* ===== redraw slot 0E44 (main loop when DS:0B12), DS=1F31 ===== */
gv_redraw:
    cmp byte ptr cs:[V_PLAY], 0
    jne .Lrd_clear
    call gv_selcheck
.Lrd_clear:
    int 0x2b
    .byte 0x88                           /* clear rows 0..50 of the 3 planes */
    int 0x2b
    .byte 0x04                           /* main plane */
    call gv_geom
    call gv_rows
    cmp byte ptr cs:[V_PLAY], 0
    jne .Lrd_play
    call gv_cells
    call gv_colscan
    cmp byte ptr cs:[V_SELIDX], 0xff     /* grid06: steps in the column -> one selected */
    jne .Lrd_lab
    mov dl, 1
    mov bp, 0xffff
    call gv_pick
.Lrd_lab:
    call gv_lab45
    jmp .Lrd_draw
.Lrd_play:
    call gv_pcells                       /* grid03: bar of the play position */
.Lrd_draw:
    call gv_dots
    call gv_drawcells
    call gv_cursor
    call gv_panel
    retf

/* Geometry: step, bar length, columns, visible columns NVIS (all columns
   of the bar, or a 64-column window that follows the cursor), cursor
   column.  grid06: the column x comes from gv_x (constant grid width). */
gv_geom:
    call gv_step
    mov ax, [D_BAR]
    call gv_blen_ax
    mov cs:[V_BLEN], bx
    mov ax, bx
    add ax, cs:[V_STEP]
    dec ax
    xor dx, dx
    div word ptr cs:[V_STEP]
    mov cs:[V_NCOLS], ax
    mov cx, ax
    cmp cx, MAXVIS
    jbe .Lge_fit
    mov cx, MAXVIS
.Lge_fit:
    mov cs:[V_NVIS], cx
    mov ax, [D_TICK]
    xor dx, dx
    div word ptr cs:[V_STEP]
    mov dx, cs:[V_NCOLS]
    dec dx
    cmp ax, dx
    jbe .Lge_cc
    mov ax, dx
.Lge_cc:
    mov cs:[V_CC], ax
    mov bx, cs:[V_WS]
    cmp ax, bx
    jae .Lge_w1
    mov bx, ax
.Lge_w1:
    mov dx, bx
    add dx, cx
    cmp ax, dx
    jb .Lge_w2
    mov bx, ax
    sub bx, cx
    inc bx
.Lge_w2:
    mov dx, cs:[V_NCOLS]
    sub dx, cx
    cmp bx, dx
    jbe .Lge_w3
    mov bx, dx
.Lge_w3:
    mov cs:[V_WS], bx
    ret

/* Cells (tick, note, row) of the current track in the bar of Now.  Before Now
   (needs locate to the bar start and back) the list is cached per
   (bar, column start, track, 16 LEVELS) and not rebuilt while the native step edit is
   busy; from Now to the bar end it is read every time. */
gv_cells:
    mov ax, [D_BAR]
    mov cx, [D_TICK]
    mov dl, [D_TRACK]
    mov dh, [D_LEVELS]                   /* grid10: rows depend on 16 LEVELS */
    cmp ax, cs:[V_CBAR]
    jne .Lce_new
    cmp cx, cs:[V_CTICK]
    jne .Lce_new
    cmp dl, cs:[V_CTRK]
    jne .Lce_new
    cmp dh, cs:[V_CLV]
    je .Lce_after
.Lce_new:
    mov word ptr cs:[V_NA], 0
    mov word ptr cs:[V_NC], 0
    jcxz .Lce_key
    call gv_busy
    jc .Lce_nokey
    push ax
    push cx
    xor cx, cx
    fcall 0x0fe8, F_LOCATE               /* bar start */
    pop bx
    push bx
    call gv_scan                         /* ticks < BX */
    pop cx
    pop ax
    fcall 0x0fe8, F_LOCATE               /* back to the column */
    mov ax, cs:[V_NC]
    mov cs:[V_NA], ax
.Lce_key:
    mov ax, [D_BAR]
    mov cs:[V_CBAR], ax
    mov ax, [D_TICK]
    mov cs:[V_CTICK], ax
    mov al, [D_TRACK]
    mov cs:[V_CTRK], al
    mov al, [D_LEVELS]
    mov cs:[V_CLV], al
    jmp .Lce_after
.Lce_nokey:
    mov word ptr cs:[V_CBAR], 0xffff
.Lce_after:
    mov ax, cs:[V_NA]
    mov cs:[V_NC], ax
    mov bx, 0xffff
    jmp gv_scan

/* Append notes of the current track from [1D0E] (own bar marker skipped)
   with tick < BX to V_CELLS. */
gv_scan:
    call gv_after
gv_scanloop:                             /* grid03: same from any ES:SI */
.Lsa_loop:
    mov al, es:[si]
    cmp al, 0xff
    je .Lsa_out
    cmp al, 0xc0
    je .Lsa_out
    mov cx, es:[si + 1]
    and cx, 0x7ff
    cmp cx, bx
    jae .Lsa_out
    call gv_put
    jc .Lsa_out
    call gv_adv
    jmp .Lsa_loop
.Lsa_out:
    ret

/* Record ES:SI (AL = byte 0, CX = tick): a note of the current track that is
   not deleted -> V_CELLS.  CF = list full.  DI used. */
gv_put:
    test byte ptr es:[si + 5], 0x80
    jnz .Lpu_ok
    test al, 0xc0
    jnz .Lpu_ok
    and al, 0x3f
    cmp al, [D_TRACK]
    jne .Lpu_ok
    mov di, cs:[V_NC]
    cmp di, MAXCELLS
    jae .Lpu_full
    shl di, 2
    mov cs:[di + V_CELLS], cx
    call gv_row                          /* grid10: AL note, AH row */
    mov cs:[di + V_CELLS + 2], ax
    inc word ptr cs:[V_NC]
.Lpu_ok:
    clc
    ret
.Lpu_full:
    stc
    ret

/* Column starts: one dot per row, beats two dots (direct writes to DD90). */
gv_dots:
    xor bp, bp                           /* visible column index */
.Ldo_col:
    cmp bp, cs:[V_NVIS]                  /* grid06: the bar end is the screen edge (x 248) */
    jae .Ldo_out
    mov ax, bp
    call gv_x
    mov bx, ax                           /* x */
    mov ax, bp
    add ax, cs:[V_WS]
    mul word ptr cs:[V_STEP]             /* tick of the column */
    mov cl, [D_TPB]
    or cl, cl
    jnz .Ldo_tpb
    mov cl, 96
.Ldo_tpb:
    xor ch, ch
    xor dx, dx
    div cx
    mov ah, dl                           /* 0 = beat */
    mov cl, bl
    and cl, 7
    mov al, 0x80
    shr al, cl
    mov di, bx
    shr di, 3
    add di, PLANE + 32 * GY
    mov cx, 16
.Ldo_row:
    or [di], al
    or ah, ah
    jnz .Ldo_one
    or [di + 32], al
.Ldo_one:
    add di, 96
    loop .Ldo_row
    inc bp
    jmp .Ldo_col
.Ldo_out:
    ret

code_end:
/* RAM patch at EXE main:84A9 (call 8366; jne 84AF -> jmp far gv_shift) */
patch_bytes:
    .byte 0xea
    .word gv_shift - module_start, MODULE_CS
region_a_end:
.org CHECKS_OFF, 0
/* Exact EXE bytes verified before the hook is written: {segment, offset,
   length, bytes}; checks.inc is generated by the builder from the runtime
   image after the earlier boot installers (step_move's 84E2 hook included). */
checks:
/* original bytes omitted: the installer verifies the user's own file; they are not reproduced here */

/* ======== MPC2000XL (OS 1.20) ======== */
/* xl_grid_view: assembly unit 113. */
.if MOD_UNIT == 113
/* ---- grid.S ---- */
/* MPC2000XL (OS 1.20) MODS 2.0 - module grid08 ("GRID VIEW v2").
 *
 * grid08 = grid07 + REGIONS / 16 LEVELS (works with and without the REGIONS module; no REGIONS byte
 * and no REGIONS address is used, only the ring entry and event formats):
 *   - pad ring entry: REGIONS (ring_producer 0000:0CFB, kind 4 from pad_transform 0000:0D7E) marks a
 *     REG entry with velocity bit 7 and kind bits 0, value = region 0-15. grid_pad turns it into the
 *     event form of the REGIONS realtime record path (record_pack at 0000:6550): kind 3, value 112 +
 *     region; a release is velocity 0 in bits 0-6 (the REG release carries bit 7). Without REGIONS bit
 *     7 is never set (native velocity 1..127), so nothing changes
 *   - evkey (part H): 16 LEVELS with the REGIONS parameter (0FE7:04D9 = 2): rows = REG 1-16 of the
 *     source note (kind 3, value 112-127); native parameters: REG events are not levels
 *   - frame 3 with 16 LEVELS on: "R05 V127" (REGIONS parameter) or "L05 V127" (native level)
 *   - INT A4 (0000:4249) is hooked by the runtime at 0000:424A (REGIONS editor_ui_reset): it only acts
 *     while REGION EDIT is open (editor_active), never inside GRID; GRID itself is unchanged there
 *
 * grid07 = grid06 + swing (native TIMING CORRECT swing, settings+12h = swing - 50, 0..25):
 *   - swung time of a column = the time the native step routines 0000:7F0F / 7F78 land on:
 *     their swing shift 0000:7F37 (with the swing mod: an odd TC step of the bar is moved by
 *     (max[TC] * settings+12h + 12) / 25 ticks, max = 0FE7:483A: 24 for 1/8, 12 for 1/16,
 *     0 for the other TC) is called with Now = column start (subroutine swing, DS = 0FE7,
 *     interrupts off like 0000:759C inside INT 82); no own rounding
 *   - pad insert: Now = swung time of the cursor column, INT 82, the 8 bytes with time = Now,
 *     then Now = column start again (only when it moved); the release finds the note at that
 *     time (g_pnow). The column-wide toggle removal is unchanged
 *   - MOVE (LEFT / RIGHT): new time = swung time of the target column + (event time - swung
 *     time of the source column), below 0 -> 0, at / past the sequence end: no move
 *   - NUDGE (absolute ticks), drawing, Auto step (next column start) unchanged
 *   - cur does not forget held pads any more (only locate does): Now rests at the column start
 *   - one segment MOD_CS = 7410h with the new part H in HPF-owned bytes 0x741B0-0x745CB (the
 *     installer must exclude hpf as well); 0000:7418 and 0000:7F37 through one bridge n0000
 *
 * grid06 = grid05 + F3 DELETE label only with a selection.
 * grid05 = grid04 + the left panel of the Classic classic_grid07:
 *   - no mode words (GRID / MOVE / PLAY / REC / ODUB); MOVE mode = inverse F4 label
 *     (INT 90 op 25, style 2)
 *   - three frames with shared lines in x 0..54 (x 55 free, grid x 56..247 unchanged):
 *     1 bar.beat.tick (ink x 2..52, 2 px before and after each dot), 2 "TC" / native TC
 *     name (2275:0F32, 7 characters) / "Tr:NN" + pad bank letter + "+" (notes outside the
 *     rows in view), 3 the selected step "N" note "V" velocity (empty without a selection)
 *   - count-in (REC / OVER DUB + PLAY, Count ON): checked in the emulator on grid04 - the
 *     XL count-in runs in the sequencer (0FE7:4371 = 9) while the UI loop and GRID play
 *     mode keep running; no native LCD write outside grid_draw, so nothing was changed
 *   - slimmer code: shared n267b (near calls into 267B), cnum (character + number), the
 *     own TC / mode name table and draw_name removed (native TC names)
 *
 * grid01 (edit mode) + play mode + track window (grid02), soft key labels kept in
 * play mode (grid03), and grid04:
 *   - constant grid width: always 192 px (x 56..247); column i of a bar with n <= 64
 *     columns spans [56 + i*192/n, 56 + (i+1)*192/n) (integer), more than 64 columns:
 *     64-column pages of 3 px that follow the cursor; left panel x 0..54 (grid05: frames)
 *   - automatic selection: in edit mode the cursor column always has its lowest occupied
 *     row selected when the previous selection is not in it (UP / DOWN cycle as before)
 *   - F4 MOVE and F5 NUDGE labels and keys only while a step is selected
 *   - F5 NUDGE window: -50..+50 ticks, DO IT moves the selected note (step_move mechanics)
 *
 * STEP edit screen (267B, DS 2275): SHIFT+F6 opens GRID, a second view of the
 * STEP screen in the style of the MPC2500 Grid Edit.
 *
 * EDIT MODE (as grid01; 0FE7:436E = 0, STEP context 2275:0F2F = 1)
 *   left panel   x 0..54, three frames (grid05): bar.beat.tick of the cursor; TC, track,
 *                bank (+ = notes of the track outside the rows in view); selected step
 *   grid         x 56..247 (always 192 px), 16 rows x 3 px (pad 1 at the bottom, pad 16
 *                at the top), one column per TC step of the current bar (TC OFF = 1/16);
 *                a bar with more than 64 columns is shown in 64-column pages (3 px)
 *                that follow the cursor. Column ticks under the grid, beats 2 px.
 *   cursor       column = Now, always snapped to the column start (INT 87 BL=0A)
 *   LEFT/RIGHT   one column (crosses bars); UP/DOWN select an existing event of
 *                the current track in the cursor column (cycle by row)
 *   pads         press: an event with the same key (note; with 16 LEVELS the level)
 *                on the current track in the column -> deleted (its release is
 *                ignored); otherwise inserted like the native Insert Event (locate,
 *                INT 82, 8 bytes). Release: length AS PLAYED or TC%, Auto step.
 *   F1 TC        next native TC index (settings+07), recomputed by INT AC
 *   F2 TRACK     window "Track": Track:NN-name (native 267B:1872), DATA / digits +
 *                ENTER (native INT 7E, 1..64), F4 CANCEL, F5 DO IT, OPEN WINDOW =
 *                cancel, MAIN = native STEP exit. DO IT = the native track select
 *                (2275:0712 = track, INT FB, INT AC as MAIN's track field / refresh)
 *   F3 DELETE    deletes the selected event
 *   F4 MOVE      MOVE on/off (LEFT/RIGHT move the selected event); F4 or ENTER ends
 *                (label and key only while a step is selected)
 *   F5 NUDGE     window "Nudge" (only while a step is selected): -50..+50 ticks, 0 at
 *                every open; DATA, digits + ENTER (magnitude, sign of the value before);
 *                F4 CANCEL, F5 DO IT, OPEN WINDOW = cancel, MAIN = native STEP exit.
 *                DO IT: the selected note at time + N (clamped to 0 .. length-1), all
 *                its data kept (INT 78, INT 87/0A, INT 82, 8 bytes), Now = cursor column
 *   F6 STEP      back to the native STEP screen
 *   MAIN         native (slot E4h -> 267B:703F)
 *   REC, OVER DUB, PLAY, PLAY START: the native STEP transport bindings
 *                267B:7061 / 706B / 707F / 7089 (= 703F STEP exit: 955B, INT D6,
 *                MAIN init 007A; then 9659 / 9665 / 9679 / 9685: INT 70, MAIN init,
 *                MAIN transport 99B1 / 9A6E / 9860 / 9711), then PLAY MODE instead of
 *                the MAIN screen. STOP: nothing (stopped already).
 *
 * PLAY MODE (STEP context left like natively, screen stays GRID)
 *   Same layout; shows the bar of Now on the current track, the column of Now as
 *   the XOR playhead, Now as bar.beat.tick (grid05: no PLAY / REC / ODUB word).
 *   Every key slot 0-47 is cleared by INT A4 (F keys, cursors, DATA, pads: no GRID
 *   action; pads are native: sound, and real-time recording by the sequencer when
 *   armed, slot CC unbound and 436E = 0 as in MAIN). BANK A-D native, MAIN native
 *   (playback continues, GRID ends). The transport slots 13E-156, the poll slot
 *   15C and the REC / OVER DUB release slots are wrapped: the native handler bound
 *   there (MAIN's own, from 95DD / 9747 / 99B1 / 9A6E) runs first, then the module
 *   re-wraps whatever the native code bound and checks the transport:
 *     playing or armed (INT 88 AL != 0 or 0FE7:4372 != 0): stay, redraw when the
 *       bar, the playhead column or the gap size (= event count) changed
 *       (checked at most every 40 ms of the 1 ms counter 0FE7:0B8A, INT 77);
 *     stopped and not armed (STOP 98CE, auto stop in 9B1B, REC release 9A08):
 *       Now = cursor time from before the transport key (INT 87/0A), native STEP
 *       entry 267B:6F76 (0F2F = 1, ...), then the GRID edit bindings (436E = 0).
 *
 * Entry (checked by build.py against 1.20 and the base):
 *  267B:7020 (8 B) in the STEP key bindings 267B:6F9F:
 *            INT 96 84h->267B:723E  ->  CALL FAR grid_bind + 3 NOP
 *
 * Memory (grid07/grid08: CS = MOD_CS = 7410h, one segment, 5 parts, gaps not written; C1/C2/A/B are
 * the areas of grid03-grid06, IP + 2400h):
 *   part H  IP 00B0-04CB = BIN 0x741B0-0x745CB (HPF block of the package; 0x745CC = HPF stub
 *           rule, left out)
 *   part C1 IP 243B-258D = BIN 0x7653B-0x7668D (INPUT THRU block of the package)
 *   part C2 IP 258F-2789 = BIN 0x7668F-0x76889 (INPUT THRU block; 0x7668E = runtime
 *           stub, 0x7688A-0x7688D = read by the HANG watchdog: both left out)
 *   part A  IP 2CE4-2EFF = BIN 0x76DE4-0x76FFF (free in the whole package)
 *   part B  IP 3520-3CDF = BIN 0x77620-0x77DDF (Sampling Mode block)
 *   state   IP 4E30-4F97 = RAM 0x78F30-0x79097 (mod RAM, not zeroed at boot:
 *           every field is written before it is read; g_map now 64 words)
 *
 * Convention: every GRID key handler is bound with DS = CS (state without
 * segment prefix); grid_bind, grid_open and grid_reopen run with DS = 2275.
 *
 * Native routines used (MPC2000XL OS 1.20), besides those of grid01:
 *  267B:7061/706B/707F/7089 (far) STEP transport, 267B:6F76 (far) STEP entry,
 *  267B:1872 (near) track number + name, INT 7E numeric field (SI var, CX seg,
 *  BL min, DX max, CS:DI callback), INT B0 field highlight, INT FB / INT AC track
 *  select, INT 88 transport state, INT 77 ms counter, key slot table 0FE7:3046
 *  (press) / 0FE7:31A8 (release), entries {ip, cs, ds}, BX = entry at the call.
 *  grid04: 0000:7418 (near, DS = 0FE7) TC% release length, called through the RETF at
 *  0000:4535; 0FE7:3740 INT 7E digit accumulator (FFFF written as "no digits" mark);
 *  INT 90 op 4 (character) / op 9 (number, zero-padded).
 *  grid05: INT 90 op 5 on the native TC names 2275:0F32 (7 x 7 characters), op 8 (number,
 *  leading spaces), op 25 (soft key label AL, style AH, text DX:SI); 267B:192D no longer used.
 *  grid07: 0000:7F37 (near, DS = 0FE7) swing shift of the step routines 7F0F / 7F78 (INT 86,
 *  0FE7:4856, settings+07 / +12h, table 0FE7:483A, 0000:759C locate + 0000:7742), called
 *  through the RETF at 0000:4535 like 0000:7418.
 *
 * 8086/80186 instructions only.
 */
.intel_syntax noprefix
.code16
.arch i186
.text
.global module_start,part_h,part_h_end,part_c1,part_c1_end,part_c2,part_c2_end,part_a,part_a_end,part_b,part_b_end,code_end
.global swing,n0000,move_sw,rloc,lv_lbl
.global grid_bind,grid_open,grid_reopen,grid_draw,grid_left,grid_right,grid_up,grid_down
.global grid_pad,pad_release,held_add,grid_tc,grid_delete,grid_move,grid_enter,grid_step
.global move_step,sel_cycle,tpos,minw1,cur,locate,held_clear,next_col,prev_col,lt_len
.global rowkeys,evkey,rec_key,fwd_scan,fwd_adv,bwd_scan,bwd_dec,scan_map,map_hit
.global col_find,sel_find,rect,bindtab,snap
.global gt_rec,gt_odub,gt_play,gt_start,gt_stop,gt_go,view_enter,wrap,gp_sync,gp_edit
.global gp_wrap,gp_unwrap,grid_trk,win_draw,win_close,win_doit
.global tab_edit,tab_edit_end,tab_win,tab_win_end,tab_nud,tab_nud_end
.global win_open,win_hl,win_keys,grid_nud,nud_draw,nud_cb,nud_doit
.global es_seq,es_sqs,col_x,col_xw,cnum,n267b,clamp,held_key,gd_ret,s_move

.equ STEP_CS,0x267b
.equ STEP_DS,0x2275
.equ SEQ_DS,0x0fe7
.equ NATIVE_RETF,0x18dc
.equ STEP_ENTRY,0x6f76
.equ STEP_BIND,0x6f9f
.equ STEP_EXIT,0x703f
.equ T_REC,0x7061
.equ T_ODUB,0x706b
.equ T_PLAY,0x707f
.equ T_START,0x7089
.equ MEMCHECK,0x9b4e
.equ TC_PCT,0x7418              /* 0000: near, TC% release length */
.equ SW_SHIFT,0x7f37            /* 0000: near, swing shift of the step routines 7F0F / 7F78 */
.equ SEG0_RETF,0x4535           /* 0000: RETF (end of the INT 7E wheel handler) */
.equ DRAW_TRACK,0x1872
.equ PLANE,0x57a2
.equ KEYS,0x3046                /* 0FE7: press slot table, 6 B per slot */
.equ RELS,0x31a8                /* 0FE7: release slot table */
.equ W_P0,KEYS+0x13e            /* 13E REC .. 156 PLAY START, 15C poll: 0x3184-0x31A7 */
.equ W_P1,KEYS+0x162
.equ W_R0,RELS+0x13e            /* REC / OVER DUB release: 0x32E6-0x32F1 */
.equ W_R1,RELS+0x14a
.equ GX,56                      /* first grid pixel column */
.equ GWIDTH,192                 /* grid pixels 56..247, always */
.equ GMAXCOL,64                 /* columns at 3 px (page) */
.equ FR_X1,54                   /* left panel frames x 0..54 (x 55 free, grid from x 56) */
.equ FR_Y1,10                   /* frame lines y 0, 10, 36, 46 */
.equ FR_Y2,36
.equ FR_Y3,46
.equ TX,2                       /* text x inside the frames (1 px margin) */
.equ Y_POS,2                    /* frame 1: bar.beat.tick */
.equ Y_TC,12                    /* frame 2: "TC", TC name, "Tr:NN" bank + */
.equ Y_TCN,20
.equ Y_TR,28
.equ X_TRN,20
.equ X_BANK,38
.equ X_OFF,47
.equ Y_STEP,38                  /* frame 3: "N" note, "V" velocity */
.equ X_VEL,28
.equ TC_NAMES,0x0f32            /* 2275: native TC names, 7 x 7 characters (count 7 at 0F31, STEP "Timing:" field) */
.equ ROW0_Y,46                  /* y of row 0 (pad 1); row r at 46-3r */
.equ WIN_X,0x44                 /* track window value x */
.equ WIN_Y,0x14
.equ POLL_MS,40
.equ PART_H,0x00b0              /* = BIN 0x741B0 (grid07, HPF block) */
.equ PART_C1,0x243b             /* = BIN 0x7653B */
.equ PART_C2,0x258f             /* = BIN 0x7668F */
.equ PART_A,0x2ce4              /* = BIN 0x76DE4 */
.equ PART_B,0x3520              /* = BIN 0x77620 */

/* state in mod RAM (absolute IP in MOD_CS = 7410h) */
.equ STATE,0x4e30
.equ g_w0,STATE+0x00            /* dword start of the cursor bar */
.equ g_cs,STATE+0x04            /* dword cursor column start */
.equ g_ce,STATE+0x08            /* dword cursor column end (= next column start) */
.equ g_A,STATE+0x0c             /* dword scan bound low */
.equ g_B,STATE+0x10             /* dword scan bound high (exclusive) */
.equ g_nt,STATE+0x14            /* dword MOVE: new event time */
.equ g_dst,STATE+0x18           /* dword MOVE: new column start */
.equ g_evp,STATE+0x1c           /* far ptr MOVE: event */
.equ g_ev,STATE+0x20            /* 8 B MOVE: event copy */
.equ g_blen,STATE+0x28          /* word bar length */
.equ g_col,STATE+0x2a           /* word cursor column */
.equ g_ncol,STATE+0x2c          /* word columns of the bar */
.equ g_tc,STATE+0x2e            /* word ticks per column */
.equ g_bar,STATE+0x30           /* word bar (INT BE) */
.equ g_bt,STATE+0x32            /* word beat/tick (INT BE) */
.equ g_t0,STATE+0x34            /* word hold counter at the last press */
.equ g_pax,STATE+0x36           /* word ring entry AX (note, pad|bank|kind<<6) */
.equ g_pcx,STATE+0x38           /* word ring entry CX (velocity, value) */
.equ g_first,STATE+0x3a         /* word first visible column */
.equ g_vis,STATE+0x3c           /* word visible columns */
.equ g_mofs,STATE+0x3e          /* word MOVE: offset of the event in its column */
.equ g_play,STATE+0x40          /* byte 1 = play mode (g_play, g_sel, g_mode adjacent) */
.equ g_sel,STATE+0x41           /* byte selected row 0-15, FF none */
.equ g_mode,STATE+0x42          /* byte 1 = MOVE */
.equ g_off,STATE+0x43           /* byte notes of the track outside the rows in view */
.equ g_trk,STATE+0x44           /* byte current track (0FE7:4854) */
.equ g_k,STATE+0x45             /* byte key searched by col_find */
.equ g_dir,STATE+0x46           /* byte MOVE direction (0 left, 1 right, 2 nudge) */
.equ g_w,STATE+0x47             /* byte columns per 192 px (bar columns, or 64 for a page) */
.equ g_seq,STATE+0x48           /* word sequence segment (0FE7:430A) */
.equ g_tpb,STATE+0x4a           /* word ticks per beat */
.equ g_held,STATE+0x4c          /* 8 x {word key, byte flag 1 inserted / 2 deleted} */
.equ g_rk,STATE+0x64            /* 16 B row keys */
.equ g_map,STATE+0x74           /* 64 words: row bits per visible column */
.equ g_ret,STATE+0xf4           /* dword cursor time before the transport key */
.equ g_far,STATE+0xf8           /* far ptr: native call target */
.equ g_snap,STATE+0xfc          /* 12 B copy of 0FE7:4334-433F (after ptr, 4338, before ptr) */
.equ g_vgap,STATE+0x108         /* word gap size signature at the last scan */
.equ g_vbar,STATE+0x10a         /* word bar at the last draw */
.equ g_vcol,STATE+0x10c         /* word column at the last draw */
.equ g_ptime,STATE+0x10e        /* word ms counter at the last play-mode check */
.equ g_trn,STATE+0x110          /* byte track window value 0-63 */
.equ g_nud,STATE+0x111          /* byte nudge window value 0-100 (= ticks + 50) */
.equ g_nprv,STATE+0x112         /* byte nudge value after the last change (sign for digits) */
.equ g_nat,STATE+0x114          /* 8 x 6 B native slot entries (press 13E..15C, release 13E,144) */
.equ g_rsv,STATE+0x144          /* 12 B release entries 13E/144 across INT A4 */
.equ g_src,STATE+0x160          /* dword grid07 MOVE: source column start */
.equ g_pnow,STATE+0x164         /* dword grid07: time of the last pad insert (swung column time) */
.equ STATE_END,STATE+0x168

.macro fc seg,ip
 .byte 0x9a
 .word \ip,\seg
.endm
.macro fj seg,ip
 .byte 0xea
 .word \ip,\seg
.endm
.macro bind key,fn
 int 0x96
 .word \key,\fn-module_start,MOD_CS
.endm
.macro bindn key,ip
 int 0x96
 .word \key,\ip,STEP_CS
.endm
.macro ent key,fn                /* 3 B: slot / 6, handler ip */
 .if (\key) % 6
 .error "slot not a multiple of 6"
 .endif
 .byte (\key)/6
 .word \fn-module_start
.endm

module_start:
 .space PART_H,0                /* IP 0-AF: below the HPF block, not written */

/* ==== part H (grid07/grid08): BIN 0x741B0-0x745CB (HPF block of the package) ============ */
part_h:
/* Now = swung time of the column whose start is Now (DS = CS): the native swing shift 0000:7F37
   of the step routines 7F0F / 7F78 (INT 86: an odd TC step of the bar -> Now + (max[TC] *
   settings+12h + 12) / 25 via 0000:759C + 7742; even step or other TC: Now unchanged). Interrupts
   off around it, as 0000:759C runs inside INT 82. Returns DX:AX = Now. */
swing:
 mov bx,SW_SHIFT
 pushf
 cli
 call n0000
 popf
 int 0x85
 ret
/* near call into segment 0000 with DS = 0FE7 (BX = target): its RET lands on 0000:4535 (RETF),
   which returns here (BP may be changed by the target) */
n0000:
 push ds
 push SEQ_DS
 pop ds
 push cs
 push offset .Ln0_ret-module_start
 push SEG0_RETF
 push 0
 push bx
 retf
.Ln0_ret:
 pop ds
 ret

/* MOVE with LEFT / RIGHT (from move_step: event copied to g_ev, Now = cursor column start g_cs,
   DS = ES = CS): new time = swung time of the target column + (event time - swung time of the
   source column); below 0 -> 0; at / past the sequence end or no target column: no move. */
move_sw:
 mov si,g_cs
 mov di,g_src
 movsw
 movsw                           /* g_src = source column start */
 call swing                      /* Now = swung time of the source column */
 neg ax
 add ax,[g_ev]
 mov [g_mofs],ax                 /* event time - swung time (16 bit, |value| < TC) */
 cmp byte ptr [g_dir],0
 je .Lmv_left
 call next_col
 jmp .Lmv_tgt
.Lmv_left:
 call prev_col
.Lmv_tgt:
 jc .Lmv_back
 mov [g_dst],ax
 mov [g_dst+2],dx
 call rloc                       /* Now = target column start */
 call swing                      /* DX:AX = swung time of the target column */
 push dx
 xchg cx,ax
 mov ax,[g_mofs]
 cwd
 add ax,cx
 pop cx
 adc dx,cx
 jns .Lmv_pos
 xor ax,ax
 cwd
.Lmv_pos:
 call lt_len                     /* CF = 1 at / past the sequence end */
 mov [g_nt],ax
 mov [g_nt+2],dx
.Lmv_back:                       /* CF = 1: no move */
 pushf
 mov ax,[g_src]
 mov dx,[g_src+2]
 call locate                     /* Now = source column start */
 popf
 jc .Lmv_ret
 call cur
 call sel_find                   /* the event again (the locates moved the gap) */
 jc .Lmv_ret
 jmp .Lms_del
.Lmv_ret:
 retf
/* grid07: moved from part B. INT 7E callback (DS = CS) after the DATA wheel or digits + ENTER. Digits: the native
   ENTER stored min(typed,100); when 0FE7:3740 holds the typed value and it matches, the
   value becomes sign(value before) * min(typed,50). */
nud_cb:
 call es_seq
 mov ax,0xffff
 xchg ax,es:[0x3740]
 cmp ax,100
 jbe .Lnc_t
 mov ax,100
.Lnc_t:
 cmp al,[g_nud]
 jne .Lnc_keep
 cmp al,50
 jbe .Lnc_m
 mov al,50
.Lnc_m:
 cmp byte ptr [g_nprv],50
 jae .Lnc_pos
 neg al
.Lnc_pos:
 add al,50
 mov [g_nud],al
.Lnc_keep:
 mov al,[g_nud]
 mov [g_nprv],al
 retf

/* grid08 (moved from part B): AL note, AH kind 0-3, CL velocity, CH value (7 bits each) -> AL key (FF
   none). 16 LEVELS off: the note. On, only the source note 0FE7:04D7:
     REGIONS parameter (0FE7:04D9 = 2, exists only with REGIONS): REG event (kind 3, value 112-127)
       -> region 0-15; any other event: none
     native parameters: a REG event is no level (none); else the level 0-15 whose native table value
       (0000:0D65) matches. ES, SI kept; BX, DX changed. */
evkey:
 push es
 push si
 call es_seq
 cmp byte ptr es:[0x4378],0
 je .Lek_ret
 cmp al,es:[0x4d7]
 jne .Lek_none
 mov dl,es:[0x4d9]
 cmp ah,3
 jne .Lek_nreg
 cmp ch,112
 jb .Lek_nreg
 cmp dl,2                        /* REG event */
 jne .Lek_none
 mov al,ch
 sub al,112
 jmp .Lek_ret
.Lek_nreg:
 cmp dl,2
 je .Lek_none
 mov bx,0x0b65
 mov al,cl
 or dl,dl
 je .Lek_scan
 cmp ah,es:[0x4da]
 jne .Lek_none
 mov al,ch
 mov bx,0x0b55
 cmp byte ptr es:[0x4da],1
 jae .Lek_scan
 mov bl,9
 sub bl,es:[0x4db]
 xor bh,bh
 add bx,0x0b3c
.Lek_scan:
 xor si,si
.Lek_loop:
 cmp al,es:[bx+si]
 je .Lek_hit
 inc si
 cmp si,16
 jb .Lek_loop
.Lek_none:
 mov al,0xff
 jmp .Lek_ret
.Lek_hit:
 mov ax,si
.Lek_ret:
 pop si
 pop es
 ret

/* grid08: frame 3 with 16 LEVELS on (from grid_draw; AX = 'N' + 6 px, DI = note, BX = op 8 / 3 digits):
   AL = 'R' (REGIONS parameter) or 'L', DI = selected row + 1, BX = op 9 / 2 digits (zero-padded) */
lv_lbl:
 call es_seq
 cmp byte ptr es:[0x4378],0
 je .Lll_ret
 mov al,[g_sel]
 cbw
 inc ax
 xchg di,ax
 mov ax,0x0600+0x4c              /* 'L' */
 cmp byte ptr es:[0x4d9],2
 jne .Lll_l
 mov al,0x52                     /* 'R' */
.Lll_l:
 mov bx,0x0209
.Lll_ret:
 ret
part_h_end:

 .space PART_C1-(part_h_end-module_start),0    /* IP 4CC-243A (0x745CC HPF stub rule etc.): not written */

/* ==== part C1: BIN 0x7653B-0x7668D ===================================================== */
part_c1:
/* REC / OVER DUB / PLAY / PLAY START in edit mode (and in the track window):
   the native STEP transport binding, then play mode. */
gt_rec:
 mov ax,T_REC
 jmp gt_go
gt_odub:
 mov ax,T_ODUB
 jmp gt_go
gt_play:
 mov ax,T_PLAY
 jmp gt_go
gt_start:
 mov ax,T_START
gt_go:
 mov [g_far],ax
 mov word ptr [g_far+2],STEP_CS
 int 0x85
 mov [g_ret],ax
 mov [g_ret+2],dx
 push ds
 push STEP_DS
 pop ds
 call dword ptr cs:[g_far]
 pop ds
/* Play mode: INT A4 (keys 0-47, releases, SHIFT) keeps the REC / OVER DUB
   release entries the native code may have bound; refresh = grid_draw. */
view_enter:
 mov byte ptr [g_play],1
 mov word ptr [g_sel],0x00ff     /* g_sel = FF, g_mode = 0 */
 call held_clear
 cld
 push cs
 pop es
 mov di,g_rsv
 push ds
 push SEQ_DS
 pop ds
 mov si,W_R0
 mov cx,6
 rep movsw
 pop ds
 int 0xa4                        /* changes AX, BX, CX, DI, ES (and INT 96: SI, DX) */
 call es_seq
 mov si,g_rsv
 mov di,W_R0
 mov cx,6
 rep movsw
 bind 0xc0,grid_draw
 int 0x77
 mov [g_ptime],ax
 jmp gp_sync

/* Wrapper of a transport / poll / release slot (BX = slot entry, DS = CS):
   the saved native handler first, then the play-mode check. */
wrap:
 push bx
 lea si,[bx+g_nat-W_P0]
 cmp bx,W_R0
 jb .Lwr_p
 sub si,W_R0-W_P1
.Lwr_p:
 mov ax,[si]
 mov [g_far],ax
 mov dx,[si+2]
 mov [g_far+2],dx
 pop bx
 or ax,dx
 jz gp_sync
 push ds
 mov ds,[si+4]
 call dword ptr cs:[g_far]
 pop ds
/* Play mode check after every native transport action. */
gp_sync:
 cmp byte ptr [g_play],0
 je .Lgs_ret
 int 0x88
 call es_seq
 or al,es:[0x4372]
 jz gp_edit
 call gp_wrap
 int 0x77
 mov dx,ax
 sub ax,[g_ptime]
 cmp ax,POLL_MS
 jb .Lgs_ret
 mov [g_ptime],dx
 call snap
 cmp ax,[g_vgap]
 jne .Lgs_draw
 int 0x85
 call tpos
 mov ax,[g_bar]
 cmp ax,[g_vbar]
 jne .Lgs_draw
 mov ax,[g_col]
 cmp ax,[g_vcol]
 je .Lgs_ret
.Lgs_draw:
 call es_seq
 mov byte ptr es:[0x63],1
.Lgs_ret:
 retf

/* Stopped and not armed: back to the STEP context and GRID edit mode. */
gp_edit:
 mov byte ptr [g_play],0
 call gp_unwrap
 mov ax,[g_ret]
 mov dx,[g_ret+2]
 call locate
 call es_seq
 mov byte ptr es:[0x63],1
 push STEP_DS
 pop ds
 fc STEP_CS,STEP_ENTRY
 push STEP_DS
 pop ds
 jmp grid_open
/* state from Now; Now snapped to the column start (locate when it is not). grid07: held pads are
   kept (their release looks for the note at g_pnow, so a moved Now cannot pick another note) */
cur:
 int 0x85
 push dx
 push ax
 call tpos
 pop bx
 pop cx
 cmp bx,ax
 jne rloc
 cmp cx,dx
 jne rloc
 ret
/* DX:AX -> INT 87 BL=0Ah (native locate request); held pads kept */
rloc:
 mov bl,0x0a
 int 0x87
 ret
/* DX:AX -> INT 87 BL=0Ah; pads held before a locate are forgotten (as native 759C) */
locate:
 call rloc
held_clear:
 push bx
 mov bx,g_held
.Lhc:
 mov byte ptr [bx+2],0           /* flag 0 = free (the key is read only when the flag is set) */
 add bx,3
 cmp bx,g_held+24
 jb .Lhc
 pop bx
 ret


/* F3 DELETE */
grid_delete:
 call cur
 mov byte ptr [g_mode],0
 call sel_find
 jc .Ldel_ret
 int 0x78
.Ldel_ret:
 retf

part_c1_end:

 .space PART_C2-(part_c1_end-module_start),0   /* 0x7668E (runtime stub): not written */

/* ==== part C2: BIN 0x7668F-0x76889 ===================================================== */
part_c2:
/* BL = 0 (gp_wrap): wrap the slots whose entry is not the module's yet (ES = 0FE7 after
   the call): press 13E..15C always, release 13E / 144 only when bound.
   BL = 1 (gp_unwrap): restore the native entries of the slots still wrapped. DS = CS. */
gp_wrap:
 mov bl,0
 jmp .Lgs
gp_unwrap:
 mov bl,1
.Lgs:
 call es_seq
 cld
 mov di,W_P0
 mov si,g_nat
.Lgw:
 mov dx,cs
 cmp es:[di+2],dx
 jne .Lgw_nat
 cmp word ptr es:[di],offset wrap-module_start
 jne .Lgw_nat
 or bl,bl                        /* wrapped */
 jz .Lgw_next
 push si
 push di
 movsw
 movsw
 movsw
 pop di
 pop si
 jmp .Lgw_next
.Lgw_nat:
 or bl,bl
 jnz .Lgw_next
 cmp di,W_R0
 jb .Lgw_do
 mov ax,es:[di]
 or ax,es:[di+2]
 jz .Lgw_next
.Lgw_do:
 mov ax,es:[di]
 mov [si],ax
 mov ax,es:[di+2]
 mov [si+2],ax
 mov ax,es:[di+4]
 mov [si+4],ax
 mov word ptr es:[di],offset wrap-module_start
 mov es:[di+2],dx
 mov es:[di+4],dx
.Lgw_next:
 add si,6
 add di,6
 cmp di,W_P1
 jne .Lgw_end
 mov di,W_R0
.Lgw_end:
 cmp di,W_R1
 jb .Lgw
 ret

/* Copy of 0FE7:4334-433F with interrupts off; AX = gap size signature
   (after pointer - before pointer, linear, low 16 bits) -> g_vgap by scan_map. */
snap:
 push ds
 push cs
 pop es
 mov di,g_snap
 push SEQ_DS
 pop ds
 mov si,0x4334
 mov cx,6
 cld
 pushf
 cli
 rep movsw
 popf
 pop ds
 mov ax,[g_snap+2]
 sub ax,[g_snap+10]
 shl ax,4
 add ax,[g_snap]
 sub ax,[g_snap+8]
 ret

/* F2 TRACK: window "Track" (DS = CS). */
grid_trk:
 push STEP_DS
 pop es
 mov al,es:[0x712]
 mov [g_trn],al
 mov si,offset tab_win-module_start
 mov ax,g_trn
 mov bx,0x0001                   /* BL = 1 (shown 1..64, stored 0..63), BH = 0 (stopped only) */
 mov dx,0x40
 mov di,offset gt_stop-module_start
/* Window (DS = CS): SI = table of 4 {slot, ip}, MAIN = native STEP exit, then the native
   numeric field INT 7E on CS:AX (BL min, BH, DX max, CS:DI callback). */
win_open:
 push di
 push bx
 push dx
 push ax
 push si
 int 0xa4
 pop si
 mov cx,4
 call bindtab
 push STEP_DS
 pop ds
 bindn 0xe4,STEP_EXIT
 push cs
 pop ds
 pop si
 pop dx
 pop bx
 pop di
 mov cx,cs
 int 0x7e
 retf
/* track window refresh (slot C0h) */
win_draw:
 int 0x8f
 .byte 0x1c,3
 .asciz "Track"
 int 0x8f
 .byte 5,WIN_X-36,WIN_Y
 .asciz "Track:"
 mov al,[g_trn]
 cbw
 mov cx,WIN_Y*256+WIN_X
 push ds
 push STEP_DS
 pop ds
 mov bx,DRAW_TRACK
 call n267b
 pop ds
 call win_keys
 mov al,0x0d
/* field highlight AL characters wide at the window value position */
win_hl:
 mov cx,WIN_Y*256+WIN_X
 int 0xb0
 retf
/* F5 DO IT: native track select (MAIN track field 267B:0D62 + refresh 01EC) */
win_doit:
 push STEP_DS
 pop es
 mov al,[g_trn]
 cbw
 cmp ax,es:[0x712]
 je win_close
 mov es:[0x712],ax
 int 0xfb
 int 0xac
/* F4 CANCEL, OPEN WINDOW: back to GRID edit mode, Now unchanged */
win_close:
 push STEP_DS
 pop ds
 jmp grid_reopen

/* nudge window refresh (slot C0h) */
nud_draw:
 int 0x8f
 .byte 0x1c,3
 .asciz "Nudge"
 int 0x8f
 .byte 5,WIN_X-36,WIN_Y
 .asciz "Nudge:"
 mov al,[g_nud]
 sub al,50
 mov ah,0x2b                     /* '+' */
 jns .Lnd_sign
 neg al
 mov ah,0x2d                     /* '-' */
.Lnd_sign:
 xchg al,ah
 mov cx,WIN_Y*256+WIN_X
 mov bl,4
 int 0x90                        /* sign */
 mov al,ah
 cbw
 add cl,6
 mov bx,0x0209
 int 0x90                        /* 2 digits */
 call win_keys
 mov al,3
 jmp win_hl
/* window soft keys */
win_keys:
 int 0x8f
 .byte 0x19,4,2
 .asciz "CANCEL"
 int 0x8f
 .byte 0x19,5,1
 .asciz "DO IT"
 ret
/* ES = 0FE7 (sequencer data) / ES = sequence segment 0FE7:430A */
es_sqs:
 call es_seq
 mov es,es:[0x430a]
 ret
es_seq:
 push SEQ_DS
 pop es
 ret
/* SI = table {slot/6, ip}, CX = entries: bind with DS = CS (as INT 96 from DS = CS) */
bindtab:
 call es_seq
 cld
.Lbt:
 lodsb
 mov ah,6
 mul ah
 add ax,KEYS
 xchg ax,di
 lodsw
 stosw
 mov ax,cs
 stosw
 stosw
 loop .Lbt
 ret
/* window bindings, 4 entries each; tab_win overlaps the end of tab_nud */
tab_nud:
 ent 0xc0,nud_draw
 ent 0x78,nud_doit
tab_win:
 ent 0x72,win_close
 ent 0x84,win_close
tab_nud_end:
 ent 0xc0,win_draw
 ent 0x78,win_doit
tab_win_end:
/* edit mode bindings {slot, ip} (DS = CS) */
tab_edit:
 ent 0xc0,grid_draw
 ent 0x8a,grid_left
 ent 0x90,grid_right
 ent 0x96,grid_up
 ent 0x9c,grid_down
 ent 0xcc,grid_pad
 ent 0x60,grid_tc
 ent 0x66,grid_trk
 ent 0x6c,grid_delete
 ent 0x72,grid_move
 ent 0x78,grid_nud
 ent 0x54,grid_enter
 ent 0x7e,grid_step
 ent 0x13e,gt_rec
 ent 0x144,gt_odub
 ent 0x14a,gt_stop
 ent 0x150,gt_play
 ent 0x156,gt_start
tab_edit_end:
s_move:                         /* F4 label (INT 90 op 25: style 1, inverse 2 in MOVE mode) */
 .asciz "MOVE"
part_c2_end:

 .space PART_A-(part_c2_end-module_start),0     /* 0x7688A-0x76DE3: not written */

/* ==== part A: BIN 0x76DE4-0x76FFF ====================================================== */
part_a:
/* 267B:7020 inside the STEP key bindings (267B:6F9F), DS = 2275: the native
   OPEN WINDOW binding, plus SHIFT+F6 -> GRID. */
grid_bind:
 bindn 0x84,0x723e
 int 0x98
 .word 0x7e,grid_open-module_start,MOD_CS
 retf

/* SHIFT+F6 in STEP (DS = 2275); also the return from play mode. */
grid_open:
 call es_sqs
 cmp word ptr es:[0x1a],0
 je gt_stop
 mov word ptr cs:[g_play],0xff00 /* g_play = 0, g_sel = FF */
/* edit mode bindings (DS = 2275): also after the track / nudge window (selection kept;
   grid_draw checks it against the cursor column) */
grid_reopen:
 mov byte ptr [0x1966],0
 mov al,0
 int 0xad
 int 0xa4
 bindn 0xe4,STEP_EXIT
 push cs
 pop ds
 mov byte ptr [g_mode],0
 call cur
 call locate                     /* always: 0000:759C also clears 0FE7:48CA (held STEP notes) */
 mov si,offset tab_edit-module_start
 mov cx,(tab_edit_end-tab_edit)/3
 call bindtab
gt_stop:
 retf

/* F6: native STEP screen at the cursor time. */
grid_step:
 mov al,1
 int 0xad
 push STEP_DS
 pop ds
 mov ax,0xffff
 mov [0x1954],ax
 mov [0x1956],ax
 inc ax
 mov [0x1966],al
 fj STEP_CS,STEP_BIND

/* F1: next TC (OFF, 1/8, 1/8T, 1/16, 1/16T, 1/32, 1/32T), native recompute. */
grid_tc:
 call es_seq
 les di,es:[0x50]
 mov al,es:[di+7]
 inc ax
 cmp al,7
 jb .Ltc_set
 xor al,al
.Ltc_set:
 mov es:[di+7],al
 int 0xac
 mov word ptr [g_sel],0x00ff
 call cur
 retf

/* LEFT / RIGHT: cursor one column, or MOVE the selected event. */
grid_left:
 mov al,0
 jmp .Llr
grid_right:
 mov al,1
.Llr:
 push ax
 call cur
 pop ax
 cmp byte ptr [g_mode],0
 jne move_step
 or al,al
 jz .Llr_left
 call next_col
 jmp .Llr_chk
.Llr_left:
 call prev_col
.Llr_chk:
 jc .Llr_ret
.Llr_go:
 call locate
 mov byte ptr [g_sel],0xff
.Llr_ret:
 retf

/* AL direction (0 left, 1 right, 2 nudge by g_nud-50 ticks). Copy the 8 bytes, INT 78,
   locate to the new time, INT 82, write, locate to the new column start (step_move pattern).
   grid07: LEFT / RIGHT compute the new time with swing in move_sw (part H). */
move_step:
 mov [g_dir],al
 call sel_find
 jc .Lms_end
 mov [g_evp],si
 mov [g_evp+2],es
 cld
 push es
 pop ds
 push cs
 pop es
 mov di,g_ev
 movsw
 movsw
 movsw
 movsw
 push cs
 pop ds
 cmp byte ptr [g_dir],1
 ja .Lms_nudge
 jmp move_sw
.Lms_set:
 mov [g_nt],ax
 mov [g_nt+2],dx
 les si,[g_evp]
.Lms_del:                        /* ES:SI = event, g_nt = new time, g_dst = new Now */
 int 0x78
 mov ax,[g_nt]
 mov dx,[g_nt+2]
 call locate
 int 0x82
 mov si,g_ev
 movsw
 movsw
 movsw
 movsw
 mov ax,[g_nt]
 mov es:[di-8],ax
 mov al,[g_ev+2]
 and al,0xf0
 or al,[g_nt+2]
 mov es:[di-6],al
 mov ax,[g_dst]
 mov dx,[g_dst+2]
 call locate
 retf
.Lms_end:
 mov byte ptr [g_mode],0
.Lms_ret:
 retf
/* nudge: new time = event time + N clamped to 0 .. length-1, Now back to the cursor column
   (DS = ES = CS here) */
.Lms_nudge:
 mov si,g_cs
 mov di,g_dst
 movsw
 movsw
 mov al,[g_nud]
 sub al,50
 jz .Lms_ret
 cbw
 cwd
 add ax,[g_ev]
 mov cl,[g_ev+2]
 and cx,0x0f
 adc dx,cx
 jns .Lmn_pos
 xor ax,ax
 cwd
.Lmn_pos:
 mov es,[g_seq]
 call clamp
 jmp .Lms_set

/* UP / DOWN: next / previous occupied row of the cursor column (cycle). */
grid_up:
 mov dl,1
 jmp sel_cycle
grid_down:
 mov dl,0xff
sel_cycle:
 cmp byte ptr [g_mode],0
 jne .Lsc_ret
 push dx
 call cur
 call rowkeys
 cld
 push cs
 pop es
 mov si,g_cs                     /* g_A, g_B = g_cs, g_ce */
 mov di,g_A
 movsw
 movsw
 movsw
 movsw
 call scan_map
 pop dx
 mov bx,[g_map]
 mov al,[g_sel]
 cmp al,16
 jb .Lsc_from
 mov al,dl                       /* none: UP starts below row 0 (0F), DOWN above row 15 (00) */
 shr al,4
 xor al,15
.Lsc_from:
 mov ch,16
.Lsc_next:
 add al,dl
 and al,15
 mov cl,al
 mov si,bx
 shr si,cl
 shr si,1
 jc .Lsc_hit
 dec ch
 jnz .Lsc_next
 mov al,0xff
.Lsc_hit:
 mov [g_sel],al
.Lsc_ret:
 retf

/* F4 MOVE on / off, ENTER off */
grid_move:
 cmp byte ptr [g_mode],0
 jne grid_enter
 cmp byte ptr [g_sel],16         /* selection checked by grid_draw against the cursor column */
 jae .Lmove_ret
 mov byte ptr [g_mode],1
.Lmove_ret:
 retf
grid_enter:
 mov byte ptr [g_mode],0
 retf
/* F5 NUDGE (DS = CS): only with a selected step; value 0 (stored 50) at every open.
   INT 7E: byte 0..100 (BL = 0, DX = 100), shown as -50..+50 by nud_draw. 0FE7:3740 (the
   INT 7E digit accumulator) = FFFF marks "no digits typed" for nud_cb. */
grid_nud:
 cmp byte ptr [g_sel],16         /* selection checked by grid_draw against the cursor column */
 jae .Lgn_ret
 mov word ptr [g_nud],0x3232     /* g_nud = g_nprv = 50 */
 call es_seq
 mov word ptr es:[0x3740],0xffff
 mov si,offset tab_nud-module_start
 mov ax,g_nud
 xor bx,bx
 mov dx,100
 mov di,offset nud_cb-module_start
 jmp win_open
.Lgn_ret:
 retf
/* F5 DO IT in the nudge window */
nud_doit:
 call cur
 mov al,2
 push cs
 call move_step
 jmp win_close
part_a_end:

 .space PART_B-(part_a_end-module_start),0     /* IP gap = Update 1.3 block etc.: not written */

/* ==== part B: BIN 0x77620-0x77DDF ====================================================== */
part_b:
/* Pad slot CCh. The ring entry just read by 0000:43C0 is 0FE7:01CC + ([02D0]-4):
   AX = note | (pad|bank | kind<<6)<<8, CX = velocity | value<<8.
   grid08: REGIONS REG entry (ring_producer: kind 4 -> velocity bit 7, kind bits 0, value = region 0-15)
   -> event form of the REGIONS record path (record_pack): kind 3, value 112 + region. A REG release
   is CL = 80h (velocity 0 after the flag is removed). Never set without REGIONS. */
grid_pad:
 call es_seq
 mov bl,es:[0x2d0]
 sub bl,4
 xor bh,bh
 mov ax,es:[bx+0x1cc]
 mov cx,es:[bx+0x1ce]
 cmp al,0x23
 jb .Lpad_ret
 shl cl,1                        /* CF = REG flag */
 jnc .Lpad_nreg
 or ah,0xc0                      /* kind 3 */
 add ch,112                      /* value 112 + region */
.Lpad_nreg:
 shr cl,1
 mov [g_pax],ax
 mov [g_pcx],cx
 or cl,cl
 jz pad_release
 cmp byte ptr es:[0x66],0
 jne .Lpad_ret
 call cur
 mov ax,[g_pax]
 mov cx,[g_pcx]
 shr ah,6
 and cx,0x7f7f
 call evkey
 cmp al,0xff
 je .Lpad_insert
 call col_find
 jc .Lpad_insert
 int 0x78
 mov dl,2
 jmp held_add
.Lpad_insert:
 mov bx,MEMCHECK
 call n267b
 jc .Lpad_ret
 push STEP_DS
 pop es
 cmp byte ptr es:[0x1914],2
 jb .Lpad_slot
 mov byte ptr es:[0x1914],0
.Lpad_slot:
 call swing                      /* grid07: Now = swung time of the cursor column */
 mov [g_pnow],ax
 mov [g_pnow+2],dx
 int 0x82
 int 0x85                        /* time = Now (INT 85 keeps ES:DI) */
 mov es:[di],ax
 mov es:[di+2],dl
 mov al,[g_trk]
 mov es:[di+3],al
 mov ax,[g_pax]
 mov es:[di+4],al
 mov byte ptr es:[di+5],1
 mov cx,[g_pcx]                  /* bit 7 of velocity / value = kind bit 1 / 0 */
 shl cl,1
 shl ah,1
 rcr cl,1
 shl ch,1
 shl ah,1
 rcr ch,1
 mov es:[di+6],cx
 call es_seq
 mov ax,es:[0x43f6]
 mov [g_t0],ax
 mov es,es:[0x430a]
 mov bl,[g_trk]
 xor bh,bh
 or byte ptr es:[bx+0x680],1
 int 0x8d
 mov ax,[g_cs]                   /* grid07: Now back to the column start when swing moved it */
 mov dx,[g_cs+2]
 cmp ax,[g_pnow]
 je .Lpad_held
 call rloc
.Lpad_held:
 mov dl,1
/* DL flag: remember the pad (key = note | (pad|bank)<<8) until its release */
held_add:
 call held_key
.Lha_find:
 cmp byte ptr [bx+2],0
 je .Lha_put
 add bx,3
 loop .Lha_find
 retf
.Lha_put:
 mov [bx],ax
 mov [bx+2],dl
.Lpad_ret:
 retf

pad_release:
 call held_key
.Lpr_find:
 cmp byte ptr [bx+2],0
 je .Lpr_next
 cmp [bx],ax
 je .Lpr_hit
.Lpr_next:
 add bx,3
 loop .Lpr_find
 retf
.Lpr_hit:
 mov dl,0
 xchg dl,[bx+2]
 cmp dl,1
 jne .Lpr_ret
 /* the inserted note: first record at g_pnow (grid07: the insert time; Now = column start <=
    g_pnow) with this note on the track (as 0000:7460) */
 mov ax,[g_pnow]
 mov dx,[g_pnow+2]
 add ax,1
 adc dx,0
 mov [g_B],ax
 mov [g_B+2],dx
 call es_seq
 les si,es:[0x4334]
.Lpr_scan:
 call fwd_scan
 jc .Lpr_ret
 mov al,es:[si+4]
 cmp al,[g_pax]
 jne .Lpr_skip
 cmp byte ptr es:[si+5],1         /* still the length 1 written at the press */
 jne .Lpr_skip
 mov ax,es:[si]
 cmp ax,[g_pnow]                  /* grid07: exactly at the insert time (time < g_pnow + 1) */
 je .Lpr_len
.Lpr_skip:
 call fwd_adv
 jmp .Lpr_scan
.Lpr_len:
 push es
 call es_seq
 mov ax,es:[0x43f6]
 sub ax,[g_t0]
 cmp ax,0x270e
 jb .Lpr_max
 mov ax,0x270e
.Lpr_max:
 inc ax
 /* TC%: native near 0000:7418 (DS = 0FE7; AX unchanged when TC% is off, else
    max(1, [4856]*settings+B0/100)); grid07: through n0000 (RET on 0000:4535 = RETF) */
 mov bx,TC_PCT
 call n0000
 les di,es:[0x50]
 mov cl,es:[di+0xae]
 pop es
 mov es:[si+5],al
 mov al,0
 shr ax,2
 shl ah,4
 or es:[si+3],al
 or es:[si+2],ah
 push cx
 int 0x8d
 pop cx
 /* Auto step when no inserted pad is held any more */
 or cl,cl
 jz .Lpr_ret
 mov bx,g_held
 mov cx,8
.Lpr_held:
 cmp byte ptr [bx+2],1
 je .Lpr_ret
 add bx,3
 loop .Lpr_held
 call cur
 call next_col
 jc .Lpr_ret
 jmp .Llr_go
.Lpr_ret:
 retf

/* AX = held key of the ring entry, BX = g_held, CX = 8 */
held_key:
 mov ax,[g_pax]
 and ah,0x3f
 mov bx,g_held
 mov cx,8
 ret

/* ---- geometry (DS = CS) ------------------------------------------------------------- */

/* DX:AX time (clamped to length-1) -> bar and column state; returns DX:AX = column start */
tpos:
 call es_sqs
 mov [g_seq],es
 call clamp
 push dx
 push ax
 int 0xbe
 mov [g_bar],ax
 mov [g_bt],dx
 mov [g_blen],cx
 xor bh,bh
 mov [g_tpb],bx
 pop ax
 pop dx
 sub ax,bp
 sbb dx,0
 mov [g_w0],ax
 mov [g_w0+2],dx
 call es_seq
 mov bx,es:[0x4856]
 cmp bx,2
 jae .Ltp_tc
 mov bx,24
.Ltp_tc:
 mov [g_tc],bx
 mov al,es:[0x4854]
 mov [g_trk],al
 mov ax,bp
 xor dx,dx
 div bx
 mov [g_col],ax
 mul bx
 add ax,[g_w0]
 mov dx,[g_w0+2]
 adc dx,0
 mov [g_cs],ax
 mov [g_cs+2],dx
 add ax,bx
 adc dx,0
 call minw1
 mov [g_ce],ax
 mov [g_ce+2],dx
 mov ax,[g_blen]
 add ax,bx
 dec ax
 xor dx,dx
 div bx
 mov [g_ncol],ax
 mov ax,[g_cs]
 mov dx,[g_cs+2]
 ret
/* ES = sequence: DX:AX = min(DX:AX, sequence length - 1); BX, CX changed */
clamp:
 mov bx,es:[0x1c]
 mov cx,es:[0x1e]
 sub bx,1
 sbb cx,0
 cmp dx,cx
 jb .Lcl_ret
 ja .Lcl_set
 cmp ax,bx
 jbe .Lcl_ret
.Lcl_set:
 mov ax,bx
 mov dx,cx
.Lcl_ret:
 ret
/* DX:AX = min(DX:AX, end of the cursor bar); CX, SI changed */
minw1:
 mov cx,[g_w0]
 mov si,[g_w0+2]
 add cx,[g_blen]
 adc si,0
 cmp dx,si
 jb .Lmw_ret
 ja .Lmw_set
 cmp ax,cx
 jbe .Lmw_ret
.Lmw_set:
 mov ax,cx
 mov dx,si
.Lmw_ret:
 ret

/* next column start in DX:AX (crosses into the next bar), CF=1 at the sequence end */
next_col:
 mov ax,[g_ce]
 mov dx,[g_ce+2]
/* CF=0 when DX:AX < sequence length */
lt_len:
 push es
 mov es,[g_seq]
 cmp dx,es:[0x1e]
 jne .Lll
 cmp ax,es:[0x1c]
.Lll:
 cmc
 pop es
 ret

/* previous column start in DX:AX (state recomputed for it), CF=1 at time 0 */
prev_col:
 mov ax,[g_cs]
 mov dx,[g_cs+2]
 mov cx,ax
 or cx,dx
 stc
 jz .Lpc_ret
 sub ax,1
 sbb dx,0
 call tpos
 clc
.Lpc_ret:
 ret

/* ---- rows and keys -------------------------------------------------------------------- */

/* g_rk[r] = key of row r: 16 LEVELS -> r, else the pad note (table 0000:0180+4*(drum-1),
   index bank + r, as native 0000:0D38) */
rowkeys:
 call es_seq
 xor bx,bx
 cmp byte ptr es:[0x4378],0
 je .Lrk_pads
.Lrk_lv:
 mov [bx+g_rk],bl
 inc bx
 cmp bx,16
 jb .Lrk_lv
 ret
.Lrk_pads:
 mov al,es:[0x4d5]
 push ax
 les si,es:[0x50]
 mov si,es:[si+2]
 call es_sqs
 mov al,es:[si+0x5c0]
 sub al,1
 jae .Lrk_drum
 xor al,al
.Lrk_drum:
 cbw
 shl ax,2
 mov si,ax
 push 0
 pop es
 les si,es:[si+0x180]
 pop ax
 cbw                             /* bank offset 0/16/32/48 */
 add si,ax
.Lrk_copy:
 mov al,es:[bx+si]
 mov [bx+g_rk],al
 inc bx
 cmp bx,16
 jb .Lrk_copy
 ret

/* ES:SI note record -> AL key (evkey in part H; kind = velocity bit 7 : value bit 7) */
rec_key:
 mov al,es:[si+4]
 mov cx,es:[si+6]
 xor ah,ah
 shl cl,1
 rcl ah,1
 shl ch,1
 rcl ah,1
 shr cl,1
 shr ch,1
 jmp evkey

/* ---- event list ----------------------------------------------------------------------- */

/* ES:SI in the "after" part: CF=0 at the next note record of the track with time < g_B
   (ES:SI itself included), CF=1 at the end. Sysex groups F0..F8 are skipped. */
fwd_scan:
 mov al,es:[si+4]
 cmp al,0xff
 je .Lfs_end
 mov dx,es:[si+2]
 and dx,0x0f
 cmp dx,[g_B+2]
 jne .Lfs_cmp
 mov dx,es:[si]
 cmp dx,[g_B]
.Lfs_cmp:
 jae .Lfs_end
 cmp al,0xf0
 jne .Lfs_note
.Lfs_sysex:
 call fwd_adv
 mov al,es:[si+4]
 cmp al,0xff
 je .Lfs_end
 cmp al,0xf8
 jne .Lfs_sysex
 jmp .Lfs_next
.Lfs_note:
 cmp al,0x80
 jae .Lfs_next
 mov al,es:[si+3]
 and al,0x3f
 cmp al,[g_trk]
 jne .Lfs_next
 clc
 ret
.Lfs_next:
 call fwd_adv
 jmp fwd_scan
.Lfs_end:
 stc
 ret
fwd_adv:                        /* AX changed (callers reload AL) */
 add si,8
 jnc .Lfa_ret
 mov ax,es
 add ax,0x1000
 mov es,ax
.Lfa_ret:
 ret

/* ES:SI exclusive end in the "before" part: CF=0 at the previous note record of the
   track with time >= g_A, CF=1 at the start of the list or below g_A. */
bwd_scan:
 call bwd_dec
 jc .Lbs_end
 mov al,es:[si+4]
 cmp al,0xf8
 jne .Lbs_time
.Lbs_sysex:
 call bwd_dec
 jc .Lbs_end
 cmp byte ptr es:[si+4],0xf0
 jne .Lbs_sysex
.Lbs_time:
 mov dx,es:[si+2]
 and dx,0x0f
 cmp dx,[g_A+2]
 jne .Lbs_cmp
 mov dx,es:[si]
 cmp dx,[g_A]
.Lbs_cmp:
 jb .Lbs_end
 cmp al,0x80
 jae bwd_scan
 mov al,es:[si+3]
 and al,0x3f
 cmp al,[g_trk]
 jne bwd_scan
 clc
 ret
.Lbs_end:
 stc
 ret
/* ES:SI -= 8; CF=1 when ES:SI is the first record (seq:2800) */
bwd_dec:
 cmp si,0x2800
 jne .Lbd_dec
 push ax
 mov ax,es
 cmp ax,[g_seq]
 pop ax
 stc
 je .Lbd_ret
.Lbd_dec:
 sub si,8
 jnc .Lbd_ok
 push ax
 mov ax,es
 sub ax,0x1000
 mov es,ax
 pop ax
.Lbd_ok:
 clc
.Lbd_ret:
 ret

/* g_map[c] = row bits of the note records of the track in [g_A, g_B), c = (t-g_A)/tc.
   Both gap pointers are taken together with interrupts off (snap): during playback
   the sequencer moves records across the gap in the clock interrupt. */
scan_map:
 push cs
 pop es
 mov di,g_map
 mov cx,GMAXCOL
 xor ax,ax
 cld
 rep stosw
 mov [g_off],al
 call snap
 mov [g_vgap],ax
 les si,[g_snap]
.Lsm_fwd:
 call fwd_scan
 jc .Lsm_back
 call map_hit
 call fwd_adv
 jmp .Lsm_fwd
.Lsm_back:
 les si,[g_snap+8]
.Lsm_bwd:
 call bwd_scan
 jc .Lsm_ret
 call map_hit
 jmp .Lsm_bwd
.Lsm_ret:
 ret
map_hit:
 mov ax,es:[si]
 sub ax,[g_A]
 xor dx,dx
 div word ptr [g_tc]
 cmp ax,GMAXCOL
 jae .Lmh_ret
 shl ax,1
 mov di,ax
 call rec_key
 xor bx,bx
 mov dx,1
 mov ah,0
.Lmh_row:
 cmp al,[bx+g_rk]
 jne .Lmh_next
 or [di+g_map],dx
 mov ah,1
.Lmh_next:
 shl dx,1
 inc bx
 cmp bx,16
 jb .Lmh_row
 or ah,ah
 jnz .Lmh_ret
 mov byte ptr [g_off],1
.Lmh_ret:
 ret

/* AL key -> CF=0, ES:SI = first note record of the track with that key in the cursor
   column (Now = column start, so the whole column is in the "after" part) */
col_find:
 mov [g_k],al
 mov ax,[g_ce]
 mov dx,[g_ce+2]
 mov [g_B],ax
 mov [g_B+2],dx
 call es_seq
 les si,es:[0x4334]
.Lcf_scan:
 call fwd_scan
 jc .Lcf_ret
 call rec_key
 cmp al,[g_k]
 je .Lcf_ret
 call fwd_adv
 jmp .Lcf_scan
.Lcf_ret:
 ret
/* selected row -> its event in the cursor column (CF=1 none) */
sel_find:
 call rowkeys
 mov bl,[g_sel]
 cmp bl,16
 jae .Lsf_none
 xor bh,bh
 mov al,[bx+g_rk]
 jmp col_find
.Lsf_none:
 stc
 ret

/* ---- drawing -------------------------------------------------------------------------- */

/* CL/CH = x/y, DL/DH = w/h: XOR in the main LCD plane 0FE7:57A2 (grid_draw starts on a
   cleared plane and its OR-type marks never overlap, so XOR draws them as OR did) */
rect:
 pusha
 push es
 call es_seq
 mov bl,ch
 xor bh,bh
 shl bx,5
 mov al,cl
 shr al,3
 cbw
 add bx,ax
 add bx,PLANE
 and cl,7
 mov al,0x80
 shr al,cl
 xor ch,ch
 mov cl,dl
 jcxz .Lrect_ret
.Lrect_col:
 mov di,bx
 mov dl,dh
.Lrect_row:
 xor es:[di],al
 add di,32
 dec dl
 jnz .Lrect_row
 ror al,1
 jnc .Lrect_same
 inc bx
.Lrect_same:
 loop .Lrect_col
.Lrect_ret:
 pop es
 popa
 ret

/* Refresh (slot C0h), edit and play mode. Play mode: column of Now = playhead,
   bar.beat.tick of Now, soft key labels without action. */
grid_draw:
 int 0x8f
 .byte 2
 int 0x85
 call tpos
 mov ax,[g_bar]
 mov [g_vbar],ax
 mov ax,[g_col]
 mov [g_vcol],ax
 call rowkeys
 /* 192 px for the whole bar (n <= 64 columns), else a page of 64 columns at 3 px:
    g_w = divisor D (n or 64), g_first, g_vis */
 mov cx,[g_ncol]
 xor bx,bx
 mov ax,cx
 cmp cx,GMAXCOL
 jbe .Ld_width
 mov bx,[g_col]
 and bx,-GMAXCOL
 sub cx,bx
 mov ax,GMAXCOL
 cmp cx,ax
 jbe .Ld_width
 mov cx,ax
.Ld_width:
 mov [g_w],al
 mov [g_first],bx
 mov [g_vis],cx
 mov ax,bx
 mul word ptr [g_tc]
 add ax,[g_w0]
 adc dx,[g_w0+2]
 mov [g_A],ax
 mov [g_A+2],dx
 push dx
 push ax
 mov ax,cx
 mul word ptr [g_tc]
 pop bx
 pop cx
 add ax,bx
 adc dx,cx
 call minw1
 mov [g_B],ax
 mov [g_B+2],dx
 call scan_map
 /* left panel: three frames with shared lines, x 0..54 (x 55 free), y 0..10 / 10..36 / 36..46.
    XOR lines that never overlap: verticals x 0 and x 54 (y 0..46), horizontals x 1..53. */
 xor cx,cx
 mov dx,(FR_Y3+1)*256+1
 call rect
 mov cl,FR_X1
 call rect
 mov cx,1
 mov dx,0x0100+FR_X1-1
 call rect
 mov ch,FR_Y1
 call rect
 mov ch,FR_Y2
 call rect
 mov ch,FR_Y3
 call rect
 /* cells: filled (w-1) x 2, empty = one dot; column ticks at y 50 (beat: 49-50) */
 xor si,si
.Ld_col:
 mov ax,si
 call col_xw                     /* CL = x, DL = width */
 mov al,dl
 dec ax                          /* AL = width - 1 (cell) */
 mov ch,ROW0_Y
 mov bx,si
 shl bx,1
 mov di,[bx+g_map]
 mov bx,16
.Ld_row:
 shr di,1
 jnc .Ld_empty
 mov dl,al
 mov dh,2
 call rect
 jmp .Ld_rnext
.Ld_empty:
 inc ch
 mov dx,0x0101
 call rect
 dec ch
.Ld_rnext:
 sub ch,3
 dec bx
 jnz .Ld_row
 mov ax,[g_first]
 add ax,si
 mul word ptr [g_tc]
 div word ptr [g_tpb]
 cmp dx,1
 mov dx,0x0101
 mov ch,50
 jae .Ld_tick
 mov dx,0x0201
 mov ch,49
.Ld_tick:
 call rect
 inc si
 cmp si,[g_vis]
 jb .Ld_col
 /* cursor column (XOR) and the selected event (XOR frame inside it) */
 mov ax,[g_col]
 sub ax,[g_first]
 mov si,ax
 call col_xw                     /* CL = x, DL = width */
 mov ch,0
 mov dh,49
 call rect
 /* selection: kept while its row is occupied in the cursor column; otherwise, in edit
    mode, the lowest occupied row of the column (FF none); play mode: none */
 shl si,1
 mov di,[si+g_map]
 mov al,[g_sel]
 push cx
 mov cl,al                       /* FF: every bit shifted out (count 255, or 31 if masked) */
 mov bx,di
 shr bx,cl
 pop cx
 test bl,1
 jnz .Ld_frame
.Ld_auto:
 mov al,0xff
 cmp byte ptr [g_play],0
 jne .Ld_setsel
 mov bx,di
.Ld_bit:
 inc ax
 shr bx,1
 jc .Ld_setsel
 jnz .Ld_bit
 mov al,0xff
.Ld_setsel:
 mov [g_sel],al
 cmp al,16
 jae .Ld_panel
.Ld_frame:
 mov ah,3
 mul ah
 mov ch,ROW0_Y-1
 sub ch,al
 mov dh,4
 call rect
.Ld_panel:
 /* frame 1: bar.beat.tick, ink x 2..52 (2 px before and after each dot) */
 mov ax,[g_bar]
 mov dx,[g_bt]
 mov cx,Y_POS*256+TX
 inc ax
 mov bx,0x0309
 int 0x90                        /* bar: 3 digits, zero-padded (op 9) */
 add cl,18
 mov al,dl
 cbw
 inc ax
 xchg di,ax
 mov ax,0x052e                   /* '.', then the beat 5 px further */
 mov bh,2
 call cnum
 add cl,12
 mov al,dh
 cbw
 xchg di,ax                      /* AX = 052E again (cnum swapped it into DI) */
 call cnum                       /* '.', then the ticks */
 /* frame 2: "TC", native TC name (2275:0F32 + 7 * settings+07, 7 characters), "Tr:" track,
    pad bank letter, "+" = notes of the track outside the rows in view */
 int 0x8f
 .byte 5,TX,Y_TC
 .asciz "TC"
 call es_seq
 les di,es:[0x50]
 mov al,es:[di+7]
 mov ah,7
 mul ah
 add ax,TC_NAMES
 xchg si,ax
 mov dx,STEP_DS
 mov ah,7
 mov cx,Y_TCN*256+TX
 mov bl,5
 int 0x90
 int 0x8f
 .byte 5,TX,Y_TR
 .asciz "Tr:"
 mov al,[g_trk]
 cbw
 inc ax
 mov cx,Y_TR*256+X_TRN
 mov bx,0x0209
 int 0x90
 call es_seq
 mov al,es:[0x4d5]
 shr al,4
 add al,0x41
 mov cl,X_BANK
 mov bl,4
 int 0x90
 cmp byte ptr [g_off],0
 je .Ld_keys
 mov al,0x2b
 mov cl,X_OFF
 int 0x90
.Ld_keys:
 /* soft keys (also in play mode, F slots empty there); MOVE / NUDGE (grid06: and DELETE) only with a selection */
 int 0x8f
 .byte 0x19,1,1
 .asciz "TC"
 int 0x8f
 .byte 0x19,2,1
 .asciz "TRACK"
 int 0x8f
 .byte 0x19,6,1
 .asciz "STEP"
 cmp byte ptr [g_sel],16
 jae gd_ret
 int 0x8f                        /* grid06: F3 DELETE only with a selection, like MOVE / NUDGE */
 .byte 0x19,3,1
 .asciz "DELETE"
 mov ah,[g_mode]
 inc ah                          /* style 1; MOVE mode: style 2 (inverse) */
 mov al,4
 mov dx,cs
 mov si,offset s_move-module_start
 mov bl,25
 int 0x90                        /* INT 90 op 25: soft key AL, style AH, text DX:SI */
 int 0x8f
 .byte 0x19,5,1
 .asciz "NUDGE"
 /* frame 3: the selected step "N" note, "V" velocity (3 digits, leading spaces); empty without
    a selection (always in play mode). grid08: 16 LEVELS on -> "R" (REGIONS parameter) / "L" + row 1-16 */
 call sel_find
 jc gd_ret
 mov al,es:[si+6]
 and ax,0x7f
 push ax
 mov al,es:[si+4]
 cbw
 xchg di,ax
 mov ax,0x0600+0x4e              /* 'N', the note 6 px further */
 mov bx,0x0308
 call lv_lbl                     /* grid08: 16 LEVELS -> 'R' / 'L' + row 1-16 (2 digits) */
 mov cx,Y_STEP*256+TX
 call cnum
 pop di
 mov ax,0x0600+0x56              /* 'V', the velocity */
 mov cl,X_VEL
 mov bx,0x0308                   /* grid08 r2: 3 digits again (lv_lbl set op 9 / 2 digits for the row) */
 call cnum
gd_ret:
 retf

/* ---- grid04 helpers --------------------------------------------------------------------- */
/* AL = visible column i -> CL = x, DL = width (AX changed) */
col_xw:
 push ax
 inc ax
 call col_x
 mov dl,al
 pop ax
 call col_x
 mov cl,al
 sub dl,al
 ret
/* AL = i (0..g_w) -> AL = GX + i*192/g_w (integer; AH changed) */
col_x:
 mov ah,GWIDTH
 mul ah
 div byte ptr [g_w]
 add al,GX
 ret
/* near call into 267B (BX = target): its RET lands on 267B:18DC (RETF) and returns to the caller
   (BP changed) */
n267b:
 pop bp
 push cs
 push bp
 push NATIVE_RETF
 push STEP_CS
 push bx
 retf
/* AL character at CX (INT 90 op 4), then the number DI at CL+AH (INT 90 op BL, BH digits); BX kept */
cnum:
 push bx
 mov bl,4
 int 0x90
 pop bx
 add cl,ah
 xchg ax,di
 int 0x90
 ret

code_end:
part_b_end:

.endif /* xl_grid_view */
