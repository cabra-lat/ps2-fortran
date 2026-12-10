# lapack-ps2

A small subset of [netlib LAPACK](https://www.netlib.org/lapack/) 3.12.1
cross-compiled for the PlayStation 2 EE.

The sources in `src/` are **unmodified** copies from the
`v3.12.1` release tarball (https://github.com/Reference-LAPACK/lapack).
The subset is the dependency closure of the driver routines used by
`tests/src/test_lapack_r4.f90`:

- `SGETRF` / `SGETRS` - LU factorization with partial pivoting and solve
- `SPOTRF` / `SPOTRS` - Cholesky factorization and solve

together with the LAPACK and reference-BLAS routines they call
(`SGETF2`, `SGETRF2`, `SPOTF2`, `SPOTRF2`, `SLASWP`, `SSCAL`, `SDOT`,
`SGER`, `SSWAP`, `SGEMM`, `SSYRK`, `STRSM`, `XERBLA`, ...).

LAPACK and the reference BLAS are distributed under the modified BSD
license (see the upstream release for the full notice).

Build and install into the EE toolchain:

```bash
nix-shell --run "make -C lapack-ps2 install"
```

Tests link with `-llapack-ps2` (see `tests/run-tests.py`).

## Note: stale modules

An earlier apparent SGETRS('T') anomaly on R5900 turned out to be a
stale `ps2sdk_lapack.mod` / archive member left in the toolchain from a
removed hand-written implementation - the test was binding to the old
module procedure.  When removing a module from `ps2sdk-fortran`, delete
its installed `.mod` and rebuild the archive from scratch
(`rm build/libps2sdk-fortran.a`); `ar` keeps old members otherwise.
With the netlib sources the transposed solve is correct.
