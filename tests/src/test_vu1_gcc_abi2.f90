! VU1 call ABI coverage: V4SF return, struct by value, seven integer
! arguments (three on the stack) and nested calls.
program test_vu1_gcc_abi2
  use, intrinsic :: iso_c_binding
  use ps2sdk_vu1_kernels, only: vu1_exec
  use ps2_test_io
  implicit none

  integer(c_int64_t), parameter :: ucode(150) = [ &
    int(z'000002ff40000057', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'400002ff8000033c', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff1201080b', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'01e210908000033c', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'01e1106a1001080b', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff48007800', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff1201080b', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff800310b0', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff800410b0', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff800510b0', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff0903080b', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff800310b0', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff0903080c', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff800310b0', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff0903080d', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff800310b0', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff1001080b', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff48007800', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff1201080b', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff0903080b', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff0882080b', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff800218b0', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff1001080b', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff48007800', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff1201080b', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff10021003', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff1001080b', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff48007800', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff1201080d', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff0b0f080a', c_int64_t), &
    int(z'000002ff420f07f3', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff10021002', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff090f080a', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff1001080d', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff48007800', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff1201080d', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff0b0f080a', c_int64_t), &
    int(z'000002ff420f07ee', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff10021001', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff090f080a', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff1001080d', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff48007800', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff10010400', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff12010810', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff10020008', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff01e21000', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff10020004', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff01e11000', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff420f079f', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff10020018', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff03e20800', c_int64_t), &
    int(z'000002ff1002000a', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff420f07de', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff10030016', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff0b021800', c_int64_t), &
    int(z'000002ff10020028', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff0b020800', c_int64_t), &
    int(z'000002ff10020002', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff0a820800', c_int64_t), &
    int(z'000002ff420f07af', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff10030015', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff0b021800', c_int64_t), &
    int(z'000002ff10020007', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff0b020802', c_int64_t), &
    int(z'000002ff10020006', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff0b020801', c_int64_t), &
    int(z'000002ff10020005', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff0b020800', c_int64_t), &
    int(z'000002ff10050004', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff10040003', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff10030002', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff10020001', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff420f0780', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff10030014', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff0b021800', c_int64_t), &
    int(z'000002ff10020000', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'400002ff8000033c', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t) &
  ]

  integer :: status, failures
  integer(c_int32_t) :: params(4)
  integer(c_int32_t) :: in0(4 * 8)
  integer(c_int32_t) :: dst(4 * 8)
  character(len=256) :: line_fmt

  failures = 0
  params = [0, 0, 0, 0]
  in0 = 0
  in0(13) = transfer(1.0_c_float, 0_c_int32_t)
  in0(14) = transfer(2.0_c_float, 0_c_int32_t)
  in0(15) = transfer(3.0_c_float, 0_c_int32_t)
  in0(16) = transfer(4.0_c_float, 0_c_int32_t)
  in0(29) = transfer(2.5_c_float, 0_c_int32_t)
  dst = 0
  call vu1_exec (ucode, params, 9, 20, in0, nq=1, dst=dst, status=status, &
                 out_qw=8)
  write(line_fmt, '(A,I0)') "STATUS=", status
  call out_line(trim(line_fmt))
  call check_bool("vu1_abi2_status", status == 0, failures)
  call check_bool("vu1_abi2_seven", dst(1) == 28, failures)
  call check_bool("vu1_abi2_struct", dst(5) == 42, failures)
  call check_bool("vu1_abi2_depth", dst(9) == 16, failures)
  call check_bool("vu1_abi2_v4sf_ret", &
       abs(transfer(dst(17), 0.0_c_float) - 2.5_c_float) < 1e-5_c_float, failures)
  call check_bool("vu1_abi2_v4sf_ret", &
       abs(transfer(dst(20), 0.0_c_float) - 10.0_c_float) < 1e-5_c_float, failures)

  write(line_fmt, '(A,I0)') "SUMMARY failures=", failures
  call out_line(trim(line_fmt))
  call out_line("__PS2_DONE__ 0")
  if (failures /= 0) stop 1
  stop 0
end program test_vu1_gcc_abi2
