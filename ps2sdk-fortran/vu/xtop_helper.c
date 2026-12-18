/* XTOP helper for Fortran VU kernels: returns the VIF TOP register. */
int ps2_xtop (void)
{
  return __builtin_vu_xtop ();
}
