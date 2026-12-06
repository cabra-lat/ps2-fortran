!! Core PS2 GS state cache (with dynamic CLUT override), COP2 VU0 batch vertex
!! transformation, and 5-plane Sutherland-Hodgman frustum clipping.
module uw_render_clip
  use, intrinsic :: iso_c_binding
  use stdlib_optval, only: optval
  use uw_types
  use uw_gs_vram, only: g_screen_w, g_screen_h
  use uw_gs_dma
  use uw_math_cop2
  use uw_mesh_geom, only: clamp01
  implicit none
  private

  integer, public, parameter :: CACHE_MAX_VERTS = 4600

  integer,       public, save :: s_cx(CACHE_MAX_VERTS), s_cy(CACHE_MAX_VERTS), s_cz(CACHE_MAX_VERTS), s_cfog(CACHE_MAX_VERTS)
  real(c_float), public, save :: s_cq(CACHE_MAX_VERTS), s_cw(CACHE_MAX_VERTS)
  real(c_float), public, save :: s_cs(CACHE_MAX_VERTS), s_ct(CACHE_MAX_VERTS)
  integer,       public, save :: s_cr(CACHE_MAX_VERTS), s_cg(CACHE_MAX_VERTS), s_cb(CACHE_MAX_VERTS), s_ca(CACHE_MAX_VERTS)
  integer,       public, save :: s_cout(CACHE_MAX_VERTS)
  logical,       public, save :: s_cin(CACHE_MAX_VERTS)

  real(c_float), public, save :: s_view(4, 4), s_proj(4, 4), s_vp(4, 4)
  integer,       public, save :: s_fog_r = 24, s_fog_g = 128, s_fog_b = 170

  integer, save :: s_cur_tex = -1, s_cur_alpha = -1, s_cur_atest = -1, s_cur_zw = -1
  integer, save :: s_cur_texa = -1, s_cur_clamp = -1, s_cur_clut = -1

  public :: uw_reset_state_cache, uw_ensure_gs_state
  public :: uw_clamp_sx, uw_clamp_sy, uw_emit_clipped_tri
  public :: uw_transform_and_submit_mesh, uw_submit_cached_overlay

