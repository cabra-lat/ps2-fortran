# Cross-Compiling `fpm` Libraries for PlayStation 2

## Host Cross-Compilation vs Running GCC Inside PS2

Third-party Fortran Package Manager (`fpm`) libraries are built on your Linux host using **`mips64r5900el-ps2-elf-gfortran`** (via [`scripts/fpm-ps2.sh`](../scripts/fpm-ps2.sh)) and uploaded over `ps2link` in ~0.1–0.2 seconds. Compiling GCC/`gfortran` natively *on* the PlayStation 2 is impractical:

- **32 MiB physical EE RAM**: `ps2link` boots with ~32 MiB total RAM (`33,554,432` bytes), shared across `ps2link`, IOP RPC state, ELF `.text/.data`, stack, and heap. GCC 15 (`cc1`, `f951`, `as`, `ld`, `libstdc++`, `gmp`, `mpfr`, `mpc`, `isl`) exceeds 32 MiB during non-trivial Fortran compilation.
- **No POSIX process model**: GCC and `fpm` spawn child compilers/linkers/archivers via `fork()`/`exec()` and pipes, which do not exist on bare-metal PS2 EE.
- **Storage**: Standard 8 MiB Memory Cards cannot hold a GCC + binutils installation.

## Usage with `scripts/fpm-ps2.sh`

```bash
# 1. Pure Fortran library (no external file/stdout I/O; ~150+ KB smaller .text)
nix-shell --run '../../scripts/fpm-ps2.sh build'

# 2. Library using formatted PRINT * / WRITE(output_unit, ...) / OPEN
nix-shell --run 'PS2_FPM_HOSTFS=1 ../../scripts/fpm-ps2.sh build'

# 3. Opt into Hybrid IEEE (REAL(8) soft-fp Inf/NaN + non-IEEE REAL(4) hardware queries)
nix-shell --run 'PS2_FPM_HOSTFS=1 PS2_FPM_HYBRID_IEEE=1 ../../scripts/fpm-ps2.sh build'

# 4. Opt into PS2SDK Fortran bindings (`use ps2sdk` with zero C wrappers)
nix-shell --run 'PS2_FPM_PS2SDK=1 ../../scripts/fpm-ps2.sh build'

# 5. Opt into POSIX `<dlfcn.h>` stub (needed by e.g. fortran-lang/stdlib)
nix-shell --run 'PS2_FPM_HOSTFS=1 PS2_FPM_HYBRID_IEEE=1 PS2_FPM_DLFCN_STUB=1 ../../scripts/fpm-ps2.sh build'

# 6. Override default 4 MiB static heap arena (e.g. 8 MiB) and run on PS2 hardware
nix-shell --run 'PS2_FPM_HOSTFS=1 PS2_FPM_ARENA=8388608 ../../scripts/fpm-ps2.sh run-hw 192.168.2.2'
```

## Tested Ecosystem `fpm` Packages (`192.168.2.2`)

All 7 packages below were fetched from GitHub, cross-compiled via `fortran-fpm` (v0.13.0) with `-O2 -mfix-r5900 -ffunction-sections -fdata-sections -Wl,--gc-sections`, and executed on real Sony PlayStation 2 EE hardware using [`scripts/test-fpm-packages.py`](../scripts/test-fpm-packages.py):

