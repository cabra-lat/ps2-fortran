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
- Straight-line kernels run on PS2 hardware through `vu1_exec`.
- Open: hardware validation of loop kernels, dual-issue bundling,
  calls/stack ABI.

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

## Limitations

- One operation per bundle (no dual-issue packing yet); explicit NOP
  padding provides the pipeline hazard distances.
- No calls, no general stack frame yet; leaf functions only.
- Integer multiply/shift only as constant-folding sequences.
- Memory addressing requires qword-multiple static offsets.

## Hardware notes (measured on a real PS2)

- The VU does not interlock dependent operations: a consumer placed too
  close to a producer reads a stale value (no stall, no fault).  The
  reference scheduler in `scripts/vu1-asm.py` models VF results ready
  after 4 cycles and VI after 2; the backend pads conservatively (4 NOPs
  after most producers).
- Branch offsets are relative to the instruction in the delay slot
  (`target = cur + 1 + off`), verified on hardware.
- The E bit ends the microprogram when executed; two NOPs are emitted
  after it, like the hand-written kernels.
- A runaway microprogram wedges VU1 (VIF1 then never completes and later
  tests fail).  `resetcheck` does not clear this.  Recover by
  force-resetting VU1 from the EE: write 1 to VIF1_FBRST
  (0x10003C10), then 0 - a small EE program doing that restores the
  machine (verified).
- Open: loop kernels compiled by the backend still wedge VU1 although
  every construct passes in isolation (encodings, branch semantics,
  parameter layout, lq/add/sq, load-to-branch, NOP distances).