contains

  subroutine uw_reset_state_cache()
    s_cur_tex = -1; s_cur_alpha = -1; s_cur_atest = -1
    s_cur_zw  = -1; s_cur_texa  = -1; s_cur_clamp = -1; s_cur_clut = -1
  end subroutine uw_reset_state_cache

  subroutine uw_ensure_gs_state(tex_id, z_write, atest_en, atest_ref, alpha_mode, clamp_uv, texa_thresh, clut_ovr)
    integer, intent(in) :: tex_id, atest_ref, alpha_mode
    logical, intent(in) :: z_write, atest_en, clamp_uv, texa_thresh
    integer, intent(in), optional :: clut_ovr
    integer :: zw_i, at_i, tx_i, cl_i, cp_i

    zw_i = merge(1, 0, z_write)
    at_i = merge(atest_ref + 1, 0, atest_en)
    tx_i = merge(1, 0, texa_thresh)
    cl_i = merge(1, 0, clamp_uv)
    cp_i = optval(clut_ovr, 0)

    if (tex_id == s_cur_tex .and. zw_i == s_cur_zw .and. at_i == s_cur_atest .and. &
        alpha_mode == s_cur_alpha .and. cl_i == s_cur_clamp .and. &
        tx_i == s_cur_texa .and. cp_i == s_cur_clut) return

    call uw_batch_end()
    if (cp_i > 0) then
      call uw_emit_gs_render_state(tex_id, z_write, atest_en, atest_ref, alpha_mode, &
                                   clamp_uv, texa_thresh, .false., s_fog_r, s_fog_g, s_fog_b, .true., clut_ovr=cp_i)
    else
      call uw_emit_gs_render_state(tex_id, z_write, atest_en, atest_ref, alpha_mode, &
                                   clamp_uv, texa_thresh, .false., s_fog_r, s_fog_g, s_fog_b, .true.)
    end if
    s_cur_tex = tex_id; s_cur_zw = zw_i; s_cur_atest = at_i
    s_cur_alpha = alpha_mode; s_cur_clamp = cl_i; s_cur_texa = tx_i; s_cur_clut = cp_i
  end subroutine uw_ensure_gs_state

  pure integer function uw_clamp_sx(fx) result(ix)
    real(c_float), intent(in) :: fx
    ix = max(64 * 16, min(4030 * 16, nint((2048.0_c_float + fx) * 16.0_c_float)))
  end function uw_clamp_sx

  pure integer function uw_clamp_sy(fy) result(iy)
    real(c_float), intent(in) :: fy
    iy = max(64 * 16, min(4030 * 16, nint((2048.0_c_float + fy) * 16.0_c_float)))
  end function uw_clamp_sy

  subroutine uw_emit_clipped_tri(v1, v2, v3, u_off, v_off, u_scale, v_scale, alpha_ovr)
    type(clip_vtx_t), intent(in) :: v1, v2, v3
    real(c_float), intent(in) :: u_off, v_off, u_scale, v_scale
    integer, intent(in) :: alpha_ovr
    type(clip_vtx_t) :: pa(CLIP_MAX_VERTS), pb(CLIP_MAX_VERTS)
    integer :: ncur, nnext, plane, i, j
    real(c_float) :: iw, sx, sy, hw, hh
    integer :: x16(3), y16(3), z24(3), f8(3), r(3), g(3), b(3), a(3), vid(3)
    real(c_float) :: ss(3), tt(3), qq(3)

    hw = 0.5_c_float * real(g_screen_w, c_float)
    hh = 0.5_c_float * real(g_screen_h, c_float)
    pa(1) = v1; pa(2) = v2; pa(3) = v3
    ncur = 3
    do plane = 1, 6
      call uw_clip_poly_plane(pa, ncur, plane, pb, nnext)
      if (nnext < 3) return
      pa(1:nnext) = pb(1:nnext)
      ncur = nnext
    end do

    do i = 2, ncur - 1
      vid = [1, i, i + 1]
      do j = 1, 3
        iw = 1.0_c_float / max(CAM_NEAR, pa(vid(j))%w)
        sx = (pa(vid(j))%x * iw) * hw + hw
        sy = (pa(vid(j))%y * iw) * hh + hh
        x16(j) = uw_clamp_sx(sx); y16(j) = uw_clamp_sy(sy)
        z24(j) = uw_z24_from_w(pa(vid(j))%w); f8(j) = uw_fog_byte(pa(vid(j))%w)
        qq(j)  = iw
        ss(j)  = (pa(vid(j))%s * u_scale + u_off) * iw
        tt(j)  = (pa(vid(j))%t * v_scale + v_off) * iw
        r(j)   = max(0, min(255, nint(pa(vid(j))%r)))
        g(j)   = max(0, min(255, nint(pa(vid(j))%g)))
        b(j)   = max(0, min(255, nint(pa(vid(j))%b)))
        a(j)   = merge(alpha_ovr, max(0, min(128, nint(pa(vid(j))%a))), alpha_ovr >= 0)
      end do
      call uw_tri_batch_push(ss(1), tt(1), r(1), g(1), b(1), a(1), qq(1), x16(1), y16(1), z24(1), f8(1), &
                             ss(2), tt(2), r(2), g(2), b(2), a(2), qq(2), x16(2), y16(2), z24(2), f8(2), &
                             ss(3), tt(3), r(3), g(3), b(3), a(3), qq(3), x16(3), y16(3), z24(3), f8(3))
    end do
  end subroutine uw_emit_clipped_tri

  subroutine uw_transform_and_submit_mesh(m, model, cache_res, refract_t, tint_scale, alpha_ovr, fge_ovr)
    type(uw_mesh_t), intent(in) :: m
    real(c_float), intent(in) :: model(4, 4)
    logical, intent(in) :: cache_res
    real(c_float), intent(in) :: refract_t, tint_scale
    integer, intent(in) :: alpha_ovr
    logical, intent(in), optional :: fge_ovr

    real(c_float) :: mvp(4, 4), xc, yc, zc, wc, iw, sx, sy, u_use, v_use, dist_fade, hw, hh
    integer :: base_v, chunk, k, i, i1, i2, i3, oc, tri_alpha_ovr
    integer(c_int64_t) :: dx1, dy1, dx2, dy2
    logical :: use_fog, use_abe, do_cull
    type(clip_vtx_t) :: cv(3)

    do_cull = m%backface_cull

    use_fog = optval(fge_ovr, .true.)
    use_abe = (alpha_ovr >= 0 .or. alpha_ovr == -2)
    tri_alpha_ovr = merge(alpha_ovr, -1, alpha_ovr >= 0)

    call mat4_mul(s_vp, model, mvp)
    hw = 0.5_c_float * real(g_screen_w, c_float)
    hh = 0.5_c_float * real(g_screen_h, c_float)

    base_v = 0
    do while (base_v < m%nverts)
      chunk = min(COP2_BATCH_VERTS, m%nverts - base_v)
      do k = 1, chunk
        i = base_v + k
        g_vin(1, k) = m%vx(i); g_vin(2, k) = m%vy(i); g_vin(3, k) = m%vz(i); g_vin(4, k) = 1.0_c_float
      end do
      call uw_cop2_transform_chunk(mvp, chunk)

      do k = 1, chunk
        i = base_v + k
        if (i > CACHE_MAX_VERTS) exit
        xc = g_vout(1, k); yc = g_vout(2, k); zc = g_vout(3, k); wc = g_vout(4, k)
        u_use = m%u(i); v_use = m%v(i)
        if (refract_t >= 0.0_c_float) then
          u_use = u_use + 0.032_c_float * sin(refract_t * 1.8_c_float + m%vx(i) * 0.45_c_float)
          v_use = v_use + 0.032_c_float * cos(refract_t * 1.5_c_float + m%vz(i) * 0.45_c_float)
        end if

        oc = 0
        if (wc < CAM_NEAR) oc = ior(oc, 16)
        if (wc > CAM_FAR)  oc = ior(oc, 32)
        if (xc < -wc * 2.35_c_float) oc = ior(oc, 1); if (xc > wc * 2.35_c_float) oc = ior(oc, 2)
        if (yc < -wc * 2.35_c_float) oc = ior(oc, 4); if (yc > wc * 2.35_c_float) oc = ior(oc, 8)
        s_cout(i) = 0
        if (wc < CAM_NEAR) s_cout(i) = ior(s_cout(i), 16)
        if (wc > CAM_FAR)  s_cout(i) = ior(s_cout(i), 32)
        if (xc < -wc) s_cout(i) = ior(s_cout(i), 1); if (xc > wc) s_cout(i) = ior(s_cout(i), 2)
        if (yc < -wc) s_cout(i) = ior(s_cout(i), 4); if (yc > wc) s_cout(i) = ior(s_cout(i), 8)
        s_cin(i)  = (oc == 0 .and. wc >= CAM_NEAR .and. wc <= CAM_FAR)

        dist_fade = 1.0_c_float - clamp01((wc - 14.0_c_float) / 28.0_c_float) * 0.25_c_float
        s_cr(i) = min(255, nint(real(m%cr(i), c_float) * tint_scale * dist_fade))
        s_cg(i) = min(255, nint(real(m%cg(i), c_float) * tint_scale * dist_fade))
        s_cb(i) = min(255, nint(real(m%cb(i), c_float) * tint_scale))
        s_ca(i) = merge(alpha_ovr, int(m%ca(i)), alpha_ovr >= 0)
        s_cs(i) = u_use; s_ct(i) = v_use; s_cw(i) = wc

        if (s_cin(i)) then
          iw = 1.0_c_float / wc
          sx = (xc * iw) * hw + hw
          sy = (yc * iw) * hh + hh
          s_cx(i) = uw_clamp_sx(sx); s_cy(i) = uw_clamp_sy(sy)
          s_cz(i) = uw_z24_from_w(wc); s_cfog(i) = uw_fog_byte(wc); s_cq(i) = iw
        else
          s_cx(i) = int(transfer(xc, 0_c_int32_t))
          s_cy(i) = int(transfer(yc, 0_c_int32_t))
          s_cz(i) = int(transfer(zc, 0_c_int32_t))
        end if
      end do
      base_v = base_v + chunk
    end do
    if (.not. cache_res .and. .false.) return

    call uw_tri_batch_begin(.true., use_fog, use_abe)
    do i = 1, m%ntris
      i1 = m%tri_i(1, i); i2 = m%tri_i(2, i); i3 = m%tri_i(3, i)
      if (iand(iand(s_cout(i1), s_cout(i2)), s_cout(i3)) /= 0) cycle
      if (s_cin(i1) .and. s_cin(i2) .and. s_cin(i3)) then
        if (do_cull) then
          dx1 = int(s_cx(i2) - s_cx(i1), c_int64_t); dy1 = int(s_cy(i2) - s_cy(i1), c_int64_t)
          dx2 = int(s_cx(i3) - s_cx(i1), c_int64_t); dy2 = int(s_cy(i3) - s_cy(i1), c_int64_t)
          if (dx1 * dy2 - dy1 * dx2 >= 0_c_int64_t) cycle
        end if
        call uw_tri_batch_push( &
          s_cs(i1) * s_cq(i1), s_ct(i1) * s_cq(i1), s_cr(i1), s_cg(i1), s_cb(i1), s_ca(i1), s_cq(i1), s_cx(i1), s_cy(i1), s_cz(i1), s_cfog(i1), &
          s_cs(i2) * s_cq(i2), s_ct(i2) * s_cq(i2), s_cr(i2), s_cg(i2), s_cb(i2), s_ca(i2), s_cq(i2), s_cx(i2), s_cy(i2), s_cz(i2), s_cfog(i2), &
          s_cs(i3) * s_cq(i3), s_ct(i3) * s_cq(i3), s_cr(i3), s_cg(i3), s_cb(i3), s_ca(i3), s_cq(i3), s_cx(i3), s_cy(i3), s_cz(i3), s_cfog(i3))
      else
        call clip_vertex_from_model(m, i1, mvp, i1, cv(1))
        call clip_vertex_from_model(m, i2, mvp, i2, cv(2))
        call clip_vertex_from_model(m, i3, mvp, i3, cv(3))
        call uw_emit_clipped_tri(cv(1), cv(2), cv(3), 0.0_c_float, 0.0_c_float, 1.0_c_float, 1.0_c_float, tri_alpha_ovr)
      end if
    end do
    call uw_batch_end()
  end subroutine uw_transform_and_submit_mesh

  pure subroutine clip_vertex_from_model(m, vi, mvp, ci, v)
    type(uw_mesh_t), intent(in) :: m
    integer, intent(in) :: vi, ci
    real(c_float), intent(in) :: mvp(4, 4)
    type(clip_vtx_t), intent(out) :: v
    v%x = mvp(1,1)*m%vx(vi) + mvp(1,2)*m%vy(vi) + mvp(1,3)*m%vz(vi) + mvp(1,4)
    v%y = mvp(2,1)*m%vx(vi) + mvp(2,2)*m%vy(vi) + mvp(2,3)*m%vz(vi) + mvp(2,4)
    v%z = mvp(3,1)*m%vx(vi) + mvp(3,2)*m%vy(vi) + mvp(3,3)*m%vz(vi) + mvp(3,4)
    v%w = s_cw(ci)
    v%s = s_cs(ci); v%t = s_ct(ci)
    v%r = real(s_cr(ci), c_float); v%g = real(s_cg(ci), c_float); v%b = real(s_cb(ci), c_float)
    v%a = real(s_ca(ci), c_float)
  end subroutine clip_vertex_from_model

  subroutine uw_submit_cached_overlay(m, model, tex_id, u_off, v_off, u_scale, v_scale, intensity, alpha_val, clut_ovr)
    type(uw_mesh_t), intent(in) :: m
    real(c_float), intent(in) :: model(4, 4), u_off, v_off, u_scale, v_scale, intensity
    integer, intent(in) :: tex_id, alpha_val
    integer, intent(in), optional :: clut_ovr
    integer :: i, i1, i2, i3, cr, cg, cb
    integer(c_int64_t) :: dx1, dy1, dx2, dy2
    real(c_float) :: mvp(4, 4)
    type(clip_vtx_t) :: cv(3)

    if (m%nverts > CACHE_MAX_VERTS) return
    call uw_ensure_gs_state(tex_id, .false., .false., 0, 1, .false., .false., clut_ovr=clut_ovr)
    call uw_tri_batch_begin(.true., .true., .true.)
    call mat4_mul(s_vp, model, mvp)

    do i = 1, m%ntris
      i1 = m%tri_i(1, i); i2 = m%tri_i(2, i); i3 = m%tri_i(3, i)
      if (iand(iand(s_cout(i1), s_cout(i2)), s_cout(i3)) /= 0) cycle
      if (min(s_cw(i1), min(s_cw(i2), s_cw(i3))) > 28.0_c_float) cycle
      if (s_cin(i1) .and. s_cin(i2) .and. s_cin(i3)) then
        if (m%backface_cull) then
          dx1 = int(s_cx(i2) - s_cx(i1), c_int64_t); dy1 = int(s_cy(i2) - s_cy(i1), c_int64_t)
          dx2 = int(s_cx(i3) - s_cx(i1), c_int64_t); dy2 = int(s_cy(i3) - s_cy(i1), c_int64_t)
          if (dx1 * dy2 - dy1 * dx2 >= 0_c_int64_t) cycle
        end if
        cr = min(255, nint(real(s_cr(i1), c_float) * intensity))
        cg = min(255, nint(real(s_cg(i1), c_float) * intensity))
        cb = min(255, nint(real(s_cb(i1), c_float) * intensity))
        call uw_tri_batch_push( &
          (s_cs(i1) * u_scale + u_off) * s_cq(i1), (s_ct(i1) * v_scale + v_off) * s_cq(i1), cr, cg, cb, alpha_val, s_cq(i1), s_cx(i1), s_cy(i1), s_cz(i1), s_cfog(i1), &
          (s_cs(i2) * u_scale + u_off) * s_cq(i2), (s_ct(i2) * v_scale + v_off) * s_cq(i2), cr, cg, cb, alpha_val, s_cq(i2), s_cx(i2), s_cy(i2), s_cz(i2), s_cfog(i2), &
          (s_cs(i3) * u_scale + u_off) * s_cq(i3), (s_ct(i3) * v_scale + v_off) * s_cq(i3), cr, cg, cb, alpha_val, s_cq(i3), s_cx(i3), s_cy(i3), s_cz(i3), s_cfog(i3))
      else
        call clip_vertex_from_model(m, i1, mvp, i1, cv(1))
        call clip_vertex_from_model(m, i2, mvp, i2, cv(2))
        call clip_vertex_from_model(m, i3, mvp, i3, cv(3))
        cv(1:3)%r = cv(1:3)%r * intensity
        cv(1:3)%g = cv(1:3)%g * intensity
        cv(1:3)%b = cv(1:3)%b * intensity
        call uw_emit_clipped_tri(cv(1), cv(2), cv(3), u_off, v_off, u_scale, v_scale, alpha_val)
      end if
    end do
    call uw_batch_end()
  end subroutine uw_submit_cached_overlay

end module uw_render_clip
