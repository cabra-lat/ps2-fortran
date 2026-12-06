/* Integration test for the ps2_vu_omp plugin + libvuomp runtime.
 *
 * Each `#pragma omp simd` loop below is rewritten by the plugin into a single
 * call to the matching libvuomp VU0 kernel.  We compute a scalar reference on
 * the EE itself (same rounding as the target) and compare the two.  Prints
 * PASS/FAIL lines and a final "__PS2_DONE__ <code>" marker for pcsx2-run.sh.
 */
#include <stdio.h>
#include <kernel.h>

#define N 40

static float x[N + 2] __attribute__((aligned(16)));
static float z[N + 2] __attribute__((aligned(16)));
static float y[N + 2] __attribute__((aligned(16)));
static float r[N + 2] __attribute__((aligned(16)));

void k_copy(float *restrict yy, const float *restrict xx, int n)
{
#pragma omp simd
    for (int i = 0; i < n; i++) yy[i] = xx[i];
}

void k_scale(float *restrict yy, const float *restrict xx, float a, int n)
{
#pragma omp simd
    for (int i = 0; i < n; i++) yy[i] = a * xx[i];
}

void k_add(float *restrict yy, const float *restrict xx, const float *restrict zz, int n)
{
#pragma omp simd
    for (int i = 0; i < n; i++) yy[i] = xx[i] + zz[i];
}

void k_mul(float *restrict yy, const float *restrict xx, const float *restrict zz, int n)
{
#pragma omp simd
    for (int i = 0; i < n; i++) yy[i] = xx[i] * zz[i];
}

void k_axpy(float *restrict yy, const float *restrict xx, float a, int n)
{
#pragma omp simd
    for (int i = 0; i < n; i++) yy[i] = a * xx[i] + yy[i];
}

float k_dot(const float *restrict xx, const float *restrict zz, int n)
{
    float s = 0.0f;
#pragma omp simd reduction(+:s)
    for (int i = 0; i < n; i++) s += xx[i] * zz[i];
    return s;
}

static int fails;

static void chk1(const char *name, float got, float ref)
{
    float d = got - ref;
    if (d < 0) d = -d;
    float m = ref < 0 ? -ref : ref;
    if (d > 1e-4f * (1.0f + m)) {
        printf("FAIL %s got=%f ref=%f\n", name, got, ref);
        fails++;
        return;
    }
    printf("PASS %s\n", name);
}

static void chk(const char *name, float *got, float *ref, int n)
{
    for (int i = 0; i < n; i++) {
        float d = got[i] - ref[i];
        if (d < 0) d = -d;
        float m = ref[i] < 0 ? -ref[i] : ref[i];
        if (d > 1e-4f * (1.0f + m)) {
            printf("FAIL %s at %d\n", name, i);
            fails++;
            return;
        }
    }
    printf("PASS %s\n", name);
}

static void fill_inputs(void)
{
    for (int i = 0; i < N + 2; i++) {
        x[i] = (float)(i + 1);
        z[i] = (float)(2 * i - 3);
    }
}

int main(void)
{
    const float a = 1.5f;

    /* --- aligned, trip count multiple of 4 (COP2 fast path) --- */
    fill_inputs();
    for (int i = 0; i < N; i++) r[i] = x[i];
    for (int i = 0; i < N; i++) y[i] = 0.0f;
    k_copy(y, x, N);
    chk("copy_aligned", y, r, N);

    for (int i = 0; i < N; i++) r[i] = a * x[i];
    k_scale(y, x, a, N);
    chk("scale_aligned", y, r, N);

    for (int i = 0; i < N; i++) r[i] = x[i] + z[i];
    k_add(y, x, z, N);
    chk("add_aligned", y, r, N);

    for (int i = 0; i < N; i++) r[i] = x[i] * z[i];
    k_mul(y, x, z, N);
    chk("mul_aligned", y, r, N);

    for (int i = 0; i < N; i++) {
        y[i] = (float)i;
        r[i] = a * x[i] + y[i];
    }
    k_axpy(y, x, a, N);
    chk("axpy_aligned", y, r, N);

    /* --- tail (n not a multiple of 4) --- */
    const int nt = 37;
    for (int i = 0; i < nt; i++) r[i] = a * x[i] + z[i];
    for (int i = 0; i < nt; i++) y[i] = z[i];
    k_axpy(y, x, a, nt);
    chk("axpy_tail", y, r, nt);

    /* --- misaligned source (different 16B phase -> scalar path) --- */
    for (int i = 0; i < N; i++) r[i] = a * x[i + 1];
    k_scale(y, x + 1, a, N);
    chk("scale_misaligned", y, r, N);

    /* --- reduction / dot product --- */
    {
        float ref = 0.0f;
        for (int i = 0; i < N; i++) ref += x[i] * z[i];
        chk1("dot_aligned", k_dot(x, z, N), ref);
    }
    {
        const int nd = 37;
        float ref = 0.0f;
        for (int i = 0; i < nd; i++) ref += x[i] * z[i];
        chk1("dot_tail", k_dot(x, z, nd), ref);
    }
    {
        float ref = 0.0f;
        for (int i = 0; i < N; i++) ref += x[i + 1] * z[i];
        chk1("dot_misaligned", k_dot(x + 1, z, N), ref);
    }

    printf("SUMMARY failures=%d\n", fails);
    printf("__PS2_DONE__ %d\n", fails ? 1 : 0);
    fflush(stdout);
    SleepThread();
    return fails ? 1 : 0;
}
