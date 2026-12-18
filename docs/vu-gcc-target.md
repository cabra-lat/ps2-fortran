# The vu-elf GCC target

A GCC backend for the PS2 Vector Unit, living beside the MIPS backend in
the same source tree.  It targets `vu-elf` and compiles C and Fortran
functions into VU microcode bundles (64-bit words holding one upper and
one lower operation).

Status: first working cut.

- `cc1` and `f951` build and run for `vu-elf`.
- C and Fortran compile to VU bundles: `iadd/isub/iaddiu`, `add/mul`
  (scalar and `V4SF`), `lq/sq/ilw/isw`, `ibne/ibeq/ibltz...`, jumps with
  delay slots, and `nop[E]` program end.
- Encodings are cross-checked against `scripts/vu1-asm.py` (the ISA
  oracle) and assemble with the PS2 MIPS assembler.
- Loop kernels run on PS2 hardware (`test_vu1_gcc`); calls, stack
  arguments, recursion and function pointers also pass on hardware
  (`test_vu1_gcc_call`, `test_vu1_gcc_abi`).
  BLAS kernels also pass numerically on hardware: saxpy (V4SF splat +
  `lq`/`sq`, `test_vu1_blas`) and dot product (vector accumulator,
  `test_vu1_blas_dot`), generated from `tests/vu/*.c`.  Constants in
  `.rodata` cannot be addressed from microcode (the section-relative
  immediate expression does not assemble), so kernels avoid constant
  vectors.
- Function calls: direct (`bal`) and indirect (`jalr`), returns with
  `jr`, stack frames, callee-saved registers.
- `__builtin_vu_xtop()` (C) reads the double-buffer top pointer `TOPS`
  into an integer register, so a kernel fed by a VIF1 double-buffered
  unpack can follow the buffer swap (`PATCHES/0036`).  The emitted
  `xtop $viN` is cross-checked against the ISA oracle.
- An argument marked `__attribute__((vu_stream))` is replaced by `XTOP`
  at function entry (one `xtop` in the prologue), so kernels address
  VIF-streamed data relative to TOPS without writing XTOP
  (`PATCHES/0041`).
- Open: LRA robustness for vectorized loops, VU0 memory size option.

## Register model

| Registers | GCC hard regs | Holds |
| --------- | ------------- | ----- |
| `$vf0`-`$vf31` | 0-127 (4 words each) | `SF`, `V4SF`, word moves |
| `$vi0`-`$vi15` | 128-143 | `SI` |

`$vf0` (constant `(0,0,0,1)`) and `$vi0` (zero) are fixed; `$vi1` is
reserved as the stack pointer.  Each bundle is emitted as a `.quad` data
directive in a `.vu_ucode` section: the microcode image is data that the
EE uploads to VU instruction memory.

## ABI: qword-addressed memory

VU data memory is addressed in **qwords**, so pointer values are qword
indices, not byte addresses.  C/Fortran code for this target therefore
must not rely on typed pointer arithmetic (`p + 4` on an `int *` adds 16
to the address register, i.e. 16 qwords).  The supported idiom is
integer qword arithmetic with explicit casts:

```c
int a = *(int *) 1;         /* qword 1, x lane */
int c = *(int *) 3;
for (i = 0; i < n; i++)     /* a, c, i are qword indices */
  *(v4sf *) (c + i) = *(v4sf *) (a + i) + *(v4sf *) (b + i);
```

Static displacements are converted to qword offsets by the backend
(`ilw.y 0($vi0)` etc.); the lane of a word access is chosen from the
static byte offset.  Whole-qword accesses (`lq/sq`) must be qword
aligned.

Arguments: integers in `$vi2-$vi5`, floats/vectors in `$vf1-$vf4`;
return values in `$vi2` / `$vf1`.

