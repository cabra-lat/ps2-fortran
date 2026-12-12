# Open VU questions and how to continue

Status snapshot: the vu-elf GCC target builds and passes all VU tests
under PCSX2 (37/37), the ISA cross-checker verifies every emitted
instruction, and the remaining work below needs either the PS2 console
(currently wedged - power-cycle it) or a design-level rework.

## 1. int<->float conversions produce 0 (needs VU debugging)

Evidence: ITOF0/FTOI0 are correct in hand-written kernels
(`tests/src/test_vu1_conv.f90`: itof0(7) = 7.0, ftoi0(2.75) = 2 on
hardware) and a generated distance sweep is correct at every distance
(`tests/src/test_vu1_itofsweep.f90`).  The compiler-generated chain
(isw -> lq -> itof0 / ftoi0 -> sq -> ilw around a stack scratch) yields
0, even though each adjacency involved was measured safe in isolation,
and the emitters were fixed to use the right LQ/SQ opcodes.

Facts established while bisecting (all verified):
- ITOF0/FTOI0 encode and execute correctly (hand kernels on hardware).
- LQ/MFIR -> ITOF0 is safe at every probed distance 0..11.
- store -> word load is safe at any distance; store -> qword load needs
  about two NOPs (now modelled in the scheduler).
- Earlier failing kernels turned out to be assembled from stale
  builds: decoding one showed the scratch store at `10(vi1)` but the
  load at `10(vi2)` (wrong base register), and another showed the LQ
  opcode field of an SQ.

Next step: re-apply the patterns (emitters in vu.cc use `sp << 16 |
ft << 11` for LQ and `fs << 16 | sp << 11` for ISW, opcodes 0<<25 and
1<<25), then verify the produced binary is fresh by decoding it (the
scratch pair must share one qword address) before running it - and use
PCSX2's VU debugger rather than more black-box probes.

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

## 5. sgemv (the last kernel where the plugin wins)

The inner loop vectorizes but Y/A alignment is unknown, so codegen is
mixed.  Needs unaligned V4SF support or alignment versioning; every
flag/graphite attempt is recorded in `docs/vu-backend-design.md`.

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
