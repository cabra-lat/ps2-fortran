# Test Pass/Fail Matrix

| Test | Kind | Mode | Build / Size (.text+.data / .bss) | Real PS2 HW (`192.168.2.2`) | PCSX2 Emu | Notes |
|------|------|------|------------------------------------|-----------------------------|-----------|-------|
| `test_hello_minimal` | runtime | default | 104636 B / 4209728 B | PASS (0.11s) | NOT RUN (no PS2 BIOS / pcsx2) | ok |
| `test_array_ops` | runtime | default | 256412 B / 4209776 B | PASS (0.17s) | NOT RUN (no PS2 BIOS / pcsx2) | ok |
| `test_intrinsics_array` | runtime | default | 280252 B / 4209776 B | PASS (0.19s) | NOT RUN (no PS2 BIOS / pcsx2) | ok |
| `test_math_r4_cop2` | runtime | default | 255668 B / 4209776 B | PASS (0.17s) | NOT RUN (no PS2 BIOS / pcsx2) | ok |
| `test_lapack_r4` | runtime | default | 323700 B / 4209776 B | PASS (0.19s) | NOT RUN (no PS2 BIOS / pcsx2) | ok |
| `test_math_r4_scalar` | runtime | default | 255668 B / 4209776 B | PASS (0.17s) | NOT RUN (no PS2 BIOS / pcsx2) | ok |
| `test_real8_emulated` | runtime | default | 254820 B / 4209776 B | PASS (0.17s) | NOT RUN (no PS2 BIOS / pcsx2) | ok |
| `test_kinds_chars` | runtime | default | 255652 B / 4209776 B | PASS (0.17s) | NOT RUN (no PS2 BIOS / pcsx2) | ok |
| `test_internal_io` | runtime | default | 257836 B / 4209776 B | PASS (0.17s) | NOT RUN (no PS2 BIOS / pcsx2) | ok |
| `test_alloc_leak` | runtime | default | 256236 B / 4209776 B | PASS (0.17s) | NOT RUN (no PS2 BIOS / pcsx2) | ok |
| `test_oom` | runtime | default | 255316 B / 4209776 B | PASS (6.18s) | NOT RUN (no PS2 BIOS / pcsx2) | ok |
| `test_iso_c_binding` | runtime | default | 255068 B / 4209776 B | PASS (0.17s) | NOT RUN (no PS2 BIOS / pcsx2) | ok |
| `test_timer_wrap` | runtime | default | 257332 B / 4209792 B | PASS (0.27s) | NOT RUN (no PS2 BIOS / pcsx2) | ok |
| `test_random` | runtime | default | 259580 B / 4209824 B | PASS (0.17s) | NOT RUN (no PS2 BIOS / pcsx2) | ok |
| `test_stop_code` | runtime | default | 105036 B / 4209728 B | PASS (0.11s) | NOT RUN (no PS2 BIOS / pcsx2) | ok |
| `test_error_stop` | runtime | default | 105068 B / 4209728 B | PASS (0.11s) | NOT RUN (no PS2 BIOS / pcsx2) | ok |
| `test_tier2_stubs` | runtime | default | 278524 B / 4219152 B | PASS (0.19s) | NOT RUN (no PS2 BIOS / pcsx2) | ok |
| `test_fixed` | runtime | default | 254548 B / 4209776 B | PASS (0.17s) | NOT RUN (no PS2 BIOS / pcsx2) | ok |
| `test_noheap` | runtime | noheap | 96176 B / 13036 B | PASS (0.11s) | NOT RUN (no PS2 BIOS / pcsx2) | ok |
| `test_submodules` | runtime | default | 254668 B / 4209776 B | PASS (0.17s) | NOT RUN (no PS2 BIOS / pcsx2) | ok |
| `test_hostfs_io` | runtime | hostfs | 308036 B / 4209888 B | PASS (0.21s) | NOT RUN (no PS2 BIOS / pcsx2) | ok |
| `test_reject_ieee` | compile_fail | default | - | PASS | PASS (compile reject) | compilation terminated. |
| `test_ieee_hybrid` | runtime | default | 261572 B / 4209776 B | PASS (0.19s) | NOT RUN (no PS2 BIOS / pcsx2) | ok |
| `test_ps2sdk_fortran` | runtime | default | 329452 B / 4254720 B | PASS (1.39s) | NOT RUN (no PS2 BIOS / pcsx2) | ok |
| `test_vu0_backend` | runtime | default | 260164 B / 4210560 B | PASS (0.17s) | NOT RUN (no PS2 BIOS / pcsx2) | ok |
| `test_vu0_vu1_pipeline` | runtime | default | 267420 B / 4226608 B | PASS (0.25s) | NOT RUN (no PS2 BIOS / pcsx2) | ok |
| `test_vu1_kernel` | runtime | default | 275956 B / 4210672 B | PASS (0.19s) | NOT RUN (no PS2 BIOS / pcsx2) | ok |
| `test_vu1_gcc` | runtime | default | 264388 B / 4210160 B | PASS (0.23s) | NOT RUN (no PS2 BIOS / pcsx2) | ok |
| `test_vu1_gcc_call` | runtime | default | 263532 B / 4210160 B | PASS (0.21s) | NOT RUN (no PS2 BIOS / pcsx2) | ok |
| `test_vu1_gcc_abi` | runtime | default | 263140 B / 4210160 B | PASS (0.19s) | NOT RUN (no PS2 BIOS / pcsx2) | ok |
| `test_vu1_gcc_abi2` | runtime | default | 263588 B / 4210160 B | PASS (0.19s) | NOT RUN (no PS2 BIOS / pcsx2) | ok |
| `test_vu1_bench` | runtime | default | 276244 B / 4210176 B | PASS (0.27s) | NOT RUN (no PS2 BIOS / pcsx2) | ok |
| `test_reject_noheap` | compile_fail | noheap | - | PASS | PASS (compile reject) | compilation terminated. |
| `test_reject_real16` | compile_fail | default | - | PASS | PASS (compile reject) | Error: Invalid real kind 16 at (1) |
| `test_vu1_conv` | runtime | default | 263116 B / 4210160 B | PASS (0.19s) | NOT RUN (no PS2 BIOS / pcsx2) | ok |
| `test_vu1_memhaz` | runtime | default | 263668 B / 4210160 B | PASS (0.19s) | NOT RUN (no PS2 BIOS / pcsx2) | ok |
| `test_vu1_itofsweep` | runtime | default | 264884 B / 4210160 B | PASS (0.21s) | NOT RUN (no PS2 BIOS / pcsx2) | ok |
| `test_vu1_branch` | runtime | default | 263340 B / 4210160 B | PASS (0.19s) | NOT RUN (no PS2 BIOS / pcsx2) | ok |
| `test_vu1_cast` | runtime | default | 263564 B / 4210160 B | PASS (0.19s) | NOT RUN (no PS2 BIOS / pcsx2) | ok |
