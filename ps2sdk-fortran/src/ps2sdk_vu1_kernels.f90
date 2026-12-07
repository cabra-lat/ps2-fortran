!! Reusable VU1 kernel runner: microcode from ps2sdk_vu1_ucode, data in
!! through VIF1, results read back from VU1 data memory by the EE.
module ps2sdk_vu1_kernels
  use, intrinsic :: iso_c_binding
  use ps2sdk_vu
  use ps2sdk_gs, only: DMA_TAG_CNT
  use ps2sdk_vu1_ucode, only: vu1_memcpy_ucode, vu1_memcpy_count
  implicit none
  private

  ! VU1 memories as seen from the EE (measured on hardware):
  ! micro memory at 0x11008000, data memory at 0x1100C000.
  integer(c_intptr_t), parameter :: VU1_DATA_EE = int(z'1100C000', c_intptr_t)

  integer, parameter :: PARAM_QW = 0      ! parameter block (qword 0)
  integer, parameter :: SRC_QW   = 1      ! source data starts after params
  integer, parameter :: MAX_NQ   = 500    ! fits src+dst in 16 KB
  integer, parameter :: GUARD_MAX = 200000000

  interface vu1_copy_qwords
    module procedure vu1_copy_qwords_i4, vu1_copy_qwords_r4
  end interface vu1_copy_qwords

  public :: vu1_copy_qwords

contains

  !! INTEGER(4) variant.
  subroutine vu1_copy_qwords_i4 (dst, src, nq, status)
    integer(c_int32_t), target, intent(out) :: dst(*)
    integer(c_int32_t), target, intent(in)  :: src(*)
    integer, intent(in) :: nq
    integer, intent(out), optional :: status

    call vu1_copy_core (dst, src, nq, status)
  end subroutine vu1_copy_qwords_i4

  !! REAL(4) variant (same qword copy, different element type).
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
      if (present(status)) then
        status = 0
        if (nq < 0) status = 1
      end if
    end if
  end subroutine vu1_copy_qwords_r4

  ! Shared qword copy core.
  ! STATUS: 0 ok, 1 bad NQ, 2 NQ too large, 3 DMA error, 4 kernel timeout.
  subroutine vu1_copy_core (dst, src, nq, status)
    integer(c_int32_t), intent(out) :: dst(*)
    integer(c_int32_t), intent(in)  :: src(*)
    integer, intent(in) :: nq
    integer, intent(out), optional :: status

    integer(c_int32_t), allocatable, target, save :: raw(:)
    integer(c_int32_t), pointer, save :: buf(:) => null()
    integer(c_int32_t), pointer, save :: vu1i(:) => null()
    integer(c_intptr_t) :: addr
    type(vu1_packet_t) :: pkt
    integer :: st, i, guard, dst_qw

    st = 0
    if (nq < 0) then
      st = 1
    else if (nq > MAX_NQ) then
      st = 2
    else if (nq > 0) then
      if (.not. allocated(raw)) allocate(raw(4 * (MAX_NQ + 1) + 4))
      if (.not. associated(buf)) then
        ! Align the DMA source to 16 bytes (VIF1 REF needs qword alignment).
        addr = iand(transfer(c_loc(raw(1)), 0_c_intptr_t) + 15_c_intptr_t, &
                    not(15_c_intptr_t))
        call c_f_pointer(transfer(addr, c_null_ptr), buf, [4 * (MAX_NQ + 1)])
      end if
      if (.not. associated(vu1i)) then
        call c_f_pointer(transfer(VU1_DATA_EE, c_null_ptr), vu1i, [4096])
      end if

      dst_qw = SRC_QW + nq
      buf(1) = nq
      buf(2) = SRC_QW
      buf(3) = dst_qw
      buf(4) = 0
      do i = 1, 4 * nq
        buf(4 + i) = src(i)
      end do

      ! Sentinel so the EE can tell when the microprogram has run.
      do i = 0, 4 * nq - 1
        vu1i(dst_qw * 4 + 1 + i) = -12345
      end do

      call ps2_vu1_init ()
      call ps2_vu1_upload_microcode (vu1_memcpy_ucode, 0)
      call ps2_vu1_pkt_init (pkt, nq + 16)
      call ps2_vu1_pkt_add_tag (pkt, DMA_TAG_CNT, 0, c_null_ptr, &
                                vif1_flushe(), vif1_nop())
      call ps2_vu1_pkt_add_unpack_ref (pkt, PARAM_QW, c_loc(buf(1)), nq + 1, &
                                       dbl_buf=.false.)
      call ps2_vu1_pkt_add_mscal (pkt, addr=0, do_flush=.true.)
      call ps2_vu1_pkt_send (pkt, wait_done=.true., timeout=10000000, &
                            status=st)
      call ps2_vu1_pkt_free (pkt)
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
          do i = 1, 4 * nq
            dst(i) = vu1i(dst_qw * 4 + i)
          end do
        end if
      end if
    end if

    if (present(status)) status = st
  end subroutine vu1_copy_core

end module ps2sdk_vu1_kernels
