# LRA reload cycles on the VU target

Status: worked around by `PATCHES/0039` - the VU target uses the legacy
reload pass instead of LRA (TARGET_LRA_P = false), which compiles the
previously failing kernels and is verified numerically on hardware by
`test_vu1_reload`.  The deeper LRA redesign below remains open.

Complex vectorized loops (e.g. saxpy with a broadcast
scalar over three arrays) ICEd with

    maximum number of generated reload insns per insn achieved (90)

while simple loops (`c[i] = a[i] + b[i]`) compile and run correctly.
This note records the mechanism and the redesign options.

## Mechanism (from LRA dumps)

The VU has two register files: VF (32 vector registers, 128 words) and
VI (16 scalar registers).  `SImode` values can live in either file
(`HARD_REGNO_MODE_OK`), and `movsi_internal` offers VI<-VI, VF<-VF and
cross-file alternatives.

When a pseudo that is used as a memory address is spilled (or assigned a
VF register), LRA has to materialize it in VI.  It creates a new reload
register `rN` of class VI for the producer, then has to write the value
back to the original pseudo with `rX = rN`.  For that copy every
alternative is rejected:

- `q <- q` is rejected as a "cycle danger" (the source was created from
  the destination, so LRA fears a self-copy cycle) even though assigning
  a *different* VI register would be fine;
- `v <- v` and the cross-file alternatives need more reloads, so the
  chain `rX = rN`, `rX = rN'`, ... grows until LRA gives up.

So LRA refuses the alternative that would work instead of relying on the
register assignment to avoid the cycle - a known weakness with
asymmetric register files.

Trigger: a variable scalar broadcast.  `c[i] = a[i] + b[i]`,
`c[i] = a[i] * b[i]` and `c[i] = a[i] + 1.0f` vectorize fine, while
`c[i] = s * a[i]` and `c[i] = s * a[i] + b[i]` (with a scalar variable
`s`) ICE - the vec_duplicate (MAX.xyzw fd, fs, fs.bc) forces the scalar
into a VF register alongside the vector temporaries.

## Attempted levers (all reverted; see vu-gcc-target.md for the log)

- `SImode` restricted to VI with memory-only moves (the layout a
  single-file port like MIPS uses): every vectorized kernel fails,
  including ones that otherwise work.
- `SImode` allowed in both files with 4 mov alternatives (current):
  simple kernels work; complex loops ICE.
- Larger callee-saved sets, `class_likely_spilled`, `preferred_reload_class`
  steering, `register_move_cost` penalties, a combined mov pattern with
  memory alternatives, IRA algorithms and settings, scheduler toggles:
  no effect.

## Redesign options

1. **Secondary reload route**: give LRA an explicit
   `TARGET_SECONDARY_RELOAD` story for VI<->VF SI moves (e.g. a scratch
   register plus a memory round-trip), so a reload between the files is
   a first-class, bounded operation instead of a chain of copies.
2. **Class redesign**: make the address operand require a dedicated
   class (all VI registers) and keep `GENERAL_REGS` as the union, so
   allocator decisions and reload classes do not disagree.
3. **Avoid the situation**: keep SI values out of VF entirely and rely
   on memory for VF-word extracts, accepting slower scalar code - only
   viable if (1) or (2) cannot be made to work.

All three need work in LRA-facing hooks (`TARGET_SECONDARY_RELOAD`,
class definitions) and a way to test on real hardware.

## Later results

- Option 1 was implemented (minimal `movsi_internal` plus dedicated
  `vu_mtir`/`vu_mfir` insns and a `TARGET_SECONDARY_RELOAD` hook in the
  idiom of the SH port): LRA still cycles.
- The MIPS port's `TARGET_IRA_CHANGE_PSEUDO_ALLOCNO_CLASS` fix (force
  integer-mode allocnos out of the FP file) makes things *worse* here:
  VI has 16 registers against MIPS's 32 GPRs, so pressure increases.
- Freeing `vi13` (the virtual arg pointer) changes nothing.
- A useful related fix did land: unifying the V4SF moves into one
  pattern with memory alternatives (PATCHES/0035) removed the cycles for
  V4SF and made most broadcast loops vectorize; only store-broadcast
  shapes (`y[i]=s`) still ICE on the SImode write-back.

Upstream references for the cycle heuristic: PR112918 (m68k),
PR106279 (ARM iwmmxt), and the gcc-patches thread "Tighten LRA cycling
check" (2018).

## Observations from the 2026-12-13 session

- The currently failing real code is `ps2blas/src/extra.f90` (strided
  saxpy): the reload dump shows a spilled SImode pseudo (r258) being
  written back through an endless chain `r258 = r345`, `r258 = r346`,
  ... where each new register alternates VI/VF.  The `q <- q` alternative
  is refused by LRA's "cycle danger" heuristic even though the source is
  a fresh reload register, not the destination itself.
