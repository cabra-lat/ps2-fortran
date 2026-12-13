!! Reusable VU1 kernel runner: microcode from ps2sdk_vu1_ucode(_add/_dot),
!! data in through VIF1, results read back from VU1 data memory by the EE.
module ps2sdk_vu1_kernels
  use, intrinsic :: iso_c_binding
  use ps2sdk_vu
  use ps2sdk_gs, only: DMA_TAG_CNT
  use ps2sdk_vu1_ucode, only: vu1_memcpy_ucode, vu1_memcpy_count
  use ps2sdk_vu1_ucode_add, only: vu1_add_ucode, vu1_add_count
  use ps2sdk_vu1_ucode_dot, only: vu1_dot_ucode, vu1_dot_count
  use ps2sdk_vu1_ucode_mul, only: vu1_mul_ucode, vu1_mul_count
  use ps2sdk_vu1_ucode_scale, only: vu1_scale_ucode, vu1_scale_count
  implicit none
  private

  ! VU1 memories as seen from the EE (measured on hardware):
  ! micro memory at 0x11008000, data memory at 0x1100C000.
  integer(c_intptr_t), parameter :: VU1_DATA_EE = int(z'1100C000', c_intptr_t)

  ! Both input blocks plus output must fit in 16 KB of VU1 data memory.
  integer, parameter :: MAX_NQ    = 500

  ! State shared between vu1_submit and vu1_sync.
  integer(c_int32_t), allocatable, target, save :: s_raw(:)
  integer(c_int32_t), pointer, save :: s_buf(:) => null()
  integer(c_int32_t), pointer, save :: s_vu1i(:) => null()
  ! Per-call overhead is dominated by DMA setup, so the microcode is
  ! uploaded only when it changes and the DMA packet is reused.
  integer(c_int64_t), allocatable, save :: s_last_ucode(:)
  type(vu1_packet_t), save, target :: s_pkt
  logical, save :: s_vu1_ready = .false.
  logical, save :: s_pkt_ready = .false.
  integer, save :: s_dst_qw = 0, s_noq = 0
  ! Bounded sentinel poll (~0.3 s at ~100 cycles per guard): a stuck kernel
  ! must never leave the EE spinning forever.
  integer, parameter :: GUARD_MAX = 1000000

  interface vu1_copy_qwords
    module procedure vu1_copy_qwords_i4, vu1_copy_qwords_r4
  end interface
  interface vu1_add_qwords
    module procedure vu1_add_qwords_i4, vu1_add_qwords_r4
  end interface
  interface vu1_mul_qwords
    module procedure vu1_mul_qwords_i4, vu1_mul_qwords_r4
  end interface
  interface vu1_scale_qwords
    module procedure vu1_scale_qwords_i4, vu1_scale_qwords_r4
  end interface
  public :: vu1_copy_qwords, vu1_add_qwords, vu1_mul_qwords, &
            vu1_scale_qwords, vu1_dot, vu1_exec, vu1_submit, vu1_sync

