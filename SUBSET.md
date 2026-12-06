# Fortran Feature Support Matrix (ps2-fortran)

All Tier 1 and Tier 2 runtime items below were verified on real Sony PlayStation 2 EE hardware (`192.168.2.2`), and Tier 3 rejections were verified against `mips64r5900el-ps2-elf-gfortran` (GCC 15.2.0). See [`tests/MATRIX.md`](tests/MATRIX.md) for per-test pass/fail and ELF size details.

## Tier 1 — Supported Out of the Box (Default `libgfortran.a` + `libgfortran-ps2.a`)

| Feature Area | Status | Notes & Caveats |
|---|---|---|
| Core Fortran 90/95/2003/2008 syntax | Supported | Derived types, pointers/targets, optional args, recursion, fixed-form `.f`, modules & submodules (`test_fixed`, `test_submodules`), and internal procedures passed as callbacks via `_flush_cache()` stack trampoline sync (`FlushCache`). |
| `REAL(4)` hardware math | Supported | R5900 single-precision FPU (non-IEEE: flush-to-zero, round-toward-zero). Pure single-precision `libps2math` active by default (`-mps2math`); disable with `-mno-ps2math`. |
| `REAL(8)` / `DOUBLE PRECISION` | Supported | Software-emulated cleanly by `libgcc` soft-fp (`test_real8_emulated`). |
| `INTEGER(1,2,4,8)`, `LOGICAL`, `CHARACTER` | Supported | Verified via `test_kinds_chars`. Note: concatenating runtime-length `CHARACTER` strings triggers heap temporaries; assign into fixed-length character buffers under `-fps2-no-heap`. |
| Array operations & intrinsics | Supported | `matmul`, `dot_product`, `sum`, `pack`, `unpack`, `reshape`, `transpose`, `maxloc`, `minloc` (`test_array_ops`, `test_intrinsics_array`). |
| `ALLOCATE` / `DEALLOCATE` (`STAT=`) | Supported | Backed by bounded 4 MiB `.bss` static arena (`ps2_arena_default.c`). Zero-leak 100k cycle test passes (`test_alloc_leak`); OOM returns `STAT /= 0` when guarded or emits static-buffer diagnostic and terminates when unguarded (`test_oom`). |
| Internal `READ` / `WRITE` | Supported | Formatted & list-directed internal string I/O (`test_internal_io`). **Caveat under `-fps2-no-heap`**: `open_internal()` calls `xmalloc` (32/48 B), so `-fps2-no-heap` binaries must avoid internal formatted `WRITE`/`READ`. |
| `-fps2-no-heap` static mode | Supported | Rejects `ALLOCATE` at compile time (`test_reject_noheap`), replaces weak `libcglue` init hooks so no startup `malloc()` occurs, and shrinks binary size (`test_noheap`: 96,176 B `.text+.data`, 13,036 B `.bss`). |
| `iso_c_binding` C/PS2SDK interop | Supported | Tested with EE GS, `libmc`, `libpad`, and `libps2math` (`test_iso_c_binding`, examples). |
| Pure-Fortran `ps2sdk-fortran` (`use ps2sdk`) | Supported | Companion bindings in [`ps2sdk-fortran/`](ps2sdk-fortran/) wrapping kernel/IOP/SIF, GS 2D/3D (`libdraw`/`libgraph`/`libpacket`/`libdma`), `scr_printf`, `libpad`, `libmc`, `libaudsrv`, and `libcdvd` with zero user C files ([`examples/pure_fortran_ps2/`](examples/pure_fortran_ps2/), `test_ps2sdk_fortran`). |
| Timers & PRNG | Supported | `SYSTEM_CLOCK` (4-byte and 8-byte, `T0`/`T1`), `CPU_TIME`, `RANDOM_SEED` / `RANDOM_NUMBER` (`test_timer_wrap`, `test_random`). |
| `STOP` / `ERROR STOP` | Supported | Integer exit codes & messages routed through `ps2_fortran_write` / `ps2_fortran_halt` (`test_stop_code`, `test_error_stop`). |
| Package builds with `fpm` | Supported | Works with `fortran-fpm` (v0.13.0 in `nixpkgs`) via [`scripts/fpm-ps2.sh`](scripts/fpm-ps2.sh) ([`examples/fpm_ps2`](examples/fpm_ps2), [`examples/pure_fortran_ps2`](examples/pure_fortran_ps2)); opt into `PS2_FPM_HOSTFS=1`, `PS2_FPM_HYBRID_IEEE=1`, `PS2_FPM_PS2SDK=1`, or `PS2_FPM_DLFCN_STUB=1` as needed. |

## Tier 2 — Optional / Degrades Cleanly on Bare Metal

