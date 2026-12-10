# GNU Fortran (`libgfortran`) for Sony PlayStation 2 EE

A bare-metal port of GNU `libgfortran` (GCC 15.2.0, `mips64r5900el-ps2-elf-gfortran`) targeting the Sony PlayStation 2 Emotion Engine (MIPS R5900 N32 ABI) and `ps2dev/ps2sdk`, verified end-to-end on real PlayStation 2 hardware over `ps2link`.

## Prerequisites

### NixOS / Nix
Enter the pinned development shell (includes build tools, autotools, Python, and `fortran-fpm` 0.13.0):
```bash
nix-shell
```

### Debian / Ubuntu
```bash
sudo apt-get install -y build-essential git curl bison flex texinfo \
  libgmp-dev libmpfr-dev libmpc-dev libisl-dev zlib1g-dev libzstd-dev \
  autoconf2.69 automake libtool python3 gawk m4 patch
```
Optional for FPM builds: install `fpm` (`fortran-fpm`).

## Build Toolchain & Runtime Libraries

The entire toolchain (`binutils-gdb` `ee-v2.45.1`, `gcc` `ee-v15.2.0`, `newlib` `ee-v4.6.0`, `ps2sdk`, `ps2client`, `libgfortran-ps2`, `libps2math`, `libgfortran-hostfs`, opt-in `ieee-hybrid`, `dlfcn-stub`, `libvuomp`, the single-precision `ps2blas`, and companion `ps2sdk-fortran`) builds reproducibly and idempotently from pinned commits in [`versions.env`](versions.env) via a single script:

```bash
./build-libgfortran-ps2.sh
```

Re-running `./build-libgfortran-ps2.sh` skips already-completed stages via stamps; use `--from <stage>`, `--stage <stage>`, or `--clean` to rebuild selectively. Artifacts are installed into `.ps2dev/`.

## Quick Start: Compile & Run on PS2 (`ps2link`)

```bash
export PS2DEV="$PWD/.ps2dev"
export PS2SDK="$PS2DEV/ps2sdk"
export PATH="$PS2DEV/bin:$PS2DEV/ee/bin:$PS2SDK/bin:$PATH"

mips64r5900el-ps2-elf-gfortran -O2 -mfix-r5900 hello.f90 -o hello.elf
ps2client -h 192.168.2.2 resetcheck
ps2client -h 192.168.2.2 -t 10 execee host:hello.elf
```

### Useful Compiler / Linker Flags
- `-mfix-r5900`: Mandatory R5900 short-loop errata workaround.
- `-mvu0`: Opt into VU0 (COP2) autovectorization (V4SF `lqc2`/`sqc2`, `vadd`/`vsub`/`vmul`) for single-precision array loops. Combine with `-O3 -funroll-loops`; `-ffast-math` enables vector-accumulator reductions like `SDOT`. See [`docs/vu-backend-design.md`](docs/vu-backend-design.md).
- Default math (`-mps2math`): Links `libps2math.a` pure single-precision R5900 / COP2 VU0 overrides (disable with `-mno-ps2math`).
- `-fps2-no-heap`: Compile-time error on `ALLOCATE`; links `libgfortran-ps2-noheap.a` without the 4 MiB `.bss` heap arena (~96 KB `.text+.data`, ~13 KB `.bss`).
- `-Wl,--defsym=_ps2_fortran_arena_size=<bytes>`: Cap the default 4 MiB static `.bss` arena.
- `-L$PS2DEV/ee/mips64r5900el-ps2-elf/lib/hostfs`: Opt into Tier 2 external formatted I/O (`OPEN`/`READ`/`WRITE`/`INQUIRE`/`PRINT *` over `ps2link` `host:` and `mc0:`/`mc1:`).
- `-fintrinsic-modules-path $PS2DEV/ee/mips64r5900el-ps2-elf/lib/ieee-hybrid/finclude -L$PS2DEV/ee/mips64r5900el-ps2-elf/lib/ieee-hybrid -lgfortran-ieee`: Opt into Hybrid IEEE support (`REAL(8)` soft-fp `NaN`/`Inf`/subnormals, while hardware `REAL(4)` stays `-mhard-float` and truthfully reports non-IEEE capability).
- `-I$PS2DEV/ee/mips64r5900el-ps2-elf/lib/ps2sdk-fortran/finclude -L$PS2DEV/ee/mips64r5900el-ps2-elf/lib/ps2sdk-fortran -lps2sdk-fortran`: Use [`ps2sdk-fortran`](docs/ps2sdk-fortran.md) (`use ps2sdk`) to access PS2SDK kernel, GS, screen, pad, memcard, `audsrv`, and `libcdvd` directly from pure Fortran with zero user C files.
- `-I$PS2DEV/ee/mips64r5900el-ps2-elf/lib/dlfcn-stub/include -L$PS2DEV/ee/mips64r5900el-ps2-elf/lib/dlfcn-stub -ldl`: Opt into the `<dlfcn.h>` POSIX build stub (needed for packages such as `stdlib`).

## Examples

