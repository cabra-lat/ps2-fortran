program test_internal_io
  use ps2_test_io
  implicit none

  character(len=64) :: buf, lines(3)
  integer :: a, b, ios, failures
  real :: x, y
  logical :: flag
  character(len=16) :: tag
  character(len=128) :: line

  failures = 0

  write(buf, '(A,1X,I0,1X,F6.2,1X,L1)') "PS2", 1234, 3.25, .true.
  call check_bool("internal_write_fmt", trim(buf) == "PS2 1234   3.25 T", failures)

  read(buf, *, iostat=ios) tag, a, x, flag
  call check_bool("internal_read_list", ios == 0 .and. trim(tag) == "PS2" &
       .and. a == 1234 .and. abs(x - 3.25) < 1e-4 .and. flag, failures)

  buf = "   42   -7.5  "
  read(buf, '(I5,F7.1)', iostat=ios) b, y
  call check_bool("internal_read_fmt", ios == 0 .and. b == 42 .and. abs(y + 7.5) < 1e-4, failures)

  ! Internal array unit write + read
  write(lines, '(A,I0)') ("row", a, a = 1, 3)
  call check_bool("internal_array_write", trim(lines(1)) == "row1" .and. trim(lines(3)) == "row3", failures)

  write(line, '(A,I0)') "SUMMARY failures=", failures
  call out_line(trim(line))
  call out_line("__PS2_DONE__ 0")
  if (failures /= 0) stop 1
  stop 0
end program test_internal_io
