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
Measured on hardware (2026-12-13) with `ps2_vu1_init_double_buffer (16, 496)`
and `dbl_buf=.true.` kicks:

- `XTOP` alternates exactly between 16 and 512 (`BASE` and `BASE+OFST`),
  and the kernel for kick k sees kick k's data at TOPS.  VU1 state (TOPS)
  is sticky across program runs and ps2link resets, so
  `ps2_vu1_init_double_buffer` resets VU1 first (`ps2_vu1_reset`); with
  that the probes are deterministic.  Per the EE Users Manual 6.3.8:
  BASE is set first, then OFFSET; after OFFSET, TOPS := BASE and DBF := 0.
  At MSCAL, TOP := TOPS (what XTOP returns), TOPS := the other buffer and
  DBF toggles - the VU processes the buffer just written while the next
  unpack fills the other one.
- A microprogram stops at its E-bit end (a counter kernel ran exactly
  once), while the VIF DMA chain completes before the VU stops: chain
  completion is not a VU-completion signal; a kernel-written result
  sentinel is.
  VIF1_STAT bit 2 (VEW, E-bit wait) is the VIF's own "waiting for the VU"
  indication and the natural completion poll (bit 7 is DBF, the
  double-buffer flag; bits 8/9 are VSS/VFS - stopped by STOP/ForceBreak).
  In practice VEW was never observed set (48 samples around kicks of
  short and long kernels all read DBF only), so it is documented but
  not yet usable as a completion signal.
- Queued (unpack dbl_buf, MSCAL) pairs are not yet understood:
  a single kick of an XTOP kernel runs exactly once, but queuing 4 or 32
  pairs leaves the counter at 829-831 in every configuration - nearly
  independent of the batch count.  Note that PS2Tek documents MSCAL as
  stalling until the VU is finished, so the churn has another cause (the
  counter is not a reliable run count).  A batch pipeline needs a real
  completion protocol, not just queueing.  Practical guidance for
  now: one kernel per DMA chain (the pattern all the working VU1 tests
  use), with the EE waiting on a kernel-written sentinel between kicks.
- EE/VU overlap still measures 1.00: a 32-kernel queued chain next to 8
  EE chunks costs 531 + 1167 us versus 1703 us pipelined, i.e. the sum.
- A scan kernel reading top+d for d=-8..7 finds the payload exactly at
  d=0: the VU DOES see kick k's data at TOPS+0.  Earlier probes that read
  TOPS as their first access got zeros because a VU read while the VIF
  unpack is still draining aborts the unpack - a few preceding accesses
  (or any equivalent work) avoid it.  Production kernels therefore read
  globals/fixed data first and the window later, as the demo does.

Working protocol (from examples/vu1_demo/src/vu1_lit3d.vsm, the
HW-validated reference): unpack globals once at fixed addresses with
dbl_buf=0; unpack per-batch data with dbl_buf=1; the kernel starts with
one XTOP into a VI register and does every per-batch read/write at
base+offset; the EE queues all batches without waiting and the VIF/VU
pipeline them.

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
A double-buffered pipeline test was built, including a memory handshake
(EE pre-fills an invalid sentinel, the kernel polls TOPS until the unpack
overwrites it), but it is not validated: after the VU1 reset TOPS starts at
0 (the OFFSET command sets BASE := TOPS), the first window read is
timing-sensitive, and a value (0x8000043C) keeps appearing in EE-cleared
globals for reasons not yet identified.  A controlled bisect (unpack-only, MSCAL-only, both)
leaves the same globals exactly zero, so the value arises only inside the
complex pipeline kernel - consistent with the VU and the EE disagreeing
about the same window address under double buffering.  A robust pipeline test needs the
VIF/VU handshake documented, so it was removed from the suite rather than
left failing.
Final pipeline attempt (memory handshake polling TOPS for the exact slot
word): the kernel does run and publishes TOPS=0 for the first batch, but
the counter word it updates reads back differently from the VU side than
from the EE side - the VU's view of a high qword (1010) does not match
the EE's writes to it.  Without the VIF double-buffer specification this
cannot be resolved; the pipeline test stays out of the suite.
Address-mapping probe: the EE puts a test address in qword 8, the kernel
writes addr+1 to it, and the EE scans all 1024 qwords (all four lanes)
for the value.  The EE's write to qword 8 persists, but the kernel's
store is found nowhere in VU data memory - the kernel's view of the
memory it can write is not the EE's 16 KB window.  This is the last fact
I could establish by experiment; the mapping itself needs the VIF/VU
documentation.
An EE-side read-back check confirms the window itself is fine at every
qword (0, 8, 16, 1000, 1010, 1023 all read back correctly), so the
divergence is on the VU side.  A full-window scan after the kernel ran shows the
VU stored 1 at qword 0 - but that probe read a LITERAL address
(`*(int *) 8`), which the backend can fold as a byte displacement
(qword 0, lane z); so this is the documented literal-address trap, not a
hardware disagreement, and the probe is invalid.
With the counter moved to the low globals area (qword 10, away from the VU
stack) the handshake kernel still reads back a value the EE never wrote
(0x8000043C), so the divergence is not stack clobbering either: the VU's
view of data memory genuinely differs from the EE's window view in this
setup, and no EE-side experiment I can construct distinguishes the
possible causes.

