#include "ps2_fortran.h"

#include <errno.h>
#include <malloc.h>
#include <stddef.h>
#include <stdint.h>

#ifndef PS2_FORTRAN_NO_HEAP
extern unsigned char ps2_fortran_arena[];
extern const size_t ps2_fortran_arena_bytes;
extern char _ps2_fortran_arena_size[] __attribute__((weak));
#endif

static size_t s_arena_used = 0;
static size_t s_arena_hwm = 0;

static void write_cstr(const char *s)
{
    unsigned len = 0;
    while (s[len] != '\0')
        len++;
    ps2_fortran_write(s, len);
}

static void write_usize(size_t val)
{
    char buf[24];
    unsigned idx = sizeof(buf);
    if (val == 0) {
        ps2_fortran_write("0", 1);
        return;
    }
    while (val > 0 && idx > 0) {
        buf[--idx] = (char)('0' + (val % 10u));
        val /= 10u;
    }
    ps2_fortran_write(&buf[idx], (unsigned)(sizeof(buf) - idx));
}

__attribute__((weak))
void ps2_fortran_oom_hook(size_t requested, size_t available)
{
    write_cstr("ps2-fortran OOM: requested=");
    write_usize(requested);
    write_cstr(" available=");
    write_usize(available);
    write_cstr(" arena_cap=");
    write_usize(ps2_fortran_arena_capacity());
    write_cstr("\n");
}

size_t ps2_fortran_arena_capacity(void)
{
#ifdef PS2_FORTRAN_NO_HEAP
    return 0;
#else
    size_t cap = ps2_fortran_arena_bytes;
    uintptr_t sym = (uintptr_t)_ps2_fortran_arena_size;
    if (sym != 0 && sym < cap)
        cap = (size_t)sym;
    return cap;
#endif
}

size_t ps2_fortran_arena_used(void)
{
    return s_arena_used;
}

size_t ps2_fortran_arena_hwm(void)
{
    return s_arena_hwm;
}

size_t ps2_fortran_heap_in_use(void)
{
#ifdef PS2_FORTRAN_NO_HEAP
    return 0;
#else
    struct mallinfo mi = mallinfo();
    return (size_t)mi.uordblks;
#endif
}

size_t ps2_fortran_arena_baseline(void)
{
    return s_arena_used;
}

void *_sbrk(ptrdiff_t incr)
{
#ifdef PS2_FORTRAN_NO_HEAP
    size_t req = (incr > 0) ? (size_t)incr : 0u;
    ps2_fortran_oom_hook(req, 0);
    errno = ENOMEM;
    return (void *)-1;
#else
    size_t cap = ps2_fortran_arena_capacity();
    unsigned char *base = ps2_fortran_arena;

    if (incr == 0)
        return (void *)(base + s_arena_used);

    if (incr < 0) {
        size_t dec = (size_t)(-(incr + 1)) + 1u;
        if (dec > s_arena_used) {
            errno = ENOMEM;
            return (void *)-1;
        }
        s_arena_used -= dec;
        return (void *)(base + s_arena_used + dec);
    }

    size_t req = (size_t)incr;
    size_t avail = (s_arena_used <= cap) ? (cap - s_arena_used) : 0u;
    if (req > avail) {
        ps2_fortran_oom_hook(req, avail);
        errno = ENOMEM;
        return (void *)-1;
    }

    void *prev = (void *)(base + s_arena_used);
    s_arena_used += req;
    if (s_arena_used > s_arena_hwm)
        s_arena_hwm = s_arena_used;
    return prev;
#endif
}
