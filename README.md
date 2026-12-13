# MPC2000 / MPC2000XL — mods

Modification source, organized by feature. No version history, separate fix packages, installers, test fixtures or firmware images.

| Mod | Source | Classic | XL |
| --- | --- | :---: | :---: |
| TUNE ±360 | [01_tune.S](mods/01_tune.S) | ✓ | ✓ |
| Program Transpose ±36 | [02_program_transpose.S](mods/02_program_transpose.S) | ✓ | ✓ |
| Mute Groups 1–4 | [03_mute_groups.S](mods/03_mute_groups.S) | ✓ | ✓ |
| ALL — Bank / Program | [04_all.S](mods/04_all.S) | ✓ | ✓ |
| Folders | [05_folders.S](mods/05_folders.S) | ✓ | Native |
| TRIM Slider | [06_trim_slider.S](mods/06_trim_slider.S) | ✓ | Native |
| Track Programs | [07_track_programs.S](mods/07_track_programs.S) | ✓ | Native |
| REGIONS | [08_regions.S](mods/08_regions.S) | ✓ | ✓ |
| LPF / HPF (FREQ 0–200) | [10_lpf_hpf.S](mods/10_lpf_hpf.S) | ✓ | ✓ |
| Input Thru + PLAY / STOP on RECORD | [11_input_thru.S](mods/11_input_thru.S) | ✓ | ✓ |
| FORMAT and larger HFE (2.21 / 4.42 MB) | [12_format_large_hfe.S](mods/12_format_large_hfe.S) | ✓ | ✓ |
| Sorted file list | [14_sorted_file_list.S](mods/14_sorted_file_list.S) | ✓ | — |
| Double STOP | [15_double_stop.S](mods/15_double_stop.S) | ✓ | ✓ |
| EB16 Delay up to 670 ms | [16_eb16_delay.S](mods/16_eb16_delay.S) | ✓ | ✓ |
| SHIFT + FULL LEVEL — Track Mute | [17_track_mute_key.S](mods/17_track_mute_key.S) | ✓ | — |
| STEP — Move Event | [18_step_move.S](mods/18_step_move.S) | ✓ | ✓ |
| Sampling Mode (SP1200 / S900) | [19_sampling_mode.S](mods/19_sampling_mode.S) | ✓ | ✓ |
| RESAMPLE | [20_resample.S](mods/20_resample.S) | ✓ | — |
| GRID VIEW | [21_grid_view.S](mods/21_grid_view.S) | ✓ | ✓ |
| Lazy chop | [22_lazy_chop.S](mods/22_lazy_chop.S) | ✓ | ✓ |

Files 01–08 are the earlier snapshots (**Classic C17 R2 + REGIONS ALPHA23** and **XL Update 1.3 + REGIONS ALPHA02**; REGIONS remains experimental). Files 10–22 come from the 2.1 line. `09_ping_pong.S` is a separate contribution. MPC3000 swing is not part of this package yet. Lazy chop and LPF / HPF (22, 10) are the feature bodies; their call sites live in the REGIONS units, so they are not independent of file 08.

## Sources

Each `.S` file collects assembly source sections for one feature. `MOD_UNIT`
and `MOD_PART` identify separate sections. Some features share routines and
fixed addresses, so these files are not independent firmware patches.

This package is for reading and developing the modification code. It does not
contain the complete integration data or tooling needed to reproduce a working
firmware image. Native hooks, placement, relocation and resource integration
must be supplied separately for the exact target image.

No assembly, firmware generation, emulator, installer, hardware or audio tests
were performed while preparing this source-only package.

## License

[MIT](LICENSE.md), except `mods/09_ping_pong.S` (contributed by andresavellan), which remains under [PolyForm Noncommercial 1.0.0](LICENSE-PolyForm-Noncommercial-1.0.0.md) unless its author agrees to other terms. This license covers only our own modification source; it grants no rights to Akai firmware or other third-party materials. See [NOTICE.md](NOTICE.md).
