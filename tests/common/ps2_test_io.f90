module ps2_test_io
  use, intrinsic :: iso_c_binding
  implicit none

  interface
    subroutine ps2_fortran_write(buf, length) bind(C, name="ps2_fortran_write")
      import :: c_char, c_int
      character(kind=c_char), intent(in) :: buf(*)
      integer(c_int), value :: length
    end subroutine
  end interface

contains

  subroutine out_line(s)
    character(len=*), intent(in) :: s
    character(len=256) :: buf
    integer :: n
    n = len_trim(s)
    if (n > 255) n = 255
    if (n > 0) buf(1:n) = s(1:n)
    buf(n+1:n+1) = achar(10)
    call ps2_fortran_write(buf, int(n + 1, c_int))
  end subroutine

  subroutine check_bool(label, ok, failures)
    character(len=*), intent(in) :: label
    logical, intent(in) :: ok
    integer, intent(inout) :: failures
    character(len=255) :: msg
    integer :: n
    n = min(len_trim(label), 250)
    if (ok) then
      msg(1:5) = "PASS "
      if (n > 0) msg(6:5+n) = label(1:n)
      call out_line(msg(1:5+n))
    else
      msg(1:5) = "FAIL "
      if (n > 0) msg(6:5+n) = label(1:n)
      call out_line(msg(1:5+n))
      failures = failures + 1
    end if
  end subroutine

end module ps2_test_io
