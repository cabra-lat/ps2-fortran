!! Double-buffered PATH2/PATH3 GIF DMA chain builder, GS register state
!! emitters, primitive batchers, frame kick/sync, and TGA capture.
module uw_gs_dma
  use, intrinsic :: iso_c_binding
  use ps2sdk
  use stdlib_optval, only: optval
  use uw_types
  use uw_gs_vram
  implicit none
  private

  integer(c_int8_t), bind(C, name="_edata"), target :: sym_edata
  integer(c_int8_t), bind(C, name="_end"),   target :: sym_end

  integer, parameter :: CHAIN_CAP_QWORDS = 160000
  integer, parameter :: CHAIN_DATA_LIMIT = CHAIN_CAP_QWORDS - 16
  integer(c_int64_t), target, save :: s_dma_raw(2 * CHAIN_CAP_QWORDS * 2 + 4)
  integer(c_int64_t), contiguous, pointer, save :: s_dma_buf(:, :, :) => null()
  integer, save :: s_cur_buf = 1
  integer, save :: s_qidx = 0
  integer, save :: s_cnt_tag_idx = 0
  integer, save :: s_batch_gif_idx = 0
  integer, save :: s_batch_nloop = 0
  integer, save :: s_batch_flg = 0
  logical, save :: s_half_has = .false.
  integer(c_int64_t), save :: s_half_lo = 0_c_int64_t
  integer(c_int64_t), save :: s_batch_prim = 0_c_int64_t
  integer(c_int64_t), save :: s_batch_regs = 0_c_int64_t
  integer, save :: s_batch_nreg = 0
  integer, save :: s_draw_fb = 1
  logical, save :: s_dma_initialized = .false.
  integer, public, save :: g_frame_tris = 0

  public :: uw_gs_init, uw_gs_set_mode, uw_gs_present, uw_dma_begin_frame
  public :: uw_emit_base_gs_state, uw_emit_clear_screen
  public :: uw_emit_gs_render_state, uw_upload_texture_sync, uw_emit_clut_upload
  public :: uw_batch_begin, uw_batch_end, uw_tri_batch_begin, uw_tri_batch_push
  public :: uw_sprite_batch_begin, uw_sprite_batch_push, uw_line_batch_begin, uw_line_batch_push
  public :: uw_hud_sprite_begin, uw_hud_emit_rect, uw_hud_sprite_end
  public :: uw_dma_end_and_kick, uw_capture_tga, uw_print_memory_map

