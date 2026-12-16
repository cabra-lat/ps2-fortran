/* Double-buffer handshake: poll TOPS until the VIF unpack has landed the
   payload [counter address (2), value].  Globals live at qwords 0..7
   (below the double-buffer windows 8..503 and 504..999); the VU stack
   owns the top of data memory.  Echo the value at TOPS+2, publish TOPS at
   counter+1, bump the counter. */
void dblwait (void)
{
  int top = __builtin_vu_xtop ();
  int slot = 0;
  int guard = 0;
  do
    {
      slot = *(int *) top;
      guard = guard + 1;
    }
  while (slot != 2 && guard < 30000);
  int val = *(int *) (top + 1);
  *(int *) (top + 2) = val;
  if (slot == 2)
    {
      *(int *) (slot + 1) = top;
      *(int *) slot = *(int *) slot + 1;
    }
}
