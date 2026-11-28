program test_reject_ieee
  use, intrinsic :: ieee_arithmetic
  implicit none
  real :: x
  x = ieee_value(1.0, ieee_quiet_nan)
  print *, x
end program test_reject_ieee
