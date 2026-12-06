!! Palette/CLUT synthesis, dynamic CLUT animation via DMA chain REF,
!! and synchronous GS eDRAM texture upload.
module uw_textures
  use, intrinsic :: iso_c_binding
  use ps2sdk
  use uw_types
  use uw_gs_vram
  use uw_gs_dma
  use uw_textures_noise
  implicit none
  private

  integer(c_int8_t),  target, save :: s_caustic_a(256 * 256)
  integer(c_int8_t),  target, save :: s_caustic_b(256 * 256)
  integer(c_int8_t),  target, save :: s_seabed(256 * 256)
  integer(c_int8_t),  target, save :: s_tex128(128 * 128, 17)
  integer(c_int8_t),  target, save :: s_tex64(64 * 64, 3)
  integer(c_int32_t), target, save :: s_clut_raw(256 * NUM_CLUTS + 4)
  integer(c_int32_t), pointer, save :: s_clut(:,:) => null()
  integer(c_int32_t), save :: s_base_coral(256, 4)

  integer, save :: s_slot128(NUM_TEXTURES) = 0
  integer, save :: s_slot64(NUM_TEXTURES)  = 0

  public :: uw_tex_pool_bytes, uw_textures_init, uw_textures_upload_vram, uw_textures_animate_cluts

