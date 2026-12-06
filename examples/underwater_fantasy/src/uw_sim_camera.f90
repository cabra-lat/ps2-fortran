!! Camera choreography matching the six Abyssal Garden hero vistas,
!! smooth 60s closed-loop tour interpolation (with wide obstacle-free transit),
!! and DualShock 2 manual controls.
module uw_sim_camera
  use, intrinsic :: iso_c_binding
  use ps2sdk
  use uw_types
  use uw_gs_vram, only: g_res_mode
  use uw_mesh_geom
  implicit none
  private

  type(uw_camera_t), public, save :: g_cam
  type(ps2_pad_t),   public, save :: g_pad0
  real(c_float),     public, save :: g_look_tx = 0.0_c_float
  real(c_float),     public, save :: g_look_ty = 0.0_c_float
  real(c_float),     public, save :: g_look_tz = -24.0_c_float
  logical,           public, save :: g_use_lookat = .true.
  integer,           public, save :: g_req_res_mode = RES_480P

  integer, parameter :: NUM_WAYPOINTS = 10

  ! pose_times = [2, 11, 20, 31, 44, 51]:
  !   k= 1 (t= 0s): North ridge entry
  !   k= 2 (t= 2s): pose_1 - Whale Fluke Sanctuary (whale-fluke.jpg)
  !   k= 3 (t= 6s): East canyon swing clearing Whale Fluke pedestal cleanly
  !   k= 4 (t=11s): pose_2 - Breached Shipwreck Chasm (shipwreck.jpg)
  !   k= 5 (t=20s): pose_3 - Kelp Forest Cathedral (kelp-forest.jpg)
  !   k= 6 (t=31s): pose_4 - Barrel Sponge Reef Garden (sponge-garden.jpg)
  !   k= 7 (t=44s): pose_5 - Light Rays & Mist Boulders Basin (light-rays.jpg)
  !   k= 8 (t=51s): pose_6 - Purple Grotto Archway & Magenta Carpet (purple-grotto.jpg)
  !   k= 9 (t=56s): West canyon glide clearing central basin & Fluke pedestal
  !   k=10 (t=60s): Seamless loop back to North ridge entry
  real(c_float), parameter :: WP_T(NUM_WAYPOINTS) = [ &
    0.0_c_float,  2.0_c_float,  6.0_c_float, 11.0_c_float, 20.0_c_float, &
   31.0_c_float, 44.0_c_float, 51.0_c_float, 56.0_c_float, 60.0_c_float ]

  real(c_float), parameter :: WP_EX(NUM_WAYPOINTS) = [ &
   -3.8_c_float, -3.2_c_float, 12.5_c_float,  6.8_c_float, -6.5_c_float, &
  -11.5_c_float,-13.0_c_float,  2.0_c_float,-24.0_c_float, -3.8_c_float ]

  real(c_float), parameter :: WP_EY(NUM_WAYPOINTS) = [ &
   -6.6_c_float, -7.2_c_float, -5.8_c_float, -7.8_c_float, -7.2_c_float, &
   -6.4_c_float, -6.0_c_float, -7.2_c_float, -3.2_c_float, -6.6_c_float ]

  real(c_float), parameter :: WP_EZ(NUM_WAYPOINTS) = [ &
  -39.5_c_float,-38.0_c_float,-22.5_c_float,-11.5_c_float,-10.0_c_float, &
  -13.8_c_float, 13.0_c_float, 16.5_c_float,-14.0_c_float,-39.5_c_float ]

  real(c_float), parameter :: WP_TX(NUM_WAYPOINTS) = [ &
    0.2_c_float,  0.2_c_float, 15.5_c_float, 17.5_c_float,-19.0_c_float, &
  -20.5_c_float, -2.5_c_float,  2.0_c_float, -2.0_c_float,  0.2_c_float ]

  real(c_float), parameter :: WP_TY(NUM_WAYPOINTS) = [ &
   -1.8_c_float, -1.8_c_float, -1.2_c_float, -0.5_c_float,  1.8_c_float, &
   -6.8_c_float,  0.5_c_float, -3.2_c_float, -1.5_c_float, -1.8_c_float ]

  real(c_float), parameter :: WP_TZ(NUM_WAYPOINTS) = [ &
  -23.5_c_float,-23.5_c_float, -3.0_c_float,  2.0_c_float,-22.5_c_float, &
   -3.0_c_float, -0.5_c_float, 34.5_c_float,-22.0_c_float,-23.5_c_float ]

  public :: uw_sim_camera_init, uw_sim_set_scripted_camera, uw_sim_handle_pad

