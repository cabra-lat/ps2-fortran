!! Frame rendering pipeline coordinator for Abyssal Garden on PlayStation 2:
!! dual-zone turquoise/amethyst depth haze, caustics, view-frustum culling,
!! hero landmarks, barrel sponges, magenta floor turf, critters, and sorted alpha layers.
module uw_renderer
  use, intrinsic :: iso_c_binding
  use ps2sdk
  use uw_types
  use uw_gs_vram, only: g_screen_aspect, g_screen_w, g_screen_h
  use uw_gs_dma
  use uw_math_cop2
  use uw_textures
  use uw_meshes
  use uw_alpha_sort
  use uw_sim
  use uw_render_clip
  use uw_render_fx
  implicit none
  private

  real(c_float), public, save :: g_last_scene_ms = 0.0_c_float
  real(c_float), public, save :: g_last_fx_ms = 0.0_c_float
  integer,       public, save :: g_scene_tris = 0

  public :: uw_render_frame

contains

  logical function in_view_sphere(wx, wy, wz, rad, max_far_ovr) result(vis)
    real(c_float), intent(in) :: wx, wy, wz, rad
    real(c_float), intent(in), optional :: max_far_ovr
    real(c_float) :: dc, xc, yc, far_lim
    dc = s_view(3,1)*wx + s_view(3,2)*wy + s_view(3,3)*wz + s_view(3,4)
    far_lim = FOG_END + 5.0_c_float
    if (present(max_far_ovr)) far_lim = max_far_ovr
    if (dc < CAM_NEAR - rad .or. dc > far_lim) then
      vis = .false.; return
    end if
    xc = s_view(1,1)*wx + s_view(1,2)*wy + s_view(1,3)*wz + s_view(1,4)
    if (abs(xc) > max(0.0_c_float, dc) * 0.95_c_float + rad + 2.0_c_float) then
      vis = .false.; return
    end if
    yc = s_view(2,1)*wx + s_view(2,2)*wy + s_view(2,3)*wz + s_view(2,4)
    vis = (abs(yc) <= max(0.0_c_float, dc) * 0.78_c_float + rad + 2.0_c_float)
  end function in_view_sphere

  subroutine compute_zone_colors(cam_z, fog_r, fog_g, fog_b, top_r, top_g, top_b)
    real(c_float), intent(in) :: cam_z
    integer, intent(out) :: fog_r, fog_g, fog_b, top_r, top_g, top_b
    real(c_float) :: zt

    zt = max(0.0_c_float, min(1.0_c_float, (cam_z - 8.0_c_float) / 16.0_c_float))
    zt = zt * zt * (3.0_c_float - 2.0_c_float * zt)

    fog_r = nint(real(COL_FOG_CYAN(1), c_float) * 0.62_c_float * (1.0_c_float - zt) + &
                 real(COL_FOG_PURPLE(1), c_float) * zt)
    fog_g = nint(real(COL_FOG_CYAN(2), c_float) * 0.80_c_float * (1.0_c_float - zt) + &
                 real(COL_FOG_PURPLE(2), c_float) * zt)
    fog_b = nint(real(COL_FOG_CYAN(3), c_float) * 0.86_c_float * (1.0_c_float - zt) + &
                 real(COL_FOG_PURPLE(3), c_float) * zt)

    top_r = min(236, fog_r + 18)
    top_g = min(236, fog_g + 32)
    top_b = min(240, fog_b + 24)
  end subroutine compute_zone_colors

  subroutine render_static_environment(t_sec, model)
    real(c_float), intent(in) :: t_sec
    real(c_float), intent(out) :: model(4, 4)
    real(c_float) :: u_off, v_off, crag_rad
    integer :: i

    u_off = t_sec * 0.036_c_float
    v_off = t_sec * 0.024_c_float

    ! 1. Sculpted Seabed + Animated Caustics
    call mat4_identity(model)
    call uw_ensure_gs_state(TEX_SEABED, .true., .false., 0, 0, .false., .false.)
    call uw_transform_and_submit_mesh(g_mesh_seabed, model, .true., -1.0_c_float, 1.0_c_float, -1)
    call uw_submit_cached_overlay(g_mesh_seabed, model, TEX_CAUSTIC_A, u_off, v_off, 5.2_c_float, 5.2_c_float, 0.88_c_float, 42)

    ! 2. Breached Sunken Shipwreck seated in the east chasm + exposed timber ribs
    if (in_view_sphere(HUB_SHIP_X, 0.0_c_float, HUB_SHIP_Z, 16.5_c_float)) then
      call mat4_trs(HUB_SHIP_X, -4.8_c_float, HUB_SHIP_Z, -0.20_c_float, -0.56_c_float, 0.30_c_float, &
                    1.02_c_float, 1.02_c_float, 1.02_c_float, model)
      call uw_ensure_gs_state(TEX_SHIP_WOOD, .true., .false., 0, 0, .false., .false.)
      call uw_transform_and_submit_mesh(g_mesh_ship_hull, model, .true., -1.0_c_float, 1.0_c_float, -1)
      if (in_view_sphere(HUB_SHIP_X, 0.0_c_float, HUB_SHIP_Z, 16.5_c_float, 36.0_c_float)) then
        call uw_submit_cached_overlay(g_mesh_ship_hull, model, TEX_CAUSTIC_A, u_off * 1.1_c_float, -v_off, 2.5_c_float, 2.5_c_float, 0.72_c_float, 28)
      end if

      call mat4_trs(HUB_SHIP_X - 2.0_c_float, -9.2_c_float, HUB_SHIP_Z - 3.5_c_float, 0.0_c_float, -0.35_c_float, 0.0_c_float, &
                    1.0_c_float, 1.0_c_float, 1.0_c_float, model)
      call uw_ensure_gs_state(TEX_SHIP_WOOD, .true., .false., 0, 0, .false., .false.)
      call uw_transform_and_submit_mesh(g_mesh_debris, model, .false., -1.0_c_float, 0.95_c_float, -1)
    end if

    ! 3. Oblique Marble Whale Fluke Sculpture washed in animated caustics
    if (in_view_sphere(HUB_FLUKE_X, 0.0_c_float, HUB_FLUKE_Z, 11.5_c_float)) then
      call mat4_trs(HUB_FLUKE_X, -4.8_c_float, HUB_FLUKE_Z, -0.05_c_float, 0.28_c_float, 0.0_c_float, &
                    1.02_c_float, 1.02_c_float, 1.02_c_float, model)
      call uw_ensure_gs_state(TEX_WHALE_STONE, .true., .false., 0, 0, .false., .false.)
      call uw_transform_and_submit_mesh(g_mesh_whale_stone, model, .true., -1.0_c_float, 1.05_c_float, -1)
      if (in_view_sphere(HUB_FLUKE_X, 0.0_c_float, HUB_FLUKE_Z, 11.5_c_float, 34.0_c_float)) then
        call uw_submit_cached_overlay(g_mesh_whale_stone, model, TEX_CAUSTIC_B, -u_off * 1.2_c_float, v_off * 1.1_c_float, 2.6_c_float, 2.6_c_float, 0.92_c_float, 44)
      end if
    end if

    ! 4. Canyon Crags (kind=1), Purple Grotto Rock Arch (kind=2), Magenta Turf Clumps (kind=3)
    do i = 1, NUM_CRAGS
      crag_rad = merge(16.0_c_float, merge(11.0_c_float, 2.2_c_float, g_crags(i)%kind == 1), g_crags(i)%kind == 2)
      if (.not. in_view_sphere(g_crags(i)%x, g_crags(i)%y + merge(5.0_c_float, 0.6_c_float, g_crags(i)%kind /= 3), &
                              g_crags(i)%z, crag_rad, merge(FOG_END + 2.0_c_float, 34.0_c_float, g_crags(i)%kind /= 3))) cycle
      call mat4_trs(g_crags(i)%x, g_crags(i)%y, g_crags(i)%z, &
                    g_crags(i)%rx, g_crags(i)%ry, g_crags(i)%rz, &
                    g_crags(i)%sx, g_crags(i)%sy, g_crags(i)%sz, model)
      select case (g_crags(i)%kind)
        case (1)
          call uw_ensure_gs_state(TEX_ROCK_STRATA, .true., .false., 0, 0, .false., .false.)
          call uw_transform_and_submit_mesh(g_mesh_crag, model, .false., -1.0_c_float, 0.96_c_float, -1)
        case (2)
          call uw_ensure_gs_state(TEX_ROCK_STRATA, .true., .false., 0, 0, .false., .false.)
          call uw_transform_and_submit_mesh(g_mesh_arch, model, .true., -1.0_c_float, 0.98_c_float, -1)
          if (in_view_sphere(g_crags(i)%x, g_crags(i)%y + 5.0_c_float, g_crags(i)%z, 16.0_c_float, 34.0_c_float)) then
            call uw_submit_cached_overlay(g_mesh_arch, model, TEX_CAUSTIC_A, u_off, v_off, 2.8_c_float, 2.8_c_float, 0.78_c_float, 32)
          end if
        case (3)
          call uw_ensure_gs_state(TEX_MAG_TURF, .true., .true., 28, 0, .true., .false.)
          call uw_transform_and_submit_mesh(g_mesh_turf, model, .false., -1.0_c_float, 0.82_c_float, -2)
      end select
    end do
  end subroutine render_static_environment

  subroutine render_boulders_corals_and_critters(t_sec, model)
    real(c_float), intent(in) :: t_sec
    real(c_float), intent(inout) :: model(4, 4)
    integer :: i
    real(c_float) :: tint_b

    ! Boulders (grounded rocks + subtle high mist boulders)
    call uw_ensure_gs_state(TEX_ROCK_CRACKS, .true., .false., 0, 0, .false., .false.)
    do i = 1, NUM_BOULDERS
      if (.not. in_view_sphere(g_boulders(i)%x, g_boulders(i)%y, g_boulders(i)%z, g_boulders(i)%radius * 1.4_c_float, 42.0_c_float)) cycle
      call mat4_trs(g_boulders(i)%x, g_boulders(i)%y, g_boulders(i)%z, &
                    g_boulders(i)%rot_x, g_boulders(i)%rot_y, 0.0_c_float, &
                    g_boulders(i)%radius, g_boulders(i)%radius * 0.86_c_float, g_boulders(i)%radius, model)
      tint_b = merge(0.96_c_float, 1.32_c_float, i <= 6)
      call uw_transform_and_submit_mesh(g_mesh_boulder, model, .false., -1.0_c_float, tint_b, -1)
    end do

    ! Ochre & Purple Barrel Sponges, Organ-Pipes, Sea Fans & Soft Anemones
    do i = 1, NUM_CORAL_INST
      if (.not. in_view_sphere(g_corals(i)%x, g_corals(i)%y + 1.2_c_float, g_corals(i)%z, g_corals(i)%scale * 1.6_c_float, 32.0_c_float)) cycle
      if (g_corals(i)%kind == 5) then
        call uw_emit_waving_anemone(g_corals(i), t_sec)
      else
        call mat4_trs(g_corals(i)%x, g_corals(i)%y, g_corals(i)%z, &
                      0.0_c_float, g_corals(i)%yaw, 0.0_c_float, &
                      g_corals(i)%scale, g_corals(i)%scale, g_corals(i)%scale, model)
        if (g_corals(i)%kind == 4) then
          call uw_ensure_gs_state(g_mesh_corals(4)%tex_id, .true., .true., 24, 0, .false., .false., clut_ovr=g_corals(i)%clut_id)
        else
          call uw_ensure_gs_state(g_mesh_corals(g_corals(i)%kind)%tex_id, .true., .false., 0, 0, .false., .false., clut_ovr=g_corals(i)%clut_id)
        end if
        call uw_transform_and_submit_mesh(g_mesh_corals(g_corals(i)%kind), model, .false., -1.0_c_float, 1.0_c_float, -1)
      end if
    end do

    ! Manta Rays
    do i = 1, NUM_MANTAS
      if (.not. in_view_sphere(g_mantas(i)%x, g_mantas(i)%y, g_mantas(i)%z, 6.2_c_float)) cycle
      call uw_emit_skeletal_manta(g_mantas(i), t_sec)
    end do

    ! Schooling Reef Fish
    call uw_ensure_gs_state(TEX_FISH_SMALL, .true., .false., 0, 0, .true., .false.)
    do i = 1, NUM_FISH_TOTAL
      if (.not. in_view_sphere(g_fish(i)%x, g_fish(i)%y, g_fish(i)%z, 1.4_c_float, 26.0_c_float)) cycle
      call uw_emit_waving_fish(g_fish(i), t_sec)
    end do
  end subroutine render_boulders_corals_and_critters

  subroutine uw_render_frame(t_sec, wait_vsync, qwc_out, hud_state, hud_stats)
    real(c_float),         intent(in)           :: t_sec
    logical,               intent(in)           :: wait_vsync
    integer,               intent(out), optional :: qwc_out
    type(ps2_hud_state_t), intent(in),  optional :: hud_state
    type(ps2_hud_stats_t), intent(in),  optional :: hud_stats
    real(c_float) :: model(4, 4), dir_x, dir_y, dir_z, cam_rx, cam_rz, len_h, dc, xc, pop_a, twk
    integer :: i, k, s_kind, s_idx, prev_kind, qwc_val, top_r, top_g, top_b
    integer(c_int64_t) :: rt0, rt_scene, rt_fx, rate_hz

    rate_hz = max(1_c_int64_t, ps2_timer_hz())
    rt0 = ps2_timer_ticks()
    call uw_cop2_reset_frame_counters()
    call uw_dma_begin_frame()
    call uw_reset_state_cache()

    call compute_zone_colors(g_cam%z, s_fog_r, s_fog_g, s_fog_b, top_r, top_g, top_b)
    call uw_emit_clear_screen(top_r, top_g, top_b, s_fog_r, s_fog_g, s_fog_b)
    call uw_textures_animate_cluts(t_sec)

    if (g_use_lookat) then
      call mat4_lookat(g_cam%x, g_cam%y, g_cam%z, g_look_tx, g_look_ty, g_look_tz, 0.0_c_float, 1.0_c_float, 0.0_c_float, s_view)
      dir_x = g_look_tx - g_cam%x; dir_z = g_look_tz - g_cam%z
    else
      dir_x = sin(g_cam%yaw) * cos(g_cam%pitch); dir_y = sin(g_cam%pitch); dir_z = cos(g_cam%yaw) * cos(g_cam%pitch)
      call mat4_lookat(g_cam%x, g_cam%y, g_cam%z, g_cam%x + dir_x, g_cam%y + dir_y, g_cam%z + dir_z, 0.0_c_float, 1.0_c_float, 0.0_c_float, s_view)
    end if
    len_h = max(1.0e-4_c_float, sqrt(dir_x*dir_x + dir_z*dir_z))
    cam_rx = dir_z / len_h; cam_rz = -dir_x / len_h

    call mat4_perspective(1.02_c_float, g_screen_aspect, CAM_NEAR, CAM_FAR, s_proj)
    call mat4_mul(s_proj, s_view, s_vp)

    call render_static_environment(t_sec, model)
    call render_boulders_corals_and_critters(t_sec, model)

    call mat4_trs(g_cam%x, 0.0_c_float, g_cam%z, 0.0_c_float, 0.0_c_float, 0.0_c_float, 1.0_c_float, 1.0_c_float, 1.0_c_float, model)
    call uw_ensure_gs_state(TEX_WATERBOX, .false., .false., 0, 1, .false., .false.)
    call uw_transform_and_submit_mesh(g_mesh_waterbox, model, .false., t_sec * 0.45_c_float, 0.65_c_float, -2, fge_ovr=.false.)
    rt_scene = ps2_timer_ticks()
    g_last_scene_ms = real(rt_scene - rt0, c_float) * 1000.0_c_float / real(rate_hz, c_float)

    call uw_alpha_sort_begin()
    do i = 1, NUM_KELP_COLS
      dc = s_view(3,1)*g_kelp(i)%x + s_view(3,2)*(g_kelp(i)%y + 6.0_c_float) + s_view(3,3)*g_kelp(i)%z + s_view(3,4)
      if (dc <= -4.5_c_float .or. dc >= FOG_END + 6.0_c_float) cycle
      xc = s_view(1,1)*g_kelp(i)%x + s_view(1,2)*(g_kelp(i)%y + 6.0_c_float) + s_view(1,3)*g_kelp(i)%z + s_view(1,4)
      if (abs(xc) <= max(0.0_c_float, dc) * 1.10_c_float + 4.5_c_float) call uw_alpha_sort_push(max(CAM_NEAR, dc), 1, i)
    end do
    do i = 1, NUM_GODRAYS
      dc = s_view(3,1)*(g_godrays(i)%x + 4.0_c_float) + s_view(3,2)*4.0_c_float + s_view(3,3)*g_godrays(i)%z + s_view(3,4)
      if (dc <= CAM_NEAR .or. dc >= FOG_END + 10.0_c_float) cycle
      xc = s_view(1,1)*(g_godrays(i)%x + 4.0_c_float) + s_view(1,2)*4.0_c_float + s_view(1,3)*g_godrays(i)%z + s_view(1,4)
      if (abs(xc) <= dc * 1.15_c_float + 7.0_c_float) call uw_alpha_sort_push(dc, 2, i)
    end do
    do i = 1, NUM_BLOOM_SOURCES
      dc = s_view(3,1)*g_blooms(i)%x + s_view(3,2)*g_blooms(i)%y + s_view(3,3)*g_blooms(i)%z + s_view(3,4)
      if (dc > CAM_NEAR .and. dc < 34.0_c_float) call uw_alpha_sort_push(dc, 5, i)
    end do
    do i = 1, NUM_BUBBLES
      if (g_sort_count >= MAX_SORT_ITEMS) exit
      dc = s_view(3,1)*g_bubbles(i)%x + s_view(3,2)*g_bubbles(i)%y + s_view(3,3)*g_bubbles(i)%z + s_view(3,4)
      if (dc < CAM_NEAR .or. dc > 28.0_c_float) cycle
      xc = s_view(1,1)*g_bubbles(i)%x + s_view(1,2)*g_bubbles(i)%y + s_view(1,3)*g_bubbles(i)%z + s_view(1,4)
      if (abs(xc) <= abs(dc) * 1.15_c_float + 2.0_c_float) call uw_alpha_sort_push(dc, 3, i)
    end do
    do i = 1, NUM_PLANKTON
      if (g_sort_count >= MAX_SORT_ITEMS) exit
      dc = s_view(3,1)*g_plankton(i)%x + s_view(3,2)*g_plankton(i)%y + s_view(3,3)*g_plankton(i)%z + s_view(3,4)
      if (dc < CAM_NEAR .or. dc > 26.0_c_float) cycle
      xc = s_view(1,1)*g_plankton(i)%x + s_view(1,2)*g_plankton(i)%y + s_view(1,3)*g_plankton(i)%z + s_view(1,4)
      if (abs(xc) <= abs(dc) * 1.15_c_float + 1.5_c_float) call uw_alpha_sort_push(dc, 4, i)
    end do
    call uw_alpha_sort_execute()

    prev_kind = -1
    do k = 1, g_sort_count
      s_kind = uw_sort_item_kind(g_sort_items(k))
      s_idx  = uw_sort_item_index(g_sort_items(k))
      select case (s_kind)
        case (1)
          if (prev_kind /= 1) then
            call uw_ensure_gs_state(TEX_KELP_BASE, .true., .true., 40, 0, .true., .false.)
            call uw_tri_batch_begin(.true., .true., .true.)
          end if
          call uw_emit_sorted_kelp(s_idx, t_sec, cam_rx, cam_rz)
        case (2)
          if (prev_kind /= 2) then
            call uw_ensure_gs_state(TEX_NOISE, .false., .false., 0, 1, .true., .false.)
            call uw_tri_batch_begin(.true., .false., .true.)
          end if
          call uw_emit_sorted_godray(s_idx, t_sec, cam_rx, cam_rz)
        case (5)
          if (prev_kind /= 5 .and. prev_kind /= 4) then
            call uw_ensure_gs_state(TEX_BLOOM, .false., .false., 0, 1, .true., .false.)
            call uw_sprite_batch_begin(.true., .false., .true.)
          end if
          twk = 0.80_c_float + 0.25_c_float * sin(t_sec * 2.8_c_float + g_blooms(s_idx)%phase)
          call uw_emit_world_sprite(g_blooms(s_idx)%x, g_blooms(s_idx)%y, g_blooms(s_idx)%z, &
                                    g_blooms(s_idx)%size * twk, 64, g_blooms(s_idx)%r, &
                                    g_blooms(s_idx)%g, g_blooms(s_idx)%b, nint(g_blooms(s_idx)%a * twk), .true.)
        case (3)
          if (prev_kind /= 3) then
            call uw_ensure_gs_state(TEX_BUBBLE, .false., .false., 0, 0, .true., .false.)
            call uw_sprite_batch_begin(.true., .true., .true.)
          end if
          pop_a = 1.0_c_float
          if (g_bubbles(s_idx)%y > 20.5_c_float) pop_a = max(0.0_c_float, (22.8_c_float - g_bubbles(s_idx)%y) / 2.3_c_float)
          call uw_emit_world_sprite(g_bubbles(s_idx)%x, g_bubbles(s_idx)%y, g_bubbles(s_idx)%z, &
                                    g_bubbles(s_idx)%size * (0.4_c_float + 0.6_c_float * pop_a), 64, &
                                    g_bubbles(s_idx)%r, g_bubbles(s_idx)%g, g_bubbles(s_idx)%b, &
                                    nint(real(g_bubbles(s_idx)%a, c_float) * pop_a), .false.)
        case (4)
          if (prev_kind /= 4 .and. prev_kind /= 5) then
            call uw_ensure_gs_state(TEX_BLOOM, .false., .false., 0, 1, .true., .false.)
            call uw_sprite_batch_begin(.true., .false., .true.)
          end if
          twk = 0.45_c_float + 0.55_c_float * sin(t_sec * 3.5_c_float + g_plankton(s_idx)%phase)
          call uw_emit_world_sprite(g_plankton(s_idx)%x, g_plankton(s_idx)%y, g_plankton(s_idx)%z, &
                                    g_plankton(s_idx)%size, 64, g_plankton(s_idx)%r, &
                                    g_plankton(s_idx)%g, g_plankton(s_idx)%b, &
                                    nint(real(g_plankton(s_idx)%a, c_float) * max(0.15_c_float, twk)), .false.)
      end select
      prev_kind = s_kind
    end do
    call uw_batch_end()
    rt_fx = ps2_timer_ticks()
    g_last_fx_ms = real(rt_fx - rt_scene, c_float) * 1000.0_c_float / real(rate_hz, c_float)
    g_scene_tris = g_frame_tris

    if (present(hud_state) .and. present(hud_stats)) then
      if (hud_state%preset /= HUD_OFF) then
        call uw_hud_sprite_begin()
        call ps2_hud_render(hud_state, hud_stats, g_screen_w, g_screen_h, uw_hud_emit_rect)
        call uw_hud_sprite_end()
      end if
    end if

    call uw_dma_end_and_kick(wait_vsync=wait_vsync, qwc_out=qwc_val)
    if (present(qwc_out)) qwc_out = qwc_val
  end subroutine uw_render_frame

end module uw_renderer