contains

  integer(c_size_t) function uw_tex_pool_bytes() result(bytes)
    bytes = size(s_caustic_a, kind=c_size_t) + &
            size(s_caustic_b, kind=c_size_t) + &
            size(s_seabed, kind=c_size_t) + &
            size(s_tex128, kind=c_size_t) + &
            size(s_tex64, kind=c_size_t) + &
            size(s_clut_raw, kind=c_size_t) * 4_c_size_t + &
            size(s_base_coral, kind=c_size_t) * 4_c_size_t
  end function uw_tex_pool_bytes

  pure integer function csm1_swizzle(idx) result(sw)
    integer, intent(in) :: idx
    sw = ior(iand(idx, 231), ior(ishft(iand(idx, 8), 1), ishft(iand(idx, 16), -1)))
  end function csm1_swizzle

  subroutine set_clut_entry(clut_id, idx, r, g, b, a_0_128)
    integer, intent(in) :: clut_id, idx, r, g, b, a_0_128
    s_clut(csm1_swizzle(idx) + 1, clut_id) = pack_rgba32_ps2(r, g, b, a_0_128)
  end subroutine set_clut_entry

  subroutine build_cluts()
    integer :: i, r, g, b, a
    real :: t, wave

    ! 1: CLUT_OCEAN_BASE (0..63 turquoise-teal sand, 64..127 mossy slate canyon rock, 128..191 ship oak, 192..255 aqua glow)
    do i = 0, 63
      t = real(i) / 63.0
      call set_clut_entry(CLUT_OCEAN_BASE, i, nint(40.0 + t * 72.0), nint(108.0 + t * 88.0), nint(128.0 + t * 76.0), 128)
    end do
    do i = 64, 127
      t = real(i - 64) / 63.0
      call set_clut_entry(CLUT_OCEAN_BASE, i, nint(24.0 + t * 78.0), nint(54.0 + t * 88.0), nint(72.0 + t * 94.0), 128)
    end do
    do i = 128, 191
      t = real(i - 128) / 63.0
      call set_clut_entry(CLUT_OCEAN_BASE, i, nint(34.0 + t * 102.0), nint(28.0 + t * 70.0), nint(24.0 + t * 50.0), 128)
    end do
    do i = 192, 255
      t = real(i - 192) / 63.0
      call set_clut_entry(CLUT_OCEAN_BASE, i, nint(128.0 + t * 120.0), nint(208.0 + t * 38.0), nint(228.0 + t * 20.0), nint(t * 128.0))
    end do

    ! 2: CLUT_KELP_BIO (deep forest emerald -> warm sunlit olive-gold leaf shimmer)
    do i = 0, 63
      call set_clut_entry(CLUT_KELP_BIO, i, 24, 58, 44, 0)
    end do
    do i = 64, 191
      t = real(i - 64) / 127.0
      call set_clut_entry(CLUT_KELP_BIO, i, nint(18.0 + t * 62.0), nint(66.0 + t * 106.0), nint(42.0 + t * 56.0), 128)
    end do
    do i = 192, 255
      t = real(i - 192) / 63.0
      call set_clut_entry(CLUT_KELP_BIO, i, nint(28.0 + t * 54.0), nint(82.0 + t * 72.0), nint(54.0 + t * 44.0), nint(t * 116.0))
    end do

    ! 3..6: Smooth periodic C1 waves (zero wraparound seam during CLUT animation)
    do i = 0, 255
      t = real(i) / 256.0
      wave = 0.5 - 0.5 * cos(t * 6.2831853)
      ! Coral A: warm sandy-ochre barrel sponge
      s_base_coral(i+1, 1) = pack_rgba32_ps2(nint(96.0 + 78.0 * wave), nint(76.0 + 62.0 * wave), nint(44.0 + 38.0 * wave), 128)
      ! Coral B: rich velvet purple-violet barrel sponge
      s_base_coral(i+1, 2) = pack_rgba32_ps2(nint(64.0 + 72.0 * wave), nint(44.0 + 52.0 * wave), nint(108.0 + 82.0 * wave), 128)
      ! Coral C: soft mauve-rose & peach tube sponge cluster
      s_base_coral(i+1, 3) = pack_rgba32_ps2(nint(104.0 + 74.0 * wave), nint(62.0 + 58.0 * wave), nint(92.0 + 66.0 * wave), 128)
      ! Anemone / Sea Fan: twilight violet -> luminous pink-aqua tips
      a = merge(0, 128, i < 20)
      s_base_coral(i+1, 4) = pack_rgba32_ps2(nint(114.0 + 78.0 * wave), nint(56.0 + 68.0 * wave), nint(134.0 + 68.0 * wave), a)
    end do
    do i = 0, 255
      s_clut(csm1_swizzle(i) + 1, CLUT_CORAL_A) = s_base_coral(i+1, 1)
      s_clut(csm1_swizzle(i) + 1, CLUT_CORAL_B) = s_base_coral(i+1, 2)
      s_clut(csm1_swizzle(i) + 1, CLUT_CORAL_C) = s_base_coral(i+1, 3)
      s_clut(csm1_swizzle(i) + 1, CLUT_ANEMONE) = s_base_coral(i+1, 4)
    end do

    ! 7: CLUT_CREATURES (0..127 dark slate manta + spotted cream chevrons; 128..255 silver/aqua/gold reef fish)
    do i = 0, 127
      t = real(i) / 127.0
      call set_clut_entry(CLUT_CREATURES, i, nint(22.0 + (t ** 1.35) * 164.0), &
                          nint(48.0 + (t ** 1.1) * 164.0), nint(80.0 + t * 140.0), 128)
    end do
    do i = 128, 255
      t = real(i - 128) / 127.0
      call set_clut_entry(CLUT_CREATURES, i, nint(88.0 + 152.0 * t), &
                          nint(134.0 + 104.0 * t), nint(168.0 + 68.0 * (1.0 - 0.3 * t)), 128)
    end do

    ! 8: CLUT_STONE_TURF (0..31 transparent, 32..159 pale cyan-marble whale fluke, 160..255 glowing magenta seafloor turf)
    do i = 0, 31
      call set_clut_entry(CLUT_STONE_TURF, i, 196, 56, 152, 0)
    end do
    do i = 32, 159
      t = real(i - 32) / 127.0
      r = nint(96.0 + t * 102.0)
      g = nint(148.0 + t * 88.0)
      b = nint(164.0 + t * 76.0)
      call set_clut_entry(CLUT_STONE_TURF, i, r, g, b, 128)
    end do
    do i = 160, 255
      t = real(i - 160) / 95.0
      r = nint(164.0 + t * 84.0)
      g = nint(28.0 + t * 84.0)
      b = nint(132.0 + t * 92.0)
      a = nint((t ** 0.85) * 128.0)
      call set_clut_entry(CLUT_STONE_TURF, i, r, g, b, a)
    end do
  end subroutine build_cluts

  subroutine uw_textures_init()
    integer :: i, j, v, off
    integer(c_intptr_t) :: addr

    addr = transfer(c_loc(s_clut_raw(1)), 0_c_intptr_t)
    off = 1 + int(mod(16_c_intptr_t - mod(addr, 16_c_intptr_t), 16_c_intptr_t) / 4_c_intptr_t)
    call c_f_pointer(c_loc(s_clut_raw(off)), s_clut, [256, NUM_CLUTS])

    call build_cluts()
    call ps2_log_line("TEX: cluts built, building caustics 256x256 PSM8...")
    call uw_build_caustics_256(s_caustic_a, 101)
    call uw_build_caustics_256(s_caustic_b, 277)
    call ps2_log_line("TEX: caustics built, building seabed + 128x128...")
    call uw_build_seabed_256(s_seabed)

    s_slot128(TEX_NOISE)        = 1
    s_slot128(TEX_KELP_BASE)    = 2
    s_slot128(TEX_KELP_DETAIL)  = 3
    s_slot128(TEX_CORAL_SPONGE) = 4
    s_slot128(TEX_CORAL_BRANCH) = 5
    s_slot128(TEX_CORAL_BRAIN)  = 6
    s_slot128(TEX_FISH_SMALL)   = 7
    s_slot128(TEX_MANTA)        = 8
    s_slot128(TEX_ROCK_STRATA)  = 9
    s_slot128(TEX_ROCK_MOSS)    = 10
    s_slot128(TEX_ROCK_CRACKS)  = 11
    s_slot128(TEX_SHIP_WOOD)    = 12
    s_slot128(TEX_SHIP_DAMAGE)  = 13
    s_slot128(TEX_SHIP_ALGAE)   = 14
    s_slot128(TEX_WHALE_STONE)  = 15
    s_slot128(TEX_MAG_TURF)     = 16
    s_slot128(TEX_WATERBOX)     = 17

    s_slot64(TEX_BLOOM)         = 1
    s_slot64(TEX_PLANKTON)      = 2
    s_slot64(TEX_BUBBLE)        = 3

    call uw_build_textures_128(s_tex128)
    call uw_build_textures_64(s_tex64)
    call uw_textures_upload_vram()
  end subroutine uw_textures_init

  subroutine uw_textures_upload_vram()
    integer :: i, j, v

    call ps2_log_line("TEX: allocating GS eDRAM & uploading static textures...")
    i = uw_vram_alloc_tex(TEX_CAUSTIC_A, 256, 256, GS_PSM_8, 1, CLUT_OCEAN_BASE)
    i = uw_vram_alloc_tex(TEX_CAUSTIC_B, 256, 256, GS_PSM_8, 1, CLUT_OCEAN_BASE)
    i = uw_vram_alloc_tex(TEX_SEABED, 256, 256, GS_PSM_8, 1, CLUT_OCEAN_BASE)

    do j = 1, NUM_TEXTURES
      if (s_slot128(j) > 0) then
        select case (j)
          case (TEX_KELP_BASE, TEX_KELP_DETAIL, TEX_SHIP_ALGAE); i = CLUT_KELP_BIO
          case (TEX_CORAL_SPONGE); i = CLUT_CORAL_A
          case (TEX_CORAL_BRANCH); i = CLUT_ANEMONE
          case (TEX_CORAL_BRAIN);  i = CLUT_CORAL_C
          case (TEX_FISH_SMALL, TEX_MANTA); i = CLUT_CREATURES
          case (TEX_SHIP_DAMAGE, TEX_WHALE_STONE, TEX_MAG_TURF); i = CLUT_STONE_TURF
          case default; i = CLUT_OCEAN_BASE
        end select
        v = uw_vram_alloc_tex(j, 128, 128, GS_PSM_8, 1, i)
      else if (s_slot64(j) > 0) then
        v = uw_vram_alloc_tex(j, 64, 64, GS_PSM_8, 1, CLUT_OCEAN_BASE)
      end if
    end do

    do j = 1, NUM_CLUTS
      v = uw_vram_alloc_clut(j)
      call uw_upload_texture_sync(c_loc(s_clut(1, j)), 16, 16, GS_PSM_32, g_clut(j)%vram_word, 64)
    end do

    call uw_upload_texture_sync(c_loc(s_caustic_a(1)), 256, 256, GS_PSM_8, g_tex(TEX_CAUSTIC_A)%vram_word, 256)
    call uw_upload_texture_sync(c_loc(s_caustic_b(1)), 256, 256, GS_PSM_8, g_tex(TEX_CAUSTIC_B)%vram_word, 256)
    call uw_upload_texture_sync(c_loc(s_seabed(1)), 256, 256, GS_PSM_8, g_tex(TEX_SEABED)%vram_word, 256)

    do j = 1, NUM_TEXTURES
      if (s_slot128(j) > 0) then
        call uw_upload_texture_sync(c_loc(s_tex128(1, s_slot128(j))), 128, 128, GS_PSM_8, g_tex(j)%vram_word, 128)
      else if (s_slot64(j) > 0) then
        call uw_upload_texture_sync(c_loc(s_tex64(1, s_slot64(j))), 64, 64, GS_PSM_8, g_tex(j)%vram_word, 64)
      end if
    end do
  end subroutine uw_textures_upload_vram

  subroutine uw_textures_animate_cluts(t_sec)
    real(c_float), intent(in) :: t_sec
    integer :: i, shift, src_i, cid, cidx

    do cidx = 1, 4
      cid = CLUT_CORAL_A + cidx - 1
      shift = modulo(nint(t_sec * (14.0_c_float + real(cidx * 6, c_float))), 256)
      do i = 0, 255
        if (cidx == 4 .and. i < 20) then
          src_i = i
        else
          src_i = modulo(i + shift, 256)
        end if
        s_clut(csm1_swizzle(i) + 1, cid) = s_base_coral(src_i + 1, cidx)
      end do
      call uw_emit_clut_upload(cid, c_loc(s_clut(1, cid)))
    end do
  end subroutine uw_textures_animate_cluts

end module uw_textures
