#include <stdio.h>
#include <kernel.h>

#define N 40

static float x[N + 2] __attribute__((aligned(16)));
static float z[N + 2] __attribute__((aligned(16)));
static float y[N + 2] __attribute__((aligned(16)));
static float r[N + 2] __attribute__((aligned(16)));

extern void saxpy_(const int *, const float *, const float *, const int *,
                   float *, const int *);
extern void scopy_(const int *, const float *, const int *, float *, const int *);
extern void sscal_(const int *, const float *, float *, const int *);
extern float sdot_(const int *, const float *, const int *, const float *,
                   const int *);
extern void sgemm_(const char *, const char *, const int *, const int *,
                   const int *, const float *, const float *, const int *,
                   const float *, const int *, const float *, float *,
                   const int *);
extern void sgemv_(const char *, const int *, const int *, const float *,
                   const float *, const int *, const float *, const int *,
                   const float *, float *, const int *);
extern void sger_(const int *, const int *, const float *, const float *,
                  const int *, const float *, const int *, float *, const int *);

static int fails;

static void chk(const char *name, const float *got, const float *ref, int n)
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

int main(void)
{
    const float a = 1.5f;
    const int n = N;
    const int one = 1;

    for (int i = 0; i < N + 2; i++) {
        x[i] = (float)(i + 1);
        z[i] = (float)(2 * i - 3);
    }

    /* SAXPY, unit stride */
    for (int i = 0; i < N; i++) {
        y[i] = z[i];
        r[i] = a * x[i] + z[i];
    }
    saxpy_(&n, &a, x, &one, y, &one);
    chk("saxpy_unit", y, r, N);

    /* SCOPY, unit stride */
    for (int i = 0; i < N; i++) { y[i] = 0.0f; r[i] = x[i]; }
    scopy_(&n, x, &one, y, &one);
    chk("scopy_unit", y, r, N);

    /* SSCAL, unit stride (in place) */
    for (int i = 0; i < N; i++) { y[i] = x[i]; r[i] = a * x[i]; }
    sscal_(&n, &a, y, &one);
    chk("sscal_unit", y, r, N);

    /* SDOT, unit stride */
    {
        float ref = 0.0f;
        for (int i = 0; i < N; i++) ref += x[i] * z[i];
        chk1("sdot_unit", sdot_(&n, x, &one, z, &one), ref);
    }

    /* SAXPY with stride 2 on x */
    {
        const int two = 2;
        const int ns = 20;
        float ref[20];
        for (int i = 0; i < ns; i++) {
            y[i] = z[i];
            ref[i] = z[i] + a * x[2 * i];
        }
        saxpy_(&ns, &a, x, &two, y, &one);
        chk("saxpy_stride2", y, ref, ns);
    }

    /* SDOT with stride 2 on both vectors */
    {
        const int two = 2;
        const int ns = 20;
        float ref = 0.0f;
        for (int i = 0; i < ns; i++) ref += x[2 * i] * z[2 * i];
        chk1("sdot_stride2", sdot_(&ns, x, &two, z, &two), ref);
    }

    /* SGEMM: C(8x4) = A(8x5) * B(5x4), column-major */
    {
        const int m = 8, nn = 4, k = 5, lda = 8, ldb = 5, ldc = 8;
        const float alpha = 1.0f, beta = 0.0f;
        float A[40], B[20], C[32], R[32];
        char ta = 'N', tb = 'N';
        for (int j = 0; j < k; j++)
            for (int i = 0; i < m; i++)
                A[i + j * lda] = (float)(i + 1) + 0.5f * (float)(j + 1);
        for (int j = 0; j < nn; j++)
            for (int i = 0; i < k; i++)
                B[i + j * ldb] = (float)(i + 1) - 0.25f * (float)(j + 1);
        for (int i = 0; i < m * nn; i++) C[i] = 0.0f;
        for (int j = 0; j < nn; j++)
            for (int i = 0; i < m; i++) {
                float s = 0.0f;
                for (int l = 0; l < k; l++) s += A[i + l * lda] * B[l + j * ldb];
                R[i + j * ldc] = alpha * s;
            }
        sgemm_(&ta, &tb, &m, &nn, &k, &alpha, A, &lda, B, &ldb, &beta, C, &ldc);
        chk("sgemm_nn", C, R, m * nn);
    }

    /* SGEMV: y := alpha*A*x + beta*y, A is 8x6 column-major (lda=8) */
    {
        const int m = 8, nn = 6, lda = 8;
        const float alpha = 1.25f, beta = 0.5f;
        float A[48], X[8], Y[8], R[8], Y0[8];
        for (int i = 0; i < m * nn; i++) A[i] = (float)(i % 41) * 0.01f + 0.1f;
        for (int i = 0; i < m; i++) { X[i] = (float)(i + 1) * 0.1f; Y[i] = (float)i * 0.05f; Y0[i] = Y[i]; }
        for (int i = 0; i < m; i++) {
            float s = 0.0f;
            for (int j = 0; j < nn; j++) s += A[i + j * lda] * X[j];
            R[i] = alpha * s + beta * Y0[i];
        }
        sgemv_("N", &m, &nn, &alpha, A, &lda, X, &one, &beta, Y, &one);
        chk("sgemv_n", Y, R, m);
    }

    /* SGER: A := alpha*x*y' + A, A is 6x5 column-major (lda=6) */
    {
        const int m = 6, nn = 5, lda = 6;
        const float alpha = -0.75f;
        float A[30], A0[30], X[6], Y[5], R[30];
        for (int i = 0; i < m * nn; i++) A[i] = (float)(i % 17) * 0.02f + 0.3f;
        for (int i = 0; i < m * nn; i++) A0[i] = A[i];
        for (int i = 0; i < m; i++) X[i] = (float)(i + 1) * 0.2f;
        for (int j = 0; j < nn; j++) Y[j] = (float)(j + 1) * 0.15f;
        for (int j = 0; j < nn; j++)
            for (int i = 0; i < m; i++)
                R[i + j * lda] = A0[i + j * lda] + alpha * X[i] * Y[j];
        sger_(&m, &nn, &alpha, X, &one, Y, &one, A, &lda);
        chk("sger", A, R, m * nn);
    }

    printf("SUMMARY failures=%d\n", fails);
    printf("__PS2_DONE__ %d\n", fails ? 1 : 0);
    fflush(stdout);
    SleepThread();
    return fails ? 1 : 0;
}
