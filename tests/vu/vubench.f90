! VU1 compute benchmark kernel in Fortran: n iterations of elementwise
! 2 mul + 2 add over 4-element arrays (V4SF once vectorized).
! Params at VU qwords: 0 = n, 1 = multiplier (float).  Results written to
! qwords 4 and 5 at the end (the EE polls qword 4 for completion).
subroutine vubench ()
  use, intrinsic :: iso_c_binding
  implicit none
  integer(c_int32_t), pointer :: m(:)
  integer :: n, i
  real(4) :: a(4), x(4), y(4), fa

  call c_f_pointer (transfer (0_c_intptr_t, c_null_ptr), m, [1024])
  n = m(1)
  fa = transfer (m(2), 0.0)
  a = fa
  x = a + a
  y = x * a
  do i = 1, n
    x = x * a + y
    y = y * a + x
  end do
  m(17) = transfer (x(1), 0_c_int32_t)
  m(18) = transfer (x(2), 0_c_int32_t)
  m(19) = transfer (x(3), 0_c_int32_t)
  m(20) = transfer (x(4), 0_c_int32_t)
  m(21) = transfer (y(1), 0_c_int32_t)
  m(22) = transfer (y(2), 0_c_int32_t)
  m(23) = transfer (y(3), 0_c_int32_t)
  m(24) = transfer (y(4), 0_c_int32_t)
end subroutine
