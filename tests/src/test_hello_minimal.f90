program hello_minimal
  use, intrinsic :: iso_c_binding
  implicit none

  interface
    subroutine ps2_fortran_write(buf, length) bind(C, name="ps2_fortran_write")
      import :: c_char, c_int
      character(kind=c_char), intent(in) :: buf(*)
      integer(c_int), value :: length
    end subroutine
  end interface

  call ps2_fortran_write("Hello, PS2!" // achar(10), 12_c_int)
  call ps2_fortran_write("__PS2_DONE__ 0" // achar(10), 15_c_int)
  stop 0
end program hello_minimal
