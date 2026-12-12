program test_vu1_branch
  use, intrinsic :: iso_c_binding
  use ps2sdk_vu1_kernels, only: vu1_exec
  use ps2_test_io
  implicit none
  integer(c_int64_t), parameter :: ucode(108) = [ &
    int(z'000002FF10050001', c_int64_t), &
    int(z'000002FF12060001', c_int64_t), &
    int(z'000002FF10080065', c_int64_t), &
    int(z'000002FF10090064', c_int64_t), &
    int(z'000002FF100A0065', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF50052804', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF800049F0', c_int64_t), &
    int(z'000002FF40000002', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF800041F0', c_int64_t), &
    int(z'000002FF100B0065', c_int64_t), &
    int(z'000002FF0B075800', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF52052804', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF800049F0', c_int64_t), &
    int(z'000002FF40000002', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF800041F0', c_int64_t), &
    int(z'000002FF100B0066', c_int64_t), &
    int(z'000002FF0B075800', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF58003004', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF800049F0', c_int64_t), &
    int(z'000002FF40000002', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF800041F0', c_int64_t), &
    int(z'000002FF100B0067', c_int64_t), &
    int(z'000002FF0B075800', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF5E003004', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF800049F0', c_int64_t), &
    int(z'000002FF40000002', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF800041F0', c_int64_t), &
    int(z'000002FF100B0068', c_int64_t), &
    int(z'000002FF0B075800', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF5A002804', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF800049F0', c_int64_t), &
    int(z'000002FF40000002', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF800041F0', c_int64_t), &
    int(z'000002FF100B0069', c_int64_t), &
    int(z'000002FF0B075800', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF5C002804', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF800049F0', c_int64_t), &
    int(z'000002FF40000002', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF800041F0', c_int64_t), &
    int(z'000002FF100B006A', c_int64_t), &
    int(z'000002FF0B075800', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF58002804', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF800049F0', c_int64_t), &
    int(z'000002FF40000002', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF800041F0', c_int64_t), &
    int(z'000002FF100B006B', c_int64_t), &
    int(z'000002FF0B075800', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF5E002804', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF800049F0', c_int64_t), &
    int(z'000002FF40000002', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF800041F0', c_int64_t), &
    int(z'000002FF100B006C', c_int64_t), &
    int(z'000002FF0B075800', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF100B0064', c_int64_t), &
    int(z'000002FF100705A5', c_int64_t), &
    int(z'000002FF0B075800', c_int64_t), &
    int(z'400002FF8000033C', c_int64_t) &
  ]
  integer :: k, status, failures
  integer(c_int32_t) :: expected(8)
  integer(c_int32_t) :: params(4), in0(4), dst(4 * 9)
  character(len=160) :: line
  failures = 0
  expected = [101, 100, 101, 100, 101, 100, 100, 101]
  params = [0, 0, 0, 0]
  in0 = 0
  dst = 0
  call vu1_exec (ucode, params, 1, 100, in0, nq=1, dst=dst, status=status, out_qw=9)
  write(line, '(A,I0)') 'status=', status
  call out_line(trim(line))
  call check_bool('branch_marker', dst(1) == 1445, failures)
  do k = 0, 7
    write(line, '(A,I0,A,I0,A,I0)') 'case ', k, ' got=', dst(4 * (k + 1) + 1), &
          ' want=', expected(k + 1)
    call out_line(trim(line))
    call check_bool('branch', dst(4 * (k + 1) + 1) == expected(k + 1), failures)
  end do
  write(line, '(A,I0)') 'SUMMARY failures=', failures
  call out_line(trim(line))
  call out_line('__PS2_DONE__ 0')
  stop 0
end program test_vu1_branch
