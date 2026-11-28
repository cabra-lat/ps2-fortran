#define NEWLIB_PORT_AWARE
#include <stdint.h>

extern void __real_ps2_fortran_halt(int code) __attribute__((noreturn));
extern void ps2_fortran_write(const char *buf, unsigned len);

static void emit_exit_marker(int code)
{
    char buf[40];
    int pos = 0;
    const char *pfx = "__PS2_DG_EXIT__ ";
    while (pfx[pos]) {
        buf[pos] = pfx[pos];
        ++pos;
    }
    if (code < 0) {
        buf[pos++] = '-';
        code = -code;
    }
    char digits[16];
    int d = 0;
    unsigned u = (unsigned)code;
    do {
        digits[d++] = (char)('0' + (u % 10u));
        u /= 10u;
    } while (u != 0u && d < (int)sizeof(digits));
    while (d > 0) {
        buf[pos++] = digits[--d];
    }
    buf[pos++] = '\n';
    ps2_fortran_write(buf, (unsigned)pos);
}

void __attribute__((noreturn)) __wrap_ps2_fortran_halt(int code)
{
    emit_exit_marker(code);
    __real_ps2_fortran_halt(code);
}

void __attribute__((noreturn)) __wrap___libcglue_exit(int code)
{
    emit_exit_marker(code);
    __real_ps2_fortran_halt(code);
}
