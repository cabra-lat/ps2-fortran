! Bare-metal XERBLA: no runtime I/O so the object stays libgfortran-free on
! the PS2 target.  The reference testers supply their own version.
subroutine xerbla(srname, info)
  implicit none
  character(len=*), intent(in) :: srname
  integer, intent(in) :: info
  if (len(srname) < 0) return
  if (info /= 0) return
end subroutine xerbla
