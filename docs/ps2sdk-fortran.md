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
