/* Qword-correct kernel for the register-addressing convention (dynamic
   address parts are qword counts): payload [slot, value] at qwords 0 and
   1; echo the value at TOPS+2, publish TOPS at slot+1, bump slot. */
void dblok4 (void)
{
  int top = __builtin_vu_xtop ();
  int slot = *(int *) top;
  int v = *(int *) (top + 1);
  *(int *) (top + 2) = v;
  *(int *) (slot + 1) = top;
  *(int *) slot = *(int *) slot + 1;
}
