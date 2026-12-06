/* libvuomp - VU0 COP2 elementwise kernels (C wrappers).
 *
 * Alignment policy: COP2 lqc2/sqc2 are quadword (16-byte) accesses.  When the
 * participating pointers share a 16-byte alignment phase we run a scalar
 * prologue until aligned, then the 128-bit asm path, then a scalar tail.
 * When the phases differ we stay scalar for the whole call; this keeps the
 * library correct for arbitrary Fortran array slices without requiring the
 * caller to peel.
 */
#include "vuomp.h"

#include <stdint.h>
#include <string.h>

#if defined(__mips__)
#define VUOMP_HAS_COP2 1
#endif

#ifdef VUOMP_HAS_COP2
extern void vuomp_cop2_copy_n4(float *, const float *, size_t);
extern void vuomp_cop2_scale_n4(float *, const float *, const float *, size_t);
extern void vuomp_cop2_add_n4(float *, const float *, const float *, size_t);
extern void vuomp_cop2_mul_n4(float *, const float *, const float *, size_t);
extern void vuomp_cop2_axpy_n4(float *, const float *, const float *, size_t);

/* libps2math COP2 routines (optional dependency, weak so libvuomp is usable
 * on its own). */
extern void ps2_cop2_vsin4(const float *, float *) __attribute__((weak));
extern void ps2_cop2_vcos4(const float *, float *) __attribute__((weak));
extern void ps2_cop2_vsqrt4(const float *, float *) __attribute__((weak));
extern float ps2_cop2_dot_n4(const float *, const float *, size_t) __attribute__((weak));
extern float ps2_cop2_sum_n4(const float *, size_t) __attribute__((weak));
#endif

static inline unsigned align_phase(const void *p)
{
    return (unsigned)((uintptr_t)p & 15u);
}

static inline int same_phase(const void *a, const void *b)
{
    return align_phase(a) == align_phase(b);
}

static inline size_t head_to_align(const void *p)
{
    return (size_t)((16u - align_phase(p)) & 15u) / sizeof(float);
}

void vuomp_vu0_copy(float *restrict y, const float *restrict x, size_t n)
{
    size_t i = 0;
#ifdef VUOMP_HAS_COP2
    if (same_phase(y, x)) {
        size_t head = head_to_align(x);
        if (head > n) head = n;
        for (; i < head; i++) y[i] = x[i];
        size_t quads = (n - i) / 4;
        if (quads) { vuomp_cop2_copy_n4(y + i, x + i, quads); i += quads * 4; }
    }
#endif
    for (; i < n; i++) y[i] = x[i];
}

void vuomp_vu0_scale(float *restrict y, const float *restrict x, float a, size_t n)
{
    size_t i = 0;
#ifdef VUOMP_HAS_COP2
    float splat[4] __attribute__((aligned(16))) = {a, a, a, a};
    if (same_phase(y, x)) {
        size_t head = head_to_align(x);
        if (head > n) head = n;
        for (; i < head; i++) y[i] = a * x[i];
        size_t quads = (n - i) / 4;
        if (quads) { vuomp_cop2_scale_n4(y + i, x + i, splat, quads); i += quads * 4; }
    }
#else
    (void)0;
#endif
    for (; i < n; i++) y[i] = a * x[i];
}

void vuomp_vu0_add(float *restrict y, const float *restrict x,
                   const float *restrict z, size_t n)
{
    size_t i = 0;
#ifdef VUOMP_HAS_COP2
    if (same_phase(y, x) && same_phase(y, z)) {
        size_t head = head_to_align(x);
        if (head > n) head = n;
        for (; i < head; i++) y[i] = x[i] + z[i];
        size_t quads = (n - i) / 4;
        if (quads) { vuomp_cop2_add_n4(y + i, x + i, z + i, quads); i += quads * 4; }
    }
#endif
    for (; i < n; i++) y[i] = x[i] + z[i];
}

