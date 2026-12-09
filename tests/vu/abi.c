int f6 (int a, int b, int c, int d, int e, int f) { return a + b + c + d + e + f; }
int sumr (int n) { return n <= 0 ? 0 : n + sumr (n - 1); }
int apply (int (*fp) (int), int v) { return fp (v); }
int inc (int x) { return x + 1; }

int main (void)
{
  /* Write the polled word last: the EE waits on qword 20.  */
  *(volatile int *) 22 = apply (inc, 41);
  *(volatile int *) 21 = sumr (5);
  *(volatile int *) 20 = f6 (1, 2, 3, 4, 5, 6);
  return 0;
}
