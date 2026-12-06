#ifndef PS2_DLFCN_STUB_H
#define PS2_DLFCN_STUB_H

/*
 * Opt-in POSIX <dlfcn.h> compatibility shim for Sony PlayStation 2 EE.
 *
 * Bare-metal PS2 EE / Newlib does not support POSIX dynamic shared object
 * loading. Linking against libdl.a (via -L.../lib/dlfcn-stub -ldl) lets
 * cross-platform C/Fortran wrappers (such as fortran-lang/stdlib's
 * stdlib_load_library) compile and link cleanly while reporting failure at
 * runtime via dlerror().
 */

#ifdef __cplusplus
extern "C" {
#endif

#define RTLD_LOCAL  0
#define RTLD_LAZY   1
#define RTLD_NOW    2
#define RTLD_GLOBAL 4

void *dlopen(const char *filename, int flags);
void *dlsym(void *handle, const char *symbol);
int dlclose(void *handle);
char *dlerror(void);

#ifdef __cplusplus
}
#endif

#endif /* PS2_DLFCN_STUB_H */