contains

  pure integer(c_int64_t) function gs_display_reg(dx, dy, magh, magv, dw, dh) result(res)
    integer, intent(in) :: dx, dy, magh, magv, dw, dh
    res = ior(int(iand(dx, z'FFF'), c_int64_t), &
          ior(ishft(int(iand(dy, z'7FF'), c_int64_t), 12), &
          ior(ishft(int(iand(magh, 15), c_int64_t), 23), &
          ior(ishft(int(iand(magv, 3), c_int64_t), 27), &
          ior(ishft(int(iand(dw, z'FFF'), c_int64_t), 32), &
              ishft(int(iand(dh, z'7FF'), c_int64_t), 44))))))
  end function gs_display_reg

  subroutine uw_gs_set_display(dx, dy, magh, magv, dw, dh1, dh2)
    integer, intent(in) :: dx, dy, magh, magv, dw, dh1
    integer, intent(in), optional :: dh2
    integer(c_int64_t), pointer, volatile :: disp1, disp2
    integer :: d2h
    d2h = optval(dh2, dh1)
    call c_f_pointer(transfer(int(z'12000080', c_intptr_t), c_null_ptr), disp1)
    call c_f_pointer(transfer(int(z'120000A0', c_intptr_t), c_null_ptr), disp2)
    disp1 = gs_display_reg(dx, dy, magh, magv, dw, dh1)
    disp2 = gs_display_reg(dx, dy, magh, magv, dw, d2h)
  end subroutine uw_gs_set_display

  subroutine uw_gs_set_mode(res_id)
    integer, intent(in) :: res_id
    integer(c_int) :: dummy, mode, sx, sy
    integer :: w, h
    integer(c_int) :: psm
    real(c_float) :: asp
    character(len=64) :: lbl

    if (s_dma_initialized) then
      call graph_wait_vsync()
      call graph_disable_output()
    end if

    call uw_vram_alloc_display(res_id)
    call uw_res_mode_params(g_res_mode, w, h, psm, asp, lbl)
    call ps2_log_line("MODE: " // trim(lbl))

    sx = 0_c_int; sy = 0_c_int
    select case (g_res_mode)
      case (RES_480P)
        dummy = graph_set_mode(GRAPH_MODE_NONINTERLACED, GRAPH_MODE_HDTV_480P, GRAPH_MODE_FRAME, GRAPH_DISABLE)
        sx = 80_c_int; sy = 16_c_int
      case (RES_720P)
        dummy = graph_set_mode(GRAPH_MODE_NONINTERLACED, GRAPH_MODE_HDTV_720P, GRAPH_MODE_FRAME, GRAPH_DISABLE)
      case (RES_1080I)
        dummy = graph_set_mode(GRAPH_MODE_INTERLACED, GRAPH_MODE_HDTV_1080I, GRAPH_MODE_FIELD, GRAPH_DISABLE)
      case (RES_224P)
        mode = graph_get_region()
        dummy = graph_set_mode(GRAPH_MODE_NONINTERLACED, mode, GRAPH_MODE_FRAME, GRAPH_DISABLE)
      case default ! RES_448I (Tyra-style interlaced + flicker filter)
        mode = graph_get_region()
        dummy = graph_set_mode(GRAPH_MODE_INTERLACED, mode, GRAPH_MODE_FIELD, GRAPH_ENABLE)
    end select

    dummy = graph_set_screen(sx, sy, int(g_screen_w, c_int), int(g_screen_h, c_int))
    ! Fix libgraph DW (= table_w-1) & DH (= height-1) so CRTC never overreads FB bounds or HSync;
    ! pure black BGCOLOR frames RES_480P (640x448 inside 720x480) with clean black bars.
    select case (g_res_mode)
      case (RES_480P)
        call uw_gs_set_display(232 + 80, 35 + 16, 1, 0, g_screen_w * 2 - 1, g_screen_h - 1)
      case (RES_720P)
        call uw_gs_set_display(420, 40, 1, 1, g_screen_w * 2 - 1, g_screen_h * 2 - 1)
      case (RES_1080I)
        call uw_gs_set_display(300, 120, 2, 0, g_screen_w * 3 - 1, g_screen_h - 1, g_screen_h - 2)
    end select
    call graph_set_bgcolor(0_c_int8_t, 0_c_int8_t, 0_c_int8_t)
    call graph_set_framebuffer(0_c_int, g_fb(1)%address, g_fb(1)%width, g_fb(1)%psm, 0_c_int, 0_c_int)
    call graph_set_framebuffer(1_c_int, g_fb(1)%address, g_fb(1)%width, g_fb(1)%psm, 0_c_int, &
                               merge(1_c_int, 0_c_int, g_res_mode == RES_448I))

    s_draw_fb = 2
    s_cur_buf = 1
    call uw_dma_begin_frame()
    call uw_emit_base_gs_state(g_fb(s_draw_fb))
    call uw_dma_end_and_kick(wait_vsync=.false.)
    call graph_wait_vsync()
    call graph_enable_output()
  end subroutine uw_gs_set_mode

  subroutine uw_gs_init(res_id)
    integer, intent(in), optional :: res_id
    integer(c_int) :: dummy, off64
    integer(c_intptr_t) :: addr
    integer :: init_res

    init_res = optval(res_id, RES_480P)
    addr = transfer(c_loc(s_dma_raw(1)), 0_c_intptr_t)
    off64 = merge(2, 1, mod(addr, 16_c_intptr_t) /= 0_c_intptr_t)
    call c_f_pointer(c_loc(s_dma_raw(off64)), s_dma_buf, [2, CHAIN_CAP_QWORDS, 2])

    dummy = dma_channel_initialize(DMA_CHANNEL_GIF, c_null_ptr, 0_c_int)
    call dma_channel_fast_waits(DMA_CHANNEL_GIF)
    s_dma_initialized = .true.
    call uw_gs_set_mode(init_res)
  end subroutine uw_gs_init

  subroutine uw_gs_present(wait_vblank)
    logical, intent(in), optional :: wait_vblank
    integer :: disp_idx
    if (optval(wait_vblank, .false.)) call graph_wait_vsync()
    disp_idx = s_draw_fb
    call graph_set_framebuffer(0_c_int, g_fb(disp_idx)%address, g_fb(disp_idx)%width, g_fb(disp_idx)%psm, 0_c_int, 0_c_int)
    call graph_set_framebuffer(1_c_int, g_fb(disp_idx)%address, g_fb(disp_idx)%width, g_fb(disp_idx)%psm, 0_c_int, &
                               merge(1_c_int, 0_c_int, g_res_mode == RES_448I))
    s_draw_fb = 3 - s_draw_fb
  end subroutine uw_gs_present

  subroutine uw_dma_begin_frame()
    s_cur_buf = 3 - s_cur_buf
    s_qidx = 0
    s_cnt_tag_idx = 0
    s_half_has = .false.
    s_half_lo = 0_c_int64_t
    g_frame_tris = 0
  end subroutine uw_dma_begin_frame

  subroutine uw_push_qword(lo64, hi64)
    integer(c_int64_t), intent(in) :: lo64, hi64
    if (s_qidx >= CHAIN_DATA_LIMIT) return
    s_qidx = s_qidx + 1
    s_dma_buf(1, s_qidx, s_cur_buf) = lo64
    s_dma_buf(2, s_qidx, s_cur_buf) = hi64
  end subroutine uw_push_qword

  subroutine uw_push_tail_qword(lo64, hi64)
    integer(c_int64_t), intent(in) :: lo64, hi64
    if (s_qidx >= CHAIN_CAP_QWORDS) return
    s_qidx = s_qidx + 1
    s_dma_buf(1, s_qidx, s_cur_buf) = lo64
    s_dma_buf(2, s_qidx, s_cur_buf) = hi64
  end subroutine uw_push_tail_qword

  subroutine uw_dmatag_cnt_begin()
    s_cnt_tag_idx = s_qidx + 1
    call uw_push_qword(0_c_int64_t, 0_c_int64_t)
  end subroutine uw_dmatag_cnt_begin

  subroutine uw_dmatag_cnt_end()
    integer :: qwc
    integer(c_int64_t) :: tag
    if (s_cnt_tag_idx <= 0) return
    qwc = max(0, s_qidx - s_cnt_tag_idx)
    tag = ior(iand(int(qwc, c_int64_t), int(z'FFFF', c_int64_t)), ishft(DMA_ID_CNT, 28))
    s_dma_buf(1, s_cnt_tag_idx, s_cur_buf) = tag
    s_dma_buf(2, s_cnt_tag_idx, s_cur_buf) = 0_c_int64_t
    s_cnt_tag_idx = 0
  end subroutine uw_dmatag_cnt_end

  subroutine uw_dmatag_ref(addr_ptr, qwc)
    type(c_ptr), intent(in) :: addr_ptr
    integer, intent(in) :: qwc
    integer(c_intptr_t) :: ip
    integer(c_int64_t) :: a64, tag
    ip = transfer(addr_ptr, 0_c_intptr_t)
    a64 = iand(int(ip, c_int64_t), int(z'7FFFFFFF', c_int64_t))
    tag = ior(ior(iand(int(qwc, c_int64_t), int(z'FFFF', c_int64_t)), ishft(DMA_ID_REF, 28)), ishft(a64, 32))
    call uw_push_qword(tag, 0_c_int64_t)
  end subroutine uw_dmatag_ref

  pure integer(c_int64_t) function gs_uv_bits(u_px, v_px) result(res)
    real(c_float), intent(in) :: u_px, v_px
    integer(c_int64_t) :: iu, iv
    iu = iand(int(nint(u_px * 16.0_c_float), c_int64_t), int(z'3FFF', c_int64_t))
    iv = iand(int(nint(v_px * 16.0_c_float), c_int64_t), int(z'3FFF', c_int64_t))
    res = ior(iu, ishft(iv, 16))
  end function gs_uv_bits

  subroutine uw_emit_base_gs_state(fb)
    type(framebuffer_t), intent(in) :: fb
    integer(c_int64_t) :: d_frame, d_zbuf, d_xy, d_scis, d_dimx, d_test

    call uw_dmatag_cnt_begin()
    call uw_push_qword(gs_giftag(14, 0, 0, 0, 0, 1), GS_R_AD)

    d_frame = ior(ior(iand(int(ishft(fb%address, -11), c_int64_t), int(z'1FF', c_int64_t)), &
                      ishft(iand(int(ishft(fb%width, -6), c_int64_t), int(z'3F', c_int64_t)), 16)), &
                  ior(ishft(iand(int(fb%psm, c_int64_t), int(z'3F', c_int64_t)), 24), &
                      ishft(u32_zext(fb%mask), 32)))
    call uw_push_qword(d_frame, GS_R_FRAME_1)

    d_zbuf = ior(iand(int(ishft(g_zb%address, -11), c_int64_t), int(z'1FF', c_int64_t)), &
                 ior(ishft(iand(int(g_zb%zsm, c_int64_t), int(z'F', c_int64_t)), 24), &
                     ishft(iand(int(g_zb%mask, c_int64_t), 1_c_int64_t), 32)))
    call uw_push_qword(d_zbuf, GS_R_ZBUF_1)
    call uw_push_qword(1_c_int64_t, GS_R_PRMODECONT)
    d_xy = ior(int(2048 * 16, c_int64_t), ishft(int(2048 * 16, c_int64_t), 32))
    call uw_push_qword(d_xy, GS_R_XYOFFSET1)
    d_scis = ior(ishft(int(g_screen_w - 1, c_int64_t), 16), ishft(int(g_screen_h - 1, c_int64_t), 48))
    call uw_push_qword(d_scis, GS_R_SCISSOR_1)
    d_test = ior(ishft(1_c_int64_t, 16), ishft(2_c_int64_t, 17))
    call uw_push_qword(d_test, GS_R_TEST_1)
    call uw_push_qword(ior(ior(int(COL_FOG_NAVY(1), c_int64_t), ishft(int(COL_FOG_NAVY(2), c_int64_t), 8)), &
                           ishft(int(COL_FOG_NAVY(3), c_int64_t), 16)), GS_R_FOGCOL)
    call uw_push_qword(ishft(128_c_int64_t, 32), GS_R_TEXA)
    call uw_push_qword(0_c_int64_t, GS_R_PABE)
    call uw_push_qword(1_c_int64_t, GS_R_COLCLAMP)
    call uw_push_qword(0_c_int64_t, GS_R_DTHE)
    d_dimx = 0_c_int64_t
    call uw_push_qword(d_dimx, GS_R_DIMX)
    call uw_push_qword(int(z'44', c_int64_t), GS_R_ALPHA_1)
    call uw_push_qword(merge(1_c_int64_t, 0_c_int64_t, fb%psm == GS_PSM_16), GS_R_FBA_1)
    call uw_dmatag_cnt_end()
  end subroutine uw_emit_base_gs_state

  subroutine uw_emit_clear_screen(r_top, g_top, b_top, r_bot, g_bot, b_bot)
    integer, intent(in) :: r_top, g_top, b_top, r_bot, g_bot, b_bot
    integer(c_int64_t) :: prim_sky, d_zoff, d_zon, d_zbuf, d_frame, x0, x1, y0, ym, y1

    call uw_dmatag_cnt_begin()
    d_frame = ior(ior(iand(int(ishft(g_fb(s_draw_fb)%address, -11), c_int64_t), int(z'1FF', c_int64_t)), &
                      ishft(iand(int(ishft(g_fb(s_draw_fb)%width, -6), c_int64_t), int(z'3F', c_int64_t)), 16)), &
                  ior(ishft(iand(int(g_fb(s_draw_fb)%psm, c_int64_t), int(z'3F', c_int64_t)), 24), &
                      ishft(u32_zext(g_fb(s_draw_fb)%mask), 32)))
    d_zbuf = ior(iand(int(ishft(g_zb%address, -11), c_int64_t), int(z'1FF', c_int64_t)), &
                 ishft(iand(int(g_zb%zsm, c_int64_t), int(z'F', c_int64_t)), 24))
    d_zoff = ior(ishft(1_c_int64_t, 16), ishft(1_c_int64_t, 17))
    d_zon  = ior(ishft(1_c_int64_t, 16), ishft(2_c_int64_t, 17))

    prim_sky = gs_prim_bits(3, 1, 0, 0, 0, 0, 0, 0, 0)
    x0 = int(2048 * 16, c_int64_t)
    x1 = int((2048 + g_screen_w) * 16, c_int64_t)
    y0 = int(2048 * 16, c_int64_t)
    ym = int((2048 + g_screen_h / 2) * 16, c_int64_t)
    y1 = int((2048 + g_screen_h) * 16, c_int64_t)

    call uw_push_qword(gs_giftag(4, 0, 0, 0, 0, 1), GS_R_AD)
    call uw_push_qword(d_frame, GS_R_FRAME_1)
    call uw_push_qword(d_zbuf, GS_R_ZBUF_1)
    call uw_push_qword(d_zoff, GS_R_TEST_1)
    call uw_push_qword(prim_sky, GS_R_PRIM)

    call uw_push_qword(gs_giftag(12, 0, 0, 0, 1, 2), ior(GS_R_RGBAQ, ishft(GS_R_XYZF2, 4)))
    call uw_push_qword(gs_rgbaq_bits(r_top, g_top, b_top, 128, 1.0_c_float), gs_xyzf_bits(int(x0), int(y0), 0, 255))
    call uw_push_qword(gs_rgbaq_bits(r_top, g_top, b_top, 128, 1.0_c_float), gs_xyzf_bits(int(x1), int(y0), 0, 255))
    call uw_push_qword(gs_rgbaq_bits((r_top+r_bot)/2, (g_top+g_bot)/2, (b_top+b_bot)/2, 128, 1.0_c_float), &
                       gs_xyzf_bits(int(x0), int(ym), 0, 255))

    call uw_push_qword(gs_rgbaq_bits(r_top, g_top, b_top, 128, 1.0_c_float), gs_xyzf_bits(int(x1), int(y0), 0, 255))
    call uw_push_qword(gs_rgbaq_bits((r_top+r_bot)/2, (g_top+g_bot)/2, (b_top+b_bot)/2, 128, 1.0_c_float), &
                       gs_xyzf_bits(int(x1), int(ym), 0, 255))
    call uw_push_qword(gs_rgbaq_bits((r_top+r_bot)/2, (g_top+g_bot)/2, (b_top+b_bot)/2, 128, 1.0_c_float), &
                       gs_xyzf_bits(int(x0), int(ym), 0, 255))

    call uw_push_qword(gs_rgbaq_bits((r_top+r_bot)/2, (g_top+g_bot)/2, (b_top+b_bot)/2, 128, 1.0_c_float), &
                       gs_xyzf_bits(int(x0), int(ym), 0, 255))
    call uw_push_qword(gs_rgbaq_bits((r_top+r_bot)/2, (g_top+g_bot)/2, (b_top+b_bot)/2, 128, 1.0_c_float), &
                       gs_xyzf_bits(int(x1), int(ym), 0, 255))
    call uw_push_qword(gs_rgbaq_bits(r_bot, g_bot, b_bot, 128, 1.0_c_float), gs_xyzf_bits(int(x0), int(y1), 0, 255))

    call uw_push_qword(gs_rgbaq_bits((r_top+r_bot)/2, (g_top+g_bot)/2, (b_top+b_bot)/2, 128, 1.0_c_float), &
                       gs_xyzf_bits(int(x1), int(ym), 0, 255))
    call uw_push_qword(gs_rgbaq_bits(r_bot, g_bot, b_bot, 128, 1.0_c_float), gs_xyzf_bits(int(x1), int(y1), 0, 255))
    call uw_push_qword(gs_rgbaq_bits(r_bot, g_bot, b_bot, 128, 1.0_c_float), gs_xyzf_bits(int(x0), int(y1), 0, 255))

    call uw_push_qword(gs_giftag(1, 0, 0, 0, 0, 1), GS_R_AD)
    call uw_push_qword(d_zon, GS_R_TEST_1)
    call uw_dmatag_cnt_end()
  end subroutine uw_emit_clear_screen

  subroutine uw_emit_gs_render_state(tex_id, z_write, atest_en, atest_ref, alpha_mode, &
                                     clamp_uv, texa_thresh, pabe_en, fog_r, fog_g, fog_b, bilinear, clut_ovr)
    integer, intent(in) :: tex_id, atest_ref, alpha_mode, fog_r, fog_g, fog_b
    logical, intent(in) :: z_write, atest_en, clamp_uv, texa_thresh, pabe_en, bilinear
    integer, intent(in), optional :: clut_ovr
    type(uw_tex_desc_t) :: td
    integer(c_int64_t) :: d_tex0, d_tex1, d_clamp, d_test, d_alpha, d_zbuf, d_texa, d_fog
    integer :: tbp, cbp, cpsm, cld, wrap, filt, clut_use

    call uw_dmatag_cnt_begin()
    call uw_push_qword(gs_giftag(9, 0, 0, 0, 0, 1), GS_R_AD)

    d_fog = ior(ior(iand(int(fog_r, c_int64_t), 255_c_int64_t), &
                    ishft(iand(int(fog_g, c_int64_t), 255_c_int64_t), 8)), &
                ishft(iand(int(fog_b, c_int64_t), 255_c_int64_t), 16))
    call uw_push_qword(d_fog, GS_R_FOGCOL)

    d_zbuf = ior(iand(int(ishft(g_zb%address, -11), c_int64_t), int(z'1FF', c_int64_t)), &
                 ior(ishft(iand(int(g_zb%zsm, c_int64_t), int(z'F', c_int64_t)), 24), &
                     ishft(merge(0_c_int64_t, 1_c_int64_t, z_write), 32)))
    call uw_push_qword(d_zbuf, GS_R_ZBUF_1)

    if (atest_en) then
      d_test = ior(ior(1_c_int64_t, ishft(5_c_int64_t, 1)), &
                   ior(ishft(int(atest_ref, c_int64_t), 4), &
                       ior(ishft(1_c_int64_t, 16), ishft(2_c_int64_t, 17))))
    else
      d_test = ior(ishft(1_c_int64_t, 16), ishft(2_c_int64_t, 17))
    end if
    call uw_push_qword(d_test, GS_R_TEST_1)

    d_alpha = merge(int(z'48', c_int64_t), int(z'44', c_int64_t), alpha_mode == 1)
    call uw_push_qword(d_alpha, GS_R_ALPHA_1)
    call uw_push_qword(merge(1_c_int64_t, 0_c_int64_t, pabe_en), GS_R_PABE)
    d_texa = merge(ior(ishft(1_c_int64_t, 15), ishft(128_c_int64_t, 32)), ishft(128_c_int64_t, 32), texa_thresh)
    call uw_push_qword(d_texa, GS_R_TEXA)

    td = g_tex(max(1, min(NUM_TEXTURES, tex_id)))
    tbp = ishft(td%vram_word, -6)
    clut_use = optval(clut_ovr, int(td%clut_id))
    if (clut_use > 0) then
      cbp = ishft(g_clut(clut_use)%vram_word, -6)
      cpsm = 0; cld = 1
    else
      cbp = 0; cpsm = 0; cld = 0
    end if

    d_tex0 = ior(ior(ior(iand(int(tbp, c_int64_t), int(z'3FFF', c_int64_t)), &
                         ishft(iand(int(td%tbw, c_int64_t), int(z'3F', c_int64_t)), 14)), &
                     ior(ishft(iand(int(td%psm, c_int64_t), int(z'3F', c_int64_t)), 20), &
                         ishft(iand(int(td%tw, c_int64_t), int(z'F', c_int64_t)), 26))), &
                 ior(ior(ishft(iand(int(td%th, c_int64_t), int(z'F', c_int64_t)), 30), &
                         ishft(iand(int(td%tcc, c_int64_t), 1_c_int64_t), 34)), &
                     ior(ishft(iand(int(cbp, c_int64_t), int(z'3FFF', c_int64_t)), 37), &
                         ior(ishft(int(cpsm, c_int64_t), 51), ishft(int(cld, c_int64_t), 61)))))
    call uw_push_qword(d_tex0, GS_R_TEX0_1)

    filt = merge(1, 0, bilinear)
    d_tex1 = ior(ishft(int(filt, c_int64_t), 5), ishft(int(filt, c_int64_t), 6))
    call uw_push_qword(d_tex1, GS_R_TEX1_1)

    wrap = merge(1, 0, clamp_uv)
    d_clamp = ior(int(wrap, c_int64_t), ishft(int(wrap, c_int64_t), 2))
    call uw_push_qword(d_clamp, GS_R_CLAMP_1)
    call uw_dmatag_cnt_end()
  end subroutine uw_emit_gs_render_state

  subroutine uw_upload_texture_sync(src_ptr, w, h, psm, dst_word, tbw_pix)
    type(c_ptr), intent(in) :: src_ptr
    integer, intent(in) :: w, h, psm, tbw_pix
    integer(c_int), intent(in) :: dst_word
    call ps2_gs_upload_texture(src_ptr, w, h, psm, int(dst_word), dest_width=tbw_pix, sync_dcache=.true.)
  end subroutine uw_upload_texture_sync

  subroutine uw_emit_clut_upload(clut_id, src_ptr)
    integer, intent(in) :: clut_id
    type(c_ptr), intent(in) :: src_ptr
    integer(c_int64_t) :: d_bitblt, d_trxpos, d_trxreg
    integer :: cbp

    cbp = ishft(g_clut(clut_id)%vram_word, -6)
    call uw_dmatag_cnt_begin()
    call uw_push_qword(gs_giftag(4, 0, 0, 0, 0, 1), GS_R_AD)
    d_bitblt = ior(ishft(iand(int(cbp, c_int64_t), int(z'3FFF', c_int64_t)), 32), ishft(1_c_int64_t, 48))
    call uw_push_qword(d_bitblt, int(z'50', c_int64_t))
    d_trxpos = 0_c_int64_t
    call uw_push_qword(d_trxpos, int(z'51', c_int64_t))
    d_trxreg = ior(16_c_int64_t, ishft(16_c_int64_t, 32))
    call uw_push_qword(d_trxreg, int(z'52', c_int64_t))
    call uw_push_qword(0_c_int64_t, int(z'53', c_int64_t))
    call uw_push_qword(gs_giftag(64, 0, 0, 0, 2, 0), 0_c_int64_t)
    call uw_dmatag_cnt_end()

    call uw_dmatag_ref(src_ptr, 64)

    call uw_dmatag_cnt_begin()
    call uw_push_qword(gs_giftag(1, 0, 0, 0, 0, 1), GS_R_AD)
    call uw_push_qword(1_c_int64_t, GS_R_TEXFLUSH)
    call uw_dmatag_cnt_end()
  end subroutine uw_emit_clut_upload

  subroutine uw_batch_begin(prim_val, regs_val, nreg)
    integer(c_int64_t), intent(in) :: prim_val, regs_val
    integer, intent(in) :: nreg
    if (s_qidx + 16 >= CHAIN_DATA_LIMIT) then
      s_batch_gif_idx = 0; s_batch_nloop = 0; return
    end if
    s_batch_prim = prim_val; s_batch_regs = regs_val; s_batch_nreg = nreg
    s_batch_flg = 1; s_batch_nloop = 0; s_half_has = .false.; s_half_lo = 0_c_int64_t
    call uw_dmatag_cnt_begin()
    call uw_push_qword(gs_giftag(1, 0, 0, 0, 0, 1), GS_R_AD)
    call uw_push_qword(prim_val, GS_R_PRIM)
    s_batch_gif_idx = s_qidx + 1
    call uw_push_qword(0_c_int64_t, regs_val)
  end subroutine uw_batch_begin

  subroutine uw_batch_end()
    integer :: n_save
    if (s_batch_gif_idx <= 0) return
    if (s_batch_nloop <= 0) then
      s_qidx = s_cnt_tag_idx - 1; s_cnt_tag_idx = 0; s_batch_gif_idx = 0; s_half_has = .false.; return
    end if
    if (s_half_has) then
      call uw_push_qword(s_half_lo, 0_c_int64_t)
      s_half_has = .false.
    end if
    n_save = s_batch_nloop
    s_dma_buf(1, s_batch_gif_idx, s_cur_buf) = gs_giftag(n_save, 0, 0, 0, s_batch_flg, s_batch_nreg)
    s_dma_buf(2, s_batch_gif_idx, s_cur_buf) = s_batch_regs
    call uw_dmatag_cnt_end()
    s_batch_gif_idx = 0; s_batch_nloop = 0
  end subroutine uw_batch_end

  subroutine uw_tri_batch_begin(tme, fge, abe)
    logical, intent(in) :: tme, fge, abe
    integer(c_int64_t) :: pval, rval
    pval = gs_prim_bits(3, 1, merge(1,0,tme), merge(1,0,fge), merge(1,0,abe), 0, 0, 0, 0)
    rval = ior(GS_R_ST, ior(ishft(GS_R_RGBAQ, 4), ishft(GS_R_XYZF2, 8)))
    call uw_batch_begin(pval, rval, 3)
  end subroutine uw_tri_batch_begin

  subroutine uw_tri_batch_push(s1, t1, r1, g1, b1, a1, q1, x1, y1, z1, f1, &
                               s2, t2, r2, g2, b2, a2, q2, x2, y2, z2, f2, &
                               s3, t3, r3, g3, b3, a3, q3, x3, y3, z3, f3)
    real(c_float), intent(in) :: s1, t1, q1, s2, t2, q2, s3, t3, q3
    integer, intent(in) :: r1, g1, b1, a1, x1, y1, z1, f1
    integer, intent(in) :: r2, g2, b2, a2, x2, y2, z2, f2
    integer, intent(in) :: r3, g3, b3, a3, x3, y3, z3, f3
    integer :: base, cb
    integer(c_int64_t) :: v1s, v1c, v1p, v2s, v2c, v2p, v3s, v3c, v3p
    if (s_batch_gif_idx <= 0) return
    if (s_batch_nloop + 3 > 8000) then
      call uw_batch_end(); call uw_batch_begin(s_batch_prim, s_batch_regs, s_batch_nreg)
      if (s_batch_gif_idx <= 0) return
    end if
    if (s_qidx + 8 >= CHAIN_DATA_LIMIT) return

    v1s = gs_st_bits(s1, t1); v1c = gs_rgbaq_bits(r1, g1, b1, a1, q1); v1p = gs_xyzf_bits(x1, y1, z1, f1)
    v2s = gs_st_bits(s2, t2); v2c = gs_rgbaq_bits(r2, g2, b2, a2, q2); v2p = gs_xyzf_bits(x2, y2, z2, f2)
    v3s = gs_st_bits(s3, t3); v3c = gs_rgbaq_bits(r3, g3, b3, a3, q3); v3p = gs_xyzf_bits(x3, y3, z3, f3)

    base = s_qidx; cb = s_cur_buf
    if (.not. s_half_has) then
      s_dma_buf(1, base + 1, cb) = v1s; s_dma_buf(2, base + 1, cb) = v1c
      s_dma_buf(1, base + 2, cb) = v1p; s_dma_buf(2, base + 2, cb) = v2s
      s_dma_buf(1, base + 3, cb) = v2c; s_dma_buf(2, base + 3, cb) = v2p
      s_dma_buf(1, base + 4, cb) = v3s; s_dma_buf(2, base + 4, cb) = v3c
      s_half_lo = v3p; s_half_has = .true.; s_qidx = s_qidx + 4
    else
      s_dma_buf(1, base + 1, cb) = s_half_lo; s_dma_buf(2, base + 1, cb) = v1s
      s_dma_buf(1, base + 2, cb) = v1c;       s_dma_buf(2, base + 2, cb) = v1p
      s_dma_buf(1, base + 3, cb) = v2s;       s_dma_buf(2, base + 3, cb) = v2c
      s_dma_buf(1, base + 4, cb) = v2p;       s_dma_buf(2, base + 4, cb) = v3s
      s_dma_buf(1, base + 5, cb) = v3c;       s_dma_buf(2, base + 5, cb) = v3p
      s_half_has = .false.; s_qidx = s_qidx + 5
    end if
    s_batch_nloop = s_batch_nloop + 3
    g_frame_tris = g_frame_tris + 1
  end subroutine uw_tri_batch_push

  subroutine uw_sprite_batch_begin(tme, fge, abe)
    logical, intent(in) :: tme, fge, abe
    integer(c_int64_t) :: pval, rval
    pval = gs_prim_bits(6, 1, merge(1,0,tme), merge(1,0,fge), merge(1,0,abe), 0, 1, 0, 0)
    rval = ior(GS_R_RGBAQ, ior(ishft(GS_R_UV, 4), ishft(GS_R_XYZF2, 8)))
    call uw_batch_begin(pval, rval, 3)
  end subroutine uw_sprite_batch_begin

  subroutine uw_sprite_batch_push(x0, y0, x1, y1, z24, fog8, u0_px, v0_px, u1_px, v1_px, r, g, b, a)
    integer, intent(in) :: x0, y0, x1, y1, z24, fog8, r, g, b, a
    real(c_float), intent(in) :: u0_px, v0_px, u1_px, v1_px
    integer :: base, cb
    integer(c_int64_t) :: cval, uv0, uv1, p0, p1
    if (s_batch_gif_idx <= 0) return
    if (s_batch_nloop + 2 > 8000) then
      call uw_batch_end(); call uw_batch_begin(s_batch_prim, s_batch_regs, s_batch_nreg)
      if (s_batch_gif_idx <= 0) return
    end if
    if (s_qidx + 5 >= CHAIN_DATA_LIMIT) return
    cval = gs_rgbaq_bits(r, g, b, a, 1.0_c_float)
    uv0  = gs_uv_bits(u0_px, v0_px); uv1 = gs_uv_bits(u1_px, v1_px)
    p0   = gs_xyzf_bits(x0, y0, z24, fog8); p1 = gs_xyzf_bits(x1, y1, z24, fog8)
    base = s_qidx; cb = s_cur_buf
    s_dma_buf(1, base + 1, cb) = cval; s_dma_buf(2, base + 1, cb) = uv0
    s_dma_buf(1, base + 2, cb) = p0;   s_dma_buf(2, base + 2, cb) = cval
    s_dma_buf(1, base + 3, cb) = uv1;  s_dma_buf(2, base + 3, cb) = p1
    s_qidx = s_qidx + 3
    s_batch_nloop = s_batch_nloop + 2
  end subroutine uw_sprite_batch_push

  subroutine uw_line_batch_begin(fge, abe)
    logical, intent(in) :: fge, abe
    integer(c_int64_t) :: pval, rval
    pval = gs_prim_bits(1, 1, 0, merge(1,0,fge), merge(1,0,abe), 0, 0, 0, 0)
    rval = ior(GS_R_RGBAQ, ishft(GS_R_XYZF2, 4))
    call uw_batch_begin(pval, rval, 2)
  end subroutine uw_line_batch_begin

  subroutine uw_line_batch_push(x0, y0, z0, f0, r0, g0, b0, a0, x1, y1, z1, f1, r1, g1, b1, a1)
    integer, intent(in) :: x0, y0, z0, f0, r0, g0, b0, a0, x1, y1, z1, f1, r1, g1, b1, a1
    integer :: base, cb
    if (s_batch_gif_idx <= 0) return
    if (s_batch_nloop + 2 > 8000) then
      call uw_batch_end(); call uw_batch_begin(s_batch_prim, s_batch_regs, s_batch_nreg)
      if (s_batch_gif_idx <= 0) return
    end if
    if (s_qidx + 4 >= CHAIN_DATA_LIMIT) return
    base = s_qidx; cb = s_cur_buf
    s_dma_buf(1, base + 1, cb) = gs_rgbaq_bits(r0, g0, b0, a0, 1.0_c_float)
    s_dma_buf(2, base + 1, cb) = gs_xyzf_bits(x0, y0, z0, f0)
    s_dma_buf(1, base + 2, cb) = gs_rgbaq_bits(r1, g1, b1, a1, 1.0_c_float)
    s_dma_buf(2, base + 2, cb) = gs_xyzf_bits(x1, y1, z1, f1)
    s_qidx = s_qidx + 2
    s_batch_nloop = s_batch_nloop + 2
  end subroutine uw_line_batch_push

  subroutine uw_hud_sprite_begin()
    integer(c_int64_t) :: d_zbuf, d_test
    call uw_dmatag_cnt_begin()
    call uw_push_qword(gs_giftag(5, 0, 0, 0, 0, 1), GS_R_AD)
    d_zbuf = ior(iand(int(ishft(g_zb%address, -11), c_int64_t), int(z'1FF', c_int64_t)), &
                 ior(ishft(iand(int(g_zb%zsm, c_int64_t), int(z'F', c_int64_t)), 24), &
                     ishft(1_c_int64_t, 32)))
    call uw_push_qword(d_zbuf, GS_R_ZBUF_1)
    d_test = ior(ishft(1_c_int64_t, 16), ishft(1_c_int64_t, 17))
    call uw_push_qword(d_test, GS_R_TEST_1)
    call uw_push_qword(int(z'44', c_int64_t), GS_R_ALPHA_1)
    call uw_push_qword(0_c_int64_t, GS_R_PABE)
    call uw_push_qword(1_c_int64_t, GS_R_COLCLAMP)
    call uw_dmatag_cnt_end()
    call uw_sprite_batch_begin(.false., .false., .true.)
  end subroutine uw_hud_sprite_begin

  subroutine uw_hud_emit_rect(x0, y0, x1, y1, r, g, b, a)
    integer, intent(in) :: x0, y0, x1, y1, r, g, b, a
    integer :: px0, py0, px1, py1, rr, gg, bb, aa
    px0 = max(1, min(4094, 2048 + x0)) * 16
    py0 = max(1, min(4094, 2048 + y0)) * 16
    px1 = max(1, min(4094, 2048 + x1)) * 16
    py1 = max(1, min(4094, 2048 + y1)) * 16
    rr  = max(0, min(255, r))
    gg  = max(0, min(255, g))
    bb  = max(0, min(255, b))
    aa  = max(0, min(128, a))
    call uw_sprite_batch_push(px0, py0, px1, py1, int(z'FFFFFF'), 255, &
                              0.0_c_float, 0.0_c_float, 0.0_c_float, 0.0_c_float, rr, gg, bb, aa)
  end subroutine uw_hud_emit_rect

  subroutine uw_hud_sprite_end()
    call uw_batch_end()
  end subroutine uw_hud_sprite_end

  subroutine uw_dma_end_and_kick(wait_vsync, qwc_out)
    logical, intent(in) :: wait_vsync
    integer, intent(out), optional :: qwc_out
    type(c_ptr) :: start_ptr
    integer(c_int64_t), pointer, volatile :: gs_csr
    integer(c_int64_t) :: t0, max_ticks, csr_val
    integer :: rc, disp_idx, total_qwc

    call uw_push_tail_qword(ior(2_c_int64_t, ishft(DMA_ID_END, 28)), 0_c_int64_t)
    call uw_push_tail_qword(gs_giftag(1, 1, 0, 0, 0, 1), GS_R_AD)
    call uw_push_tail_qword(1_c_int64_t, GS_R_FINISH)

    total_qwc = s_qidx
    if (present(qwc_out)) qwc_out = total_qwc

    call c_f_pointer(transfer(int(z'12001000', c_intptr_t), c_null_ptr), gs_csr)
    gs_csr = 2_c_int64_t

    start_ptr = c_loc(s_dma_buf(1, 1, s_cur_buf))
    call FlushCache(WRITEBACK_DCACHE)
    rc = dma_channel_send_chain(DMA_CHANNEL_GIF, start_ptr, 0_c_int, 0_c_int, 0_c_int)
    rc = dma_channel_wait(DMA_CHANNEL_GIF, 30000000_c_int)
    if (rc /= 0_c_int) then
      call ps2_log_line("FATAL: GIF DMAC wait timed out - aborting cleanly")
      rc = dma_channel_shutdown(DMA_CHANNEL_GIF, 0_c_int)
      stop 3
    end if

    t0 = ps2_timer_ticks()
    max_ticks = max(1_c_int64_t, ps2_timer_hz() / 2_c_int64_t)
    do
      csr_val = gs_csr
      if (iand(csr_val, 2_c_int64_t) /= 0_c_int64_t) exit
      if (ps2_timer_ticks() - t0 > max_ticks) then
        call ps2_log_line("FATAL: GS FINISH timeout - aborting cleanly")
        rc = dma_channel_shutdown(DMA_CHANNEL_GIF, 0_c_int)
        stop 4
      end if
    end do
    gs_csr = 2_c_int64_t

    if (wait_vsync) call uw_gs_present(wait_vblank=.true.)
  end subroutine uw_dma_end_and_kick

  subroutine uw_capture_tga(filename)
    character(len=*), intent(in) :: filename
    integer :: rc, shown_fb
    shown_fb = 3 - s_draw_fb
    call ps2_gs_screenshot(filename, g_fb(shown_fb), wait_finish=.true., status=rc)
  end subroutine uw_capture_tga

  subroutine uw_print_memory_map(steady_arena, end_arena)
    integer(c_size_t), intent(in), optional :: steady_arena, end_arena
    integer(c_intptr_t) :: edata_addr, end_addr
    integer(c_size_t) :: total_static, arena_cap, arena_used
    character(len=160) :: line

    edata_addr = transfer(c_loc(sym_edata), 0_c_intptr_t)
    end_addr   = transfer(c_loc(sym_end), 0_c_intptr_t)
    total_static = int(max(0_c_intptr_t, end_addr - int(z'00100000', c_intptr_t)), c_size_t)
    arena_cap = ps2_fortran_arena_capacity()
    arena_used = ps2_fortran_arena_used()

    call ps2_log_line("=== MEMORY MAP REPORT (EE RAM + GS eDRAM) ===")
    write(line, '(A,Z8.8,A,Z8.8,A,I0,A)') &
      "EE _edata=0x", edata_addr, " _end=0x", end_addr, " total_ee_image=", total_static / 1024, " KB (< 24576 KB limit)"
    call ps2_log_line(trim(line))
    write(line, '(A,I0,A,I0,A,I0,A)') &
      "EE DMA ring (double-buf)=", (size(s_dma_buf, kind=c_size_t) * 8_c_size_t) / 1024, &
      " KB  Fortran arena=", arena_used / 1024, "/", arena_cap / 1024, " KB"
    call ps2_log_line(trim(line))
    if (present(steady_arena) .and. present(end_arena)) then
      write(line, '(A,I0,A,I0,A,I0)') "EE Heap steady=", steady_arena, " B, at 60s=", end_arena, &
        " B, delta=", int(end_arena, c_int64_t) - int(steady_arena, c_int64_t)
      call ps2_log_line(trim(line))
    end if
    write(line, '(A,I0,A,I0,A,I0,A,I0,A)') &
      "GS eDRAM: FB0=", g_fb(1)%address, "w FB1=", g_fb(2)%address, "w Z24=", g_zb%address, &
      "w tex+clut_peak=", g_vram_peak_words, "w / 1048576w"
    call ps2_log_line(trim(line))
    write(line, '(A,I0,A)') "GS eDRAM utilization=", (g_vram_peak_words * 4) / 1024, " KB / 4096 KB"
    call ps2_log_line(trim(line))
  end subroutine uw_print_memory_map

end module uw_gs_dma
