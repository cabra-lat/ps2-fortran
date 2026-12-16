# Open VU questions and how to continue

Status snapshot: the vu-elf GCC target builds and passes the VU tests on
hardware (see `tests/MATRIX.md`), the ISA cross-checker verifies every
emitted instruction, and the remaining work below is either design-level
or needs VU1 interrupt work.

## 1. int<->float conversions - RESOLVED

The patterns work (ITOF0/FTOI0 through a stack scratch qword).  The long
investigation was confounded by test drivers, not hardware: the final
failure was a test kernel using byte-scaled address arithmetic that the
ABI does not support (dynamic address parts are qword counts).  With
ABI-correct addressing the loop test passes on hardware
(tests/src/test_vu1_cast.f90).  Note ITOF0/FTOI0 convert only the first
enabled destination lane per instruction (elseif semantics).

## 2. VI integer registers are 16-bit effective

The VU manual: "The Integer data registers are 32 bits wide but only
the lower halfword is used as the integer registers".  Loads
zero-extend, ALU results sign-extend the low halfword (a -3 reads back
as 0xFFFD).  Keep counts/indices/addresses within 16 bits; the 1024
qword addresses always fit.  Any SImode code assuming full 32-bit
integers is wrong on the VU.

## 3. __mulsi3 cannot be 32-bit

With 16-bit VI registers the MSB-first shift-add needs only 16
iterations and works on 16-bit operands.  A 32-bit multiply is not
possible with plain integer ops - options: a 16-bit multiply, or use
the VF float multiply for operands that are exactly representable.

SImode bitwise AND and OR used to lower to `__andsi3`/`__iorsi3` libcalls
that libgcc does not provide for `vu-elf`; `PATCHES/0037` and `0038` add
the `iand` and `ior` patterns plus a `xorsi3` expander (`(a|b)-(a&b)`),
with encodings verified against the ISA oracle.  The VU has no
right-shift instruction at all
(only a constant left shift is expanded, as IADD doublings), so both
constant and variable right shifts rely on libgcc.

## 4. LRA reload cycles on complex vectorized loops

See `docs/vu-lra-cycles.md`: the cycle mechanism, every attempted lever,
and three redesign options (secondary reloads, class redesign, keeping
SImode out of VF).

## 5. sgemv (the last kernel where the plugin wins) - RESOLVED

Auto-vectorization now beats the plugin on hardware (ps2blas bench,
sgemv N-form 128x128): scalar reference 40.4, `-mvu0 -O3` backend 150.6,
plugin 102.8 MFLOPS.  Two pieces make it work:

- The N-form inner loop vectorizes with a runtime alignment check
  `(y|a) & 15 == 0` (loop versioning, `PATCHES` already had this), so
  both `lqc2` A and `lqc2`/`sqc2` Y are aligned instead of only one side.
- `PATCHES/0036` enables Graphite identity + unroll-and-jam at
  `-mvu0 -O3`, which jams the column loop by 2: one Y load/store serves
  two A columns, doubling Y reuse and giving the scheduler two
  independent A streams while streaming A (87 -> 124 MFLOPS; 150 with
  `-funroll-loops`).

The ps2blas test suite passes on hardware with the new defaults, and
the plugin now loses on every benchmarked kernel.  Historical notes on
the earlier alignment attempts are in `docs/vu-backend-design.md`.

## 6. VU0/VU1 overlap

Measured overlap is 1.05 (no real overlap): four VU0 COP2 chunks next to
a VU1 kernel cost the same as alone.  Findings from the async attempt:

- The VIF1 DMA chain completes before the VU stops, so the DMA busy bit
  is not a completion signal; the kernel's result sentinel (written
  last) is.
- `VIF1_STAT` bit 7 is DBF (double-buffer flag), not a VU-halted bit
  (PCSX2 Vif.h): the useful bits are 2 = VEW (E-bit wait: the VIF is
  waiting for the VU - the VU-completion signal), 8 = VSS (stopped by
  STOP) and 9 = VFS (stopped by ForceBreak; set after a force break,
  which therefore does work).  Earlier notes calling bit 7 a halt bit
  were wrong.
- Re-kicking before the previous kernel really finished corrupts the
  running microprogram; it can then spin for seconds and ps2link stops
  answering until it ends.  That is the observed "wedge" - not the exit
  path: calling the SDK exit does not stop VU1 either way.
- The attempt exposed a real backend bug: a V4SF constant-pool entry was
  only 8-byte aligned, so the vectorizer's `LQC2` of a splat constant
  raised an EE address error.  Fixed by `TARGET_STATIC_RTX_ALIGNMENT` in
  `PATCHES/0029`; the pipeline test now runs to completion.
- Benchmark caution: `y = x*y + y` overflows to Inf/NaN after a few
  repetitions and the non-IEEE R5900 FPU is then much slower, which
  inflated later phases; the bench now uses a stable recurrence.

True overlap needs the VIF interrupt path and/or VIF1 double buffering so
the hardware queues the next packet while the VU runs the current one.

## Console recovery

After a runaway VU program: `ps2client -h 192.168.2.2 health` fails with
status 69 and `resetcheck` refuses to send a reset.  A bare UDP `reset`
sometimes recovers it; when it does not, a physical power cycle is
required.  ps2client defaults to 192.168.0.10 - always pass
`-h 192.168.2.2`.
