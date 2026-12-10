# Benchmarks (Real Sony PlayStation 2 EE Hardware, `192.168.2.2`)

All timings below were measured directly on real Sony PlayStation 2 Emotion Engine (R5900) hardware using `ps2_fortran_ee_cycles64()` (CP0 `Count` register, 294.912 MHz EE clock) via [`benchmarks/run-bench.py`](benchmarks/run-bench.py). Each kernel compares:

- **C `-O2` baseline** ([`benchmarks/bench_c.c`](benchmarks/bench_c.c), compiled with `mips64r5900el-ps2-elf-gcc -O2 -mfix-r5900`)
- **Fortran Naive (`-O2 -mno-ps2math`)**: bypasses `libps2math.a` and uses generic `libgfortran` + Newlib `libm.a`
- **Fortran `libps2math` (`-O2`, default `-mps2math` + `-Wl,-u,ps2_matmul_r4_hook`)**: links pure single-precision R5900 math overrides (`sinf`, etc.) and `ps2_matmul_r4_hook`
- **Explicit COP2 VU0 vector routines** ([`libgfortran-ps2/src/ps2_array_ops.c`](libgfortran-ps2/src/ps2_array_ops.c)): `ps2_dot_r4` (`ps2_cop2_dot_n4`) and `ps2_vsinf` (`ps2_cop2_vsin4`) called via `iso_c_binding`

## Summary Table

<!-- BEGIN GENERATED: ee-bench -->
| Kernel | Variant | Best EE Cycles | Ratio vs C (`libps2math` binary) | Ratio vs Newlib C (`bench_naive`) | Max Error vs Ref |
|--------|---------|---------------:|---------------------------------:|----------------------------------:|-----------------:|
| `MATMUL(64x64, REAL(4))` | C `-O2` baseline (`bench_c_matmul_64`) | 3,782,456 | 1.00x | 1.00x | — |
| `MATMUL(64x64, REAL(4))` | Fortran `matmul(A,B)` (`-mno-ps2math`) | 1,132,355 | — | 0.30x | 0.000E+00 |
| `MATMUL(64x64, REAL(4))` | Fortran `matmul(A,B)` (`libps2math` + `ps2_matmul_r4_hook`) | 1,136,597 | 0.30x | 0.30x | 0.000E+00 |
| `DOT_PRODUCT(4096)` | C `-O2` baseline (`bench_c_dot_4096`) | 57,636 | 1.00x | 1.00x | — |
| `DOT_PRODUCT(4096)` | Fortran `dot_product(vx,vy)` (`-mno-ps2math`) | 85,205 | — | 1.48x | 0.000E+00 |
| `DOT_PRODUCT(4096)` | Fortran `dot_product(vx,vy)` (`libps2math`) | 85,138 | 1.48x | 1.48x | 0.000E+00 |
| `DOT_PRODUCT(4096)` | Explicit COP2 `ps2_dot_r4` (`ps2_cop2_dot_n4`) | 32,757 | 0.57x | 0.57x | 1.188E-06 |
| `SIN(4096)` | C `-O2` + Newlib `sinf` (`bench_naive`) | 568,579 | — | 1.00x | — |
| `SIN(4096)` | Fortran `sin()` + Newlib `sinf` (`-mno-ps2math`) | 568,129 | — | 1.00x | 0.000E+00 |
| `SIN(4096)` | C `-O2` + `libps2math` `sinf` (`bench_ps2math`) | 407,860 | 1.00x | 0.72x | — |
| `SIN(4096)` | Fortran `sin()` + `libps2math` `sinf` (`bench_ps2math`) | 407,937 | 1.00x | 0.72x | 3.576E-06 |
| `SIN(4096)` | Explicit COP2 `ps2_vsinf` (`ps2_cop2_vsin4`) | 284,354 | 0.70x | 0.50x | 3.576E-06 |
<!-- END GENERATED: ee-bench -->

## ps2blas (single precision, real hardware)

Scalar EE code vs the `-mvu0` VU0 backend, from `ps2blas/bench`
(`make hw`).  Captured with:

```bash
make -C ps2blas/bench hw PS2_IP=192.168.2.2 | tee /tmp/ps2blas.log
nix-shell --run "python3 benchmarks/benchmark-data.py capture /tmp/ps2blas.log --suite ps2blas --variant 'EE scalar'"
nix-shell --run "python3 benchmarks/benchmark-data.py render"
```

