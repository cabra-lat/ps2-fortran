#include <stdio.h>
#include <kernel.h>
#include <timer.h>

#define MAXN 262144
#define PAD 64
#define TOTAL (1u << 23)

#define BUSCLK 147456000.0

static float x[MAXN + PAD] __attribute__((aligned(16)));
static float z[MAXN + PAD] __attribute__((aligned(16)));
static float y[MAXN + PAD] __attribute__((aligned(16)));
static volatile float sink;

#define NOINL __attribute__((noinline))

NOINL void v_copy(float *restrict d, const float *restrict s, int n)
{
#pragma omp simd
    for (int i = 0; i < n; i++) d[i] = s[i];
}
NOINL void v_scale(float *restrict d, const float *restrict s, float a, int n)
{
#pragma omp simd
    for (int i = 0; i < n; i++) d[i] = a * s[i];
}
NOINL void v_add(float *restrict d, const float *restrict a, const float *restrict b, int n)
{
#pragma omp simd
    for (int i = 0; i < n; i++) d[i] = a[i] + b[i];
}
NOINL void v_mul(float *restrict d, const float *restrict a, const float *restrict b, int n)
{
#pragma omp simd
    for (int i = 0; i < n; i++) d[i] = a[i] * b[i];
}
NOINL void v_axpy(float *restrict d, const float *restrict s, float a, int n)
{
#pragma omp simd
    for (int i = 0; i < n; i++) d[i] = a * s[i] + d[i];
}
NOINL float v_dot(const float *restrict a, const float *restrict b, int n)
{
    float s = 0.0f;
#pragma omp simd reduction(+:s)
    for (int i = 0; i < n; i++) s += a[i] * b[i];
    return s;
}

NOINL __attribute__((optimize("no-tree-loop-distribute-patterns")))
void s_copy(float *restrict d, const float *restrict s, int n)
{
    for (int i = 0; i < n; i++) d[i] = s[i];
}
NOINL void s_scale(float *restrict d, const float *restrict s, float a, int n)
{
    for (int i = 0; i < n; i++) d[i] = a * s[i];
}
NOINL void s_add(float *restrict d, const float *restrict a, const float *restrict b, int n)
{
    for (int i = 0; i < n; i++) d[i] = a[i] + b[i];
}
NOINL void s_mul(float *restrict d, const float *restrict a, const float *restrict b, int n)
{
    for (int i = 0; i < n; i++) d[i] = a[i] * b[i];
}
NOINL void s_axpy(float *restrict d, const float *restrict s, float a, int n)
{
    for (int i = 0; i < n; i++) d[i] = a * s[i] + d[i];
}
NOINL float s_dot(const float *restrict a, const float *restrict b, int n)
{
    float s = 0.0f;
    for (int i = 0; i < n; i++) s += a[i] * b[i];
    return s;
}

static u64 ticks(void) { return GetTimerSystemTime(); }

#define BENCH(name, n, scall, vcall) do {                                  \
    unsigned reps = TOTAL / (unsigned)(n);                                  \
    if (!reps) reps = 1;                                                    \
    u64 t0 = ticks();                                                       \
    for (unsigned r = 0; r < reps; r++) { scall; __asm__ __volatile__("" ::: "memory"); } \
    u64 t1 = ticks();                                                      \
    u64 t2 = ticks();                                                       \
    for (unsigned r = 0; r < reps; r++) { vcall; __asm__ __volatile__("" ::: "memory"); } \
    u64 t3 = ticks();                                                      \
    double e = (double)n * (double)reps;                                    \
    double sc = (double)(t1 - t0), vu = (double)(t3 - t2);                  \
    printf("%-6s n=%-7d reps=%-5u scalar=%-9.0f vu=%-9.0f speedup=%5.2fx vu_ns/elem=%.3f\n", \
           name, n, reps, sc, vu, sc / vu, vu * 1e9 / BUSCLK / e);          \
} while (0)

int main(void)
{
    static const int sizes[] = { 256, 1024, 4096, 16384, 65536, 262144 };
    const float a = 1.5f;

    for (int i = 0; i < MAXN; i++) {
        x[i] = (float)(i % 97) * 0.01f + 0.5f;
        z[i] = (float)(i % 89) * 0.02f + 0.25f;
        y[i] = 0.0f;
    }

    printf("EE clock (timer) = %.0f Hz\n", BUSCLK);
    for (unsigned si = 0; si < sizeof(sizes) / sizeof(sizes[0]); si++) {
        int n = sizes[si];
        BENCH("copy",  n, s_copy(y, x, n),                v_copy(y, x, n));
        BENCH("scale", n, s_scale(y, x, a, n),             v_scale(y, x, a, n));
        BENCH("add",   n, s_add(y, x, z, n),               v_add(y, x, z, n));
        BENCH("mul",   n, s_mul(y, x, z, n),               v_mul(y, x, z, n));
        BENCH("axpy",  n, s_axpy(y, x, a, n),              v_axpy(y, x, a, n));
        BENCH("dot",   n, sink += s_dot(x, z, n),          sink += v_dot(x, z, n));
    }

    printf("sink=%f\n", (double)sink);
    printf("__PS2_DONE__ 0\n");
    fflush(stdout);
    SleepThread();
    return 0;
}
