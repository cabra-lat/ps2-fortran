program test_stop_code
  use ps2_test_io
  implicit none

  call out_line("testing STOP 42 propagation")
  call out_line("__PS2_DONE__ 42")
  stop 42
end program test_stop_code
