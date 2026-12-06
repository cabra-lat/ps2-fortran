!! Host gfortran verification of vu_omp_scene CPU fallback (zero PS2 SDK dependencies).
program test_host_cpu
  use, intrinsic :: iso_c_binding, only: c_float, c_int32_t
  use vu_omp_scene, only: step_orbs_vu0, render_lit_mesh_vu1
  implicit none

  real(c_float) :: pos_o(4, 2), vel_o(4, 2), acc_g(4), drag, dt_v
  real(c_float) :: exp_vx, exp_px
  real(c_float) :: mvp(4, 4), mrot(3, 3), sc(4), off(4)
  real(c_float) :: l1_dir(4), l1_col(4), amb(4), maxc(4), l2_dir(4), l2_col(4)
  real(c_float) :: vpos(4, 3), vnrm(4, 3), vcol(4, 3)
  integer(c_int32_t) :: out_rgba(4, 3), out_xyz(4, 3)

  ! 1. Verify !$vu0 simd fallback
  pos_o(:, 1) = [1.0_c_float, 2.0_c_float, 3.0_c_float, 1.0_c_float]
  vel_o(:, 1) = [0.5_c_float, -1.0_c_float, 0.25_c_float, 0.0_c_float]
  pos_o(:, 2) = [-2.0_c_float, 4.0_c_float, 1.0_c_float, 1.0_c_float]
  vel_o(:, 2) = [0.0_c_float, 0.0_c_float, -0.5_c_float, 0.0_c_float]
  acc_g = [0.0_c_float, -9.8_c_float, 0.0_c_float, 0.0_c_float]
  drag = 0.99_c_float
  dt_v = 0.02_c_float

  call step_orbs_vu0(2, pos_o, vel_o, acc_g, drag, dt_v)
  exp_vx = (0.5_c_float + 0.0_c_float * dt_v) * drag
  exp_px = 1.0_c_float + exp_vx * dt_v
  if (abs(vel_o(1, 1) - exp_vx) > 1.0e-5_c_float) stop 1
  if (abs(pos_o(1, 1) - exp_px) > 1.0e-5_c_float) stop 2

  ! 2. Verify !$vu1 parallel do fallback (2 visible verts + 1 off-frustum clipped vert)
  mvp = 0.0_c_float
  mvp(1, 1) = 1.0_c_float; mvp(2, 2) = 1.0_c_float; mvp(3, 3) = 1.0_c_float; mvp(4, 4) = 1.0_c_float
  mrot = 0.0_c_float
  mrot(1, 1) = 1.0_c_float; mrot(2, 2) = 1.0_c_float; mrot(3, 3) = 1.0_c_float
  sc  = [320.0_c_float, -224.0_c_float, -500000.0_c_float, 0.0_c_float]
  off = [2048.0_c_float + 320.0_c_float, 2048.0_c_float + 224.0_c_float, 524000.0_c_float, 0.0_c_float]
  l1_dir = [0.0_c_float, 1.0_c_float, 0.0_c_float, 0.0_c_float]
  l1_col = [1.0_c_float, 0.9_c_float, 0.8_c_float, 0.0_c_float]
  amb    = [0.2_c_float, 0.2_c_float, 0.3_c_float, 1.0_c_float]
  maxc   = [255.0_c_float, 255.0_c_float, 255.0_c_float, 255.0_c_float]
  l2_dir = [0.0_c_float, 0.0_c_float, 1.0_c_float, 0.0_c_float]
  l2_col = [0.2_c_float, 0.3_c_float, 0.5_c_float, 0.0_c_float]

  vpos(:, 1) = [0.0_c_float, 0.0_c_float, 0.0_c_float, 1.0_c_float]
  vpos(:, 2) = [0.5_c_float, 0.5_c_float, 0.0_c_float, 1.0_c_float]
  vpos(:, 3) = [5.0_c_float, 0.0_c_float, 0.0_c_float, 1.0_c_float]  ! outside clip |x| > |w|
  vnrm(:, 1) = [0.0_c_float, 1.0_c_float, 0.0_c_float, 0.0_c_float]
  vnrm(:, 2) = [0.0_c_float, 0.0_c_float, 1.0_c_float, 0.0_c_float]
  vnrm(:, 3) = [0.0_c_float, 1.0_c_float, 0.0_c_float, 0.0_c_float]
  vcol(:, 1) = [200.0_c_float, 150.0_c_float, 100.0_c_float, 128.0_c_float]
  vcol(:, 2) = [100.0_c_float, 200.0_c_float, 240.0_c_float, 128.0_c_float]
  vcol(:, 3) = [250.0_c_float, 250.0_c_float, 250.0_c_float, 128.0_c_float]

  call render_lit_mesh_vu1(3, mvp, mrot, sc, off, l1_dir, l1_col, amb, maxc, l2_dir, l2_col, &
                           vpos, vnrm, vcol, out_rgba, out_xyz)

  ! Centered screen coord check for vertex 1: (2048 + 320)*16 = 37888, (2048 + 224)*16 = 36352
  if (out_xyz(1, 1) /= 37888 .or. out_xyz(2, 1) /= 36352) stop 3
  if (out_xyz(4, 1) /= 0 .or. out_xyz(4, 3) /= 32768) stop 4
  if (out_rgba(1, 1) < 200 .or. out_rgba(1, 1) > 255) stop 5

  print '(A,2(1X,I0),A,I0,A,3(1X,I0))', &
    "HOST_CPU_TEST OK: v0_xy16=", out_xyz(1, 1), out_xyz(2, 1), &
    " v2_clip_adc=", out_xyz(4, 3), " v0_rgb=", out_rgba(1:3, 1)
end program test_host_cpu
