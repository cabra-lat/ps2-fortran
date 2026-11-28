module iso_c_mod
  use, intrinsic :: iso_c_binding
  implicit none

  abstract interface
    function cb_iface(x) bind(C)
      import :: c_int32_t
      integer(c_int32_t), value :: x
      integer(c_int32_t) :: cb_iface
    end function
  end interface

contains

  function fortran_exported_add(a, b) bind(C, name="fortran_exported_add")
    integer(c_int32_t), value :: a, b
    integer(c_int32_t) :: fortran_exported_add
    fortran_exported_add = a + b
  end function

  function double_val(x) bind(C)
    integer(c_int32_t), value :: x
    integer(c_int32_t) :: double_val
    double_val = x * 2
  end function

end module iso_c_mod

program test_iso_c_binding
  use, intrinsic :: iso_c_binding
  use ps2_test_io
  use iso_c_mod
  implicit none

  interface
    subroutine c_mutate_array(ptr, n, scale) bind(C, name="c_mutate_array")
      import :: c_ptr, c_int32_t, c_float
      type(c_ptr), value :: ptr
      integer(c_int32_t), value :: n
      real(c_float), value :: scale
    end subroutine

    function c_invoke_fortran_cb(cb, v) bind(C, name="c_invoke_fortran_cb")
      import :: c_funptr, c_int32_t
      type(c_funptr), value :: cb
      integer(c_int32_t), value :: v
      integer(c_int32_t) :: c_invoke_fortran_cb
    end function

    function c_call_fortran_proc(a, b) bind(C, name="c_call_fortran_proc")
      import :: c_int32_t
      integer(c_int32_t), value :: a, b
      integer(c_int32_t) :: c_call_fortran_proc
    end function
  end interface

  real(c_float), target :: vec(4)
  real(c_float), pointer :: fptr(:)
  type(c_ptr) :: cptr
  type(c_funptr) :: cfun
  procedure(cb_iface), pointer :: fcb
  integer(c_int32_t) :: res1, res2
  integer :: failures
  character(len=128) :: line

  failures = 0

  vec = [1.0, 2.0, 3.0, 4.0]
  cptr = c_loc(vec(1))
  call c_mutate_array(cptr, 4_c_int32_t, 2.5_c_float)

  call c_f_pointer(cptr, fptr, [4])
  call check_bool("c_loc_and_c_f_pointer", abs(fptr(1) - 3.5) < 1e-5 .and. abs(fptr(4) - 11.0) < 1e-5, failures)
  call check_bool("c_sizeof_vec", c_sizeof(vec) == 16_c_size_t, failures)

  cfun = c_funloc(double_val)
  call c_f_procpointer(cfun, fcb)
  res1 = c_invoke_fortran_cb(cfun, 7_c_int32_t)
  res2 = c_call_fortran_proc(5_c_int32_t, 9_c_int32_t)
  call check_bool("c_f_procpointer_roundtrip", fcb(7_c_int32_t) == 14 .and. res1 == 24 .and. res2 == 42, failures)

  write(line, '(A,I0)') "SUMMARY failures=", failures
  call out_line(trim(line))
  call out_line("__PS2_DONE__ 0")
  if (failures /= 0) stop 1
  stop 0
end program test_iso_c_binding
