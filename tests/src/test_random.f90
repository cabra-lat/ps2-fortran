program test_random
  use ps2_test_io
  implicit none

  integer :: n, i, failures
  integer, allocatable :: seed1(:), seed2(:)
  real :: a(8), b(8)
  character(len=128) :: line

  failures = 0

  call random_seed(size=n)
  allocate(seed1(n), seed2(n))
  seed1 = [(101 * i + 17, i = 1, n)]

  call random_seed(put=seed1)
  call random_number(a)
  call random_seed(get=seed2)

  call random_seed(put=seed1)
  call random_number(b)

  call check_bool("random_bounds", all(a >= 0.0 .and. a < 1.0), failures)
  call check_bool("random_reproducible", all(a == b), failures)
  call check_bool("random_seed_advanced", any(seed2 /= seed1), failures)

  deallocate(seed1, seed2)

  write(line, '(A,I0)') "SUMMARY failures=", failures
  call out_line(trim(line))
  call out_line("__PS2_DONE__ 0")
  if (failures /= 0) stop 1
  stop 0
end program test_random
