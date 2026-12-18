/* Streaming sgemv column kernel: y += alpha * A(:,j) * x.
   Globals (unpacked, not streamed): qword 0 = m, 1 = x addr, 2 = y addr,
   3 = alpha (float), 4 = counter addr.  The A column arrives at TOPS. */
void streamgemv (void)
{
  int m = *(int *) 0;
  int xa = *(int *) 1;
  int ya = *(int *) 2;
  float al = *(float *) 3;
  int cnt = *(int *) 4;
  int top = __builtin_vu_xtop ();
  int i;
  for (i = 0; i < m; i++)
    *(float *) (ya + i) = *(float *) (ya + i)
			  + al * *(float *) (xa + i) * *(float *) (top + i);
  *(int *) cnt = *(int *) cnt + 1;
}
