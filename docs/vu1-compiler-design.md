# VU1 microcode compiler for a Fortran subset -- Design

Status: design draft.  Supersedes the kernel-selection parts of
[vu1-annotation-design.md](vu1-annotation-design.md): instead of picking
a pre-written kernel, the compiler emits VU microcode from the loop body.

## 1. Goal

Let a Fortran programmer write

```fortran
!$vu1 begin
do i = 1, n
  y(i) = a(i) + b(i) * s
end do
!$vu1 end
```

and run it on VU1 without writing microcode.  The compiler generates the
microprogram; the runtime moves data in (VIF1) and results out (EE
readback or GIF).

## 2. Scope of the first subset

- Loops over arrays with unit stride: elementwise maps
  (`y(i) = f(a(i), b(i), ..., scalars)`) and reductions
  (`s = s + a(i) * b(i)`).
- f: `+ - *`, `abs`, `max`, `min`, broadcast scalars.
- One loop per region, known at compile time in the region.

Out of scope initially: conditionals, indirect indexing, strided access,
nested loops, calls.

## 3. Target model

VU1 executes 64-bit micro instructions: an *upper* and a *lower* op issued
together, with separate pipelines (upper: FMAC/ADD/MUL/...; lower:
integer, memory, special).  Registers: 32 x VF (128-bit), 16 x VI,
ACC, Q, I, P, CLIP, status/masks; 16 KB data memory, 16 KB instruction
memory.

Constraints the compiler must respect:

- VF00 is the constant (0, 0, 0, 1); it is not writable.
- Upper and lower ops in the same instruction cannot depend on each other:
  the lower slot does not see the upper slot's result.
- Branches have a delay slot; the E bit ends the program and has a delay slot.
  Interlock/hazard rules are the hardware-measured ones in
  [vu-gcc-target.md](vu-gcc-target.md).
- Data memory holds parameters, inputs, outputs; addresses are qwords.
- `ilw`/`isw` address a qword; the `.x/.y/.z/.w` suffix selects the word.
- VU1 cannot DMA results back to EE memory (GIF out, or EE readback).

## 4. Pipeline

```
Fortran region
  -> front end: accept !$vu1 regions, build a small expression IR
  -> lowering: per-element expression DAG over "vector of 4"
  -> memory plan: assign data-memory offsets for params, inputs, output
  -> register allocation: VF/VI (spilling to data memory if needed)
  -> scheduling: pack upper/lower pairs, insert hazard NOPs
  -> encoding: 64-bit words (see scripts/vu1-asm.py for the ISA tables)
  -> emit: Fortran ucode module + call into ps2sdk_vu1_kernels runtime
```

The front end can reuse the existing `vu1pp` directive reader; the code
generator is new.

## 5. Runtime contract

Generated kernels use the same layout as the hand-written ones:

- qword 0: `[count, srcA, srcB, dst]` (parameter block);
- inputs follow, then the output area;
- the runtime (`ps2sdk_vu1_kernels`) DMAs in, starts the microprogram,
  polls the destination sentinel, and copies results back.

This keeps compiler output testable with the existing on-target harness.

## 6. Tooling without Python

The compiler is Fortran.  `scripts/vu1-asm.py` stays only as a reference
oracle during development: for each existing kernel the compiler should
reproduce the same instruction sequence, which is a convenient
cross-check because the Python assembler already encodes the ISA.

## 7. Milestones

- C0: expression lowering for `y(i) = a(i) + b(i)` reproducing the
  hand-written `add` kernel; compare word-for-word with the existing
  microcode.
- C1: broadcast scalars and `mul`/`scale`; reductions with the `mr32`
  horizontal sum (reproduce the `dot` kernel).
- C2: scheduling and hazard handling in Fortran (port the rules the
  Python assembler implements).
- C3: multiple statements per loop, more intrinsics (`abs`, `max`, `min`).
- C4: retire the hand-written ucode modules; `!$vu1` regions compile
  end-to-end.

## 8. Risks

- VU microcode correctness is hard to debug; the one-kernel-at-a-time
  cross-check against known-good hand-written kernels mitigates this.
- Dual-issue scheduling is where most performance and most bugs live;
  start with a conservative scheduler (one VU op per instruction, insert
  NOPs) and tune later.
- The 16 KB data memory limits tile sizes; the runtime must chunk.
- The output path (EE readback) is slow; the compiler should not promise
  what the hardware cannot deliver.

## 9. Relation to VU0

The `-mvu0` backend (GCC COP2 macro mode) already vectorizes ordinary
loops automatically and is the right default for BLAS.  The VU1 compiler
is for workloads that want the second VU and can keep data resident.
The `ps2_vu_omp` plugin has been retired: the backend now beats it on
every BLAS kernel (sgemv 150.6 vs 102.8 MFLOPS on hardware).
