# VU0 Vector Backend for GCC/MIPS (R5900) -- Design

Status: implemented.  Superseded the former `gcc-plugin/ps2_vu_omp`
OpenMP-SIMD + GIMPLE-plugin path, which has been retired.

Worked examples of the generated code (Fortran snippets next to the
assembly) are in [vu0-codegen-examples.md](vu0-codegen-examples.md).
The separate VU1 annotation layer is designed in
[vu1-annotation-design.md](vu1-annotation-design.md).

## 1. Motivation

The retired plugin lowered only loop shapes it recognised, and only when the
source carried `!$omp simd` / `#pragma omp simd`.  Its measurements on a real
PS2 with the single-precision BLAS in `ps2blas/` have been superseded by the
backend numbers in section 8 below and in [BENCHMARKS.md](../BENCHMARKS.md).

Two ceilings are visible: (a) plain reference-BLAS loops without directives are
never touched, and (b) the runtime issues a `jal` per 4 elements, so even a
matched loop is call-bound.  A backend that models VU0 as a vector ISA would let
GCC's own vectorizer handle arbitrary vectorizable float loops, and would let
the scheduler/register allocator keep COP2 instructions together.

## 2. VU0 macro-mode constraints

- 32 VF registers, 128 bits each; `vf0` is not a general zero register --
  its w lane is the constant 1.0 (`ps2_math_cop2.S:52`).
- `lqc2`/`sqc2` require 16-byte alignment.
- Float only: no integer vector arithmetic in macro mode.
- No gather/scatter; only contiguous unit-stride vector loads/stores.
- No mask-producing vector compares (only the CLIP flag); masked/conditional
  vector code is out of reach.
- High latency and interlock with the EE pipeline; 4-wide throughput is only a
  win if the loop body is big enough.

## 3. Scope / non-goals

In scope:
- `V4SFmode` (128-bit float) vectorisation of countable loops.
- Contiguous loads/stores, add/sub/mul, FMA (`vmad`), sqrt/rsqrt.
- `+` reduction (dot/sum) as a best-effort pattern.
- Correct fallback to scalar for anything unsupported.

Out of scope (v1):
- Integer vectors (note: R5900 also has unmodelled MMI; a separate GPR-based
  vector mode is possible but orthogonal).
- Gather/scatter, masked loops, vector compares, min/max via compares.
- Automatic VU1 microprogram generation (that is a different execution model:
  DMA + instruction memory, not COP2 macro mode).

## 4. Backend design

### 4.1 Target flag and modes

- Add `-mvu0` (TARGET_VU0) for R5900, default off.
- Reuse/define `V4SFmode` if the MIPS backend does not already provide a
  128-bit float mode usable without MSA.  Set
  `TARGET_VECTOR_MODE_SUPPORTED_P(V4SFmode) = true` under `-mvu0`.
- `UNITS_PER_SIMD_WORD` = 16 under `-mvu0`.

### 4.2 Register file

- New register class `VU0_REGS` holding 32 128-bit registers mapped to COP2
  data registers.  COP2 is a separate file from GPR/FPR, so it needs its own
  `HARD_REG_SET`, class, and constraints.
- VF registers are call-clobbered; no V4SF values cross calls in v1 (vectors
  live only inside a loop).  Spilling uses `sqc2`/`lqc2` to the stack.
- `vf0` must be excluded from allocation or handled specially (its w lane is
  1.0), which means the allocator needs a reserved hard register.

### 4.3 Moves and memory

- `movv4sf` reg-reg: VU has no plain move; use `vmul.xyzw d,s,vOne` with a
  reserved all-ones register, or build a zero register once per function with
  `vsub.xyzw vZero, vf0, vf0` and use `vadd.xyzw d,s,vZero`.
- Load: `lqc2 d,0(addr)`; store: `sqc2 s,0(addr)`.  These are the only
  aligned vector accesses.
- `movmisalignv4sf`: expand to scalar `lwc1`/`swc1` lane assembly (correct but
  slow), or rely on the vectorizer's alignment peeling so the vector loop is
  always aligned.  Prefer peeling; keep the scalar expansion as a correctness
  fallback.
- `vec_load_lanes`/`vec_store_lanes` for interleaved groups: only the
  unit-stride case maps cleanly.

### 4.4 Arithmetic

- `addv4sf3` -> `vadd.xyzw`, `subv4sf3` -> `vsub.xyzw`, `mulv4sf3` ->
  `vmul.xyzw`, `negv4sf2` -> `vsub.xyzw d,vZero,src`.
- FMA: `vmad.xyzw d,a,b,c` computes `a*b+c`; expose as `fmasf4` so the
  vectorizer can contract `mul`+`add`.
- `sqrtv4sf2`/`rsqrtv4sf2` via the Q register sequence (`vrsqrt`, `vwaitq`,
  `vdiv`/`vmulq`), likely a multi-instruction expander.
