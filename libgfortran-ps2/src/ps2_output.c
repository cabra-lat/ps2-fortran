#define NEWLIB_PORT_AWARE
#include "ps2_fortran.h"

#include <fileio.h>
#include <kernel.h>
#include <stdio.h>
#include <stdlib.h>

extern void ps2_fortran_timers_deinit(void) __attribute__((weak));
extern void _gfortrani_get_args(int *argc, char ***argv) __attribute__((weak));

/**
 * Default weak output hook: writes directly via ps2sdk IOP fileio fd 1,
 * which is captured by ps2link / ps2client on real hardware without calling
 * malloc() or requiring libcglue fdman.
 */
__attribute__((weak))
void ps2_fortran_write(const char *buf, unsigned len)
{
    if (buf == NULL || len == 0)
        return;

    unsigned off = 0;
    while (off < len) {
        int chunk = (int)((len - off) > 4096u ? 4096u : (len - off));
        int rc = fioWrite(1, buf + off, chunk);
        if (rc <= 0)
            break;
        off += (unsigned)rc;
    }
}

static int launched_from_ps2link(void)
{
    if (!_gfortrani_get_args)
        return 0;
    int argc = 0;
    char **argv = NULL;
    _gfortrani_get_args(&argc, &argv);
    if (argc > 0 && argv != NULL && argv[0] != NULL) {
        const char *a0 = argv[0];
        if (a0[0] == 'h' && a0[1] == 'o' && a0[2] == 's' &&
            a0[3] == 't' && a0[4] == ':')
            return 1;
    }
    return 0;
}

__attribute__((noreturn))
void ps2_fortran_halt(int exit_code)
{
#ifdef PS2_FORTRAN_ENABLE_HOSTFS
    fflush(NULL);
#endif
    if (ps2_fortran_timers_deinit)
        ps2_fortran_timers_deinit();

    /* On Sony PS2 EE BIOS, Exit(code)/KExit(code) exits to OSDSYS browser and
     * terminates ps2link. When launched via ps2link (argv[0] = "host:..."),
     * park the EE thread cleanly so ps2link remains reachable for console I/O
     * and ps2client reset between runs. */
    if (!launched_from_ps2link())
        Exit(exit_code);

    for (;;)
        SleepThread();
}

/* Override weak ps2sdk __libcglue_exit() so Fortran programs that finish by
 * falling off the end of PROGRAM (returning from main() without STOP) also
 * park cleanly on ps2link rather than calling KExit() -> OSDSYS. */
void __libcglue_exit(int status)
{
    if (launched_from_ps2link())
        ps2_fortran_halt(status);
#ifdef PS2_FORTRAN_NO_HEAP
    ps2_fortran_halt(status);
#else
    exit(status);
#endif
}
