!! Pure-Fortran PS2 OpenMP-like VU0/VU1 Showcase:
!! Simulates 12 orbiting particles via !$vu0 simd (EE COP2) and renders a lit rotating
!! 3D Torus + Icosahedron + 4 orbiting Octahedra via !$vu1 parallel do (VU1 XGKICK PATH1).
program vu_omp_demo_main
  use, intrinsic :: iso_c_binding
  use ps2sdk
  use vu_omp_scene, only: step_orbs_vu0, render_lit_mesh_vu1
  implicit none

  integer, parameter :: SCR_W = 640
  integer, parameter :: SCR_H = 448
  integer, parameter :: TORUS_U = 24, TORUS_V = 16
  integer, parameter :: TORUS_VERTS = TORUS_U * TORUS_V * 6
  integer, parameter :: ICO_VERTS = 20 * 3
  integer, parameter :: OCT_VERTS = 8 * 3
  integer, parameter :: NUM_ORBS = 4

  type :: mesh_soa_t
    integer :: nv = 0
    real(c_float), allocatable :: pos(:,:), nrm(:,:), col(:,:)
    integer(c_int32_t), allocatable :: out_rgba(:,:), out_xyz(:,:)
  end type mesh_soa_t

  type(framebuffer_t) :: fb
  type(zbuffer_t) :: zb
  type(c_ptr) :: gif_pkt, q_gif
  type(mesh_soa_t) :: torus, ico, oct

  real(c_float) :: mat_proj(4,4), mat_view(4,4), mat_vp(4,4)
  real(c_float) :: mat_m(4,4), mat_mvp(4,4), mat_rot(3,3)
  real(c_float) :: sc(4), off(4), l1_dir(4), l1_col(4), amb(4), maxc(4), l2_dir(4), l2_col(4)
  real(c_float) :: orb_pos(4, NUM_ORBS), orb_vel(4, NUM_ORBS), acc_g(4), t_ang, dt_v
  integer(c_int64_t) :: t0, t1, sum_ticks, hz
  integer :: frame, n_frames, i, total_tris
  real(c_float) :: r_vec(3)
  character(len=256) :: line

  call ps2_log_line("VU_OMP_DEMO: initializing GS + VU0/VU1 OpenMP-like pipeline...")
  call ps2_iop_init_sio()
  call ps2_fortran_timers_init()
  hz = max(1_c_int64_t, ps2_timer_hz())

  call ps2_gs_init_screen(fb, zb, width=SCR_W, height=SCR_H, &
                          psm=GS_PSM_32, zsm=GS_ZBUF_24, &
                          z_enable=.true., z_method=ZTEST_METHOD_GREATER_EQUAL, &
                          interlace=.false., vsync=.false.)
  gif_pkt = packet_init(64_c_int, PACKET_NORMAL)

  call build_torus(torus, 1.38_c_float, 0.48_c_float)
  call build_icosahedron(ico, 0.72_c_float)
  call build_octahedron(oct, 0.24_c_float)
  total_tris = (torus%nv + ico%nv + NUM_ORBS * oct%nv) / 3

  call make_perspective(mat_proj, 48.0_c_float * 3.14159265_c_float / 180.0_c_float, &
                        real(SCR_W, c_float) / real(SCR_H, c_float), 1.0_c_float, 30.0_c_float)
  call make_lookat(mat_view, [0.0_c_float, 1.15_c_float, 5.25_c_float], &
                             [0.0_c_float, 0.0_c_float, 0.0_c_float], &
                             [0.0_c_float, 1.0_c_float, 0.0_c_float])
  mat_vp = matmul(mat_proj, mat_view)

  sc  = [ real(SCR_W, c_float) * 0.5_c_float, -real(SCR_H, c_float) * 0.5_c_float, -500000.0_c_float, 0.0_c_float ]
  off = [ 2048.0_c_float + real(SCR_W, c_float) * 0.5_c_float, &
          2048.0_c_float + real(SCR_H, c_float) * 0.5_c_float, 524000.0_c_float, 0.0_c_float ]

  l1_dir = normalize4([0.55_c_float, 0.80_c_float, 0.65_c_float, 0.0_c_float])
  l2_dir = normalize4([-0.75_c_float, -0.35_c_float, 0.45_c_float, 0.0_c_float])
  l1_col = [ 1.15_c_float, 1.08_c_float, 0.96_c_float, 0.0_c_float ]
  amb    = [ 0.22_c_float, 0.26_c_float, 0.36_c_float, 1.0_c_float ]
  maxc   = [ 255.0_c_float, 255.0_c_float, 255.0_c_float, 255.0_c_float ]
  l2_col = [ 0.28_c_float, 0.46_c_float, 0.72_c_float, 0.0_c_float ]

  do i = 1, NUM_ORBS
    t_ang = real(i - 1, c_float) * (3.14159265_c_float * 0.5_c_float)
    orb_pos(:, i) = [ 2.05_c_float * cos(t_ang), 0.35_c_float * sin(t_ang * 2.0_c_float), 1.95_c_float * sin(t_ang), 1.0_c_float ]
    orb_vel(:, i) = [ -2.75_c_float * sin(t_ang), 0.65_c_float * cos(t_ang * 2.0_c_float), 2.65_c_float * cos(t_ang), 0.0_c_float ]
  end do

  t_ang = 0.72_c_float
  dt_v = 0.035_c_float
  n_frames = 60
  sum_ticks = 0_c_int64_t

  do frame = 1, n_frames
    t0 = ps2_timer_ticks()

    ! Tier 1 (!$vu0 simd): advance orb spring motion on VU0 COP2
    do i = 1, NUM_ORBS
      r_vec = orb_pos(1:3, i)
      acc_g = [ -1.85_c_float * r_vec(1), -2.4_c_float * r_vec(2), -1.85_c_float * r_vec(3), 0.0_c_float ]
      call step_orbs_vu0(1, orb_pos(:, i), orb_vel(:, i), acc_g, 0.998_c_float, dt_v)
    end do

    call clear_framebuffer()

    ! Tier 2 (!$vu1 parallel do): draw Torus, Icosahedron, and 4 Octahedra directly via VU1 XGKICK PATH1
    call make_euler_trs(mat_m, 0.0_c_float, 0.0_c_float, 0.0_c_float, &
                        0.58_c_float + 0.22_c_float * sin(t_ang), 0.42_c_float * cos(t_ang * 0.8_c_float), &
                        t_ang * 0.5_c_float, 1.0_c_float)
    mat_mvp = matmul(mat_vp, mat_m)
    mat_rot = mat_m(1:3, 1:3)
    call render_lit_mesh_vu1(torus%nv, mat_mvp, mat_rot, sc, off, l1_dir, l1_col, amb, maxc, l2_dir, l2_col, &
                             torus%pos, torus%nrm, torus%col, torus%out_rgba, torus%out_xyz)

    call make_euler_trs(mat_m, 0.0_c_float, 0.0_c_float, 0.0_c_float, &
                        -t_ang * 1.1_c_float, -t_ang * 0.85_c_float, t_ang * 0.5_c_float, 1.0_c_float)
    mat_mvp = matmul(mat_vp, mat_m)
    mat_rot = mat_m(1:3, 1:3)
    call render_lit_mesh_vu1(ico%nv, mat_mvp, mat_rot, sc, off, l1_dir, l1_col, amb, maxc, l2_dir, l2_col, &
                             ico%pos, ico%nrm, ico%col, ico%out_rgba, ico%out_xyz)

    do i = 1, NUM_ORBS
      call make_euler_trs(mat_m, orb_pos(1, i), orb_pos(2, i), orb_pos(3, i), &
                          t_ang * 2.1_c_float + real(i, c_float), t_ang * 1.7_c_float, 0.0_c_float, 1.0_c_float)
      mat_mvp = matmul(mat_vp, mat_m)
      mat_rot = mat_m(1:3, 1:3)
      call render_lit_mesh_vu1(oct%nv, mat_mvp, mat_rot, sc, off, l1_dir, l1_col, amb, maxc, l2_dir, l2_col, &
                               oct%pos, oct%nrm, oct%col, oct%out_rgba, oct%out_xyz)
    end do

    t1 = ps2_timer_ticks()
    sum_ticks = sum_ticks + (t1 - t0)

    if (frame == 32) then
      call ps2_gs_screenshot("host:vu_omp_demo.tga", fb, wait_finish=.true.)
      call ps2_log_line("VU_OMP_DEMO: saved host:vu_omp_demo.tga")
    end if

    t_ang = t_ang + dt_v
  end do

  write(line, '(A,I0,A,I0,A,F6.2,A)') &
    "VU_OMP_DEMO STATS: frames=", n_frames, " tris=", total_tris, &
    " avg_frame_ms=", (real(sum_ticks, c_float) * 1000.0_c_float / real(hz, c_float)) / real(n_frames, c_float), &
    " (!$vu0 simd + !$vu1 parallel do)"
  call ps2_log_line(trim(line))

  call packet_free(gif_pkt)
  call ps2_gs_shutdown()
  call ps2_log_line("__PS2_DONE__ 0")
  stop 0

