#include "ps2_fortran.h"

#include <kernel.h>
#include <mipscopaccess.h>
#include <timer.h>

/* EE timer T0 runs at kBUSCLK/16 = 9,216,000 Hz (wraps every ~7.11 ms).
 * EE timer T1 runs at kBUSCLK/256 = 576,000 Hz (wraps every ~113.78 ms).
 * Both are 16-bit hardware up-counters extended to 64-bit via INTC_TIM0/1
 * overflow interrupts plus hardware OVFF race-checked reads.
 * T2 is untouched so ps2sdk's GetTimerSystemTime() continues working.
 */

#define PS2_T0_RATE_HZ ((uint32_t)(kBUSCLKBY16))
#define PS2_T1_RATE_HZ ((uint32_t)(kBUSCLKBY256))
#define PS2_TN_OVFF_BIT (1u << 11)
#define PS2_TN_EQUF_BIT (1u << 10)
#define PS2_TN_OVFE_BIT (1u << 9)
#define PS2_TN_CUE_BIT  (1u << 7)

static volatile uint64_t s_t0_overflows = 0;
static volatile uint64_t s_t1_overflows = 0;
static int s_t0_handler_id = -1;
static int s_t1_handler_id = -1;
static int s_timers_initialized = 0;

static s32 tim0_overflow_handler(s32 cause, void *arg, void *addr)
{
    (void)cause;
    (void)arg;
    (void)addr;
    u32 mode = *T0_MODE;
    if (mode & PS2_TN_OVFF_BIT) {
        s_t0_overflows++;
        *T0_MODE = (mode & ~PS2_TN_EQUF_BIT) | PS2_TN_OVFF_BIT;
    }
    ExitHandler();
    return 0;
}

static s32 tim1_overflow_handler(s32 cause, void *arg, void *addr)
{
    (void)cause;
    (void)arg;
    (void)addr;
    u32 mode = *T1_MODE;
    if (mode & PS2_TN_OVFF_BIT) {
        s_t1_overflows++;
        *T1_MODE = (mode & ~PS2_TN_EQUF_BIT) | PS2_TN_OVFF_BIT;
    }
    ExitHandler();
    return 0;
}

void ps2_fortran_timers_init(void)
{
    if (s_timers_initialized)
        return;

    u32 oldintr = DIntr();
    s_t0_overflows = 0;
    s_t1_overflows = 0;

    s_t0_handler_id = AddIntcHandler2(INTC_TIM0, tim0_overflow_handler, 0, NULL);
    s_t1_handler_id = AddIntcHandler2(INTC_TIM1, tim1_overflow_handler, 0, NULL);

    /* Stop, clear flags & counters, then start free-running with OVFE=1. */
    *T0_MODE = PS2_TN_OVFF_BIT | PS2_TN_EQUF_BIT;
    *T0_COUNT = 0;
    *T0_COMP = 0;
    *T0_MODE = Tn_MODE(1, 0, 0, 0, 0, 1, 0, 1, 1, 1);

    *T1_MODE = PS2_TN_OVFF_BIT | PS2_TN_EQUF_BIT;
    *T1_COUNT = 0;
    *T1_COMP = 0;
    *T1_MODE = Tn_MODE(2, 0, 0, 0, 0, 1, 0, 1, 1, 1);

    if (s_t0_handler_id >= 0)
        EnableIntc(INTC_TIM0);
    if (s_t1_handler_id >= 0)
        EnableIntc(INTC_TIM1);

    s_timers_initialized = 1;
    if (oldintr)
        EIntr();
}

void ps2_fortran_timers_deinit(void)
{
    if (!s_timers_initialized)
        return;

    u32 oldintr = DIntr();
    *T0_MODE = PS2_TN_OVFF_BIT | PS2_TN_EQUF_BIT;
    *T1_MODE = PS2_TN_OVFF_BIT | PS2_TN_EQUF_BIT;

    if (s_t0_handler_id >= 0) {
        DisableIntc(INTC_TIM0);
        RemoveIntcHandler(INTC_TIM0, s_t0_handler_id);
        s_t0_handler_id = -1;
    }
    if (s_t1_handler_id >= 0) {
        DisableIntc(INTC_TIM1);
        RemoveIntcHandler(INTC_TIM1, s_t1_handler_id);
        s_t1_handler_id = -1;
    }
    s_timers_initialized = 0;
    if (oldintr)
        EIntr();
}

