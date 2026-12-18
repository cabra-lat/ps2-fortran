! Streaming sgemv column kernel in Fortran: y += alpha * A(:,j) * x.
! Globals (unpacked, not streamed): qword 0 = m, 1 = x addr, 2 = y addr,
! 3 = alpha, 4 = counter addr.  The A column arrives at TOPS.
! qv(lane, qword) is the whole data memory viewed as 4-word qwords;
! ps2_xtop() comes from ps2sdk-fortran/vu/xtop_helper.c linked alongside.
subroutine streamgemv ()
  use, intrinsic :: iso_c_binding
  implicit none
  real(4), pointer :: qv(:,:)
  integer :: nrows, xa, ya, cnt, top, i
  real(4) :: al
  integer, external :: ps2_xtop

  call c_f_pointer (transfer (0_c_intptr_t, c_null_ptr), qv, [4, 1024])
  nrows = transfer (qv(1, 1), 0)
  xa = transfer (qv(1, 2), 0)
  ya = transfer (qv(1, 3), 0)
  al = qv(1, 4)
  cnt = transfer (qv(1, 5), 0)
  top = ps2_xtop ()
  do i = 0, nrows - 1
    qv(1, ya + i) = qv(1, ya + i) + al * qv(1, xa + i) * qv(1, top + i)
  end do
  qv(1, cnt) = qv(1, cnt) + 1.0
end subroutine
