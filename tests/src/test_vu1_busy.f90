program test_vu1_busy
  use, intrinsic :: iso_c_binding
  use ps2sdk_vu
  use ps2sdk_vu1_kernels, only: vu1_exec
  use ps2_test_io
  implicit none
  integer(c_int64_t), parameter :: ucode(69) = [ &
    int(z'000002FF40000003', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'400002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF10020000', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF10010400', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF088A1000', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF1201080B', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF10080000', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF5C00502D', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF09054000', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF5C002828', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF10020002', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF09061000', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF10040001', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF10020003', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF09092000', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF09071000', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF80092970', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF800939F1', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF800931B1', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF800048B0', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF800230F0', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF01E21000', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF01E11800', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'01E20868800238F0', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF800220B0', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF03E30800', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF52022FF3', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF80082230', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF520857EC', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF10020000', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF100305A5', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF0A831001', c_int64_t), &
    int(z'400002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t), &
    int(z'000002FF8000033C', c_int64_t) &
  ]
  integer(c_int32_t), target :: inbuf(4 * 140)
  integer(c_int32_t), pointer :: stat(:)
  integer(c_int32_t) :: samples(8)
  integer :: i, status, guard
  character(len=256) :: line

  call c_f_pointer (transfer (int(z'10003C00', c_intptr_t), c_null_ptr), stat, [1])
  call ps2_vu1_init ()
  inbuf = 0
  inbuf(1) = 64
  inbuf(5) = 4
  inbuf(9) = 4 + 64
  inbuf(13) = 4 + 128
  inbuf(17) = 400
  do i = 1, 64
    inbuf(16 + i) = transfer(real(i, c_float), 0_c_int32_t)
    inbuf(16 + 64 + i) = transfer(real(i, c_float), 0_c_int32_t)
  end do
  samples = stat(1)
  call ps2_vu1_kick_batch (0, c_loc (inbuf), 5 + 128, wait_done=.false.)
  do i = 1, 8
    samples(i) = stat(1)
  end do
  guard = 0
  do while (vu_get_mem (20 * 4) /= 1445 .and. guard < 1000000)
    guard = guard + 1
  end do
  ! Bounded halt wait: never leave the VU running past the program's exit.
  guard = 0
  do while (iand(stat(1), z'00000080') == 0 .and. guard < 1000000)
    guard = guard + 1
  end do
  if (iand(stat(1), z'00000080') == 0) then
    status = ps2_vu1_force_break ()
  else
    status = 0
  end if
  call ps2_vu1_wait (10000000)
  write(line, '(A,I0)') 'halt status =', status
  call out_line(trim(line))
  write(line, '(A,Z8.8)') 'after =', stat(1)
  call out_line(trim(line))
  do i = 1, 8
    write(line, '(A,I0,A,Z8.8)') 'sample ', i, ' = ', samples(i)
    call out_line(trim(line))
  end do
  call out_line("__PS2_DONE__ 0")
  stop 0
contains
  integer(c_int32_t) function vu_get_mem (word) result (v)
    integer, intent(in) :: word
    integer(c_int32_t), pointer :: mem(:)
    call c_f_pointer (transfer (int(z'1100C000', c_intptr_t), c_null_ptr), mem, [4096])
    v = mem(word + 1)
  end function vu_get_mem
end program test_vu1_busy
