#include "ps2_math.h"

#include <float.h>
#include <stdint.h>
#include <string.h>

/* Pure single-precision (REAL(4)) math layer for Sony PS2 Emotion Engine
 * (MIPS R5900). Avoids double-precision software emulation completely and
 * matches R5900 non-IEEE FPU behavior (no NaN/Inf/denormals, flush-to-zero,
 * round-toward-zero).
 */

static inline uint32_t f2u(float x)
{
    uint32_t u;
    memcpy(&u, &x, sizeof(u));
    return u;
}

static inline float u2f(uint32_t u)
{
    float x;
    memcpy(&x, &u, sizeof(x));
    return x;
}

float ps2_fabsf(float x)
{
    float r;
    __asm__("abs.s %0, %1" : "=f"(r) : "f"(x));
    return r;
}

float ps2_sqrtf(float x)
{
    if (x <= 0.0f)
        return 0.0f;
    float r;
    __asm__("sqrt.s %0, %1" : "=f"(r) : "f"(x));
    return r;
}

float ps2_floorf(float x)
{
    if (x >= 8388608.0f || x <= -8388608.0f)
        return x;
    int32_t i = (int32_t)x; /* R5900 truncates toward zero */
    float fi = (float)i;
    if (fi > x)
        fi -= 1.0f;
    return fi;
}

float ps2_ceilf(float x)
{
    if (x >= 8388608.0f || x <= -8388608.0f)
        return x;
    int32_t i = (int32_t)x;
    float fi = (float)i;
    if (fi < x)
        fi += 1.0f;
    return fi;
}

float ps2_fmodf(float x, float y)
{
    if (y == 0.0f)
        return 0.0f;
    float ay = ps2_fabsf(y);
    float ax = ps2_fabsf(x);
    if (ax < ay)
        return x;
    /* Fast quotient when ratio fits in 24-bit integer range */
    float q = ax / ay;
    if (q < 8388608.0f) {
        int32_t iq = (int32_t)q;
        float r = ax - (float)iq * ay;
        if (r >= ay)
            r -= ay;
        else if (r < 0.0f)
            r += ay;
        return (x < 0.0f) ? -r : r;
    }
    /* Large-ratio fallback using binary exponent reduction */
    uint32_t ux = f2u(ax);
    uint32_t uy = f2u(ay);
    int ex = (int)((ux >> 23) & 0xffu);
    int ey = (int)((uy >> 23) & 0xffu);
    uint32_t mx = (ux & 0x7fffffu) | 0x800000u;
    uint32_t my = (uy & 0x7fffffu) | 0x800000u;
    int n = ex - ey;
    while (n--) {
        uint32_t tmp = mx - my;
        if ((int32_t)tmp >= 0)
            mx = tmp;
        mx <<= 1;
        if (mx == 0u)
            return 0.0f;
    }
    uint32_t tmp = mx - my;
    if ((int32_t)tmp >= 0)
        mx = tmp;
    if (mx == 0u)
        return 0.0f;
    while (mx < 0x800000u) {
        mx <<= 1;
        ey--;
    }
    if (ey <= 0)
        return 0.0f;
    float r = u2f(((uint32_t)ey << 23) | (mx & 0x7fffffu));
    return (x < 0.0f) ? -r : r;
}

/* Cody-Waite PI/2 split into exact 12-bit-mantissa chunks for float */
#define PS2_INV_PI_2  0.63661977236758134f
#define PS2_PI_2_HI   1.5703125f         /* 0x3fc90000 */
#define PS2_PI_2_MID  4.83751297e-4f     /* 0x39fd9e00 */
#define PS2_PI_2_LO   7.54978995e-8f     /* 0x33a22169 */

static inline int32_t trig_reduce(float x, float *r_out)
{
    /* Nearest integer quadrant k = round(x / (pi/2)) */
    float fn = x * PS2_INV_PI_2;
    int32_t k = (int32_t)(fn + (fn >= 0.0f ? 0.5f : -0.5f));
    float fk = (float)k;
    float r = x - fk * PS2_PI_2_HI;
    r -= fk * PS2_PI_2_MID;
    r -= fk * PS2_PI_2_LO;
    *r_out = r;
    return k;
}

