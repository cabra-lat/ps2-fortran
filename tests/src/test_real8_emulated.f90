program test_real8_emulated
  use ps2_test_io
  implicit none

  real(8) :: a, b, c, d, m1(2,2), m2(2,2), m3(2,2)
  integer :: failures
  character(len=128) :: line

  failures = 0

  ! Compare REAL(8) software-emulated ops against x86_64 IEEE-754 reference values.
  ! Tolerance reflects R5900 non-IEEE single-precision FPU interactions where
  ! software libgcc/libm double-precision arithmetic retains ~53-bit mantissa
  ! (soft-fp), while conversions or libm edge cases may differ by a few ULPs.
  a = 1.25d0
  b = 3.5d0
  c = a * b + 0.125d0
  call check_bool("r8_fma_arith", abs(c - 4.5d0) < 1.0d-14, failures)

  d = 2.0d0
  call check_bool("r8_sqrt2", abs(sqrt(d) - 1.4142135623730951d0) < 1.0d-14, failures)
  call check_bool("r8_sin1", abs(sin(1.0d0) - 0.8414709848078965d0) < 1.0d-13, failures)
  call check_bool("r8_cos1", abs(cos(1.0d0) - 0.5403023058681398d0) < 1.0d-13, failures)
  call check_bool("r8_exp1", abs(exp(1.0d0) - 2.7182818284590451d0) < 1.0d-13, failures)
  call check_bool("r8_log2", abs(log(2.0d0) - 0.6931471805599453d0) < 1.0d-13, failures)
  call check_bool("r8_div", abs((1.0d0 / 7.0d0) - 0.14285714285714285d0) < 1.0d-14, failures)

  m1 = reshape([1.0d0, 2.0d0, 3.0d0, 4.0d0], [2, 2])
  m2 = reshape([5.0d0, 6.0d0, 7.0d0, 8.0d0], [2, 2])
  m3 = matmul(m1, m2)
  call check_bool("r8_matmul", abs(m3(1,1) - 23.0d0) < 1.0d-14 .and. abs(m3(2,2) - 46.0d0) < 1.0d-14, failures)

  write(line, '(A,I0)') "SUMMARY failures=", failures
  call out_line(trim(line))
  call out_line("__PS2_DONE__ 0")
  if (failures /= 0) stop 1
  stop 0
end program test_real8_emulated