contains

  !! DST = SRC copied through VU1 (NQ qwords).
  subroutine vu1_copy_qwords_i4 (dst, src, nq, status)
    integer(c_int32_t), target, intent(out) :: dst(*)
    integer(c_int32_t), target, intent(in)  :: src(*)
    integer, intent(in) :: nq
    integer, intent(out), optional :: status

    call vu1_copy_core (dst, src, nq, status)
  end subroutine vu1_copy_qwords_i4

  !! REAL(4) variant.
  subroutine vu1_copy_qwords_r4 (dst, src, nq, status)
    real(c_float), target, intent(out) :: dst(*)
    real(c_float), target, intent(in)  :: src(*)
    integer, intent(in) :: nq
    integer, intent(out), optional :: status
    integer(c_int32_t), pointer :: d(:), s(:)

    if (nq > 0) then
      call c_f_pointer (c_loc (dst(1)), d, [4 * nq])
      call c_f_pointer (c_loc (src(1)), s, [4 * nq])
      call vu1_copy_core (d, s, nq, status)
    else
      if (present(status)) status = merge (1, 0, nq < 0)
    end if
  end subroutine vu1_copy_qwords_r4

  !! DST = A + B through VU1 (NQ qwords).
  subroutine vu1_add_qwords_i4 (dst, a, b, nq, status)
    integer(c_int32_t), target, intent(out) :: dst(*)
    integer(c_int32_t), target, intent(in)  :: a(*), b(*)
    integer, intent(in) :: nq
    integer, intent(out), optional :: status

    call vu1_add_core (dst, a, b, nq, status)
  end subroutine vu1_add_qwords_i4

  !! REAL(4) variant.
  subroutine vu1_add_qwords_r4 (dst, a, b, nq, status)
    real(c_float), target, intent(out) :: dst(*)
    real(c_float), target, intent(in)  :: a(*), b(*)
    integer, intent(in) :: nq
    integer, intent(out), optional :: status
    integer(c_int32_t), pointer :: d(:), pa(:), pb(:)

    if (nq > 0) then
      call c_f_pointer (c_loc (dst(1)), d, [4 * nq])
      call c_f_pointer (c_loc (a(1)), pa, [4 * nq])
      call c_f_pointer (c_loc (b(1)), pb, [4 * nq])
      call vu1_add_core (d, pa, pb, nq, status)
    else
      if (present(status)) status = merge (1, 0, nq < 0)
    end if
  end subroutine vu1_add_qwords_r4

  !! DST = A * B through VU1 (NQ qwords).
  subroutine vu1_mul_qwords_i4 (dst, a, b, nq, status)
    integer(c_int32_t), target, intent(out) :: dst(*)
    integer(c_int32_t), target, intent(in)  :: a(*), b(*)
    integer, intent(in) :: nq
    integer, intent(out), optional :: status

    call vu1_mul_core (dst, a, b, nq, status)
  end subroutine vu1_mul_qwords_i4

  !! REAL(4) variant.
  subroutine vu1_mul_qwords_r4 (dst, a, b, nq, status)
    real(c_float), target, intent(out) :: dst(*)
    real(c_float), target, intent(in)  :: a(*), b(*)
    integer, intent(in) :: nq
    integer, intent(out), optional :: status
    integer(c_int32_t), pointer :: d(:), pa(:), pb(:)

    if (nq > 0) then
      call c_f_pointer (c_loc (dst(1)), d, [4 * nq])
      call c_f_pointer (c_loc (a(1)), pa, [4 * nq])
      call c_f_pointer (c_loc (b(1)), pb, [4 * nq])
      call vu1_mul_core (d, pa, pb, nq, status)
    else
      if (present(status)) status = merge (1, 0, nq < 0)
    end if
  end subroutine vu1_mul_qwords_r4

  !! DST = SRC * S through VU1 (NQ qwords).
  subroutine vu1_scale_qwords_i4 (dst, src, s, nq, status)
    integer(c_int32_t), target, intent(out) :: dst(*)
    integer(c_int32_t), target, intent(in)  :: src(*)
    integer(c_int32_t), intent(in) :: s
    integer, intent(in) :: nq
    integer, intent(out), optional :: status

    call vu1_scale_core (dst, src, s, nq, status)
  end subroutine vu1_scale_qwords_i4

  !! REAL(4) variant.
  subroutine vu1_scale_qwords_r4 (dst, src, s, nq, status)
    real(c_float), target, intent(out) :: dst(*)
    real(c_float), target, intent(in)  :: src(*)
    real(c_float), intent(in) :: s
    integer, intent(in) :: nq
    integer, intent(out), optional :: status
    integer(c_int32_t), pointer :: d(:), ps(:)

    if (nq > 0) then
      call c_f_pointer (c_loc (dst(1)), d, [4 * nq])
      call c_f_pointer (c_loc (src(1)), ps, [4 * nq])
      call vu1_scale_core (d, ps, transfer (s, 0_c_int32_t), nq, status)
    else
      if (present(status)) status = merge (1, 0, nq < 0)
    end if
  end subroutine vu1_scale_qwords_r4

  !! Dot product of A and B (NQ qwords each), computed on VU1.
  real(c_float) function vu1_dot (a, b, nq)
    real(c_float), target, intent(in) :: a(*), b(*)
    integer, intent(in) :: nq

    integer, parameter :: CHUNK = 400
    real(c_float) :: part
    integer :: done, ch, st

    vu1_dot = 0.0_c_float
    done = 0
    do while (done < nq)
      ch = min (nq - done, CHUNK)
      call vu1_dot_chunk (a(4 * done + 1), b(4 * done + 1), ch, part, st)
      if (st /= 0) exit
      vu1_dot = vu1_dot + part
      done = done + ch
    end do
  end function vu1_dot

  subroutine vu1_copy_core (dst, src, nq, status)
    integer(c_int32_t), intent(out) :: dst(*)
    integer(c_int32_t), intent(in)  :: src(*)
    integer, intent(in) :: nq
    integer, intent(out), optional :: status
    integer(c_int32_t) :: params(4)

    params = [nq, 1, 1 + nq, 0]
    call vu1_exec (vu1_memcpy_ucode, params, 1 + nq, 1 + nq, &
                   src, nq=nq, dst=dst, status=status)
  end subroutine vu1_copy_core

  subroutine vu1_add_core (dst, a, b, nq, status)
    integer(c_int32_t), intent(out) :: dst(*)
    integer(c_int32_t), intent(in)  :: a(*), b(*)
    integer, intent(in) :: nq
    integer, intent(out), optional :: status
    integer(c_int32_t) :: params(4)

    params = [nq, 1, 1 + nq, 1 + 2 * nq]
    call vu1_exec (vu1_add_ucode, params, 1 + 2 * nq, 1 + 2 * nq, &
                   a, in1=b, nq=nq, dst=dst, status=status)
  end subroutine vu1_add_core

  subroutine vu1_mul_core (dst, a, b, nq, status)
    integer(c_int32_t), intent(out) :: dst(*)
    integer(c_int32_t), intent(in)  :: a(*), b(*)
    integer, intent(in) :: nq
    integer, intent(out), optional :: status
    integer(c_int32_t) :: params(4)

    params = [nq, 1, 1 + nq, 1 + 2 * nq]
    call vu1_exec (vu1_mul_ucode, params, 1 + 2 * nq, 1 + 2 * nq, &
                   a, in1=b, nq=nq, dst=dst, status=status)
  end subroutine vu1_mul_core

  subroutine vu1_scale_core (dst, src, s, nq, status)
    integer(c_int32_t), intent(out) :: dst(*)
    integer(c_int32_t), intent(in)  :: src(*)
    integer(c_int32_t), intent(in)  :: s
    integer, intent(in) :: nq
    integer, intent(out), optional :: status
    integer(c_int32_t) :: params(4)

    params = [nq, 1, 1 + nq, s]
    call vu1_exec (vu1_scale_ucode, params, 1 + nq, 1 + nq, &
                   src, nq=nq, dst=dst, status=status)
  end subroutine vu1_scale_core

  subroutine vu1_dot_chunk (a, b, nq, res, status)
    real(c_float), target, intent(in) :: a(*), b(*)
    integer, intent(in) :: nq
    real(c_float), intent(out) :: res
    integer, intent(out) :: status
    integer(c_int32_t), pointer :: pa(:), pb(:)
    integer(c_int32_t) :: params(4), out(4)

    call c_f_pointer (c_loc (a(1)), pa, [4 * nq])
    call c_f_pointer (c_loc (b(1)), pb, [4 * nq])
    params = [nq, 1, 1 + nq, 1 + 2 * nq]
    call vu1_exec (vu1_dot_ucode, params, 1 + 2 * nq, 1 + 2 * nq, &
                   pa, in1=pb, nq=nq, dst=out, status=status, out_qw=1)
    res = transfer (out(1), 1.0_c_float)
  end subroutine vu1_dot_chunk

  ! Upload UCODE, DMA params + inputs into VU1 memory, run it, and read the
  ! output qwords back.  STATUS: 0 ok, 1 bad NQ, 2 NQ too large, 3 DMA error,
  ! 4 kernel timeout.
  !! Start a VU1 kernel asynchronously: upload the microcode if needed,
  !! copy PARAMS/IN0/IN1 to VU1 data memory and send the packet.  Do EE
  !! or VU0 work, then call vu1_sync.  WAIT_DONE controls whether the VIF
  !! packet must be consumed before returning; on real hardware the VIF
  !! only completes when the VU stops, so overlap needs WAIT_DONE=.false.
  subroutine vu1_submit (ucode, params, n_in_qw, dst_qw, in0, in1, &
                         nq, wait_done, status, dbl_buf)
    integer(c_int64_t), intent(in) :: ucode(:)
    integer(c_int32_t), intent(in) :: params(4)
    integer, intent(in) :: n_in_qw, dst_qw
    integer(c_int32_t), intent(in) :: in0(*)
    integer(c_int32_t), intent(in), optional :: in1(*)
    integer, intent(in) :: nq
    logical, intent(in), optional :: wait_done, dbl_buf
    integer, intent(out), optional :: status

    integer(c_intptr_t) :: addr
    logical :: changed, do_wait, do_dbl
    integer :: st, i, int_qw

    st = 0
    do_wait = .true.
    if (present(wait_done)) do_wait = wait_done
    do_dbl = .false.
    if (present(dbl_buf)) do_dbl = dbl_buf
    s_dst_qw = dst_qw
    s_noq = nq
    if (nq < 0) then
      st = 1
    else if (nq > MAX_NQ) then
      st = 2
    else if (nq > 0) then
      if (.not. allocated(s_raw)) allocate(s_raw(4 + 8 * MAX_NQ + 8))
      if (.not. associated(s_buf)) then
        ! Align the DMA source to 16 bytes (VIF1 REF needs qword alignment).
        addr = iand(transfer(c_loc(s_raw(1)), 0_c_intptr_t) + 15_c_intptr_t, &
                    not(15_c_intptr_t))
        call c_f_pointer(transfer(addr, c_null_ptr), s_buf, [4 + 8 * MAX_NQ])
      end if
      if (.not. associated(s_vu1i)) then
        call c_f_pointer(transfer(VU1_DATA_EE, c_null_ptr), s_vu1i, [4096])
      end if

      s_buf(1:4) = params
      if (present(in1)) then
        int_qw = n_in_qw - 1 - nq
        s_buf(5:4 + 4 * int_qw) = in0(1:4 * int_qw)
        s_buf(5 + 4 * int_qw:4 + 4 * nq + 4 * int_qw) = in1(1:4 * nq)
      else
        s_buf(5:4 + 4 * (n_in_qw - 1)) = in0(1:4 * (n_in_qw - 1))
      end if

      ! Sentinel so the EE can tell when the microprogram has run.
      do i = 0, 4 * s_noq - 1
        s_vu1i(s_dst_qw * 4 + 1 + i) = -12345
      end do

      if (.not. s_vu1_ready) then
        call ps2_vu1_init ()
        s_vu1_ready = .true.
      end if
      changed = .true.
      if (allocated (s_last_ucode)) then
        if (size (s_last_ucode) == size (ucode)) &
          changed = any (s_last_ucode /= ucode)
      end if
      if (changed) then
        call ps2_vu1_upload_microcode (ucode, 0)
        s_last_ucode = ucode
      end if
      if (s_pkt_ready) then
        if (s_pkt%max_words < (n_in_qw + 16) * 4) s_pkt_ready = .false.
      end if
      if (.not. s_pkt_ready) then
        call ps2_vu1_pkt_init (s_pkt, n_in_qw + 16)
        s_pkt_ready = .true.
      else
        call ps2_vu1_pkt_reset (s_pkt)
      end if
      call ps2_vu1_pkt_add_tag (s_pkt, DMA_TAG_CNT, 0, c_null_ptr, &
                               vif1_flushe(), vif1_nop())
      call ps2_vu1_pkt_add_unpack_ref (s_pkt, 0, c_loc(s_buf(1)), n_in_qw, &
                                      dbl_buf=do_dbl)
      call ps2_vu1_pkt_add_mscal (s_pkt, addr=0, do_flush=.true.)
      call ps2_vu1_pkt_send (s_pkt, wait_done=do_wait, timeout=10000000, &
                            status=st)
      if (st /= 0) st = 3
    end if

    if (present(status)) status = st
  end subroutine vu1_submit

  !! Wait for the kernel started by vu1_submit and read DST_QW qwords of
  !! its results (OUT_QW overrides the count).
  subroutine vu1_sync (dst, status, out_qw)
    integer(c_int32_t), intent(out) :: dst(*)
    integer, intent(out), optional :: status
    integer, intent(in), optional :: out_qw

    integer :: st, i, guard, noq, pause, spin

    st = 0
    noq = s_noq
    if (present(out_qw)) noq = out_qw
    ! Back off between reads: hammering VU1 data memory starves the VU's
    ! own writes to it.
    guard = 0
    spin = 0
    do while (s_vu1i(s_dst_qw * 4 + 1) == -12345 .and. guard < GUARD_MAX)
      do pause = 1, 32
        spin = spin + pause
      end do
      guard = guard + 1
    end do
    if (guard >= GUARD_MAX) then
      st = 4
    else
      do i = 1, 4 * noq
        dst(i) = s_vu1i(s_dst_qw * 4 + i)
      end do
    end if
    if (present(status)) status = st
  end subroutine vu1_sync

  !! Run a VU1 kernel to completion: vu1_submit followed by vu1_sync.
  subroutine vu1_exec (ucode, params, n_in_qw, dst_qw, in0, in1, &
                       nq, dst, status, out_qw, dbl_buf)
    integer(c_int64_t), intent(in) :: ucode(:)
    integer(c_int32_t), intent(in) :: params(4)
    integer, intent(in) :: n_in_qw, dst_qw
    integer(c_int32_t), intent(in) :: in0(*)
    integer(c_int32_t), intent(in), optional :: in1(*)
    integer, intent(in) :: nq
    integer(c_int32_t), intent(out) :: dst(*)
    integer, intent(out), optional :: status
    integer, intent(in), optional :: out_qw
    logical, intent(in), optional :: dbl_buf

    integer :: st

    call vu1_submit (ucode, params, n_in_qw, dst_qw, in0, in1, nq, &
                     status=st, dbl_buf=dbl_buf)
    if (st == 0) call vu1_sync (dst, st, out_qw)
    if (present(status)) status = st
  end subroutine vu1_exec


end module ps2sdk_vu1_kernels
