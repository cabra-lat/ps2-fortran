# VU1 annotation layer for Fortran -- Design

Status: design draft.  Companion to
[vu-backend-design.md](vu-backend-design.md) (VU0) and
[vu0-codegen-examples.md](vu0-codegen-examples.md) (generated code).
The follow-on design that compiles loop bodies to VU microcode instead of
selecting pre-written kernels is in
[vu1-compiler-design.md](vu1-compiler-design.md).

## 1. Goal

Let a Fortran programmer reach VU1 without writing C or Python tooling:

- select an existing, hand-written VU1 kernel from Fortran with an
  annotation or a library call;
- state the data movement (what goes in, what comes out) explicitly;
- optionally write new kernels in a small Fortran-hosted DSL later.

Everything in the chain must be implementable with the toolchain in this
repo: Fortran, C, and GCC plugins (C++).  No Python.

## 2. Background: what VU1 can and cannot do

VU1 is a 128-bit SIMD coprocessor (147 MHz) with 16 KB of micro
instruction memory and 16 KB of data memory.  Unlike VU0 macro mode it is
always programmed with microcode and runs asynchronously.

Data paths:

- **In**: EE and VU1 are connected by VIF1 DMA (`vuomp_vu1_upload`,
  `vuomp_vu1_kick` in `libvuomp`).  This direction is cheap and
  double-bufferable.
- **Out**: there is no VU1-to-EE DMA.  Results either go to the GS
  through GIF (`XGKICK`), or the EE reads VU1 data memory through the
  uncached memory window.  This is the fundamental limit for compute
  kernels that must return arrays.

So VU1 is a good fit for pipelined kernels with a lot of compute per
byte and a streaming output (vertex processing is the canonical case),
and a poor fit for small round-trip calls.

## 3. Three levels of Fortran interface

### Level A -- kernel-selection annotation

```fortran
!$vu1 kernel(axpy)
do i = 1, n
  y(i) = y(i) + a * x(i)
end do
```

The loop is matched against a kernel table.  If it matches, the compiler
emits:

1. the DMA setup for `x`, `y`, and the scalar `a`;
2. an upload/kick of the kernel microcode;
3. the result path declared by the kernel entry.

If it does not match, the loop compiles as ordinary EE code (with a
warning under `-Wvu1`).

### Level B -- explicit region

```fortran
!$vu1 begin kernel(axpy), double_buffer
!$vu1 in    x(1:n)
!$vu1 inout y(1:n)
!$vu1 scalar a
  do i = 1, n
    y(i) = y(i) + a * x(i)
  end do
!$vu1 end
```

The region form makes the DMA contract visible and is the form we would
standardise first, because the in/out declaration is exactly what the
runtime needs and what a reader must know.

### Level C -- kernel library API (no annotation)

```fortran
use vu1_kernels
call vu1_axpy(n, a, x, y)
```

A thin Fortran wrapper over `libvuomp`'s VIF1 runtime plus a microcode
table.  No compiler changes at all; this is the first thing to ship and
is what the annotation levels would lower to.

## 4. Existing reference implementation

`examples/vu1_demo/` is already a working Level-C VU1 program validated on
hardware (`vu1_demo_hw.png`): pure Fortran, using `ps2sdk`/`ps2sdk_vu` for
the VIF1 packet building and double-buffered XGKICK, with the microcode
stored as an `integer(c_int64_t), parameter` array in
`src/vu1_lit3d_ucode.f90`.

Its only Python dependency is one-time assembly of the microcode
(`scripts/vu1-asm.py` from `src/vu1_lit3d.vsm`); the generated Fortran file
is checked in, so the demo builds without Python as long as the `.vsm`
does not change.  P0-P2 should reuse this code path rather than invent a
new one.

## 5. P0 status: a VU1 kernel runs from pure Fortran

`tests/src/test_vu1_kernel.f90` (with microcode in
`tests/src/vu1_memcpy_ucode.f90`) is a working P0 kernel, validated on
hardware:

- VIF1 DMA moves an integer parameter block plus float data into VU1
  data memory;
- a hand-written microprogram (`vu1_memcpy`) copies qwords inside VU1
  memory;
- the EE reads the result back from VU1 data memory and checks it.

Findings worth carrying forward:

- **EE view of VU1 memory (measured)**: micro memory is visible at
  `0x11008000` and data memory at `0x1100C000`.  The `vif_registers.h`
  constants `VU1_MEM1_START` / `VU1_MICROMEM1_START` are the other way
  around from what the hardware shows.
- **`ilw`/`isw` address a qword and the `.x/.y/.z/.w` suffix selects the
  word** inside it, e.g. `ilw.y VI02, 0(VI00)` reads word 1 of qword 0.