| Package | Upstream (`branch`) | Link Mode | Build Status | ELF `.text+.data` / `.bss` | PS2 HW Execution (`192.168.2.2`) | Notes |
|---|---|---|---|---|---|---|
| [`fftpack`](https://github.com/fortran-lang/fftpack) | `fftpack-fpm` | Default bare-metal | **PASS** | 295,948 B / 4,209,792 B | **PASS** (`fftpack max_err= 4.441E-16`) | Pure F90/F2008 submodules & `REAL(8)` soft-fp FFT round-trip with no `hostfs`. |
| [`fhash`](https://github.com/LKedward/fhash) | `master` | Default bare-metal | **PASS** | 275,588 B / 4,209,840 B | **PASS** (`fhash port=18194 name=emotion_engine`) | Generic hash table with string/int keys & polymorphic values inside default 4 MiB arena. |
| [`bspline-fortran`](https://github.com/jacobwilliams/bspline-fortran) | `master` | Default bare-metal | **PASS** | 377,756 B / 4,209,808 B | **PASS** (`bspline f(1.125)= 0.902258 err= 9.300E-06`) | OOP `bspline_1d` cubic interpolation; also supports `-DREAL32` for native hardware `REAL(4)`. |
| [`test-drive`](https://github.com/fortran-lang/test-drive) | `main` | `hostfs` | **PASS** | 357,548 B / 4,226,192 B | **PASS** (`Starting r5900_math ... (1/2)`) | Needs `hostfs` because `run_testsuite(..., output_unit, stat)` writes to `output_unit`. |
| [`toml-f`](https://github.com/toml-f/toml-f) | `main` | `hostfs` | **PASS** | 414,844 B / 4,210,112 B | **PASS** (`toml-f title=ps2-fortran year=2000`) | Library `[library]` compiles and parses TOML cleanly without IEEE; enabling `PS2_FPM_HYBRID_IEEE=1` also builds `toml2json` (`test/compliance/json_lexer.f90`). |
| [`json-fortran`](https://github.com/jacobwilliams/json-fortran) | `master` | `hostfs` + `ieee-hybrid` | **PASS** | 514,484 B / 4,209,856 B | **PASS** (`json-fortran engine=r5900 mhz= 294.912 nports=2 nan_sup=T`) | Deserializes, queries, IEEE-checks `REAL(8)`, and serializes JSON cleanly on PS2 via `PS2_FPM_HYBRID_IEEE=1` and `_flush_cache()` trampoline support. |
| [`stdlib`](https://github.com/fortran-lang/stdlib) | `stdlib-fpm` | `hostfs` + `ieee-hybrid` + `dlfcn-stub` | **PASS** | 444,052 B / 4,226,144 B | **PASS** (`stdlib ok x1= 2.000 int= 0.333 dir=T dl_ok=F`) | Compiles all 204 files / 64 modules cleanly via opt-in `PS2_FPM_DLFCN_STUB=1`; linear algebra, stats, quadrature, sorting, strings, `host:` check, and `dlopen()` stub fallback verified on EE. |

## Porting Tips for Desktop `fpm` Dependencies

1. **Depend on `[library]`, not upstream test/compliance binaries**: As shown by `toml-f`, adding `pkg = { git = "..." }` under `[dependencies]` builds only the package library and skips host-only test executables that may pull `ieee_arithmetic`.
2. **Use `hostfs` only when needed**: Libraries that print to `PRINT *` / `output_unit` or call `OPEN`/`READ` require `-L$PS2DEV/ee/mips64r5900el-ps2-elf/lib/hostfs` (`PS2_FPM_HOSTFS=1`). Pure computational packages avoid it cleanly.
3. **Opt into Hybrid IEEE (`PS2_FPM_HYBRID_IEEE=1`) when needed**: Packages such as `json-fortran` (or `toml-f`'s `toml2json`) that import `ieee_arithmetic` can opt in via `PS2_FPM_HYBRID_IEEE=1`. Under this mode, `REAL(8)` (`libgcc` soft-fp) supports `NaN`, `+Inf`, `-Inf`, subnormals, and `IEEE_SELECTED_REAL_KIND`, whereas hardware `REAL(4)` keeps full R5900 COP1 speed and reports `.false.` for `IEEE_SUPPORT_NAN`/`INF`/`DATATYPE`. Do **not** pass `-msoft-float`: this toolchain uses hard-float N32 ABI across `newlib`, `ps2sdk`, and `libgcc`. If you write fast `REAL(4)` code needing a missing-value sentinel, use a finite value such as `huge(1.0_4)` (and treat hardware `0x7F800000` cleanly as finite `2^128` on EE).
4. **Prefer `REAL(4)` / `-DREAL32` when offered**: Packages such as `bspline-fortran` expose `-DREAL32` to map `wp` to hardware R5900 single precision rather than `libgcc` soft-fp `REAL(8)`.
5. **Watch the 4 MiB default heap**: Raise `_ps2_fortran_arena_size` cleanly within PS2's 32 MiB physical limit via `PS2_FPM_ARENA=<bytes>` if an algorithm allocates larger work arrays.
6. **Opt-in `<dlfcn.h>` stub & known blockers**: Dynamic shared libraries do not exist on PS2 EE, so `<dlfcn.h>` is intentionally excluded from default sysroot headers; packages like `stdlib` that `#include <dlfcn.h>` unconditionally can opt into `$PS2DEV/ee/mips64r5900el-ps2-elf/lib/dlfcn-stub` via `PS2_FPM_DLFCN_STUB=1` (returning `"dynamic loading is not supported on PS2 EE"` at runtime). Packages requiring `REAL(16)`, OpenMP, Coarrays, sockets (`sys/socket.h`), or child processes (`fork()`/`waitpid()` pipes) still require upstream gating or PS2SDK shims.

Reproduce this full check anytime with:
```bash
nix-shell --run 'python3 scripts/test-fpm-packages.py --ps2-ip 192.168.2.2'
```