static inline float poly_sin(float r)
{
    float r2 = r * r;
    /* Minimax polynomial on [-pi/4, pi/4]: r * (1 + r^2*(-1/6 + r^2*(1/120 + r^2*(-1/5040 + r^2/362880)))) */
    float p = 2.7557319e-6f;
    p = p * r2 - 1.9841270e-4f;
    p = p * r2 + 8.3333338e-3f;
    p = p * r2 - 1.6666667e-1f;
    return r + r * (r2 * p);
}

static inline float poly_cos(float r)
{
    float r2 = r * r;
    float p = 2.4801587e-5f;
    p = p * r2 - 1.3888889e-3f;
    p = p * r2 + 4.1666668e-2f;
    p = p * r2 - 0.5f;
    return 1.0f + r2 * p;
}

float ps2_sinf(float x)
{
    float r;
    int32_t k = trig_reduce(x, &r);
    switch (k & 3) {
    case 0:  return  poly_sin(r);
    case 1:  return  poly_cos(r);
    case 2:  return -poly_sin(r);
    default: return -poly_cos(r);
    }
}

float ps2_cosf(float x)
{
    float r;
    int32_t k = trig_reduce(x, &r);
    switch (k & 3) {
    case 0:  return  poly_cos(r);
    case 1:  return -poly_sin(r);
    case 2:  return -poly_cos(r);
    default: return  poly_sin(r);
    }
}

float ps2_tanf(float x)
{
    float r;
    int32_t k = trig_reduce(x, &r);
    float s = poly_sin(r);
    float c = poly_cos(r);
    if (k & 1) {
        if (ps2_fabsf(s) < 1.0e-30f)
            return (s >= 0.0f) ? -FLT_MAX : FLT_MAX;
        return -c / s;
    }
    return s / c;
}

float ps2_atanf(float x)
{
    float ax = ps2_fabsf(x);
    float res;
    if (ax > 2.41421356f) {
        /* |x| > tan(3*pi/8): atan(x) = pi/2 - atan(1/x) */
        float t = 1.0f / ax;
        float t2 = t * t;
        float p = -0.0208351f;
        p = p * t2 + 0.0851330f;
        p = p * t2 - 0.1801410f;
        p = p * t2 + 0.3302995f;
        p = p * t2 - 0.9998660f;
        res = 1.57079633f + t * p;
    } else if (ax > 0.41421356f) {
        /* 0.4142 < |x| <= 2.4142: atan(x) = pi/4 + atan((x-1)/(x+1)) */
        float t = (ax - 1.0f) / (ax + 1.0f);
        float t2 = t * t;
        float p = 0.0208351f;
        p = p * t2 - 0.0851330f;
        p = p * t2 + 0.1801410f;
        p = p * t2 - 0.3302995f;
        p = p * t2 + 0.9998660f;
        res = 0.78539816f + t * p;
    } else {
        float t2 = ax * ax;
        float p = 0.0208351f;
        p = p * t2 - 0.0851330f;
        p = p * t2 + 0.1801410f;
        p = p * t2 - 0.3302995f;
        p = p * t2 + 0.9998660f;
        res = ax * p;
    }
    return (x < 0.0f) ? -res : res;
}

float ps2_atan2f(float y, float x)
{
    if (x == 0.0f && y == 0.0f)
        return 0.0f;
    if (x > 0.0f)
        return ps2_atanf(y / x);
    if (x < 0.0f) {
        float a = ps2_atanf(y / x);
        return (y >= 0.0f) ? (a + 3.14159265f) : (a - 3.14159265f);
    }
    return (y > 0.0f) ? 1.57079633f : -1.57079633f;
}

float ps2_asinf(float x)
{
    float ax = ps2_fabsf(x);
    if (ax >= 1.0f)
        return (x >= 0.0f) ? 1.57079633f : -1.57079633f;
    float res;
    if (ax > 0.5f) {
        float s = ps2_sqrtf(0.5f * (1.0f - ax));
        /* asin(x) = pi/2 - 2 * asin(sqrt((1 - |x|)/2)) */
        float t2 = s * s;
        float p = 0.0501743f;
        p = p * t2 + 0.0226707f;
        p = p * t2 + 0.0453543f;
        p = p * t2 + 0.0749997f;
        p = p * t2 + 0.1666667f;
        res = 1.57079633f - 2.0f * (s + s * (t2 * p));
    } else {
        float t2 = ax * ax;
        float p = 0.0501743f;
        p = p * t2 + 0.0226707f;
        p = p * t2 + 0.0453543f;
        p = p * t2 + 0.0749997f;
        p = p * t2 + 0.1666667f;
        res = ax + ax * (t2 * p);
    }
    return (x < 0.0f) ? -res : res;
}

