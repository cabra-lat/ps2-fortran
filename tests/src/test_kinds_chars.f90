program test_kinds_chars
  use ps2_test_io
  implicit none

  integer(1) :: i1
  integer(2) :: i2
  integer(4) :: i4
  integer(8) :: i8
  logical(1) :: l1
  logical(4) :: l4
  character(len=16) :: s1, s2
  integer :: failures
  character(len=128) :: line

  failures = 0

  i1 = 127_1
  i2 = 32767_2
  i4 = 2147483647_4
  i8 = 9223372036854775807_8
  call check_bool("int_kinds", i1 == 127_1 .and. i2 == 32767_2 .and. i4 == 2147483647_4 &
       .and. i8 > 1000000000000_8, failures)

  l1 = .true._1
  l4 = .false._4
  call check_bool("logical_kinds", l1 .and. (.not. l4), failures)

  s1 = "PS2-EE"
  s2 = adjustr(s1)
  call check_bool("char_ascii", len_trim(s1) == 6 .and. index(s1, "EE") == 5 &
       .and. iachar("A") == 65 .and. achar(66) == "B" .and. trim(adjustl(s2)) == "PS2-EE", failures)

  write(line, '(A,I0)') "SUMMARY failures=", failures
  call out_line(trim(line))
  call out_line("__PS2_DONE__ 0")
  if (failures /= 0) stop 1
  stop 0
end program test_kinds_chars
