/* int<->float conversions: q4..7 floats -> q12..15 ((i+1)*f) and
   q16..19 ((int) f + i); marker at q8 written last.  n comes from memory
   so the conversions are not folded.  Addresses follow the ABI: a
   qword-aligned static base plus a plain + i (the dynamic part is a
   qword count, the static part is a byte offset divided by 16).  */
void kern (void)
{
  int n = *(int *) 0;
  int i;
  for (i = 0; i < n; i++)
    {
      float f = *(float *) (64 + i);
      *(float *) (192 + i) = (float) (i + 1) * f;
      *(int *) (256 + i) = (int) f + i;
    }
  *(int *) 128 = 1445;
}
