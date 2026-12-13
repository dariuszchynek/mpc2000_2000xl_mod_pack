# Working on the mod sources

- Keep one feature source file per mod under mods/ (01–22). Integrate corrections into the relevant feature; do not add historical candidates or separate fix packages.
- Do not use skills, build, test, regenerate CMake projects, assemble firmware, run installers, launch apps or emulators, or execute firmware without the user's explicit instruction. Static reading and syntax inspection are allowed.
- Preserve unrelated edits and every original input. Never overwrite input firmware or existing build outputs.
- Do not publish firmware, ROMs, HFE/IMG media, user samples, credentials or signing files.
- Never add original (Akai) bytes or code: no tables of original bytes, no pasted disassembly, no copies or re-encodings of native routines. Hook signatures stay short (a few bytes). Check new files against the user's own originals before publishing.
- Any future firmware integration must validate exact input identities and expected bytes. Never assume that matching filenames imply matching firmware.
- Classic uses 29-byte note records; XL uses 24-byte records. Keep file offsets, segment-relative offsets and RAM addresses distinct. Do not transfer offsets between models.
- Preserve Classic MZ relocations, boot chaining, footer and RAM ownership. Preserve XL size, checksum, bootloader, native program arena and MIDI Sample Dump code.
- Keep realtime paths bounded; review PCM cache lifetime, voice ownership and Note Off pairing together.
- This is a source collection, without the complete firmware integration recipe. Do not claim that the assembly files alone reproduce a working OS.
- Keep shared routines, section selectors and model-specific dependencies explicit when editing the source.
- Distinguish static byte evidence, actual assembly, emulator results, audio and hardware verification. No assembly or runtime validation was performed for this source-only package.
- Keep the MIT license and required copyright notice (mods/09_ping_pong.S stays under PolyForm Noncommercial as a third-party contribution; see NOTICE.md). Do not claim rights to third-party firmware.
