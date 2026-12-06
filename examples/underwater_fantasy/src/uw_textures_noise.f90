!! Pure procedural texture and noise synthesis (512x512 domain-warped
!! caustics, 256x256 seafloor sand, 128x128 surface maps, 64x64 sprites).
module uw_textures_noise
  use, intrinsic :: iso_c_binding
  use uw_types
  implicit none
  private

  public :: u8_to_i8, hash2d, tile_noise, fbm_tile, pack_rgba16_ps2, pack_rgba32_ps2
  public :: uw_build_caustics_256, uw_build_seabed_256, uw_build_textures_128, uw_build_textures_64

contains

  pure integer(c_int32_t) function pack_rgba32_ps2(r, g, b, a_0_128) result(c)
    integer, intent(in) :: r, g, b, a_0_128
    integer :: rr, gg, bb, aa
    rr = max(0, min(255, r))
    gg = max(0, min(255, g))
    bb = max(0, min(255, b))
    aa = max(0, min(128, a_0_128))
    c = int(ior(ior(rr, ishft(gg, 8)), ior(ishft(bb, 16), ishft(aa, 24))), c_int32_t)
  end function pack_rgba32_ps2

  pure integer(c_int16_t) function pack_rgba16_ps2(r, g, b, a1) result(c)
    integer, intent(in) :: r, g, b, a1
    integer :: r5, g5, b5, v
    r5 = max(0, min(31, r / 8))
    g5 = max(0, min(31, g / 8))
    b5 = max(0, min(31, b / 8))
    v = ior(ior(r5, ishft(g5, 5)), ior(ishft(b5, 10), ishft(iand(a1, 1), 15)))
    if (v >= 32768) v = v - 65536
    c = int(v, c_int16_t)
  end function pack_rgba16_ps2

  pure integer(c_int8_t) function u8_to_i8(v) result(res)
    integer, intent(in) :: v
    integer :: c
    c = max(0, min(255, v))
    if (c >= 128) c = c - 256
    res = int(c, c_int8_t)
  end function u8_to_i8

  pure real function hash2d(ix, iy, seed) result(res)
    integer, intent(in) :: ix, iy, seed
    integer(c_int64_t), parameter :: M32 = int(z'ffffffff', c_int64_t)
    integer(c_int64_t) :: n, x64, y64, s64
    x64 = iand(int(ix,   c_int64_t), M32)
    y64 = iand(int(iy,   c_int64_t), M32)
    s64 = iand(int(seed, c_int64_t), M32)
    n = iand(x64 * 374761393_c_int64_t, M32) + iand(y64 * 668265263_c_int64_t, M32) + &
        iand(s64 * 1442695041_c_int64_t, M32)
    n = iand(n, M32)
    n = iand(ieor(n, ishft(n, -13)) * 1274126177_c_int64_t, M32)
    n = ieor(n, ishft(n, -16))
    res = real(iand(n, 65535_c_int64_t)) / 65535.0
  end function hash2d

  real function tile_noise(u, v, freq, seed) result(val)
    real, intent(in) :: u, v
    integer, intent(in) :: freq, seed
    real :: x, y, fx, fy, n00, n10, n01, n11, nx0, nx1
    integer :: ix0, iy0, ix1, iy1
    x = modulo(u, 1.0) * real(freq); y = modulo(v, 1.0) * real(freq)
    ix0 = modulo(int(floor(x)), freq); iy0 = modulo(int(floor(y)), freq)
    ix1 = modulo(ix0 + 1, freq); iy1 = modulo(iy0 + 1, freq)
    fx = x - floor(x); fy = y - floor(y)
    fx = fx * fx * (3.0 - 2.0 * fx); fy = fy * fy * (3.0 - 2.0 * fy)
    n00 = hash2d(ix0, iy0, seed); n10 = hash2d(ix1, iy0, seed)
    n01 = hash2d(ix0, iy1, seed); n11 = hash2d(ix1, iy1, seed)
    nx0 = n00 + (n10 - n00) * fx; nx1 = n01 + (n11 - n01) * fx
    val = nx0 + (nx1 - nx0) * fy
  end function tile_noise

  real function fbm_tile(u, v, base_f, seed) result(s)
    real, intent(in) :: u, v
    integer, intent(in) :: base_f, seed
    s = 0.55 * tile_noise(u, v, base_f, seed) + &
        0.30 * tile_noise(u, v, base_f * 2, seed + 19) + &
        0.15 * tile_noise(u, v, base_f * 4, seed + 47)
  end function fbm_tile

  subroutine uw_build_caustics_256(buf, seed)
    ! 8-bit smooth aqua caustics (CLUT_OCEAN_BASE 192..255: alpha 0..128, 16K words in GS eDRAM)
    integer(c_int8_t), intent(out) :: buf(256 * 256)
    integer, intent(in) :: seed
    integer :: x, y, idx
    real :: u, v, uw, vw, w1, w2, w3, w4, d1, d2, d3, d4, rib, ph

    ph = real(modulo(seed, 31)) * 0.41
    idx = 0
    do y = 0, 255
      v = real(y) / 256.0
      do x = 0, 255
        u = real(x) / 256.0
        idx = idx + 1
        uw = u + 0.085 * sin(v * 12.56637 + u * 6.28318 + ph) + 0.040 * cos((u * 2.0 - v) * 18.84956 + ph * 1.7)
        vw = v + 0.085 * cos(u * 12.56637 - v * 6.28318 - ph) + 0.040 * sin((u + v * 2.0) * 18.84956 + ph * 0.8)

        w1 = sin(uw * 31.41593 + vw * 12.56637 + ph)
        w2 = sin(vw * 25.13274 - uw * 18.84956 + ph * 1.9)
        w3 = cos((uw * 18.84956 + vw * 31.41593) + sin(uw * 12.56637) * 1.6 - ph)
        w4 = sin((uw * 25.13274 - vw * 25.13274) + cos(vw * 12.56637) * 1.5 + ph * 2.3)

        d1 = max(0.0, 1.0 - abs(w1) * 2.3); d2 = max(0.0, 1.0 - abs(w2) * 2.3)
        d3 = max(0.0, 1.0 - abs(w3) * 2.5); d4 = max(0.0, 1.0 - abs(w4) * 2.6)
        rib = min(1.0, (d1*d1 + d2*d2 + d3*d3 + d4*d4) * 0.52 + (d1 * d3 + d2 * d4) * 1.10)
        if (rib > 0.06) then
          buf(idx) = u8_to_i8(192 + nint(min(1.0, rib ** 1.25) * 63.0))
        else
          buf(idx) = u8_to_i8(192)
        end if
      end do
    end do
  end subroutine uw_build_caustics_256

  subroutine uw_build_seabed_256(buf)
    integer(c_int8_t), intent(out) :: buf(256 * 256)
    integer :: x, y
    real :: u, v_uv, val
    do y = 0, 255
      v_uv = real(y) / 256.0
      do x = 0, 255
        u = real(x) / 256.0
        val = 0.24 * (0.5 + 0.5 * sin(u * 12.56637 + 3.2 * fbm_tile(u, v_uv, 4, 11))) + &
              0.52 * fbm_tile(u, v_uv, 6, 23) + 0.24 * tile_noise(u, v_uv, 12, 37)
        buf(y * 256 + x + 1) = u8_to_i8(max(0, min(63, nint(val * 63.0))))
      end do
    end do
  end subroutine uw_build_seabed_256

  subroutine uw_build_textures_128(tex128)
    integer(c_int8_t), intent(out) :: tex128(128 * 128, 17)
    integer :: x, y, idx, blade
    real :: u, v_uv, val, edge, streak, dx, dy, ring, bx, by, ang, d_blade

    do y = 0, 127
      v_uv = real(y) / 128.0
      do x = 0, 127
        u = real(x) / 128.0
        idx = y * 128 + x + 1

        ! 1: Soft volumetric sunlight shafts (feathered edges)
        edge = (sin(u * 3.14159265) ** 3.4) * (sin(v_uv * 3.14159265) ** 1.4)
        streak = 0.65 + 0.35 * sin(u * 12.566 + 1.8 * tile_noise(u, v_uv, 4, 31))
        tex128(idx, 1) = u8_to_i8(192 + nint(max(0.0, min(1.0, edge * streak)) * 63.0))

        ! 2: Abyssal Garden slender swaying kelp tower (wavy thin stipe + sweeping lanceolate ribbon fronds)
        dx = u - 0.5 - 0.045 * sin(v_uv * 6.2831853 + 0.6)
        streak = 0.0
        do blade = 1, 9
          bx = 0.06 + (real(blade - 1, 4) / 8.0) * 0.86
          ! Alternating slim lance-leaves arching gently outward then drooping gracefully
          ring = merge(1.0, -1.0, mod(blade, 2) == 0)
          if (dx * ring > -0.02) then
            by = v_uv - bx + 0.24 * (abs(dx) ** 1.35)
            d_blade = max(0.0, 1.0 - abs(by) / 0.068)
            edge = sin(max(0.0, min(1.0, abs(dx) / 0.44)) * 3.14159265)
            streak = max(streak, d_blade * (0.28 + 0.72 * edge))
          end if
        end do
        if (abs(dx) < 0.022) streak = max(streak, 0.85) ! slim flexible central stipe
        streak = streak * (max(0.0, min(1.0, (1.0 - abs(v_uv - 0.48) * 1.92))) ** 0.35)
        if (streak < 0.26 .or. v_uv < 0.02 .or. v_uv > 0.96) then
          tex128(idx, 2) = u8_to_i8(10)
        else
          val = streak * 0.60 + 0.40 * fbm_tile(u * 3.0, v_uv * 4.0, 8, 51)
          if (abs(dx) < 0.018) val = val * 0.45
          tex128(idx, 2) = u8_to_i8(64 + nint(max(0.0, min(1.0, val)) * 127.0))
        end if

        ! 3: Kelp detail / leaf shimmer
        val = max(0.0, min(1.0, (fbm_tile(u, v_uv, 8, 61) - 0.32) * 1.6))
        tex128(idx, 3) = u8_to_i8(192 + nint(val * 63.0))

        ! 4..6: Ribbed velvet barrel sponge flutes (fine pores), sea-fan filigree, knobby tube coral
        val = 0.26 + 0.38 * (0.5 + 0.5 * cos(u * 37.699 + 2.0 * fbm_tile(u * 2.0, v_uv * 2.0, 6, 71))) + &
              0.36 * fbm_tile(u * 3.0, v_uv * 3.0, 14, 77)
        tex128(idx, 4) = u8_to_i8(nint(max(0.08, min(0.96, val)) * 255.0))
        val = 0.58 * fbm_tile(u, v_uv, 12, 83) + 0.42 * (0.5 + 0.5 * cos((u * 8.0 + sin(v_uv * 12.0)) * 3.14))
        tex128(idx, 5) = u8_to_i8(nint(max(0.0, min(1.0, val)) * 255.0))
        val = 0.45 * fbm_tile(u, v_uv, 10, 91) + 0.55 * (0.5 + 0.5 * sin(8.0 * u + 4.0 * fbm_tile(u, v_uv, 8, 97)))
        tex128(idx, 6) = u8_to_i8(nint(max(0.10, min(0.92, val)) * 255.0))

        ! 7: Reef fish scales + side flank eye
        dx = u - 0.77; dy = v_uv - 0.42
        if (dx*dx + dy*dy < 0.00045) then
          tex128(idx, 7) = u8_to_i8(132)
        else
          val = 0.48 + 0.34 * cos((v_uv - 0.5) * 6.5) + 0.18 * sin(u * 18.0 + v_uv * 14.0)
          tex128(idx, 7) = u8_to_i8(144 + nint(max(0.0, min(1.0, val)) * 108.0))
        end if

        ! 8: Spotted Ocean Manta Ray dorsal sheen + bright shoulder spots + cream chevron border
        dx = abs(u - 0.5) * 2.0
        val = 0.16 + 0.32 * (dx ** 1.3) + 0.36 * max(0.0, tile_noise(u * 3.0, v_uv * 3.0, 12, 109) - 0.44) * (0.4 + 0.6 * dx) + &
              0.24 * exp(-28.0 * (dx - 0.78)**2)
        if (dx < 0.12) val = val * 0.55
        tex128(idx, 8) = u8_to_i8(nint(max(0.0, min(1.0, val)) * 124.0))

        ! 9..11: Stratified terraced canyon basalt, moss patina overlay, cracked boulders
        val = 0.24 * (0.5 + 0.5 * sin(v_uv * 18.85 + 3.2 * fbm_tile(u, v_uv, 5, 113))) + 0.76 * fbm_tile(u, v_uv, 6, 127)
        tex128(idx, 9) = u8_to_i8(68 + nint(max(0.0, min(1.0, val)) * 58.0))
        val = max(0.0, min(1.0, (fbm_tile(u, v_uv, 6, 131) - 0.44) * 1.6))
        tex128(idx, 10) = u8_to_i8(192 + nint(val * 48.0))
        val = 0.32 + 0.68 * abs(fbm_tile(u, v_uv, 8, 139) - 0.45) * 1.6
        tex128(idx, 11) = u8_to_i8(70 + nint(max(0.0, min(1.0, val)) * 56.0))

        ! 12..14: Ship weathered oak wood planks, remnant canvas, delicate sea moss
        val = 0.65 * fbm_tile(u * 0.5, v_uv * 4.0, 4, 149) + 0.35 * abs(sin(v_uv * 25.1327))
        tex128(idx, 12) = u8_to_i8(128 + nint(max(0.0, min(1.0, val)) * 63.0))
        edge = v_uv + 0.24 * sin(u * 18.85 + 1.2) + 0.16 * (fbm_tile(u * 2.0, v_uv, 6, 157) - 0.5)
        if (edge > 0.90 .or. abs(u - 0.5) > 0.48) then
          tex128(idx, 13) = u8_to_i8(12)
        else
          val = 0.48 + 0.24 * abs(sin(u * 18.85)) + 0.28 * fbm_tile(u * 1.5, v_uv, 6, 157)
          tex128(idx, 13) = u8_to_i8(48 + nint(max(0.0, min(1.0, val)) * 102.0))
        end if
        tex128(idx, 14) = u8_to_i8(8)

        ! 15: Sculpted Whale Tail marble/seafoam stone with lengthwise oceanic streaks (32..159)
        val = 0.40 * fbm_tile(u * 1.5, v_uv * 0.6, 8, 173) + &
              0.38 * tile_noise(u * 2.0, v_uv * 0.4, 12, 179) + &
              0.22 * (0.5 + 0.5 * sin(u * 12.566 + 1.8 * fbm_tile(u, v_uv, 4, 183)))
        tex128(idx, 15) = u8_to_i8(36 + nint(max(0.0, min(1.0, val)) * 118.0))

        ! 16: Vibrant Magenta Seafloor Turf & Feathery Plumes (well inside UV border, soft tapered tips)
        dx = u - 0.5; dy = max(0.03, 0.96 - v_uv)
        ang = atan2(dx, dy)
        ring = sqrt(dx * dx + dy * dy)
        val = cos(ang * 18.0 + 0.8 * sin(ring * 10.0))
        streak = max(0.0, 1.0 - ring / 0.72) * max(0.0, min(1.0, (val - 0.28) / 0.62)) * &
                 max(0.0, 1.0 - abs(dx) * 1.45) * merge(1.0, 0.0, v_uv > 0.16 .and. v_uv < 0.95)
        if (streak > 0.14) then
          tex128(idx, 16) = u8_to_i8(168 + nint(min(1.0, streak) * 87.0))
        else
          tex128(idx, 16) = u8_to_i8(0)
        end if

        ! 17: Sunlit Ocean Surface Dome overhead shimmer (192..255)
        val = 0.35 + 0.35 * sin(u * 6.283185 + 1.8 * fbm_tile(u, v_uv, 4, 181)) * &
                            cos(v_uv * 6.283185 - 1.6 * fbm_tile(v_uv, u, 4, 193)) + &
              0.30 * fbm_tile(u * 2.0, v_uv * 2.0, 4, 211)
        tex128(idx, 17) = u8_to_i8(192 + nint(max(0.0, min(1.0, val)) * 63.0))
      end do
    end do
  end subroutine uw_build_textures_128

  subroutine uw_build_textures_64(tex64)
    integer(c_int8_t), intent(out) :: tex64(64 * 64, 3)
    integer :: x, y, idx
    real :: u, v_uv, dx, dy, r2, ring, val
    do y = 0, 63
      v_uv = (real(y) + 0.5) / 64.0; dy = (v_uv - 0.5) * 2.0
      do x = 0, 63
        u = (real(x) + 0.5) / 64.0; dx = (u - 0.5) * 2.0
        r2 = dx*dx + dy*dy; idx = y * 64 + x + 1
        val = exp(-3.4 * r2) * max(0.0, 1.0 - r2)
        tex64(idx, 1) = u8_to_i8(192 + nint(max(0.0, min(1.0, val)) * 63.0))
        val = exp(-5.2 * r2) * max(0.0, 1.0 - r2)
        tex64(idx, 2) = u8_to_i8(192 + nint(max(0.0, min(1.0, val)) * 63.0))
        ring = sqrt(r2)
        if (ring > 0.92) then
          val = 0.0
        else
          val = 0.06 + 0.34 * exp(-16.0 * (ring - 0.70)**2) + 0.78 * exp(-24.0 * ((dx + 0.34)**2 + (dy + 0.34)**2))
        end if
        tex64(idx, 3) = u8_to_i8(192 + nint(max(0.0, min(1.0, val)) * 63.0))
      end do
    end do
  end subroutine uw_build_textures_64

end module uw_textures_noise
