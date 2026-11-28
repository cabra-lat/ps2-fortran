module submod_parent
  implicit none
  interface
    module function poly_eval(x) result(y)
      real, intent(in) :: x
      real :: y
    end function
  end interface
end module submod_parent

submodule (submod_parent) submod_impl
contains
  module procedure poly_eval
    y = x * x + 2.0 * x + 1.0
  end procedure
end submodule submod_impl

program test_submodules
  use ps2_test_io
  use submod_parent
  implicit none
  integer :: failures
  character(len=64) :: line

  failures = 0
  call check_bool("f2008_submodule", abs(poly_eval(3.0) - 16.0) < 1e-5, failures)
  write(line, '(A,I0)') "SUMMARY failures=", failures
  call out_line(trim(line))
  call out_line("__PS2_DONE__ 0")
  if (failures /= 0) stop 1
  stop 0
end program test_submodules
