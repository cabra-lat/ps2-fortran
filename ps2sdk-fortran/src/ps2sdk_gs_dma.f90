!! Pure-Fortran GIF / GS DMA packet construction, bit-packing, and MMIO helpers.
module ps2sdk_gs_dma
  use, intrinsic :: iso_c_binding
  use, intrinsic :: iso_fortran_env, only: int32, int64
  use ps2sdk_runtime, only: ps2_timer_ticks, ps2_timer_hz
  use ps2sdk_kernel, only: FlushCache, WRITEBACK_DCACHE
  use ps2sdk_gs, only: &
    DMA_CHANNEL_GIF, dma_channel_send_chain, dma_channel_wait, &
    ZTEST_METHOD_ALLFAIL, ZTEST_METHOD_ALLPASS, &
    ZTEST_METHOD_GREATER_EQUAL, ZTEST_METHOD_GREATER
  implicit none
  private

  ! GS register addresses for GIF A+D / REGLIST packets
  integer(c_int64_t), parameter, public :: GS_R_PRIM       = int(z'00', c_int64_t)
  integer(c_int64_t), parameter, public :: GS_R_RGBAQ      = int(z'01', c_int64_t)
  integer(c_int64_t), parameter, public :: GS_R_ST         = int(z'02', c_int64_t)
  integer(c_int64_t), parameter, public :: GS_R_UV         = int(z'03', c_int64_t)
  integer(c_int64_t), parameter, public :: GS_R_XYZF2      = int(z'04', c_int64_t)
  integer(c_int64_t), parameter, public :: GS_R_XYZ2       = int(z'05', c_int64_t)
  integer(c_int64_t), parameter, public :: GS_R_TEX0_1     = int(z'06', c_int64_t)
  integer(c_int64_t), parameter, public :: GS_R_CLAMP_1    = int(z'08', c_int64_t)
  integer(c_int64_t), parameter, public :: GS_R_FOG        = int(z'0A', c_int64_t)
  integer(c_int64_t), parameter, public :: GS_R_AD         = int(z'0E', c_int64_t)
  integer(c_int64_t), parameter, public :: GS_R_NOP        = int(z'0F', c_int64_t)
  integer(c_int64_t), parameter, public :: GS_R_TEX1_1     = int(z'14', c_int64_t)
  integer(c_int64_t), parameter, public :: GS_R_XYOFFSET1  = int(z'18', c_int64_t)
  integer(c_int64_t), parameter, public :: GS_R_PRMODECONT = int(z'1A', c_int64_t)
  integer(c_int64_t), parameter, public :: GS_R_PRMODE     = int(z'1B', c_int64_t)
  integer(c_int64_t), parameter, public :: GS_R_TEXA       = int(z'3B', c_int64_t)
  integer(c_int64_t), parameter, public :: GS_R_FOGCOL     = int(z'3D', c_int64_t)
  integer(c_int64_t), parameter, public :: GS_R_TEXFLUSH   = int(z'3F', c_int64_t)
  integer(c_int64_t), parameter, public :: GS_R_SCISSOR_1  = int(z'40', c_int64_t)
  integer(c_int64_t), parameter, public :: GS_R_ALPHA_1    = int(z'42', c_int64_t)
  integer(c_int64_t), parameter, public :: GS_R_DIMX       = int(z'44', c_int64_t)
  integer(c_int64_t), parameter, public :: GS_R_DTHE       = int(z'45', c_int64_t)
  integer(c_int64_t), parameter, public :: GS_R_COLCLAMP   = int(z'46', c_int64_t)
  integer(c_int64_t), parameter, public :: GS_R_TEST_1     = int(z'47', c_int64_t)
  integer(c_int64_t), parameter, public :: GS_R_PABE       = int(z'49', c_int64_t)
  integer(c_int64_t), parameter, public :: GS_R_FBA_1      = int(z'4A', c_int64_t)
  integer(c_int64_t), parameter, public :: GS_R_FRAME_1    = int(z'4C', c_int64_t)
  integer(c_int64_t), parameter, public :: GS_R_ZBUF_1     = int(z'4E', c_int64_t)
  integer(c_int64_t), parameter, public :: GS_R_BITBLTBUF  = int(z'50', c_int64_t)
  integer(c_int64_t), parameter, public :: GS_R_TRXPOS     = int(z'51', c_int64_t)
  integer(c_int64_t), parameter, public :: GS_R_TRXREG     = int(z'52', c_int64_t)
  integer(c_int64_t), parameter, public :: GS_R_TRXDIR     = int(z'53', c_int64_t)
  integer(c_int64_t), parameter, public :: GS_R_SIGNAL     = int(z'60', c_int64_t)
  integer(c_int64_t), parameter, public :: GS_R_FINISH     = int(z'61', c_int64_t)

  ! DMA source chain tag IDs
  integer(c_int64_t), parameter, public :: DMA_ID_REFE = 0_c_int64_t
  integer(c_int64_t), parameter, public :: DMA_ID_CNT  = 1_c_int64_t
  integer(c_int64_t), parameter, public :: DMA_ID_NEXT = 2_c_int64_t
  integer(c_int64_t), parameter, public :: DMA_ID_REF  = 3_c_int64_t
  integer(c_int64_t), parameter, public :: DMA_ID_REFS = 4_c_int64_t
  integer(c_int64_t), parameter, public :: DMA_ID_CALL = 5_c_int64_t
  integer(c_int64_t), parameter, public :: DMA_ID_RET  = 6_c_int64_t
  integer(c_int64_t), parameter, public :: DMA_ID_END  = 7_c_int64_t

  ! Re-export ZTEST constants cleanly from ps2sdk_gs
  public :: ZTEST_METHOD_ALLFAIL, ZTEST_METHOD_ALLPASS
  public :: ZTEST_METHOD_GREATER_EQUAL, ZTEST_METHOD_GREATER

  ! Double-buffered 16-byte-aligned GIF DMA chain builder
  type, public :: ps2_dma_chain_t
    integer :: qwords = 0
    integer :: data_limit = 0
    integer :: cur_buf = 1
    integer :: qidx = 0
    integer :: cnt_idx = 0
    integer :: batch_gif_idx = 0
    integer :: batch_nloop = 0
    integer(c_int64_t), contiguous, pointer :: raw(:) => null()
    integer(c_int64_t), contiguous, pointer :: buf(:, :, :) => null()
  contains
    procedure :: init => chain_init
    procedure :: destroy => chain_destroy
    procedure :: begin_frame => chain_begin_frame
    procedure :: push_qw => chain_push_qw
    procedure :: cnt_begin => chain_cnt_begin
    procedure :: cnt_end => chain_cnt_end
    procedure :: batch_begin => chain_batch_begin
    procedure :: batch_end => chain_batch_end
    procedure :: kick_and_wait_finish => chain_kick_and_wait_finish
  end type ps2_dma_chain_t

  public :: u32_zext, f32_bits64
  public :: gs_giftag, gs_prim_bits, gs_tex0_bits, gs_rgbaq_bits, gs_st_bits
  public :: gs_xyzf_bits, gs_test_bits, gs_xyoffset_bits
  public :: gs_frame_bits, gs_zbuf_bits, gs_scissor_bits
  public :: ps2_gs_set_disp_regs, ps2_gs_clear_finish_csr, ps2_gs_wait_finish_csr