Known hazard: the same constant can be read as a qword index or as a byte
displacement depending on whether the backend materializes it in a
register.  `*(int *) 8` compiles to `iaddiu $vi2, $vi0, 8` + `ilw.x
0($vi2)` (qword 8, x lane) in one kernel but to `ilw.z 0($vi0)` (qword 0,
z lane - 8 *bytes*) in another, because a folded static displacement is
converted to (qword, lane) while a register-held pointer value is taken
as a qword index.  Prefer passing addresses as variables (not literals)
when the qword interpretation matters.

Root cause (2026-12-15): `vu_mem_off` splits a static `PLUS`
offset as BYTES into a qword offset plus lane, while a constant
address that was materialized in a register is used as a QWORD index.
So `*(int *) 8` means qword 8 in one compile and qword 0 lane z in
another.  A clean fix would canonicalize constant addresses to `(reg)`
before the split, which is not structurally distinguishable at emit
time, so it remains a documented ABI hazard.  Practical rule confirmed
with the VU emulator: static offsets are BYTES, so advance one qword with
+16 (`x[i+1]` for an int pointer, not `x[i] + 1`). The VU emulator
(`scripts/vu1emu.f90`) validates kernels independently of hardware: a
corrected double-buffer kernel behaves exactly as designed there while
the hardware still leaves an unexplained value in an EE-cleared counter
qword.

## Calls and stack frames

- Calls: direct `bal $vi15, target` and indirect `jalr $vi15, reg`;
  the return address is `$vi15` and returns are `jr $vi15`.
- The stack pointer `$vi1` is a qword index; the entry function sets it
  to `VU_STACK_TOP_QWORDS` (1024, the top of VU1 data memory: 16 KB =
  1024 qwords) and frames grow down.
- The argument pointer `$vi13` is a virtual register eliminated to the
  stack pointer with a byte offset equal to the frame size, so incoming
  stack arguments keep their addresses.
- Frame layout from the stack pointer up: outgoing arguments, local
  variables, saved callee-saved registers, saved return address.
- Callee-saved: `$vf30`-`$vf31`, `$vi6`-`$vi12` and `$vi14` (plus the
  return address).  Their slots are always reserved so the frame layout
  does not depend on register-allocation decisions; only live registers
  are actually saved.
- The entry point is `main` (or `MAIN__`) when present, otherwise the
  first call-graph root emitted: a stub at address 0 branches to it
  (the `.Lvu_entry` symbol) and it ends with the E bit instead of
  returning.  Functions are emitted callee-first, so the entry is not
  necessarily at address 0.
- Function addresses (function pointers) are loaded as `iaddiu reg,
  $vi0, sym` where the assembler resolves `sym` to its word address in
  the microcode section.

Forced options: `-fomit-frame-pointer`, `-fno-shrink-wrap` and
`-fno-delete-null-pointer-checks` (address 0 is ordinary memory).

## Building

```
mkdir build-vu && cd build-vu
../gcc/configure --target=vu-elf --enable-languages=c,fortran \
  --with-newlib --disable-multilib ...
make all-gcc
```

## Using

1. Compile with the `-S` driver of the vu-elf build (`xgcc -S k.c`).
2. Assemble the output with the PS2 MIPS assembler (the microcode is a
   data section): `mips64r5900el-ps2-elf-as -o k.o k.s`.
3. Extract the words:
   `mips64r5900el-ps2-elf-objcopy -O binary --only-section=.vu_ucode k.o k.bin`.
4. Upload and run them with `vu1_exec` from `ps2sdk_vu1_kernels`
   (`integer(c_int64_t)` array, params block at qword 0, inputs after,
   destination qword index for the sentinel/readback).

## File map

- `gcc/config/vu/vu.h` - target macros, register model, ABI.
- `gcc/config/vu/vu.md` - instruction patterns and bundle emission.
- `gcc/config/vu/vu.cc` - target hooks, argument passing, encoders.
- `gcc/config/vu/vu-protos.h` - shared prototypes.
- `gcc/config/vu/vu-modes.def` - `V4SF`.
- `gcc/common/config/vu/vu-common.cc` - common hooks.
- `gcc/config/vu/t-vu` - make fragment.

