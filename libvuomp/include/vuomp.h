/* libvuomp - PS2 VU0/VU1 OpenMP offload runtime.
 *
 * The VU0 entry points implement contiguous, single-precision elementwise
 * kernels on the EE's COP2 (VU0 macro mode).  They are the runtime target of
 * the ps2_vu_omp GCC plugin's `#pragma omp simd` / `!$omp simd` lowering.
 *
 * The VU1 entry points are the load/run half of the same contract: upload
 * hazard-scheduled microcode and stream VIF1 UNPACK + MSCAL batches into the
 * vector unit through double-buffered VU1 data memory.
 *
 * All VU0 kernels accept arbitrary alignment.  A scalar prologue/epilogue is
 * used, and the 128-bit COP2 path is only taken when the participating
 * pointers share a 16-byte alignment phase.  Pointers are advanced by the
 * caller; the runtimes always process `n` elements from the supplied base.
 */
#ifndef VUOMP_H
#define VUOMP_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/* ------------------------------------------------------------------ */
/* VU0 (COP2 macro mode) elementwise kernels                          */
/* ------------------------------------------------------------------ */

void vuomp_vu0_copy(float *restrict y, const float *restrict x, size_t n);
void vuomp_vu0_scale(float *restrict y, const float *restrict x, float a, size_t n);
void vuomp_vu0_add(float *restrict y, const float *restrict x,
                   const float *restrict z, size_t n);
void vuomp_vu0_mul(float *restrict y, const float *restrict x,
                   const float *restrict z, size_t n);
/* y = a*x + y */
void vuomp_vu0_axpy(float *restrict y, const float *restrict x, float a, size_t n);

/* Transcendental maps.  These use libps2math's COP2 kernels when that library
 * is linked (weak references), otherwise a scalar fallback is used. */
void vuomp_vu0_sin(float *restrict y, const float *restrict x, size_t n);
void vuomp_vu0_cos(float *restrict y, const float *restrict x, size_t n);
void vuomp_vu0_sqrt(float *restrict y, const float *restrict x, size_t n);

float vuomp_vu0_dot(const float *a, const float *b, size_t n);
float vuomp_vu0_sum(const float *a, size_t n);

/* ------------------------------------------------------------------ */
/* VU1 streaming runtime                                              */
/* ------------------------------------------------------------------ */

/* Initialise VIF1 DMA.  Safe to call more than once. */
void vuomp_vu1_init(void);

/* Upload `n_insns` 64-bit microcode words to VU1 instruction memory starting
 * at `vu_addr` (microcode address, not byte address). */
void vuomp_vu1_upload(const uint64_t *ucode, size_t n_insns, unsigned vu_addr);

/* Program the VIF1 double-buffer BASE/OFFSET registers.  `base_qw` is the
 * first VU1 data qword address and `offset_qw` the half-buffer offset. */
void vuomp_vu1_double_buffer(unsigned base_qw, unsigned offset_qw);

/* Stream one UNPACK batch of `qwc` qwords into VU1 memory at `vu_addr`, then
 * MSCAL the microcode at `start_pc`.  The transfer waits for completion. */
void vuomp_vu1_kick(const void *data, unsigned qwc, unsigned vu_addr,
                    unsigned start_pc, int double_buffered);

#ifdef __cplusplus
}
#endif

#endif /* VUOMP_H */