contains

  pure integer(c_int64_t) function u32_zext(v) result(res)
    integer(c_int32_t), intent(in) :: v
    res = iand(int(v, c_int64_t), int(z'FFFFFFFF', c_int64_t))
  end function u32_zext

  pure integer(c_int64_t) function f32_bits64(x) result(res)
    real(c_float), intent(in) :: x
    res = iand(int(transfer(x, 0_c_int32_t), c_int64_t), int(z'FFFFFFFF', c_int64_t))
  end function f32_bits64

  pure integer(c_int64_t) function gs_giftag(nloop, eop, pre, prim, flg, nreg) result(res)
    integer, intent(in) :: nloop, eop, pre, prim, flg, nreg
    res = ior(ior(ior(iand(int(nloop, c_int64_t), int(z'7FFF', c_int64_t)), &
                      ishft(iand(int(eop, c_int64_t), 1_c_int64_t), 15)), &
                  ior(ishft(iand(int(pre, c_int64_t), 1_c_int64_t), 46), &
                      ishft(iand(int(prim, c_int64_t), int(z'7FF', c_int64_t)), 47))), &
              ior(ishft(iand(int(flg, c_int64_t), 3_c_int64_t), 58), &
                  ishft(iand(int(nreg, c_int64_t), int(z'F', c_int64_t)), 60)))
  end function gs_giftag

  pure integer(c_int64_t) function gs_prim_bits(prim, iip, tme, fge, abe, aa1, fst, ctxt, fix) result(res)
    integer, intent(in) :: prim, iip, tme, fge, abe, aa1, fst, ctxt, fix
    res = ior(ior(ior(iand(int(prim, c_int64_t), 7_c_int64_t), &
                      ishft(iand(int(iip, c_int64_t), 1_c_int64_t), 3)), &
                  ior(ishft(iand(int(tme, c_int64_t), 1_c_int64_t), 4), &
                      ishft(iand(int(fge, c_int64_t), 1_c_int64_t), 5))), &
              ior(ior(ishft(iand(int(abe, c_int64_t), 1_c_int64_t), 6), &
                      ishft(iand(int(aa1, c_int64_t), 1_c_int64_t), 7)), &
                  ior(ishft(iand(int(fst, c_int64_t), 1_c_int64_t), 8), &
                      ior(ishft(iand(int(ctxt, c_int64_t), 1_c_int64_t), 9), &
                          ishft(iand(int(fix, c_int64_t), 1_c_int64_t), 10)))))
  end function gs_prim_bits

  pure integer(c_int64_t) function gs_tex0_bits(tbp0, tbw, tw, th, psm, tcc, tfx, cbp, cpsm, csm, csa, cld) result(res)
    integer, intent(in) :: tbp0, tbw, tw, th
    integer, intent(in), optional :: psm, tcc, tfx, cbp, cpsm, csm, csa, cld
    integer :: v_psm, v_tcc, v_tfx, v_cbp, v_cpsm, v_csm, v_csa, v_cld
    v_psm  = 0; if (present(psm))  v_psm  = psm
    v_tcc  = 1; if (present(tcc))  v_tcc  = tcc
    v_tfx  = 0; if (present(tfx))  v_tfx  = tfx
    v_cbp  = 0; if (present(cbp))  v_cbp  = cbp
    v_cpsm = 0; if (present(cpsm)) v_cpsm = cpsm
    v_csm  = 0; if (present(csm))  v_csm  = csm
    v_csa  = 0; if (present(csa))  v_csa  = csa
    v_cld  = 0; if (present(cld))  v_cld  = cld

    res = ior(ior(iand(int(tbp0, c_int64_t), int(z'3FFF', c_int64_t)), &
                  ishft(iand(int(tbw, c_int64_t), int(z'3F', c_int64_t)), 14)), &
              ior(ior(ishft(iand(int(v_psm, c_int64_t), int(z'3F', c_int64_t)), 20), &
                      ishft(iand(int(tw, c_int64_t), int(z'F', c_int64_t)), 26)), &
                  ior(ishft(iand(int(th, c_int64_t), int(z'F', c_int64_t)), 30), &
                      ishft(iand(int(v_tcc, c_int64_t), 1_c_int64_t), 34))))
    res = ior(res, ior(ior(ishft(iand(int(v_tfx, c_int64_t), 3_c_int64_t), 35), &
                           ishft(iand(int(v_cbp, c_int64_t), int(z'3FFF', c_int64_t)), 37)), &
                       ior(ishft(iand(int(v_cpsm, c_int64_t), int(z'F', c_int64_t)), 51), &
                           ior(ishft(iand(int(v_csm, c_int64_t), 1_c_int64_t), 55), &
                               ior(ishft(iand(int(v_csa, c_int64_t), int(z'1F', c_int64_t)), 56), &
                                   ishft(iand(int(v_cld, c_int64_t), 7_c_int64_t), 61))))))
  end function gs_tex0_bits

  pure integer(c_int64_t) function gs_rgbaq_bits(r, g, b, a, q) result(res)
    integer, intent(in) :: r, g, b, a
    real(c_float), intent(in), optional :: q
    real(c_float) :: q_val
    q_val = 1.0_c_float
    if (present(q)) q_val = q
    res = ior(ior(iand(int(r, c_int64_t), 255_c_int64_t), &
                  ishft(iand(int(g, c_int64_t), 255_c_int64_t), 8)), &
              ior(ior(ishft(iand(int(b, c_int64_t), 255_c_int64_t), 16), &
                      ishft(iand(int(a, c_int64_t), 255_c_int64_t), 24)), &
                  ishft(f32_bits64(q_val), 32)))
  end function gs_rgbaq_bits

  pure integer(c_int64_t) function gs_st_bits(s, t) result(res)
    real(c_float), intent(in) :: s, t
    res = ior(f32_bits64(s), ishft(f32_bits64(t), 32))
  end function gs_st_bits

  pure integer(c_int64_t) function gs_xyzf_bits(x16, y16, z16, f) result(res)
    integer, intent(in) :: x16, y16, z16
    integer, intent(in), optional :: f
    integer :: f_val
    f_val = 255
    if (present(f)) f_val = f
    res = ior(ior(iand(int(x16, c_int64_t), int(z'FFFF', c_int64_t)), &
                  ishft(iand(int(y16, c_int64_t), int(z'FFFF', c_int64_t)), 16)), &
              ior(ishft(iand(int(z16, c_int64_t), int(z'FFFFFF', c_int64_t)), 32), &
                  ishft(iand(int(f_val, c_int64_t), 255_c_int64_t), 56)))
  end function gs_xyzf_bits

  pure integer(c_int64_t) function gs_test_bits(aten, atmeth, atref, atfail, zten, ztmeth, date, datm) result(res)
    integer, intent(in) :: aten, atmeth, atref, atfail, zten, ztmeth
    integer, intent(in), optional :: date, datm
    integer :: v_date, v_datm
    v_date = 0; if (present(date)) v_date = date
    v_datm = 0; if (present(datm)) v_datm = datm
    res = ior(ior(iand(int(aten, c_int64_t), 1_c_int64_t), &
                  ishft(iand(int(atmeth, c_int64_t), 7_c_int64_t), 1)), &
              ior(ior(ishft(iand(int(atref, c_int64_t), 255_c_int64_t), 4), &
                      ishft(iand(int(atfail, c_int64_t), 3_c_int64_t), 12)), &
                  ior(ior(ishft(iand(int(v_date, c_int64_t), 1_c_int64_t), 14), &
                          ishft(iand(int(v_datm, c_int64_t), 1_c_int64_t), 15)), &
                      ior(ishft(iand(int(zten, c_int64_t), 1_c_int64_t), 16), &
                          ishft(iand(int(ztmeth, c_int64_t), 3_c_int64_t), 17)))))
  end function gs_test_bits

  pure integer(c_int64_t) function gs_xyoffset_bits(ofx16, ofy16) result(res)
    integer, intent(in) :: ofx16, ofy16
    res = ior(iand(int(ofx16, c_int64_t), int(z'FFFF', c_int64_t)), &
              ishft(iand(int(ofy16, c_int64_t), int(z'FFFF', c_int64_t)), 32))
  end function gs_xyoffset_bits

  pure integer(c_int64_t) function gs_frame_bits(fbp_addr, width, psm, mask) result(res)
    integer(c_int32_t), intent(in) :: fbp_addr, width, psm, mask
    res = ior(ior(iand(int(ishft(fbp_addr, -11), c_int64_t), int(z'1FF', c_int64_t)), &
                  ishft(iand(int(ishft(width, -6), c_int64_t), int(z'3F', c_int64_t)), 16)), &
              ior(ishft(iand(int(psm, c_int64_t), int(z'3F', c_int64_t)), 24), &
                  ishft(u32_zext(mask), 32)))
  end function gs_frame_bits

  pure integer(c_int64_t) function gs_zbuf_bits(zbp_addr, zsm, mask) result(res)
    integer(c_int32_t), intent(in) :: zbp_addr, zsm
    integer(c_int32_t), intent(in), optional :: mask
    integer(c_int32_t) :: m_val
    m_val = 0_c_int32_t
    if (present(mask)) m_val = mask
    res = ior(ior(iand(int(ishft(zbp_addr, -11), c_int64_t), int(z'1FF', c_int64_t)), &
                  ishft(iand(int(zsm, c_int64_t), int(z'F', c_int64_t)), 24)), &
              ishft(iand(int(m_val, c_int64_t), 1_c_int64_t), 32))
  end function gs_zbuf_bits

  pure integer(c_int64_t) function gs_scissor_bits(x0, x1, y0, y1) result(res)
    integer, intent(in) :: x0, x1, y0, y1
    res = ior(ior(iand(int(x0, c_int64_t), int(z'7FF', c_int64_t)), &
                  ishft(iand(int(x1, c_int64_t), int(z'7FF', c_int64_t)), 16)), &
              ior(ishft(iand(int(y0, c_int64_t), int(z'7FF', c_int64_t)), 32), &
                  ishft(iand(int(y1, c_int64_t), int(z'7FF', c_int64_t)), 48)))
  end function gs_scissor_bits

  subroutine ps2_gs_set_disp_regs(dx, dy, magh, magv, dw, dh1, dh2)
    integer, intent(in) :: dx, dy, magh, magv, dw, dh1, dh2
    integer(c_int64_t), pointer, volatile :: disp1, disp2
    integer(c_int64_t) :: base_bits

    call c_f_pointer(transfer(int(z'12000080', c_intptr_t), c_null_ptr), disp1)
    call c_f_pointer(transfer(int(z'120000A0', c_intptr_t), c_null_ptr), disp2)
    base_bits = ior(int(iand(dx, z'FFF'), c_int64_t), &
                ior(ishft(int(iand(dy, z'7FF'), c_int64_t), 12), &
                ior(ishft(int(iand(magh, 15), c_int64_t), 23), &
                ior(ishft(int(iand(magv, 3), c_int64_t), 27), &
                    ishft(int(iand(dw, z'FFF'), c_int64_t), 32)))))
    disp1 = ior(base_bits, ishft(int(iand(dh1, z'7FF'), c_int64_t), 44))
    disp2 = ior(base_bits, ishft(int(iand(dh2, z'7FF'), c_int64_t), 44))
  end subroutine ps2_gs_set_disp_regs

  subroutine ps2_gs_clear_finish_csr()
    integer(c_int64_t), pointer, volatile :: gs_csr
    call c_f_pointer(transfer(int(z'12001000', c_intptr_t), c_null_ptr), gs_csr)
    gs_csr = 2_c_int64_t
  end subroutine ps2_gs_clear_finish_csr

  subroutine ps2_gs_wait_finish_csr(timeout_ms)
    integer, intent(in), optional :: timeout_ms
    integer(c_int64_t), pointer, volatile :: gs_csr
    integer(c_int64_t) :: t0, max_ticks, hz
    integer :: tms

    tms = 500
    if (present(timeout_ms)) tms = max(1, timeout_ms)
    call c_f_pointer(transfer(int(z'12001000', c_intptr_t), c_null_ptr), gs_csr)
    hz = max(1000_c_int64_t, ps2_timer_hz())
    max_ticks = max(1_c_int64_t, (hz * int(tms, c_int64_t)) / 1000_c_int64_t)
    t0 = ps2_timer_ticks()
    do
      if (iand(gs_csr, 2_c_int64_t) /= 0_c_int64_t) exit
      if (ps2_timer_ticks() - t0 > max_ticks) exit
    end do
    gs_csr = 2_c_int64_t
  end subroutine ps2_gs_wait_finish_csr

  subroutine chain_init(this, cap_qwords)
    class(ps2_dma_chain_t), intent(inout) :: this
    integer, intent(in), optional :: cap_qwords
    integer :: cap, off64
    integer(c_intptr_t) :: addr

    cap = 65536
    if (present(cap_qwords)) cap = max(64, cap_qwords)
    call this%destroy()
    allocate(this%raw(2 * cap * 2 + 4))
    addr = transfer(c_loc(this%raw(1)), 0_c_intptr_t)
    off64 = merge(2, 1, mod(addr, 16_c_intptr_t) /= 0_c_intptr_t)
    this%buf(1:2, 1:cap, 1:2) => this%raw(off64 : off64 + 4 * cap - 1)
    this%qwords = cap
    this%data_limit = cap - 16
    this%cur_buf = 1
    this%qidx = 0
    this%cnt_idx = 0
    this%batch_gif_idx = 0
    this%batch_nloop = 0
  end subroutine chain_init

  subroutine chain_destroy(this)
    class(ps2_dma_chain_t), intent(inout) :: this
    nullify(this%buf)
    if (associated(this%raw)) deallocate(this%raw)
    nullify(this%raw)
    this%qwords = 0
    this%data_limit = 0
    this%cur_buf = 1
    this%qidx = 0
    this%cnt_idx = 0
    this%batch_gif_idx = 0
    this%batch_nloop = 0
  end subroutine chain_destroy

  subroutine chain_begin_frame(this)
    class(ps2_dma_chain_t), intent(inout) :: this
    this%cur_buf = 3 - this%cur_buf
    this%qidx = 0
    this%cnt_idx = 0
    this%batch_gif_idx = 0
    this%batch_nloop = 0
  end subroutine chain_begin_frame

  subroutine chain_push_qw(this, lo64, hi64)
    class(ps2_dma_chain_t), intent(inout) :: this
    integer(c_int64_t), intent(in) :: lo64, hi64
    if (this%qidx >= this%data_limit) return
    this%qidx = this%qidx + 1
    this%buf(1, this%qidx, this%cur_buf) = lo64
    this%buf(2, this%qidx, this%cur_buf) = hi64
  end subroutine chain_push_qw

  subroutine chain_cnt_begin(this)
    class(ps2_dma_chain_t), intent(inout) :: this
    if (this%cnt_idx > 0 .or. this%qidx >= this%data_limit - 4) return
    this%qidx = this%qidx + 1
    this%cnt_idx = this%qidx
    this%buf(1, this%cnt_idx, this%cur_buf) = ishft(DMA_ID_CNT, 28)
    this%buf(2, this%cnt_idx, this%cur_buf) = 0_c_int64_t
  end subroutine chain_cnt_begin

  subroutine chain_cnt_end(this)
    class(ps2_dma_chain_t), intent(inout) :: this
    integer :: nqw
    if (this%cnt_idx <= 0) return
    nqw = this%qidx - this%cnt_idx
    if (nqw <= 0) then
      this%qidx = this%cnt_idx - 1
    else
      this%buf(1, this%cnt_idx, this%cur_buf) = ior(int(nqw, c_int64_t), ishft(DMA_ID_CNT, 28))
    end if
    this%cnt_idx = 0
  end subroutine chain_cnt_end

  subroutine chain_batch_begin(this, test1_bits, prim_bits, xyoffset_bits)
    class(ps2_dma_chain_t), intent(inout) :: this
    integer(c_int64_t), intent(in) :: test1_bits, prim_bits
    integer(c_int64_t), intent(in), optional :: xyoffset_bits
    integer :: n_ad
    if (this%batch_gif_idx > 0) call this%batch_end()
    call this%cnt_begin()
    n_ad = merge(3, 2, present(xyoffset_bits))
    call this%push_qw(gs_giftag(n_ad, 0, 0, 0, 0, 1), GS_R_AD)
    if (present(xyoffset_bits)) call this%push_qw(xyoffset_bits, GS_R_XYOFFSET1)
    call this%push_qw(test1_bits, GS_R_TEST_1)
    call this%push_qw(prim_bits, GS_R_PRIM)
    if (this%qidx >= this%data_limit) return
    this%qidx = this%qidx + 1
    this%batch_gif_idx = this%qidx
    this%batch_nloop = 0
    this%buf(1, this%batch_gif_idx, this%cur_buf) = 0_c_int64_t
    this%buf(2, this%batch_gif_idx, this%cur_buf) = ior(GS_R_RGBAQ, ishft(GS_R_XYZF2, 4))
  end subroutine chain_batch_begin

  subroutine chain_batch_end(this)
    class(ps2_dma_chain_t), intent(inout) :: this
    if (this%batch_gif_idx <= 0) return
    if (this%batch_nloop <= 0) then
      if (this%cnt_idx > 0) then
        this%qidx = this%cnt_idx
      else
        this%qidx = max(0, this%batch_gif_idx - 4)
      end if
    else
      this%buf(1, this%batch_gif_idx, this%cur_buf) = gs_giftag(this%batch_nloop, 0, 0, 0, 1, 2)
    end if
    this%batch_gif_idx = 0
    this%batch_nloop = 0
    call this%cnt_end()
  end subroutine chain_batch_end

  subroutine chain_kick_and_wait_finish(this, timeout_ms)
    class(ps2_dma_chain_t), intent(inout) :: this
    integer, intent(in), optional :: timeout_ms
    type(c_ptr) :: start_ptr
    integer(c_int) :: rc

    if (this%batch_gif_idx > 0) call this%batch_end()
    if (this%cnt_idx > 0) call this%cnt_end()

    ! Append FINISH A+D packet inside final CNT block + DMA END tag
    call this%cnt_begin()
    call this%push_qw(gs_giftag(1, 1, 0, 0, 0, 1), GS_R_AD)
    call this%push_qw(1_c_int64_t, GS_R_FINISH)
    call this%cnt_end()

    this%qidx = this%qidx + 1
    this%buf(1, this%qidx, this%cur_buf) = ior(0_c_int64_t, ishft(DMA_ID_END, 28))
    this%buf(2, this%qidx, this%cur_buf) = 0_c_int64_t

    call ps2_gs_clear_finish_csr()
    start_ptr = c_loc(this%buf(1, 1, this%cur_buf))
    call FlushCache(WRITEBACK_DCACHE)
    rc = dma_channel_send_chain(DMA_CHANNEL_GIF, start_ptr, 0_c_int, 0_c_int, 0_c_int)
    rc = dma_channel_wait(DMA_CHANNEL_GIF, 30000000_c_int)
    call ps2_gs_wait_finish_csr(timeout_ms)
  end subroutine chain_kick_and_wait_finish

end module ps2sdk_gs_dma
