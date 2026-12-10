# VU0 codegen by example

Short Fortran snippets next to the code the PS2 toolchain generates for
them.  All listings were produced on real hardware-validated builds with
the installed `mips64r5900el-ps2-elf-gfortran`:

```sh
# backend (this document, -mvu0)
gfortran -O3 -mvu0 -mfix-r5900 -S example.f90
gfortran -O3 -mvu0 -mfix-r5900 -ffast-math -S example.f90   # reductions
gfortran -O3 -mvu0 -mfix-r5900 -funroll-loops -S example.f90

# plugin (macro-mode OMP tags, VU0 kernels from libvuomp)
gfortran -O2 -mfix-r5900 -fopenmp-simd -fplugin=ps2_vu_omp.so -S example.f90
```

Directives (`.frame`, `.loc`, `.cfi_*`, ...) and repeated blocks are
elided; `...` marks omitted scalar tail code.

## 1. Elementwise add: versioning, vector loop, scalar tail

```fortran
subroutine vadd(a, b, c, n)
  integer, intent(in) :: n
  real, intent(in) :: a(n), b(n)
  real, intent(out) :: c(n)
  integer :: i
  do i = 1, n
    c(i) = a(i) + b(i)
  end do
end subroutine
```

```asm
vadd_:
        lw      $9,0($7)          # n
        blez    $9,.L10
        addiu   $2,$9,-1
        sltu    $2,$2,4           # fewer than 4 elements?
        bne     $2,$0,.L3         # -> scalar loop
        or      $2,$5,$6
        or      $2,$4,$2
        andi    $2,$2,0xf         # (a|b|c) & 15 != 0 ?
        bne     $2,$0,.L3         # -> scalar loop (lqc2 needs 16-byte alignment)
        srl     $10,$9,2          # n / 4 vector iterations
        move    $8,$4
        move    $7,$5
        move    $3,$6
.L4:                              # 4 floats per iteration
        lqc2    $vf1,0($8)        # a[i..i+3]
        lqc2    $vf2,0($7)        # b[i..i+3]
        vadd.xyzw $vf1,$vf1,$vf2  # 4-wide add in COP2
        addiu   $2,$2,1
        addiu   $3,$3,16
        addiu   $8,$8,16
        addiu   $7,$7,16
        sqc2    $vf1,-16($3)     # c[i..i+3]
        bne     $10,$2,.L4
        ...                      # scalar tail for n % 4
```

The vector loop is only entered after a runtime alignment check; the
scalar loop at `.L3` handles unaligned pointers and the remainder.

## 2. Dot product: `-ffast-math` turns the fold into an accumulator

```fortran
real function vdot(a, b, n)
  integer, intent(in) :: n
  real, intent(in) :: a(n), b(n)
  integer :: i
  vdot = 0.0
  do i = 1, n
    vdot = vdot + a(i) * b(i)
  end do
end function
```

```asm
        lqc2    $vf2,0($9)        # accumulator = 0
        addiu   $sp,$sp,-64
.L5:
        lqc2    $vf1,0($6)        # a[i..i+3]
        lqc2    $vf3,0($3)        # b[i..i+3]
        vmul.xyzw $vf1,$vf1,$vf3
        addiu   $2,$2,1
        addiu   $6,$6,16
        addiu   $3,$3,16
        vadd.xyzw $vf2,$vf2,$vf1  # accumulator stays in $vf2 across iterations
        bne     $2,$8,.L5
        sqc2    $vf2,0($sp)       # epilogue: one lane extraction per element
        sqc2    $vf2,16($sp)
        lwc1    $f1,20($sp)
        sqc2    $vf2,32($sp)
        lwc1    $f0,0($sp)
        sqc2    $vf2,48($sp)
        add.s   $f0,$f0,$f1
        lwc1    $f1,40($sp)
        add.s   $f0,$f0,$f1
        lwc1    $f1,60($sp)
        add.s   $f0,$f0,$f1
```

Without `-ffast-math` the summation order must be preserved, so GCC folds
the four lanes into the scalar accumulator on every iteration and the
loop is only marginally faster than scalar code.

## 3. `abs` and `max` map to real VU instructions

```fortran
subroutine vabsmax(a, b, c, d, n)
  integer, intent(in) :: n
  real, intent(in) :: a(n), b(n)
  real, intent(out) :: c(n), d(n)
  integer :: i
  do i = 1, n
    c(i) = abs(a(i))
    d(i) = max(a(i), b(i))
  end do
end subroutine
```

```asm
.L4:
        addu    $8,$4,$2
        addu    $3,$5,$2
        lqc2    $vf2,0($8)        # a[i..i+3]
        lqc2    $vf1,0($3)        # b[i..i+3]
        vabs.xyzw $vf3,$vf2       # |a|
        addu    $8,$6,$2
        vmax.xyzw $vf1,$vf1,$vf2  # max(a,b)
        addu    $3,$7,$2
        addiu   $9,$9,1
        addiu   $2,$2,16
        sqc2    $vf3,0($8)
        sqc2    $vf1,0($3)
        bne     $11,$9,.L4
```

`vmini`, `vsub` (for `neg`) and `vmul` are wired the same way; all were
verified against the R5900 hardware semantics.

## 4. The plugin: an OMP tag becomes one call to a hand-written kernel

```fortran
subroutine vaxpy(a, x, y, n)
  integer, intent(in) :: n
  real, intent(in) :: a, x(n)
  real, intent(inout) :: y(n)
  integer :: i
  !$omp simd
  do i = 1, n
    y(i) = y(i) + a * x(i)
  end do
end subroutine
```

```asm
vaxpy_:
        lw      $7,0($7)         # n = *(int *)n
        move    $2,$4            # &a
        move    $4,$6            # y
        blez    $7,.L4
        j       vuomp_vu0_axpy   # tail call: the whole loop is the VU0 kernel
        lwc1    $f14,0($2)       # delay slot: a
.L4:
        jr      $31
```

The plugin does not vectorize this loop itself: it recognizes the
`!$omp simd` axpy and replaces the loop with a call into `libvuomp`, whose
assembly kernel does the COP2 work plus its own alignment handling.  This
is why the plugin still wins `sgemv`: its kernel is hand-scheduled.

## 5. VU1: not emitted by the VU0 backend or plugin

The `-mvu0` backend and the `ps2_vu_omp` plugin target VU0 macro mode only;
neither emits VU1 microcode.  (VU1 microcode generation is the separate
`vu-elf` GCC target, documented in [vu-gcc-target.md](vu-gcc-target.md).)
VU1 is otherwise reachable through the streaming runtime, e.g.:

```c
vuomp_vu1_init ();
vuomp_vu1_upload (ucode, n_insns, 0);      /* hand-written microprogram */
vuomp_vu1_double_buffer (base_qw, offset_qw);
vuomp_vu1_kick (data, qwc, vu_addr, start_pc, 1); /* stream in + MSCAL */
```

Results cannot be DMA'd back to EE memory (VIF1 is one-way in); they go
to the GS via GIF or are read from VU1 memory by the EE.  For BLAS that
round trip is the reason VU1 stays a hand-written-kernel option.
