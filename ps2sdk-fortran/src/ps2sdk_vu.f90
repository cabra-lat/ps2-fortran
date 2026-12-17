!! Pure Fortran VIF1 DMA packet builder and VU1 microcode/double-buffer helpers.
module ps2sdk_vu
  use, intrinsic :: iso_c_binding
  use ps2sdk_kernel, only: FlushCache, WRITEBACK_DCACHE
  use ps2sdk_gs, only: DMA_CHANNEL_VIF1, DMA_TAG_CNT, DMA_TAG_REF, DMA_TAG_REFE, DMA_TAG_END, &
                       dma_channel_initialize, dma_channel_fast_waits, &
                       dma_channel_send_chain, dma_channel_wait
  implicit none
  private

  ! DMA flags (dma.h)
  integer(c_int), parameter, public :: DMA_FLAG_TRANSFERTAG   = 1_c_int
  integer(c_int), parameter, public :: DMA_FLAG_INTERRUPTSAFE = 2_c_int

  ! VIF opcodes (packet2_types.h)
  integer(c_int), parameter, public :: VIF_NOP      = 0_c_int
  integer(c_int), parameter, public :: VIF_STCYCL   = 1_c_int
  integer(c_int), parameter, public :: VIF_OFFSET   = 2_c_int
  integer(c_int), parameter, public :: VIF_BASE     = 3_c_int
  integer(c_int), parameter, public :: VIF_ITOP     = 4_c_int
  integer(c_int), parameter, public :: VIF_STMOD    = 5_c_int
  integer(c_int), parameter, public :: VIF_MSKPATH3 = 6_c_int
  integer(c_int), parameter, public :: VIF_MARK     = 7_c_int
  integer(c_int), parameter, public :: VIF_FLUSHE   = 16_c_int
  integer(c_int), parameter, public :: VIF_FLUSH    = 17_c_int
  integer(c_int), parameter, public :: VIF_FLUSHA   = 19_c_int
  integer(c_int), parameter, public :: VIF_MSCAL    = 20_c_int
  integer(c_int), parameter, public :: VIF_MSCALF   = 21_c_int
  integer(c_int), parameter, public :: VIF_MSCNT    = 23_c_int
  integer(c_int), parameter, public :: VIF_STMASK   = 32_c_int
  integer(c_int), parameter, public :: VIF_STROW    = 48_c_int
  integer(c_int), parameter, public :: VIF_STCOL    = 49_c_int
  integer(c_int), parameter, public :: VIF_MPG      = 74_c_int
  integer(c_int), parameter, public :: VIF_DIRECT   = 80_c_int
  integer(c_int), parameter, public :: VIF_DIRECTHL = 81_c_int
  integer(c_int), parameter, public :: VIF_UNPACK_BASE = int(z'60', c_int)

  ! VIF UNPACK formats (packet2_types.h)
  integer(c_int), parameter, public :: UNPACK_S_32  = int(z'00', c_int)
  integer(c_int), parameter, public :: UNPACK_S_16  = int(z'01', c_int)
  integer(c_int), parameter, public :: UNPACK_S_8   = int(z'02', c_int)
  integer(c_int), parameter, public :: UNPACK_V2_32 = int(z'04', c_int)
  integer(c_int), parameter, public :: UNPACK_V2_16 = int(z'05', c_int)
  integer(c_int), parameter, public :: UNPACK_V2_8  = int(z'06', c_int)
  integer(c_int), parameter, public :: UNPACK_V3_32 = int(z'08', c_int)
  integer(c_int), parameter, public :: UNPACK_V3_16 = int(z'09', c_int)
  integer(c_int), parameter, public :: UNPACK_V3_8  = int(z'0A', c_int)
  integer(c_int), parameter, public :: UNPACK_V4_32 = int(z'0C', c_int)
  integer(c_int), parameter, public :: UNPACK_V4_16 = int(z'0D', c_int)
  integer(c_int), parameter, public :: UNPACK_V4_8  = int(z'0E', c_int)
  integer(c_int), parameter, public :: UNPACK_V4_5  = int(z'0F', c_int)

  type, public :: vu1_packet_t
    integer(c_int32_t), allocatable :: raw(:)
    integer(c_int32_t), contiguous, pointer :: words(:) => null()
    type(c_ptr) :: base_ptr = c_null_ptr
    integer :: max_words = 0
    integer :: pos = 0
    integer :: open_tag_word = 0
  end type vu1_packet_t

  type(vu1_packet_t), save, target :: s_scratch_pkt

  public :: vif1_code, vif1_nop, vif1_stcycl, vif1_offset, vif1_base, vif1_itop, vif1_stmod
  public :: vif1_flushe, vif1_flush, vif1_flusha, vif1_mscal, vif1_mscalf, vif1_mscnt
  public :: vif1_mpg, vif1_direct, vif1_unpack
  public :: ps2_vu1_init, ps2_vu1_wait, ps2_vu1_flush, ps2_vu1_upload_microcode, ps2_vu1_init_double_buffer
  public :: ps2_vu1_kick_batch, ps2_vu1_stat, ps2_vu1_force_break, ps2_vu1_reset
  public :: ps2_vu1_end_irq_init, ps2_vu1_end_count, ps2_vu1_end_clear
  public :: ps2_vu1_pkt_init, ps2_vu1_pkt_reset, ps2_vu1_pkt_free, ps2_vu1_pkt_qwords
  public :: ps2_vu1_pkt_add_tag, ps2_vu1_pkt_open_cnt, ps2_vu1_pkt_close_cnt
  public :: ps2_vu1_pkt_push_i32, ps2_vu1_pkt_push_f32, ps2_vu1_pkt_push_i64, ps2_vu1_pkt_pad128
  public :: ps2_vu1_pkt_add_unpack_ref, ps2_vu1_pkt_add_mscal, ps2_vu1_pkt_add_mscnt, ps2_vu1_pkt_add_flush
  public :: ps2_vu1_pkt_send

  interface
    integer(c_int32_t) function ps2_vu1_stat () bind(C, name="ps2_vu1_stat")
      import :: c_int32_t
    end function ps2_vu1_stat

    integer(c_int32_t) function ps2_vu1_force_break () bind(C, name="ps2_vu1_force_break")
      import :: c_int32_t
    end function ps2_vu1_force_break

    integer(c_int32_t) function ps2_vu1_reset () bind(C, name="ps2_vu1_reset")
      import :: c_int32_t
    end function ps2_vu1_reset

    integer(c_int32_t) function ps2_vu1_irq_init () bind(C, name="ps2_vu1_irq_init")
      import :: c_int32_t
    end function ps2_vu1_irq_init

    subroutine ps2_vu1_irq_clear () bind(C, name="ps2_vu1_irq_clear")
    end subroutine ps2_vu1_irq_clear

    integer(c_int32_t) function ps2_vu1_irq_pending () bind(C, name="ps2_vu1_irq_pending")
      import :: c_int32_t
    end function ps2_vu1_irq_pending

    integer(c_int32_t) function ps2_vu1_end_irq_init () bind(C, name="ps2_vu1_end_irq_init")
      import :: c_int32_t
    end function ps2_vu1_end_irq_init

    integer(c_int32_t) function ps2_vu1_end_count () bind(C, name="ps2_vu1_end_count")
      import :: c_int32_t
    end function ps2_vu1_end_count

    subroutine ps2_vu1_end_clear () bind(C, name="ps2_vu1_end_clear")
    end subroutine ps2_vu1_end_clear
  end interface

