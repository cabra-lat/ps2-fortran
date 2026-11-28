#include <stdint.h>
#include <stddef.h>

typedef int32_t (*fortran_cb_t)(int32_t x);

void c_mutate_array(float *arr, int32_t n, float scale)
{
    for (int32_t i = 0; i < n; i++)
        arr[i] = arr[i] * scale + 1.0f;
}

int32_t c_invoke_fortran_cb(fortran_cb_t cb, int32_t v)
{
    return cb(v) + 10;
}

extern int32_t fortran_exported_add(int32_t a, int32_t b);

int32_t c_call_fortran_proc(int32_t a, int32_t b)
{
    return fortran_exported_add(a, b) * 3;
}
