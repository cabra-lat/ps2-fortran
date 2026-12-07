module vu0_backend_data
  implicit none
  real :: a(64), b(64), c(64)
end module vu0_backend_data

subroutine vec_add(a, b, c, n)
  implicit none
  integer, intent(in) :: n
  real, intent(in) :: a(n), b(n)
  real, intent(out) :: c(n)
  integer :: i
  do i = 1, n
    c(i) = a(i) + b(i)
  end do
end subroutine vec_add

subroutine vec_mul(a, b, c, n)
  implicit none
  integer, intent(in) :: n
  real, intent(in) :: a(n), b(n)
  real, intent(out) :: c(n)
  integer :: i
  do i = 1, n
    c(i) = a(i) * b(i)
  end do
end subroutine vec_mul

subroutine vec_sub(a, b, c, n)
  implicit none
  integer, intent(in) :: n
  real, intent(in) :: a(n), b(n)
  real, intent(out) :: c(n)
  integer :: i
  do i = 1, n
    c(i) = a(i) - b(i)
  end do
end subroutine vec_sub

program test_vu0_backend
  use ps2_test_io
  use vu0_backend_data
  implicit none

  integer :: failures, i, n
  character(len=64) :: line

  failures = 0
  n = 64

  do i = 1, n
    a(i) = real(i)
    b(i) = real(2 * i)
  end do

  call vec_add(a, b, c, n)
  call check_bool("vadd", all(abs(c(1:n) - (a(1:n) + b(1:n))) < 1e-4), failures)

  call vec_mul(a, b, c, n)
  call check_bool("vmul", all(abs(c(1:n) - (a(1:n) * b(1:n))) < 1e-4), failures)

  call vec_sub(a, b, c, n)
  call check_bool("vsub", all(abs(c(1:n) - (a(1:n) - b(1:n))) < 1e-4), failures)

  ! Unaligned base addresses must fall back to scalar code but stay correct.
  call vec_add(a(2), b(3), c(4), n - 8)
  call check_bool("vadd_offset", &
       all(abs(c(4:n - 5) - (a(2:n - 7) + b(3:n - 6))) < 1e-4), failures)

  write(line, '(A,I0)') "SUMMARY failures=", failures
  call out_line(trim(line))
  call out_line("__PS2_DONE__ 0")
  if (failures /= 0) stop 1
  stop 0
end program test_vu0_backend
