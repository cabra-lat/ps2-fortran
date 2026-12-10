program test_math_r4
  use ps2_test_io
  implicit none

  real, volatile :: x, vs
  real :: y
  complex :: z, w
  integer :: failures
  character(len=128) :: line

  failures = 0

  call check_bool("sin_cos_id", abs(sin(0.75)**2 + cos(0.75)**2 - 1.0) < 1e-5, failures)
  call check_bool("sin_pi6", abs(sin(0.52359878) - 0.5) < 1e-5, failures)
  call check_bool("cos_pi3", abs(cos(1.04719755) - 0.5) < 1e-5, failures)
  call check_bool("tan_pi4", abs(tan(0.78539816) - 1.0) < 1e-5, failures)
  call check_bool("asin_half", abs(asin(0.5) - 0.52359878) < 1e-5, failures)
  call check_bool("acos_half", abs(acos(0.5) - 1.04719755) < 1e-5, failures)
  call check_bool("atan_one", abs(atan(1.0) - 0.78539816) < 1e-5, failures)
  call check_bool("atan2_q2", abs(atan2(1.0, -1.0) - 2.35619449) < 1e-5, failures)
  call check_bool("exp_log_inv", abs(log(exp(2.25)) - 2.25) < 1e-5, failures)
  call check_bool("log10_1000", abs(log10(1000.0) - 3.0) < 1e-5, failures)
  call check_bool("sqrt_144", abs(sqrt(144.0) - 12.0) < 1e-5, failures)
  call check_bool("sinh", abs(sinh(0.7) - real(sinh(0.7d0), 4)) < 5e-6, failures)
  call check_bool("cosh", abs(cosh(-1.3) - real(cosh(-1.3d0), 4)) < 5e-6, failures)
  call check_bool("tanh", abs(tanh(2.2) - real(tanh(2.2d0), 4)) < 5e-6, failures)
  call check_bool("asinh", abs(asinh(3.5) - real(asinh(3.5d0), 4)) < 5e-6, failures)
  call check_bool("acosh", abs(acosh(2.5) - real(acosh(2.5d0), 4)) < 5e-6, failures)
  call check_bool("atanh", abs(atanh(0.6) - real(atanh(0.6d0), 4)) < 5e-6, failures)
  call check_bool("hypot", abs(hypot(3.0, 4.0) - 5.0) < 1e-5, failures)
  call check_bool("erf", abs(erf(0.8) - real(erf(0.8d0), 4)) < 1e-6, failures)
  call check_bool("erfc", abs(erfc(0.8) - real(erfc(0.8d0), 4)) < 1e-6, failures)
  call check_bool("gamma", abs(gamma(4.5) - real(gamma(4.5d0), 4)) / real(gamma(4.5d0), 4) < 1e-5, failures)
  call check_bool("log_gamma", abs(log_gamma(4.5) - real(log_gamma(4.5d0), 4)) < 1e-5, failures)
  call check_bool("abs_sign", abs(-3.5) == 3.5 .and. sign(4.0, -1.0) == -4.0, failures)
  call check_bool("mod_modulo", abs(mod(-7.0, 3.0) + 1.0) < 1e-5 .and. abs(modulo(-7.0, 3.0) - 2.0) < 1e-5, failures)
  call check_bool("min_max", min(3.0, -2.0, 5.0) == -2.0 .and. max(3.0, -2.0, 5.0) == 5.0, failures)
  call check_bool("floor_ceil_nint", floor(-1.2) == -2 .and. ceiling(-1.2) == -1 .and. nint(2.6) == 3, failures)
  call check_bool("real_int", abs(real(7) - 7.0) < 1e-6 .and. int(-3.9) == -3, failures)

  z = cmplx(3.0, -4.0)
  w = conjg(z)
  call check_bool("cmplx_aimag_conjg", abs(real(z) - 3.0) < 1e-6 .and. abs(aimag(z) + 4.0) < 1e-6 &
       .and. abs(aimag(w) - 4.0) < 1e-6 .and. abs(abs(z) - 5.0) < 1e-5, failures)

  ! R5900 hardware edge case: runtime subnormal-range flush-to-zero check (volatile blocks compile-time folding)
  x = 1.0e-30
  vs = 1.0e-12
  y = x * vs
  call check_bool("r5900_ftz_subnormal", y == 0.0, failures)

  write(line, '(A,I0)') "SUMMARY failures=", failures
  call out_line(trim(line))
  call out_line("__PS2_DONE__ 0")
  if (failures /= 0) stop 1
  stop 0
end program test_math_r4
