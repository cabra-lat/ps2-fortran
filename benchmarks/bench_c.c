#include <math.h>
#include <stdint.h>
#include <ps2_fortran.h>
#include <ps2_math.h>

volatile float bench_sink_f = 0.0f;

void bench_sink_array(const float *arr, int n)
{
    float s = 0.0f;
    for (int i = 0; i < n; i += 64) {
        s += arr[i];
    }
    bench_sink_f += s;
}

void bench_sink_scalar(float v)
{
    bench_sink_f += v;
}

__attribute__((noinline))
void bench_c_matmul_64(const float *a, const float *b, float *c, int n)
{
    /* Column-major A(n,n) * B(n,n) -> C(n,n) matching Fortran layout */
    for (int j = 0; j < n; ++j) {
        for (int i = 0; i < n; ++i) {
            c[j * n + i] = 0.0f;
        }
        for (int p = 0; p < n; ++p) {
            float bpj = b[j * n + p];
            const float *ap = &a[p * n];
            float *cj = &c[j * n];
            for (int i = 0; i < n; ++i) {
                cj[i] += ap[i] * bpj;
            }
        }
    }
}

__attribute__((noinline))
float bench_c_dot_4096(const float *a, const float *b, int n)
{
    float acc = 0.0f;
    for (int i = 0; i < n; ++i) {
        acc += a[i] * b[i];
    }
    return acc;
}

__attribute__((noinline))
void bench_c_sin_4096(const float *in, float *out, int n)
{
    for (int i = 0; i < n; ++i) {
        out[i] = sinf(in[i]);
    }
}
