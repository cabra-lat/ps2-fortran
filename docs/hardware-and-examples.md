# PlayStation 2 Hardware Guide & Examples

All examples and hardware tests were verified on a real Sony PlayStation 2 EE over `ps2link` at `192.168.2.2`.

## Connecting via `ps2link`

Enter the environment (inside `nix-shell` on NixOS, or with `PATH` exported to `.ps2dev`):

```bash
export PS2DEV="$PWD/.ps2dev"
export PS2SDK="$PS2DEV/ps2sdk"
export PATH="$PS2DEV/bin:$PS2DEV/ee/bin:$PS2SDK/bin:$PATH"

ps2client -h 192.168.2.2 -t 5 health
ps2client -h 192.168.2.2 -t 25 resetcheck
```

## Available Examples

### 1. Interactive TV Screen + DualShock 2 + Memory Card Console (`examples/pad_screen`)
[`examples/pad_screen/`](../examples/pad_screen/main.f90) keeps GS text output steady without `ps2link` reboot flashing, polls Controller Port 0 & Port 1 (`libpad` + `rom0:SIO2MAN` + `rom0:PADMAN`), probes Memory Cards (`libmc`), and lets you run Fortran workloads interactively from your controller:

- **Cross (`X`)**: Run `MATMUL(32x32, REAL(4))` and print EE cycle count (`CP0 Count`)
- **Circle (`O`)**: Probe `mc0:` and `mc1:` (`free KB`, entry count, first directory entry)
- **Triangle (`/\`)**: Run vectorized `SIN(256)` + `SUM` + report heap arena usage
- **Square (`[]`)**: Test DualShock 2 rumble actuators (`padSetActDirect`) while held
- **`START + SELECT`**: Exit cleanly back to `ps2link` (`SleepThread()`)

```bash
make -C examples/pad_screen
make -C examples/pad_screen run PS2_IP=192.168.2.2
# Automated 30-frame verification binary:
make -C examples/pad_screen autocheck
```

### 2. Dual Screen (`scr_printf`) + `ps2link` + Memory Card + Pad (`examples/screen_memcard`)
[`examples/screen_memcard/`](../examples/screen_memcard/main.f90) defines a strong [`ps2_fortran_write()`](../examples/screen_memcard/hal_mc_scr.c) override so runtime/Fortran messages mirror simultaneously to both the GS framebuffer (`init_scr()` / `scr_printf()`) and `ps2link` (`fioWrite(1, ...)`), while probing `mc0:`/`mc1:` and `pad0`/`pad1` and exercising Fortran `INQUIRE` via `hostfs`.

```bash
make -C examples/screen_memcard
make -C examples/screen_memcard run PS2_IP=192.168.2.2
```

### 3. Rotating GS Triangle via `iso_c_binding` (`examples/gs_triangle`)
[`examples/gs_triangle/`](../examples/gs_triangle/main.f90) drives PS2SDK `libdraw` / `libgraph` / `libdma` / `libpacket` directly from Fortran 2003 `iso_c_binding` for 120 frames. On exit, [`hal_gs_shutdown()`](../examples/gs_triangle/hal_gs.c) shuts down `DMA_CHANNEL_GIF` and restores `init_scr()` display sync cleanly instead of blanking CRTC output via `graph_shutdown()`, ensuring `ps2client resetcheck` recovers reliably.

```bash
make -C examples/gs_triangle
make -C examples/gs_triangle run PS2_IP=192.168.2.2
```

### 4. Fortran Package Manager Cross-Build (`examples/fpm_ps2`)
[`examples/fpm_ps2/`](../examples/fpm_ps2/fpm.toml) cross-compiles Fortran and C modules using `fortran-fpm` via [`scripts/fpm-ps2.sh`](../scripts/fpm-ps2.sh):

```bash
cd examples/fpm_ps2
../../scripts/fpm-ps2.sh build
../../scripts/fpm-ps2.sh run-hw 192.168.2.2
```

### 5. Pure-Fortran PS2SDK Hardware Demo (`examples/pure_fortran_ps2`, Zero C Files)
[`examples/pure_fortran_ps2/`](../examples/pure_fortran_ps2/app/main.f90) uses the companion [`ps2sdk-fortran`](ps2sdk-fortran.md) bindings (`use ps2sdk`) to run a 60-frame GS rotating triangle, restore the TV debug screen (`ps2_scr_init`) and tee console output (`ps2_con_line`), load IOP `SIO2MAN`/`MCMAN`/`MCSERV`/`PADMAN`, probe `mc0:`/`mc1:` and DualShock 2 port 0, read the hardware RTC (`sceCdReadClock`), and benchmark a Fortran `MATMUL(32x32)` with zero user C source files:

```bash
# Option A: Makefile against installed libps2sdk-fortran.a
make -C examples/pure_fortran_ps2
make -C examples/pure_fortran_ps2 run PS2_IP=192.168.2.2

# Option B: Pure-Fortran fpm dependency (`ps2sdk = { path = "../../ps2sdk-fortran" }`)
cd examples/pure_fortran_ps2
nix-shell --run '../../scripts/fpm-ps2.sh run-hw 192.168.2.2'
```