- **Interactive TV Screen + DualShock 2 Controller + Memory Card Console**: [`examples/pad_screen/`](examples/pad_screen/)
  Reads Port 0/1 controllers (`libpad` via `rom0:SIO2MAN` + `rom0:PADMAN`), probes Memory Cards (`mc0:`, `mc1:`), keeps GS text display live without reboot flashing, runs Fortran `MATMUL` / `SIN` checks and memory-card / rumble tests on button presses (`X`, `O`, `[]`, `/\`), and exits cleanly to `ps2link` on `START+SELECT`:
  ```bash
  make -C examples/pad_screen
  make -C examples/pad_screen run PS2_IP=192.168.2.2
  ```
- **TV Screen (`scr_printf`) + `ps2link` Console + Memory Card + Pad Demo**: [`examples/screen_memcard/`](examples/screen_memcard/)
  Overrides `ps2_fortran_write()` to mirror output to both TV screen (`init_scr()`) and `ps2link`, probes `mc0:`/`mc1:` + DualShock 2 controllers, and tests Fortran `INQUIRE` with `hostfs`:
  ```bash
  make -C examples/screen_memcard
  make -C examples/screen_memcard run PS2_IP=192.168.2.2
  ```
- **Rotating GS Triangle (`iso_c_binding`)**: [`examples/gs_triangle/`](examples/gs_triangle/)
  ```bash
  make -C examples/gs_triangle
  make -C examples/gs_triangle run PS2_IP=192.168.2.2
  ```
- **Pure-Fortran PS2SDK Hardware Demo (Zero C Files)**: [`examples/pure_fortran_ps2/`](examples/pure_fortran_ps2/)
  Drives GS 60-frame rotating triangle, TV debug console, DualShock 2 controller, Memory Card directory listing, hardware RTC (`libcdvd`), and EE cycle-timed `MATMUL` using only `use ps2sdk` ([`docs/ps2sdk-fortran.md`](docs/ps2sdk-fortran.md)):
  ```bash
  make -C examples/pure_fortran_ps2 run PS2_IP=192.168.2.2
  # Or via fortran-fpm (`ps2sdk = { path = "../../ps2sdk-fortran" }`):
  (cd examples/pure_fortran_ps2 && nix-shell --run '../../scripts/fpm-ps2.sh run-hw 192.168.2.2')
  ```
- **Fortran Package Manager (`fpm`) Cross-Build**: [`examples/fpm_ps2/`](examples/fpm_ps2/) + [`scripts/fpm-ps2.sh`](scripts/fpm-ps2.sh)
  Uses `fortran-fpm` (included in `shell.nix`) to cross-compile Fortran + C modules into a PS2 ELF:
  ```bash
  (cd examples/fpm_ps2 && ../../scripts/fpm-ps2.sh build)
  (cd examples/fpm_ps2 && ../../scripts/fpm-ps2.sh run-hw 192.168.2.2)
  # Optional for external I/O, Hybrid IEEE, PS2SDK bindings, dlfcn stub, and custom arena size:
  # PS2_FPM_HOSTFS=1 PS2_FPM_HYBRID_IEEE=1 PS2_FPM_PS2SDK=1 PS2_FPM_DLFCN_STUB=1 PS2_FPM_ARENA=8388608 ../../scripts/fpm-ps2.sh build
  # Cross-compile and HW-test 7 famous fpm packages (including json-fortran and fortran-lang/stdlib):
  python3 scripts/test-fpm-packages.py --ps2-ip 192.168.2.2
  ```

## Test Suites & Benchmarks

- **33-Test Hardware Matrix** (compile checks, `-mfix-r5900` hazard scan, size/`nm -u` checks, Tier 1/2/3 hardware execution):
  ```bash
  python3 tests/run-tests.py --mode all --ps2-ip 192.168.2.2
  ```
- **Filtered Upstream GCC `gfortran.dg` Suite**:
  ```bash
  python3 tests/run-gfortran-dg.py --max-compile 60 --max-run 35 --ps2-ip 192.168.2.2
  ```
- **Hardware Cycle Benchmarks (`MATMUL`, `DOT_PRODUCT`, `SIN`)**:
  ```bash
  python3 benchmarks/run-bench.py --ps2-ip 192.168.2.2
  ```
- **VU0 BLAS Benchmarks** (same BLAS built with/without the `ps2_vu_omp` GCC plugin, measured on hardware):
  ```bash
  cd ps2blas/bench && make hw
  ```

## Reports & Documentation

- [`docs/`](docs/README.md) — User guides covering [companion `ps2sdk-fortran` bindings](docs/ps2sdk-fortran.md), [ecosystem `fpm` packages on PS2](docs/fpm-libraries.md), and [PS2 hardware / DualShock 2 / screen examples](docs/hardware-and-examples.md)
- [`SUBSET.md`](SUBSET.md) — Tier 1 / Tier 2 / Tier 3 Fortran feature support matrix and bare-metal caveats
- [`BENCHMARKS.md`](BENCHMARKS.md) — Hardware EE cycle measurements vs C `-O2` and explicit COP2 VU0 kernels
- [`PORTING-NOTES.md`](PORTING-NOTES.md) — R5900 N32 ABI, non-IEEE FPU, `ps2link` `SleepThread` vs `Exit`, `_sbrk` group ordering, timers
- [`UPSTREAM.md`](UPSTREAM.md) — Inventory and rationale for [`PATCHES/`](PATCHES/) and [`PATCHES/ps2sdk/`](PATCHES/ps2sdk/)
- [`tests/MATRIX.md`](tests/MATRIX.md) — Per-test pass/fail and ELF footprint matrix
- [`tests/GFORTRAN-DG.md`](tests/GFORTRAN-DG.md) — Filtered upstream GCC `gfortran.dg` compile and hardware results
