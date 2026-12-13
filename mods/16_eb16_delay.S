/* EB16 Delay, stereo time up to 670 ms - assembly source sections (Classic and XL).
 * Source only: no firmware, no original bytes, no build recipe. Sections of one feature are
 * not independent firmware patches; native hooks, placement and relocation must be supplied
 * separately for the exact target image. Each source file is preceded by a marker comment
 * with its file name; .include directives are replaced in place by the included file.
 * Where a table of original bytes was needed to verify a target image it is omitted here.
 */
/* ======== MPC2000 Classic (OS 1.72) ======== */
.intel_syntax noprefix
.code16
.arch i186
.text

/* Site 1: delay type 2 time field, LCD x=0xC1 y=0x15.
 * SYS file offset 0x6DFC (3000:45FC), word patched at 0x6DFF.
 * before: 6a 00  68 4f 01  6a 03  68 c1 00
 * after : 6a 00  68 9e 02  6a 03  68 c1 00 */
site1_before:
    push 0
    push 335          /* 68 4f 01 */
    push 3
    push 0x00c1
site1_after:
    push 0
    push 670          /* 68 9e 02 */
    push 3
    push 0x00c1

/* Site 2: stereo delay L field, LCD x=0x97 y=0x1F.
 * SYS file offset 0x6F57 (3000:4757), word patched at 0x6F5A.
 * before: 6a 00  68 4f 01  6a 03  68 97 00
 * after : 6a 00  68 9e 02  6a 03  68 97 00 */
site2_before:
    push 0
    push 335          /* 68 4f 01 */
    push 3
    push 0x0097
site2_after:
    push 0
    push 670          /* 68 9e 02 */
    push 3
    push 0x0097

/* Site 3: stereo delay R field, LCD x=0xC1 y=0x1F.
 * SYS file offset 0x6FB5 (3000:47B5), word patched at 0x6FB8.
 * before: 6a 00  68 4f 01  6a 03  68 c1 00
 * after : 6a 00  68 9e 02  6a 03  68 c1 00 */
site3_before:
    push 0
    push 335          /* 68 4f 01 */
    push 3
    push 0x00c1
site3_after:
    push 0
    push 670          /* 68 9e 02 */
    push 3
    push 0x00c1

/* Builder checks: the 10-byte pre-image above must match at each site, and
 * exactly three 16-bit words (6 bytes) change in total. */

/* ======== MPC2000XL (OS 1.20) ======== */
/* eb16_delay: assembly unit 109. */
.if MOD_UNIT == 109
/* EB16 delay: stereo delay time limit 335 ms -> 670 ms.
 * There is no new code in this feature: four 16-bit values of the original image are changed
 * (335 = 0x014F -> 670 = 0x029E). This file only documents those four patches as assembly;
 * each .section stands for "write these bytes at this file offset of MPC2KXL.BIN".
 * UI limits only; the EB16 driver is untouched. Above about 370 ms the stereo modes give one repeat.
 */
.intel_syntax noprefix
.code16
.arch i186
.section .patch_0x54096, "a"
 .word 670        /* immediate of the instruction "mov word ptr [0x532e], imm16" at 0x54092: time field limit, delay type 2 */
.section .patch_0x5d5de, "a"
 .word 670        /* maximum of the field descriptor at LCD x=0xC1 y=0x15 (type 2 time) */
.section .patch_0x5d686, "a"
 .word 670        /* maximum of the field descriptor at LCD x=0x97 y=0x1F (stereo L) */
.section .patch_0x5d704, "a"
 .word 670        /* maximum of the field descriptor at LCD x=0xC1 y=0x1F (stereo R) */
.endif /* eb16_delay */