contains

  subroutine clear_framebuffer()
    integer(c_int) :: qwc_gif, rc
    call packet_reset(gif_pkt)
    q_gif = ps2_packet_data(gif_pkt)
    q_gif = draw_disable_tests(q_gif, 0_c_int, zb)
    q_gif = ps2_gs_clear(q_gif, fb, 12, 18, 38)
    q_gif = draw_enable_tests(q_gif, 0_c_int, zb)
    q_gif = draw_finish(q_gif)
    qwc_gif = ps2_packet_qwords(gif_pkt, q_gif)
    call FlushCache(WRITEBACK_DCACHE)
    rc = dma_channel_send_normal(DMA_CHANNEL_GIF, ps2_packet_data(gif_pkt), qwc_gif, 0_c_int, 0_c_int)
    call draw_wait_finish()
  end subroutine clear_framebuffer

  function normalize4(v) result(u)
    real(c_float), intent(in) :: v(4)
    real(c_float) :: u(4), len_v
    len_v = sqrt(max(1.0e-8_c_float, v(1)*v(1) + v(2)*v(2) + v(3)*v(3)))
    u = [v(1)/len_v, v(2)/len_v, v(3)/len_v, 0.0_c_float]
  end function normalize4

  subroutine alloc_mesh(m, nv)
    type(mesh_soa_t), intent(inout) :: m
    integer, intent(in) :: nv
    m%nv = nv
    allocate(m%pos(4, nv), m%nrm(4, nv), m%col(4, nv), m%out_rgba(4, nv), m%out_xyz(4, nv))
  end subroutine alloc_mesh

  subroutine set_vert(m, idx, p, n, c)
    type(mesh_soa_t), intent(inout) :: m
    integer, intent(in) :: idx
    real(c_float), intent(in) :: p(3), n(3), c(3)
    m%pos(:, idx) = [p(1), p(2), p(3), 1.0_c_float]
    m%nrm(:, idx) = [n(1), n(2), n(3), 0.0_c_float]
    m%col(:, idx) = [c(1), c(2), c(3), 128.0_c_float]
  end subroutine set_vert

  subroutine torus_point(u, v, r_maj, r_min, p, n, c)
    real(c_float), intent(in) :: u, v, r_maj, r_min
    real(c_float), intent(out) :: p(3), n(3), c(3)
    real(c_float) :: cu, su, cv, sv, rr
    cu = cos(u); su = sin(u); cv = cos(v); sv = sin(v)
    rr = r_maj + r_min * cv
    p = [ rr * cu, rr * su, r_min * sv ]
    n = [ cu * cv, su * cv, sv ]
    c = [ 120.0_c_float + 115.0_c_float * cos(u), &
          125.0_c_float + 110.0_c_float * cos(u + 2.094395_c_float), &
          135.0_c_float + 105.0_c_float * cos(u + 4.188790_c_float) ]
  end subroutine torus_point

  subroutine build_torus(m, r_maj, r_min)
    type(mesh_soa_t), intent(inout) :: m
    real(c_float), intent(in) :: r_maj, r_min
    integer :: iu, iv, idx
    real(c_float) :: u0, u1, v0, v1, twopi
    real(c_float) :: p00(3), n00(3), c00(3), p10(3), n10(3), c10(3)
    real(c_float) :: p11(3), n11(3), c11(3), p01(3), n01(3), c01(3)

    call alloc_mesh(m, TORUS_VERTS)
    twopi = 2.0_c_float * 3.14159265_c_float
    idx = 0
    do iu = 0, TORUS_U - 1
      u0 = twopi * real(iu, c_float) / real(TORUS_U, c_float)
      u1 = twopi * real(iu + 1, c_float) / real(TORUS_U, c_float)
      do iv = 0, TORUS_V - 1
        v0 = twopi * real(iv, c_float) / real(TORUS_V, c_float)
        v1 = twopi * real(iv + 1, c_float) / real(TORUS_V, c_float)
        call torus_point(u0, v0, r_maj, r_min, p00, n00, c00)
        call torus_point(u1, v0, r_maj, r_min, p10, n10, c10)
        call torus_point(u1, v1, r_maj, r_min, p11, n11, c11)
        call torus_point(u0, v1, r_maj, r_min, p01, n01, c01)
        idx = idx + 1; call set_vert(m, idx, p00, n00, c00)
        idx = idx + 1; call set_vert(m, idx, p10, n10, c10)
        idx = idx + 1; call set_vert(m, idx, p11, n11, c11)
        idx = idx + 1; call set_vert(m, idx, p00, n00, c00)
        idx = idx + 1; call set_vert(m, idx, p11, n11, c11)
        idx = idx + 1; call set_vert(m, idx, p01, n01, c01)
      end do
    end do
  end subroutine build_torus

  subroutine emit_flat_tri(m, idx, p0, p1, p2, col)
    type(mesh_soa_t), intent(inout) :: m
    integer, intent(inout) :: idx
    real(c_float), intent(in) :: p0(3), p1(3), p2(3), col(3)
    real(c_float) :: e1(3), e2(3), fn(3), len_fn
    e1 = p1 - p0; e2 = p2 - p0
    fn = [e1(2)*e2(3) - e1(3)*e2(2), e1(3)*e2(1) - e1(1)*e2(3), e1(1)*e2(2) - e1(2)*e2(1)]
    len_fn = sqrt(max(1.0e-8_c_float, dot_product(fn, fn)))
    fn = fn / len_fn
    idx = idx + 1; call set_vert(m, idx, p0, fn, col)
    idx = idx + 1; call set_vert(m, idx, p1, fn, col)
    idx = idx + 1; call set_vert(m, idx, p2, fn, col)
  end subroutine emit_flat_tri

  subroutine build_icosahedron(m, rad)
    type(mesh_soa_t), intent(inout) :: m
    real(c_float), intent(in) :: rad
    real(c_float) :: t, inv_len, v(3, 12), col(3)
    integer :: faces(3, 20), f, idx
    t = (1.0_c_float + sqrt(5.0_c_float)) * 0.5_c_float
    inv_len = rad / sqrt(1.0_c_float + t * t)
    v(:, 1)  = [-1.0_c_float,  t, 0.0_c_float] * inv_len
    v(:, 2)  = [ 1.0_c_float,  t, 0.0_c_float] * inv_len
    v(:, 3)  = [-1.0_c_float, -t, 0.0_c_float] * inv_len
    v(:, 4)  = [ 1.0_c_float, -t, 0.0_c_float] * inv_len
    v(:, 5)  = [ 0.0_c_float,-1.0_c_float,  t] * inv_len
    v(:, 6)  = [ 0.0_c_float, 1.0_c_float,  t] * inv_len
    v(:, 7)  = [ 0.0_c_float,-1.0_c_float, -t] * inv_len
    v(:, 8)  = [ 0.0_c_float, 1.0_c_float, -t] * inv_len
    v(:, 9)  = [  t, 0.0_c_float,-1.0_c_float] * inv_len
    v(:, 10) = [  t, 0.0_c_float, 1.0_c_float] * inv_len
    v(:, 11) = [ -t, 0.0_c_float,-1.0_c_float] * inv_len
    v(:, 12) = [ -t, 0.0_c_float, 1.0_c_float] * inv_len
    faces = reshape([ &
       1,12, 6,   1, 6, 2,   1, 2, 8,   1, 8,11,   1,11,12, &
       2, 6,10,   6,12, 5,  12,11, 3,  11, 8, 7,   8, 2, 9, &
       4,10, 5,   4, 5, 3,   4, 3, 7,   4, 7, 9,   4, 9,10, &
       5,10, 6,   3, 5,12,   7, 3,11,   9, 7, 8,  10, 9, 2  ], [3, 20])
    call alloc_mesh(m, ICO_VERTS)
    idx = 0
    do f = 1, 20
      col = [ 245.0_c_float, 175.0_c_float + 45.0_c_float * sin(real(f, c_float)), &
              55.0_c_float + 55.0_c_float * cos(real(f, c_float)) ]
      call emit_flat_tri(m, idx, v(:, faces(1, f)), v(:, faces(2, f)), v(:, faces(3, f)), col)
    end do
  end subroutine build_icosahedron

  subroutine build_octahedron(m, rad)
    type(mesh_soa_t), intent(inout) :: m
    real(c_float), intent(in) :: rad
    real(c_float) :: v(3, 6), col(3)
    integer :: faces(3, 8), f, idx
    v(:, 1) = [ rad, 0.0_c_float, 0.0_c_float ]
    v(:, 2) = [-rad, 0.0_c_float, 0.0_c_float ]
    v(:, 3) = [ 0.0_c_float, rad * 1.35_c_float, 0.0_c_float ]
    v(:, 4) = [ 0.0_c_float,-rad * 1.35_c_float, 0.0_c_float ]
    v(:, 5) = [ 0.0_c_float, 0.0_c_float, rad ]
    v(:, 6) = [ 0.0_c_float, 0.0_c_float,-rad ]
    faces = reshape([ &
       1,3,5,  5,3,2,  2,3,6,  6,3,1, &
       5,4,1,  2,4,5,  6,4,2,  1,4,6 ], [3, 8])
    call alloc_mesh(m, OCT_VERTS)
    idx = 0
    do f = 1, 8
      col = [ 90.0_c_float + 40.0_c_float * mod(f, 2), 235.0_c_float, 240.0_c_float ]
      call emit_flat_tri(m, idx, v(:, faces(1, f)), v(:, faces(2, f)), v(:, faces(3, f)), col)
    end do
  end subroutine build_octahedron

  subroutine make_perspective(m, fovy_rad, aspect, zn, zf)
    real(c_float), intent(out) :: m(4,4)
    real(c_float), intent(in) :: fovy_rad, aspect, zn, zf
    real(c_float) :: f
    m = 0.0_c_float
    f = 1.0_c_float / tan(fovy_rad * 0.5_c_float)
    m(1,1) = f / aspect; m(2,2) = f
    m(3,3) = (zf + zn) / (zn - zf); m(3,4) = (2.0_c_float * zf * zn) / (zn - zf)
    m(4,3) = -1.0_c_float
  end subroutine make_perspective

  subroutine make_lookat(m, eye, target, up)
    real(c_float), intent(out) :: m(4,4)
    real(c_float), intent(in) :: eye(3), target(3), up(3)
    real(c_float) :: f(3), s(3), u(3)
    f = target - eye; f = f / sqrt(dot_product(f, f))
    s = [f(2)*up(3)-f(3)*up(2), f(3)*up(1)-f(1)*up(3), f(1)*up(2)-f(2)*up(1)]
    s = s / sqrt(dot_product(s, s))
    u = [s(2)*f(3)-s(3)*f(2), s(3)*f(1)-s(1)*f(3), s(1)*f(2)-s(2)*f(1)]
    m = 0.0_c_float
    m(1, 1:3) = s; m(2, 1:3) = u; m(3, 1:3) = -f
    m(1, 4) = -dot_product(s, eye); m(2, 4) = -dot_product(u, eye); m(3, 4) = dot_product(f, eye)
    m(4, 4) = 1.0_c_float
  end subroutine make_lookat

  subroutine make_euler_trs(m, tx, ty, tz, rx, ry, rz, sc)
    real(c_float), intent(out) :: m(4,4)
    real(c_float), intent(in) :: tx, ty, tz, rx, ry, rz, sc
    real(c_float) :: cx, sx, cy, sy, cz, sz
    cx = cos(rx); sx = sin(rx); cy = cos(ry); sy = sin(ry); cz = cos(rz); sz = sin(rz)
    m = 0.0_c_float
    m(1,1) = sc * (cy * cz); m(2,1) = sc * (cy * sz); m(3,1) = sc * (-sy)
    m(1,2) = sc * (sx * sy * cz - cx * sz); m(2,2) = sc * (sx * sy * sz + cx * cz); m(3,2) = sc * (sx * cy)
    m(1,3) = sc * (cx * sy * cz + sx * sz); m(2,3) = sc * (cx * sy * sz - sx * cz); m(3,3) = sc * (cx * cy)
    m(1,4) = tx; m(2,4) = ty; m(3,4) = tz; m(4,4) = 1.0_c_float
  end subroutine make_euler_trs

end program vu_omp_demo_main
