! Store -> load distance probe: q(120+k) == k+2 iff the load after a
! store to the same qword (k NOPs apart) read the fresh value.
program test_vu1_memhaz
  use, intrinsic :: iso_c_binding
  use ps2sdk_vu1_kernels, only: vu1_exec
  use ps2_test_io
  implicit none

  integer(c_int64_t), parameter :: ucode(180) = [ &
    int(z'000002FF10060079', c_int64_t), &
    int(z'000002FF100705A5', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF10020002', c_int64_t), &
    int(z'000002FF10040064', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF0B022000', c_int64_t), &
    int(z'000002FF09032000', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF0B033000', c_int64_t), &
    int(z'000002FF10063001', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF10020003', c_int64_t), &
    int(z'000002FF10040065', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF0B022000', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF09032000', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF0B033000', c_int64_t), &
    int(z'000002FF10063001', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF10020004', c_int64_t), &
    int(z'000002FF10040066', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF0B022000', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF09032000', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF0B033000', c_int64_t), &
    int(z'000002FF10063001', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF10020005', c_int64_t), &
    int(z'000002FF10040067', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF0B022000', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF09032000', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF0B033000', c_int64_t), &
    int(z'000002FF10063001', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF10020006', c_int64_t), &
    int(z'000002FF10040068', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF0B022000', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF09032000', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF0B033000', c_int64_t), &
    int(z'000002FF10063001', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF10020007', c_int64_t), &
    int(z'000002FF10040069', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF0B022000', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF09032000', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF0B033000', c_int64_t), &
    int(z'000002FF10063001', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF10020008', c_int64_t), &
    int(z'000002FF1004006A', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF0B022000', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF09032000', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF0B033000', c_int64_t), &
    int(z'000002FF10063001', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF10020009', c_int64_t), &
    int(z'000002FF1004006B', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF0B022000', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF09032000', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF0B033000', c_int64_t), &
    int(z'000002FF10063001', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF10060078', c_int64_t), &
    int(z'000002FF0B073000', c_int64_t), &
    int(z'400002FF8000033C', c_int64_t) &
  ]

  integer :: k, status, failures
  integer(c_int32_t) :: params(4)
  integer(c_int32_t) :: in0(4)
  integer(c_int32_t) :: dst(4 * 8)
  character(len=256) :: line_fmt

  failures = 0
  params = [0, 0, 0, 0]
  in0 = 0
  dst = 0
  call vu1_exec (ucode, params, 1, 120, in0, nq=1, dst=dst, status=status, &
                 out_qw=9)
  call check_bool("memhaz_marker", dst(1) == 1445, failures)
  do k = 0, 7
    write(line_fmt, '(A,I0,A,I0,A,I0)') "k=", k, " got=", dst(4 * (k + 1) + 1), &
          " want=", k + 2
    call out_line(trim(line_fmt))
    call check_bool("memhaz", dst(4 * (k + 1) + 1) == k + 2, failures)
  end do
  write(line_fmt, '(A,I0)') "SUMMARY failures=", failures
  call out_line(trim(line_fmt))
  call out_line("__PS2_DONE__ 0")
  stop 0
end program test_vu1_memhaz
