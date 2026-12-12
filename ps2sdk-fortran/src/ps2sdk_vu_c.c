/* Volatile register accessors for the VU runtime.  */
#include <stdint.h>

#define VIF1_STAT (*(volatile uint32_t *) 0x10003C00)

/* VIF1_STAT: bit 7 is set when the VU is halted (measured on hardware).  */
int32_t
ps2_vu1_stat (void)
{
  return (int32_t) VIF1_STAT;
}
