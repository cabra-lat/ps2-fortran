#include "ps2_math.h"

#include <stdint.h>
#include <stddef.h>

/* Fortran descriptor layout matching GCC libgfortran (ABI N32). */
typedef ptrdiff_t index_type;

typedef struct {
    index_type stride;
    index_type lbound;
    index_type ubound;
} descriptor_dimension;

typedef struct {
    void *base_addr;
    size_t offset;
    struct {
        size_t elem_len;
        int version;
        signed char rank;
        unsigned char type;
        signed short attribute;
    } dtype;
    descriptor_dimension dim[15];
} ps2_gfc_array_r4;

void ps2_vsinf(const float * restrict in, float * restrict out, size_t n)
{
    size_t i = 0;
#ifdef PS2_MATH_USE_COP2
    /* Handle alignment prefix so COP2 lqc2/sqc2 see 16-byte aligned pointers */
    if (((uintptr_t)in & 0xfu) == ((uintptr_t)out & 0xfu)) {
        while (i < n && (((uintptr_t)(in + i)) & 0xfu) != 0u) {
            out[i] = ps2_sinf(in[i]);
            i++;
        }
        while (i + 4u <= n) {
            /* COP2 vsin4 range-reduction assumes |x| fits 32-bit int*2/pi safely */
            float x0 = in[i], x1 = in[i+1], x2 = in[i+2], x3 = in[i+3];
            if (ps2_fabsf(x0) < 1.0e6f && ps2_fabsf(x1) < 1.0e6f &&
                ps2_fabsf(x2) < 1.0e6f && ps2_fabsf(x3) < 1.0e6f) {
                ps2_cop2_vsin4(in + i, out + i);
            } else {
                out[i]   = ps2_sinf(x0);
                out[i+1] = ps2_sinf(x1);
                out[i+2] = ps2_sinf(x2);
                out[i+3] = ps2_sinf(x3);
            }
            i += 4u;
        }
    }
#endif
    for (; i < n; i++)
        out[i] = ps2_sinf(in[i]);
}

void ps2_vcosf(const float * restrict in, float * restrict out, size_t n)
{
    size_t i = 0;
#ifdef PS2_MATH_USE_COP2
    if (((uintptr_t)in & 0xfu) == ((uintptr_t)out & 0xfu)) {
        while (i < n && (((uintptr_t)(in + i)) & 0xfu) != 0u) {
            out[i] = ps2_cosf(in[i]);
            i++;
        }
        while (i + 4u <= n) {
            float x0 = in[i], x1 = in[i+1], x2 = in[i+2], x3 = in[i+3];
            if (ps2_fabsf(x0) < 1.0e6f && ps2_fabsf(x1) < 1.0e6f &&
                ps2_fabsf(x2) < 1.0e6f && ps2_fabsf(x3) < 1.0e6f) {
                ps2_cop2_vcos4(in + i, out + i);
            } else {
                out[i]   = ps2_cosf(x0);
                out[i+1] = ps2_cosf(x1);
                out[i+2] = ps2_cosf(x2);
                out[i+3] = ps2_cosf(x3);
            }
            i += 4u;
        }
    }
#endif
    for (; i < n; i++)
        out[i] = ps2_cosf(in[i]);
}

void ps2_vsqrtf(const float * restrict in, float * restrict out, size_t n)
{
    size_t i = 0;
#ifdef PS2_MATH_USE_COP2
    if (((uintptr_t)in & 0xfu) == ((uintptr_t)out & 0xfu)) {
        while (i < n && (((uintptr_t)(in + i)) & 0xfu) != 0u) {
            out[i] = ps2_sqrtf(in[i]);
            i++;
        }
        while (i + 4u <= n) {
            if (in[i] >= 0.0f && in[i+1] >= 0.0f && in[i+2] >= 0.0f && in[i+3] >= 0.0f) {
                ps2_cop2_vsqrt4(in + i, out + i);
            } else {
                out[i]   = ps2_sqrtf(in[i]);
                out[i+1] = ps2_sqrtf(in[i+1]);
                out[i+2] = ps2_sqrtf(in[i+2]);
                out[i+3] = ps2_sqrtf(in[i+3]);
            }
            i += 4u;
        }
    }
#endif
    for (; i < n; i++)
        out[i] = ps2_sqrtf(in[i]);
}

