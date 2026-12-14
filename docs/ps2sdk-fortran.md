# Companion PS2SDK Fortran Bindings (`ps2sdk-fortran`)

[`ps2sdk-fortran/`](../ps2sdk-fortran) provides Fortran 2003+ (`iso_c_binding`) modules and ergonomics helpers for Sony PlayStation 2 EE SDK libraries so applications can drive PS2 hardware in **100% pure Fortran** without writing user C wrappers.

## Available Modules (`use ps2sdk`)

Importing `use ps2sdk` re-exports all thirteen subsystem modules:

- **`ps2sdk_runtime`**: `ps2_cstr`, `ps2_from_cstr`, `ps2_u8_to_i8`, `ps2_log_line`, EE cycle/T0/T1 timers (`ps2_fortran_ee_cycles64`, `ps2_fortran_timer_t0_ticks64`, ...), heap arena counters (`ps2_fortran_arena_used`, ...), `libps2math` array & VU0 COP2 kernels (`ps2_cop2_dot_n4`, `ps2_cop2_sgemm4x_col`, ...).
- **`ps2sdk_math`**: Idiomatic assumed-shape wrappers over the `libps2math` array kernels (`ps2_vsin`, `ps2_vcos`, `ps2_vsqrt`, `ps2_dot`, `ps2_sum`, `ps2_sgemm`).
- **`ps2sdk_kernel`**: `FlushCache` (`WRITEBACK_DCACHE`, `INVALIDATE_ICACHE`), `CreateThread`/`StartThread`/`SleepThread`/`RotateThreadReadyQueue`/`DelayThread`, semaphores, `sceSifInitRpc`, `SifIopReset`/`SifLoadModule`, `sbv_patch_*`, `fioOpen`/`fioRead`/`fioWrite`/`fioClose`, `ps2_iop_init_sio()`, and `ps2_wait_ms()`.
- **`ps2sdk_debug`**: `init_scr`, `scr_clear`, `scr_setXY`, `scr_setbgcolor`, `scr_setfontcolor`, `scr_setCursor`, `ps2_screenshot_file`, `ps2_rgb()`, `ps2_scr_init()`, `ps2_scr_line()`, `ps2_scr_print_at()`, and dual TV + `ps2link` output `ps2_con_line()` / `ps2_tee_write()`.
- **`ps2sdk_gs`**: `libdma`, `libpacket`, `libgraph`, `libdraw` constants (`GS_PSM_*`, `GRAPH_MODE_*`, `DMA_CHANNEL_GIF`, `PACKET_NORMAL`, ...), verified C ABI types (`framebuffer_t`, `zbuffer_t`, `texbuffer_t`, `clutbuffer_t`, `prim_t`, `blend_t`), `ps2_packet_data()`, `ps2_packet_qwords()`, `ps2_gs_draw_tri()`, `ps2_gs_draw_rect()`, `ps2_gs_present()`.
- **`ps2sdk_gs_dma`**: Pure-Fortran GIF/GS DMA packet construction, bit-packing, GS register constants (`GS_R_*`), DMA tag helpers, and MMIO helpers.
- **`ps2sdk_hud`**: MangoHud-style telemetry overlay (`ps2_hud_stats_t`, `HUD_OFF` / `HUD_COMPACT` / `HUD_MANGOHUD` modes).
- **`ps2sdk_vu`**: VIF1 DMA packet builder plus VU1 microcode and double-buffer helpers.
- **`ps2sdk_vu1_kernels`**: Reusable VU1 kernel runner (`vu1_copy_qwords`, `vu1_add_qwords`, `vu1_mul_qwords`, `vu1_scale_qwords`, `vu1_dot`, `vu1_exec`, `vu1_submit`, `vu1_sync`) backed by the checked-in microcode modules.
- **`ps2sdk_pad`**: `libpad` constants (`PAD_CROSS`, `PAD_CIRCLE`, `PAD_SQUARE`, `PAD_TRIANGLE`, `PAD_START`, `PAD_SELECT`, `PAD_STATE_*`, `PAD_TYPE_*`), `ps2_pad_t`, `ps2_pad_poll()` (automatic DualShock analog mode + rumble actuator setup with internal 64-byte aligned DMA buffers), `ps2_pad_held()`, `ps2_pad_just_pressed()`.
- **`ps2sdk_remote`**: Host-link remote control helpers (`ps2_remote_init`, `ps2_remote_poll`, `ps2_remote_apply_pad`, `ps2_remote_quit_requested`, ...).
- **`ps2sdk_mc`**: `libmc` (`mcInit`, `mcGetInfo`, `mcSync`, `mcOpen`/`mcRead`/`mcWrite`/`mcClose`, `mcMkDir`/`mcDelete`/`mcFormat`), `ps2_mc_probe()`, and `ps2_mc_dir()`.
- **`ps2sdk_audio_cd`**: `libaudsrv` (`audsrv_init`, `audsrv_set_format`, `audsrv_set_volume`, `audsrv_play_audio`, ADPCM/CDDA) and `libcdvd` (`sceCdInit`, `sceCdMmode`, `sceCdReadClock`, `sceCdGetDiskType`, `sceCdStatus`, `ps2_cd_bcd_to_int()`).

