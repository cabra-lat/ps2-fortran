module ps2_fpm_math
  use, intrinsic :: iso_c_binding
  implicit none

  interface
    subroutine ps2_fortran_write(buf, length) bind(C, name="ps2_fortran_write")
      import :: c_char, c_int
      character(kind=c_char), intent(in) :: buf(*)
      integer(c_int), value :: length
    end subroutine

    function ps2_fpm_add_c(a, b) bind(C, name="ps2_fpm_add_c")
      import :: c_int32_t
      integer(c_int32_t), value :: a, b
      integer(c_int32_t) :: ps2_fpm_add_c
    end function
  end interface

contains

  pure function fpm_norm2(v) result(res)
    real, intent(in) :: v(:)
    real :: res
    res = sqrt(sum(v * v))
  end function fpm_norm2

  subroutine fpm_log(msg)
    character(len=*), intent(in) :: msg
    character(len=256) :: buf
    integer :: n
    n = min(len_trim(msg), 254)
    if (n > 0) buf(1:n) = msg(1:n)
    buf(n+1:n+1) = achar(10)
    call ps2_fortran_write(buf, int(n + 1, c_int))
  end subroutine fpm_log

end module ps2_fpm_math
