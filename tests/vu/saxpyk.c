/* VU1 BLAS saxpy kernel: y = y + alpha * x over n qwords of V4SF data.
   Parameters (qword-addressed VU data memory): qword 0 = n,
   qword 1 = alpha (x lane), qword 2 = x, qword 3 = y; data follows.  */
typedef float v4sf __attribute__((vector_size(16)));

void saxpyk (void)
{
  int n = *(int *) 0;
  float al = *(float *) 1;
  int x = *(int *) 2;
  int y = *(int *) 3;
  v4sf va = { al, al, al, al };
  int i;
  for (i = 0; i < n; i++)
    *(v4sf *) (y + i) = *(v4sf *) (y + i) + va * *(v4sf *) (x + i);
}