The raw C-ABI interfaces live in `ps2sdk_c_abi`, which is deliberately not re-exported by `use ps2sdk`.

## Thin C ABI Bridge Rationale (`ps2sdk_*_c.c`)

Fortran `iso_c_binding` calls directly into PS2SDK `.a` symbols wherever standard N32 C ABI applies. Tiny subsystem-split C bridges inside `ps2sdk-fortran/src/` handle only constructs Fortran cannot express portably:
1. Variadic `scr_printf(...)` -> non-variadic `ps2_scr_write()`, `ps2_scr_write_at()`, and `ps2_tee_write()`.
2. 64-byte DMA-aligned static buffers required by IOP RPCs (`s_pad_dma_buf[2][1][256]` and `s_mc_dir_buf[64]`), plus unpacking `__attribute__((packed))` `struct padButtonStatus`.
3. `__attribute__((packed, aligned(8)))` 2D GS draw unions (`point_t`, `line_t`, `triangle_t`, `rect_t`, `texrect_t`), paired with compile-time `_Static_assert` checks in `ps2sdk_gs_c.c` for all exposed `bind(C)` structs.
4. `static inline` accessors such as `packet_get_qword()` -> `ps2_packet_data()` / `ps2_packet_qwords()`.

## VU1 submission and double buffering (`ps2sdk_vu`, `ps2sdk_vu1_kernels`)

A VU1 packet is a VIF1 DMA chain: `FLUSHE`, an `UNPACK REF` of the kernel
data, and `MSCAL` (start the microprogram).  `vu1_submit` sends it;
`vu1_sync` waits for the kernel's result sentinel in VU1 data memory.

- The DMA chain completes before the VU stops, so the chain busy bit is
  not a completion signal - the sentinel (written last by the kernel) is.
- The EE must not re-kick while the previous kernel runs: that corrupts
  the microprogram.  `vu1_submit` therefore only overlaps safely with
  `wait_done=.false.` when the kernel is known to be finished (sentinel
  plus a retirement margin).
- Double buffering (`ps2_vu1_init_double_buffer(base_qw, offset_qw)` and
  `dbl_buf=.true.` on the unpack) is the hardware mechanism for streaming:
  VIF1 writes the back buffer while the VU consumes the front one, and
  `VIF1_BASE`/`VIF1_OFST` define the two windows.  A kernel must locate its
  input through the `XTOP` instruction (the current buffer address) to
  follow the swap - the vu-elf backend exposes it as
  `__builtin_vu_xtop()` in C.  Kernels with fixed absolute addresses only
  work with a single buffer.
- Every wait in the runtime is bounded; a stuck VIF1/VU reports a status
  instead of hanging the console.

