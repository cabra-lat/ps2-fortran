/* Two-loop axpy whose negative-index path computes (n-1)*k, an integer
   multiply (a libcall): the shape that used to ICE LRA and now compiles
   with the legacy reload pass (PATCHES/0039).  Params at VU qwords:
   0 = n, 1 = x, 2 = y, 3 = k.  With k > 0: y(iy) += x(ix), ix/iy step by 1. */
void mulaxpyk (void)
{
  int n = *(int *) 0;
  int x = *(int *) 1;
  int y = *(int *) 2;
  int k = *(int *) 3;
  int ix, iy, i;
  if (k > 0)
    {
      ix = 0;
      iy = 0;
      for (i = 0; i < n; i++)
	{
	  *(float *) (y + iy) = *(float *) (y + iy) + *(float *) (x + ix);
	  ix = ix + 1;
	  iy = iy + 1;
	}
    }
  else
    {
      ix = -(n - 1) * k;
      iy = -(n - 1) * k;
      for (i = 0; i < n; i++)
	{
	  *(float *) (y + iy) = *(float *) (y + iy) + *(float *) (x + ix);
	  ix = ix + 1;
	  iy = iy + 1;
	}
    }
}

/* In-section stand-in for the libcall target: k > 0 never calls it, but
   its presence keeps the register-pressure shape that used to ICE LRA
   (and lets the microcode assemble, since branch targets must be in the
   same section). */
int __mulsi3 (int a, int b) __attribute__((noinline));
int __mulsi3 (int a, int b)
{
  return a + b;
}
