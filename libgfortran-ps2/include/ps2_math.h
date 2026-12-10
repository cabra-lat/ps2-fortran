#ifndef PS2_MATH_H
#define PS2_MATH_H

#include <stddef.h>

#ifdef __cplusplus
extern "C" {
#endif

/** Pure single-precision scalar math implementations avoiding double promotion. */
float ps2_sinf(float x);
float ps2_cosf(float x);
float ps2_tanf(float x);
float ps2_asinf(float x);
float ps2_acosf(float x);
float ps2_atanf(float x);
float ps2_atan2f(float y, float x);
float ps2_expf(float x);
float ps2_logf(float x);
float ps2_log10f(float x);
float ps2_sqrtf(float x);
float ps2_fabsf(float x);
float ps2_fmodf(float x, float y);
float ps2_floorf(float x);
float ps2_ceilf(float x);
float ps2_sinhf(float x);
float ps2_coshf(float x);
float ps2_tanhf(float x);
float ps2_asinhf(float x);
float ps2_acoshf(float x);
float ps2_atanhf(float x);
float ps2_hypotf(float x, float y);
float ps2_erff(float x);
float ps2_erfcf(float x);
float ps2_tgammaf(float x);
float ps2_lgammaf(float x);

/** Vector / array kernels (with optional COP2 VU0 macro-mode acceleration). */
void ps2_vsinf(const float * restrict in, float * restrict out, size_t n);
void ps2_vcosf(const float * restrict in, float * restrict out, size_t n);
void ps2_vsqrtf(const float * restrict in, float * restrict out, size_t n);
float ps2_dot_r4(const float * restrict a, const float * restrict b, size_t n);
float ps2_sum_r4(const float * restrict a, size_t n);
void ps2_sgemm_nn(int m, int n, int k,
                  const float * restrict a, int lda,
                  const float * restrict b, int ldb,
                  float * restrict c, int ldc);

/** COP2 (VU0 macro mode) 128-bit vector assembly kernels. */
void ps2_cop2_vsqrt4(const float *in4, float *out4);
float ps2_cop2_dot_n4(const float *a, const float *b, size_t n_quads);
float ps2_cop2_sum_n4(const float *a, size_t n_quads);
void ps2_cop2_vsin4(const float *in4, float *out4);
void ps2_cop2_vcos4(const float *in4, float *out4);
void ps2_cop2_sgemm4x_col(int m, int n, int k,
                          const float *a, int lda,
                          const float *b, int ldb,
                          float *c, int ldc);

#ifdef __cplusplus
}
#endif

#endif /* PS2_MATH_H */
