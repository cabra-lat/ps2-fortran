#ifndef PS2_FORTRAN_H
#define PS2_FORTRAN_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/**
 * Weak-linked output hook for Fortran runtime diagnostics and stdout/stderr.
 * Default implementation routes output via ps2sdk (ps2link-visible console).
 * Users may define a strong ps2_fortran_write() to render on GS or silence it.
 */
void ps2_fortran_write(const char *buf, unsigned len);

/**
 * Weak-linked out-of-memory hook invoked by _sbrk() on arena exhaustion
 * before returning (void *)-1. Implementations MUST NOT call malloc().
 */
void ps2_fortran_oom_hook(size_t requested, size_t available);

/**
 * Default static arena size in bytes (4 MiB). Can be capped at link time via
 * -Wl,--defsym=_ps2_fortran_arena_size=<bytes> or replaced by defining strong
 * ps2_fortran_arena[] and ps2_fortran_arena_bytes symbols.
 */
#ifndef PS2_FORTRAN_DEFAULT_ARENA_SIZE
#define PS2_FORTRAN_DEFAULT_ARENA_SIZE (4u * 1024u * 1024u)
#endif

/** Returns effective capacity of the static heap arena in bytes (0 if NO_HEAP). */
size_t ps2_fortran_arena_capacity(void);

/** Returns bytes currently claimed from the static arena by _sbrk(). */
size_t ps2_fortran_arena_used(void);

/** Returns peak _sbrk() high-water mark in bytes. */
size_t ps2_fortran_arena_hwm(void);

/** Returns live bytes currently allocated inside newlib's heap (mallinfo uordblks). */
size_t ps2_fortran_heap_in_use(void);

/** Resets diagnostic counters where supported (returns current used bytes). */
size_t ps2_fortran_arena_baseline(void);

/**
 * Initialize and query EE hardware timer T0/T1 monotonic clock (wrap-safe).
 * T0 runs at kBUSCLK/16 (9,216,000 Hz); T1 runs at kBUSCLK/256 (576,000 Hz).
 */
void ps2_fortran_timers_init(void);
uint64_t ps2_fortran_timer_t0_ticks64(void);
uint64_t ps2_fortran_timer_t1_ticks64(void);
uint32_t ps2_fortran_timer_t0_rate_hz(void);
uint32_t ps2_fortran_timer_t1_rate_hz(void);
uint32_t ps2_fortran_timer_t0_overflows(void);
uint32_t ps2_fortran_timer_t1_overflows(void);

/** Read EE COP0 Count register ($9, incremented at EE CPU clock 294.912 MHz). */
uint32_t ps2_fortran_ee_cycles32(void);
uint64_t ps2_fortran_ee_cycles64(void);

/** Terminate execution cleanly with exit_code, never returning. */
void ps2_fortran_halt(int exit_code) __attribute__((noreturn));

/** libgfortran PS2 runtime hooks called by configured libgfortran. */
void ps2_fortran_system_clock_4(int32_t *count, int32_t *count_rate, int32_t *count_max);
void ps2_fortran_system_clock_8(int64_t *count, int64_t *count_rate, int64_t *count_max);
void ps2_fortran_cpu_time_4(float *seconds);
void ps2_fortran_cpu_time_8(double *seconds);
uint64_t ps2_fortran_entropy64(void);

#ifdef __cplusplus
}
#endif

#endif /* PS2_FORTRAN_H */
