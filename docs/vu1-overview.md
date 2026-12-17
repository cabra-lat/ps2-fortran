# VU1 for general-purpose work: the map

One place that lists every way VU1 is used in this project and points to
the document that owns each detail.  Nothing here is duplicated from the
deep-dive docs - follow the links.

## What VU1 is

The PS2's second vector unit: 128-bit SIMD (4 x 32-bit float lanes),
32 VF registers and 16 VI registers (`vi0` = 0, `vi1` = stack pointer,
`vi15` = return address; VI values are 16-bit effective), 16 KB data
memory (1024 qwords), 16 KB instruction memory (2048 64-bit bundles),
147 MHz, two issue slots per bundle (one upper FMAC/ADD/MUL, one lower
integer/memory/branch).  Unlike VU0 it has no macro mode: it always runs
microcode.  Exact register/ABI details are in
[vu-gcc-target.md](vu-gcc-target.md).

## Ways to program it

| Path | Use it for | Where it lives |
|------|------------|----------------|
| Hand-written microcode | perfectly tuned kernels | `tests/vu/*.vsm`, `.quad` kernels in `tests/src/test_vu1_*.f90` |
| `vu-elf` GCC target (C/Fortran) | general kernels from source | [vu-gcc-target.md](vu-gcc-target.md) |
| `!$vu1` annotation layer | source-level offload | [vu1-annotation-design.md](vu1-annotation-design.md), [vu1-compiler-design.md](vu1-compiler-design.md) |
| Runtime kernel library | ready-made kernels from the EE | `ps2sdk_vu1_kernels` in [ps2sdk-fortran.md](ps2sdk-fortran.md) |

Verified examples: BLAS saxpy and dot product compiled by `vu-elf` and
checked numerically on hardware (`test_vu1_blas`, `test_vu1_blas_dot`);
GCC-generated microcode matches the hand-written addk kernel
(`test_vu1_bench`).

## Data paths

- **In**: VIF1 DMA from EE memory (`UNPACK REF/CNT/DIRECT`); double
  buffering through `VIF1_BASE`/`VIF1_OFST` with `TOPS`/`XTOP` so the EE
  can fill the next buffer while the VU consumes the current one.
- **Out**: `XGKICK` to GIF/GS, or the EE reading VU1 data memory through
  the uncached window `0x1100C000`.  There is no VU1-to-EE DMA.
- **Microcode**: uploaded with VIF1 `MPG` commands.

The Fortran API (`ps2_vu1_upload_microcode`, `ps2_vu1_kick_batch`,
`ps2_vu1_init_double_buffer`, `vu1_submit`, `vu1_sync`, ...) and the
double-buffer model are documented in [ps2sdk-fortran.md](ps2sdk-fortran.md).

## Execution and completion

- Started by `MSCAL`/`MSCALF`/`MSCNT` from VIF1 packets; the E-bit ends a
  microprogram (verified on hardware).
- The VIF1 DMA chain completes before the VU stops, so chain completion
  is not a VU-completion signal; a kernel-written result sentinel is.
- Interrupt sources exist for VIF1 DMA completion and the VU1 E-bit
  (`INTC_VU1`) - the interrupt-driven overlap path is still open work.

## Good fits

Geometry (transforms, lighting, skinning, clipping, triangle setup,
particles), DSP/audio, physics, image processing, compression, crypto
primitives - anything that streams data in, keeps it resident, and
streams results out.  The canonical pipeline is double-buffered VIF1
input -> microprogram -> XGKICK output while the EE prepares the next
batch.

## Data-memory model (measured on hardware)

- Data memory is 1024 qwords (16 KB). The compiler's stack starts at the
  top (`$vi1 = 1024 - frame`), so globals belong in the LOW qwords (the
  RW demo keeps them at 0..14).
- Double buffering (EE Users Manual 6.3.8) uses `VIF1_BASE` / `VIF1_OFST`,
  set in that order: after the OFFSET command `TOPS := BASE` and the DBF
  flag (`VIF1_STAT` bit 7) is cleared.  Data is unpacked at `TOPS + addr`
  (with the FLG bit set).  At `MSCAL`, `TOP := TOPS` - which is what
  `XTOP` returns - `TOPS` becomes the other buffer and DBF toggles, so
  the microprogram always processes the buffer just written while the
  next unpack fills the other one.  Call `XTOP` once per transfer.
- The VIF unpack (`dbl_buf=.true.` = address relative to TOPS) is the
  reliable path INTO VU memory. Direct EE writes to the VU1 window are
  not observed by the VU (measured), while VU writes are observed by
  the EE - so do not use EE-written sentinels or pre-filled buffers.
- Static address offsets are BYTES: advance one qword with +16. A
  literal address can also be folded inconsistently (see
  [vu-gcc-target.md](vu-gcc-target.md)) - prefer runtime-derived
  addresses in kernels.
- Completion: a microprogram stops at its E-bit (`-mvu-end-irq` sets the
  interrupt bit too); the VIF DMA chain completing is NOT a VU signal.
  `MSCAL` stalls until the VU finishes. `VIF1_STAT`: bit 2 VEW, bit 7
  DBF, bit 8 VSS (STOP), bit 9 VFS (force break).
- `scripts/vu1emu.f90` runs kernel microcode on the host and validates
  kernel logic independently of hardware.

The full experimental log (including the still-open double-buffer
pipeline handshake) is in [ps2sdk-fortran.md](ps2sdk-fortran.md).

## Hard limits

1024 qwords of data and 2048 bundles of code per program, single
precision, no 32-bit integer multiply (16-bit VI), no gather/scatter, no
VU1-to-EE DMA.  The compiler-side consequences (LRA reload cycles on
large kernels, 16-bit integers, `mulsi3`) are tracked in
[vu-open-questions.md](vu-open-questions.md) and
[vu-lra-cycles.md](vu-lra-cycles.md).
