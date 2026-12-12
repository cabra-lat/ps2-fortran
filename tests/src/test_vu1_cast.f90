! int<->float conversions (generated).
program test_vu1_cast
  use, intrinsic :: iso_c_binding
  use ps2sdk_vu1_kernels, only: vu1_exec
  use ps2_test_io
  implicit none

  integer(c_int64_t), parameter :: ucode(68) = [ &
    int(z'000002FF40000003', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'400002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF10020000', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF10010400', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF09051000', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF1201080B', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF5C00282E', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF10060001', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF01E21004', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF800010F0', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'01E1117C8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF03E1080A', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF0904080A', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF800610B0', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF0B02080A', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF01E3080A', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'01E1193C8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF80032130', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF0B041810', c_int64_t), &
    int(z'0102086A8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF03E3080C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF52022FD6', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF10020000', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF100305A5', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF0B031008', c_int64_t), &
    int(z'400002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t) &
  ]

  integer :: i, status, failures
  integer(c_int32_t) :: params(4)
  integer(c_int32_t) :: in0(4 * 7)
  integer(c_int32_t) :: dst(4 * 12)
  real(c_float) :: fv(4)
  character(len=256) :: line_fmt

  failures = 0
  fv = [1.5_c_float, 2.5_c_float, 3.5_c_float, 4.5_c_float]
  params = [4, 0, 0, 0]
  in0 = 0
  do i = 1, 4
    in0((4 + i - 2) * 4 + 1) = transfer(fv(i), 0_c_int32_t)
  end do
  dst = 0
  call vu1_exec (ucode, params, 8, 8, in0, nq=1, dst=dst, status=status, &
                 out_qw=12)
  write(line_fmt, '(A,I0)') "STATUS=", status
  call out_line(trim(line_fmt))
  call check_bool("cast_status", status == 0, failures)
  call check_bool("cast_marker", dst(1) == 1445, failures)
  do i = 1, 4
    write(line_fmt, '(A,I0,A,F8.3,A,F8.3)') "i=", i, " got=", &
          transfer(dst(4 * (3 + i) + 1), 0.0_c_float), &
          " want=", real(i, c_float) * fv(i)
    call out_line(trim(line_fmt))
    call check_bool("cast_float", &
         abs(transfer(dst(4 * (3 + i) + 1), 0.0_c_float) - real(i, c_float) * fv(i)) &
         < 1e-5_c_float, failures)
    call check_bool("cast_int", &
         dst(4 * (7 + i) + 1) == int(fv(i)) + i - 1, failures)
  end do

  write(line_fmt, '(A,I0)') "SUMMARY failures=", failures
  call out_line(trim(line_fmt))
  call out_line("__PS2_DONE__ 0")
  if (failures /= 0) stop 1
  stop 0
end program test_vu1_cast
