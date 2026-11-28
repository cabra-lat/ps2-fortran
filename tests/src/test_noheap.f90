program test_noheap
  use ps2_test_io
  implicit none

  integer :: a(16), i, acc, failures
  real :: x(4), y(4), dot

  failures = 0
  acc = 0
  do i = 1, 16
    a(i) = i * 3
    acc = acc + a(i)
  end do
  call check_bool("noheap_static_int_sum", acc == 408, failures)

  x = [1.0, 2.0, 3.0, 4.0]
  y = [2.0, 3.0, 4.0, 5.0]
  dot = dot_product(x, y)
  call check_bool("noheap_dot_product", abs(dot - 40.0) < 1e-5, failures)

  call out_line("__PS2_DONE__ 0")
  if (failures /= 0) stop 1
  stop 0
end program test_noheap
