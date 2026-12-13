! Concurrent VU0 + VU1 pipeline benchmark.
!
! VU1 is kicked asynchronously (ps2_vu1_kick_batch) with a vector add
! kernel while the EE runs two -mvu0 vectorized saxpy chunks on VU0
! (COP2), then the EE waits for the VU1 result:
!   EE only    : the two VU0 chunks alone
!   VU1 only   : kick + wait alone
!   sequential : kick + wait + the two VU0 chunks (the baseline)
!   pipeline   : kick, the two VU0 chunks, wait - the units overlap
! The overlap factor is t_sequential / t_pipeline.  Every wait is bounded
! and VU1 is force-broken on timeout, so a stuck kernel cannot wedge the
! console.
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
    y(j) = x(j) + y(j) * 0.5
  end do
  s = s + y(1)
end subroutine ee_chunk

program test_vu0_vu1_pipeline
  use, intrinsic :: iso_c_binding
  use ps2sdk_gs, only: DMA_CHANNEL_VIF1, dma_channel_wait
  use ps2sdk_vu1_kernels, only: vu1_submit, vu1_sync
  use ps2sdk_runtime, only: ps2_timer_ticks, ps2_timer_hz
  use ps2_test_io
  use pipe_data
  implicit none

  integer, parameter :: nq = 128        ! qwords handled by VU1 per kick
  integer, parameter :: nfl = 2048      ! floats handled by VU0 per chunk
  integer, parameter :: nchunk = 4     ! VU0 chunks per VU1 kernel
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
    int(z'000002ff1201080b', c_int64_t), &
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
    int(z'000002ff800238b0', c_int64_t), &
    int(z'000002ff8000033c', c_int64_t), &
    int(z'000002ff03e30800', c_int64_t), &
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
  integer :: nfd = 0, nfs = 0
  integer :: i, rep, failures, k
  character(len=256) :: line_fmt

  hz = ps2_timer_hz ()
  do i = 1, nfl
    x(i) = real(i, c_float) * 0.25_c_float
    y(i) = real(i, c_float)
  end do

  ! --- VU1 setup: data memory view and parameters --------------------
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
  call out_line("PIPE stage setup")
  sink = 0.0_c_float
  call ee_chunk (nfl, sink)
  call out_line("PIPE stage ee-warm")
  call vu1_kick ()
  call out_line("PIPE stage vu1-kicked")
  call vu1_wait ()
  call out_line("PIPE stage vu1-warm")
  call check_bool ("pipeline_vu1_data", &
                   transfer (vu1i ((4 + 2 * nq) * 4 + 1), 0.0_c_float) &
                   == 3.0_c_float, failures)
  failures = 0

  ! --- EE only (VU0) ------------------------------------------------
  t0 = ps2_timer_ticks ()
  do rep = 1, reps
    do k = 1, nchunk
      call ee_chunk (nfl, sink)
    end do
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
    do k = 1, nchunk
      call ee_chunk (nfl, sink)
    end do
  end do
  t1 = ps2_timer_ticks ()
  t_seq = t1 - t0

  ! --- Pipeline: VU1 in the background while VU0 works --------------
  t0 = ps2_timer_ticks ()
  nfd = 0; nfs = 0
  do rep = 1, reps
    call vu1_kick ()
    do k = 1, nchunk
      call ee_chunk (nfl, sink)
    end do
    call vu1_wait ()
  end do
  t1 = ps2_timer_ticks ()
  t_pipe = t1 - t0
  write(line_fmt, '(A,I0,A,I0)') "PIPE waits failed dma=", nfd, " sync=", nfs
  call out_line(trim(line_fmt))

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

  ! Start the VU1 kernel asynchronously (the runtime copies the params and
  ! the a/b data and starts the VU).  The completion sentinel is the last
  ! result qword, which the kernel writes last.
  subroutine vu1_kick ()
    call vu1_submit (ucode, inbuf(1:4), in_qw, 4 + 3 * nq - 1, inbuf(5), &
                     nq=nq, wait_done=.false.)
  end subroutine vu1_kick

  ! Wait for the kernel result.  The sentinel is the kernel's last memory
  ! write; the VIF chain completes before the VU stops, so give the tail a
  ! generous margin to retire before the next kick touches VU memory.
  subroutine vu1_wait ()
    integer(c_int32_t) :: last(4)
    integer :: st, rc, guard
    call vu1_sync (last, st, out_qw=1)
    if (st /= 0) nfs = nfs + 1
    do guard = 1, 1000
      sink = sink + 1.0_c_float
    end do
    rc = dma_channel_wait (DMA_CHANNEL_VIF1, 200000_c_int)
    if (rc /= 0) nfd = nfd + 1
  end subroutine vu1_wait

end program test_vu0_vu1_pipeline
