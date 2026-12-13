/* VU1 BLAS dot kernel: c = sum(a*b) over n qwords of V4SF data (one
   vector accumulator, the 4 lanes summed by the caller).
   Parameters (qword-addressed VU data memory): qword 0 = n,
   qword 1 = a, qword 2 = b, qword 3 = c; data follows.
   The first product seeds the accumulator: a {0,...} constant would live
   in .rodata, which microcode cannot address (only same-section
   expressions are assemblable).  */
typedef float v4sf __attribute__((vector_size(16)));

void sdotk (void)
{
  int n = *(int *) 0;
  int a = *(int *) 1;
  int b = *(int *) 2;
  int c = *(int *) 3;
  v4sf acc = *(v4sf *) a * *(v4sf *) b;
  int i;
  for (i = 1; i < n; i++)
    acc = acc + *(v4sf *) (a + i) * *(v4sf *) (b + i);
  *(v4sf *) c = acc;
}