The VIF microcode upload (MPG) does not write VU data memory even with
double buffering configured (qwords 0..15 stay zero), so the counter
anomaly is not upload clobbering either.

Last handshake measurement: polling the last payload qword for a magic
value is confounded by stale VU memory (it persists across runs), and
even then the second payload word reads 0 - only the first unpack word is
reliably visible to the VU before it reads.  A correct pipeline needs the
VU-side completion signal documented in the EE manual.
VU1 completion interrupt: `-mvu-end-irq` (vu-elf) sets the I bit on the
final E instruction (verified in the emitted ucode as 0xc00002ff), and
`ps2_vu1_end_irq_init`/`ps2_vu1_end_count` register an INTC_VU1 handler.
In the first test no interrupt was counted (count=0 with 4M guards) and
the probe kernel's execution could not be confirmed independently, so the
VU-side completion signal is implemented but not yet observed working.

Directional memory test at qword 8 with register-derived addresses (no
literal-address folding): kernel A does q8 = q8 + 0x2AAA, the EE then
writes 0x1111 to q8 (read back ok), kernel B publishes q8.  Kernel B
read kernel A's value, NOT the EE write: EE -> VU writes to the VU1
data-memory window are not observed by the VU, while VU -> EE writes
are.  Protocols must not rely on EE-written sentinels or pre-filled
buffers; the VIF unpack path is the reliable way in.

From the official VU manual (docs.alexrp.com/mips/ee_vu.pdf): XTOP reads
the VIF's TOP register at the T stage (XITOP reads ITOP).  TOP and TOPS
are different VIF registers: DBF selects TOPS = BASE or BASE+OFST, while
TOP is the running write pointer the VU observes.  This explains why
kernels that treat XTOP as the buffer base work only when TOP == TOPS
(unpack complete), and why reads during an unpack see misleading
values.  The VIF-internal TOP/TOPS update rules are in the VIF manual,
which is not available here.

A kernel polling XTOP until it is stable (8 equal reads) exits immediately
(guard = 8, stored at TOPS+3 qwords), i.e. TOP does not advance while the
unpack is in flight in this setup - and the second payload qword still
reads 0 afterwards.  Only the first unpack word is reliably visible to
the VU before it reads, which is the core limit for a double-buffered
pipeline until the VIF manual's TOP/TOPS rules are available.

Conclusion of the memory-path investigation: at a pristine qword the
kernel published its TOPS (a VU -> EE write, visible) but the counter
read back 0 after an increment, i.e. the VU had read -1 there - stale VU
memory the EE cannot change.  The VU and EE views differ only in the
EE -> VU direction: VIF unpack payloads and VU -> EE writes are visible.
A double-buffered kernel must therefore keep its entire state on the VU
side and take input only from VIF payloads (payload words are qword 0
lanes x, y, z, w - read the second word with +4 bytes, not +16).

Official register semantics (EE Users Manual 6.3.x, VIF1_TOP/TOPS):
VIF1_TOPS is the UNPACK destination (the buffer the VIF is using); at
MSCAL/MSCALF/MSCNT its value is copied to VIF1_TOP (what XTOP reads) and
TOPS is set to BASE or BASE+OFST depending on DBF, which is then
inverted.  The unpack destination is VIF1_TOPS + ADDR + written qwords
(FLG=1).  So a kernel reads the just-filled buffer at XTOP, and the next
transfer fills the other one - exactly the model implemented here.
Coverage note: all probes above drive VU1 through ps2_vu1_kick_batch while every passing suite test uses vu1_submit/vu1_exec. A control kernel (absolute addressing, no double buffer) fails under kick_batch but the equivalent addk test passes under vu1_exec, so kick_batch is uncovered and may have regressed.

RESOLVED (2026-12-17): the double-buffered pipeline works when the VIF
REF source buffer is 16-byte aligned (pad the EE buffer and pass an
aligned c_loc).  With that, four queued (unpack dbl_buf, MSCAL) pairs each
execute once (the counter went from a stale -1 to 3) and the last batch's
echo at TOPS+2 reads back correctly (40).  Earlier failures were caused
by unaligned DMA source buffers, not by the VU or the protocol.  The
pipeline is now a permanent passing test (test_vu1_dblpipe, kernel
tests/vu/dblok4.c).
kernel must use qword counts for register-derived address arithmetic
(top+1 is the next qword); lane offsets only come from static folds.
