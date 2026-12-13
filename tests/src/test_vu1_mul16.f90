! 16-bit shift-add integer multiply in VU microcode (tests/vu/mul16.vsm,
! assembled with scripts/vu1-asm.py).  The VU's VI registers keep only the
! lower halfword, so the product is exact modulo 2**16.
program test_vu1_mul16
  use, intrinsic :: iso_c_binding
  use ps2sdk_vu1_kernels, only: vu1_exec
  use ps2_test_io
  implicit none
  integer(c_int64_t), parameter :: ucode(24) = [ &
    int(z'000002ff10060010', c_int64_t), &
    int(z'000002ff10070001', c_int64_t), &
    int(z'000002ff09020000', c_int64_t), &
    int(z'000002ff09033800', c_int64_t), &
    int(z'000002ff80000170', c_int64_t), &
    int(z'000002ff80000130', c_int64_t), &
    int(z'000002ff80052970', c_int64_t), &
    int(z'000002ff58001803', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff40000002', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff80022970', c_int64_t), &
    int(z'000002ff800318f0', c_int64_t), &
    int(z'000002ff10042001', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff520437f6', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff10070002', c_int64_t), &
    int(z'000002ff0b053800', c_int64_t), &
    int(z'000002ff10070005', c_int64_t), &
    int(z'000002ff0b063800', c_int64_t), &
    int(z'000002ff10070006', c_int64_t), &
    int(z'000002ff0b043800', c_int64_t), &
    int(z'400002ff8000033c', c_int64_t) &
  ]
  integer :: k, status, failures
  integer(c_int32_t) :: params(4), in0(4), dst(4)
  integer(c_int32_t) :: av(4), bv(4)
  character(len=200) :: line
  av = [7, 123, -3, 12]
  bv = [6, 45, 5, -12]
  failures = 0
  in0 = 0
  do k = 1, 4
    params = [av(k), 0, 0, 0]
    in0(1) = bv(k)
    dst = 0
    call vu1_exec (ucode, params, 2, 2, in0, nq=1, dst=dst, status=status, out_qw=1)
    write(line, '(A,I0,A,I0,A,I0,A,I0)') 'pair ', k, ': got ', dst(1), ' want ', iand(av(k) * bv(k), 65535)
    call out_line(trim(line))
    call check_bool('mul16', dst(1) == iand(av(k) * bv(k), 65535), failures)
  end do
  write(line, '(A,I0)') 'SUMMARY failures=', failures
  call out_line(trim(line))
  call out_line("__PS2_DONE__ 0")
  stop 0
end program test_vu1_mul16
