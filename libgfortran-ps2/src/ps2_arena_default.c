#include "ps2_fortran.h"

#ifndef PS2_FORTRAN_NO_HEAP
/* Fixed-size static heap arena placed in .bss.
 * Users may replace this archive member by defining strong ps2_fortran_arena[]
 * and ps2_fortran_arena_bytes, or cap it at link time via:
 *   -Wl,--defsym,_ps2_fortran_arena_size=<bytes>
 */
__attribute__((aligned(16)))
unsigned char ps2_fortran_arena[PS2_FORTRAN_DEFAULT_ARENA_SIZE];

const size_t ps2_fortran_arena_bytes = sizeof(ps2_fortran_arena);
#endif