- No abs/max/min vector patterns in v1 unless a cheap sequence is found.

### 4.5 Reductions

GCC's vectorizer ends reductions with `reduc_plus_scal_v4sf` etc.  VU has no
cheap horizontal add.  Options:
- Extract lanes (`mfvfc2`/`qmfc2` + scalar `add.s`) -- correct, moderate cost.
- Dot trick: `vmul.xyzw t,v,ones` then `vaddx/y/z/w` chain into a scalar.
- v1: implement `reduc_plus_scal_v4sf` by lane extraction; measure.  If it
  loses to the hand-written `ps2_cop2_dot_n4`, keep dot as a library call.

### 4.6 Cost model

- Extend `mips_rtx_cost_data` / `TARGET_VECTORIZE_COST` for V4SF ops with COP2
  latencies.
- Require known 16-byte alignment or enough trip count to amortise peeling.
- Bias against vectorising tiny loops where the per-loop VU setup dominates.
- Prefer V4SF only when the loop body has several vector ops (memory-bound
  loops like copy should stay scalar, matching the measured 0.72x for scopy).

### 4.7 Alignment and peeling

- Set `TARGET_VECTORIZE_PREFER_ALIGNED`; let the vectorizer peel to a 16-byte
  boundary so `lqc2`/`sqc2` are always aligned.
- Ensure `-mfix-r5900` padding still applies to the generated vector loop
  (R5900 short-loop erratum).

## 5. Alternatives

- Extend the GIMPLE plugin (retired): it was cheap and safe, but
  pattern-limited and directive-driven.
- MMI vector mode on GPR pairs: R5900's 128-bit integer SIMD is unmodelled by
  GCC too, and works on integers; it would complement (not replace) VU0 for
  integer/branchless code.
- Hand-written VU1 microprograms for the hot BLAS kernels: biggest peak
  throughput, but no compiler integration and a very different programming
  model.

## 6. Testing plan

- GCC testsuite `vect` tests under `-mvu0` on the EE toolchain.
- Official BLAS testers (`sblat1/2/3`) on target via hostfs -- these already
  pass on the host against the assembled `ps2blas` library.
- `ps2blas/bench` (EE scalar vs the `-mvu0` backend).
- PCSX2 for fast iteration, real PS2 for sign-off (PCSX2 is not cycle
  accurate).

## 7. Milestones

- M0 [DONE]: `-mvu0`, V4SF mode, VU0 register class, `lqc2`/`sqc2` move
  patterns, add/sub/mul.  Hardware-validated.
- M1 [DONE]: the vectorizer versions loops for alignment and emits a
  scalar fallback, which is the right strategy for VU0.  `movmisalign` is
  deliberately not implemented: VU0 has no unaligned quad load/store, so a
  fallback would be a long scalar sequence.  With `PATCHES/0036`
  (unroll-and-jam) the versioned loops reach 150.6 MFLOPS on `sgemv`, so
  no cost-model tuning is needed for the BLAS kernels.
- M2 [PARTIAL]: `+` reduction works with `-ffast-math` (vector accumulator
  kept in COP2, `vec_extract` through memory).  FMA is not worthwhile on
  VU0 (VMADD needs a prefilled ACC, so it never saves an instruction).
  `vsqrt`/`vdiv` do execute in macro mode on hardware, but a 4-lane sqrt
  needs one serialized divide-unit pass per lane (`vwaitq` each time) and
  measured 40% slower than scalar `sqrt.s` (2.45M vs 1.75M ticks), so
  `sqrtv4sf2` is deliberately not provided.
- M3 [PARTIAL]: `sblat1` passes on target with the backend.  `sblat2/3`
  are blocked by the testers' own non-IEEE FP assumptions on the R5900,
  not by the backend.  Benchmarks against the plugin are done.
- M4 [DONE]: with alignment versioning in place and `PATCHES/0036`
  (Graphite identity + unroll-and-jam at `-mvu0 -O3`), the backend now
  beats the plugin on `sgemv` too (150.6 vs 102.8 MFLOPS on hardware),
  so the plugin is no longer needed for any kernel.

## 8. Status snapshot

M0 is reached on real hardware: the `-mvu0` backend vectorises
`add/sub/mul` array loops to `lqc2`/`vadd`/`sqc2` (and `vmul`/`vsub`),
with runtime alignment checks around the vector loop and a correct scalar
fallback for unaligned offsets.  `$vf0` is kept fixed, V4SF occupies one
COP2 register, and vector constants go through the constant pool (or are
loaded from memory) rather than an impossible `$0` move.