contains

  pure real(c_float) function smoothstep(t) result(s)
    real(c_float), intent(in) :: t
    real(c_float) :: u
    u = clamp01(t)
    s = u * u * (3.0_c_float - 2.0_c_float * u)
  end function smoothstep

  subroutine uw_sim_camera_init()
    g_cam%x = WP_EX(1)
    g_cam%y = WP_EY(1)
    g_cam%z = WP_EZ(1)
    g_look_tx = WP_TX(1)
    g_look_ty = WP_TY(1)
    g_look_tz = WP_TZ(1)
    g_cam%yaw = 0.0_c_float
    g_cam%pitch = 0.0_c_float
    g_use_lookat = .true.
  end subroutine uw_sim_camera_init

  subroutine uw_sim_set_scripted_camera(t_sec)
    real(c_float), intent(in) :: t_sec
    real(c_float) :: tc, u, y_floor
    integer :: k

    tc = modulo(t_sec, 60.0_c_float)
    k = 1
    do while (k < NUM_WAYPOINTS - 1 .and. tc >= WP_T(k + 1))
      k = k + 1
    end do
    u = smoothstep((tc - WP_T(k)) / max(0.01_c_float, WP_T(k + 1) - WP_T(k)))

    g_use_lookat = .true.
    g_cam%x = WP_EX(k) + (WP_EX(k + 1) - WP_EX(k)) * u + 0.12_c_float * sin(tc * 0.55_c_float)
    g_cam%y = WP_EY(k) + (WP_EY(k + 1) - WP_EY(k)) * u + 0.08_c_float * cos(tc * 0.45_c_float)
    g_cam%z = WP_EZ(k) + (WP_EZ(k + 1) - WP_EZ(k)) * u

    g_look_tx = WP_TX(k) + (WP_TX(k + 1) - WP_TX(k)) * u
    g_look_ty = WP_TY(k) + (WP_TY(k + 1) - WP_TY(k)) * u
    g_look_tz = WP_TZ(k) + (WP_TZ(k + 1) - WP_TZ(k)) * u

    y_floor = seabed_height(g_cam%x, g_cam%z) + 1.4_c_float
    if (g_cam%y < y_floor) g_cam%y = y_floor
    if (g_cam%y > 19.0_c_float) g_cam%y = 19.0_c_float
  end subroutine uw_sim_set_scripted_camera

  subroutine uw_sim_handle_pad(dt, manual_mode)
    real(c_float), intent(in) :: dt
    logical, intent(inout) :: manual_mode
    real(c_float) :: rx, ry, lx, ly, fwd_x, fwd_z, rgt_x, rgt_z, spd, y_floor

    call ps2_pad_poll(0, g_pad0)
    if (ps2_pad_just_pressed(g_pad0, PAD_R2)) then
      g_req_res_mode = mod(g_res_mode, NUM_RES_MODES) + 1
    else if (ps2_pad_just_pressed(g_pad0, PAD_L2)) then
      g_req_res_mode = modulo(g_res_mode - 2, NUM_RES_MODES) + 1
    end if
    if (ps2_pad_just_pressed(g_pad0, PAD_TRIANGLE)) then
      manual_mode = .not. manual_mode
      g_use_lookat = .not. manual_mode
    end if
    if (.not. manual_mode) return

    call ps2_pad_sticks(g_pad0, lx, ly, rx, ry)
    g_cam%yaw   = g_cam%yaw - rx * 1.65_c_float * dt
    g_cam%pitch = max(-1.15_c_float, min(1.15_c_float, g_cam%pitch - ry * 1.25_c_float * dt))

    fwd_x = sin(g_cam%yaw); fwd_z = cos(g_cam%yaw)
    rgt_x = cos(g_cam%yaw); rgt_z = -sin(g_cam%yaw)
    spd = merge(14.5_c_float, 7.5_c_float, ps2_pad_held(g_pad0, PAD_R1))

    g_cam%x = g_cam%x + (rgt_x * lx - fwd_x * ly) * spd * dt
    g_cam%z = g_cam%z + (rgt_z * lx - fwd_z * ly) * spd * dt
    if (ps2_pad_held(g_pad0, PAD_CROSS))  g_cam%y = g_cam%y + 6.5_c_float * dt
    if (ps2_pad_held(g_pad0, PAD_CIRCLE)) g_cam%y = g_cam%y - 6.5_c_float * dt

    g_cam%x = max(-42.0_c_float, min(42.0_c_float, g_cam%x))
    g_cam%z = max(-44.0_c_float, min(44.0_c_float, g_cam%z))
    y_floor = seabed_height(g_cam%x, g_cam%z) + 1.5_c_float
    g_cam%y = max(y_floor, min(19.5_c_float, g_cam%y))
  end subroutine uw_sim_handle_pad

end module uw_sim_camera
