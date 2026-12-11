! Hand-written VSM probe for ITOF0/FTOI0 (no GPR involvement):
! q1 = itof0(int at q0), q4 = ftoi0(float at q2), marker at q3.
program test_vu1_conv
  use, intrinsic :: iso_c_binding
  use ps2sdk_vu1_kernels, only: vu1_exec
  use ps2_test_io
  implicit none

  integer(c_int64_t), parameter :: ucode(50) = [ &
    int(z'000002ff10030001', c_int64_t), &
    int(z'000002ff10040002', c_int64_t), &
    int(z'000002ff10050003', c_int64_t), &
    int(z'000002ff10060004', c_int64_t), &
    int(z'000002ff100705a5', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff01e11000', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'01e2093c8000033c', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff03e31000', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff01e32000', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'01e4197c8000033c', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff03e62000', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff0b072800', c_int64_t), &
    int(z'400002ff8000033c', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t) &
  ]

  integer :: status, failures
  integer(c_int32_t) :: params(4)
  integer(c_int32_t) :: in0(4 * 2)
  integer(c_int32_t) :: dst(4)
  integer(c_int32_t), pointer :: vu1i(:)
  character(len=256) :: line_fmt

  failures = 0
  params = [7, 0, 0, 0]
  in0 = 0
  in0(5) = transfer(2.75_c_float, 0_c_int32_t)
  dst = 0
  call c_f_pointer (transfer (int(z'1100C000', c_intptr_t), c_null_ptr), vu1i, [4096])
  call vu1_exec (ucode, params, 3, 3, in0, nq=1, dst=dst, status=status, out_qw=1)
  write(line_fmt, '(A,I0)') "STATUS=", status
  call out_line(trim(line_fmt))
  write(line_fmt, '(A,Z8.8,A,Z8.8)') "ITOF q1=", vu1i(4 * 1 + 1), " want=", transfer(7.0_c_float, 0_c_int32_t)
  call out_line(trim(line_fmt))
  write(line_fmt, '(A,Z8.8,A,Z8.8)') "FTOI q4=", vu1i(4 * 4 + 1), " want=", 2
  call out_line(trim(line_fmt))
  write(line_fmt, '(A,Z8.8)') "MARK q3=", vu1i(4 * 3 + 1)
  call out_line(trim(line_fmt))
  call check_bool("itof", vu1i(4 * 1 + 1) == transfer(7.0_c_float, 0_c_int32_t), failures)
  call check_bool("ftoi", vu1i(4 * 4 + 1) == 2, failures)
  write(line_fmt, '(A,I0)') "SUMMARY failures=", failures
  call out_line(trim(line_fmt))
  call out_line("__PS2_DONE__ 0")
  stop 0
end program test_vu1_conv
