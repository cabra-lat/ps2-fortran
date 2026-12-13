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

The synchronous runtime API serializes (the VIF chain completes when
the VU stops; overlap factor 1.00 measured).  True overlap needs the VIF
interrupt path; an async kick with EE-side polling wedges VU1.

## Console recovery

After a runaway VU program: `ps2client -h 192.168.2.2 health` fails with
status 69 and `resetcheck` refuses to send a reset.  A bare UDP `reset`
sometimes recovers it; when it does not, a physical power cycle is
required.  ps2client defaults to 192.168.0.10 - always pass
`-h 192.168.2.2`.
