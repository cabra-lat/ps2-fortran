typedef float v4sf __attribute__((vector_size(16)));
struct pair { int x, y; };

v4sf scale4 (v4sf v, float s) { return v * s; }
int seven (int a, int b, int c, int d, int e, int f, int g)
{
  return a + b + c + d + e + f + g;
}
int pair_sum (struct pair p) { return p.x + p.y; }
int depth3 (int x) { return x + 3; }
int depth2 (int x) { return depth3 (x) + 2; }
int depth1 (int x) { return depth2 (x) + 1; }

int main (void)
{
  v4sf v = *(v4sf *) 4;
  float s = *(float *) 8;
  v4sf r = scale4 (v, s);
  struct pair p = {40, 2};
  /* Write the polled word last.  */
  *(volatile v4sf *) 24 = r;
  *(volatile int *) 22 = depth1 (10);
  *(volatile int *) 21 = pair_sum (p);
  *(volatile int *) 20 = seven (1, 2, 3, 4, 5, 6, 7);
  return 0;
}