## Benchmark (real hardware)

addk kernel (dst = a + b over qwords), 256 qwords, 100 runs, timed on the
EE including the VIF1 DMA and handshake overhead. The GCC output matches
the hand-written kernel (`test_vu1_bench`); current timings are generated
from `benchmarks/results.json` in
[BENCHMARKS.md](../BENCHMARKS.md#vu1-microcode-vu-elf-gcc-vs-hand-written).

Note: `vu1_exec` detects completion by polling the first result qword,
which a kernel may write before its last store; read results back only
after the last written qword has changed (or add a settle delay).

## Vectorization

`V4SF` is the native vector type, and `-O3` autovectorizes simple
loops: `vadd` and a scaled copy compile to `add.xyzw`/`mul.xyzw` on
whole vectors.  The pieces that make this work:

- `TARGET_VECTORIZE_PREFERRED_SIMD_MODE` maps `SF` to `V4SF`
  (`MAX_FIXED_MODE_SIZE` is the 128-bit register).
- Misaligned accesses are only supported at 16-byte alignment, so the
  vectorizer peels instead of using unaligned `LQ`.
- Unsigned loop comparisons are expanded with a signed borrow sequence
  (VU branches compare against zero and are signed).
- Word-level `SF` load/store (`ILW`+`MFIR`, `MTIR`+`ISW`) so scalar
  epilogues can access elements at any word offset; `QI`/`HI` live in
  whole VI registers.
- `V4SF` constants come from the constant pool, and scalar broadcasts
  use `ADD` with an `FT` broadcast.

Known limitation: more complex vectorized loops (e.g. saxpy with a
broadcast scalar over three arrays) can still hit LRA reload cycles and
ICE; the register-file asymmetry between VI and VF needs more work.

Troubleshooting log for that LRA cycle (each was tried and reverted):

- SImode restricted to VI (no VF alternative): reload cycles appear for
  spilled address values instead.
- SImode allowed in VF with direct VI<->VF moves: works for simple
  kernels, still ICEs on complex loops.
- Larger callee-saved sets (VI6-VI12, VI14, VI15, VF30-31): fixed the
  simplest cases only.
- class_likely_spilled on VI, preferred_reload_class steering to the
  natural file, register_move_cost 8 for VI<->VF, a combined mov
  pattern with memory alternatives, IRA algorithms (priority/CB),
  hoist pressure, share slots, LRA remat, region settings, loop
  pressure and -fno-schedule-insns(2): no effect.
- Graphite loop passes on sgemv: more vector ops but also more scalar
  stores, no net win.

The remaining direction is a structural change (secondary reloads or a
register-class redesign), not a tuning knob.

## Tests

`scripts/check-vu-encodings.py` re-assembles every instruction the
compiler emits for the kernels in `tests/vu/` with the ISA oracle and
compares the encodings (196 instructions including branches, 0 mismatches).

`tests/vu/` holds the kernel sources of the VU1 GCC tests; run
`scripts/gen-vu-tests.sh` after a backend change to regenerate the
embedded microcode of `test_vu1_gcc`, `test_vu1_gcc_call` and
`test_vu1_gcc_abi`.

## Limitations

- Dual issue pairs an upper op with an immediately following lower op
  only when they are independent (register dependencies are tracked).
  The RTL scheduler runs with a two-slot reservation model (one upper,
  one lower per cycle), so upper and lower operations are interleaved.
- No `sibcall`, `alloca`, nested functions or exception handling.
- Call and branch targets must lie within +/-1024 bundles (11-bit
  offset) of the branch.
- `V4SF` memory accesses (`lq/sq`) must be qword aligned; `SF` supports
  word offsets via `ILW`+`MFIR` / `MTIR`+`ISW`.  All stack objects are
  qword aligned.
- Integer shifts only by constant counts (a chain of `IADD`s); integer
  multiply requires `__mulsi3`.
- Static memory offsets must be word multiples (qword accesses: qword
  multiples).

## Hardware notes (measured on a real PS2)

- The VI integer registers are 32 bits wide but only the lower halfword
  is used (VU instruction manual): integer values are effectively
  16-bit.  Loads and ALU results zero-extend the low halfword (measured:
  0x4000 + 0x4000 reads back as 0x00008000), and a value like -3 reads
  back as 0xFFFD.  Only full 32-bit accumulation (repeated shifts) can
  reach bit 31, so signed branches on 16-bit values are unreliable.
  Keep integer values
  (counts, addresses, indices) within 16 bits - qword addresses of the
  1024-qword data memory always fit.  This also explains why a 32-bit
  shift-add multiply cannot work on the VU.

- Dependent operations are mostly interlocked: probe kernels
  (producer, k NOPs, consumer, exact result check) show VI ALU->ALU,
  VI->ISW address, FMAC->FMAC, LQ->FMAC, LQ->SQ, ILW->ALU and
  MTIR/MFIR->consumer correct with the consumer in the bundle right
  after the producer.  Exceptions measured: a VI value read by a branch
  compare needs one NOP bundle, and an SQ storing an FMAC result needs
  one bundle of separation.  The processor description models the
  latter with a 2-cycle upper latency.  The backend therefore keeps one NOP bundle after VI/load
  producers and none after FMAC or memory consumers; this is
  conservative padding, since only the branch case is hardware-required.
- An upper-slot operation and a lower-slot operation in the *same*
  bundle cannot depend on each other: the lower slot does not see the
  upper slot's result.  The bundler never pairs them.
- Branch offsets are relative to the instruction in the delay slot
  (`target = cur + 1 + off`), verified on hardware.
- A word load right after a store of the same qword is safe, but a
  QWORD load (LQ) issued immediately after a store reads stale data and
  needs about two NOPs (measured on hardware).  Storing an FMAC result
  also needs one bundle of separation.  The processor description models
  both with a memory unit and a 2-cycle upper latency.
- ITOF0/FTOI0 convert only the first enabled destination lane per
  instruction (the VU manual describes an elseif chain over x..w, so a
  full mask still converts just .x).
- ITOF0/FTOI0 work as encoded (hand-written kernel: `itof0(7) = 7.0`,
  `ftoi0(2.75) = 2` on hardware; `tests/src/test_vu1_conv.f90`), and a
  generated distance sweep (`tests/src/test_vu1_itofsweep.f90`) shows
  LQ -> ITOF0 correct at every distance 0..11.  An earlier sweep that
  suggested failures at 9 and 11 NOPs was a test-driver artifact
  (out-of-bounds readback indices) and is retracted.
- The E bit ends the microprogram when executed; two NOPs are emitted
  after it, like the hand-written kernels.
- A runaway microprogram wedges VU1 (VIF1 then never completes and later
  tests fail).  `resetcheck` does not clear this.  Recover by
  force-resetting VU1 from the EE: write 1 to VIF1_FBRST
  (0x10003C10), then 0 - a small EE program doing that restores the
  machine (verified).

QImode memory accesses (open): the VU has no byte memory access, so a
QI load/store needs the containing word loaded with ILW/ISW and the byte
extracted/inserted.  Extraction needs a right shift by 8/16/24, which the
VU lacks (only constant left shifts are expanded); the practical sequence
is a float round trip (ITOF0, multiply by 2^-8k, FTOI0, IAND), but 2^-8k
constants cannot be addressed from microcode (.rodata is out of reach).
Options: build the scale factor with repeated VF division, or keep QI in
memory only for the aligned (lane x) case and mask with 0xFF.  This
blocks lsame/sasum-class routines.
