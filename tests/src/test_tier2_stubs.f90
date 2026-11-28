program test_tier2_stubs
  use ps2_test_io
  implicit none

  integer :: ios, st, cmdlen, cstat, vals(8), failures
  character(len=64) :: envval, cmd, cmsg
  character(len=8) :: dt
  character(len=10) :: tm
  character(len=5) :: zn
  character(len=128) :: line

  failures = 0

  ! External file OPEN must fail cleanly with nonzero IOSTAT when HOSTFS is off
  open(unit=10, file="host:test_disabled.txt", status="replace", iostat=ios)
  call check_bool("open_disabled_iostat", ios /= 0, failures)

  ! External unit WRITE must fail cleanly with nonzero IOSTAT when HOSTFS is off
  write(10, '(A)', iostat=ios) "should fail"
  call check_bool("ext_write_disabled_iostat", ios /= 0, failures)

  ! GET_ENVIRONMENT_VARIABLE must return failure status, never crash
  call get_environment_variable("PATH", envval, status=st)
  call check_bool("get_env_fails_cleanly", st /= 0, failures)

  ! GET_COMMAND fails when bare-metal CLI is absent (argc=0), or returns host: under ps2link
  cmd = " "
  cmdlen = 0
  call get_command(cmd, cmdlen, status=st)
  call check_bool("get_command_bare_or_ps2link", (st /= 0) .or. (st == 0 .and. cmd(1:5) == "host:"), failures)

  ! EXECUTE_COMMAND_LINE must return failure cmdstat, never crash
  call execute_command_line("ls", wait=.true., cmdstat=cstat, cmdmsg=cmsg)
  call check_bool("exec_cmdline_fails_cleanly", cstat /= 0, failures)

  ! DATE_AND_TIME returns zeros without crashing when RTC/HOSTFS is off
  vals = -1
  call date_and_time(date=dt, time=tm, zone=zn, values=vals)
  call check_bool("date_and_time_zeros", all(vals == 0), failures)

  write(line, '(A,I0)') "SUMMARY failures=", failures
  call out_line(trim(line))
  call out_line("__PS2_DONE__ 0")
  if (failures /= 0) stop 1
  stop 0
end program test_tier2_stubs