float ps2_acosf(float x)
{
    if (x <= -1.0f)
        return 3.14159265f;
    if (x >= 1.0f)
        return 0.0f;
    if (x < 0.0f)
        return 3.14159265f - ps2_acosf(-x);
    if (x > 0.5f) {
        float s = ps2_sqrtf(0.5f * (1.0f - x));
        float t2 = s * s;
        float p = 0.0501743f;
        p = p * t2 + 0.0226707f;
        p = p * t2 + 0.0453543f;
        p = p * t2 + 0.0749997f;
        p = p * t2 + 0.1666667f;
        return 2.0f * (s + s * (t2 * p));
    }
    return 1.57079633f - ps2_asinf(x);
}

float ps2_expf(float x)
{
    if (x > 88.7228f)
        return FLT_MAX;
    if (x < -87.3365f)
        return 0.0f;

    /* x = k * ln(2) + r, |r| <= ln(2)/2 */
    float fn = x * 1.44269504f;
    int32_t k = (int32_t)(fn + (fn >= 0.0f ? 0.5f : -0.5f));
    float fk = (float)k;
    float r = x - fk * 0.693145752f;
    r -= fk * 1.42860682e-6f;

    /* Degree-6 polynomial for exp(r) */
    float p = 1.3888889e-3f;
    p = p * r + 8.3333338e-3f;
    p = p * r + 4.1666668e-2f;
    p = p * r + 1.6666667e-1f;
    p = p * r + 0.5f;
    float er = 1.0f + r * (1.0f + r * p);

    /* Scale by 2^k via IEEE single exponent bits (safe for -126 <= k <= 127) */
    int32_t e = k + 127;
    if (e <= 0)
        return 0.0f;
    if (e >= 255)
        return FLT_MAX;
    return er * u2f((uint32_t)e << 23);
}

float ps2_logf(float x)
{
    if (x <= 0.0f)
        return -FLT_MAX;

    uint32_t ux = f2u(x);
    int32_t e = (int32_t)((ux >> 23) & 0xffu) - 127;
    uint32_t m_bits = (ux & 0x7fffffu) | (127u << 23);
    float m = u2f(m_bits);
    if (m >= 1.41421356f) {
        m *= 0.5f;
        e += 1;
    }
    /* Atanh transform: u = (m - 1)/(m + 1), |u| <= 0.171573 */
    float u = (m - 1.0f) / (m + 1.0f);
    float u2 = u * u;
    float p = 0.11111111f;
    p = p * u2 + 0.14285714f;
    p = p * u2 + 0.20000000f;
    p = p * u2 + 0.33333333f;
    float log_m = 2.0f * u * (1.0f + u2 * p);
    float fe = (float)e;
    return log_m + fe * 0.693145752f + fe * 1.42860682e-6f;
}

float ps2_log10f(float x)
{
    return ps2_logf(x) * 0.434294482f;
}

/* Override standard C99 single-precision libm entrypoints when libps2math is linked. */
float sinf(float x)   { return ps2_sinf(x); }
float cosf(float x)   { return ps2_cosf(x); }
float tanf(float x)   { return ps2_tanf(x); }
float asinf(float x)  { return ps2_asinf(x); }
float acosf(float x)  { return ps2_acosf(x); }
float atanf(float x)  { return ps2_atanf(x); }
float atan2f(float y, float x) { return ps2_atan2f(y, x); }
float expf(float x)   { return ps2_expf(x); }
float logf(float x)   { return ps2_logf(x); }
float log10f(float x) { return ps2_log10f(x); }
float sqrtf(float x)  { return ps2_sqrtf(x); }
float fabsf(float x)  { return ps2_fabsf(x); }
float fmodf(float x, float y) { return ps2_fmodf(x, y); }
float floorf(float x) { return ps2_floorf(x); }
float ceilf(float x)  { return ps2_ceilf(x); }
