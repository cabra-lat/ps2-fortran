! Runs the VU1 microkernel library from pure Fortran: the kernel copies
! qwords inside VU1 memory; the EE checks the result it gets back.
program test_vu1_kernel
  use, intrinsic :: iso_c_binding
  use ps2sdk, only: vu1_copy_qwords, vu1_add_qwords, vu1_dot, vu1_mul_qwords, vu1_scale_qwords
  use ps2_test_io
  implicit none

  integer, parameter :: NQ = 4
  real(c_float), target, save :: src(4 * 8), dst(4 * 8), a(4 * 8), b(4 * 8)
  integer :: i, status, failures
  real(c_float) :: dotv
  character(len=64) :: line_fmt

  failures = 0

  do i = 1, 4 * NQ
    src(i) = real(i, c_float) * 1.5_c_float
  end do
  dst = -777.0_c_float

  call vu1_copy_qwords (dst, src, NQ, status)
  call check_bool("vu1_copy_status", status == 0, failures)
  call check_bool("vu1_copy_data", all(dst(1:4 * NQ) == src(1:4 * NQ)), failures)
  call check_bool("vu1_copy_guard", all(dst(4 * NQ + 1:) == -777.0_c_float), failures)

  do i = 1, 4 * NQ
    a(i) = real(i, c_float)
    b(i) = real(2 * i, c_float)
  end do
  call vu1_add_qwords (dst, a, b, NQ, status)
  call check_bool("vu1_add_status", status == 0, failures)
  call check_bool("vu1_add_data", &
       all(abs(dst(1:4 * NQ) - (a(1:4 * NQ) + b(1:4 * NQ))) < 1e-5_c_float), failures)

  call vu1_mul_qwords (dst, a, b, NQ, status)
  call check_bool("vu1_mul_status", status == 0, failures)
  call check_bool("vu1_mul_data", &
       all(abs(dst(1:4 * NQ) - (a(1:4 * NQ) * b(1:4 * NQ))) < 1e-3_c_float), failures)

  call vu1_scale_qwords (dst, a, 2.5_c_float, NQ, status)
  call check_bool("vu1_scale_status", status == 0, failures)
  call check_bool("vu1_scale_data", &
       all(abs(dst(1:4 * NQ) - 2.5_c_float * a(1:4 * NQ)) < 1e-3_c_float), failures)
  dotv = vu1_dot (a, b, NQ)
  call check_bool("vu1_dot_value", &
       abs(dotv - sum(a(1:4 * NQ) * b(1:4 * NQ))) < 1e-3_c_float, failures)

  write(line_fmt, '(A,I0)') "SUMMARY failures=", failures
  call out_line(trim(line_fmt))
  call out_line("__PS2_DONE__ 0")
  if (failures /= 0) stop 1
  stop 0
end program test_vu1_kernel
