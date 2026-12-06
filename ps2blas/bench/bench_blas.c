#include <stdio.h>
#include <kernel.h>
#include <timer.h>

#define BUSCLK 147456000.0
#define NV 65536
#define PAD 64
#define MM 128

static float X[NV + PAD] __attribute__((aligned(16)));
static float Y[NV + PAD] __attribute__((aligned(16)));
static float A[MM * MM] __attribute__((aligned(16)));
static float B[MM * MM] __attribute__((aligned(16)));
static float C[MM * MM] __attribute__((aligned(16)));
static volatile float sink;

extern void saxpy_(const int *, const float *, const float *, const int *,
                   float *, const int *);
extern float sdot_(const int *, const float *, const int *, const float *,
                   const int *);
extern void sscal_(const int *, const float *, float *, const int *);
extern void scopy_(const int *, const float *, const int *, float *, const int *);
extern void sgemv_(const char *, const int *, const int *, const float *,
                   const float *, const int *, const float *, const int *,
                   const float *, float *, const int *);
extern void sger_(const int *, const int *, const float *, const float *,
                  const int *, const float *, const int *, float *, const int *);
extern void sgemm_(const char *, const char *, const int *, const int *,
                   const int *, const float *, const float *, const int *,
                   const float *, const int *, const float *, float *,
                   const int *);

static u64 ticks(void) { return GetTimerSystemTime(); }

#define MBAR __asm__ __volatile__("" ::: "memory")

int main(void)
{
    const int one = 1;
    const float a = 1.5f;

    for (int i = 0; i < NV + PAD; i++) {
        X[i] = (float)(i % 97) * 0.01f + 0.5f;
        Y[i] = (float)(i % 89) * 0.02f + 0.25f;
    }
    for (int i = 0; i < MM * MM; i++) {
        A[i] = (float)(i % 53) * 0.01f + 0.1f;
        B[i] = (float)(i % 47) * 0.02f + 0.2f;
        C[i] = 0.0f;
    }

    int n = NV;
    {
        unsigned reps = 64;
        u64 t0 = ticks();
        for (unsigned r = 0; r < reps; r++) { saxpy_(&n, &a, X, &one, Y, &one); MBAR; }
        u64 t1 = ticks();
        printf("saxpy ticks=%llu ns/elem=%.3f\n", (unsigned long long)(t1 - t0),
               (double)(t1 - t0) * 1e9 / BUSCLK / ((double)n * reps));
    }
    {
        unsigned reps = 64;
        u64 t0 = ticks();
        for (unsigned r = 0; r < reps; r++) { sink += sdot_(&n, X, &one, Y, &one); MBAR; }
        u64 t1 = ticks();
        printf("sdot  ticks=%llu ns/elem=%.3f\n", (unsigned long long)(t1 - t0),
               (double)(t1 - t0) * 1e9 / BUSCLK / ((double)n * reps));
    }
    {
        unsigned reps = 64;
        u64 t0 = ticks();
        for (unsigned r = 0; r < reps; r++) { sscal_(&n, &a, Y, &one); MBAR; }
        u64 t1 = ticks();
        printf("sscal ticks=%llu ns/elem=%.3f\n", (unsigned long long)(t1 - t0),
               (double)(t1 - t0) * 1e9 / BUSCLK / ((double)n * reps));
    }
    {
        unsigned reps = 64;
        u64 t0 = ticks();
        for (unsigned r = 0; r < reps; r++) { scopy_(&n, X, &one, Y, &one); MBAR; }
        u64 t1 = ticks();
        printf("scopy ticks=%llu ns/elem=%.3f\n", (unsigned long long)(t1 - t0),
               (double)(t1 - t0) * 1e9 / BUSCLK / ((double)n * reps));
    }
    {
        int m = MM, nn = MM, lda = MM;
        float alpha = 1.0f, beta = 0.0f;
        unsigned reps = 200;
        u64 t0 = ticks();
        for (unsigned r = 0; r < reps; r++) {
            sgemv_("N", &m, &nn, &alpha, A, &lda, X, &one, &beta, Y, &one); MBAR;
        }
        u64 t1 = ticks();
        printf("sgemv ticks=%llu mflops=%.2f\n", (unsigned long long)(t1 - t0),
               2.0 * MM * MM * reps / ((double)(t1 - t0) / BUSCLK) / 1e6);
    }
    {
        int m = MM, nn = MM, lda = MM;
        float alpha = 1.0f;
        unsigned reps = 200;
        u64 t0 = ticks();
        for (unsigned r = 0; r < reps; r++) {
            sger_(&m, &nn, &alpha, X, &one, Y, &one, A, &lda); MBAR;
        }
        u64 t1 = ticks();
        printf("sger  ticks=%llu mflops=%.2f\n", (unsigned long long)(t1 - t0),
               2.0 * MM * MM * reps / ((double)(t1 - t0) / BUSCLK) / 1e6);
    }
    {
        int m = 64, nn = 64, kk = 64, lda = 64, ldb = 64, ldc = 64;
        float alpha = 1.0f, beta = 0.0f;
        unsigned reps = 64;
        u64 t0 = ticks();
        for (unsigned r = 0; r < reps; r++) {
            sgemm_("N", "N", &m, &nn, &kk, &alpha, A, &lda, B, &ldb, &beta, C, &ldc);
            MBAR;
        }
        u64 t1 = ticks();
        printf("sgemm ticks=%llu mflops=%.2f\n", (unsigned long long)(t1 - t0),
               2.0 * 64 * 64 * 64 * reps / ((double)(t1 - t0) / BUSCLK) / 1e6);
    }

    printf("sink=%f\n", (double)sink);
    printf("__PS2_DONE__ 0\n");
    fflush(stdout);
    SleepThread();
    return 0;
}
