module ps2sdk_gs
  use, intrinsic :: iso_c_binding
  use ps2sdk_runtime
  implicit none

  ! GIF / GS registers & DMA tag IDs (gif_tags.h, gs_gp.h, dma_tags.h)
  integer(c_int64_t), parameter :: GIF_FLG_PACKED  = 0_c_int64_t
  integer(c_int64_t), parameter :: GIF_FLG_REGLIST = 1_c_int64_t
  integer(c_int64_t), parameter :: GIF_FLG_IMAGE   = 2_c_int64_t

  integer(c_int64_t), parameter :: GS_REG_PRIM       = int(z'00', c_int64_t)
  integer(c_int64_t), parameter :: GS_REG_RGBAQ      = int(z'01', c_int64_t)
  integer(c_int64_t), parameter :: GS_REG_ST         = int(z'02', c_int64_t)
  integer(c_int64_t), parameter :: GS_REG_UV         = int(z'03', c_int64_t)
  integer(c_int64_t), parameter :: GS_REG_XYZF2      = int(z'04', c_int64_t)
  integer(c_int64_t), parameter :: GS_REG_XYZ2       = int(z'05', c_int64_t)
  integer(c_int64_t), parameter :: GS_REG_TEX0_1     = int(z'06', c_int64_t)
  integer(c_int64_t), parameter :: GS_REG_CLAMP_1    = int(z'08', c_int64_t)
  integer(c_int64_t), parameter :: GS_REG_FOG        = int(z'0A', c_int64_t)
  integer(c_int64_t), parameter :: GS_REG_AD         = int(z'0E', c_int64_t)
  integer(c_int64_t), parameter :: GS_REG_NOP        = int(z'0F', c_int64_t)
  integer(c_int64_t), parameter :: GS_REG_TEX1_1     = int(z'14', c_int64_t)
  integer(c_int64_t), parameter :: GS_REG_XYOFFSET_1 = int(z'18', c_int64_t)
  integer(c_int64_t), parameter :: GS_REG_PRMODECONT = int(z'1A', c_int64_t)
  integer(c_int64_t), parameter :: GS_REG_PRMODE     = int(z'1B', c_int64_t)
  integer(c_int64_t), parameter :: GS_REG_TEXA       = int(z'3B', c_int64_t)
  integer(c_int64_t), parameter :: GS_REG_FOGCOL     = int(z'3D', c_int64_t)
  integer(c_int64_t), parameter :: GS_REG_TEXFLUSH   = int(z'3F', c_int64_t)
  integer(c_int64_t), parameter :: GS_REG_SCISSOR_1  = int(z'40', c_int64_t)
  integer(c_int64_t), parameter :: GS_REG_ALPHA_1    = int(z'42', c_int64_t)
  integer(c_int64_t), parameter :: GS_REG_DIMX       = int(z'44', c_int64_t)
  integer(c_int64_t), parameter :: GS_REG_DTHE       = int(z'45', c_int64_t)
  integer(c_int64_t), parameter :: GS_REG_COLCLAMP   = int(z'46', c_int64_t)
  integer(c_int64_t), parameter :: GS_REG_TEST_1     = int(z'47', c_int64_t)
  integer(c_int64_t), parameter :: GS_REG_PABE       = int(z'49', c_int64_t)
  integer(c_int64_t), parameter :: GS_REG_FBA_1      = int(z'4A', c_int64_t)
  integer(c_int64_t), parameter :: GS_REG_FRAME_1    = int(z'4C', c_int64_t)
  integer(c_int64_t), parameter :: GS_REG_ZBUF_1     = int(z'4E', c_int64_t)
  integer(c_int64_t), parameter :: GS_REG_BITBLTBUF  = int(z'50', c_int64_t)
  integer(c_int64_t), parameter :: GS_REG_TRXPOS     = int(z'51', c_int64_t)
  integer(c_int64_t), parameter :: GS_REG_TRXREG     = int(z'52', c_int64_t)
  integer(c_int64_t), parameter :: GS_REG_TRXDIR     = int(z'53', c_int64_t)
  integer(c_int64_t), parameter :: GS_REG_SIGNAL     = int(z'60', c_int64_t)
  integer(c_int64_t), parameter :: GS_REG_FINISH     = int(z'61', c_int64_t)

  integer(c_int64_t), parameter :: DMA_TAG_REFE = 0_c_int64_t
  integer(c_int64_t), parameter :: DMA_TAG_CNT  = 1_c_int64_t
  integer(c_int64_t), parameter :: DMA_TAG_NEXT = 2_c_int64_t
  integer(c_int64_t), parameter :: DMA_TAG_REF  = 3_c_int64_t
  integer(c_int64_t), parameter :: DMA_TAG_REFS = 4_c_int64_t
  integer(c_int64_t), parameter :: DMA_TAG_CALL = 5_c_int64_t
  integer(c_int64_t), parameter :: DMA_TAG_RET  = 6_c_int64_t
  integer(c_int64_t), parameter :: DMA_TAG_END  = 7_c_int64_t

  ! GS pixel storage modes (gs_psm.h)
  integer(c_int), parameter :: GS_PSM_32   = int(z'00', c_int)
  integer(c_int), parameter :: GS_PSM_24   = int(z'01', c_int)
  integer(c_int), parameter :: GS_PSM_16   = int(z'02', c_int)
  integer(c_int), parameter :: GS_PSM_16S  = int(z'0A', c_int)
  integer(c_int), parameter :: GS_PSM_PS24 = int(z'12', c_int)
  integer(c_int), parameter :: GS_PSM_8    = int(z'13', c_int)
  integer(c_int), parameter :: GS_PSM_4    = int(z'14', c_int)
  integer(c_int), parameter :: GS_PSM_8H   = int(z'1B', c_int)
  integer(c_int), parameter :: GS_PSM_4HL  = int(z'24', c_int)
  integer(c_int), parameter :: GS_PSM_4HH  = int(z'2C', c_int)
  integer(c_int), parameter :: GS_PSMZ_32  = int(z'30', c_int)
  integer(c_int), parameter :: GS_PSMZ_24  = int(z'31', c_int)
  integer(c_int), parameter :: GS_PSMZ_16  = int(z'32', c_int)
  integer(c_int), parameter :: GS_PSMZ_16S = int(z'3A', c_int)

  integer(c_int), parameter :: GS_ZBUF_32  = int(z'00', c_int)
  integer(c_int), parameter :: GS_ZBUF_24  = int(z'01', c_int)
  integer(c_int), parameter :: GS_ZBUF_16  = int(z'02', c_int)
  integer(c_int), parameter :: GS_ZBUF_16S = int(z'0A', c_int)

  ! Graph / CRTC modes (graph.h, graph_vram.h)
  integer(c_int), parameter :: GRAPH_MODE_AUTO          = 0_c_int
  integer(c_int), parameter :: GRAPH_MODE_NTSC          = 1_c_int
  integer(c_int), parameter :: GRAPH_MODE_PAL           = 2_c_int
  integer(c_int), parameter :: GRAPH_MODE_HDTV_480P     = 3_c_int
  integer(c_int), parameter :: GRAPH_MODE_HDTV_576P     = 4_c_int
  integer(c_int), parameter :: GRAPH_MODE_HDTV_720P     = 5_c_int
  integer(c_int), parameter :: GRAPH_MODE_HDTV_1080I    = 6_c_int
  integer(c_int), parameter :: GRAPH_MODE_VGA_640_60    = 7_c_int
  integer(c_int), parameter :: GRAPH_MODE_NONINTERLACED = 0_c_int
  integer(c_int), parameter :: GRAPH_MODE_INTERLACED    = 1_c_int
  integer(c_int), parameter :: GRAPH_MODE_FIELD         = 0_c_int
  integer(c_int), parameter :: GRAPH_MODE_FRAME         = 1_c_int
  integer(c_int), parameter :: GRAPH_DISABLE          = 0_c_int
  integer(c_int), parameter :: GRAPH_ENABLE           = 1_c_int
  integer(c_int), parameter :: GRAPH_ALIGN_PAGE         = 2048_c_int
  integer(c_int), parameter :: GRAPH_ALIGN_BLOCK        = 64_c_int
  integer(c_int), parameter :: GRAPH_VRAM_MAX_WORDS     = 1048576_c_int

  ! DMA / Packet constants
  integer(c_int), parameter :: DMA_CHANNEL_VIF0     = 0_c_int
  integer(c_int), parameter :: DMA_CHANNEL_VIF1     = 1_c_int
  integer(c_int), parameter :: DMA_CHANNEL_GIF      = 2_c_int
  integer(c_int), parameter :: DMA_CHANNEL_fromIPU  = 3_c_int
  integer(c_int), parameter :: DMA_CHANNEL_toIPU    = 4_c_int
  integer(c_int), parameter :: DMA_CHANNEL_fromSIF0 = 5_c_int
  integer(c_int), parameter :: DMA_CHANNEL_toSIF1   = 6_c_int
  integer(c_int), parameter :: DMA_CHANNEL_fromSPR  = 8_c_int
  integer(c_int), parameter :: DMA_CHANNEL_toSPR    = 9_c_int
  integer(c_int), parameter :: PACKET_NORMAL        = 0_c_int
  integer(c_int), parameter :: PACKET_UCAB          = 1_c_int
  integer(c_int), parameter :: PACKET_SPR           = 2_c_int

  ! Draw constants
  integer(c_int), parameter :: DRAW_DISABLE              = 0_c_int
  integer(c_int), parameter :: DRAW_ENABLE               = 1_c_int
  integer(c_int), parameter :: ZTEST_METHOD_ALLFAIL      = 0_c_int
  integer(c_int), parameter :: ZTEST_METHOD_ALLPASS      = 1_c_int
  integer(c_int), parameter :: ZTEST_METHOD_GREATER_EQUAL = 2_c_int
  integer(c_int), parameter :: ZTEST_METHOD_GREATER      = 3_c_int

  integer(c_int), parameter :: BLEND_COLOR_SOURCE = 0_c_int
  integer(c_int), parameter :: BLEND_COLOR_DEST   = 1_c_int
  integer(c_int), parameter :: BLEND_COLOR_ZERO   = 2_c_int
  integer(c_int), parameter :: BLEND_ALPHA_SOURCE = 0_c_int
  integer(c_int), parameter :: BLEND_ALPHA_DEST   = 1_c_int
  integer(c_int), parameter :: BLEND_ALPHA_FIXED  = 2_c_int

  ! Verified 1:1 C ABI structs (checked by _Static_assert in ps2sdk_gs_c.c)
  type, bind(C) :: framebuffer_t
    integer(c_int32_t) :: address
    integer(c_int32_t) :: width
    integer(c_int32_t) :: height
    integer(c_int32_t) :: psm
    integer(c_int32_t) :: mask
  end type framebuffer_t

  type, bind(C) :: zbuffer_t
    integer(c_int32_t) :: enable
    integer(c_int32_t) :: method
    integer(c_int32_t) :: address
    integer(c_int32_t) :: zsm
    integer(c_int32_t) :: mask
  end type zbuffer_t

  type, bind(C) :: texinfo_t
    integer(c_int8_t) :: width
    integer(c_int8_t) :: height
    integer(c_int8_t) :: components
    integer(c_int8_t) :: function
  end type texinfo_t

  type, bind(C) :: texbuffer_t
    integer(c_int32_t) :: address
    integer(c_int32_t) :: width
    integer(c_int32_t) :: psm
    type(texinfo_t) :: info
  end type texbuffer_t

  type, bind(C) :: clutbuffer_t
    integer(c_int32_t) :: address
    integer(c_int32_t) :: psm
    integer(c_int32_t) :: storage_mode
    integer(c_int32_t) :: start
    integer(c_int32_t) :: load_method
  end type clutbuffer_t

  type, bind(C) :: prim_t
    integer(c_int8_t) :: type
    integer(c_int8_t) :: shading
    integer(c_int8_t) :: mapping
    integer(c_int8_t) :: fogging
    integer(c_int8_t) :: blending
    integer(c_int8_t) :: antialiasing
    integer(c_int8_t) :: mapping_type
    integer(c_int8_t) :: colorfix
  end type prim_t

  type, bind(C) :: blend_t
    integer(c_int8_t) :: color1
    integer(c_int8_t) :: color2
    integer(c_int8_t) :: alpha
    integer(c_int8_t) :: color3
    integer(c_int8_t) :: fixed_alpha
  end type blend_t

  public

  interface
    ! DMA
    function dma_reset() bind(C, name="dma_reset")
      import :: c_int
      integer(c_int) :: dma_reset
    end function

    function dma_channel_initialize(channel, handler, flags) &
        bind(C, name="dma_channel_initialize")
      import :: c_int, c_ptr
      integer(c_int), value :: channel, flags
      type(c_ptr), value :: handler
      integer(c_int) :: dma_channel_initialize
    end function

    subroutine dma_channel_fast_waits(channel) bind(C, name="dma_channel_fast_waits")
      import :: c_int
      integer(c_int), value :: channel
    end subroutine

    subroutine dma_wait_fast() bind(C, name="dma_wait_fast")
    end subroutine

    function dma_channel_wait(channel, timeout) bind(C, name="dma_channel_wait")
      import :: c_int
      integer(c_int), value :: channel, timeout
      integer(c_int) :: dma_channel_wait
    end function

    function dma_channel_send_normal(channel, data, qwc, flags, spr) &
        bind(C, name="dma_channel_send_normal")
      import :: c_int, c_ptr
      integer(c_int), value :: channel, qwc, flags, spr
      type(c_ptr), value :: data
      integer(c_int) :: dma_channel_send_normal
    end function

    function dma_channel_send_chain(channel, data, qwc, flags, spr) &
        bind(C, name="dma_channel_send_chain")
      import :: c_int, c_ptr
      integer(c_int), value :: channel, qwc, flags, spr
      type(c_ptr), value :: data
      integer(c_int) :: dma_channel_send_chain
    end function

    function dma_channel_shutdown(channel, flags) &
        bind(C, name="dma_channel_shutdown")
      import :: c_int
      integer(c_int), value :: channel, flags
      integer(c_int) :: dma_channel_shutdown
    end function

    ! Packet
    function packet_init(qwords, ptype) bind(C, name="packet_init")
      import :: c_int, c_ptr
      integer(c_int), value :: qwords, ptype
      type(c_ptr) :: packet_init
    end function

    subroutine packet_reset(packet) bind(C, name="packet_reset")
      import :: c_ptr
      type(c_ptr), value :: packet
    end subroutine

    subroutine packet_free(packet) bind(C, name="packet_free")
      import :: c_ptr
      type(c_ptr), value :: packet
    end subroutine

    function ps2_packet_data(packet) bind(C, name="ps2_packet_data")
      import :: c_ptr
      type(c_ptr), value :: packet
      type(c_ptr) :: ps2_packet_data
    end function

    function ps2_packet_qwords(packet, q) bind(C, name="ps2_packet_qwords")
      import :: c_ptr, c_int
      type(c_ptr), value :: packet, q
      integer(c_int) :: ps2_packet_qwords
    end function

    ! Graph / VRAM
    function graph_vram_allocate(width, height, psm, alignment) &
        bind(C, name="graph_vram_allocate")
      import :: c_int
      integer(c_int), value :: width, height, psm, alignment
      integer(c_int) :: graph_vram_allocate
    end function

    subroutine graph_vram_free(address) bind(C, name="graph_vram_free")
      import :: c_int
      integer(c_int), value :: address
    end subroutine

    subroutine graph_vram_clear() bind(C, name="graph_vram_clear")
    end subroutine

    function graph_vram_size(width, height, psm, alignment) &
        bind(C, name="graph_vram_size")
      import :: c_int
      integer(c_int), value :: width, height, psm, alignment
      integer(c_int) :: graph_vram_size
    end function

    function graph_initialize(fbp, width, height, psm, x, y) &
        bind(C, name="graph_initialize")
      import :: c_int
      integer(c_int), value :: fbp, width, height, psm, x, y
      integer(c_int) :: graph_initialize
    end function

    function graph_get_region() bind(C, name="graph_get_region")
      import :: c_int
      integer(c_int) :: graph_get_region
    end function

    function graph_aspect_ratio() bind(C, name="graph_aspect_ratio")
      import :: c_float
      real(c_float) :: graph_aspect_ratio
    end function

    subroutine graph_enable_output() bind(C, name="graph_enable_output")
    end subroutine

    subroutine graph_disable_output() bind(C, name="graph_disable_output")
    end subroutine

    function graph_set_mode(interlace, mode, ffmd, flicker_filter) &
        bind(C, name="graph_set_mode")
      import :: c_int
      integer(c_int), value :: interlace, mode, ffmd, flicker_filter
      integer(c_int) :: graph_set_mode
    end function

    function graph_set_screen(x, y, width, height) bind(C, name="graph_set_screen")
      import :: c_int
      integer(c_int), value :: x, y, width, height
      integer(c_int) :: graph_set_screen
    end function

    subroutine graph_set_framebuffer(context, fbp, width, psm, x, y) &
        bind(C, name="graph_set_framebuffer")
      import :: c_int
      integer(c_int), value :: context, fbp, width, psm, x, y
    end subroutine

    subroutine graph_wait_hsync() bind(C, name="graph_wait_hsync")
    end subroutine

    subroutine graph_wait_vsync() bind(C, name="graph_wait_vsync")
    end subroutine

    function graph_check_vsync() bind(C, name="graph_check_vsync")
      import :: c_int
      integer(c_int) :: graph_check_vsync
    end function

    subroutine graph_start_vsync() bind(C, name="graph_start_vsync")
    end subroutine

    function graph_shutdown() bind(C, name="graph_shutdown")
      import :: c_int
      integer(c_int) :: graph_shutdown
    end function

    ! Draw environment / sync / 2D primitives
    function draw_setup_environment(q, context, frame, z) &
        bind(C, name="draw_setup_environment")
      import :: c_ptr, c_int, framebuffer_t, zbuffer_t
      type(c_ptr), value :: q
      integer(c_int), value :: context
      type(framebuffer_t), intent(inout) :: frame
      type(zbuffer_t), intent(inout) :: z
      type(c_ptr) :: draw_setup_environment
    end function

    function draw_clear(q, context, x, y, width, height, r, g, b) &
        bind(C, name="draw_clear")
      import :: c_ptr, c_int, c_float
      type(c_ptr), value :: q
      integer(c_int), value :: context, r, g, b
      real(c_float), value :: x, y, width, height
      type(c_ptr) :: draw_clear
    end function

    function draw_finish(q) bind(C, name="draw_finish")
      import :: c_ptr
      type(c_ptr), value :: q
      type(c_ptr) :: draw_finish
    end function

    subroutine draw_wait_finish() bind(C, name="draw_wait_finish")
    end subroutine

    function draw_disable_tests(q, context, z) bind(C, name="draw_disable_tests")
      import :: c_ptr, c_int, zbuffer_t
      type(c_ptr), value :: q
      integer(c_int), value :: context
      type(zbuffer_t), intent(inout) :: z
      type(c_ptr) :: draw_disable_tests
    end function

    function draw_enable_tests(q, context, z) bind(C, name="draw_enable_tests")
      import :: c_ptr, c_int, zbuffer_t
      type(c_ptr), value :: q
      integer(c_int), value :: context
      type(zbuffer_t), intent(inout) :: z
      type(c_ptr) :: draw_enable_tests
    end function

    function draw_scissor_area(q, context, x0, x1, y0, y1) &
        bind(C, name="draw_scissor_area")
      import :: c_ptr, c_int
      type(c_ptr), value :: q
      integer(c_int), value :: context, x0, x1, y0, y1
      type(c_ptr) :: draw_scissor_area
    end function

    function draw_framebuffer(q, context, frame) bind(C, name="draw_framebuffer")
      import :: c_ptr, c_int, framebuffer_t
      type(c_ptr), value :: q
      integer(c_int), value :: context
      type(framebuffer_t), intent(inout) :: frame
      type(c_ptr) :: draw_framebuffer
    end function

    function draw_zbuffer(q, context, z) bind(C, name="draw_zbuffer")
      import :: c_ptr, c_int, zbuffer_t
      type(c_ptr), value :: q
      integer(c_int), value :: context
      type(zbuffer_t), intent(inout) :: z
      type(c_ptr) :: draw_zbuffer
    end function

    function draw_texturebuffer(q, context, tex, clut) &
        bind(C, name="draw_texturebuffer")
      import :: c_ptr, c_int, texbuffer_t, clutbuffer_t
      type(c_ptr), value :: q
      integer(c_int), value :: context
      type(texbuffer_t), intent(inout) :: tex
      type(clutbuffer_t), intent(inout) :: clut
      type(c_ptr) :: draw_texturebuffer
    end function

    function draw_texture_transfer(q, src, width, height, psm, dest, dest_width) &
        bind(C, name="draw_texture_transfer")
      import :: c_ptr, c_int
      type(c_ptr), value :: q, src
      integer(c_int), value :: width, height, psm, dest, dest_width
      type(c_ptr) :: draw_texture_transfer
    end function

    function draw_texture_flush(q) bind(C, name="draw_texture_flush")
      import :: c_ptr
      type(c_ptr), value :: q
      type(c_ptr) :: draw_texture_flush
    end function

    subroutine draw_enable_blending() bind(C, name="draw_enable_blending")
    end subroutine

    subroutine draw_disable_blending() bind(C, name="draw_disable_blending")
    end subroutine

    function draw_alpha_blending(q, context, blend) bind(C, name="draw_alpha_blending")
      import :: c_ptr, c_int, blend_t
      type(c_ptr), value :: q
      integer(c_int), value :: context
      type(blend_t), intent(inout) :: blend
      type(c_ptr) :: draw_alpha_blending
    end function

    ! C ABI wrappers for packed 2D primitives
    function ps2_draw_point(q, ctx, x, y, z, r, g, b, a) bind(C, name="ps2_draw_point")
      import :: c_ptr, c_int, c_float, c_int32_t, c_int8_t
      type(c_ptr), value :: q
      integer(c_int), value :: ctx
      real(c_float), value :: x, y
      integer(c_int32_t), value :: z
      integer(c_int8_t), value :: r, g, b, a
      type(c_ptr) :: ps2_draw_point
    end function

    function ps2_draw_line(q, ctx, x0, y0, z0, x1, y1, z1, r, g, b, a) &
        bind(C, name="ps2_draw_line")
      import :: c_ptr, c_int, c_float, c_int32_t, c_int8_t
      type(c_ptr), value :: q
      integer(c_int), value :: ctx
      real(c_float), value :: x0, y0, x1, y1
      integer(c_int32_t), value :: z0, z1
      integer(c_int8_t), value :: r, g, b, a
      type(c_ptr) :: ps2_draw_line
    end function

    function ps2_draw_triangle_filled(q, ctx, xy, z3, rgba) &
        bind(C, name="ps2_draw_triangle_filled")
      import :: c_ptr, c_int, c_float, c_int8_t
      type(c_ptr), value :: q
      integer(c_int), value :: ctx
      real(c_float), intent(in) :: xy(6)
      type(c_ptr), value :: z3
      integer(c_int8_t), intent(in) :: rgba(4)
      type(c_ptr) :: ps2_draw_triangle_filled
    end function

    function ps2_draw_triangle_outline(q, ctx, xy, z3, rgba) &
        bind(C, name="ps2_draw_triangle_outline")
      import :: c_ptr, c_int, c_float, c_int8_t
      type(c_ptr), value :: q
      integer(c_int), value :: ctx
      real(c_float), intent(in) :: xy(6)
      type(c_ptr), value :: z3
      integer(c_int8_t), intent(in) :: rgba(4)
      type(c_ptr) :: ps2_draw_triangle_outline
    end function

    function ps2_draw_rect_filled(q, ctx, x0, y0, z0, x1, y1, z1, r, g, b, a) &
        bind(C, name="ps2_draw_rect_filled")
      import :: c_ptr, c_int, c_float, c_int32_t, c_int8_t
      type(c_ptr), value :: q
      integer(c_int), value :: ctx
      real(c_float), value :: x0, y0, x1, y1
      integer(c_int32_t), value :: z0, z1
      integer(c_int8_t), value :: r, g, b, a
      type(c_ptr) :: ps2_draw_rect_filled
    end function

    function ps2_draw_rect_outline(q, ctx, x0, y0, z0, x1, y1, z1, r, g, b, a) &
        bind(C, name="ps2_draw_rect_outline")
      import :: c_ptr, c_int, c_float, c_int32_t, c_int8_t
      type(c_ptr), value :: q
      integer(c_int), value :: ctx
      real(c_float), value :: x0, y0, x1, y1
      integer(c_int32_t), value :: z0, z1
      integer(c_int8_t), value :: r, g, b, a
      type(c_ptr) :: ps2_draw_rect_outline
    end function

    function ps2_draw_rect_textured(q, ctx, x0, y0, z0, u0, v0, x1, y1, z1, u1, v1, r, g, b, a) &
        bind(C, name="ps2_draw_rect_textured")
      import :: c_ptr, c_int, c_float, c_int32_t, c_int8_t
      type(c_ptr), value :: q
      integer(c_int), value :: ctx
      real(c_float), value :: x0, y0, u0, v0, x1, y1, u1, v1
      integer(c_int32_t), value :: z0, z1
      integer(c_int8_t), value :: r, g, b, a
      type(c_ptr) :: ps2_draw_rect_textured
    end function
  end interface

  interface graph_set_bgcolor
    module procedure graph_set_bgcolor_i8
    module procedure graph_set_bgcolor_int
  end interface

  interface ps2_gs_upload_texture
    module procedure ps2_gs_upload_texture_ptr
    module procedure ps2_gs_upload_texture_i8
    module procedure ps2_gs_upload_texture_i16
    module procedure ps2_gs_upload_texture_i32
  end interface

