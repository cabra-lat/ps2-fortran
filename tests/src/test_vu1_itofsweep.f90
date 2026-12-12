! LQ -> ITOF0 distance sweep (generated; BASE=300, 12 blocks).
program test_vu1_itofsweep
  use, intrinsic :: iso_c_binding
  use ps2sdk_vu1_kernels, only: vu1_exec
  use ps2_test_io
  implicit none

  integer(c_int64_t), parameter :: ucode(278) = [ &
    int(z'000002FF1006012C', c_int64_t), &
    int(z'000002FF100705A5', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF1004012D', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF01E31000', c_int64_t), &
    int(z'01E2193C8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF03E41000', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF1004012E', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF01E31000', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'01E2193C8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF03E41000', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF1004012F', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF01E31000', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'01E2193C8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF03E41000', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF10040130', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF01E31000', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'01E2193C8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF03E41000', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF10040131', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF01E31000', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'01E2193C8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF03E41000', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF10040132', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF01E31000', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'01E2193C8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF03E41000', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF10040133', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF01E31000', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'01E2193C8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF03E41000', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF10040134', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF01E31000', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'01E2193C8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF03E41000', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF10040135', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF01E31000', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'01E2193C8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF03E41000', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF10040136', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF01E31000', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'01E2193C8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF03E41000', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF10040137', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF01E31000', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'01E2193C8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF03E41000', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF10040138', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF01E31000', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'01E2193C8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF03E41000', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF1006012C', c_int64_t), &
    int(z'000002FF0B073000', c_int64_t), &
    int(z'400002FF8000033C', c_int64_t) &
  ]
  integer, parameter :: nblk = 12
  integer, parameter :: base_qw = 300
  integer :: k, status, failures
  integer(c_int32_t) :: params(4)
  integer(c_int32_t) :: in0(4)
  integer(c_int32_t) :: dst(4 * (1 + nblk))
  character(len=256) :: line_fmt

  failures = 0
  params = [7, 0, 0, 0]
  in0 = 0
  dst = 0
  call vu1_exec (ucode, params, 1, base_qw, in0, nq=1, dst=dst, &
                 status=status, out_qw=1 + nblk)
  write(line_fmt, '(A,I0)') "STATUS=", status
  call out_line(trim(line_fmt))
  call check_bool("sweep_status", status == 0, failures)
  call check_bool("sweep_marker", dst(1) == 1445, failures)
  do k = 0, nblk - 1
    write(line_fmt, '(A,I0,A,A,A,A)') "k=", k, " got=", hex8(dst(4 * (k + 1) + 1)), &
          " want=", hex8(int(z'40E00000', c_int32_t))
    call out_line(trim(line_fmt))
    call check_bool("sweep_data", dst(4 * (k + 1) + 1) == int(z'40E00000', c_int32_t), failures)
  end do
  write(line_fmt, '(A,I0)') "SUMMARY failures=", failures
  call out_line(trim(line_fmt))
  call out_line("__PS2_DONE__ 0")
  if (failures /= 0) stop 1
  stop 0
contains
  function hex8 (v) result (s)
    integer(c_int32_t), intent(in) :: v
    character(len=8) :: s
    write(s, '(Z8.8)') v
  end function hex8
end program test_vu1_itofsweep