- `GENERAL_REGS` and `VI_REGS` currently have identical contents (both
  only the 16 VI registers), so IRA has two names for one register set;
  the documented option 2 ("keep GENERAL_REGS as the union") is not what
  the port does today.
- `TARGET_SPILL_CLASS` for SImode -> VI_REGS was tried and does not help:
  the same ICE remains.  Reverted.
- Making `GENERAL_REGS` the VF+VI union (option 2, as documented) was
  tried and does not help: the same ICE remains.  Reverted.
- A targeted `TARGET_IRA_CHANGE_PSEUDO_ALLOCNO_CLASS` (pin SImode to VI
  only when `best_class` is VI) does not help either: the cycling pseudo
  is an LRA-created reload register, created after IRA, so allocno-class
  steering cannot reach it.  Reverted.
- Removing the cross-file VI<->VF alternatives from `movsi_internal`
  (leaving only `q<-q`, `v<-v` plus the memory move patterns, so LRA
  must route cross-file moves through memory) still ICEs on the same
  loop.  Reverted; the VU compiler was rebuilt from the restored tree.
- Retried the class-design option with the current code (integer modes
  banned from VF, `movsi_internal` limited to VI): the ICE remains - the
  chain is now all-VI but still endless, because LRA keeps reloading the
  destination pseudo of each write-back.  Simple kernels still compile,
  so the restriction is not obviously harmful, but it fixes nothing and
  was reverted.
- Minimal reproducer (2026-12-13): a two-loop axpy where the strided
  branch computes negative starting indices with a libcall:
  `ix = 1 - (n - 1) * incx` and `iy = 1 - (n - 1) * incy`.
  - The two loops alone compile; each loop alone compiles.
  - Removing the negative-index lines avoids the ICE; replacing `*` with
    `/` (another libcall) still ICEs; replacing the multiply with an
    ordinary external call does NOT ICE.
  - So the trigger is a libcall's hard-register expansion (mul/div) under
    the two-loop pressure, not the arithmetic itself.
  - `-O1` and `-O2` both ICE; `-fno-lra-remat`,
    `-fira-algorithm=priority`, `-fira-region=all`,
    `-fno-ira-hoist-pressure`, `-fno-schedule-insns2`,
    `--param ira-max-loops-num=0` and `-fno-ipa-icf` do not avoid it.
- The MIPS-style allocno-class hook, corrected for the real class names
  (`allocno_class == ALL_REGS -> GENERAL_REGS` for integer modes; the
  earlier attempt compared against `VI_REGS`, which never matches since
  the constraint class is `GENERAL_REGS`), still ICEs on the minimal
  testcase.  Reverted.
- Workaround: `-Og` compiles the minimal testcase (and the full
  extra.f90) without the ICE; `-O1`, `-O2`, `-O3` and `-Os` all ICE.
  The pseudo at fault (`r169`) has several allocnos across loops
  (`a7 (r169,l0)` etc.), so one region can end up with a VF register
  while another use needs VI.
- Pinning every SImode pseudo used in a memory address to VI (via a
  TARGET_IRA_CHANGE_PSEUDO_ALLOCNO_CLASS hook scanning the insns) makes
  things worse: even the working BLAS kernel ICEs, whether applied to
  all such pseudos or only to ALL_REGS allocnos.  Reverted.
- `-fira-region=one` (a single allocation region, one allocno per
  pseudo) and `-fira-region=mixed` do not avoid the ICE either, so the
  cross-loop allocno split is not the trigger.
- Reading `process_operand` (lra-constraints.cc): any output operand
  that needs a reload gets an unconditional `reject++` ("Non input pseudo
  reload"), so `r242 = rN` can never win while r242's fixed hard register
  is outside the alternative's class.  LRA's convergence relies on that
  hard register eventually matching an alternative; here it never does,
  and the reload chain grows until the limit.  The fix therefore has to
  change the hard register/class decision (IRA side) or teach LRA to
  spill the destination instead of chaining copies - a core-LRA change.
- The GCC checkout is a shallow single-commit clone, so upstream history
  cannot be searched for prior LRA cycle fixes; the remaining route is a
  deliberate core-LRA change reviewed against the LRA internals docs.
- Adding a memory alternative to `movsi_internal` (store, `=m,q`) so the
  "Spill pseudo into memory" path becomes reachable did not change the
  ICE: the alternative is usable (normal stores still work without the
  separate `movsi_store`), but it is not considered for the cycling
  write-back insn (no `alt=4` in the LRA dump).  Inconclusive and
  reverted; investigating further needs more LRA instrumentation.
- `TARGET_SECONDARY_MEMORY_NEEDED` (VI<->VF SImode moves through memory)
  also leaves the ICE unchanged, and would pessimize the working
  MTIR/MFIR moves.  Reverted.
- Re-attempted the memory alternative on `movsi_internal` (with a
  verified 5-alternative pattern): basic stores then ICE in
  `extract_insn`, and LRA never considers the memory alternative for the
  cycling insn.  The approach is unworkable as implemented; reverted and
  the VU compiler rebuilt from the chain state.
