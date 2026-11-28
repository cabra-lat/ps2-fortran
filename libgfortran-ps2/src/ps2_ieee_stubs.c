/*
 * Minimal bare-metal FPU hooks required by GNU libgfortran's IEEE_EXCEPTIONS
 * and IEEE_ARITHMETIC modules when opting into the hybrid PS2 IEEE layer.
 *
 * libgfortran's fpu-generic.h provides set_fpu, get_fpu_except_flags,
 * set_fpu_trap_exceptions, {get,set,support}_fpu_rounding_mode, and
 * {get,set,support}_fpu_underflow_mode inside libgfortran.a(fpu.o).
 * These six helpers supply the remaining state/trap/flag queries.
 */

#include <string.h>

#define PS2_FPE_STATE_BUFFER_SIZE 32

int _gfortrani_get_fpu_trap_exceptions(void);
void _gfortrani_get_fpu_state(void *state);
void _gfortrani_set_fpu_state(void *state);
void _gfortrani_set_fpu_except_flags(int set, int clear);
int _gfortrani_support_fpu_trap(int flag);
int _gfortrani_support_fpu_flag(int flag);

int
_gfortrani_get_fpu_trap_exceptions(void)
{
    return 0;
}

void
_gfortrani_get_fpu_state(void *state)
{
    if (state != NULL)
        memset(state, 0, PS2_FPE_STATE_BUFFER_SIZE);
}

void
_gfortrani_set_fpu_state(void *state)
{
    (void)state;
}

void
_gfortrani_set_fpu_except_flags(int set, int clear)
{
    (void)set;
    (void)clear;
}

int
_gfortrani_support_fpu_trap(int flag)
{
    (void)flag;
    return 0;
}

int
_gfortrani_support_fpu_flag(int flag)
{
    (void)flag;
    return 0;
}
