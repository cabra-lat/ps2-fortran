! Runs a tiny hand-written VU1 microprogram from pure Fortran:
! VIF1 DMA in -> microcode copies qwords inside VU1 memory -> EE reads back.
program test_vu1_kernel
  use, intrinsic :: iso_c_binding
  use ps2sdk_vu
  use ps2sdk_gs, only: DMA_TAG_CNT
  use vu1_memcpy_mod
  use ps2_test_io
  implicit none

  integer, parameter :: NQ = 4          ! qwords copied by the kernel
  integer, parameter :: SRC_QW = 1      ! VU1 source address (after params)
  integer, parameter :: DST_QW = 24     ! VU1 destination address
  integer, parameter :: GUARD_MAX = 200000000

  ! VU1 memories as seen from the EE (measured on hardware):
  ! micro memory at 0x11008000, data memory at 0x1100C000.
  integer(c_intptr_t), parameter :: VU1_DATA_EE = int(z'1100C000', c_intptr_t)
  integer(c_intptr_t), parameter :: VU1_CODE_EE = int(z'11008000', c_intptr_t)

  integer(c_int32_t), target, save :: inbuf_raw(4 * 8)
  integer(c_int32_t), pointer :: inbuf(:)
  integer(c_intptr_t) :: inbuf_addr
  integer(c_int32_t), pointer :: vu1i(:)
  integer(c_int64_t), pointer :: vu1code(:)
  type(c_ptr) :: vp
  type(vu1_packet_t) :: pkt
  integer :: status, i, guard, failures
  character(len=64) :: line_fmt

  failures = 0

  ! Align the DMA source to 16 bytes (VIF1 REF requires qword alignment).
  inbuf_addr = iand(transfer(c_loc(inbuf_raw(1)), 0_c_intptr_t) + 15_c_intptr_t, &
                    not(15_c_intptr_t))
  call c_f_pointer(transfer(inbuf_addr, c_null_ptr), inbuf, [4 * 7])

  ! 7 qwords: [count src dst pad][4 data qwords]
  inbuf(1) = int(NQ, c_int32_t)
  inbuf(2) = int(SRC_QW, c_int32_t)
  inbuf(3) = int(DST_QW, c_int32_t)
  inbuf(4) = 0
  do i = 1, 4 * NQ
    inbuf(4 + i) = transfer(real(i, c_float) * 1.5_c_float, 0_c_int32_t)
  end do

  vp = transfer(VU1_DATA_EE, c_null_ptr)
  call c_f_pointer(vp, vu1i, [4096])
  call c_f_pointer(transfer(VU1_CODE_EE, c_null_ptr), vu1code, [1024])

  call check_bool("dma_source_aligned", &
       iand(transfer(c_loc(inbuf(1)), 0_c_intptr_t), 15_c_intptr_t) == 0, failures)

  ! Sentinel so we can tell when the microprogram has run.
  do i = 0, 4 * NQ - 1
    vu1i(DST_QW * 4 + 1 + i) = -12345
  end do
  call check_bool("vu1_mem_rw", vu1i(DST_QW * 4 + 1) == -12345, failures)

  call ps2_vu1_init()
  call ps2_vu1_upload_microcode(vu1_memcpy_ucode, 0)
  call check_bool("ucode_uploaded", &
       all(vu1code(1:vu1_memcpy_count) == vu1_memcpy_ucode), failures)

  call ps2_vu1_pkt_init(pkt, 64)
  call ps2_vu1_pkt_add_tag(pkt, DMA_TAG_CNT, 0, c_null_ptr, &
                           vif1_flushe(), vif1_nop())
  call ps2_vu1_pkt_add_unpack_ref(pkt, 0, c_loc(inbuf(1)), 7, dbl_buf=.false.)
  call ps2_vu1_pkt_add_mscal(pkt, addr=0, do_flush=.true.)
  call ps2_vu1_pkt_send(pkt, wait_done=.true., timeout=10000000, status=status)
  call ps2_vu1_pkt_free(pkt)
  call check_bool("dma_send", status == 0, failures)
  call check_bool("unpack_arrived", all(vu1i(1:28) == inbuf(1:28)), failures)

  guard = 0
  do while (vu1i(DST_QW * 4 + 1) /= inbuf(5) .and. guard < GUARD_MAX)
    guard = guard + 1
  end do
  call check_bool("kernel_ran", guard < GUARD_MAX, failures)
  call check_bool("param_count", vu1i(16 * 4 + 1) == NQ, failures)
  call check_bool("param_src", vu1i(17 * 4 + 1) == SRC_QW, failures)
  call check_bool("param_dst", vu1i(18 * 4 + 1) == DST_QW, failures)
  call check_bool("kernel_copied", &
       all(vu1i(DST_QW * 4 + 1:DST_QW * 4 + 4 * NQ) == inbuf(5:4 + 4 * NQ)), failures)

  write(line_fmt, '(A,I0)') "SUMMARY failures=", failures
  call out_line(trim(line_fmt))
  call out_line("__PS2_DONE__ 0")
  if (failures /= 0) stop 1
  stop 0
end program test_vu1_kernel