Measured on hardware (2026-12-13): with
`ps2_vu1_init_double_buffer (16, 496)` and repeated `dbl_buf=.true.`
kicks, `XTOP` alternates exactly between 16 and 512 (`BASE` and
`BASE+OFST`), and the kernel that runs for kick k sees kick k's data at
TOPS.  A kernel must consume the window through `XTOP` at entry and must
not read the window while the stream is active (that stalled the VIF
handshake in one probe).  A VU microprogram does stop at its E-bit end
(a counter kernel ran exactly once), and the VIF DMA chain completion is
not a VU-completion signal.  Open anomaly: a single chain queuing two
(unpack dbl_buf, MSCAL) pairs executed the kernel hundreds of times
instead of twice - the VIF/VU restart handshake needs more work.
Re-testing with runtime-only kernel addresses (literal addresses can be
folded as byte displacements, see vu-gcc-target.md) showed that TOPS is
sticky: VU1 state survives ps2link resets, so a probe can start with
TOPS pointing at a previously used buffer.  `ps2_vu1_init_double_buffer` now
resets VU1 first (`ps2_vu1_reset`), which makes the probes deterministic:
TOPS alternates 16/512 and the data of kick k is always at TOPS.  With that,
queued (unpack dbl_buf, MSCAL) pairs execute the kernel exactly once each
(1 pair -> 1 run, 2 pairs -> 2 runs), so the double-buffer pipeline is
viable; what is still unproven is a real EE/VU overlap win.
A 32-kernel queued chain overlapping 8 EE chunks still measures overlap
1.00 (VU1 531 us, EE 1167 us, pipelined 1703 us ~= the sum): the two
units do not overlap in wall-clock terms in this setup.
A kernel that READS the window at TOPS sees zeros (and the buffers keep
stale data), while a write-only kernel sees kick k's data at TOPS: a VU
read of the buffer being streamed stalls the VIF unpack.  A usable
double-buffered kernel must therefore consume the PREVIOUS buffer (the
one TOPS pointed to before the swap) - the exact protocol still needs a
careful hardware study.
Working protocol (from examples/vu1_demo/src/vu1_lit3d.vsm, the
HW-validated reference): globals are unpacked once at fixed addresses
with dbl_buf=0; per-batch data is unpacked with dbl_buf=1; the kernel
starts with one XTOP into a VI register and does every per-batch read
and write at base+offset; the EE queues all batches without waiting and
the VIF/VU pipeline them.  Isolated probes of TOPS from a kernel are
still inconsistent (reads returned 0 while the EE saw the data), likely
because the EE window view also changes in double-buffer mode - treat
the demo as the reference, not an isolated probe.
A queued-chain pipeline probe (four batches, kernel reading at XTOP) runs
the kernel once per batch but the EE-visible counter ended at an
unexplained value (0x8000043C) and the buffer echoes read zero, so the
pipeline test is not validated yet.

## Using `ps2sdk-fortran` in Your Own Pure-Fortran Project

### Option A: With `fortran-fpm`
Add `ps2sdk` to your project `fpm.toml`:
```toml
[dependencies]
ps2sdk = { path = "../../ps2sdk-fortran" }
```
Then build and run with [`scripts/fpm-ps2.sh`](../scripts/fpm-ps2.sh):
```bash
(cd examples/pure_fortran_ps2 && nix-shell --run '../../scripts/fpm-ps2.sh build')
(cd examples/pure_fortran_ps2 && nix-shell --run '../../scripts/fpm-ps2.sh run-hw 192.168.2.2')
```

### Option B: Standalone / `Makefile` Build
Alternatively, compile standalone `.f90` files against the toolchain-installed library (`stage_ps2sdk_fortran` in [`build-libgfortran-ps2.sh`](../build-libgfortran-ps2.sh)):
```bash
export PS2SDK_FORT="$PS2DEV/ee/mips64r5900el-ps2-elf/lib/ps2sdk-fortran"
mips64r5900el-ps2-elf-gfortran -O2 -mfix-r5900 -ffunction-sections -fdata-sections \
  -I"$PS2SDK_FORT/finclude" app/main.f90 \
  -L"$PS2SDK/ee/lib" -L"$PS2SDK_FORT" -lps2sdk-fortran \
  -Wl,--start-group -ldebug -ldraw -lgraph -lpacket -ldma -lpad -lmc -lpatches -lmath3d -laudsrv -Wl,--end-group \
  -Wl,--gc-sections -o demo.elf
```
See [`examples/pure_fortran_ps2/`](../examples/pure_fortran_ps2/app/main.f90) (verified on real PS2 hardware via both `make -C examples/pure_fortran_ps2 run PS2_IP=192.168.2.2` and `scripts/fpm-ps2.sh run-hw 192.168.2.2`) and [`tests/src/test_ps2sdk_fortran.f90`](../tests/src/test_ps2sdk_fortran.f90) for complete zero-C examples.