| Feature Area | Default Behavior (`LIBGFOR_NO_EXTERNAL_IO=1`) | HostFS Behavior (`PS2_FORTRAN_ENABLE_HOSTFS=1`) |
|---|---|---|
| `OPEN`, `CLOSE`, `INQUIRE`, `REWIND`, `BACKSPACE`, `ENDFILE`, `FLUSH`, `PRINT *`, `WRITE(*,*)` | Compiles cleanly; returns nonzero `IOSTAT` (`errno = ENOSYS`) and diagnostic error (`test_tier2_stubs`). Saves ~150+ KB `.text`. | Full Newlib + PS2SDK `libcglue` + IOP `fileio` I/O (`host:` over `ps2link`, `mc0:`/`mc1:` Memory Card probe via `test_hostfs_io`, `examples/screen_memcard`). Link with `-L$PS2DEV/ee/mips64r5900el-ps2-elf/lib/hostfs`. |
| `GET_ENVIRONMENT_VARIABLE` | Returns `STATUS /= 0` safely without crashing (`test_tier2_stubs`). | Same (`LIBGFOR_BARE_METAL_ENV=1`). |
| `GET_COMMAND` / `GET_COMMAND_ARGUMENT` | Under standalone CRT, returns empty/`STATUS /= 0`; under `ps2link`, reads `host:...` command line cleanly. | Same. |
| `EXECUTE_COMMAND_LINE` | Returns `CMDSTAT /= 0` safely (`test_tier2_stubs`). | Same. |
| `DATE_AND_TIME` | Returns valid fields when hostfs/RTC is present or clean blank/zero fallback without crashing. | Reads PS2SDK `libcglue` RTC/timezone. |

## Tier 3 — Unsupported by Default / Optional Hybrid IEEE

- **`IEEE_ARITHMETIC`, `IEEE_EXCEPTIONS`, `IEEE_FEATURES`**:
  - **Default (strict)**: Disabled at configure time (`ieee_support='no'`) and rejected cleanly at compile time (`test_reject_ieee`) because PS2 EE hardware `REAL(4)` lacks NaN, Inf, denormals, and dynamic rounding modes.
  - **Opt-in Hybrid IEEE layer** (`-fintrinsic-modules-path $PS2DEV/ee/mips64r5900el-ps2-elf/lib/ieee-hybrid/finclude -L$PS2DEV/ee/mips64r5900el-ps2-elf/lib/ieee-hybrid -lgfortran-ieee`, or `PS2_FPM_HYBRID_IEEE=1` in [`scripts/fpm-ps2.sh`](scripts/fpm-ps2.sh), verified by `test_ieee_hybrid` on HW):
    - **`REAL(8)` (`libgcc` binary64 soft-fp)**: Truthfully reports `.true.` for `IEEE_SUPPORT_DATATYPE`, `DENORMAL`, `SUBNORMAL`, `DIVIDE`, `INF`, `NAN`, `SQRT`, and `IO` (while `IEEE_SUPPORT_STANDARD`, rounding, exception flags, halting, and underflow control report `.false.`); `IEEE_VALUE`, `IEEE_CLASS`, `IEEE_IS_NAN`, `IEEE_IS_FINITE`, `NaN`, `+Inf`/`-Inf`, and subnormals execute accurately via `libgcc`. `IEEE_SELECTED_REAL_KIND` automatically promotes non-IEEE `REAL(4)` requests to `REAL(8)`.
    - **`REAL(4)` (PS2 R5900 hardware FPU)**: Keeps `-mhard-float` speed and reports `.false.` for `IEEE_SUPPORT_DATATYPE`, `DENORMAL`, `SUBNORMAL`, `DIVIDE`, `INF`, `NAN`, `SQRT`, and `STANDARD` (only `IEEE_SUPPORT_IO` is `.true.`, and no-arg support queries return `.false.`).
- **`REAL(10)` and `REAL(16)` (`libquadmath`)**: Disabled (`--disable-libquadmath`) and rejected cleanly at compile time (`test_reject_real16`).
- **Dynamic shared libraries (`<dlfcn.h>`)**: Not supported by PS2 EE's static ELF environment; an opt-in static stub (`lib/dlfcn-stub/{include/dlfcn.h,libdl.a}`, activated via `PS2_FPM_DLFCN_STUB=1`) satisfies build-time references cleanly while returning `"dynamic loading is not supported on PS2 EE"` at runtime (`dlopen` returns `NULL`).
- **OpenMP, Coarrays, POSIX threads**: Toolchain configured `--disable-threads --disable-libgomp`.
- **Runtime DWARF stack backtraces**: Disabled (`--disable-backtrace`); `show_backtrace()` is a safe no-op.
