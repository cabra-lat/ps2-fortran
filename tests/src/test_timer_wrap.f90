program test_timer_wrap
  use, intrinsic :: iso_c_binding
  use ps2_test_io
  implicit none

  interface
    function ps2_fortran_timer_t0_overflows() bind(C, name="ps2_fortran_timer_t0_overflows")
      import :: c_int32_t
      integer(c_int32_t) :: ps2_fortran_timer_t0_overflows
    end function
    function ps2_fortran_timer_t0_ticks64() bind(C, name="ps2_fortran_timer_t0_ticks64")
      import :: c_int64_t
      integer(c_int64_t) :: ps2_fortran_timer_t0_ticks64
    end function
  end interface

  integer(4) :: c0, c1, rate4, cmax4
  integer(8) :: d0, d1, rate8, cmax8, prev8, cur8
  integer(c_int32_t) :: ovf0, ovf1
  real :: t0, t1
  integer :: i, failures
  logical :: mono_ok
  character(len=128) :: line

  failures = 0
  mono_ok = .true.

  call system_clock(c0, rate4, cmax4)
  call system_clock(d0, rate8, cmax8)
  call cpu_time(t0)
  ovf0 = ps2_fortran_timer_t0_overflows()

  ! Spin long enough (> 80 ms) to cross >10 hardware 16-bit T0 wraps (~7.11ms each)
  prev8 = d0
  do i = 1, 2000000
    call system_clock(cur8)
    if (cur8 < prev8) then
      mono_ok = .false.
      exit
    end if
    prev8 = cur8
    if (cur8 - d0 > rate8 / 10_8) exit
  end do

  call system_clock(c1)
  call system_clock(d1)
  call cpu_time(t1)
  ovf1 = ps2_fortran_timer_t0_overflows()

  write(line, '(A,I0,A,I0,A,I0,A,I0)') "rate4=", rate4, " rate8=", int(rate8), &
       " ovf0=", int(ovf0), " ovf1=", int(ovf1)
  call out_line(trim(line))

  call check_bool("system_clock_rates", rate4 == 576000 .and. rate8 == 9216000_8, failures)
  call check_bool("t0_wraps_monotonic", mono_ok .and. (ovf1 > ovf0 + 5) .and. (d1 > d0), failures)
  call check_bool("system_clock_4_advances", c1 > c0, failures)
  call check_bool("cpu_time_advances", t1 > t0, failures)

  write(line, '(A,I0)') "SUMMARY failures=", failures
  call out_line(trim(line))
  call out_line("__PS2_DONE__ 0")
  if (failures /= 0) stop 1
  stop 0
end program test_timer_wrap
