!! Dynamic underwater visual effects: multi-frond kelp towers, skeletal manta
!! rays, waving reef fish, sunbeams, water dome ripples, sparkles, and bubbles.
module uw_render_fx
  use, intrinsic :: iso_c_binding
  use uw_types
  use uw_gs_vram, only: g_screen_w, g_screen_h, g_screen_aspect
  use uw_gs_dma
  use uw_math_cop2
  use uw_mesh_geom
  use uw_meshes
  use uw_sim
  use uw_render_clip
  implicit none
  private

  type(uw_mesh_t), save :: s_manta_work
  type(uw_mesh_t), save :: s_fish_work(MAX_FISH_MESHES)
  type(uw_mesh_t), save :: s_anemone_work
  logical, save :: s_work_init = .false.

  public :: uw_render_fx_init, uw_emit_world_sprite
  public :: uw_emit_skeletal_manta, uw_emit_waving_fish, uw_emit_waving_anemone
  public :: uw_emit_sorted_kelp, uw_emit_sorted_godray

contains

  subroutine clone_mesh_work(src, dst)
    type(uw_mesh_t), intent(in) :: src
    type(uw_mesh_t), intent(inout) :: dst
    call alloc_mesh(dst, src%nverts, src%ntris, src%tex_id, src%clut_override, &
                    src%backface_cull, src%receive_caustics)
    dst%vx(1:src%nverts) = src%vx(1:src%nverts)
    dst%vy(1:src%nverts) = src%vy(1:src%nverts)
    dst%vz(1:src%nverts) = src%vz(1:src%nverts)
    dst%nx(1:src%nverts) = src%nx(1:src%nverts)
    dst%ny(1:src%nverts) = src%ny(1:src%nverts)
    dst%nz(1:src%nverts) = src%nz(1:src%nverts)
    dst%u(1:src%nverts)  = src%u(1:src%nverts)
    dst%v(1:src%nverts)  = src%v(1:src%nverts)
    dst%cr(1:src%nverts) = src%cr(1:src%nverts)
    dst%cg(1:src%nverts) = src%cg(1:src%nverts)
    dst%cb(1:src%nverts) = src%cb(1:src%nverts)
    dst%ca(1:src%nverts) = src%ca(1:src%nverts)
    dst%bone(1:src%nverts) = src%bone(1:src%nverts)
    dst%tri_i(:, 1:src%ntris) = src%tri_i(:, 1:src%ntris)
  end subroutine clone_mesh_work

  subroutine uw_render_fx_init()
    integer :: sp
    if (s_work_init) return
    call clone_mesh_work(g_mesh_manta, s_manta_work)
    do sp = 1, MAX_FISH_MESHES
      call clone_mesh_work(g_mesh_fish(sp), s_fish_work(sp))
    end do
    call clone_mesh_work(g_mesh_corals(5), s_anemone_work)
    s_work_init = .true.
  end subroutine uw_render_fx_init

  subroutine uw_emit_world_sprite(wx, wy, wz, radius, tex_sz, r, g, b, a, additive)
    real(c_float), intent(in) :: wx, wy, wz, radius
    integer, intent(in) :: tex_sz, r, g, b, a
    logical, intent(in) :: additive
    real(c_float) :: xc, yc, wc, iw, sx, sy, rad_px, rad_py, fade, hw, hh
    integer :: x0, y0, x1, y1, z24, f8, rr, gg, bb, aa

    wc = s_vp(4,1)*wx + s_vp(4,2)*wy + s_vp(4,3)*wz + s_vp(4,4)
    if (wc < CAM_NEAR .or. wc > FOG_END) return
    iw = 1.0_c_float / wc
    xc = s_vp(1,1)*wx + s_vp(1,2)*wy + s_vp(1,3)*wz + s_vp(1,4)
    yc = s_vp(2,1)*wx + s_vp(2,2)*wy + s_vp(2,3)*wz + s_vp(2,4)

    hw = 0.5_c_float * real(g_screen_w, c_float)
    hh = 0.5_c_float * real(g_screen_h, c_float)
    sx = (xc * iw) * hw + hw
    sy = (yc * iw) * hh + hh
    rad_px = max(1.2_c_float, radius * (0.67_c_float * real(g_screen_w, c_float)) * iw)
    rad_py = rad_px * (g_screen_aspect * real(g_screen_h, c_float) / real(g_screen_w, c_float))

    if (sx + rad_px < 0.0_c_float .or. sx - rad_px > real(g_screen_w, c_float) .or. &
        sy + rad_py < 0.0_c_float .or. sy - rad_py > real(g_screen_h, c_float)) return

    x0 = uw_clamp_sx(sx - rad_px); x1 = uw_clamp_sx(sx + rad_px)
    y0 = uw_clamp_sy(sy - rad_py); y1 = uw_clamp_sy(sy + rad_py)
    z24 = uw_z24_from_w(wc)
    f8  = merge(255, uw_fog_byte(wc), additive)

    if (additive) then
      fade = 1.0_c_float - clamp01((wc - 10.0_c_float) / 28.0_c_float)
      rr = max(0, min(255, nint(real(r, c_float) * fade)))
      gg = max(0, min(255, nint(real(g, c_float) * fade)))
      bb = max(0, min(255, nint(real(b, c_float) * fade)))
      aa = max(0, min(128, nint(real(a, c_float) * fade)))
    else
      rr = r; gg = g; bb = b; aa = max(0, min(128, a))
    end if

    call uw_sprite_batch_push(x0, y0, x1, y1, z24, f8, 1.0_c_float, 1.0_c_float, &
                              real(tex_sz - 1, c_float), real(tex_sz - 1, c_float), rr, gg, bb, aa)
  end subroutine uw_emit_world_sprite

  subroutine uw_emit_skeletal_manta(m_inst, t_sec)
    type(uw_manta_t), intent(in) :: m_inst
    real(c_float), intent(in) :: t_sec
    integer :: i, bn
    real(c_float) :: ph, flap_in, flap_out, tail_w, heave, model(4, 4), x, y, z, span

    call uw_render_fx_init()
    ph = t_sec * 2.5_c_float + m_inst%phase
    flap_in  = sin(ph) * 0.24_c_float
    flap_out = sin(ph - 0.65_c_float) * 0.44_c_float
    tail_w   = sin(ph * 1.3_c_float) * 0.22_c_float
    heave    = -0.14_c_float * sin(ph)

    do i = 1, g_mesh_manta%nverts
      x = g_mesh_manta%vx(i); y = g_mesh_manta%vy(i); z = g_mesh_manta%vz(i)
      bn = int(g_mesh_manta%bone(i))
      select case (bn)
        case (0)
          y = y + heave
        case (1, 3)
          span = abs(x) - 0.65_c_float
          y = y + heave + flap_in * span
        case (2, 4)
          span = abs(x) - 0.65_c_float
          y = y + heave + flap_in * 1.65_c_float + flap_out * max(0.0_c_float, abs(x) - 2.3_c_float)
        case (5)
          x = x + tail_w * (-z - 1.05_c_float) * 0.45_c_float
          y = y + heave * 0.6_c_float + 0.08_c_float * cos(ph - 0.8_c_float) * (-z - 1.05_c_float)
      end select
      s_manta_work%vx(i) = x; s_manta_work%vy(i) = y; s_manta_work%vz(i) = z
    end do

    call mat4_trs(m_inst%x, m_inst%y, m_inst%z, -0.05_c_float, m_inst%yaw, 0.14_c_float * cos(ph * 0.5_c_float), &
                  m_inst%scale, m_inst%scale, m_inst%scale, model)
    call uw_ensure_gs_state(TEX_MANTA, .true., .false., 0, 0, .true., .false.)
    call uw_transform_and_submit_mesh(s_manta_work, model, .false., -1.0_c_float, 1.08_c_float, -1)
  end subroutine uw_emit_skeletal_manta

  subroutine uw_emit_waving_fish(f_inst, t_sec)
    type(uw_fish_t), intent(in) :: f_inst
    real(c_float), intent(in) :: t_sec
    integer :: sp, i, bn
    real(c_float) :: ph, amp, yaw, pitch, spd, model(4, 4)

    call uw_render_fx_init()
    sp = f_inst%species
    ph = t_sec * 8.5_c_float + f_inst%phase
    do i = 1, g_mesh_fish(sp)%nverts
      bn = int(g_mesh_fish(sp)%bone(i))
      amp = merge(0.01_c_float, real(bn, c_float) * 0.042_c_float, bn == 0)
      s_fish_work(sp)%vx(i) = g_mesh_fish(sp)%vx(i) + amp * sin(ph - real(bn, c_float) * 0.85_c_float)
      s_fish_work(sp)%vy(i) = g_mesh_fish(sp)%vy(i)
      s_fish_work(sp)%vz(i) = g_mesh_fish(sp)%vz(i)
    end do

    spd = max(0.2_c_float, sqrt(f_inst%vx*f_inst%vx + f_inst%vy*f_inst%vy + f_inst%vz*f_inst%vz))
    yaw = atan2(f_inst%vx, f_inst%vz)
    pitch = -asin(max(-0.5_c_float, min(0.5_c_float, f_inst%vy / spd)))
    call mat4_trs(f_inst%x, f_inst%y, f_inst%z, pitch, yaw, 0.0_c_float, &
                  f_inst%scale, f_inst%scale, f_inst%scale, model)

    do i = 1, g_mesh_fish(sp)%nverts
      s_fish_work(sp)%cr(i) = int(min(250, nint(real(g_mesh_fish(sp)%cr(i)) * real(f_inst%r) / 210.0)), c_int16_t)
      s_fish_work(sp)%cg(i) = int(min(250, nint(real(g_mesh_fish(sp)%cg(i)) * real(f_inst%g) / 210.0)), c_int16_t)
      s_fish_work(sp)%cb(i) = int(min(250, nint(real(g_mesh_fish(sp)%cb(i)) * real(f_inst%b) / 210.0)), c_int16_t)
    end do
    call uw_transform_and_submit_mesh(s_fish_work(sp), model, .false., -1.0_c_float, 1.0_c_float, -1)
  end subroutine uw_emit_waving_fish

  subroutine uw_emit_waving_anemone(c_inst, t_sec)
    type(uw_coral_inst_t), intent(in) :: c_inst
    real(c_float), intent(in) :: t_sec
    integer :: i, bn
    real(c_float) :: ph, sway_x, sway_z, model(4, 4)

    call uw_render_fx_init()
    ph = t_sec * 1.9_c_float + c_inst%phase
    do i = 1, s_anemone_work%nverts
      bn = int(g_mesh_corals(5)%bone(i))
      sway_x = 0.065_c_float * real(bn, c_float) * sin(ph + real(i, c_float) * 0.25_c_float)
      sway_z = 0.065_c_float * real(bn, c_float) * cos(ph * 0.85_c_float + real(i, c_float) * 0.25_c_float)
      s_anemone_work%vx(i) = g_mesh_corals(5)%vx(i) + sway_x
      s_anemone_work%vy(i) = g_mesh_corals(5)%vy(i)
      s_anemone_work%vz(i) = g_mesh_corals(5)%vz(i) + sway_z
    end do
    call mat4_trs(c_inst%x, c_inst%y, c_inst%z, 0.0_c_float, c_inst%yaw, 0.0_c_float, &
                  c_inst%scale, c_inst%scale, c_inst%scale, model)
    call uw_ensure_gs_state(TEX_CORAL_BRANCH, .true., .true., 40, 0, .false., .false., clut_ovr=c_inst%clut_id)
    call uw_transform_and_submit_mesh(s_anemone_work, model, .false., -1.0_c_float, 1.0_c_float, -1)
  end subroutine uw_emit_waving_anemone

  subroutine emit_world_quad(p00, p10, p01, p11, u0, u1, v0, v1, r, g, b, a_bot, a_top)
    real(c_float), intent(in) :: p00(3), p10(3), p01(3), p11(3), u0, u1, v0, v1
    integer, intent(in) :: r(2), g(2), b(2), a_bot, a_top
    type(clip_vtx_t) :: cv(4)
    real(c_float) :: pts(3, 4), uu(4), vv(4)
    integer :: k, rr, gg, bb, aa

    pts(:, 1) = p00; pts(:, 2) = p10; pts(:, 3) = p01; pts(:, 4) = p11
    uu = [u0, u1, u0, u1]
    vv = [v0, v0, v1, v1]

    do k = 1, 4
      cv(k)%x = s_vp(1,1)*pts(1,k) + s_vp(1,2)*pts(2,k) + s_vp(1,3)*pts(3,k) + s_vp(1,4)
      cv(k)%y = s_vp(2,1)*pts(1,k) + s_vp(2,2)*pts(2,k) + s_vp(2,3)*pts(3,k) + s_vp(2,4)
      cv(k)%z = s_vp(3,1)*pts(1,k) + s_vp(3,2)*pts(2,k) + s_vp(3,3)*pts(3,k) + s_vp(3,4)
      cv(k)%w = s_vp(4,1)*pts(1,k) + s_vp(4,2)*pts(2,k) + s_vp(4,3)*pts(3,k) + s_vp(4,4)
      cv(k)%s = uu(k); cv(k)%t = vv(k)
      rr = merge(r(1), r(2), k <= 2)
      gg = merge(g(1), g(2), k <= 2)
      bb = merge(b(1), b(2), k <= 2)
      aa = merge(a_bot, a_top, k <= 2)
      cv(k)%r = real(rr, c_float); cv(k)%g = real(gg, c_float)
      cv(k)%b = real(bb, c_float); cv(k)%a = real(aa, c_float)
    end do

    call uw_emit_clipped_tri(cv(1), cv(2), cv(3), 0.0_c_float, 0.0_c_float, 1.0_c_float, 1.0_c_float, -1)
    call uw_emit_clipped_tri(cv(2), cv(4), cv(3), 0.0_c_float, 0.0_c_float, 1.0_c_float, 1.0_c_float, -1)
  end subroutine emit_world_quad

  subroutine uw_emit_sorted_kelp(idx, t_sec, cam_rx, cam_rz)
    integer, intent(in) :: idx
    real(c_float), intent(in) :: t_sec, cam_rx, cam_rz
    integer :: s, segs
    real(c_float) :: seg_h, t0, t1, y0, y1, sw0, sw1, cz0, cz1, w0, w1, v0, v1
    real(c_float) :: p00(3), p10(3), p01(3), p11(3), sun_glint
    integer :: rgb_bot(3), rgb_top(3)

    segs = g_kelp(idx)%segs
    seg_h = g_kelp(idx)%height / real(segs, c_float)
    do s = 1, segs
      t0 = real(s - 1, c_float) / real(segs, c_float)
      t1 = real(s, c_float) / real(segs, c_float)
      y0 = g_kelp(idx)%y + t0 * g_kelp(idx)%height
      y1 = g_kelp(idx)%y + t1 * g_kelp(idx)%height

      sw0 = 0.55_c_float * (t0 ** 1.2_c_float) * sin(t_sec * g_kelp(idx)%speed + g_kelp(idx)%phase + t0 * 2.2_c_float)
      sw1 = 0.55_c_float * (t1 ** 1.2_c_float) * sin(t_sec * g_kelp(idx)%speed + g_kelp(idx)%phase + t1 * 2.2_c_float)
      cz0 = 0.35_c_float * (t0 ** 1.2_c_float) * cos(t_sec * g_kelp(idx)%speed * 0.8_c_float + g_kelp(idx)%phase)
      cz1 = 0.35_c_float * (t1 ** 1.2_c_float) * cos(t_sec * g_kelp(idx)%speed * 0.8_c_float + g_kelp(idx)%phase)

      w0 = g_kelp(idx)%width * (1.0_c_float - 0.42_c_float * t0)
      w1 = g_kelp(idx)%width * (1.0_c_float - 0.42_c_float * t1)

      p00 = [g_kelp(idx)%x + sw0 - cam_rx * w0, y0, g_kelp(idx)%z + cz0 - cam_rz * w0]
      p10 = [g_kelp(idx)%x + sw0 + cam_rx * w0, y0, g_kelp(idx)%z + cz0 + cam_rz * w0]
      p01 = [g_kelp(idx)%x + sw1 - cam_rx * w1, y1, g_kelp(idx)%z + cz1 - cam_rz * w1]
      p11 = [g_kelp(idx)%x + sw1 + cam_rx * w1, y1, g_kelp(idx)%z + cz1 + cam_rz * w1]

      sun_glint = max(0.0_c_float, (t1 - 0.45_c_float) / 0.55_c_float)
      rgb_bot = [nint(96.0_c_float + t0 * 44.0_c_float), nint(128.0_c_float + t0 * 42.0_c_float), nint(92.0_c_float + t0 * 18.0_c_float)]
      rgb_top = [nint(112.0_c_float + sun_glint * 76.0_c_float), nint(142.0_c_float + sun_glint * 60.0_c_float), nint(100.0_c_float + sun_glint * 16.0_c_float)]

      v0 = t0 * 2.0_c_float
      v1 = t1 * 2.0_c_float
      call emit_world_quad(p00, p10, p01, p11, 0.03_c_float, 0.97_c_float, v0, v1, &
                           [rgb_bot(1), rgb_top(1)], [rgb_bot(2), rgb_top(2)], [rgb_bot(3), rgb_top(3)], 128, 128)
    end do
  end subroutine uw_emit_sorted_kelp

  subroutine uw_emit_sorted_godray(idx, t_sec, cam_rx, cam_rz)
    integer, intent(in) :: idx
    real(c_float), intent(in) :: t_sec, cam_rx, cam_rz
    real(c_float) :: bx, by, bz, tx, ty, w_top, w_bot, pulse, dx_tilt
    real(c_float) :: p00(3), p10(3), p01(3), p11(3)
    integer :: rr, gg, bb, a_top, a_bot

    pulse = 0.72_c_float + 0.28_c_float * sin(t_sec * 1.15_c_float + g_godrays(idx)%phase)
    dx_tilt = g_godrays(idx)%tilt * g_godrays(idx)%height
    tx = g_godrays(idx)%x; ty = g_godrays(idx)%y
    bx = tx + dx_tilt + 0.65_c_float * sin(t_sec * 0.6_c_float + g_godrays(idx)%phase)
    by = ty - g_godrays(idx)%height
    bz = g_godrays(idx)%z

    w_top = g_godrays(idx)%width * 0.55_c_float
    w_bot = g_godrays(idx)%width * 1.45_c_float

    p00 = [bx - cam_rx * w_bot, by, bz - cam_rz * w_bot]
    p10 = [bx + cam_rx * w_bot, by, bz + cam_rz * w_bot]
    p01 = [tx - cam_rx * w_top, ty, bz - cam_rz * w_top]
    p11 = [tx + cam_rx * w_top, ty, bz + cam_rz * w_top]

    rr = nint(110.0_c_float * pulse)
    gg = nint(186.0_c_float * pulse)
    bb = nint(214.0_c_float * pulse)
    if (bz > 20.0_c_float) then
      rr = nint(156.0_c_float * pulse); gg = nint(154.0_c_float * pulse); bb = nint(228.0_c_float * pulse)
    end if
    a_top = max(8, min(64, nint(g_godrays(idx)%alpha * pulse * 128.0_c_float)))
    a_bot = max(2, a_top / 5)

    call emit_world_quad(p00, p10, p01, p11, 0.04_c_float, 0.96_c_float, 0.04_c_float, 0.96_c_float, &
                         [rr, rr], [gg, gg], [bb, bb], a_bot, a_top)
  end subroutine uw_emit_sorted_godray

end module uw_render_fx
