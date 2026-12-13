# ps2-fortran Documentation Index

## Guides (`docs/`)
- [`docs/ps2sdk-fortran.md`](ps2sdk-fortran.md) — Companion pure-Fortran PS2SDK bindings (`use ps2sdk`: EE kernel, IOP/SIF, `scr_printf`, GS 2D/3D, DualShock 2 pad, MemCard, `audsrv`, `libcdvd`)
- [`docs/fpm-libraries.md`](fpm-libraries.md) — Cross-compiling ecosystem `fpm` packages for PlayStation 2 EE, tested package matrix, memory/I/O constraints, and why host cross-compilation is preferred over native GCC on EE
- [`docs/hardware-and-examples.md`](hardware-and-examples.md) — `ps2link` setup, TV screen (`scr_printf`), DualShock 2 controller (`libpad`), Memory Card (`libmc`/`hostfs`), and GS examples

## VU Compiler & Backend Docs (`docs/`)
- [`docs/vu-backend-design.md`](vu-backend-design.md) — VU0 `-mvu0` vector backend design, cost model, and status
- [`docs/vu0-codegen-examples.md`](vu0-codegen-examples.md) — Generated VU0 assembly next to the Fortran that produced it
- [`docs/vu1-overview.md`](vu1-overview.md) — VU1 for general-purpose work: every way to program it, data paths, limits, and where each detail is documented
- [`docs/vu1-annotation-design.md`](vu1-annotation-design.md) — VU1 annotation layer and kernel library design
- [`docs/vu1-compiler-design.md`](vu1-compiler-design.md) — VU1 microcode compiler for a Fortran subset
- [`docs/vu-gcc-target.md`](vu-gcc-target.md) — The `vu-elf` GCC target: register model, ABI, calls, vectorization, and measured hazards
- [`docs/vu-lra-cycles.md`](vu-lra-cycles.md) — Open LRA reload-cycle issue on the VU target: mechanism and redesign options
- [`docs/vu-open-questions.md`](vu-open-questions.md) — Handoff for the open VU questions: conversions, 16-bit VI integers, mulsi3, LRA, sgemv, overlap, console recovery

## Technical Architecture & Verification Reports
- [`README.md`](../README.md) — Project overview, NixOS/Debian setup, toolchain bootstrap, and build flags
- [`SUBSET.md`](../SUBSET.md) — Tier 1 / Tier 2 / Tier 3 Fortran feature compatibility matrix
- [`PORTING-NOTES.md`](../PORTING-NOTES.md) — R5900 N32 ABI, non-IEEE FPU, `ps2link` `SleepThread` vs `Exit`, `_sbrk` / `-fps2-no-heap`, EE hardware timers
- [`BENCHMARKS.md`](../BENCHMARKS.md) — Real EE hardware cycle timings (`MATMUL`, `DOT_PRODUCT`, `SIN`) vs C `-O2` and COP2 VU0
- [`UPSTREAM.md`](../UPSTREAM.md) — Rationale and upstreaming scope for [`PATCHES/`](../PATCHES/) and [`PATCHES/ps2sdk/`](../PATCHES/ps2sdk/)
- [`tests/MATRIX.md`](../tests/MATRIX.md) — Per-test hardware verification and ELF footprint matrix
- [`tests/GFORTRAN-DG.md`](../tests/GFORTRAN-DG.md) — Filtered upstream GCC `gfortran.dg` suite results
