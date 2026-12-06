#include "dlfcn-stub/dlfcn.h"

#include <errno.h>
#include <stddef.h>

static const char s_dl_unsupported[] =
    "dynamic loading is not supported on PS2 EE";
static const char *s_dl_last_err = NULL;

void *
dlopen(const char *filename, int flags)
{
    (void)filename;
    (void)flags;
    errno = ENOSYS;
    s_dl_last_err = s_dl_unsupported;
    return NULL;
}

void *
dlsym(void *handle, const char *symbol)
{
    (void)handle;
    (void)symbol;
    errno = ENOSYS;
    s_dl_last_err = s_dl_unsupported;
    return NULL;
}

int
dlclose(void *handle)
{
    (void)handle;
    errno = ENOSYS;
    s_dl_last_err = s_dl_unsupported;
    return -1;
}

char *
dlerror(void)
{
    const char *msg = s_dl_last_err;
    s_dl_last_err = NULL;
    return (char *)msg;
}
