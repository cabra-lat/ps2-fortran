!! Hero landmarks matching Abyssal Garden: oblique plunging marble Whale Tail
!! Sculpture with smooth rounded humpback flukes, and breached skeletal Shipwreck.
module uw_mesh_landmarks
  use, intrinsic :: iso_c_binding
  use uw_types
  use uw_mesh_geom
  implicit none
  private

  type(uw_mesh_t), public, save :: g_mesh_whale_stone
  type(uw_mesh_t), public, save :: g_mesh_ship_hull
  type(uw_mesh_t), public, save :: g_mesh_debris

  public :: uw_build_landmark_meshes

contains

  subroutine build_whale_fluke_sculpture()
    ! Sculpted plunging curved humpback Whale Tail emerging obliquely from seafloor (whale-fluke.jpg)
    integer, parameter :: P_RINGS = 12, P_RAD = 14, F_U = 14, F_V = 8
    integer :: i, j, s, nv, nt, base_v, v0, v1, v2, v3
    real(c_float) :: t, th, y, z_off, rx, rz, span_x, chord, thick, side

    nv = P_RINGS * P_RAD + 2 * F_U * F_V
    nt = (P_RINGS - 1) * P_RAD * 2 + 2 * (F_U - 1) * (F_V - 1) * 2
    call alloc_mesh(g_mesh_whale_stone, nv, nt, TEX_WHALE_STONE, 0, .false., .true.)
    nv = 0; nt = 0

    ! 1) Curved tapering oblique peduncle sweeping up from seafloor (y=-4.8, z=+4.6) to saddle (y=5.6, z=0)
    base_v = 0
    do j = 1, P_RINGS
      t = real(j - 1, c_float) / real(P_RINGS - 1, c_float)
      y = -4.8_c_float + t * 10.4_c_float + 0.65_c_float * sin(t * 3.14159265_c_float)
      z_off = 4.6_c_float * ((1.0_c_float - t) ** 1.25_c_float)
      rx = 1.65_c_float * (1.0_c_float - 0.56_c_float * t) + 0.45_c_float * max(0.0_c_float, (t - 0.80_c_float) / 0.20_c_float)**1.4_c_float
      rz = 1.30_c_float * (1.0_c_float - 0.50_c_float * t) + 0.35_c_float * max(0.0_c_float, (t - 0.80_c_float) / 0.20_c_float)
      do i = 1, P_RAD
        th = real(i - 1, c_float) * 6.2831853_c_float / real(P_RAD, c_float)
        nv = nv + 1
        g_mesh_whale_stone%vx(nv) = rx * cos(th)
        g_mesh_whale_stone%vy(nv) = y
        g_mesh_whale_stone%vz(nv) = z_off + rz * sin(th)
        g_mesh_whale_stone%u(nv)  = real(i - 1, c_float) / 3.5_c_float
        g_mesh_whale_stone%v(nv)  = t * 2.5_c_float
      end do
    end do
    do j = 1, P_RINGS - 1
      do i = 1, P_RAD
        v0 = base_v + (j - 1) * P_RAD + i; v1 = base_v + (j - 1) * P_RAD + modulo(i, P_RAD) + 1
        v2 = v0 + P_RAD;                     v3 = base_v + j * P_RAD + modulo(i, P_RAD) + 1
        nt = nt + 1; g_mesh_whale_stone%tri_i(:, nt) = [v0, v1, v2]
        nt = nt + 1; g_mesh_whale_stone%tri_i(:, nt) = [v1, v3, v2]
      end do
    end do

    ! 2) Sweeping broad rounded humpback flukes with soft trailing wing curves & zero center miter kink
    do s = -1, 1, 2
      side = real(s, c_float)
      base_v = nv
      do i = 1, F_U
        t = real(i - 1, c_float) / real(F_U - 1, c_float)
        span_x = side * (t * 6.8_c_float)
        y = 5.4_c_float + 4.2_c_float * (t ** 1.45_c_float) + 0.28_c_float * cos(t * 3.14159265_c_float)
        chord = 2.05_c_float * (0.45_c_float + 0.65_c_float * sin(t * 2.45_c_float + 0.35_c_float)) * (1.0_c_float - 0.62_c_float * (t ** 3.0_c_float))
        thick = 0.56_c_float * (1.0_c_float - 0.85_c_float * (t ** 1.2_c_float)) + 0.16_c_float * exp(-14.0_c_float * t * t)
        do j = 1, F_V
          th = real(j - 1, c_float) / real(F_V - 1, c_float) * 6.2831853_c_float
          nv = nv + 1
          g_mesh_whale_stone%vx(nv) = span_x
          g_mesh_whale_stone%vy(nv) = y + thick * sin(th)
          g_mesh_whale_stone%vz(nv) = -0.35_c_float * sin(t * 2.2_c_float) + chord * cos(th)
          g_mesh_whale_stone%u(nv)  = (1.0_c_float + side * t) * 1.6_c_float
          g_mesh_whale_stone%v(nv)  = real(j - 1, c_float) / real(F_V - 1, c_float)
        end do
      end do
      do i = 1, F_U - 1
        do j = 1, F_V - 1
          v0 = base_v + (i - 1) * F_V + j; v1 = v0 + 1
          v2 = v0 + F_V;                   v3 = v2 + 1
          if (s > 0) then
            nt = nt + 1; g_mesh_whale_stone%tri_i(:, nt) = [v0, v2, v1]
            nt = nt + 1; g_mesh_whale_stone%tri_i(:, nt) = [v1, v2, v3]
          else
            nt = nt + 1; g_mesh_whale_stone%tri_i(:, nt) = [v0, v1, v2]
            nt = nt + 1; g_mesh_whale_stone%tri_i(:, nt) = [v1, v3, v2]
          end if
        end do
      end do
    end do
    call compute_mesh_normals(g_mesh_whale_stone, 0.72_c_float, 186, 208, 214)
  end subroutine build_whale_fluke_sculpture

  pure logical function is_hull_breach(t, u_ring) result(breached)
    real(c_float), intent(in) :: t, u_ring
    real(c_float) :: d1, d2
    d1 = ((t - 0.42_c_float) / 0.16_c_float)**2 + ((u_ring - 0.48_c_float) / 0.34_c_float)**2
    d2 = ((t - 0.68_c_float) / 0.13_c_float)**2 + ((u_ring + 0.52_c_float) / 0.30_c_float)**2
    breached = (d1 < 1.0_c_float .or. d2 < 1.0_c_float)
  end function is_hull_breach

  subroutine build_sunken_ship()
    ! Breached galleon wreck (shipwreck.jpg): skeletal keel, exposed curved ribs shining light
    ! through missing hull plank breaches, raised transom castle, crossed masts & bowsprit
    integer, parameter :: STATIONS = 18, RIBS = 10
    integer :: s, r, nv, nt, v0, v1, v2, v3, base_v
    real(c_float) :: t, t_mid, u_mid, z, beam, depth, u_ring, y_keel, x, y, mast_y, th

    call alloc_mesh(g_mesh_ship_hull, 640, 820, TEX_SHIP_WOOD, 0, .false., .true.)
    nv = 0; nt = 0

    ! 1) Outer planking skin skipping open hull breaches
    do s = 1, STATIONS
      t = real(s - 1, c_float) / real(STATIONS - 1, c_float)
      z = -11.0_c_float + t * 22.0_c_float
      beam = 4.45_c_float * sin(clamp01(t * 0.90_c_float + 0.05_c_float) * 3.14159265_c_float)**0.66_c_float + 0.22_c_float
      depth = 3.8_c_float * (0.76_c_float + 0.26_c_float * abs(t - 0.5_c_float))
      y_keel = -2.2_c_float + 1.4_c_float * (t - 0.5_c_float)**2
      do r = 1, RIBS
        u_ring = real(r - 1, c_float) / real(RIBS - 1, c_float) * 2.0_c_float - 1.0_c_float
        x = beam * sin(u_ring * 1.5707963_c_float)
        y = y_keel + depth * (1.0_c_float - cos(u_ring * 1.5707963_c_float))
        nv = nv + 1
        g_mesh_ship_hull%vx(nv) = x
        g_mesh_ship_hull%vy(nv) = y
        g_mesh_ship_hull%vz(nv) = z
        g_mesh_ship_hull%u(nv)  = t * 3.2_c_float
        g_mesh_ship_hull%v(nv)  = (u_ring + 1.0_c_float) * 1.5_c_float
      end do
    end do
    do s = 1, STATIONS - 1
      t_mid = (real(s, c_float) - 0.5_c_float) / real(STATIONS - 1, c_float)
      do r = 1, RIBS - 1
        u_mid = (real(r, c_float) - 0.5_c_float) / real(RIBS - 1, c_float) * 2.0_c_float - 1.0_c_float
        if (is_hull_breach(t_mid, u_mid)) cycle
        v0 = (s - 1) * RIBS + r; v1 = v0 + 1; v2 = v0 + RIBS; v3 = v2 + 1
        nt = nt + 1; g_mesh_ship_hull%tri_i(:, nt) = [v0, v2, v1]
        nt = nt + 1; g_mesh_ship_hull%tri_i(:, nt) = [v1, v2, v3]
      end do
    end do

    ! 2) Exposed curved skeletal hull ribs spanning the hull & breaches cleanly
    do s = 2, STATIONS - 1, 2
      t = real(s - 1, c_float) / real(STATIONS - 1, c_float)
      z = -11.0_c_float + t * 22.0_c_float
      beam = 4.30_c_float * sin(clamp01(t * 0.90_c_float + 0.05_c_float) * 3.14159265_c_float)**0.66_c_float + 0.18_c_float
      depth = 3.7_c_float * (0.76_c_float + 0.26_c_float * abs(t - 0.5_c_float))
      y_keel = -2.1_c_float + 1.4_c_float * (t - 0.5_c_float)**2
      base_v = nv
      do r = 1, 7
        u_ring = real(r - 1, c_float) / 6.0_c_float * 2.0_c_float - 1.0_c_float
        x = beam * sin(u_ring * 1.5707963_c_float)
        y = y_keel + depth * (1.0_c_float - cos(u_ring * 1.5707963_c_float))
        nv = nv + 1; g_mesh_ship_hull%vx(nv) = x; g_mesh_ship_hull%vy(nv) = y; g_mesh_ship_hull%vz(nv) = z - 0.14_c_float
        g_mesh_ship_hull%u(nv) = t * 3.0_c_float; g_mesh_ship_hull%v(nv) = 0.2_c_float
        nv = nv + 1; g_mesh_ship_hull%vx(nv) = x; g_mesh_ship_hull%vy(nv) = y; g_mesh_ship_hull%vz(nv) = z + 0.14_c_float
        g_mesh_ship_hull%u(nv) = t * 3.0_c_float; g_mesh_ship_hull%v(nv) = 0.8_c_float
      end do
      do r = 1, 6
        v0 = base_v + (r - 1) * 2 + 1; v1 = v0 + 1; v2 = v0 + 2; v3 = v2 + 1
        nt = nt + 1; g_mesh_ship_hull%tri_i(:, nt) = [v0, v2, v1]
        nt = nt + 1; g_mesh_ship_hull%tri_i(:, nt) = [v1, v2, v3]
      end do
    end do

    ! 3) Partial weathered plank deck with open central hatchways letting sky light pass through
    base_v = nv
    do s = 1, 10
      t = 0.02_c_float + real(s - 1, c_float) / 9.0_c_float * 0.96_c_float
      z = -11.0_c_float + t * 22.0_c_float
      beam = 4.25_c_float * sin(clamp01(t * 0.90_c_float + 0.05_c_float) * 3.14159265_c_float)**0.66_c_float + 0.14_c_float
      y_keel = -2.2_c_float + 1.4_c_float * (t - 0.5_c_float)**2 + 2.65_c_float + &
               0.65_c_float * clamp01((0.26_c_float - t) / 0.16_c_float) + &
               0.55_c_float * clamp01((t - 0.78_c_float) / 0.20_c_float)
      do r = 1, 5
        u_ring = real(r - 1, c_float) / 4.0_c_float * 2.0_c_float - 1.0_c_float
        nv = nv + 1
        g_mesh_ship_hull%vx(nv) = beam * u_ring
        g_mesh_ship_hull%vy(nv) = y_keel
        g_mesh_ship_hull%vz(nv) = z
        g_mesh_ship_hull%u(nv)  = u_ring * 1.5_c_float
        g_mesh_ship_hull%v(nv)  = t * 4.0_c_float
      end do
    end do
    do s = 1, 9
      do r = 1, 4
        if ((s == 4 .or. s == 5) .and. (r == 2 .or. r == 3)) cycle ! open hatchway
        v0 = base_v + (s - 1) * 5 + r; v1 = v0 + 1; v2 = v0 + 5; v3 = v2 + 1
        nt = nt + 1; g_mesh_ship_hull%tri_i(:, nt) = [v0, v2, v1]
        nt = nt + 1; g_mesh_ship_hull%tri_i(:, nt) = [v1, v2, v3]
      end do
    end do

    ! 4) Tall foremast with double yardarms + broken jagged stern mast + bowsprit silhouetted cleanly
    base_v = nv
    do s = 1, 7
      t = real(s - 1, c_float) / 6.0_c_float
      mast_y = -0.4_c_float + t * 12.2_c_float
      beam = 0.44_c_float * (1.0_c_float - 0.48_c_float * t)
      do r = 1, 6
        th = real(r - 1, c_float) * 6.2831853_c_float / 6.0_c_float
        nv = nv + 1
        g_mesh_ship_hull%vx(nv) = beam * cos(th)
        g_mesh_ship_hull%vy(nv) = mast_y
        g_mesh_ship_hull%vz(nv) = 3.5_c_float + beam * sin(th) - 0.35_c_float * t
        g_mesh_ship_hull%u(nv)  = t * 2.5_c_float; g_mesh_ship_hull%v(nv) = real(r - 1, c_float) / 6.0_c_float
      end do
    end do
    do s = 1, 6
      do r = 1, 6
        v0 = base_v + (s - 1) * 6 + r; v1 = base_v + (s - 1) * 6 + modulo(r, 6) + 1
        v2 = v0 + 6;                   v3 = base_v + s * 6 + modulo(r, 6) + 1
        nt = nt + 1; g_mesh_ship_hull%tri_i(:, nt) = [v0, v1, v2]
        nt = nt + 1; g_mesh_ship_hull%tri_i(:, nt) = [v1, v3, v2]
      end do
    end do

    ! Lower & upper horizontal cross-yardarms on foremast + snapped mainmast + long diagonal bowsprit
    do v0 = 1, 2
      y = merge(7.6_c_float, 10.2_c_float, v0 == 1)
      beam = merge(4.6_c_float, 3.1_c_float, v0 == 1)
      base_v = nv
      do s = 1, 4
        x = -beam + real(s - 1, c_float) * (2.0_c_float * beam / 3.0_c_float)
        do r = 1, 4
          th = real(r - 1, c_float) * 1.5707963_c_float
          nv = nv + 1
          g_mesh_ship_hull%vx(nv) = x; g_mesh_ship_hull%vy(nv) = y + 0.16_c_float * cos(th) + x * 0.08_c_float
          g_mesh_ship_hull%vz(nv) = 3.3_c_float + 0.16_c_float * sin(th)
          g_mesh_ship_hull%u(nv) = real(s - 1, c_float) * 0.5_c_float; g_mesh_ship_hull%v(nv) = real(r - 1, c_float) * 0.25_c_float
        end do
      end do
      do s = 1, 3
        do r = 1, 4
          v1 = base_v + (s - 1) * 4 + r; v2 = base_v + (s - 1) * 4 + modulo(r, 4) + 1
          v3 = v1 + 4; r_loop: block; integer :: v4; v4 = base_v + s * 4 + modulo(r, 4) + 1
          nt = nt + 1; g_mesh_ship_hull%tri_i(:, nt) = [v1, v2, v3]
          nt = nt + 1; g_mesh_ship_hull%tri_i(:, nt) = [v2, v4, v3]
          end block r_loop
        end do
      end do
    end do

    ! Diagonal forward bowsprit jutting out of bow
    base_v = nv
    do s = 1, 5
      t = real(s - 1, c_float) / 4.0_c_float
      beam = 0.28_c_float * (1.0_c_float - 0.56_c_float * t)
      do r = 1, 4
        th = real(r - 1, c_float) * 1.5707963_c_float
        nv = nv + 1
        g_mesh_ship_hull%vx(nv) = beam * cos(th)
        g_mesh_ship_hull%vy(nv) = 1.6_c_float + t * 3.1_c_float + beam * sin(th)
        g_mesh_ship_hull%vz(nv) = 8.4_c_float + t * 7.2_c_float
        g_mesh_ship_hull%u(nv) = t * 2.0_c_float; g_mesh_ship_hull%v(nv) = real(r - 1, c_float) * 0.25_c_float
      end do
    end do
    do s = 1, 4
      do r = 1, 4
        v0 = base_v + (s - 1) * 4 + r; v1 = base_v + (s - 1) * 4 + modulo(r, 4) + 1
        v2 = v0 + 4;                   v3 = base_v + s * 4 + modulo(r, 4) + 1
        nt = nt + 1; g_mesh_ship_hull%tri_i(:, nt) = [v0, v1, v2]
        nt = nt + 1; g_mesh_ship_hull%tri_i(:, nt) = [v1, v3, v2]
      end do
    end do

    g_mesh_ship_hull%nverts = nv
    g_mesh_ship_hull%ntris  = nt
    call compute_mesh_normals(g_mesh_ship_hull, 0.30_c_float, 152, 138, 128)
  end subroutine build_sunken_ship

  subroutine build_shipwreck_timbers()
    integer :: c, i, j, nv, nt, base_v, v0, v1, v2, v3
    real(c_float) :: bx, bz, sx, sz, y, th

    call alloc_mesh(g_mesh_debris, 24, 36, TEX_SHIP_WOOD, 0, .false., .false.)
    nv = 0; nt = 0
    do c = 1, 3
      if (c == 1) then
        bx = 0.0_c_float; bz = 0.0_c_float; sx = 2.4_c_float; sz = 0.24_c_float; y = 0.52_c_float
      else if (c == 2) then
        bx = 1.6_c_float; bz = 0.8_c_float; sx = 0.22_c_float; sz = 1.9_c_float; y = 0.78_c_float
      else
        bx = -1.5_c_float; bz = 0.6_c_float; sx = 1.35_c_float; sz = 0.32_c_float; y = 0.64_c_float
      end if
      base_v = nv
      do j = 0, 1
        do i = 1, 4
          th = real(i - 1, c_float) * 1.5707963_c_float + 0.7854_c_float
          nv = nv + 1
          g_mesh_debris%vx(nv) = bx + sx * cos(th) + real(j, c_float) * 0.22_c_float * merge(-1.0_c_float, 1.0_c_float, c == 2)
          g_mesh_debris%vy(nv) = -0.35_c_float + real(j, c_float) * y
          g_mesh_debris%vz(nv) = bz + sz * sin(th)
          g_mesh_debris%u(nv)  = real(j, c_float) * 1.5_c_float
          g_mesh_debris%v(nv)  = real(i - 1, c_float) * 0.5_c_float
        end do
      end do
      do i = 1, 4
        v0 = base_v + i; v1 = base_v + modulo(i, 4) + 1; v2 = v0 + 4; v3 = base_v + 4 + modulo(i, 4) + 1
        nt = nt + 1; g_mesh_debris%tri_i(:, nt) = [v0, v1, v2]
        nt = nt + 1; g_mesh_debris%tri_i(:, nt) = [v1, v3, v2]
      end do
      nt = nt + 1; g_mesh_debris%tri_i(:, nt) = [base_v + 5, base_v + 6, base_v + 7]
      nt = nt + 1; g_mesh_debris%tri_i(:, nt) = [base_v + 5, base_v + 7, base_v + 8]
    end do
    g_mesh_debris%nverts = nv
    g_mesh_debris%ntris  = nt
    call compute_mesh_normals(g_mesh_debris, 0.50_c_float, 152, 138, 128)
  end subroutine build_shipwreck_timbers

  subroutine uw_build_landmark_meshes()
    call build_whale_fluke_sculpture()
    call build_sunken_ship()
    call build_shipwreck_timbers()
  end subroutine uw_build_landmark_meshes

end module uw_mesh_landmarks
