typedef float v4sf __attribute__((vector_size(16)));

v4sf add4 (v4sf, v4sf);
int sum3 (int, int, int);

void kern (void)
{
  int n = *(int *) 0;
  int a = *(int *) 1;
  int b = *(int *) 2;
  int c = *(int *) 3;
  int i;
  for (i = 0; i < n; i++)
    *(v4sf *) (c + i) = add4 (*(v4sf *) (a + i), *(v4sf *) (b + i));
  /* Copy the results out of the input area, then publish the sum:
     the EE polls the sum to know the program has finished.  */
  for (i = 0; i < n; i++)
    *(v4sf *) (21 + i) = *(v4sf *) (c + i);
  *(int *) 20 = sum3 (a, b, n);
}

v4sf add4 (v4sf x, v4sf y) { return x + y; }
int sum3 (int x, int y, int z) { return x + y + z; }