<!-- BEGIN GENERATED: ps2blas -->
| Kernel | EE scalar | VU0 (`-mvu0`) |
|--------|-------:|-------:|
| `saxpy` | 60.72 ±0 ns/elem (60.72/60.72) | 28.8295 ±0.0005 ns/elem (28.829/28.83) |
| `sdot` | 47.072 ±0 ns/elem (47.072/47.072) | 26.166 ±0 ns/elem (26.166/26.166) |
| `sscal` | 37.3715 ±0.0005 ns/elem (37.371/37.372) | 13.588 ±0 ns/elem (13.588/13.588) |
| `scopy` | 23.235 ±0 ns/elem (23.235/23.235) | 23.234 ±0.001 ns/elem (23.233/23.235) |
| `sgemv` | 40.775 ±0.005 MFLOPS (40.77/40.78) | 102.8 ±0 MFLOPS (102.8/102.8) |
| `sger` | 40.72 ±0.02 MFLOPS (40.7/40.74) | 101.28 ±0.04 MFLOPS (101.24/101.32) |
| `sgemm` | 40.8 ±0 MFLOPS (40.8/40.8) | 92.88 ±0 MFLOPS (92.88/92.88) |
<!-- END GENERATED: ps2blas -->

## VU1 microcode (vu-elf GCC vs hand-written)

`test_vu1_bench`: addk kernel over 256 qwords, 100 runs, including the
VIF1 DMA and handshake overhead.

<!-- BEGIN GENERATED: vu1-code -->
| Kernel | Variant | Time (100 runs) | MFLOPS |
|--------|---------|----------------:|-------:|
| addk, 256 qwords x 100 | GCC-generated (vu-elf) | 19.871 ms | 5.15 |
| addk, 256 qwords x 100 | Hand-written VU1 kernel | 19.896 ms | 5.15 |
<!-- END GENERATED: vu1-code -->

## VU0 + VU1 pipeline

`test_vu0_vu1_pipeline`: a VU1 add kernel overlapped with a `-mvu0`
VU0 saxpy.  The overlap factor is sequential / pipelined time; it is 1.00
on hardware because the VIF does not complete the packet before the VU
stops.

<!-- BEGIN GENERATED: vu-pipeline -->
| Stage | Time per iteration |
|-------|-------------------:|
| VU0 only | 56.373 us |
| VU1 only | 103.041 us |
| Sequential | 145.19 us |
| Pipelined | 145.058 us (overlap 1.00) |
<!-- END GENERATED: vu-pipeline -->

## Notes

- All three required performance gates comfortably meet the `<= 1.5x` C baseline target: `MATMUL(64x64)` is **0.30x C** (3.33x faster), `SIN(4096)` is **1.00x C** (`0.72x` vs Newlib `libm.a`, and **0.50x vs Newlib / 0.70x vs `ps2_sinf`** via `ps2_vsinf`), and `DOT_PRODUCT(4096)` is **1.48x C** via inline FPU or **0.57x C** via `ps2_dot_r4`.
- In `bench_ps2math.elf`, strong single-precision definitions in `libps2math.a` (such as `sinf` wrapping `ps2_sinf`) also override Newlib's generic `libm.a` for C code linked with `gfortran`, reducing `bench_c_sin_4096` from 568,579 cycles to 407,860 cycles as well.
- For `MATMUL(64x64)`, `_gfortran_matmul_r4` calls `ps2_matmul_r4_hook` -> `ps2_sgemm_nn` when linked with `-Wl,-u,ps2_matmul_r4_hook`. Because GCC aligned the unblocked `matmul` runtime and `ps2_sgemm_nn` checks 16-byte alignment (`(((uintptr_t)a) & 0xfu) == 0 && (((uintptr_t)c) & 0xfu) == 0`), both the 4x-unrolled scalar `ps2_sgemm_nn` path and GCC's generic blocked `matmul_r4` achieve ~1.13M cycles (~3.3x faster than the simple triple-loop C baseline).
- Re-run command (inside `nix-shell`):
  ```bash
  python3 benchmarks/run-bench.py --ps2-ip 192.168.2.2
  ```
