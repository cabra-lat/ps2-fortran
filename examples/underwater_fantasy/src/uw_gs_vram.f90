!! GS eDRAM page/block allocator for multi-resolution framebuffers (PSM32/PSM16),
!! Z24 depth buffer, textures, and CLUTs within the hardware 4 MB VRAM ceiling.
module uw_gs_vram
  use, intrinsic :: iso_c_binding
  use ps2sdk
  use uw_types
  implicit none
  private

  type(framebuffer_t),  public, save :: g_fb(2)
  type(zbuffer_t),      public, save :: g_zb
  type(uw_tex_desc_t),  public, save :: g_tex(NUM_TEXTURES)
  type(uw_clut_desc_t), public, save :: g_clut(NUM_CLUTS)
  integer(c_int),       public, save :: g_vram_tex_base = 0
  integer(c_int),       public, save :: g_vram_peak_words = 0

  integer,       public, save :: g_res_mode = RES_480P
  integer,       public, save :: g_screen_w = 640
  integer,       public, save :: g_screen_h = 448
  integer(c_int),public, save :: g_screen_psm = GS_PSM_32
  real(c_float), public, save :: g_screen_aspect = 4.0_c_float / 3.0_c_float

  public :: uw_res_mode_params, uw_vram_alloc_display, uw_vram_alloc_tex, uw_vram_alloc_clut

contains

  pure integer function log2_i(x) result(p)
    integer, intent(in) :: x
    integer :: v
    p = 0
    v = x
    do while (v > 1)
      v = v / 2
      p = p + 1
    end do
  end function log2_i

  subroutine uw_res_mode_params(res_id, w, h, psm, aspect, label)
    integer, intent(in) :: res_id
    integer, intent(out) :: w, h
    integer(c_int), intent(out) :: psm
    real(c_float), intent(out) :: aspect
    character(len=*), intent(out), optional :: label

    select case (res_id)
      case (RES_720P)
        w = 640; h = 360; psm = GS_PSM_32; aspect = 16.0_c_float / 9.0_c_float
        if (present(label)) label = "720p60 (640x360 PSM32 2x2 -> 1280x720)"
      case (RES_1080I)
        w = 640; h = 540; psm = GS_PSM_16; aspect = 16.0_c_float / 9.0_c_float
        if (present(label)) label = "1080i (640x540 PSM16 3x2 -> 1920x1080i)"
      case (RES_448I)
        w = 640; h = 448; psm = GS_PSM_32; aspect = 4.0_c_float / 3.0_c_float
        if (present(label)) label = "NTSC/PAL 448i (640x448 PSM32 interlaced)"
      case (RES_224P)
        w = 640; h = 224; psm = GS_PSM_32; aspect = 4.0_c_float / 3.0_c_float
        if (present(label)) label = "224p60 (640x224 PSM32 progressive)"
      case default
        w = 640; h = 448; psm = GS_PSM_32; aspect = 4.0_c_float / 3.0_c_float
        if (present(label)) label = "480p60 (640x448 PSM32 progressive)"
    end select
  end subroutine uw_res_mode_params

  subroutine uw_vram_alloc_display(res_id)
    integer, intent(in) :: res_id
    integer :: i, page_h, fb_alloc_h, zb_alloc_h

    g_res_mode = max(1, min(NUM_RES_MODES, res_id))
    call uw_res_mode_params(g_res_mode, g_screen_w, g_screen_h, g_screen_psm, g_screen_aspect)

    call graph_vram_clear()
    page_h     = merge(64, 32, g_screen_psm == GS_PSM_16)
    fb_alloc_h = ((g_screen_h + page_h - 1) / page_h) * page_h
    zb_alloc_h = ((g_screen_h + 31) / 32) * 32

    do i = 1, 2
      g_fb(i)%width   = int(g_screen_w, c_int32_t)
      g_fb(i)%height  = int(g_screen_h, c_int32_t)
      g_fb(i)%mask    = 0_c_int32_t
      g_fb(i)%psm     = int(g_screen_psm, c_int32_t)
      g_fb(i)%address = graph_vram_allocate(g_fb(i)%width, int(fb_alloc_h, c_int), g_fb(i)%psm, GRAPH_ALIGN_PAGE)
    end do

    g_zb%enable  = DRAW_ENABLE
    g_zb%mask    = 0_c_int32_t
    g_zb%method  = ZTEST_METHOD_GREATER_EQUAL
    g_zb%zsm     = GS_ZBUF_24
    g_zb%address = graph_vram_allocate(g_fb(1)%width, int(zb_alloc_h, c_int), g_zb%zsm, GRAPH_ALIGN_PAGE)
    g_vram_tex_base   = g_zb%address + graph_vram_size(g_fb(1)%width, int(zb_alloc_h, c_int), g_zb%zsm, GRAPH_ALIGN_PAGE)
    g_vram_peak_words = g_vram_tex_base
  end subroutine uw_vram_alloc_display

  integer(c_int) function uw_vram_alloc_tex(id, w, h, psm, tcc, clut_id) result(word_addr)
    integer, intent(in) :: id, w, h, psm, tcc, clut_id
    integer(c_int) :: sz, tbw_pix

    word_addr = graph_vram_allocate(int(w, c_int), int(h, c_int), int(psm, c_int), GRAPH_ALIGN_BLOCK)
    sz = graph_vram_size(int(w, c_int), int(h, c_int), int(psm, c_int), GRAPH_ALIGN_BLOCK)
    if (word_addr < 0) then
      call ps2_con_line("FATAL: GS eDRAM exhausted during texture allocation")
      stop 2
    end if
    g_vram_peak_words = max(g_vram_peak_words, word_addr + sz)
    tbw_pix = max(w, 64)

    g_tex(id)%vram_word = word_addr
    g_tex(id)%width     = int(w, c_int)
    g_tex(id)%height    = int(h, c_int)
    g_tex(id)%tbw       = tbw_pix / 64_c_int
    g_tex(id)%psm       = int(psm, c_int)
    g_tex(id)%tcc       = int(tcc, c_int)
    g_tex(id)%tw        = int(log2_i(w), c_int)
    g_tex(id)%th        = int(log2_i(h), c_int)
    g_tex(id)%clut_id   = int(clut_id, c_int)
    g_tex(id)%word_size = sz
  end function uw_vram_alloc_tex

  integer(c_int) function uw_vram_alloc_clut(id) result(word_addr)
    integer, intent(in) :: id
    integer(c_int) :: sz
    word_addr = graph_vram_allocate(16_c_int, 16_c_int, GS_PSM_32, GRAPH_ALIGN_BLOCK)
    sz = graph_vram_size(16_c_int, 16_c_int, GS_PSM_32, GRAPH_ALIGN_BLOCK)
    if (word_addr < 0) then
      call ps2_con_line("FATAL: GS eDRAM exhausted during CLUT allocation")
      stop 2
    end if
    g_vram_peak_words = max(g_vram_peak_words, word_addr + sz)
    g_clut(id)%vram_word = word_addr
    g_clut(id)%word_size = sz
  end function uw_vram_alloc_clut

end module uw_gs_vram
