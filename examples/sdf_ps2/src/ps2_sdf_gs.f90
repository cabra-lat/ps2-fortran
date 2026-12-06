!! Hardware Multi-Resolution (`480p`, `720p`, `1080i` + GT4 temporal jitter)
!! double-buffered pure-Fortran GIF DMA renderer for `sdf_ps2`.
module ps2_sdf_gs
  use, intrinsic :: iso_c_binding
  use, intrinsic :: iso_fortran_env, only: int32, int64, real32
  use ps2sdk
  implicit none
  private

  integer, public, parameter :: GS_RES_480P  = 1
  integer, public, parameter :: GS_RES_720P  = 2
  integer, public, parameter :: GS_RES_1080I = 3
  integer, public, parameter :: GS_RES_THUMB = 4

  integer,      public, protected, save :: g_scr_w = 960
  integer,      public, protected, save :: g_scr_h = 540
  real(real32), public, protected, save :: g_scr_aspect = 16.0_real32 / 9.0_real32
  logical,      public, protected, save :: g_1080i_jitter = .true.

  integer, parameter :: CHAIN_CAP_QWORDS = 65536

  type(ps2_dma_chain_t), save :: s_chain
  logical, save :: s_dma_inited = .false.
  logical, save :: s_z_abe = .false.
  integer, save :: s_draw_fb = 2
  integer, save :: s_res_mode = GS_RES_1080I
  integer, save :: s_jitter_phase = 0

  type(framebuffer_t), public, save :: g_fb(2)
  type(zbuffer_t),     public, save :: g_zb
  integer(c_int),      public, save :: g_tex_hero  = 0
  integer(c_int),      public, save :: g_tex_orb   = 0
  integer(c_int),      public, save :: g_tex_floor = 0
  integer(c_int),      public, save :: g_tex_shad  = 0

  ! 5x7 ASCII bitmap font (codes 32..95, 7 rows each, MSB=col 0 bit 4)
  integer, parameter :: FONT_5X7(7, 64) = reshape([ &
    0,  0,  0,  0,  0,  0,  0,  & ! 32 ' '
    4,  4,  4,  4,  0,  0,  4,  & ! 33 '!'
   10, 10,  0,  0,  0,  0,  0,  & ! 34 '"'
   10, 31, 10, 10, 31, 10,  0,  & ! 35 '#'
    4, 15, 20, 14,  5, 30,  4,  & ! 36 '$'
   24, 25,  2,  4,  8, 19,  3,  & ! 37 '%'
   12, 18, 20,  8, 21, 18, 13,  & ! 38 '&'
    4,  4,  0,  0,  0,  0,  0,  & ! 39 '''
    2,  4,  8,  8,  8,  4,  2,  & ! 40 '('
    8,  4,  2,  2,  2,  4,  8,  & ! 41 ')'
    0, 10,  4, 31,  4, 10,  0,  & ! 42 '*'
    0,  4,  4, 31,  4,  4,  0,  & ! 43 '+'
    0,  0,  0,  0,  4,  4,  8,  & ! 44 ','
    0,  0,  0, 31,  0,  0,  0,  & ! 45 '-'
    0,  0,  0,  0,  0, 12, 12,  & ! 46 '.'
    0,  1,  2,  4,  8, 16,  0,  & ! 47 '/'
   14, 17, 19, 21, 25, 17, 14,  & ! 48 '0'
    4, 12,  4,  4,  4,  4, 14,  & ! 49 '1'
   14, 17,  1,  2,  4,  8, 31,  & ! 50 '2'
   31,  2,  4,  2,  1, 17, 14,  & ! 51 '3'
    2,  6, 10, 18, 31,  2,  2,  & ! 52 '4'
   31, 16, 30,  1,  1, 17, 14,  & ! 53 '5'
    6,  8, 16, 30, 17, 17, 14,  & ! 54 '6'
   31,  1,  2,  4,  8,  8,  8,  & ! 55 '7'
   14, 17, 17, 14, 17, 17, 14,  & ! 56 '8'
   14, 17, 17, 15,  1,  2, 12,  & ! 57 '9'
    0, 12, 12,  0, 12, 12,  0,  & ! 58 ':'
    0, 12, 12,  0, 12,  4,  8,  & ! 59 ';'
    2,  4,  8, 16,  8,  4,  2,  & ! 60 '<'
    0,  0, 31,  0, 31,  0,  0,  & ! 61 '='
    8,  4,  2,  1,  2,  4,  8,  & ! 62 '>'
   14, 17,  1,  2,  4,  0,  4,  & ! 63 '?'
   14, 17, 23, 21, 23, 16, 14,  & ! 64 '@'
   14, 17, 17, 31, 17, 17, 17,  & ! 65 'A'
   30, 17, 17, 30, 17, 17, 30,  & ! 66 'B'
   14, 17, 16, 16, 16, 17, 14,  & ! 67 'C'
   30, 17, 17, 17, 17, 17, 30,  & ! 68 'D'
   31, 16, 16, 30, 16, 16, 31,  & ! 69 'E'
   31, 16, 16, 30, 16, 16, 16,  & ! 70 'F'
   14, 17, 16, 23, 17, 17, 15,  & ! 71 'G'
   17, 17, 17, 31, 17, 17, 17,  & ! 72 'H'
   14,  4,  4,  4,  4,  4, 14,  & ! 73 'I'
    7,  2,  2,  2,  2, 18, 12,  & ! 74 'J'
   17, 18, 20, 24, 20, 18, 17,  & ! 75 'K'
   16, 16, 16, 16, 16, 16, 31,  & ! 76 'L'
   17, 27, 21, 21, 17, 17, 17,  & ! 77 'M'
   17, 25, 21, 19, 17, 17, 17,  & ! 78 'N'
   14, 17, 17, 17, 17, 17, 14,  & ! 79 'O'
   30, 17, 17, 30, 16, 16, 16,  & ! 80 'P'
   14, 17, 17, 17, 21, 18, 13,  & ! 81 'Q'
   30, 17, 17, 30, 20, 18, 17,  & ! 82 'R'
   15, 16, 16, 14,  1,  1, 30,  & ! 83 'S'
   31,  4,  4,  4,  4,  4,  4,  & ! 84 'T'
   17, 17, 17, 17, 17, 17, 14,  & ! 85 'U'
   17, 17, 17, 17, 17, 10,  4,  & ! 86 'V'
   17, 17, 17, 21, 21, 21, 10,  & ! 87 'W'
   17, 17, 10,  4, 10, 17, 17,  & ! 88 'X'
   17, 17, 10,  4,  4,  4,  4,  & ! 89 'Y'
   31,  1,  2,  4,  8, 16, 31,  & ! 90 'Z'
   14,  8,  8,  8,  8,  8, 14,  & ! 91 '['
    0, 16,  8,  4,  2,  1,  0,  & ! 92 '\'
   14,  2,  2,  2,  2,  2, 14,  & ! 93 ']'
    4, 10, 17,  0,  0,  0,  0,  & ! 94 '^'
    0,  0,  0,  0,  0,  0, 31   & ! 95 '_'
  ], [7, 64])

  public :: sdf_gs_init, sdf_gs_upload_tex32
  public :: sdf_gs_set_1080i_jitter, sdf_gs_set_xyoffset
  public :: sdf_gs_begin_frame, sdf_gs_draw_floor_strips, sdf_gs_draw_fog_veil
  public :: sdf_gs_draw_world_quad_tex
  public :: sdf_gs_line_begin, sdf_gs_line_push, sdf_gs_line_end
  public :: sdf_gs_tri_begin, sdf_gs_tri_push, sdf_gs_tri_end
  public :: sdf_gs_tri_z_begin, sdf_gs_tri_z_push, sdf_gs_tri_z_end, sdf_gs_draw_mesh_z
  public :: ps2_gs_emit_tris_dma, sdf_gs_draw_mesh_packed, sdf_gs_draw_fog_quad
  public :: sdf_gs_sprite_begin, sdf_gs_sprite_rect, sdf_gs_draw_hud_text, sdf_gs_sprite_end
  public :: sdf_gs_batch_end, sdf_gs_end_and_present, sdf_gs_capture_tga

contains

  subroutine sdf_gs_set_1080i_jitter(enabled)
    logical, intent(in) :: enabled
    g_1080i_jitter = enabled
  end subroutine sdf_gs_set_1080i_jitter

  subroutine sdf_gs_set_xyoffset(ofx16, ofy16)
    integer, intent(in) :: ofx16, ofy16
    if (s_chain%batch_gif_idx > 0) call sdf_gs_batch_end()
    call s_chain%cnt_begin()
    call s_chain%push_qw(gs_giftag(1, 0, 0, 0, 0, 1), GS_R_AD)
    call s_chain%push_qw(gs_xyoffset_bits(ofx16, ofy16), GS_R_XYOFFSET1)
    call s_chain%cnt_end()
  end subroutine sdf_gs_set_xyoffset

  subroutine build_static_textures()
    integer(c_int32_t), target :: tex64(64 * 64)
    integer :: ix, iy, r, g, b, a
    real(real32) :: uf, vf, dmaj, dmin, wmaj, wmin, chk, fx, fy, r2

    ! Floor 64x64 procedural grid tile (repeating crisp slate tiles + glowing grid lines)
    do iy = 0, 63
      vf = real(iy, real32) + 0.5_real32
      do ix = 0, 63
        uf = real(ix, real32) + 0.5_real32
        dmaj = min(min(uf, 64.0_real32 - uf), min(vf, 64.0_real32 - vf))
        dmin = min(abs(uf - 32.0_real32), abs(vf - 32.0_real32))
        wmaj = max(0.0_real32, min(1.0_real32, (2.2_real32 - dmaj) / 1.7_real32))
        wmin = max(0.0_real32, min(1.0_real32, (1.4_real32 - dmin) / 1.0_real32))
        chk  = merge(1.00_real32, 0.85_real32, (ix < 32) .eqv. (iy < 32))
        r = nint((20.0_real32 * chk) * (1.0_real32 - wmaj) + 92.0_real32 * wmaj + 12.0_real32 * wmin)
        g = nint((32.0_real32 * chk) * (1.0_real32 - wmaj) + 168.0_real32 * wmaj + 24.0_real32 * wmin)
        b = nint((54.0_real32 * chk) * (1.0_real32 - wmaj) + 235.0_real32 * wmaj + 42.0_real32 * wmin)
        r = min(255, max(0, r))
        g = min(255, max(0, g))
        b = min(255, max(0, b))
        tex64(iy * 64 + ix + 1) = ior(r, ior(ishft(g, 8), ior(ishft(b, 16), ishft(128, 24))))
      end do
    end do
    call ps2_gs_upload_texture_ptr(c_loc(tex64(1)), 64, 64, GS_PSM_32, int(g_tex_floor), dest_width=64)

    ! Radial Gaussian soft drop-shadow texture (zero-alpha outer ring guarantees clean borders)
    do iy = 0, 63
      fy = (real(iy, real32) + 0.5_real32) / 32.0_real32 - 1.0_real32
      do ix = 0, 63
        fx = (real(ix, real32) + 0.5_real32) / 32.0_real32 - 1.0_real32
        r2 = fx * fx + fy * fy
        if (r2 >= 0.88_real32) then
          tex64(iy * 64 + ix + 1) = 0_c_int32_t
        else
          wmaj = (1.0_real32 - r2 / 0.88_real32)
          a = nint(128.0_real32 * wmaj * wmaj)
          tex64(iy * 64 + ix + 1) = ior(8, ior(ishft(14, 8), ior(ishft(26, 16), ishft(a, 24))))
        end if
      end do
    end do
    call ps2_gs_upload_texture_ptr(c_loc(tex64(1)), 64, 64, GS_PSM_32, int(g_tex_shad), dest_width=64)
  end subroutine build_static_textures

  subroutine sdf_gs_init(res_mode)
    integer, optional, intent(in) :: res_mode
    integer(c_int) :: dummy, i, fb_psm, zb_psm, alloc_h, gmode, ginter, gff
    integer :: rmode, dx, dy, magh, dh1, dh2
    character(len=128) :: msg

    rmode = GS_RES_1080I
    if (present(res_mode)) rmode = res_mode
    s_res_mode = rmode
    s_jitter_phase = 0

    if (.not. s_dma_inited) then
      call s_chain%init(CHAIN_CAP_QWORDS)
      dummy = dma_channel_initialize(DMA_CHANNEL_GIF, c_null_ptr, 0_c_int)
      call dma_channel_fast_waits(DMA_CHANNEL_GIF)
      s_dma_inited = .true.
    else
      call graph_wait_vsync()
      call graph_disable_output()
    end if

    select case (rmode)
      case (GS_RES_THUMB)
        g_scr_w = 256; g_scr_h = 160; alloc_h = 160
        g_scr_aspect = real(g_scr_w, real32) / real(g_scr_h, real32)
        fb_psm = GS_PSM_32; zb_psm = GS_ZBUF_24
        ginter = GRAPH_MODE_NONINTERLACED; gmode = GRAPH_MODE_HDTV_480P; gff = GRAPH_MODE_FRAME
        dx = 232 + 80; dy = 35 + 16; magh = 2; dh1 = 159; dh2 = 159
      case (GS_RES_480P)
        g_scr_w = 640; g_scr_h = 448; alloc_h = 448
        g_scr_aspect = real(g_scr_w, real32) / real(g_scr_h, real32)
        fb_psm = GS_PSM_32; zb_psm = GS_ZBUF_24
        ginter = GRAPH_MODE_NONINTERLACED; gmode = GRAPH_MODE_HDTV_480P; gff = GRAPH_MODE_FRAME
        dx = 232 + 80; dy = 35 + 16; magh = 1; dh1 = 447; dh2 = 447
      case (GS_RES_720P)
        g_scr_w = 640; g_scr_h = 720; alloc_h = 768
        g_scr_aspect = 16.0_real32 / 9.0_real32
        fb_psm = GS_PSM_16; zb_psm = GS_ZBUF_16
        ginter = GRAPH_MODE_NONINTERLACED; gmode = GRAPH_MODE_HDTV_720P; gff = GRAPH_MODE_FRAME
        dx = 420; dy = 40; magh = 1; dh1 = 719; dh2 = 719
      case default
        g_scr_w = 960; g_scr_h = 540; alloc_h = 576
        g_scr_aspect = 16.0_real32 / 9.0_real32
        fb_psm = GS_PSM_16; zb_psm = GS_ZBUF_16
        ginter = GRAPH_MODE_INTERLACED; gmode = GRAPH_MODE_HDTV_1080I; gff = GRAPH_MODE_FIELD
        dx = 300; dy = 120; magh = 1; dh1 = 539; dh2 = 538
    end select

    call graph_vram_clear()
    do i = 1, 2
      g_fb(i)%width   = int(g_scr_w, c_int32_t)
      g_fb(i)%height  = int(g_scr_h, c_int32_t)
      g_fb(i)%mask    = 0_c_int32_t
      g_fb(i)%psm     = fb_psm
      g_fb(i)%address = graph_vram_allocate(g_fb(i)%width, alloc_h, g_fb(i)%psm, GRAPH_ALIGN_PAGE)
    end do
    g_zb%enable  = DRAW_ENABLE
    g_zb%mask    = 0_c_int32_t
    g_zb%method  = ZTEST_METHOD_GREATER_EQUAL
    g_zb%zsm     = zb_psm
    g_zb%address = graph_vram_allocate(g_fb(1)%width, alloc_h, g_zb%zsm, GRAPH_ALIGN_PAGE)

    g_tex_hero  = graph_vram_allocate(128_c_int, 128_c_int, GS_PSM_32, GRAPH_ALIGN_BLOCK)
    g_tex_orb   = graph_vram_allocate( 64_c_int,  64_c_int, GS_PSM_32, GRAPH_ALIGN_BLOCK)
    g_tex_floor = graph_vram_allocate( 64_c_int,  64_c_int, GS_PSM_32, GRAPH_ALIGN_BLOCK)
    g_tex_shad  = graph_vram_allocate( 64_c_int,  64_c_int, GS_PSM_32, GRAPH_ALIGN_BLOCK)
    write(msg, '(A,I0,A,I0,A,7I9)') "SDF_GS init ", g_scr_w, "x", g_scr_h, " VRAM:", &
      g_fb(1)%address, g_fb(2)%address, g_zb%address, g_tex_hero, g_tex_orb, g_tex_floor, g_tex_shad
    call ps2_log_line(trim(msg))

    dummy = graph_set_mode(ginter, gmode, gff, GRAPH_DISABLE)
    dummy = graph_set_screen(int(merge(80, 0, rmode == GS_RES_480P), c_int), &
                             int(merge(16, 0, rmode == GS_RES_480P), c_int), &
                             int(g_scr_w, c_int), int(g_scr_h, c_int))
    call ps2_gs_set_disp_regs(dx, dy, magh, 0, g_scr_w * (magh + 1) - 1, dh1, dh2)
    call graph_set_bgcolor(0_c_int8_t, 0_c_int8_t, 0_c_int8_t)
    call graph_set_framebuffer(0_c_int, g_fb(1)%address, g_fb(1)%width, g_fb(1)%psm, 0_c_int, 0_c_int)
    call graph_set_framebuffer(1_c_int, g_fb(1)%address, g_fb(1)%width, g_fb(1)%psm, 0_c_int, 0_c_int)
    s_draw_fb = 2
    s_chain%cur_buf = 1
    call build_static_textures()
    call graph_wait_vsync()
    call graph_enable_output()
  end subroutine sdf_gs_init

  subroutine sdf_gs_upload_tex32(vram_addr, pixels, w, h, dest_stride)
    integer(c_int), intent(in) :: vram_addr, w, h, dest_stride
    integer(c_int32_t), target, intent(in) :: pixels(w * h)
    integer(c_int) :: dummy
    call FlushCache(WRITEBACK_DCACHE)
    call ps2_gs_upload_texture_ptr(c_loc(pixels(1)), int(w), int(h), GS_PSM_32, int(vram_addr), &
      dest_width=int(dest_stride), sync_dcache=.true.)
    dummy = dma_channel_wait(DMA_CHANNEL_GIF, 30000000_c_int)
  end subroutine sdf_gs_upload_tex32

  subroutine sdf_gs_begin_frame(py_horiz, r_top, g_top, b_top, r_hor, g_hor, b_hor, r_bot, g_bot, b_bot)
    integer, intent(in) :: py_horiz, r_top, g_top, b_top, r_hor, g_hor, b_hor, r_bot, g_bot, b_bot
    integer(c_int64_t) :: d_frame, d_zbuf, d_xy, d_scis, d_test_off, prim_bg
    integer :: x0, x1, y0, yh, y1, ofx16, ofy16

    call s_chain%begin_frame()
    call s_chain%cnt_begin()

    if (s_res_mode == GS_RES_1080I .and. g_1080i_jitter) then
      ! GT4-style temporal sub-pixel jitter across consecutive 1080i fields (+/-0.25px X, +/-0.5px Y)
      s_jitter_phase = 1 - s_jitter_phase
      if (s_jitter_phase == 0) then
        ofx16 = 2048 * 16 - 4
        ofy16 = 2048 * 16 - 8
      else
        ofx16 = 2048 * 16 + 4
        ofy16 = 2048 * 16 + 8
      end if
    else
      ofx16 = 2048 * 16
      ofy16 = 2048 * 16
    end if

    d_frame = gs_frame_bits(g_fb(s_draw_fb)%address, g_fb(s_draw_fb)%width, &
                            g_fb(s_draw_fb)%psm, g_fb(s_draw_fb)%mask)
    d_zbuf  = gs_zbuf_bits(g_zb%address, g_zb%zsm)
    d_xy    = gs_xyoffset_bits(ofx16, ofy16)
    d_scis  = gs_scissor_bits(0, g_scr_w - 1, 0, g_scr_h - 1)
    d_test_off = gs_test_bits(0, 1, 0, 0, 1, 1)

    call s_chain%push_qw(gs_giftag(13, 0, 0, 0, 0, 1), GS_R_AD)
    call s_chain%push_qw(d_frame, GS_R_FRAME_1)
    call s_chain%push_qw(d_zbuf,  GS_R_ZBUF_1)
    call s_chain%push_qw(1_c_int64_t, GS_R_PRMODECONT)
    call s_chain%push_qw(d_xy,    GS_R_XYOFFSET1)
    call s_chain%push_qw(d_scis,  GS_R_SCISSOR_1)
    call s_chain%push_qw(d_test_off, GS_R_TEST_1)
    call s_chain%push_qw(0_c_int64_t, GS_R_PABE)
    call s_chain%push_qw(1_c_int64_t, GS_R_COLCLAMP)
    if (g_fb(1)%psm == GS_PSM_16) then
      call s_chain%push_qw(1_c_int64_t, GS_R_DTHE)
      call s_chain%push_qw(int(z'6273041573621504', c_int64_t), GS_R_DIMX)
      call s_chain%push_qw(int(z'44', c_int64_t), GS_R_ALPHA_1)
      call s_chain%push_qw(1_c_int64_t, GS_R_FBA_1)
    else
      call s_chain%push_qw(0_c_int64_t, GS_R_DTHE)
      call s_chain%push_qw(0_c_int64_t, GS_R_DIMX)
      call s_chain%push_qw(int(z'44', c_int64_t), GS_R_ALPHA_1)
      call s_chain%push_qw(0_c_int64_t, GS_R_FBA_1)
    end if
    call s_chain%push_qw(ior(0_c_int64_t, ishft(128_c_int64_t, 16)), GS_R_TEXA)

    ! Sky gradient + ground base padded by 1px so sub-pixel XYOFFSET jitter never leaves edge gaps
    prim_bg = gs_prim_bits(4, 1, 0, 0, 0, 0, 0, 0, 0) ! PRIM_TRISTRIP
    x0 = (2048 - 1) * 16; x1 = (2048 + g_scr_w + 1) * 16
    y0 = (2048 - 1) * 16
    yh = (2048 + max(1, min(g_scr_h - 1, py_horiz))) * 16
    y1 = (2048 + g_scr_h + 1) * 16

    call s_chain%push_qw(gs_giftag(1, 0, 0, 0, 0, 1), GS_R_AD)
    call s_chain%push_qw(prim_bg, GS_R_PRIM)
    call s_chain%push_qw(gs_giftag(6, 0, 0, 0, 1, 2), ior(GS_R_RGBAQ, ishft(GS_R_XYZF2, 4)))
    call s_chain%push_qw(gs_rgbaq_bits(r_top, g_top, b_top, 128), gs_xyzf_bits(x0, y0, 1))
    call s_chain%push_qw(gs_rgbaq_bits(r_top, g_top, b_top, 128), gs_xyzf_bits(x1, y0, 1))
    call s_chain%push_qw(gs_rgbaq_bits(r_hor, g_hor, b_hor, 128), gs_xyzf_bits(x0, yh, 1))
    call s_chain%push_qw(gs_rgbaq_bits(r_hor, g_hor, b_hor, 128), gs_xyzf_bits(x1, yh, 1))
    call s_chain%push_qw(gs_rgbaq_bits(r_bot, g_bot, b_bot, 128), gs_xyzf_bits(x0, y1, 1))
    call s_chain%push_qw(gs_rgbaq_bits(r_bot, g_bot, b_bot, 128), gs_xyzf_bits(x1, y1, 1))
    call s_chain%cnt_end()
  end subroutine sdf_gs_begin_frame

  subroutine sdf_gs_draw_fog_veil(py_horiz, py_fade_end, r_hor, g_hor, b_hor)
    integer, intent(in) :: py_horiz, py_fade_end, r_hor, g_hor, b_hor
    integer :: x0, x1, yh, yf
    integer(c_int64_t) :: prim_veil
    if (s_chain%batch_gif_idx > 0) call sdf_gs_batch_end()
    call s_chain%cnt_begin()
    prim_veil = gs_prim_bits(4, 1, 0, 0, 1, 0, 0, 0, 0) ! PRIM_TRISTRIP + ABE
    x0 = (2048 - 1) * 16; x1 = (2048 + g_scr_w + 1) * 16
    yh = (2048 + max(0, py_horiz - 2)) * 16
    yf = (2048 + max(py_horiz + 4, py_fade_end)) * 16
    call s_chain%push_qw(gs_giftag(1, 0, 0, 0, 0, 1), GS_R_AD)
    call s_chain%push_qw(prim_veil, GS_R_PRIM)
    call s_chain%push_qw(gs_giftag(4, 0, 0, 0, 1, 2), ior(GS_R_RGBAQ, ishft(GS_R_XYZF2, 4)))
    call s_chain%push_qw(gs_rgbaq_bits(r_hor, g_hor, b_hor, 128), gs_xyzf_bits(x0, yh, 2))
    call s_chain%push_qw(gs_rgbaq_bits(r_hor, g_hor, b_hor, 128), gs_xyzf_bits(x1, yh, 2))
    call s_chain%push_qw(gs_rgbaq_bits(r_hor, g_hor, b_hor,   0), gs_xyzf_bits(x0, yf, 2))
    call s_chain%push_qw(gs_rgbaq_bits(r_hor, g_hor, b_hor,   0), gs_xyzf_bits(x1, yf, 2))
    call s_chain%cnt_end()
  end subroutine sdf_gs_draw_fog_veil

  subroutine sdf_gs_draw_fog_quad(x0, y0, x1, y1, x2, y2, x3, y3, r_hor, g_hor, b_hor)
    integer, intent(in) :: x0, y0, x1, y1, x2, y2, x3, y3, r_hor, g_hor, b_hor
    integer(c_int64_t) :: prim_veil
    if (s_chain%batch_gif_idx > 0) call sdf_gs_batch_end()
    call s_chain%cnt_begin()
    prim_veil = gs_prim_bits(4, 1, 0, 0, 1, 0, 0, 0, 0) ! PRIM_TRISTRIP + ABE
    call s_chain%push_qw(gs_giftag(1, 0, 0, 0, 0, 1), GS_R_AD)
    call s_chain%push_qw(prim_veil, GS_R_PRIM)
    call s_chain%push_qw(gs_giftag(4, 0, 0, 0, 1, 2), ior(GS_R_RGBAQ, ishft(GS_R_XYZF2, 4)))
    call s_chain%push_qw(gs_rgbaq_bits(r_hor, g_hor, b_hor, 128), gs_xyzf_bits(x0, y0, 2))
    call s_chain%push_qw(gs_rgbaq_bits(r_hor, g_hor, b_hor, 128), gs_xyzf_bits(x1, y1, 2))
    call s_chain%push_qw(gs_rgbaq_bits(r_hor, g_hor, b_hor,   0), gs_xyzf_bits(x2, y2, 2))
    call s_chain%push_qw(gs_rgbaq_bits(r_hor, g_hor, b_hor,   0), gs_xyzf_bits(x3, y3, 2))
    call s_chain%cnt_end()
  end subroutine sdf_gs_draw_fog_quad

  subroutine push_stq_vertex_pair(ua, va, xa, ya, zca, ra, ga, ba, aa, &
                                  ub, vb, xb, yb, zcb, rb, gb, bb, ab)
    real(real32), intent(in) :: ua, va, zca, ub, vb, zcb
    integer,      intent(in) :: xa, ya, ra, ga, ba, aa, xb, yb, rb, gb, bb, ab
    real(c_float) :: qa, sa, ta, qb, sb, tb
    integer :: za, zb
    qa = 1.0_c_float / max(0.25_real32, zca)
    sa = real(ua, c_float) * qa
    ta = real(va, c_float) * qa
    za = max(1, min(65530, nint(65530.0_real32 * 0.4_real32 / max(0.4_real32, zca))))
    qb = 1.0_c_float / max(0.25_real32, zcb)
    sb = real(ub, c_float) * qb
    tb = real(vb, c_float) * qb
    zb = max(1, min(65530, nint(65530.0_real32 * 0.4_real32 / max(0.4_real32, zcb))))
    call s_chain%push_qw(gs_st_bits(sa, ta), gs_rgbaq_bits(ra, ga, ba, aa, qa))
    call s_chain%push_qw(gs_xyzf_bits(xa, ya, za), gs_st_bits(sb, tb))
    call s_chain%push_qw(gs_rgbaq_bits(rb, gb, bb, ab, qb), gs_xyzf_bits(xb, yb, zb))
  end subroutine push_stq_vertex_pair

  subroutine sdf_gs_draw_floor_strips(n_rows, ul, vl, x16l, y16l, zcl, ur, vr, x16r, y16r, zcr, rgb_row)
    integer,      intent(in) :: n_rows, x16l(n_rows), y16l(n_rows), x16r(n_rows), y16r(n_rows), rgb_row(3, n_rows)
    real(real32), intent(in) :: ul(n_rows), vl(n_rows), zcl(n_rows), ur(n_rows), vr(n_rows), zcr(n_rows)
    integer(c_int64_t) :: d_tex0, d_tex1, d_test, prim
    integer :: k

    if (n_rows < 2) return
    if (s_chain%batch_gif_idx > 0) call sdf_gs_batch_end()
    call s_chain%cnt_begin()

    d_tex0 = gs_tex0_bits(int(g_tex_floor / 64), 1, 6, 6)
    d_tex1 = ior(ishft(1_c_int64_t, 5), ishft(1_c_int64_t, 6)) ! bilinear
    d_test = gs_test_bits(0, 1, 0, 0, 1, 1) ! ATST=OFF, ZTEST=ALWAYS
    prim   = gs_prim_bits(4, 1, 1, 0, 0, 0, 0, 0, 0) ! PRIM_TRISTRIP, IIP=1, TME=1, STQ

    call s_chain%push_qw(gs_giftag(6, 0, 0, 0, 0, 1), GS_R_AD)
    call s_chain%push_qw(0_c_int64_t, GS_R_TEXFLUSH)
    call s_chain%push_qw(d_test,      GS_R_TEST_1)
    call s_chain%push_qw(d_tex0,      GS_R_TEX0_1)
    call s_chain%push_qw(d_tex1,      GS_R_TEX1_1)
    call s_chain%push_qw(0_c_int64_t, GS_R_CLAMP_1)
    call s_chain%push_qw(prim,        GS_R_PRIM)

    call s_chain%push_qw(gs_giftag(2 * n_rows, 0, 0, 0, 1, 3), &
      ior(GS_R_ST, ior(ishft(GS_R_RGBAQ, 4), ishft(GS_R_XYZF2, 8))))
    do k = 1, n_rows
      call push_stq_vertex_pair( &
        ul(k), vl(k), x16l(k), y16l(k), zcl(k), rgb_row(1, k), rgb_row(2, k), rgb_row(3, k), 128, &
        ur(k), vr(k), x16r(k), y16r(k), zcr(k), rgb_row(1, k), rgb_row(2, k), rgb_row(3, k), 128)
    end do
    call s_chain%cnt_end()
  end subroutine sdf_gs_draw_floor_strips

  subroutine sdf_gs_draw_world_quad_tex(vram_addr, tbw_pix, log2_tw, log2_th, &
      u_coords, v_coords, x16, y16, zc, r, g, b, a, enable_abe, enable_atest, clamp_st)
    integer(c_int), intent(in) :: vram_addr, tbw_pix, log2_tw, log2_th
    real(real32),   intent(in) :: u_coords(4), v_coords(4), zc(4)
    integer,        intent(in) :: x16(4), y16(4), r, g, b, a
    logical,        intent(in) :: enable_abe, enable_atest, clamp_st
    integer(c_int64_t) :: d_tex0, d_tex1, d_clamp, d_test, prim
    integer :: tbw

    if (s_chain%batch_gif_idx > 0) call sdf_gs_batch_end()
    call s_chain%cnt_begin()

    tbw = max(1, tbw_pix / 64)
    d_tex0 = gs_tex0_bits(int(vram_addr / 64), tbw, int(log2_tw), int(log2_th))
    d_tex1 = ior(ishft(1_c_int64_t, 5), ishft(1_c_int64_t, 6)) ! bilinear
    d_clamp = merge(ior(1_c_int64_t, ishft(1_c_int64_t, 2)), 0_c_int64_t, clamp_st)
    if (enable_atest) then
      d_test = gs_test_bits(1, 6, 3, 0, 1, 1) ! ATST=GREATER(3), ZTEST=ALWAYS
    else
      d_test = gs_test_bits(0, 1, 0, 0, 1, 1) ! ATST=OFF, ZTEST=ALWAYS
    end if
    prim = gs_prim_bits(4, 0, 1, 0, merge(1, 0, enable_abe), 0, 0, 0, 0) ! PRIM_TRISTRIP, STQ

    call s_chain%push_qw(gs_giftag(6, 0, 0, 0, 0, 1), GS_R_AD)
    call s_chain%push_qw(0_c_int64_t, GS_R_TEXFLUSH)
    call s_chain%push_qw(d_test,      GS_R_TEST_1)
    call s_chain%push_qw(d_tex0,      GS_R_TEX0_1)
    call s_chain%push_qw(d_tex1,      GS_R_TEX1_1)
    call s_chain%push_qw(d_clamp,     GS_R_CLAMP_1)
    call s_chain%push_qw(prim,        GS_R_PRIM)

    call s_chain%push_qw(gs_giftag(4, 0, 0, 0, 1, 3), &
      ior(GS_R_ST, ior(ishft(GS_R_RGBAQ, 4), ishft(GS_R_XYZF2, 8))))
    call push_stq_vertex_pair(u_coords(1), v_coords(1), x16(1), y16(1), zc(1), r, g, b, a, &
                              u_coords(2), v_coords(2), x16(2), y16(2), zc(2), r, g, b, a)
    call push_stq_vertex_pair(u_coords(3), v_coords(3), x16(3), y16(3), zc(3), r, g, b, a, &
                              u_coords(4), v_coords(4), x16(4), y16(4), zc(4), r, g, b, a)
    call s_chain%cnt_end()
  end subroutine sdf_gs_draw_world_quad_tex

  subroutine sdf_gs_batch_end()
    call s_chain%batch_end()
  end subroutine sdf_gs_batch_end

  subroutine prim_batch_begin(prim_id, aa1)
    integer, intent(in) :: prim_id, aa1
    call s_chain%batch_begin( &
      gs_test_bits(0, 1, 0, 0, 1, 1), &
      gs_prim_bits(prim_id, 1, 0, 0, 1, aa1, 0, 0, 0))
  end subroutine prim_batch_begin

  subroutine sdf_gs_line_begin()
    call prim_batch_begin(1, 1)
  end subroutine sdf_gs_line_begin

  subroutine sdf_gs_tri_begin()
    call prim_batch_begin(3, 0)
  end subroutine sdf_gs_tri_begin

  subroutine sdf_gs_line_push(r0, g0, b0, a0, x0, y0, r1, g1, b1, a1, x1, y1)
    integer, intent(in) :: r0, g0, b0, a0, x0, y0, r1, g1, b1, a1, x1, y1
    if (s_chain%batch_nloop + 2 > 16000) then
      call sdf_gs_line_end()
      call sdf_gs_line_begin()
    end if
    if (s_chain%qidx + 4 >= s_chain%data_limit) return
    call s_chain%push_qw(gs_rgbaq_bits(r0, g0, b0, a0), gs_xyzf_bits(x0, y0, 100))
    call s_chain%push_qw(gs_rgbaq_bits(r1, g1, b1, a1), gs_xyzf_bits(x1, y1, 100))
    s_chain%batch_nloop = s_chain%batch_nloop + 2
  end subroutine sdf_gs_line_push

  subroutine sdf_gs_tri_push(r0, g0, b0, a0, x0, y0, r1, g1, b1, a1, x1, y1, r2, g2, b2, a2, x2, y2)
    integer, intent(in) :: r0, g0, b0, a0, x0, y0, r1, g1, b1, a1, x1, y1, r2, g2, b2, a2, x2, y2
    if (s_chain%batch_nloop + 3 > 16000) then
      call sdf_gs_tri_end()
      call sdf_gs_tri_begin()
    end if
    if (s_chain%qidx + 5 >= s_chain%data_limit) return
    call s_chain%push_qw(gs_rgbaq_bits(r0, g0, b0, a0), gs_xyzf_bits(x0, y0, 100))
    call s_chain%push_qw(gs_rgbaq_bits(r1, g1, b1, a1), gs_xyzf_bits(x1, y1, 100))
    call s_chain%push_qw(gs_rgbaq_bits(r2, g2, b2, a2), gs_xyzf_bits(x2, y2, 100))
    s_chain%batch_nloop = s_chain%batch_nloop + 3
  end subroutine sdf_gs_tri_push

  subroutine sdf_gs_line_end()
    call s_chain%batch_end()
  end subroutine sdf_gs_line_end

  subroutine sdf_gs_tri_end()
    call s_chain%batch_end()
  end subroutine sdf_gs_tri_end

  subroutine sdf_gs_sprite_begin()
    ! Keep 2D HUD sprites locked to crisp unjittered integer pixel grid in 1080i
    if (s_res_mode == GS_RES_1080I .and. g_1080i_jitter) then
      call s_chain%batch_begin( &
        gs_test_bits(0, 1, 0, 0, 1, 1), &
        gs_prim_bits(6, 1, 0, 0, 1, 0, 0, 0, 0), &
        xyoffset_bits=gs_xyoffset_bits(2048 * 16, 2048 * 16))
    else
      call prim_batch_begin(6, 0)
    end if
  end subroutine sdf_gs_sprite_begin

  subroutine sdf_gs_sprite_rect(x0, y0, x1, y1, r, g, b, a)
    integer, intent(in) :: x0, y0, x1, y1, r, g, b, a
    integer(c_int64_t) :: col
    integer :: px0, py0, px1, py1
    if (s_chain%batch_gif_idx <= 0) call sdf_gs_sprite_begin()
    if (s_chain%batch_nloop + 2 > 16000 .or. s_chain%qidx + 4 >= s_chain%data_limit) then
      call sdf_gs_sprite_end()
      call sdf_gs_sprite_begin()
    end if
    if (s_chain%qidx + 4 >= s_chain%data_limit) return
    px0 = max(1, min(4094, 2048 + x0)) * 16
    py0 = max(1, min(4094, 2048 + y0)) * 16
    px1 = max(1, min(4094, 2048 + x1)) * 16
    py1 = max(1, min(4094, 2048 + y1)) * 16
    col = gs_rgbaq_bits(r, g, b, a)
    call s_chain%push_qw(col, gs_xyzf_bits(px0, py0, 100))
    call s_chain%push_qw(col, gs_xyzf_bits(px1, py1, 100))
    s_chain%batch_nloop = s_chain%batch_nloop + 2
  end subroutine sdf_gs_sprite_rect

  subroutine sdf_gs_draw_hud_text(x0, y0, sx, sy, r, g, b, a, str)
    integer,          intent(in) :: x0, y0, sx, sy, r, g, b, a
    character(len=*), intent(in) :: str
    integer :: len_s, i, ch, idx, gx, row, col, c0, adv
    integer :: px0, px1, py0, py1, bits, max_v, emitted
    integer(int64) :: rgbaq, zf_bits, y16_0, y16_1, x16_0, x16_1

    len_s = min(128, len_trim(str))
    if (len_s <= 0) return
    if (s_chain%batch_gif_idx <= 0) call sdf_gs_sprite_begin()
    max_v = min(15998 - s_chain%batch_nloop, s_chain%data_limit - s_chain%qidx - 4)
    if (max_v < 1600) then
      call sdf_gs_sprite_end()
      call sdf_gs_sprite_begin()
      max_v = min(15998 - s_chain%batch_nloop, s_chain%data_limit - s_chain%qidx - 4)
    end if
    if (max_v < 16) return

    rgbaq = gs_rgbaq_bits(max(0, min(255, r)), max(0, min(255, g)), &
                          max(0, min(255, b)), max(0, min(255, a)))
    zf_bits = ior(ishft(100_int64, 32), ishft(255_int64, 56))
    adv = 6 * sx
    emitted = 0

    outer: do i = 1, len_s
      ch = iachar(str(i:i))
      if (ch >= 97 .and. ch <= 122) ch = ch - 32
      if (ch < 32 .or. ch > 95) cycle
      idx = ch - 31
      if (idx == 1) cycle
      gx = x0 + (i - 1) * adv
      do row = 1, 7
        bits = FONT_5X7(row, idx)
        if (bits == 0) cycle
        py0 = max(1, min(4094, 2048 + y0 + (row - 1) * sy))
        py1 = max(1, min(4094, 2048 + y0 + row * sy))
        y16_0 = ishft(int(py0, int64), 4)
        y16_1 = ishft(int(py1, int64), 4)
        col = 0
        do while (col < 5)
          do while (col < 5)
            if (btest(bits, 4 - col)) exit
            col = col + 1
          end do
          if (col >= 5) exit
          c0 = col
          do while (col < 5)
            if (.not. btest(bits, 4 - col)) exit
            col = col + 1
          end do
          if (emitted + 2 > max_v) exit outer
          px0 = max(1, min(4094, 2048 + gx + c0 * sx))
          px1 = max(1, min(4094, 2048 + gx + col * sx))
          x16_0 = ishft(int(px0, int64), 4)
          x16_1 = ishft(int(px1, int64), 4)
          s_chain%qidx = s_chain%qidx + 1
          s_chain%buf(1, s_chain%qidx, s_chain%cur_buf) = rgbaq
          s_chain%buf(2, s_chain%qidx, s_chain%cur_buf) = ior(x16_0, ior(ishft(y16_0, 16), zf_bits))
          s_chain%qidx = s_chain%qidx + 1
          s_chain%buf(1, s_chain%qidx, s_chain%cur_buf) = rgbaq
          s_chain%buf(2, s_chain%qidx, s_chain%cur_buf) = ior(x16_1, ior(ishft(y16_1, 16), zf_bits))
          emitted = emitted + 2
        end do
      end do
    end do outer
    s_chain%batch_nloop = s_chain%batch_nloop + emitted
  end subroutine sdf_gs_draw_hud_text

  subroutine sdf_gs_sprite_end()
    call s_chain%batch_end()
  end subroutine sdf_gs_sprite_end

  subroutine sdf_gs_tri_z_begin(enable_abe)
    logical, intent(in) :: enable_abe
    s_z_abe = enable_abe
    call s_chain%batch_begin( &
      gs_test_bits(0, 1, 0, 0, 1, 2), &
      gs_prim_bits(3, 1, 0, 0, merge(1, 0, enable_abe), 0, 0, 0, 0))
  end subroutine sdf_gs_tri_z_begin

  subroutine sdf_gs_tri_z_push(r0, g0, b0, a0, x0, y0, z0, &
                               r1, g1, b1, a1, x1, y1, z1, &
                               r2, g2, b2, a2, x2, y2, z2)
    integer, intent(in) :: r0, g0, b0, a0, x0, y0, z0
    integer, intent(in) :: r1, g1, b1, a1, x1, y1, z1
    integer, intent(in) :: r2, g2, b2, a2, x2, y2, z2
    if (s_chain%batch_nloop + 3 > 16000) then
      call sdf_gs_batch_end()
      call sdf_gs_tri_z_begin(s_z_abe)
    end if
    if (s_chain%qidx + 5 >= s_chain%data_limit) return
    call s_chain%push_qw(gs_rgbaq_bits(r0, g0, b0, a0), gs_xyzf_bits(x0, y0, z0))
    call s_chain%push_qw(gs_rgbaq_bits(r1, g1, b1, a1), gs_xyzf_bits(x1, y1, z1))
    call s_chain%push_qw(gs_rgbaq_bits(r2, g2, b2, a2), gs_xyzf_bits(x2, y2, z2))
    s_chain%batch_nloop = s_chain%batch_nloop + 3
  end subroutine sdf_gs_tri_z_push

  subroutine sdf_gs_tri_z_end()
    call s_chain%batch_end()
  end subroutine sdf_gs_tri_z_end

  subroutine sdf_gs_draw_mesh_z(nt, tris, x16, y16, z16, vr, vg, vb, alpha, enable_z, flip_cull)
    integer,            intent(in) :: nt, alpha
    integer(c_int32_t), intent(in) :: tris(3, *)
    integer,            intent(in) :: x16(*), y16(*), z16(*), vr(*), vg(*), vb(*)
    logical,            intent(in) :: enable_z, flip_cull
    integer :: k, i1, i2, i3, c2d
    integer(c_int64_t) :: q_bits, a_bits

    q_bits = ishft(f32_bits64(1.0_c_float), 32)
    a_bits = ishft(iand(int(alpha, c_int64_t), 255_c_int64_t), 24)

    if (enable_z) then
      call sdf_gs_tri_z_begin(alpha < 128)
    else
      call sdf_gs_tri_begin()
    end if

    do k = 1, nt
      i1 = int(tris(1, k)) + 1
      i2 = int(tris(2, k)) + 1
      i3 = int(tris(3, k)) + 1
      c2d = (x16(i2) - x16(i1)) * (y16(i3) - y16(i1)) - &
            (y16(i2) - y16(i1)) * (x16(i3) - x16(i1))
      if (flip_cull) then
        if (c2d <= 0) cycle
      else
        if (c2d >= 0) cycle
      end if
      if (s_chain%batch_nloop + 3 > 16000) then
        call sdf_gs_batch_end()
        if (enable_z) then
          call sdf_gs_tri_z_begin(alpha < 128)
        else
          call sdf_gs_tri_begin()
        end if
      end if
      if (s_chain%qidx + 5 >= s_chain%data_limit) exit
      call s_chain%push_qw( &
        ior(ior(int(vr(i1), c_int64_t), ishft(int(vg(i1), c_int64_t), 8)), &
            ior(ishft(int(vb(i1), c_int64_t), 16), ior(a_bits, q_bits))), &
        gs_xyzf_bits(x16(i1), y16(i1), z16(i1)))
      call s_chain%push_qw( &
        ior(ior(int(vr(i2), c_int64_t), ishft(int(vg(i2), c_int64_t), 8)), &
            ior(ishft(int(vb(i2), c_int64_t), 16), ior(a_bits, q_bits))), &
        gs_xyzf_bits(x16(i2), y16(i2), z16(i2)))
      call s_chain%push_qw( &
        ior(ior(int(vr(i3), c_int64_t), ishft(int(vg(i3), c_int64_t), 8)), &
            ior(ishft(int(vb(i3), c_int64_t), 16), ior(a_bits, q_bits))), &
        gs_xyzf_bits(x16(i3), y16(i3), z16(i3)))
      s_chain%batch_nloop = s_chain%batch_nloop + 3
    end do
    call sdf_gs_batch_end()
  end subroutine sdf_gs_draw_mesh_z

  subroutine ps2_gs_emit_tris_dma(nt, tris, x16, y16, rgbaq, xyzf, flip_cull, dma_dst, max_verts, emitted)
    integer,                    intent(in)  :: nt, max_verts
    integer(int32), contiguous, intent(in)  :: tris(:, :), x16(:), y16(:)
    integer(int64), contiguous, intent(in)  :: rgbaq(:), xyzf(:)
    logical,                    intent(in)  :: flip_cull
    integer(int64), contiguous, intent(out) :: dma_dst(:, :)
    integer,                    intent(out) :: emitted
    integer :: k, limit, i1, i2, i3, x1, y1, c2d, dst_q

    limit = min(max_verts, 15999)
    emitted = 0
    dst_q = 0

    if (flip_cull) then
      do k = 1, nt
        i1 = int(tris(1, k)) + 1
        i2 = int(tris(2, k)) + 1
        i3 = int(tris(3, k)) + 1
        x1 = int(x16(i1)); y1 = int(y16(i1))
        c2d = (int(x16(i2)) - x1) * (int(y16(i3)) - y1) - &
              (int(y16(i2)) - y1) * (int(x16(i3)) - x1)
        if (c2d <= 0) cycle
        if (emitted + 3 > limit) exit
        dma_dst(1, dst_q + 1) = rgbaq(i1)
        dma_dst(2, dst_q + 1) = xyzf(i1)
        dma_dst(1, dst_q + 2) = rgbaq(i2)
        dma_dst(2, dst_q + 2) = xyzf(i2)
        dma_dst(1, dst_q + 3) = rgbaq(i3)
        dma_dst(2, dst_q + 3) = xyzf(i3)
        dst_q = dst_q + 3
        emitted = emitted + 3
      end do
    else
      do k = 1, nt
        i1 = int(tris(1, k)) + 1
        i2 = int(tris(2, k)) + 1
        i3 = int(tris(3, k)) + 1
        x1 = int(x16(i1)); y1 = int(y16(i1))
        c2d = (int(x16(i2)) - x1) * (int(y16(i3)) - y1) - &
              (int(y16(i2)) - y1) * (int(x16(i3)) - x1)
        if (c2d >= 0) cycle
        if (emitted + 3 > limit) exit
        dma_dst(1, dst_q + 1) = rgbaq(i1)
        dma_dst(2, dst_q + 1) = xyzf(i1)
        dma_dst(1, dst_q + 2) = rgbaq(i2)
        dma_dst(2, dst_q + 2) = xyzf(i2)
        dma_dst(1, dst_q + 3) = rgbaq(i3)
        dma_dst(2, dst_q + 3) = xyzf(i3)
        dst_q = dst_q + 3
        emitted = emitted + 3
      end do
    end if
  end subroutine ps2_gs_emit_tris_dma

  subroutine sdf_gs_draw_mesh_packed(nt, tris, x16, y16, rgbaq, xyzf, enable_z, flip_cull)
    integer,                    intent(in) :: nt
    integer(int32), contiguous, intent(in) :: tris(:, :), x16(:), y16(:)
    integer(int64), contiguous, intent(in) :: rgbaq(:), xyzf(:)
    logical,                    intent(in) :: enable_z, flip_cull
    integer :: n_emit, max_v

    if (nt < 1) return
    if (enable_z) then
      call sdf_gs_tri_z_begin(.false.)
    else
      call sdf_gs_tri_begin()
    end if
    max_v = min(15999, s_chain%data_limit - s_chain%qidx - 4)
    if (max_v >= 3) then
      call ps2_gs_emit_tris_dma(nt, tris, x16, y16, rgbaq, xyzf, flip_cull, &
        s_chain%buf(:, s_chain%qidx + 1 : s_chain%data_limit, s_chain%cur_buf), max_v, n_emit)
      s_chain%qidx = s_chain%qidx + n_emit
      s_chain%batch_nloop = s_chain%batch_nloop + n_emit
    end if
    call sdf_gs_batch_end()
  end subroutine sdf_gs_draw_mesh_packed

  subroutine sdf_gs_end_and_present()
    call s_chain%kick_and_wait_finish()
    call graph_wait_vsync()
    call graph_set_framebuffer(0_c_int, g_fb(s_draw_fb)%address, g_fb(s_draw_fb)%width, g_fb(s_draw_fb)%psm, 0_c_int, 0_c_int)
    call graph_set_framebuffer(1_c_int, g_fb(s_draw_fb)%address, g_fb(s_draw_fb)%width, g_fb(s_draw_fb)%psm, 0_c_int, 0_c_int)
    s_draw_fb = 3 - s_draw_fb
  end subroutine sdf_gs_end_and_present

  subroutine sdf_gs_capture_tga(filename)
    character(len=*), intent(in) :: filename
    integer :: rc, shown_fb
    shown_fb = 3 - s_draw_fb
    call ps2_gs_screenshot(filename, g_fb(shown_fb), wait_finish=.true., status=rc)
  end subroutine sdf_gs_capture_tga

end module ps2_sdf_gs