`ps2blas` compiled with the backend (no plugin) passes the on-target test
suite, and `sblat1` rebuilt with the backend passes 13/13 on hardware.
A VU0 `vec_extract` through memory keeps reduction accumulators in COP2
registers, so with `-ffast-math` the vectorised `sdot` matches the plugin.

Benchmarks (real PS2, same sources).  The plugin columns are `-O2`
(its normal build) and `-O3`; the backend columns are `-O3` and
`-O3 -funroll-loops` (with `-ffast-math` for `sdot`).  Canonical generated
`ps2blas` numbers are in [BENCHMARKS.md](../BENCHMARKS.md); this table adds
the plugin/backend flag comparison:

| kernel | scalar | plugin -O2 | plugin -O3 | backend -O3 | backend -O3+unroll |
|--------|--------|-----------|-----------|-------------|--------------------|
| saxpy  | 60.7 ns/e | 28.8 ns/e | 28.1 ns/e | 31.1 ns/e | 23.9 ns/e |
| sdot   | 47.1 ns/e | 26.2 ns/e | 25.5 ns/e | 41.1 ns/e | 25.3 ns/e |
| sscal  | 37.4 ns/e | 13.6 ns/e | 13.0 ns/e | 14.3 ns/e | 11.1 ns/e |
| scopy  | 23.2 ns/e | 23.2 ns/e | 23.2 ns/e | 23.2 ns/e | 23.2 ns/e |
| sgemv  | 40.8 MFLOPS | 102.8 | 109.4 | 57.2 | 86.7 |
| sger   | 40.7 MFLOPS | 101.2 | 108.6 | 103.3 | 129.0 |
| sgemm  | 40.8 MFLOPS | 92.9 | 98.1 | 119.3 | 125.0 |

This table is a historical snapshot from before `PATCHES/0036`: at that
point the plugin was still ahead on `sgemv`, because the unknown 16-byte
alignment of `Y` and `A(:,J)` forced mixed scalar/vector codegen in the
backend (`scopy` is memory-bound).  Tried on `sgemv` before the fix:
`-ffast-math`, `-funroll-loops`, `-fvect-cost-model=unlimited`,
`--param vect-max-peeling-for-alignment=64`, and the Graphite passes
(`-floop-interchange`, `-floop-nest-optimize`, `-fgraphite-identity`).
After adding a VU0 pipeline model to `5900.md` (COP2 ALU latency 4,
load/store 2), the best pre-0036 backend numbers were
`-O3 -ffast-math -funroll-loops`: saxpy 21.7 ns/e, sdot 25.2 ns/e,
sscal 10.1 ns/e, sgemv 86.7 MFLOPS, sger 147.8 MFLOPS, sgemm 155.7 MFLOPS.

The remaining `sgemv` gap was not a codegen gap: the (now retired)
plugin did not emit VU instructions there, it lowered the inner loop to a
call to the hand-written `vuomp_vu0_axpy` kernel.  The backend's own axpy
loop runs at the same per-element speed as the `saxpy` benchmark, i.e. it
is already VU-throughput limited (VU0 runs at half the EE clock).

That gap is now closed.  A micro-benchmark showed the backend's column
code is within 4% of the hand kernel (106 vs 111 MFLOPS) and that the
loss was in the outer loop: one `y` load/store per matrix column and a
serialized stream of A misses.  `PATCHES/0036` enables Graphite identity
plus unroll-and-jam at `-mvu0 -O3`, which jams the column loop by two:
one Y load/store serves two A columns and the scheduler gets two
independent A streams.  On hardware the N-form `sgemv` now measures
150.6 MFLOPS (`-O3 -mvu0 -ffast-math -funroll-loops`; 123.6 without
`-funroll-loops`) versus 102.8 for the plugin and 40.4 for the scalar
reference, and `sger`/`sgemm` stay at 144.8/143.9.  The ps2blas test
suite passes on hardware with the new defaults.

A compile sweep of the GCC `vect` testsuite shows no VU0-specific ICEs:
with and without `-mvu0` exactly one test ICEs (`bb-slp-56.c`, a
pre-existing 16-byte struct ABI issue), and 756 tests compile cleanly in
both modes.  V4SF arguments and return values are passed by reference
under `-mvu0`, since they cannot round-trip through the GPRs the n32 ABI
would use.

## 9. Risks / open questions

- `vf0.w = 1.0` and the absence of a plain vector move force a reserved
  constant register and complicate reg allocation.
- Horizontal reductions may never beat the hand-written dot.
- The vectorizer may generate misaligned accesses or vector compares that
  cannot be lowered; the cost model and `TARGET_VECTORIZE_*` hooks must veto
  those early.
- 32 VF registers is tight; spills to memory are expensive.
- Maintaining a GCC backend patch against a pinned toolchain has an ongoing
  rebase cost (the repo already pins GCC 15.2.0).
- No integer vector support means many BLAS index/packing loops stay scalar.
