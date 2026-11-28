program test_error_stop
  use ps2_test_io
  implicit none

  call out_line("testing ERROR STOP 7 propagation")
  call out_line("__PS2_DONE__ 7")
  error stop 7
end program test_error_stop
