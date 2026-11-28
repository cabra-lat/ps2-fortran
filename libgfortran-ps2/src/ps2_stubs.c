#include "ps2_fortran.h"

#include <errno.h>
#include <kernel.h>
#include <reent.h>
#include <signal.h>
#include <stdarg.h>
#include <stddef.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <unistd.h>

/* GCC's MIPS backend emits _flush_cache(addr, nbytes, flags) calls when
 * initializing stack trampolines (for example, Fortran internal procedures
 * passed as actual arguments or procedure pointers). Flush EE D-cache
 * writeback and invalidate EE I-cache via PS2SDK FlushCache().
 */
void _flush_cache(const void *addr, size_t nbytes, int flags);

void
_flush_cache(const void *addr, size_t nbytes, int flags)
{
    (void)addr;
    (void)nbytes;
    if (flags & 3) {
        FlushCache(WRITEBACK_DCACHE);
    }
    if (flags & 1) {
        FlushCache(INVALIDATE_ICACHE);
    }
}

/* Always override pthreadglue init/deinit as no-ops when building without
 * pthread-embedded (--disable-threads) so libcglue never pulls libpthread.a.
 */
void __libpthreadglue_init(void) {}
void __libpthreadglue_deinit(void) {}

#ifdef PS2_FORTRAN_NO_HEAP
/* When -fps2-no-heap is active, bypass libcglue's malloc-using stdio/fdman/cwd
 * initialization (crt0 explicitly supports replacing these weak hooks).
 */
void _libcglue_args_parse(int argc, char **argv)
{
    (void)argc;
    (void)argv;
    /* Ensure ps2_output.o (__libcglue_exit) is linked even without STOP/I/O. */
    ps2_fortran_write(NULL, 0);
}
void _libcglue_init(void) {}
void _libcglue_deinit(void) {}
#endif

#ifndef PS2_FORTRAN_ENABLE_HOSTFS
/* Avoid pulling ps2sdk cdvd/rtc/fio initialization constructors into minimal
 * bare-metal Fortran builds unless PS2_FORTRAN_ENABLE_HOSTFS is enabled.
 */
void _libcglue_rtc_update(void) {}
void __fioOpsInitializeImpl(void) {}
void *_ps2sdk_get_default_fdman_path_ops(void) { return NULL; }

char *getenv(const char *name)
{
    (void)name;
    return NULL;
}

_sig_func_ptr signal(int sig, _sig_func_ptr func)
{
    (void)sig;
    (void)func;
    errno = ENOSYS;
    return SIG_ERR;
}

int raise(int sig)
{
    (void)sig;
    errno = ENOSYS;
    return -1;
}

void abort(void)
{
    ps2_fortran_write("Aborted\n", 8);
    ps2_fortran_halt(134);
}

int _isatty(int fd)
{
    if (fd == STDIN_FILENO || fd == STDOUT_FILENO || fd == STDERR_FILENO)
        return 1;
    errno = EBADF;
    return 0;
}

int isatty(int fd)
{
    return _isatty(fd);
}

off_t _lseek(int fd, off_t offset, int whence)
{
    (void)fd;
    (void)offset;
    (void)whence;
    errno = (fd == STDIN_FILENO || fd == STDOUT_FILENO || fd == STDERR_FILENO) ? ESPIPE : EBADF;
    return (off_t)-1;
}

int _fstat(int fd, struct stat *st)
{
    if (st == NULL) {
        errno = EFAULT;
        return -1;
    }
    if (fd == STDIN_FILENO || fd == STDOUT_FILENO || fd == STDERR_FILENO) {
        st->st_mode = S_IFCHR;
        return 0;
    }
    errno = EBADF;
    return -1;
}

int _stat(const char *path, struct stat *st)
{
    (void)path;
    (void)st;
    errno = ENOSYS;
    return -1;
}

int _close(int fd)
{
    (void)fd;
    errno = EBADF;
    return -1;
}

int _read(int fd, void *buf, size_t nbytes)
{
    (void)buf;
    (void)nbytes;
    errno = (fd == STDIN_FILENO) ? ENOSYS : EBADF;
    return -1;
}

int _write(int fd, const void *buf, size_t nbytes)
{
    if (fd == STDOUT_FILENO || fd == STDERR_FILENO) {
        ps2_fortran_write((const char *)buf, (unsigned)nbytes);
        return (int)nbytes;
    }
    errno = EBADF;
    return -1;
}

int _open(const char *path, int flags, ...)
{
    (void)path;
    (void)flags;
    errno = ENOSYS;
    return -1;
}

int _unlink(const char *path)
{
    (void)path;
    errno = ENOSYS;
    return -1;
}

int _rename(const char *oldpath, const char *newpath)
{
    (void)oldpath;
    (void)newpath;
    errno = ENOSYS;
    return -1;
}
#endif /* !PS2_FORTRAN_ENABLE_HOSTFS */