static uint64_t read_timer_64(volatile unsigned int *count_reg,
                              volatile unsigned int *mode_reg,
                              volatile uint64_t *ovf_counter)
{
    if (!s_timers_initialized)
        ps2_fortran_timers_init();

    u32 oldintr = DIntr();
    u32 low = *count_reg & 0xFFFFu;
    u32 mode = *mode_reg;
    if (mode & PS2_TN_OVFF_BIT) {
        (*ovf_counter)++;
        *mode_reg = (mode & ~PS2_TN_EQUF_BIT) | PS2_TN_OVFF_BIT;
        low = *count_reg & 0xFFFFu;
    }
    uint64_t ticks = ((*ovf_counter) << 16) | (uint64_t)low;
    if (oldintr)
        EIntr();
    return ticks;
}

uint64_t ps2_fortran_timer_t0_ticks64(void)
{
    return read_timer_64(T0_COUNT, T0_MODE, &s_t0_overflows);
}

uint64_t ps2_fortran_timer_t1_ticks64(void)
{
    return read_timer_64(T1_COUNT, T1_MODE, &s_t1_overflows);
}

uint32_t ps2_fortran_timer_t0_rate_hz(void)
{
    return PS2_T0_RATE_HZ;
}

uint32_t ps2_fortran_timer_t1_rate_hz(void)
{
    return PS2_T1_RATE_HZ;
}

uint32_t ps2_fortran_timer_t0_overflows(void)
{
    return (uint32_t)s_t0_overflows;
}

uint32_t ps2_fortran_timer_t1_overflows(void)
{
    return (uint32_t)s_t1_overflows;
}

uint32_t ps2_fortran_ee_cycles32(void)
{
    return (uint32_t)get_mips_cop_reg(0, COP0_REG_Count);
}

uint64_t ps2_fortran_ee_cycles64(void)
{
    static uint32_t prev_cnt = 0;
    static uint64_t hi_cnt = 0;
    u32 oldintr = DIntr();
    uint32_t now = (uint32_t)get_mips_cop_reg(0, COP0_REG_Count);
    if (now < prev_cnt)
        hi_cnt += (1ULL << 32);
    prev_cnt = now;
    uint64_t res = hi_cnt | (uint64_t)now;
    if (oldintr)
        EIntr();
    return res;
}

void ps2_fortran_system_clock_4(int32_t *count, int32_t *count_rate, int32_t *count_max)
{
    if (count) {
        uint64_t ticks = ps2_fortran_timer_t1_ticks64();
        /* Wrap cleanly in [0, INT32_MAX] (0x7fffffff). */
        *count = (int32_t)(ticks & 0x7FFFFFFFULL);
    }
    if (count_rate)
        *count_rate = (int32_t)PS2_T1_RATE_HZ;
    if (count_max)
        *count_max = 0x7FFFFFFF;
}

void ps2_fortran_system_clock_8(int64_t *count, int64_t *count_rate, int64_t *count_max)
{
    if (count) {
        uint64_t ticks = ps2_fortran_timer_t0_ticks64();
        *count = (int64_t)(ticks & 0x7FFFFFFFFFFFFFFFULL);
    }
    if (count_rate)
        *count_rate = (int64_t)PS2_T0_RATE_HZ;
    if (count_max)
        *count_max = 0x7FFFFFFFFFFFFFFFLL;
}

void ps2_fortran_cpu_time_4(float *seconds)
{
    if (seconds) {
        uint64_t ticks = ps2_fortran_timer_t0_ticks64();
        /* Compute integer seconds + remainder in single-precision-friendly range. */
        uint64_t whole = ticks / PS2_T0_RATE_HZ;
        uint64_t rem = ticks % PS2_T0_RATE_HZ;
        *seconds = (float)whole + ((float)rem / (float)PS2_T0_RATE_HZ);
    }
}

void ps2_fortran_cpu_time_8(double *seconds)
{
    if (seconds) {
        uint64_t ticks = ps2_fortran_timer_t0_ticks64();
        *seconds = (double)ticks / (double)PS2_T0_RATE_HZ;
    }
}

uint64_t ps2_fortran_entropy64(void)
{
    uint32_t c0 = (uint32_t)get_mips_cop_reg(0, COP0_REG_Count);
    uint32_t t0 = *T0_COUNT & 0xFFFFu;
    uint32_t t1 = *T1_COUNT & 0xFFFFu;
    uint64_t x = ((uint64_t)c0 << 32) ^ ((uint64_t)t0 << 16) ^ (uint64_t)t1 ^ 0x9e3779b97f4a7c15ULL;
    x = (x ^ (x >> 30)) * 0xbf58476d1ce4e5b9ULL;
    x = (x ^ (x >> 27)) * 0x94d049bb133111ebULL;
    return x ^ (x >> 31);
}
