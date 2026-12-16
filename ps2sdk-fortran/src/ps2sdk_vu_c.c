/* Volatile register accessors and VU1 control for the VU runtime.  */
#include <stdint.h>
#include <kernel.h>
#include <dma.h>

#define VIF1_STAT (*(volatile uint32_t *) 0x10003C00)
#define VIF1_FBRST (*(volatile uint32_t *) 0x10003C10)

/* VIF1_STAT bits (PCSX2 Vif.h): 2 = VEW (E-bit wait, i.e. the VIF is
   waiting for the VU), 7 = DBF (double-buffer flag), 8 = VSS (stopped by
   STOP), 9 = VFS (stopped by ForceBreak).  */
int32_t
ps2_vu1_stat (void)
{
  return (int32_t) VIF1_STAT;
}

/* Force-break a running VU1 microprogram (VIF1_FBRST.FBK) and wait for the
   halt, so a stuck kernel can never leave the VU running past a program's
   exit.  Returns 0 when the VU halted, -1 on timeout.  */
int32_t
ps2_vu1_force_break (void)
{
  int i;

  VIF1_FBRST = 2;			/* FBK: force break */
  for (i = 0; i < 1000000 && (VIF1_STAT & 0x200) == 0; i++)
    ;
  VIF1_FBRST = 0;
  /* VFS (bit 9) is set once the force break took effect.  */
  return (VIF1_STAT & 0x200) ? 0 : -1;
}

/* Reset the VIF1/VU1 interface.  VU1 state (notably TOPS) survives program
   runs and ps2link resets, so double-buffer setup clears it first.  */
int32_t
ps2_vu1_reset (void)
{
  int i;

  VIF1_FBRST = 1;			/* RST */
  for (i = 0; i < 1000; i++)
    ;
  VIF1_FBRST = 0;
  return (int32_t) VIF1_STAT;
}

/* VIF1 DMA-completion interrupt: the EE runs its own work while the VU
   executes and polls the flag instead of busy-waiting on the DMA channel.  */
static volatile int32_t vu1_irq_done;

static int32_t
vu1_dma_handler (int32_t channel)
{
  (void) channel;
  vu1_irq_done = 1;
  return 1;
}

int32_t
ps2_vu1_irq_init (void)
{
  vu1_irq_done = 0;
  return dma_channel_initialize (DMA_CHANNEL_VIF1,
				 (void *) vu1_dma_handler, 0) == 0 ? 0 : -1;
}

void
ps2_vu1_irq_clear (void)
{
  vu1_irq_done = 0;
}

int32_t
ps2_vu1_irq_pending (void)
{
  return vu1_irq_done;
}
