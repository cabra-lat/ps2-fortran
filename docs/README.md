# ps2-fortran Documentation Index

## Guides (`docs/`)
- [`docs/ps2sdk-fortran.md`](ps2sdk-fortran.md) — Companion pure-Fortran PS2SDK bindings (`use ps2sdk`: EE kernel, IOP/SIF, `scr_printf`, GS 2D/3D, DualShock 2 pad, MemCard, `audsrv`, `libcdvd`)
- [`docs/fpm-libraries.md`](fpm-libraries.md) — Cross-compiling ecosystem `fpm` packages for PlayStation 2 EE, tested package matrix, memory/I/O constraints, and why host cross-compilation is preferred over native GCC on EE
- [`docs/hardware-and-examples.md`](hardware-and-examples.md) — `ps2link` setup, TV screen (`scr_printf`), DualShock 2 controller (`libpad`), Memory Card (`libmc`/`hostfs`), and GS examples

## Technical Architecture & Verification Reports
- [`README.md`](../README.md) — Project overview, NixOS/Debian setup, toolchain bootstrap, and build flags
- [`SUBSET.md`](../SUBSET.md) — Tier 1 / Tier 2 / Tier 3 Fortran feature compatibility matrix
- [`PORTING-NOTES.md`](../PORTING-NOTES.md) — R5900 N32 ABI, non-IEEE FPU, `ps2link` `SleepThread` vs `Exit`, `_sbrk` / `-fps2-no-heap`, EE hardware timers
- [`BENCHMARKS.md`](../BENCHMARKS.md) — Real EE hardware cycle timings (`MATMUL`, `DOT_PRODUCT`, `SIN`) vs C `-O2` and COP2 VU0
- [`UPSTREAM.md`](../UPSTREAM.md) — Rationale and upstreaming scope for [`PATCHES/`](../PATCHES/) and [`PATCHES/ps2sdk/`](../PATCHES/ps2sdk/)
- [`tests/MATRIX.md`](../tests/MATRIX.md) — 25-test hardware verification and ELF footprint matrix
- [`tests/GFORTRAN-DG.md`](../tests/GFORTRAN-DG.md) — Filtered upstream GCC `gfortran.dg` suite results