contains

  pure integer(c_int32_t) function vif1_code(imm, num, cmd, irq) result(w)
    integer, intent(in) :: imm, num, cmd
    logical, intent(in), optional :: irq
    integer(c_int32_t) :: irq_bit
    irq_bit = 0_c_int32_t
    if (present(irq)) then
      if (irq) irq_bit = ishft(1_c_int32_t, 31)
    end if
    w = ior(ior(int(iand(imm, 65535), c_int32_t), ishft(int(iand(num, 255), c_int32_t), 16)), &
            ior(ishft(int(iand(cmd, 127), c_int32_t), 24), irq_bit))
  end function vif1_code

  pure integer(c_int32_t) function vif1_nop(irq) result(w)
    logical, intent(in), optional :: irq
    w = vif1_code(0, 0, int(VIF_NOP), irq)
  end function vif1_nop

  pure integer(c_int32_t) function vif1_stcycl(wl, cl, irq) result(w)
    integer, intent(in) :: wl, cl
    logical, intent(in), optional :: irq
    w = vif1_code(ior(iand(cl, 255), ishft(iand(wl, 255), 8)), 0, int(VIF_STCYCL), irq)
  end function vif1_stcycl

  pure integer(c_int32_t) function vif1_offset(offset_qw, irq) result(w)
    integer, intent(in) :: offset_qw
    logical, intent(in), optional :: irq
    w = vif1_code(iand(offset_qw, 1023), 0, int(VIF_OFFSET), irq)
  end function vif1_offset

  pure integer(c_int32_t) function vif1_base(base_qw, irq) result(w)
    integer, intent(in) :: base_qw
    logical, intent(in), optional :: irq
    w = vif1_code(iand(base_qw, 1023), 0, int(VIF_BASE), irq)
  end function vif1_base

  pure integer(c_int32_t) function vif1_itop(itops, irq) result(w)
    integer, intent(in) :: itops
    logical, intent(in), optional :: irq
    w = vif1_code(iand(itops, 1023), 0, int(VIF_ITOP), irq)
  end function vif1_itop

  pure integer(c_int32_t) function vif1_stmod(mode, irq) result(w)
    integer, intent(in) :: mode
    logical, intent(in), optional :: irq
    w = vif1_code(iand(mode, 3), 0, int(VIF_STMOD), irq)
  end function vif1_stmod

  pure integer(c_int32_t) function vif1_flushe(irq) result(w)
    logical, intent(in), optional :: irq
    w = vif1_code(0, 0, int(VIF_FLUSHE), irq)
  end function vif1_flushe

  pure integer(c_int32_t) function vif1_flush(irq) result(w)
    logical, intent(in), optional :: irq
    w = vif1_code(0, 0, int(VIF_FLUSH), irq)
  end function vif1_flush

  pure integer(c_int32_t) function vif1_flusha(irq) result(w)
    logical, intent(in), optional :: irq
    w = vif1_code(0, 0, int(VIF_FLUSHA), irq)
  end function vif1_flusha

  pure integer(c_int32_t) function vif1_mscal(addr, irq) result(w)
    integer, intent(in) :: addr
    logical, intent(in), optional :: irq
    w = vif1_code(iand(addr, 65535), 0, int(VIF_MSCAL), irq)
  end function vif1_mscal

  pure integer(c_int32_t) function vif1_mscalf(addr, irq) result(w)
    integer, intent(in) :: addr
    logical, intent(in), optional :: irq
    w = vif1_code(iand(addr, 65535), 0, int(VIF_MSCALF), irq)
  end function vif1_mscalf

  pure integer(c_int32_t) function vif1_mscnt(irq) result(w)
    logical, intent(in), optional :: irq
    w = vif1_code(0, 0, int(VIF_MSCNT), irq)
  end function vif1_mscnt

  pure integer(c_int32_t) function vif1_mpg(num, addr, irq) result(w)
    integer, intent(in) :: num, addr
    logical, intent(in), optional :: irq
    integer :: n_enc
    n_enc = merge(0, iand(num, 255), num == 256)
    w = vif1_code(iand(addr, 65535), n_enc, int(VIF_MPG), irq)
  end function vif1_mpg

  pure integer(c_int32_t) function vif1_direct(qwc, irq) result(w)
    integer, intent(in) :: qwc
    logical, intent(in), optional :: irq
    w = vif1_code(iand(qwc, 65535), 0, int(VIF_DIRECT), irq)
  end function vif1_direct

  pure integer(c_int32_t) function vif1_unpack(mode, vu_addr, num, dbl_buf, masked, usigned, irq) result(w)
    integer, intent(in) :: mode, vu_addr, num
    logical, intent(in), optional :: dbl_buf, masked, usigned, irq
    integer :: imm, cmd, n_enc
    logical :: is_dbl, is_msk, is_usgn

    is_dbl  = .false.; if (present(dbl_buf)) is_dbl  = dbl_buf
    is_msk  = .false.; if (present(masked))  is_msk  = masked
    is_usgn = .true.;  if (present(usigned)) is_usgn = usigned

    imm = iand(vu_addr, 1023)
    if (is_usgn) imm = ior(imm, ishft(1, 14))
    if (is_dbl)  imm = ior(imm, ishft(1, 15))
    cmd = ior(int(VIF_UNPACK_BASE), iand(mode, 15))
    if (is_msk) cmd = ior(cmd, 16)
    n_enc = merge(0, iand(num, 255), num == 256)
    w = vif1_code(imm, n_enc, cmd, irq)
  end function vif1_unpack

  subroutine ps2_vu1_pkt_init(pkt, max_qwords)
    type(vu1_packet_t), target, intent(inout) :: pkt
    integer, intent(in) :: max_qwords
    integer(c_intptr_t) :: raw_addr
    integer :: off_words, n_words

    call ps2_vu1_pkt_free(pkt)
    n_words = max(16, max_qwords * 4)
    allocate(pkt%raw(n_words + 16))
    raw_addr = transfer(c_loc(pkt%raw(1)), 0_c_intptr_t)
    off_words = 1 + int(mod(64_c_intptr_t - mod(raw_addr, 64_c_intptr_t), 64_c_intptr_t) / 4_c_intptr_t)
    pkt%base_ptr = c_loc(pkt%raw(off_words))
    call c_f_pointer(pkt%base_ptr, pkt%words, [n_words])
    pkt%max_words = n_words
    pkt%pos = 0
    pkt%open_tag_word = 0
  end subroutine ps2_vu1_pkt_init

  subroutine ps2_vu1_pkt_reset(pkt)
    type(vu1_packet_t), intent(inout) :: pkt
    pkt%pos = 0
    pkt%open_tag_word = 0
  end subroutine ps2_vu1_pkt_reset

  subroutine ps2_vu1_pkt_free(pkt)
    type(vu1_packet_t), intent(inout) :: pkt
    if (associated(pkt%words)) nullify(pkt%words)
    if (allocated(pkt%raw)) deallocate(pkt%raw)
    pkt%base_ptr = c_null_ptr
    pkt%max_words = 0
    pkt%pos = 0
    pkt%open_tag_word = 0
  end subroutine ps2_vu1_pkt_free

  integer function ps2_vu1_pkt_qwords(pkt) result(qwc)
    type(vu1_packet_t), intent(in) :: pkt
    qwc = (pkt%pos + 3) / 4
  end function ps2_vu1_pkt_qwords

  subroutine ps2_vu1_pkt_push_i32(pkt, w)
    type(vu1_packet_t), intent(inout) :: pkt
    integer(c_int32_t), intent(in) :: w
    if (pkt%pos < pkt%max_words) then
      pkt%pos = pkt%pos + 1
      pkt%words(pkt%pos) = w
    end if
  end subroutine ps2_vu1_pkt_push_i32

  subroutine ps2_vu1_pkt_push_f32(pkt, v)
    type(vu1_packet_t), intent(inout) :: pkt
    real(c_float), intent(in) :: v
    call ps2_vu1_pkt_push_i32(pkt, transfer(v, 0_c_int32_t))
  end subroutine ps2_vu1_pkt_push_f32

  subroutine ps2_vu1_pkt_push_i64(pkt, v64)
    type(vu1_packet_t), intent(inout) :: pkt
    integer(c_int64_t), intent(in) :: v64
    integer(c_int32_t) :: lo32, hi32
    lo32 = int(iand(v64, int(z'FFFFFFFF', c_int64_t)), c_int32_t)
    hi32 = int(iand(ishft(v64, -32), int(z'FFFFFFFF', c_int64_t)), c_int32_t)
    call ps2_vu1_pkt_push_i32(pkt, lo32)
    call ps2_vu1_pkt_push_i32(pkt, hi32)
  end subroutine ps2_vu1_pkt_push_i64

  subroutine ps2_vu1_pkt_pad128(pkt)
    type(vu1_packet_t), intent(inout) :: pkt
    do while (mod(pkt%pos, 4) /= 0)
      call ps2_vu1_pkt_push_i32(pkt, vif1_nop())
    end do
  end subroutine ps2_vu1_pkt_pad128

  subroutine ps2_vu1_pkt_add_tag(pkt, tag_id, qwc, addr_ptr, w2, w3, irq)
    type(vu1_packet_t), intent(inout) :: pkt
    integer(c_int64_t), intent(in) :: tag_id
    integer, intent(in) :: qwc
    type(c_ptr), intent(in) :: addr_ptr
    integer(c_int32_t), intent(in) :: w2, w3
    logical, intent(in), optional :: irq
    integer(c_int32_t) :: tag_w0, tag_w1, irq_bit
    integer(c_intptr_t) :: addr_val

    call ps2_vu1_pkt_pad128(pkt)
    irq_bit = 0_c_int32_t
    if (present(irq)) then
      if (irq) irq_bit = ishft(1_c_int32_t, 31)
    end if
    tag_w0 = ior(int(iand(qwc, 65535), c_int32_t), &
                 ior(ishft(int(iand(tag_id, 7_c_int64_t), c_int32_t), 28), irq_bit))
    addr_val = transfer(addr_ptr, 0_c_intptr_t)
    tag_w1 = int(iand(addr_val, int(z'7FFFFFFF', c_intptr_t)), c_int32_t)

    call ps2_vu1_pkt_push_i32(pkt, tag_w0)
    call ps2_vu1_pkt_push_i32(pkt, tag_w1)
    call ps2_vu1_pkt_push_i32(pkt, w2)
    call ps2_vu1_pkt_push_i32(pkt, w3)
  end subroutine ps2_vu1_pkt_add_tag

  subroutine ps2_vu1_pkt_open_cnt(pkt, w2, w3, irq)
    type(vu1_packet_t), intent(inout) :: pkt
    integer(c_int32_t), intent(in) :: w2, w3
    logical, intent(in), optional :: irq
    call ps2_vu1_pkt_pad128(pkt)
    pkt%open_tag_word = pkt%pos + 1
    call ps2_vu1_pkt_add_tag(pkt, DMA_TAG_CNT, 0, c_null_ptr, w2, w3, irq)
  end subroutine ps2_vu1_pkt_open_cnt

  subroutine ps2_vu1_pkt_close_cnt(pkt)
    type(vu1_packet_t), intent(inout) :: pkt
    integer :: qwc_body
    if (pkt%open_tag_word <= 0) return
    call ps2_vu1_pkt_pad128(pkt)
    qwc_body = ((pkt%pos - (pkt%open_tag_word - 1)) / 4) - 1
    pkt%words(pkt%open_tag_word) = ior(iand(pkt%words(pkt%open_tag_word), not(65535_c_int32_t)), &
                                       int(iand(qwc_body, 65535), c_int32_t))
    pkt%open_tag_word = 0
  end subroutine ps2_vu1_pkt_close_cnt

  subroutine ps2_vu1_pkt_add_unpack_ref(pkt, vu_addr, data_ptr, qwc, dbl_buf)
    type(vu1_packet_t), intent(inout) :: pkt
    integer, intent(in) :: vu_addr, qwc
    type(c_ptr), intent(in) :: data_ptr
    logical, intent(in), optional :: dbl_buf
    integer :: done_qw, chunk, cur_vu
    integer(c_intptr_t) :: cur_addr
    type(c_ptr) :: cur_ptr

    done_qw = 0
    do while (done_qw < qwc)
      chunk = min(256, qwc - done_qw)
      cur_vu = vu_addr + done_qw
      cur_addr = transfer(data_ptr, 0_c_intptr_t) + int(done_qw * 16, c_intptr_t)
      cur_ptr = transfer(cur_addr, c_null_ptr)
      call ps2_vu1_pkt_add_tag(pkt, DMA_TAG_REF, chunk, cur_ptr, &
                               vif1_stcycl(1, 1), &
                               vif1_unpack(int(UNPACK_V4_32), cur_vu, chunk, dbl_buf=dbl_buf))
      done_qw = done_qw + chunk
    end do
  end subroutine ps2_vu1_pkt_add_unpack_ref

  subroutine ps2_vu1_pkt_add_mscal(pkt, addr, do_flush)
    type(vu1_packet_t), intent(inout) :: pkt
    integer, intent(in), optional :: addr
    logical, intent(in), optional :: do_flush
    integer :: start_pc
    logical :: fl
    integer(c_int32_t) :: w2

    start_pc = 0; if (present(addr)) start_pc = addr
    fl = .true.;  if (present(do_flush)) fl = do_flush
    w2 = merge(vif1_flush(), vif1_nop(), fl)
    call ps2_vu1_pkt_add_tag(pkt, DMA_TAG_CNT, 0, c_null_ptr, w2, vif1_mscal(start_pc))
  end subroutine ps2_vu1_pkt_add_mscal

  subroutine ps2_vu1_pkt_add_mscnt(pkt, do_flush)
    type(vu1_packet_t), intent(inout) :: pkt
    logical, intent(in), optional :: do_flush
    logical :: fl
    integer(c_int32_t) :: w2

    fl = .true.; if (present(do_flush)) fl = do_flush
    w2 = merge(vif1_flush(), vif1_nop(), fl)
    call ps2_vu1_pkt_add_tag(pkt, DMA_TAG_CNT, 0, c_null_ptr, w2, vif1_mscnt())
  end subroutine ps2_vu1_pkt_add_mscnt

  subroutine ps2_vu1_pkt_add_flush(pkt, all_paths)
    type(vu1_packet_t), intent(inout) :: pkt
    logical, intent(in), optional :: all_paths
    logical :: wait_all
    integer(c_int32_t) :: w2
    wait_all = .false.; if (present(all_paths)) wait_all = all_paths
    w2 = merge(vif1_flusha(), vif1_flush(), wait_all)
    call ps2_vu1_pkt_add_tag(pkt, DMA_TAG_CNT, 0, c_null_ptr, w2, vif1_nop())
  end subroutine ps2_vu1_pkt_add_flush

  subroutine ps2_vu1_pkt_send(pkt, wait_done, timeout, status)
    type(vu1_packet_t), intent(inout) :: pkt
    logical, intent(in), optional :: wait_done
    integer, intent(in), optional :: timeout
    integer, intent(out), optional :: status
    integer(c_int) :: rc, to_val
    logical :: do_wait

    do_wait = .true.; if (present(wait_done)) do_wait = wait_done
    to_val = 0_c_int; if (present(timeout)) to_val = int(timeout, c_int)

    call ps2_vu1_pkt_add_tag(pkt, DMA_TAG_END, 0, c_null_ptr, vif1_nop(), vif1_nop())
    call FlushCache(WRITEBACK_DCACHE)
    rc = dma_channel_send_chain(DMA_CHANNEL_VIF1, pkt%base_ptr, 0_c_int, DMA_FLAG_TRANSFERTAG, 0_c_int)
    if (do_wait) rc = dma_channel_wait(DMA_CHANNEL_VIF1, to_val)
    if (present(status)) status = int(rc)
  end subroutine ps2_vu1_pkt_send

  subroutine ps2_vu1_init()
    integer(c_int) :: dummy
    dummy = dma_channel_initialize(DMA_CHANNEL_VIF1, c_null_ptr, 0_c_int)
    call dma_channel_fast_waits(DMA_CHANNEL_VIF1)
  end subroutine ps2_vu1_init

  subroutine ps2_vu1_wait(timeout)
    integer, intent(in), optional :: timeout
    integer(c_int) :: rc, to_val
    to_val = 0_c_int
    if (present(timeout)) to_val = int(timeout, c_int)
    rc = dma_channel_wait(DMA_CHANNEL_VIF1, to_val)
  end subroutine ps2_vu1_wait

  subroutine ps2_vu1_flush()
    integer(c_int) :: rc
    if (s_scratch_pkt%max_words < 16) then
      call ps2_vu1_pkt_init(s_scratch_pkt, 32)
    else
      call ps2_vu1_pkt_reset(s_scratch_pkt)
    end if
    call ps2_vu1_pkt_add_tag(s_scratch_pkt, DMA_TAG_END, 0, c_null_ptr, vif1_flusha(), vif1_nop())
    call FlushCache(WRITEBACK_DCACHE)
    rc = dma_channel_send_chain(DMA_CHANNEL_VIF1, s_scratch_pkt%base_ptr, 0_c_int, DMA_FLAG_TRANSFERTAG, 0_c_int)
    rc = dma_channel_wait(DMA_CHANNEL_VIF1, 10000000_c_int)
  end subroutine ps2_vu1_flush

  subroutine ps2_vu1_upload_microcode(ucode64, vu_addr)
    integer(c_int64_t), intent(in) :: ucode64(:)
    integer, intent(in), optional :: vu_addr
    type(vu1_packet_t), target :: pkt
    integer :: n_total, done, chunk, base_pc, i, need_qw

    n_total = size(ucode64)
    if (n_total <= 0) return
    base_pc = 0
    if (present(vu_addr)) base_pc = vu_addr

    need_qw = (n_total + 1) / 2 + ((n_total + 255) / 256) * 2 + 4
    call ps2_vu1_pkt_init(pkt, need_qw)

    done = 0
    do while (done < n_total)
      chunk = min(256, n_total - done)
      call ps2_vu1_pkt_open_cnt(pkt, vif1_flushe(), vif1_mpg(chunk, base_pc + done))
      do i = 1, chunk
        call ps2_vu1_pkt_push_i64(pkt, ucode64(done + i))
      end do
      call ps2_vu1_pkt_close_cnt(pkt)
      done = done + chunk
    end do

    call ps2_vu1_pkt_send(pkt, wait_done=.true.)
    call ps2_vu1_pkt_free(pkt)
  end subroutine ps2_vu1_upload_microcode

  subroutine ps2_vu1_init_double_buffer(base_qw, offset_qw)
    integer, intent(in) :: base_qw, offset_qw
    type(vu1_packet_t), target :: pkt

    ! VU1 state (TOPS) is sticky across runs: clear it before setting up.
    block
      integer(c_int32_t) :: st
      st = ps2_vu1_reset ()
    end block

    call ps2_vu1_pkt_init(pkt, 4)
    call ps2_vu1_pkt_add_tag(pkt, DMA_TAG_CNT, 0, c_null_ptr, vif1_stcycl(1, 1), vif1_stmod(0))
    call ps2_vu1_pkt_add_tag(pkt, DMA_TAG_END, 0, c_null_ptr, vif1_base(base_qw), vif1_offset(offset_qw))
    call FlushCache(WRITEBACK_DCACHE)
    block
      integer(c_int) :: rc
      rc = dma_channel_send_chain(DMA_CHANNEL_VIF1, pkt%base_ptr, 0_c_int, DMA_FLAG_TRANSFERTAG, 0_c_int)
      ! Bounded: never block forever if VIF1 is stuck.
      rc = dma_channel_wait(DMA_CHANNEL_VIF1, 10000000_c_int)
    end block
    call ps2_vu1_pkt_free(pkt)
  end subroutine ps2_vu1_init_double_buffer

  subroutine ps2_vu1_kick_batch(vu_addr, data_ptr, qwc, start_pc, dbl_buf, wait_done)
    integer, intent(in) :: vu_addr, qwc
    type(c_ptr), intent(in) :: data_ptr
    integer, intent(in), optional :: start_pc
    logical, intent(in), optional :: dbl_buf, wait_done
    integer :: need_qw, pc
    logical :: do_wait

    pc = 0; if (present(start_pc)) pc = start_pc
    do_wait = .true.; if (present(wait_done)) do_wait = wait_done
    need_qw = (qwc + 255) / 256 + 4
    if (s_scratch_pkt%max_words < need_qw * 4) then
      call ps2_vu1_pkt_init(s_scratch_pkt, max(32, need_qw))
    else
      call ps2_vu1_pkt_reset(s_scratch_pkt)
    end if

    call ps2_vu1_pkt_add_unpack_ref(s_scratch_pkt, vu_addr, data_ptr, qwc, dbl_buf=dbl_buf)
    call ps2_vu1_pkt_add_mscal(s_scratch_pkt, addr=pc, do_flush=.true.)
    call ps2_vu1_pkt_send(s_scratch_pkt, wait_done=do_wait)
  end subroutine ps2_vu1_kick_batch

end module ps2sdk_vu
