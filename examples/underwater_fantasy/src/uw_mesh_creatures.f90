!! Marine flora & fauna geometry: ribbed hollow-throat barrel sponges,
!! tube sponges, delicate branching sea fans, 6-sided oval fish, closed-foil manta.
module uw_mesh_creatures
  use, intrinsic :: iso_c_binding
  use uw_types
  use uw_mesh_geom
  implicit none
  private

  type(uw_mesh_t), public, save :: g_mesh_corals(MAX_CORAL_MESHES)
  type(uw_mesh_t), public, save :: g_mesh_fish(MAX_FISH_MESHES)
  type(uw_mesh_t), public, save :: g_mesh_manta

  public :: uw_build_creature_meshes

contains

  subroutine build_barrel_sponges_and_corals()
    integer :: j, i, nv, nt, v0, v1, v2, v3, b, base_v
    real(c_float) :: th, y, rad, h, bx, bz, phi, lump
    real(c_float) :: r1(9), h1(9), ao1(9), r2(8), h2(8), ao2(8)

    ! 1: Chubby Ribbed Ochre Barrel Sponge with deep darkened interior cavity (sponge-garden.jpg)
    r1  = [ 0.42_c_float, 0.64_c_float, 0.78_c_float, 0.74_c_float, 0.62_c_float, 0.50_c_float, 0.42_c_float, 0.34_c_float, 0.0_c_float ]
    h1  = [ 0.00_c_float, 0.28_c_float, 0.78_c_float, 1.24_c_float, 1.44_c_float, 1.46_c_float, 1.32_c_float, 0.78_c_float, 0.46_c_float ]
    ao1 = [ 0.60_c_float, 0.85_c_float, 1.00_c_float, 1.00_c_float, 0.92_c_float, 0.82_c_float, 0.40_c_float, 0.14_c_float, 0.05_c_float ]
    call alloc_mesh(g_mesh_corals(1), 9 * 12, 8 * 12 * 2, TEX_CORAL_SPONGE, 0, .false., .false.)
    nv = 0; nt = 0
    do j = 1, 9
      do i = 1, 12
        th = real(i - 1, c_float) * 6.2831853_c_float / 12.0_c_float
        lump = 1.0_c_float + 0.09_c_float * cos(9.0_c_float * th + h1(j) * 1.5_c_float) + &
               0.07_c_float * sin(4.0_c_float * th - h1(j) * 2.2_c_float)
        nv = nv + 1
        g_mesh_corals(1)%vx(nv) = r1(j) * lump * cos(th)
        g_mesh_corals(1)%vy(nv) = h1(j)
        g_mesh_corals(1)%vz(nv) = r1(j) * lump * sin(th)
        g_mesh_corals(1)%u(nv)  = real(i - 1, c_float) / 6.0_c_float
        g_mesh_corals(1)%v(nv)  = real(j - 1, c_float) / 4.0_c_float
      end do
    end do
    do j = 1, 8
      do i = 1, 12
        v0 = (j - 1) * 12 + i; v1 = (j - 1) * 12 + modulo(i, 12) + 1
        v2 = v0 + 12;          v3 = j * 12 + modulo(i, 12) + 1
        nt = nt + 1; g_mesh_corals(1)%tri_i(:, nt) = [v0, v1, v2]
        nt = nt + 1; g_mesh_corals(1)%tri_i(:, nt) = [v1, v3, v2]
      end do
    end do
    call compute_mesh_normals(g_mesh_corals(1), 0.56_c_float, 168, 154, 144)
    do j = 1, 9
      do i = 1, 12
        nv = (j - 1) * 12 + i
        g_mesh_corals(1)%cr(nv) = int(nint(real(g_mesh_corals(1)%cr(nv)) * ao1(j)), c_int16_t)
        g_mesh_corals(1)%cg(nv) = int(nint(real(g_mesh_corals(1)%cg(nv)) * ao1(j)), c_int16_t)
        g_mesh_corals(1)%cb(nv) = int(nint(real(g_mesh_corals(1)%cb(nv)) * ao1(j)), c_int16_t)
      end do
    end do

    ! 2: Tall Velvet-Purple Ribbed Barrel Sponge
    r2  = [ 0.30_c_float, 0.40_c_float, 0.62_c_float, 0.56_c_float, 0.44_c_float, 0.36_c_float, 0.25_c_float, 0.0_c_float ]
    h2  = [ 0.00_c_float, 0.60_c_float, 1.38_c_float, 1.72_c_float, 1.76_c_float, 1.56_c_float, 0.90_c_float, 0.52_c_float ]
    ao2 = [ 0.60_c_float, 0.85_c_float, 1.00_c_float, 0.95_c_float, 0.85_c_float, 0.36_c_float, 0.14_c_float, 0.05_c_float ]
    call alloc_mesh(g_mesh_corals(2), 8 * 12, 7 * 12 * 2, TEX_CORAL_SPONGE, 0, .false., .false.)
    nv = 0; nt = 0
    do j = 1, 8
      do i = 1, 12
        th = real(i - 1, c_float) * 6.2831853_c_float / 12.0_c_float
        lump = 1.0_c_float + 0.10_c_float * sin(8.0_c_float * th + h2(j) * 1.4_c_float)
        nv = nv + 1
        g_mesh_corals(2)%vx(nv) = r2(j) * lump * cos(th)
        g_mesh_corals(2)%vy(nv) = h2(j)
        g_mesh_corals(2)%vz(nv) = r2(j) * lump * sin(th)
        g_mesh_corals(2)%u(nv)  = real(i - 1, c_float) / 6.0_c_float
        g_mesh_corals(2)%v(nv)  = real(j - 1, c_float) / 4.0_c_float
      end do
    end do
    do j = 1, 7
      do i = 1, 12
        v0 = (j - 1) * 12 + i; v1 = (j - 1) * 12 + modulo(i, 12) + 1
        v2 = v0 + 12;          v3 = j * 12 + modulo(i, 12) + 1
        nt = nt + 1; g_mesh_corals(2)%tri_i(:, nt) = [v0, v1, v2]
        nt = nt + 1; g_mesh_corals(2)%tri_i(:, nt) = [v1, v3, v2]
      end do
    end do
    call compute_mesh_normals(g_mesh_corals(2), 0.56_c_float, 174, 166, 186)
    do j = 1, 8
      do i = 1, 12
        nv = (j - 1) * 12 + i
        g_mesh_corals(2)%cr(nv) = int(nint(real(g_mesh_corals(2)%cr(nv)) * ao2(j)), c_int16_t)
        g_mesh_corals(2)%cg(nv) = int(nint(real(g_mesh_corals(2)%cg(nv)) * ao2(j)), c_int16_t)
        g_mesh_corals(2)%cb(nv) = int(nint(real(g_mesh_corals(2)%cb(nv)) * ao2(j)), c_int16_t)
      end do
    end do

    ! 3: Organ-Pipe Tube Sponge Cluster (5 leaning tubes with dark interiors, whale-fluke.jpg foreground)
    call alloc_mesh(g_mesh_corals(3), 5 * 5 * 6, 5 * 4 * 6 * 2, TEX_CORAL_BRAIN, 0, .false., .false.)
    nv = 0; nt = 0
    do b = 1, 5
      phi = real(b - 1, c_float) * 1.2566_c_float + 0.3_c_float
      bx = merge(0.0_c_float, 0.36_c_float * cos(phi), b == 1)
      bz = merge(0.0_c_float, 0.36_c_float * sin(phi), b == 1)
      h  = 0.95_c_float + 0.25_c_float * mod(b, 3)
      base_v = nv
      do j = 1, 5
        select case (j)
          case (1); y = 0.0_c_float;      rad = 0.14_c_float
          case (2); y = h * 0.45_c_float; rad = 0.16_c_float
          case (3); y = h * 0.90_c_float; rad = 0.19_c_float
          case (4); y = h;                rad = 0.17_c_float
          case default; y = h * 0.65_c_float; rad = 0.06_c_float
        end select
        do i = 1, 6
          th = real(i - 1, c_float) * 1.0471975_c_float
          nv = nv + 1
          g_mesh_corals(3)%vx(nv) = bx + cos(phi) * y * 0.20_c_float + rad * cos(th)
          g_mesh_corals(3)%vy(nv) = y
          g_mesh_corals(3)%vz(nv) = bz + sin(phi) * y * 0.20_c_float + rad * sin(th)
          g_mesh_corals(3)%u(nv)  = real(i - 1, c_float) / 3.0_c_float
          g_mesh_corals(3)%v(nv)  = real(j - 1, c_float) / 4.0_c_float
        end do
      end do
      do j = 1, 4
        do i = 1, 6
          v0 = base_v + (j - 1) * 6 + i; v1 = base_v + (j - 1) * 6 + modulo(i, 6) + 1
          v2 = v0 + 6;                   v3 = base_v + j * 6 + modulo(i, 6) + 1
          nt = nt + 1; g_mesh_corals(3)%tri_i(:, nt) = [v0, v1, v2]
          nt = nt + 1; g_mesh_corals(3)%tri_i(:, nt) = [v1, v3, v2]
        end do
      end do
    end do
    call compute_mesh_normals(g_mesh_corals(3), 0.56_c_float, 168, 152, 164)
    do nv = 1, g_mesh_corals(3)%nverts, 5 * 6
      g_mesh_corals(3)%cr(nv+24:nv+29) = 24_c_int16_t
      g_mesh_corals(3)%cg(nv+24:nv+29) = 18_c_int16_t
      g_mesh_corals(3)%cb(nv+24:nv+29) = 26_c_int16_t
    end do

    ! 4: Graceful Curved Gorgonian Sea-Fan (4 undulating curved stems)
    call alloc_mesh(g_mesh_corals(4), 4 * 4 * 4, 4 * 3 * 4 * 2, TEX_CORAL_BRANCH, 0, .false., .false.)
    nv = 0; nt = 0
    do b = 1, 4
      phi = real(b - 1, c_float) * 1.5707963_c_float + 0.35_c_float
      base_v = nv
      do j = 1, 4
        h = real(j - 1, c_float) * (0.60_c_float + 0.14_c_float * mod(b, 2))
        rad = 0.24_c_float * (1.0_c_float - real(j - 1, c_float) * 0.22_c_float)
        bx = cos(phi) * (h * 0.50_c_float + 0.08_c_float * (h * h))
        bz = sin(phi) * (h * 0.50_c_float + 0.08_c_float * (h * h))
        do i = 1, 4
          th = real(i - 1, c_float) * 1.5707963_c_float
          nv = nv + 1
          g_mesh_corals(4)%vx(nv) = bx + rad * cos(th)
          g_mesh_corals(4)%vy(nv) = h
          g_mesh_corals(4)%vz(nv) = bz + rad * sin(th)
          g_mesh_corals(4)%u(nv)  = real(i - 1, c_float) / 4.0_c_float
          g_mesh_corals(4)%v(nv)  = real(j - 1, c_float) / 3.0_c_float
        end do
      end do
      do j = 1, 3
        do i = 1, 4
          v0 = base_v + (j - 1) * 4 + i; v1 = base_v + (j - 1) * 4 + modulo(i, 4) + 1
          v2 = v0 + 4;                   v3 = base_v + j * 4 + modulo(i, 4) + 1
          nt = nt + 1; g_mesh_corals(4)%tri_i(:, nt) = [v0, v1, v2]
          nt = nt + 1; g_mesh_corals(4)%tri_i(:, nt) = [v1, v3, v2]
        end do
      end do
    end do
    call compute_mesh_normals(g_mesh_corals(4), 0.58_c_float, 178, 162, 186)

    ! 5: Animated soft anemone polyp
    call alloc_mesh(g_mesh_corals(5), 6 * 4 * 3, 6 * 3 * 3 * 2, TEX_CORAL_BRANCH, 0, .false., .false.)
    nv = 0; nt = 0
    do b = 1, 6
      phi = real(b - 1, c_float) * 6.2831853_c_float / 6.0_c_float + 0.4_c_float
      base_v = nv
      do j = 1, 4
        h = real(j - 1, c_float) * 0.40_c_float
        rad = 0.20_c_float * (1.0_c_float - real(j - 1, c_float) * 0.18_c_float)
        bx = cos(phi) * (0.24_c_float + 0.30_c_float * sin(h * 1.45_c_float))
        bz = sin(phi) * (0.24_c_float + 0.30_c_float * sin(h * 1.45_c_float))
        do i = 1, 3
          th = real(i - 1, c_float) * 2.0943951_c_float
          nv = nv + 1
          g_mesh_corals(5)%vx(nv) = bx + rad * cos(th)
          g_mesh_corals(5)%vy(nv) = h
          g_mesh_corals(5)%vz(nv) = bz + rad * sin(th)
          g_mesh_corals(5)%u(nv)  = real(i - 1, c_float) / 3.0_c_float
          g_mesh_corals(5)%v(nv)  = real(j - 1, c_float) / 3.0_c_float
          g_mesh_corals(5)%bone(nv) = int(j - 1, c_int16_t)
        end do
      end do
      do j = 1, 3
        do i = 1, 3
          v0 = base_v + (j - 1) * 3 + i; v1 = base_v + (j - 1) * 3 + modulo(i, 3) + 1
          v2 = v0 + 3;                   v3 = base_v + j * 3 + modulo(i, 3) + 1
          nt = nt + 1; g_mesh_corals(5)%tri_i(:, nt) = [v0, v1, v2]
          nt = nt + 1; g_mesh_corals(5)%tri_i(:, nt) = [v1, v3, v2]
        end do
      end do
    end do
    call compute_mesh_normals(g_mesh_corals(5), 0.56_c_float, 198, 194, 224)
  end subroutine build_barrel_sponges_and_corals

  subroutine build_fish_and_manta()
    integer :: sp, j, i, nv, nt, v0, v1, v2, v3, base_v, s
    real(c_float) :: zt, half_h, half_w, xw, chord, y_off, z_st(3), h_st(3), w_st(3), asp, th

    ! 6-sided sleek oval reef fish (25 verts, 36 tris)
    z_st = [ 0.27_c_float, 0.00_c_float, -0.34_c_float ]
    h_st = [ 0.20_c_float, 0.23_c_float,  0.12_c_float ]
    w_st = [ 0.16_c_float, 0.17_c_float,  0.075_c_float ]
    do sp = 1, MAX_FISH_MESHES
      call alloc_mesh(g_mesh_fish(sp), 25, 36, TEX_FISH_SMALL, 0, .false., .false.)
      asp = merge(1.22_c_float, 1.0_c_float, sp == 2)
      nv = 1
      g_mesh_fish(sp)%vx(1) = 0.0_c_float; g_mesh_fish(sp)%vy(1) = 0.0_c_float; g_mesh_fish(sp)%vz(1) = 0.42_c_float
      g_mesh_fish(sp)%u(1)  = 0.96_c_float; g_mesh_fish(sp)%v(1) = 0.50_c_float; g_mesh_fish(sp)%bone(1) = 0_c_int16_t
      do j = 1, 3
        do i = 1, 6
          th = real(i - 1, c_float) * 1.0471975_c_float
          nv = nv + 1
          g_mesh_fish(sp)%vx(nv) = sin(th) * w_st(j) * merge(0.84_c_float, 1.0_c_float, sp == 2)
          g_mesh_fish(sp)%vy(nv) = cos(th) * h_st(j) * asp
          g_mesh_fish(sp)%vz(nv) = z_st(j)
          g_mesh_fish(sp)%u(nv)  = 0.78_c_float - real(j - 1, c_float) * 0.26_c_float
          g_mesh_fish(sp)%v(nv)  = 0.50_c_float - cos(th) * 0.40_c_float
          g_mesh_fish(sp)%bone(nv) = int(j - 1, c_int16_t)
        end do
      end do
      g_mesh_fish(sp)%vx(20:21) = 0.0_c_float
      g_mesh_fish(sp)%vy(20:21) = [ 0.31_c_float * asp, 0.23_c_float * asp ]
      g_mesh_fish(sp)%vz(20:21) = [ 0.02_c_float, -0.24_c_float ]
      g_mesh_fish(sp)%u(20:21)  = [ 0.52_c_float, 0.28_c_float ]
      g_mesh_fish(sp)%v(20:21)  = 0.04_c_float
      g_mesh_fish(sp)%bone(20:21) = [ 1_c_int16_t, 2_c_int16_t ]

      g_mesh_fish(sp)%vx(22:25) = 0.0_c_float
      g_mesh_fish(sp)%vy(22:25) = [ 0.21_c_float * asp, 0.03_c_float, -0.03_c_float, -0.21_c_float * asp ]
      g_mesh_fish(sp)%vz(22:25) = [ -0.58_c_float, -0.45_c_float, -0.45_c_float, -0.58_c_float ]
      g_mesh_fish(sp)%u(22:25)  = [ 0.04_c_float, 0.14_c_float, 0.14_c_float, 0.04_c_float ]
      g_mesh_fish(sp)%v(22:25)  = [ 0.08_c_float, 0.45_c_float, 0.55_c_float, 0.92_c_float ]
      g_mesh_fish(sp)%bone(22:25) = 3_c_int16_t

      nt = 0
      do i = 1, 6
        v0 = 1 + i; v1 = 1 + modulo(i, 6) + 1
        nt = nt + 1; g_mesh_fish(sp)%tri_i(:, nt) = [ 1, v1, v0 ]
      end do
      do j = 1, 2
        base_v = 1 + (j - 1) * 6
        do i = 1, 6
          v0 = base_v + i; v1 = base_v + modulo(i, 6) + 1
          v2 = v0 + 6;     v3 = base_v + 6 + modulo(i, 6) + 1
          nt = nt + 1; g_mesh_fish(sp)%tri_i(:, nt) = [ v0, v1, v2 ]
          nt = nt + 1; g_mesh_fish(sp)%tri_i(:, nt) = [ v1, v3, v2 ]
        end do
      end do
      nt = nt + 1; g_mesh_fish(sp)%tri_i(:, nt) = [ 8, 20, 14 ]
      nt = nt + 1; g_mesh_fish(sp)%tri_i(:, nt) = [ 14, 20, 21 ]
      nt = nt + 1; g_mesh_fish(sp)%tri_i(:, nt) = [ 14, 22, 23 ]
      nt = nt + 1; g_mesh_fish(sp)%tri_i(:, nt) = [ 14, 23, 17 ]
      nt = nt + 1; g_mesh_fish(sp)%tri_i(:, nt) = [ 17, 24, 25 ]
      nt = nt + 1; g_mesh_fish(sp)%tri_i(:, nt) = [ 17, 25, 14 ]
      call compute_mesh_normals(g_mesh_fish(sp), 0.72_c_float, 178, 180, 184)
    end do

    ! Closed volumetric 6-bone diamond Manta Ray mesh (96 verts, 174 tris)
    call alloc_mesh(g_mesh_manta, 13 * 6 + 6 * 3, 12 * 6 * 2 + 5 * 3 * 2, TEX_MANTA, 0, .false., .false.)
    nv = 0; nt = 0
    do i = 1, 13
      xw = -4.2_c_float + real(i - 1, c_float) * 0.70_c_float
      asp = abs(xw) / 4.2_c_float
      chord = 2.70_c_float * (1.0_c_float - 0.76_c_float * (asp ** 1.15_c_float)) + &
              0.74_c_float * exp(-((abs(xw) - 0.58_c_float) / 0.35_c_float)**2)
      half_h = 0.38_c_float * exp(-1.2_c_float * xw * xw) + 0.11_c_float * (1.0_c_float - 0.85_c_float * asp)
      do j = 1, 6
        th = real(j - 1, c_float) * 1.0471975_c_float
        zt = 0.52_c_float * chord * cos(th) - 0.38_c_float * abs(xw)
        y_off = half_h * sin(th) - 0.04_c_float * abs(xw)
        nv = nv + 1
        g_mesh_manta%vx(nv) = xw; g_mesh_manta%vy(nv) = y_off; g_mesh_manta%vz(nv) = zt
        g_mesh_manta%u(nv)  = real(i - 1, c_float) / 12.0_c_float
        g_mesh_manta%v(nv)  = 0.5_c_float - 0.45_c_float * cos(th)
        if (xw < -2.3_c_float) then
          g_mesh_manta%bone(nv) = 2_c_int16_t
        else if (xw < -0.65_c_float) then
          g_mesh_manta%bone(nv) = 1_c_int16_t
        else if (xw > 2.3_c_float) then
          g_mesh_manta%bone(nv) = 4_c_int16_t
        else if (xw > 0.65_c_float) then
          g_mesh_manta%bone(nv) = 3_c_int16_t
        else
          g_mesh_manta%bone(nv) = 0_c_int16_t
        end if
      end do
    end do
    do i = 1, 12
      do j = 1, 6
        v0 = (i - 1) * 6 + j; v1 = (i - 1) * 6 + modulo(j, 6) + 1
        v2 = v0 + 6;          v3 = i * 6 + modulo(j, 6) + 1
        nt = nt + 1; g_mesh_manta%tri_i(:, nt) = [v0, v1, v2]
        nt = nt + 1; g_mesh_manta%tri_i(:, nt) = [v1, v3, v2]
      end do
    end do

    base_v = nv
    do j = 1, 6
      zt = -1.05_c_float - real(j - 1, c_float) * 0.34_c_float
      half_w = 0.11_c_float * (1.0_c_float - real(j - 1, c_float) * 0.15_c_float)
      do s = 1, 3
        nv = nv + 1
        g_mesh_manta%vx(nv) = merge(0.0_c_float, merge(-half_w, half_w, s == 2), s == 1) + &
                              0.08_c_float * sin(real(j - 1, c_float) * 0.65_c_float)
        g_mesh_manta%vy(nv) = merge(half_w * 0.65_c_float, -half_w * 0.35_c_float, s == 1) - real(j - 1, c_float) * 0.025_c_float
        g_mesh_manta%vz(nv) = zt
        g_mesh_manta%u(nv)  = 0.32_c_float; g_mesh_manta%v(nv) = real(j - 1, c_float) / 5.0_c_float
        g_mesh_manta%bone(nv) = 5_c_int16_t
      end do
    end do
    do j = 1, 5
      do s = 1, 3
        v0 = base_v + (j - 1) * 3 + s; v1 = base_v + (j - 1) * 3 + modulo(s, 3) + 1
        v2 = v0 + 3;                   v3 = base_v + j * 3 + modulo(s, 3) + 1
        nt = nt + 1; g_mesh_manta%tri_i(:, nt) = [v0, v1, v2]
        nt = nt + 1; g_mesh_manta%tri_i(:, nt) = [v1, v3, v2]
      end do
    end do
    g_mesh_manta%nverts = nv; g_mesh_manta%ntris = nt
    call compute_mesh_normals(g_mesh_manta, 0.72_c_float, 134, 144, 156)
    do j = base_v + 1, nv
      g_mesh_manta%cr(j) = max(105_c_int16_t, g_mesh_manta%cr(j))
      g_mesh_manta%cg(j) = max(130_c_int16_t, g_mesh_manta%cg(j))
      g_mesh_manta%cb(j) = max(152_c_int16_t, g_mesh_manta%cb(j))
    end do
  end subroutine build_fish_and_manta

  subroutine uw_build_creature_meshes()
    call build_barrel_sponges_and_corals()
    call build_fish_and_manta()
  end subroutine uw_build_creature_meshes

end module uw_mesh_creatures
