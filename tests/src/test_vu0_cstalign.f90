! Regression test: a -mvu0 vectorized loop with a splat constant.  The
! constant must live in a 16-byte aligned constant-pool entry (LQC2 raises
! an EE address error otherwise - see PATCHES/0029 and
! docs/vu-lra-cycles.md).  Before the alignment fix this crashed the EE.
module cstalign_data
  implicit none
  real :: x(64), y(64)
end module cstalign_data

subroutine axpy_half(x, y, n)
  implicit none
  integer, intent(in) :: n
  real, intent(in) :: x(n)
  real, intent(inout) :: y(n)
  integer :: i
  do i = 1, n
    y(i) = 0.5 * x(i) + y(i)
  end do
end subroutine axpy_half

program test_vu0_cstalign
  use ps2_test_io
  use cstalign_data
  implicit none
  integer :: i, failures
  real :: expect
  character(len=64) :: line_fmt

  failures = 0
  do i = 1, 64
    x(i) = real(i)
    y(i) = 2.0 * real(i)
  end do
  call axpy_half(x, y, 64)
  do i = 1, 64
    expect = 0.5 * real(i) + 2.0 * real(i)
    call check_bool("vu0_cstalign", abs(y(i) - expect) < 1e-4, failures)
  end do
  write(line_fmt, '(A,I0)') "SUMMARY failures=", failures
  call out_line(trim(line_fmt))
  call out_line("__PS2_DONE__ 0")
  stop 0
end program test_vu0_cstalign
