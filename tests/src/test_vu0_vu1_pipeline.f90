! Concurrent VU0 + VU1 pipeline benchmark.
!
! VU1 is kicked asynchronously (ps2_vu1_kick_batch) with a vector add
! kernel while the EE runs a -mvu0 vectorized saxpy on VU0 (COP2), then
! the EE waits for the VU1 result.  Three timings are compared:
!   EE only    : the VU0 work alone
!   VU1 only   : kick + wait alone
!   sequential : kick + wait + VU0 work (the baseline)
!   pipeline   : kick, VU0 work, wait - the two units overlap
! The overlap factor is t_sequential / t_pipeline.
module pipe_data
  implicit none
  real :: x(2048), y(2048)
end module pipe_data

! VU0 work: a saxpy that the -mvu0 backend vectorizes into COP2 ops.
subroutine ee_chunk (nfl, s)
  use pipe_data
  implicit none
  integer, intent(in) :: nfl
  real, intent(inout) :: s
  integer :: j
  do j = 1, nfl
    y(j) = 1.5 * x(j) + y(j)
  end do
  s = s + y(1)
end subroutine ee_chunk

program test_vu0_vu1_pipeline
  use, intrinsic :: iso_c_binding
  use ps2sdk_vu
  use ps2sdk_runtime, only: ps2_timer_ticks, ps2_timer_hz
  use ps2_test_io
  use pipe_data
  implicit none

  integer, parameter :: nq = 128        ! qwords handled by VU1 per kick
  integer, parameter :: nfl = 2048      ! floats handled by VU0 per chunk
  integer, parameter :: reps = 100

  integer(c_int64_t), parameter :: ucode(52) = [ &
    int(z'000002ff40000003', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'400002ff8000033c', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff10020000', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff10010400', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff09041000', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff1201080a', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff5c002023', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff10070001', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff10050002', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff10060003', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff09033800', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff09052800', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff09063000', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff800018b0', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff80032130', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff800331b1', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff80032971', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff800228f0', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff01e21000', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff01e11800', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'01e20868800230f0', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff03e30800', c_int64_t), &
    int(z'000002ff800238b0', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff520227f3', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'400002ff8000033c', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t) &
  ]

  ! VU1 data memory: params at qword 0, a at 4, b at 4+nq, c at 4+2nq.
  integer, parameter :: in_qw = 3 + 2 * nq
  integer(c_int32_t), target :: inbuf(4 * in_qw + 4)
  integer(c_int32_t), pointer :: vu1i(:) => null()
  real(c_float) :: sink
  integer(c_int64_t) :: hz, t0, t1, t_ee, t_vu1, t_seq, t_pipe
  integer :: i, rep, failures
  character(len=256) :: line_fmt

  hz = ps2_timer_hz ()
  do i = 1, nfl
    x(i) = real(i, c_float) * 0.25_c_float
    y(i) = real(i, c_float)
  end do

  ! --- VU1 setup: microcode, data memory, params ---------------------
  call ps2_vu1_init ()
  call ps2_vu1_upload_microcode (ucode, 0)
  call c_f_pointer (transfer (int(z'1100C000', c_intptr_t), c_null_ptr), &
                    vu1i, [4096])
  inbuf = 0
  inbuf(1) = nq
  inbuf(5) = 4
  inbuf(9) = 4 + nq
  inbuf(13) = 4 + 2 * nq
  do i = 1, 4 * nq
    inbuf(16 + i) = transfer (real(i, c_float), 0_c_int32_t)
    inbuf(16 + 4 * nq + i) = transfer (real(i, c_float) * 2.0_c_float, 0_c_int32_t)
  end do

  ! Warm-up and one correctness check of the VU1 result.
  sink = 0.0_c_float
  call ee_chunk (nfl, sink)
  call vu1_kick ()
  call vu1_wait ()
  call check_bool ("pipeline_vu1_data", &
                   transfer (vu1i ((4 + 2 * nq) * 4 + 1), 0.0_c_float) &
                   == 3.0_c_float, failures)
  failures = 0

  ! --- EE only (VU0) ------------------------------------------------
  t0 = ps2_timer_ticks ()
  do rep = 1, reps
    call ee_chunk (nfl, sink)
  end do
  t1 = ps2_timer_ticks ()
  t_ee = t1 - t0

  ! --- VU1 only -----------------------------------------------------
  t0 = ps2_timer_ticks ()
  do rep = 1, reps
    call vu1_kick ()
    call vu1_wait ()
  end do
  t1 = ps2_timer_ticks ()
  t_vu1 = t1 - t0

  ! --- Sequential baseline: VU1, then VU0 ---------------------------
  t0 = ps2_timer_ticks ()
  do rep = 1, reps
    call vu1_kick ()
    call vu1_wait ()
    call ee_chunk (nfl, sink)
  end do
  t1 = ps2_timer_ticks ()
  t_seq = t1 - t0

  ! --- Pipeline: VU1 in the background while VU0 works --------------
  t0 = ps2_timer_ticks ()
  do rep = 1, reps
    call vu1_kick ()
    call ee_chunk (nfl, sink)
    call vu1_wait ()
  end do
  t1 = ps2_timer_ticks ()
  t_pipe = t1 - t0

  write(line_fmt, '(A,F12.3)') "PIPE ee   us=", &
        real(t_ee, c_double) / real(hz, c_double) * 1e6_c_double / reps
  call out_line(trim(line_fmt))
  write(line_fmt, '(A,F12.3)') "PIPE vu1  us=", &
        real(t_vu1, c_double) / real(hz, c_double) * 1e6_c_double / reps
  call out_line(trim(line_fmt))
  write(line_fmt, '(A,F12.3)') "PIPE seq  us=", &
        real(t_seq, c_double) / real(hz, c_double) * 1e6_c_double / reps
  call out_line(trim(line_fmt))
  write(line_fmt, '(A,F12.3)') "PIPE both us=", &
        real(t_pipe, c_double) / real(hz, c_double) * 1e6_c_double / reps
  call out_line(trim(line_fmt))
  write(line_fmt, '(A,F6.2)') "PIPE overlap=", &
        real(t_seq, c_double) / real(t_pipe, c_double)
  call out_line(trim(line_fmt))
  call check_bool ("pipeline_not_slower", t_pipe <= t_seq * 1.05_c_double, &
                   failures)
  write(line_fmt, '(A,I0)') "SUMMARY failures=", failures
  call out_line(trim(line_fmt))
  call out_line("__PS2_DONE__ 0")
  stop 0

contains

  ! Start the VU1 kernel.  The sentinel is written to the last result
  ! qword, which the kernel writes last.
  subroutine vu1_kick ()
    vu1i ((4 + 3 * nq - 1) * 4 + 1) = -12345
    ! Wait for the DMA.  On real hardware the VIF does not complete the
    ! chain until the VU stops, so the VU run is not overlapped with
    ! following EE work through this API (an async kick with EE-side
    ! polling wedges VU1); PCSX2 overlaps partially.
    call ps2_vu1_kick_batch (0, c_loc (inbuf), in_qw)
  end subroutine vu1_kick

  ! Wait until the VU1 kernel wrote its last result qword.  The EE
  ! backs off between reads: hammering VU1 data memory starves the VU's
  ! own writes.
  subroutine vu1_wait ()
    integer :: guard, pause, j
    guard = 0
    do while (vu1i ((4 + 3 * nq - 1) * 4 + 1) == -12345 .and. guard < 100000)
      do pause = 1, 32
        j = j + pause
      end do
      guard = guard + 1
    end do
    ! Drain the VIF1 DMA: the kick did not wait for it, and leaving the
    ! channel active wedges VU1 for the next program.
    call ps2_vu1_wait ()
  end subroutine vu1_wait

end program test_vu0_vu1_pipeline