float ps2_sum_r4(const float * restrict a, size_t n)
{
    size_t i = 0;
    float acc0 = 0.0f, acc1 = 0.0f, acc2 = 0.0f, acc3 = 0.0f;
#ifdef PS2_MATH_USE_COP2
    while (i < n && (((uintptr_t)(a + i)) & 0xfu) != 0u) {
        acc0 += a[i];
        i++;
    }
    size_t quads = (n - i) >> 2;
    if (quads > 0u) {
        acc0 += ps2_cop2_sum_n4(a + i, quads);
        i += quads * 4u;
    }
#else
    for (; i + 4u <= n; i += 4u) {
        acc0 += a[i];
        acc1 += a[i + 1u];
        acc2 += a[i + 2u];
        acc3 += a[i + 3u];
    }
#endif
    for (; i < n; i++)
        acc0 += a[i];
    return (acc0 + acc1) + (acc2 + acc3);
}

float ps2_dot_r4(const float * restrict a, const float * restrict b, size_t n)
{
    size_t i = 0;
    float acc0 = 0.0f, acc1 = 0.0f, acc2 = 0.0f, acc3 = 0.0f;
#ifdef PS2_MATH_USE_COP2
    if (((uintptr_t)a & 0xfu) == ((uintptr_t)b & 0xfu)) {
        while (i < n && (((uintptr_t)(a + i)) & 0xfu) != 0u) {
            acc0 += a[i] * b[i];
            i++;
        }
        size_t quads = (n - i) >> 2;
        if (quads > 0u) {
            acc0 += ps2_cop2_dot_n4(a + i, b + i, quads);
            i += quads * 4u;
        }
    } else
#endif
    {
        for (; i + 4u <= n; i += 4u) {
            acc0 += a[i]     * b[i];
            acc1 += a[i + 1] * b[i + 1];
            acc2 += a[i + 2] * b[i + 2];
            acc3 += a[i + 3] * b[i + 3];
        }
    }
    for (; i < n; i++)
        acc0 += a[i] * b[i];
    return (acc0 + acc1) + (acc2 + acc3);
}

void ps2_sgemm_nn(int m, int n, int k,
                  const float * restrict a, int lda,
                  const float * restrict b, int ldb,
                  float * restrict c, int ldc)
{
#ifdef PS2_MATH_USE_COP2
    if (m >= 4 && (m & 3) == 0 && n >= 1 && k >= 1 &&
        (((uintptr_t)a) & 0xfu) == 0u &&
        (((uintptr_t)c) & 0xfu) == 0u &&
        (lda & 3) == 0 && (ldc & 3) == 0) {
        ps2_cop2_sgemm4x_col(m, n, k, a, lda, b, ldb, c, ldc);
        return;
    }
#endif
    for (int j = 0; j < n; j++) {
        float *cj = c + (ptrdiff_t)j * ldc;
        const float *bj = b + (ptrdiff_t)j * ldb;
        for (int i = 0; i < m; i++)
            cj[i] = 0.0f;
        for (int p = 0; p < k; p++) {
            float bpj = bj[p];
            const float *ap = a + (ptrdiff_t)p * lda;
            int i = 0;
            for (; i + 4 <= m; i += 4) {
                cj[i]     += ap[i]     * bpj;
                cj[i + 1] += ap[i + 1] * bpj;
                cj[i + 2] += ap[i + 2] * bpj;
                cj[i + 3] += ap[i + 3] * bpj;
            }
            for (; i < m; i++)
                cj[i] += ap[i] * bpj;
        }
    }
}

/* libgfortran hooks invoked from generated/sum_r4.c and generated/matmul_r4.c */
int ps2_sum_r4_hook(const float * restrict src, index_type len,
                    index_type delta, float * restrict out)
{
    if (delta != 1 || len <= 0)
        return 0;
    *out = ps2_sum_r4(src, (size_t)len);
    return 1;
}

int ps2_matmul_r4_hook(ps2_gfc_array_r4 * const restrict retarray,
                       ps2_gfc_array_r4 * const restrict a,
                       ps2_gfc_array_r4 * const restrict b)
{
    if (a->dtype.rank != 2 || b->dtype.rank != 2 || retarray->dtype.rank != 2)
        return 0;

    index_type ax = a->dim[0].stride;
    index_type ay = a->dim[1].stride;
    index_type bx = b->dim[0].stride;
    index_type by = b->dim[1].stride;
    index_type rx = retarray->dim[0].stride;
    index_type ry = retarray->dim[1].stride;

    if (ax != 1 || bx != 1 || rx != 1 || ay <= 0 || by <= 0 || ry <= 0)
        return 0;

    index_type m = (a->dim[0].ubound - a->dim[0].lbound) + 1;
    index_type k = (a->dim[1].ubound - a->dim[1].lbound) + 1;
    index_type n = (b->dim[1].ubound - b->dim[1].lbound) + 1;
    if (m <= 0 || n <= 0 || k <= 0)
        return 0;

    ps2_sgemm_nn((int)m, (int)n, (int)k,
                 (const float *)a->base_addr, (int)ay,
                 (const float *)b->base_addr, (int)by,
                 (float *)retarray->base_addr, (int)ry);
    return 1;
}
