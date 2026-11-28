program test_reject_real16
  implicit none
  real(kind=16) :: x
  x = 1.0_16
  if (x > 0.0_16) stop 0
end program test_reject_real16
