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
  integer, parameter :: GUARD_MAX = 200000000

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
            vu1_scale_qwords, vu1_dot, vu1_exec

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
  subroutine vu1_exec (ucode, params, n_in_qw, dst_qw, in0, in1, &
                       nq, dst, status, out_qw)
    integer(c_int64_t), intent(in) :: ucode(:)
    integer(c_int32_t), intent(in) :: params(4)
    integer, intent(in) :: n_in_qw, dst_qw
    integer(c_int32_t), intent(in) :: in0(*)
    integer(c_int32_t), intent(in), optional :: in1(*)
    integer, intent(in) :: nq
    integer(c_int32_t), intent(out) :: dst(*)
    integer, intent(out), optional :: status
    integer, intent(in), optional :: out_qw

    integer(c_int32_t), allocatable, target, save :: raw(:)
    integer(c_int32_t), pointer, save :: buf(:) => null()
    integer(c_int32_t), pointer, save :: vu1i(:) => null()
    ! Per-call overhead is dominated by DMA setup, so the microcode is
    ! uploaded only when it changes and the DMA packet is reused.
    integer(c_int64_t), allocatable, save :: last_ucode(:)
    type(vu1_packet_t), save, target :: pkt
    logical, save :: vu1_ready = .false.
    logical, save :: pkt_ready = .false.
    logical :: changed
    integer(c_intptr_t) :: addr
    integer :: st, i, guard, noq, int_qw

    st = 0
    noq = nq
    if (present(out_qw)) noq = out_qw
    if (nq < 0) then
      st = 1
    else if (nq > MAX_NQ) then
      st = 2
    else if (nq > 0) then
      if (.not. allocated(raw)) allocate(raw(4 + 8 * MAX_NQ + 8))
      if (.not. associated(buf)) then
        ! Align the DMA source to 16 bytes (VIF1 REF needs qword alignment).
        addr = iand(transfer(c_loc(raw(1)), 0_c_intptr_t) + 15_c_intptr_t, &
                    not(15_c_intptr_t))
        call c_f_pointer(transfer(addr, c_null_ptr), buf, [4 + 8 * MAX_NQ])
      end if
      if (.not. associated(vu1i)) then
        call c_f_pointer(transfer(VU1_DATA_EE, c_null_ptr), vu1i, [4096])
      end if

      buf(1:4) = params
      if (present(in1)) then
        int_qw = n_in_qw - 1 - nq
        buf(5:4 + 4 * int_qw) = in0(1:4 * int_qw)
        buf(5 + 4 * int_qw:4 + 4 * nq + 4 * int_qw) = in1(1:4 * nq)
      else
        buf(5:4 + 4 * (n_in_qw - 1)) = in0(1:4 * (n_in_qw - 1))
      end if

      ! Sentinel so the EE can tell when the microprogram has run.
      do i = 0, 4 * noq - 1
        vu1i(dst_qw * 4 + 1 + i) = -12345
      end do

      if (.not. vu1_ready) then
        call ps2_vu1_init ()
        vu1_ready = .true.
      end if
      changed = .true.
      if (allocated (last_ucode)) then
        if (size (last_ucode) == size (ucode)) &
          changed = any (last_ucode /= ucode)
      end if
      if (changed) then
        call ps2_vu1_upload_microcode (ucode, 0)
        last_ucode = ucode
      end if
      if (pkt_ready) then
        if (pkt%max_words < (n_in_qw + 16) * 4) pkt_ready = .false.
      end if
      if (.not. pkt_ready) then
        call ps2_vu1_pkt_init (pkt, n_in_qw + 16)
        pkt_ready = .true.
      else
        call ps2_vu1_pkt_reset (pkt)
      end if
      call ps2_vu1_pkt_add_tag (pkt, DMA_TAG_CNT, 0, c_null_ptr, &
                                vif1_flushe(), vif1_nop())
      call ps2_vu1_pkt_add_unpack_ref (pkt, 0, c_loc(buf(1)), n_in_qw, &
                                       dbl_buf=.false.)
      call ps2_vu1_pkt_add_mscal (pkt, addr=0, do_flush=.true.)
      call ps2_vu1_pkt_send (pkt, wait_done=.true., timeout=10000000, &
                            status=st)
      if (st /= 0) then
        st = 3
      else
        guard = 0
        do while (vu1i(dst_qw * 4 + 1) == -12345 .and. guard < GUARD_MAX)
          guard = guard + 1
        end do
        if (guard >= GUARD_MAX) then
          st = 4
        else
          do i = 1, 4 * noq
            dst(i) = vu1i(dst_qw * 4 + i)
          end do
        end if
      end if
    end if

    if (present(status)) status = st
  end subroutine vu1_exec


end module ps2sdk_vu1_kernels