void vuomp_vu0_mul(float *restrict y, const float *restrict x,
                   const float *restrict z, size_t n)
{
    size_t i = 0;
#ifdef VUOMP_HAS_COP2
    if (same_phase(y, x) && same_phase(y, z)) {
        size_t head = head_to_align(x);
        if (head > n) head = n;
        for (; i < head; i++) y[i] = x[i] * z[i];
        size_t quads = (n - i) / 4;
        if (quads) { vuomp_cop2_mul_n4(y + i, x + i, z + i, quads); i += quads * 4; }
    }
#endif
    for (; i < n; i++) y[i] = x[i] * z[i];
}

void vuomp_vu0_axpy(float *restrict y, const float *restrict x, float a, size_t n)
{
    size_t i = 0;
#ifdef VUOMP_HAS_COP2
    float splat[4] __attribute__((aligned(16))) = {a, a, a, a};
    if (same_phase(y, x)) {
        size_t head = head_to_align(x);
        if (head > n) head = n;
        for (; i < head; i++) y[i] = a * x[i] + y[i];
        size_t quads = (n - i) / 4;
        if (quads) { vuomp_cop2_axpy_n4(y + i, x + i, splat, quads); i += quads * 4; }
    }
#endif
    for (; i < n; i++) y[i] = a * x[i] + y[i];
}

static void map_unary(float *restrict y, const float *restrict x, size_t n,
                      void (*cop2)(const float *, float *),
                      float (*scalar)(float))
{
    size_t i = 0;
#ifdef VUOMP_HAS_COP2
    if (cop2 && same_phase(y, x)) {
        size_t head = head_to_align(x);
        if (head > n) head = n;
        for (; i < head; i++) y[i] = scalar(x[i]);
        for (; i + 4 <= n; i += 4) cop2(x + i, y + i);
    }
#else
    (void)cop2;
#endif
    for (; i < n; i++) y[i] = scalar(x[i]);
}

void vuomp_vu0_sin(float *restrict y, const float *restrict x, size_t n)
{
#ifdef VUOMP_HAS_COP2
    map_unary(y, x, n, ps2_cop2_vsin4, __builtin_sinf);
#else
    map_unary(y, x, n, NULL, __builtin_sinf);
#endif
}

void vuomp_vu0_cos(float *restrict y, const float *restrict x, size_t n)
{
#ifdef VUOMP_HAS_COP2
    map_unary(y, x, n, ps2_cop2_vcos4, __builtin_cosf);
#else
    map_unary(y, x, n, NULL, __builtin_cosf);
#endif
}

void vuomp_vu0_sqrt(float *restrict y, const float *restrict x, size_t n)
{
#ifdef VUOMP_HAS_COP2
    map_unary(y, x, n, ps2_cop2_vsqrt4, __builtin_sqrtf);
#else
    map_unary(y, x, n, NULL, __builtin_sqrtf);
#endif
}

float vuomp_vu0_sum(const float *a, size_t n)
{
    size_t i = 0;
    float acc = 0.0f;
#ifdef VUOMP_HAS_COP2
    if (ps2_cop2_sum_n4) {
        size_t head = head_to_align(a);
        if (head > n) head = n;
        for (; i < head; i++) acc += a[i];
        size_t quads = (n - i) / 4;
        if (quads) {
            acc += ps2_cop2_sum_n4(a + i, quads);
            i += quads * 4;
        }
    }
#endif
    for (; i < n; i++) acc += a[i];
    return acc;
}

float vuomp_vu0_dot(const float *a, const float *b, size_t n)
{
    size_t i = 0;
    float acc = 0.0f;
#ifdef VUOMP_HAS_COP2
    if (ps2_cop2_dot_n4 && same_phase(a, b)) {
        size_t head = head_to_align(a) / 4;
        if (head > n) head = n;
        for (; i < head; i++) acc += a[i] * b[i];
        size_t quads = (n - i) / 4;
        if (quads) {
            acc += ps2_cop2_dot_n4(a + i, b + i, quads);
            i += quads * 4;
        }
    }
#else
    (void)0;
#endif
    for (; i < n; i++) acc += a[i] * b[i];
    return acc;
}