- **Do not store integer bit patterns through floating-point registers**:
  the R5900 FPU flushes denormals, so an integer like 3 stored as a
  `real` becomes 0.  Parameter blocks must be integer arrays.
- The VU `E` bit must not land in a branch delay slot; write an explicit
  `NOP` after the branch before `NOP[E]`.

## 6. Microcode as Fortran data

VU microcode is 64-bit instruction words (two 32-bit halves: upper and
lower VU pipelines).  Instead of depending on an assembler:

- kernels are stored as `integer(c_int64_t), parameter ::` arrays in
  Fortran modules;
- a small Fortran assembler (mnemonic string -> word) can be written for
  the subset we use, and run at build time or by hand;
- `scripts/vu1-asm.py` remains as a reference for the encoding but is not
  part of the supported chain.

Example kernel table:

```fortran
module vu1_axpy_ucode
  use iso_c_binding
  implicit none
  integer(c_int64_t), parameter :: axpy_ucode(*) = [ ... ]
end module
```

## 7. Tooling without Python

| Piece              | Implementation                                          |
|--------------------|---------------------------------------------------------|
| directive parsing  | GCC plugin pragma (`register_pragma`, C++) or a Fortran preprocessor |
| loop -> kernel     | plugin pattern match on GIMPLE, kernel table in C++/Fortran |
| microcode          | Fortran `parameter` arrays; optional Fortran assembler   |
| runtime            | `libvuomp` VIF1 API (C) + Fortran wrappers (`ps2sdk_vu`) |
| test harness       | `tests/run-tests.py` (existing, Python is only the runner) |

Note that the existing test runner is Python; the constraint here is on
the *toolchain* that produces code, not on developer scripts.  If that is
also unacceptable, the runner can be ported to Fortran or shell.

## 8. Data-path contract

A kernel entry declares:

- input buffers (EE addresses), scalar parameters;
- output kind: `gif` (streamed to the GS), `vu_mem` (read back through
  the uncached window), or `none`;
- the size of the VU1 data-memory working set (<= 16 KB, usually split
  into two buffers for double buffering).

The runtime never guesses: if a kernel declares `vu_mem` output, the
Fortran wrapper performs the readback; if it declares `gif`, the caller
must have set up the GS environment.

## 9. Phases

Implemented so far (P0):

- `ps2sdk_vu1_kernels` (`vu1_copy_qwords`, `vu1_add_qwords`, generic for
  `real(4)` and `integer(4)`) in `ps2sdk-fortran`, backed by the checked-in
  microcode modules `ps2sdk_vu1_ucode` and `ps2sdk_vu1_ucode_add`;
- `scripts/vu1pp.f90`, an annotation preprocessor written in Fortran
  supporting the `copy` and `add` kernels:

  ```fortran
  !$vu1 kernel(copy) dst(y) src(x) n(n)
  do i = 1, n
    y(i) = x(i)
  end do
  ```

  becomes `call vu1_copy_qwords(y, x, n)`.  The optional loop is checked
  against the kernel template (bound and body), so the annotation cannot
  silently disagree with the code it replaces.  It is pure Fortran:

  ```sh
  gfortran -O2 scripts/vu1pp.f90 -o vu1pp
  vu1pp < app.f90 > app_expanded.f90
  ```



- **P0**: Fortran kernel library (Level C) for one simple kernel (copy
  or axpy) using existing validated microcode and the `vuomp_vu1_*`
  runtime.  Deliverable: `ps2sdk-fortran` module + on-target test.
- **P1**: `!$vu1 kernel(...)` loop annotation in the plugin, matching
  a table of P0 kernels, with scalar fallback.
- **P2**: region form with explicit `in`/`inout`/`scalar` clauses.
- **P3**: mini-DSL for writing new kernels in Fortran, plus a Fortran
  microcode assembler if needed.

## 10. Testing

- On-target correctness for each kernel against a scalar Fortran
  reference (same pattern as `ps2blas/test`).
- The test suite hook already supports per-test extra flags, so a
  `test_vu1_kernels` entry can be added to `tests/manifest.json`.
- Benchmarks against the VU0 backend and the plugin for the same kernels
  to justify each VU1 kernel.

## 11. Risks / open questions

- The output path is the dominant cost for anything that must return data
  to the EE; kernels should be chosen accordingly.
- Micro instruction memory is 16 KB and data memory is 16 KB -- tiling
  and double buffering must be designed per kernel.
- A VLIW microcode assembler in Fortran is a sub-project of its own; the
  P0-P2 phases only need pre-assembled words.
- The EE must synchronise with VU1 (MSCAL completion, XGKICK completion);
  the runtime handles DMA completion but the model must be documented.
- The annotation layer selects and parameterises kernels; compiling
  arbitrary loops to VU1 microcode is the separate `vu-elf` GCC target
  (see [vu-gcc-target.md](vu-gcc-target.md)).
