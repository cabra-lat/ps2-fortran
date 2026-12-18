# Test Pass/Fail Matrix

| Test | Kind | Mode | Build / Size (.text+.data / .bss) | Real PS2 HW (`192.168.2.2`) | PCSX2 Emu | Notes |
|------|------|------|------------------------------------|-----------------------------|-----------|-------|
| `test_hello_minimal` | runtime | default | 104636 B / 4209728 B | PASS (0.11s) | NOT RUN (no PS2 BIOS / pcsx2) | ok |
| `test_array_ops` | runtime | default | 256412 B / 4209776 B | PASS (0.17s) | NOT RUN (no PS2 BIOS / pcsx2) | ok |
| `test_intrinsics_array` | runtime | default | 280252 B / 4209776 B | PASS (0.21s) | NOT RUN (no PS2 BIOS / pcsx2) | ok |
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
| `test_submodules` | runtime | default | 254668 B / 4209776 B | PASS (0.18s) | NOT RUN (no PS2 BIOS / pcsx2) | ok |
| `test_hostfs_io` | runtime | hostfs | 308036 B / 4209888 B | PASS (0.21s) | NOT RUN (no PS2 BIOS / pcsx2) | ok |
| `test_reject_ieee` | compile_fail | default | - | PASS | PASS (compile reject) | compilation terminated. |
| `test_ieee_hybrid` | runtime | default | 261572 B / 4209776 B | PASS (0.19s) | NOT RUN (no PS2 BIOS / pcsx2) | ok |
| `test_ps2sdk_fortran` | runtime | default | 329452 B / 4254720 B | PASS (1.41s) | NOT RUN (no PS2 BIOS / pcsx2) | ok |
| `test_vu0_backend` | runtime | default | 260252 B / 4210560 B | PASS (0.17s) | NOT RUN (no PS2 BIOS / pcsx2) | ok |
| `test_vu0_vu1_pipeline` | runtime | default | 268092 B / 4226656 B | PASS (0.35s) | NOT RUN (no PS2 BIOS / pcsx2) | ok |
| `test_vu1_kernel` | runtime | default | 275996 B / 4210672 B | PASS (0.19s) | NOT RUN (no PS2 BIOS / pcsx2) | ok |
| `test_vu1_gcc` | runtime | default | 264420 B / 4210160 B | PASS (0.23s) | NOT RUN (no PS2 BIOS / pcsx2) | ok |
| `test_vu1_gcc_call` | runtime | default | 263556 B / 4210160 B | PASS (0.21s) | NOT RUN (no PS2 BIOS / pcsx2) | ok |
| `test_vu1_gcc_abi` | runtime | default | 263172 B / 4210160 B | PASS (0.19s) | NOT RUN (no PS2 BIOS / pcsx2) | ok |
| `test_vu1_gcc_abi2` | runtime | default | 263620 B / 4210160 B | PASS (0.19s) | NOT RUN (no PS2 BIOS / pcsx2) | ok |
| `test_vu1_bench` | runtime | default | 276268 B / 4210176 B | PASS (0.27s) | NOT RUN (no PS2 BIOS / pcsx2) | ok |
| `test_reject_noheap` | compile_fail | noheap | - | PASS | PASS (compile reject) | compilation terminated. |
| `test_reject_real16` | compile_fail | default | - | PASS | PASS (compile reject) | Error: Invalid real kind 16 at (1) |
| `test_vu1_conv` | runtime | default | 263140 B / 4210160 B | PASS (0.19s) | NOT RUN (no PS2 BIOS / pcsx2) | ok |
| `test_vu1_memhaz` | runtime | default | 263700 B / 4210160 B | PASS (0.19s) | NOT RUN (no PS2 BIOS / pcsx2) | ok |
| `test_vu1_itofsweep` | runtime | default | 264916 B / 4210160 B | PASS (0.21s) | NOT RUN (no PS2 BIOS / pcsx2) | ok |
| `test_vu1_branch` | runtime | default | 263364 B / 4210160 B | PASS (0.21s) | NOT RUN (no PS2 BIOS / pcsx2) | ok |
| `test_vu1_cast` | runtime | default | 263588 B / 4210160 B | PASS (0.19s) | NOT RUN (no PS2 BIOS / pcsx2) | ok |
| `test_vu1_busy` | runtime | default | 258980 B / 4210000 B | PASS (0.71s) | NOT RUN (no PS2 BIOS / pcsx2) | ok |
| `test_vu1_mul16` | runtime | default | 262500 B / 4210160 B | PASS (0.19s) | NOT RUN (no PS2 BIOS / pcsx2) | ok |
| `test_vu1_blas` | runtime | default | 262948 B / 4210160 B | PASS (0.21s) | NOT RUN (no PS2 BIOS / pcsx2) | ok |
| `test_vu1_blas_dot` | runtime | default | 262996 B / 4210160 B | PASS (0.21s) | NOT RUN (no PS2 BIOS / pcsx2) | ok |
| `test_vu1_dblbuf` | runtime | default | 260684 B / 4210128 B | FAIL (8.02s) | NOT RUN (no PS2 BIOS / pcsx2) | missing marker '__PS2_DONE__ 0'; missing 'SUMMARY failures=0' |
| `test_vu0_cstalign` | runtime | default | 255740 B / 4210304 B | PASS (0.19s) | NOT RUN (no PS2 BIOS / pcsx2) | ok |
| `test_vu1_reload` | runtime | default | 263196 B / 4210160 B | PASS (0.2s) | NOT RUN (no PS2 BIOS / pcsx2) | ok |
| `test_vu1_dblpipe` | runtime | default | 260556 B / 4210000 B | PASS (0.17s) | NOT RUN (no PS2 BIOS / pcsx2) | ok |
| `test_vu1_vbench` | runtime | default | 262164 B / 4210016 B | PASS (0.19s) | NOT RUN (no PS2 BIOS / pcsx2) | ok after retry (first: missing marker '__PS2_DONE__ 0'; missing 'SUMMARY failures=0') |
| `test_vu1_streamgemv` | runtime | default | 261372 B / 4210000 B | FAIL (0.19s) | NOT RUN (no PS2 BIOS / pcsx2) | missing 'SUMMARY failures=0'; forbidden 'FAIL ' present (retried; first: missing 'SUMMARY failures=0'; forbidden 'FAIL ' present) |