contains

  subroutine graph_set_bgcolor_i8(r, g, b)
    use ps2sdk_c_abi, only: c_graph_set_bgcolor
    integer(c_int8_t), intent(in) :: r, g, b
    call c_graph_set_bgcolor(r, g, b)
  end subroutine graph_set_bgcolor_i8

  subroutine graph_set_bgcolor_int(r, g, b)
    use ps2sdk_c_abi, only: c_graph_set_bgcolor
    integer, intent(in) :: r, g, b
    call c_graph_set_bgcolor(ps2_u8_to_i8(r), ps2_u8_to_i8(g), ps2_u8_to_i8(b))
  end subroutine graph_set_bgcolor_int

  subroutine ps2_gs_init_screen(fb, zb, width, height, psm, zsm, z_enable, z_method, interlace, vsync)
    type(framebuffer_t), intent(out) :: fb
    type(zbuffer_t), intent(out) :: zb
    integer, intent(in), optional :: width, height, psm, zsm, z_method
    logical, intent(in), optional :: z_enable, interlace, vsync

    integer(c_int) :: dummy, mode, w, h, f_psm, f_zsm, f_zmet
    logical :: do_z, do_interlace, do_vsync
    type(c_ptr) :: pkt, q

    w = 640_c_int; if (present(width)) w = int(width, c_int)
    h = 448_c_int; if (present(height)) h = int(height, c_int)
    f_psm = GS_PSM_32; if (present(psm)) f_psm = int(psm, c_int)
    f_zsm = GS_ZBUF_24; if (present(zsm)) f_zsm = int(zsm, c_int)
    do_z = .false.; if (present(z_enable)) do_z = z_enable
    f_zmet = ZTEST_METHOD_ALLPASS
    if (do_z) f_zmet = ZTEST_METHOD_GREATER_EQUAL
    if (present(z_method)) f_zmet = int(z_method, c_int)
    do_interlace = .false.; if (present(interlace)) do_interlace = interlace
    do_vsync = .false.; if (present(vsync)) do_vsync = vsync

    call graph_vram_clear()
    dummy = dma_channel_initialize(DMA_CHANNEL_GIF, c_null_ptr, 0_c_int)
    call dma_channel_fast_waits(DMA_CHANNEL_GIF)

    fb%width   = int(w, c_int32_t)
    fb%height  = int(h, c_int32_t)
    fb%mask    = 0_c_int32_t
    fb%psm     = int(f_psm, c_int32_t)
    fb%address = graph_vram_allocate(fb%width, fb%height, fb%psm, GRAPH_ALIGN_PAGE)

    zb%enable  = merge(DRAW_ENABLE, DRAW_DISABLE, do_z)
    zb%mask    = merge(0_c_int32_t, 1_c_int32_t, do_z)
    zb%method  = int(f_zmet, c_int32_t)
    zb%zsm     = int(f_zsm, c_int32_t)
    zb%address = graph_vram_allocate(fb%width, fb%height, zb%zsm, GRAPH_ALIGN_PAGE)

    if (do_interlace) then
      mode = graph_get_region()
      dummy = graph_set_mode(GRAPH_MODE_INTERLACED, mode, GRAPH_MODE_FIELD, GRAPH_ENABLE)
      dummy = graph_set_screen(0_c_int, 0_c_int, w, h)
      call graph_set_bgcolor_int(0, 0, 0)
      call graph_set_framebuffer(0_c_int, fb%address, fb%width, fb%psm, 0_c_int, 0_c_int)
      call graph_set_framebuffer(1_c_int, fb%address, fb%width, fb%psm, 0_c_int, 1_c_int)
      call graph_enable_output()
    else
      dummy = graph_initialize(fb%address, fb%width, fb%height, fb%psm, 0_c_int, 0_c_int)
    end if

    pkt = packet_init(64_c_int, PACKET_NORMAL)
    q = ps2_packet_data(pkt)
    q = draw_setup_environment(q, 0_c_int, fb, zb)
    call ps2_gs_present(pkt, q, wait_vsync=do_vsync)
    call packet_free(pkt)
  end subroutine ps2_gs_init_screen

  subroutine ps2_gs_shutdown()
    integer(c_int) :: dummy
    dummy = dma_channel_shutdown(DMA_CHANNEL_GIF, 0_c_int)
  end subroutine ps2_gs_shutdown

  function ps2_gs_clear(q, fb, r, g, b, ctx) result(q_out)
    type(c_ptr), intent(in) :: q
    type(framebuffer_t), intent(in) :: fb
    integer, intent(in) :: r, g, b
    integer, intent(in), optional :: ctx
    type(c_ptr) :: q_out
    integer(c_int) :: ctx_val
    ctx_val = 0_c_int
    if (present(ctx)) ctx_val = int(ctx, c_int)
    q_out = draw_clear(q, ctx_val, 0.0_c_float, 0.0_c_float, &
                       real(fb%width, c_float), real(fb%height, c_float), &
                       int(r, c_int), int(g, c_int), int(b, c_int))
  end function ps2_gs_clear

  subroutine ps2_gs_present(packet, q_end, wait_vsync)
    type(c_ptr), intent(in) :: packet
    type(c_ptr), intent(inout) :: q_end
    logical, intent(in), optional :: wait_vsync
    integer(c_int) :: qwc, rc
    logical :: do_vsync

    do_vsync = .true.
    if (present(wait_vsync)) do_vsync = wait_vsync

    q_end = draw_finish(q_end)
    qwc = ps2_packet_qwords(packet, q_end)
    rc = dma_channel_send_normal(DMA_CHANNEL_GIF, ps2_packet_data(packet), qwc, 0_c_int, 0_c_int)
    call draw_wait_finish()
    if (do_vsync) call graph_wait_vsync()
  end subroutine ps2_gs_present

  subroutine ps2_gs_present_chain(packet, q_end, wait_vsync)
    use ps2sdk_kernel, only: FlushCache, WRITEBACK_DCACHE
    type(c_ptr), intent(in) :: packet
    type(c_ptr), intent(in) :: q_end
    logical, intent(in), optional :: wait_vsync
    integer(c_int) :: qwc, rc
    logical :: do_vsync

    do_vsync = .true.
    if (present(wait_vsync)) do_vsync = wait_vsync

    qwc = ps2_packet_qwords(packet, q_end)
    call FlushCache(WRITEBACK_DCACHE)
    rc = dma_channel_send_chain(DMA_CHANNEL_GIF, ps2_packet_data(packet), qwc, 0_c_int, 0_c_int)
    rc = dma_channel_wait(DMA_CHANNEL_GIF, 0_c_int)
    if (do_vsync) call graph_wait_vsync()
  end subroutine ps2_gs_present_chain

  pure integer function ps2_psm_image_bytes(w, h, psm) result(nbytes)
    integer, intent(in) :: w, h, psm
    select case (psm)
      case (GS_PSM_32, GS_PSM_24, GS_PSMZ_32, GS_PSMZ_24)
        nbytes = w * h * 4
      case (GS_PSM_16, GS_PSM_16S, GS_PSMZ_16, GS_PSMZ_16S)
        nbytes = w * h * 2
      case (GS_PSM_8, GS_PSM_8H)
        nbytes = w * h
      case (GS_PSM_4, GS_PSM_4HL, GS_PSM_4HH)
        nbytes = (w * h) / 2
      case default
        nbytes = 0
    end select
  end function ps2_psm_image_bytes

  subroutine ps2_gs_upload_texture_ptr(src_ptr, width, height, psm, vram_addr, dest_width, sync_dcache)
    use ps2sdk_kernel, only: FlushCache, WRITEBACK_DCACHE
    type(c_ptr), intent(in) :: src_ptr
    integer, intent(in) :: width, height, psm, vram_addr
    integer, intent(in), optional :: dest_width
    logical, intent(in), optional :: sync_dcache

    integer :: dw, nbytes, off, pkt_qwc
    integer(c_intptr_t) :: raw_addr, tmp_addr
    integer(c_int) :: qwc, rc
    type(c_ptr) :: pkt, q, use_ptr
    integer(c_int8_t), pointer :: src_bytes(:)
    integer(c_int8_t), allocatable, target :: aligned_tmp(:)
    logical :: do_flush

    dw = max(64, width)
    if (present(dest_width)) dw = dest_width
    do_flush = .true.
    if (present(sync_dcache)) do_flush = sync_dcache

    nbytes = ps2_psm_image_bytes(width, height, psm)
    raw_addr = transfer(src_ptr, 0_c_intptr_t)
    use_ptr = src_ptr

    if (mod(raw_addr, 16_c_intptr_t) /= 0_c_intptr_t .and. nbytes > 0) then
      allocate(aligned_tmp(nbytes + 16))
      tmp_addr = transfer(c_loc(aligned_tmp(1)), 0_c_intptr_t)
      off = 1 + int(mod(16_c_intptr_t - mod(tmp_addr, 16_c_intptr_t), 16_c_intptr_t))
      call c_f_pointer(src_ptr, src_bytes, [nbytes])
      aligned_tmp(off:off + nbytes - 1) = src_bytes(1:nbytes)
      use_ptr = c_loc(aligned_tmp(off))
      do_flush = .true.
    end if

    pkt_qwc = max(64, nbytes / 524280 + 24)
    pkt = packet_init(int(pkt_qwc, c_int), PACKET_NORMAL)
    q = ps2_packet_data(pkt)
    q = draw_texture_transfer(q, use_ptr, int(width, c_int), int(height, c_int), &
                              int(psm, c_int), int(vram_addr, c_int), int(dw, c_int))
    q = draw_texture_flush(q)
    qwc = ps2_packet_qwords(pkt, q)

    if (do_flush) call FlushCache(WRITEBACK_DCACHE)
    rc = dma_channel_send_chain(DMA_CHANNEL_GIF, ps2_packet_data(pkt), qwc, 0_c_int, 0_c_int)
    rc = dma_channel_wait(DMA_CHANNEL_GIF, 20000000_c_int)
    call packet_free(pkt)
    if (allocated(aligned_tmp)) deallocate(aligned_tmp)
  end subroutine ps2_gs_upload_texture_ptr

  subroutine ps2_gs_upload_texture_i8(pixels, width, height, psm, vram_addr, dest_width)
    integer(c_int8_t), contiguous, target, intent(in) :: pixels(:)
    integer, intent(in) :: width, height, psm, vram_addr
    integer, intent(in), optional :: dest_width
    if (size(pixels) <= 0) return
    call ps2_gs_upload_texture_ptr(c_loc(pixels(1)), width, height, psm, vram_addr, dest_width, .true.)
  end subroutine ps2_gs_upload_texture_i8

  subroutine ps2_gs_upload_texture_i16(pixels, width, height, psm, vram_addr, dest_width)
    integer(c_int16_t), contiguous, target, intent(in) :: pixels(:)
    integer, intent(in) :: width, height, psm, vram_addr
    integer, intent(in), optional :: dest_width
    if (size(pixels) <= 0) return
    call ps2_gs_upload_texture_ptr(c_loc(pixels(1)), width, height, psm, vram_addr, dest_width, .true.)
  end subroutine ps2_gs_upload_texture_i16

  subroutine ps2_gs_upload_texture_i32(pixels, width, height, psm, vram_addr, dest_width)
    integer(c_int32_t), contiguous, target, intent(in) :: pixels(:)
    integer, intent(in) :: width, height, psm, vram_addr
    integer, intent(in), optional :: dest_width
    if (size(pixels) <= 0) return
    call ps2_gs_upload_texture_ptr(c_loc(pixels(1)), width, height, psm, vram_addr, dest_width, .true.)
  end subroutine ps2_gs_upload_texture_i32

  subroutine ps2_gs_screenshot(filename, fb, wait_finish, status)
    use ps2sdk_debug, only: ps2_screenshot_file
    character(len=*), intent(in) :: filename
    type(framebuffer_t), intent(in) :: fb
    logical, intent(in), optional :: wait_finish
    integer, intent(out), optional :: status
    logical :: do_wait
    integer(c_int) :: rc

    do_wait = .true.
    if (present(wait_finish)) do_wait = wait_finish
    ! Use idempotent GIF DMAC wait (avoid spinning on GS_CSR FINISH after draw_wait_finish)
    if (do_wait) rc = dma_channel_wait(DMA_CHANNEL_GIF, 0_c_int)

    rc = ps2_screenshot_file(filename, int(ishft(fb%address, -6)), &
                             int(fb%width), int(fb%height), int(fb%psm))
    if (present(status)) status = int(rc)
  end subroutine ps2_gs_screenshot

  function ps2_gs_draw_point(q, x, y, r, g, b, a, z, ctx) result(q_out)
    type(c_ptr), intent(in) :: q
    real(c_float), intent(in) :: x, y
    integer, intent(in) :: r, g, b
    integer, intent(in), optional :: a, z, ctx
    type(c_ptr) :: q_out
    integer :: alpha_val, z_val, ctx_val
    alpha_val = 128; if (present(a)) alpha_val = a
    z_val = 1;       if (present(z)) z_val = z
    ctx_val = 0;     if (present(ctx)) ctx_val = ctx
    q_out = ps2_draw_point(q, int(ctx_val, c_int), x, y, int(z_val, c_int32_t), &
                           ps2_u8_to_i8(r), ps2_u8_to_i8(g), ps2_u8_to_i8(b), ps2_u8_to_i8(alpha_val))
  end function ps2_gs_draw_point

  function ps2_gs_draw_line(q, x0, y0, x1, y1, r, g, b, a, z0, z1, ctx) result(q_out)
    type(c_ptr), intent(in) :: q
    real(c_float), intent(in) :: x0, y0, x1, y1
    integer, intent(in) :: r, g, b
    integer, intent(in), optional :: a, z0, z1, ctx
    type(c_ptr) :: q_out
    integer :: alpha_val, zv0, zv1, ctx_val
    alpha_val = 128; if (present(a)) alpha_val = a
    zv0 = 1;         if (present(z0)) zv0 = z0
    zv1 = zv0;       if (present(z1)) zv1 = z1
    ctx_val = 0;     if (present(ctx)) ctx_val = ctx
    q_out = ps2_draw_line(q, int(ctx_val, c_int), x0, y0, int(zv0, c_int32_t), &
                          x1, y1, int(zv1, c_int32_t), &
                          ps2_u8_to_i8(r), ps2_u8_to_i8(g), ps2_u8_to_i8(b), ps2_u8_to_i8(alpha_val))
  end function ps2_gs_draw_line

  function ps2_gs_draw_tri(q, xy, r, g, b, a, z3, ctx, outline) result(q_out)
    type(c_ptr), intent(in) :: q
    real(c_float), intent(in) :: xy(6)
    integer, intent(in) :: r, g, b
    integer, intent(in), optional :: a, ctx
    integer(c_int32_t), target, intent(in), optional :: z3(3)
    logical, intent(in), optional :: outline
    type(c_ptr) :: q_out, z_ptr
    integer(c_int8_t) :: rgba(4)
    integer :: alpha_val, ctx_val
    logical :: is_outline

    alpha_val = 128
    if (present(a)) alpha_val = a
    ctx_val = 0
    if (present(ctx)) ctx_val = ctx
    is_outline = .false.
    if (present(outline)) is_outline = outline
    z_ptr = c_null_ptr
    if (present(z3)) z_ptr = c_loc(z3(1))

    rgba = [ps2_u8_to_i8(r), ps2_u8_to_i8(g), ps2_u8_to_i8(b), ps2_u8_to_i8(alpha_val)]
    if (is_outline) then
      q_out = ps2_draw_triangle_outline(q, int(ctx_val, c_int), xy, z_ptr, rgba)
    else
      q_out = ps2_draw_triangle_filled(q, int(ctx_val, c_int), xy, z_ptr, rgba)
    end if
  end function ps2_gs_draw_tri

  function ps2_gs_draw_rect(q, x0, y0, x1, y1, r, g, b, a, z0, z1, ctx, outline) result(q_out)
    type(c_ptr), intent(in) :: q
    real(c_float), intent(in) :: x0, y0, x1, y1
    integer, intent(in) :: r, g, b
    integer, intent(in), optional :: a, z0, z1, ctx
    logical, intent(in), optional :: outline
    type(c_ptr) :: q_out
    integer :: alpha_val, zv0, zv1, ctx_val
    logical :: is_outline

    alpha_val = 128
    if (present(a)) alpha_val = a
    zv0 = 1
    if (present(z0)) zv0 = z0
    zv1 = zv0
    if (present(z1)) zv1 = z1
    ctx_val = 0
    if (present(ctx)) ctx_val = ctx
    is_outline = .false.
    if (present(outline)) is_outline = outline

    if (is_outline) then
      q_out = ps2_draw_rect_outline(q, int(ctx_val, c_int), x0, y0, int(zv0, c_int32_t), &
        x1, y1, int(zv1, c_int32_t), ps2_u8_to_i8(r), ps2_u8_to_i8(g), ps2_u8_to_i8(b), &
        ps2_u8_to_i8(alpha_val))
    else
      q_out = ps2_draw_rect_filled(q, int(ctx_val, c_int), x0, y0, int(zv0, c_int32_t), &
        x1, y1, int(zv1, c_int32_t), ps2_u8_to_i8(r), ps2_u8_to_i8(g), ps2_u8_to_i8(b), &
        ps2_u8_to_i8(alpha_val))
    end if
  end function ps2_gs_draw_rect

  function ps2_gs_draw_rect_textured(q, x0, y0, u0, v0, x1, y1, u1, v1, r, g, b, a, z0, z1, ctx) result(q_out)
    type(c_ptr), intent(in) :: q
    real(c_float), intent(in) :: x0, y0, u0, v0, x1, y1, u1, v1
    integer, intent(in) :: r, g, b
    integer, intent(in), optional :: a, z0, z1, ctx
    type(c_ptr) :: q_out
    integer :: alpha_val, zv0, zv1, ctx_val
    alpha_val = 128; if (present(a)) alpha_val = a
    zv0 = 1;         if (present(z0)) zv0 = z0
    zv1 = zv0;       if (present(z1)) zv1 = z1
    ctx_val = 0;     if (present(ctx)) ctx_val = ctx
    q_out = ps2_draw_rect_textured(q, int(ctx_val, c_int), x0, y0, int(zv0, c_int32_t), &
                                   u0, v0, x1, y1, int(zv1, c_int32_t), u1, v1, &
                                   ps2_u8_to_i8(r), ps2_u8_to_i8(g), ps2_u8_to_i8(b), ps2_u8_to_i8(alpha_val))
  end function ps2_gs_draw_rect_textured

end module ps2sdk_gs
