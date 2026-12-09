typedef float v4sf __attribute__((vector_size(16)));
void addk (void)
{
  int n = *(int *) 0;
  int a = *(int *) 1;
  int b = *(int *) 2;
  int c = *(int *) 3;
  int i;
  for (i = 0; i < n; i++)
    *(v4sf *) (c + i) = *(v4sf *) (a + i) + *(v4sf *) (b + i);
}
