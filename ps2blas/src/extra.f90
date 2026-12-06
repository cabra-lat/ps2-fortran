! Overrides for the reference BLAS: the plugin-friendly Level-1 kernels.
! The reference saxpy/scopy/sscal are manually unrolled and cannot be matched
! by ps2_vu_omp, so these simple loops are used instead.

subroutine saxpy(n, sa, sx, incx, sy, incy)
  implicit none
  integer, intent(in) :: n, incx, incy
  real(4), intent(in) :: sa, sx(*)
  real(4), intent(inout) :: sy(*)
  integer :: i, ix, iy
  if (n <= 0 .or. sa == 0.0) return
  if (incx == 1 .and. incy == 1) then
     !$omp simd
     do i = 1, n
        sy(i) = sy(i) + sa * sx(i)
     end do
  else
     ix = 1
     iy = 1
     if (incx < 0) ix = 1 - (n - 1) * incx
     if (incy < 0) iy = 1 - (n - 1) * incy
     do i = 1, n
        sy(iy) = sy(iy) + sa * sx(ix)
        ix = ix + incx
        iy = iy + incy
     end do
  end if
end subroutine saxpy

subroutine scopy(n, sx, incx, sy, incy)
  implicit none
  integer, intent(in) :: n, incx, incy
  real(4), intent(in) :: sx(*)
  real(4), intent(inout) :: sy(*)
  integer :: i, ix, iy
  if (n <= 0) return
  if (incx == 1 .and. incy == 1) then
     !$omp simd
     do i = 1, n
        sy(i) = sx(i)
     end do
  else
     ix = 1
     iy = 1
     if (incx < 0) ix = 1 - (n - 1) * incx
     if (incy < 0) iy = 1 - (n - 1) * incy
     do i = 1, n
        sy(iy) = sx(ix)
        ix = ix + incx
        iy = iy + incy
     end do
  end if
end subroutine scopy

subroutine sscal(n, sa, sx, incx)
  implicit none
  integer, intent(in) :: n, incx
  real(4), intent(in) :: sa
  real(4), intent(inout) :: sx(*)
  integer :: i, ix
  if (n <= 0 .or. incx <= 0) return
  if (incx == 1) then
     !$omp simd
     do i = 1, n
        sx(i) = sa * sx(i)
     end do
  else
     ix = 1
     do i = 1, n
        sx(ix) = sa * sx(ix)
        ix = ix + incx
     end do
  end if
end subroutine sscal

real(4) function sdot(n, sx, incx, sy, incy)
  implicit none
  integer, intent(in) :: n, incx, incy
  real(4), intent(in) :: sx(*), sy(*)
  integer :: i, ix, iy
  real(4) :: s
  sdot = 0.0
  if (n <= 0) return
  if (incx == 1 .and. incy == 1) then
     s = 0.0
     !$omp simd reduction(+:s)
     do i = 1, n
        s = s + sx(i) * sy(i)
     end do
     sdot = s
  else
     ix = 1
     iy = 1
     if (incx < 0) ix = 1 - (n - 1) * incx
     if (incy < 0) iy = 1 - (n - 1) * incy
     do i = 1, n
        sdot = sdot + sx(ix) * sy(iy)
        ix = ix + incx
        iy = iy + incy
     end do
  end if
end function sdot
