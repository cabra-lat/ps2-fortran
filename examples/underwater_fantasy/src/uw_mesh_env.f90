!! Environmental terrain meshes: undulating abyssal seabed, terraced canyon
!! crag buttresses, Grotto stone arch, basalt boulders, magenta turf, and water dome.
module uw_mesh_env
  use, intrinsic :: iso_c_binding
  use uw_types
  use uw_mesh_geom
  implicit none
  private

  type(uw_mesh_t), public, save :: g_mesh_seabed
  type(uw_mesh_t), public, save :: g_mesh_crag
  type(uw_mesh_t), public, save :: g_mesh_arch
  type(uw_mesh_t), public, save :: g_mesh_boulder
  type(uw_mesh_t), public, save :: g_mesh_turf
  type(uw_mesh_t), public, save :: g_mesh_waterbox

  public :: uw_build_environment_meshes

contains

  subroutine build_seabed()
    integer, parameter :: NX = 18, NZ = 18
    integer :: ix, iz, iv, it, v00, v10, v01, v11
    real(c_float) :: x, z

    call alloc_mesh(g_mesh_seabed, NX * NZ, (NX - 1) * (NZ - 1) * 2, TEX_SEABED, 0, .true., .true.)
    iv = 0
    do iz = 1, NZ
      z = -84.0_c_float + real(iz - 1, c_float) * (176.0_c_float / real(NZ - 1, c_float))
      do ix = 1, NX
        x = -88.0_c_float + real(ix - 1, c_float) * (176.0_c_float / real(NX - 1, c_float))
        iv = iv + 1
        g_mesh_seabed%vx(iv) = x
        g_mesh_seabed%vy(iv) = seabed_height(x, z)
        g_mesh_seabed%vz(iv) = z
        g_mesh_seabed%u(iv)  = x * 0.09_c_float
        g_mesh_seabed%v(iv)  = z * 0.09_c_float
      end do
    end do
    it = 0
    do iz = 1, NZ - 1
      do ix = 1, NX - 1
        v00 = (iz - 1) * NX + ix; v10 = v00 + 1; v01 = v00 + NX; v11 = v01 + 1
        it = it + 1; g_mesh_seabed%tri_i(:, it) = [v00, v01, v10]
        it = it + 1; g_mesh_seabed%tri_i(:, it) = [v10, v01, v11]
      end do
    end do
    call compute_mesh_normals(g_mesh_seabed, 0.54_c_float, 146, 174, 188)
  end subroutine build_seabed

  subroutine build_crag_and_arch()
    ! 1) Craggy terraced rocky cliff spire (slimmed radius 4.2m so canyon vistas stay open!)
    integer, parameter :: CR = 12, CH = 7
    integer :: i, j, nv, nt, v0, v1, v2, v3, base_v
    real(c_float) :: th, t, rad, y, ang

    call alloc_mesh(g_mesh_crag, CR * CH + 1, CR * (CH - 1) * 2 + CR, TEX_ROCK_STRATA, 0, .true., .true.)
    nv = 0; nt = 0
    do j = 1, CH
      t = real(j - 1, c_float) / real(CH - 1, c_float)
      y = -1.5_c_float + t * 15.0_c_float
      rad = 1.0_c_float - 0.62_c_float * (t ** 1.15_c_float) + 0.12_c_float * sin(t * 10.5_c_float)
      do i = 1, CR
        th = real(i - 1, c_float) * 6.2831853_c_float / real(CR, c_float)
        ang = rad * (1.0_c_float + 0.28_c_float * sin(th * 4.0_c_float + t * 3.5_c_float) + &
                     0.16_c_float * cos(th * 6.0_c_float - t * 2.5_c_float))
        nv = nv + 1
        g_mesh_crag%vx(nv) = 4.2_c_float * ang * cos(th)
        g_mesh_crag%vy(nv) = y
        g_mesh_crag%vz(nv) = 4.2_c_float * ang * sin(th)
        g_mesh_crag%u(nv)  = real(i - 1, c_float) * 0.45_c_float
        g_mesh_crag%v(nv)  = t * 2.4_c_float
      end do
    end do
    do j = 1, CH - 1
      do i = 1, CR
        v0 = (j - 1) * CR + i; v1 = (j - 1) * CR + modulo(i, CR) + 1
        v2 = v0 + CR;          v3 = j * CR + modulo(i, CR) + 1
        nt = nt + 1; g_mesh_crag%tri_i(:, nt) = [v0, v2, v1]
        nt = nt + 1; g_mesh_crag%tri_i(:, nt) = [v1, v2, v3]
      end do
    end do
    nv = nv + 1
    g_mesh_crag%vx(nv) = 0.0_c_float; g_mesh_crag%vy(nv) = 14.2_c_float; g_mesh_crag%vz(nv) = 0.0_c_float
    g_mesh_crag%u(nv)  = 0.5_c_float; g_mesh_crag%v(nv)  = 2.6_c_float
    base_v = (CH - 1) * CR
    do i = 1, CR
      v0 = base_v + i; v1 = base_v + modulo(i, CR) + 1
      nt = nt + 1; g_mesh_crag%tri_i(:, nt) = [v0, nv, v1]
    end do
    call compute_mesh_normals(g_mesh_crag, 0.42_c_float, 130, 166, 198)

    ! 2) Natural sculpted Stone Rock Arch bridging the Purple Grotto cavern
    call alloc_mesh(g_mesh_arch, 12 * 6, 11 * 6 * 2, TEX_ROCK_STRATA, 0, .false., .true.)
    nv = 0; nt = 0
    do i = 1, 12
      t = real(i - 1, c_float) / 11.0_c_float
      ang = -0.18_c_float + t * 3.50_c_float ! sweeps ground -> zenith -> ground
      rad = 2.6_c_float * (1.0_c_float - 0.30_c_float * sin(t * 3.14159265_c_float))
      do j = 1, 6
        th = real(j - 1, c_float) * 6.2831853_c_float / 6.0_c_float
        nv = nv + 1
        g_mesh_arch%vx(nv) = (13.0_c_float + rad * cos(th) * (1.0_c_float + 0.18_c_float * sin(th * 3.0_c_float))) * cos(ang)
        g_mesh_arch%vy(nv) = (11.5_c_float + rad * cos(th)) * sin(ang)
        g_mesh_arch%vz(nv) = rad * 1.45_c_float * sin(th)
        g_mesh_arch%u(nv)  = real(j - 1, c_float) / 3.0_c_float
        g_mesh_arch%v(nv)  = t * 3.0_c_float
      end do
    end do
    do i = 1, 11
      do j = 1, 6
        v0 = (i - 1) * 6 + j; v1 = (i - 1) * 6 + modulo(j, 6) + 1
        v2 = v0 + 6;          v3 = i * 6 + modulo(j, 6) + 1
        nt = nt + 1; g_mesh_arch%tri_i(:, nt) = [v0, v1, v2]
        nt = nt + 1; g_mesh_arch%tri_i(:, nt) = [v1, v3, v2]
      end do
    end do
    call compute_mesh_normals(g_mesh_arch, 0.48_c_float, 148, 166, 198)
  end subroutine build_crag_and_arch

  subroutine build_boulder_and_turf()
    integer, parameter :: NR = 8, NH = 6
    integer :: i, j, nv, nt, v0, v1, v2, v3, b
    real(c_float) :: phi, th, rad, ang

    ! 1) Craggy basalt boulder (~80 tris)
    call alloc_mesh(g_mesh_boulder, NR * NH, NR * (NH - 1) * 2, TEX_ROCK_CRACKS, 0, .true., .true.)
    nv = 0
    do j = 1, NH
      phi = -1.45_c_float + real(j - 1, c_float) * (2.90_c_float / real(NH - 1, c_float))
      do i = 1, NR
        th = real(i - 1, c_float) * 6.2831853_c_float / real(NR, c_float)
        rad = 1.0_c_float + 0.24_c_float * sin(th * 3.0_c_float + phi * 2.0_c_float)
        nv = nv + 1
        g_mesh_boulder%vx(nv) = rad * cos(phi) * cos(th)
        g_mesh_boulder%vy(nv) = rad * sin(phi) * 0.80_c_float
        g_mesh_boulder%vz(nv) = rad * cos(phi) * sin(th)
        g_mesh_boulder%u(nv)  = real(i - 1, c_float) / real(NR, c_float)
        g_mesh_boulder%v(nv)  = real(j - 1, c_float) / real(NH - 1, c_float)
      end do
    end do
    nt = 0
    do j = 1, NH - 1
      do i = 1, NR
        v0 = (j - 1) * NR + i; v1 = (j - 1) * NR + modulo(i, NR) + 1
        v2 = v0 + NR;          v3 = j * NR + modulo(i, NR) + 1
        nt = nt + 1; g_mesh_boulder%tri_i(:, nt) = [v0, v2, v1]
        nt = nt + 1; g_mesh_boulder%tri_i(:, nt) = [v1, v2, v3]
      end do
    end do
    call compute_mesh_normals(g_mesh_boulder, 0.52_c_float, 146, 174, 198)

    ! 2) Crossed 3-card Vibrant Magenta Seafloor Turf Clump (12 verts, 6 tris, TEX_MAG_TURF)
    call alloc_mesh(g_mesh_turf, 12, 6, TEX_MAG_TURF, 0, .false., .false.)
    nv = 0; nt = 0
    do b = 1, 3
      ang = real(b - 1, c_float) * 1.0471975_c_float
      phi = cos(ang) * 1.15_c_float; th = sin(ang) * 1.15_c_float
      g_mesh_turf%vx(nv+1:nv+4) = [ -phi, phi, -phi, phi ]
      g_mesh_turf%vz(nv+1:nv+4) = [ -th,  th,  -th,  th  ]
      g_mesh_turf%vy(nv+1:nv+4) = [  1.22_c_float, 1.22_c_float, 0.0_c_float, 0.0_c_float ]
      g_mesh_turf%u(nv+1:nv+4)  = [  0.04_c_float, 0.96_c_float, 0.04_c_float, 0.96_c_float ]
      g_mesh_turf%v(nv+1:nv+4)  = [  0.08_c_float, 0.08_c_float, 0.94_c_float, 0.94_c_float ]
      g_mesh_turf%cr(nv+1:nv+4) = 236_c_int16_t
      g_mesh_turf%cg(nv+1:nv+4) = 190_c_int16_t
      g_mesh_turf%cb(nv+1:nv+4) = 238_c_int16_t
      nt = nt + 1; g_mesh_turf%tri_i(:, nt) = [nv + 1, nv + 2, nv + 3]
      nt = nt + 1; g_mesh_turf%tri_i(:, nt) = [nv + 2, nv + 4, nv + 3]
      nv = nv + 4
    end do
  end subroutine build_boulder_and_turf

  subroutine build_waterbox()
    ! Borderless sunlit overhead water dome fading smoothly RGB+Alpha to 0 by r=42m
    integer, parameter :: G = 14
    integer :: ix, iz, iv, it, v00, v10, v01, v11
    real(c_float) :: x, z, r, fade

    call alloc_mesh(g_mesh_waterbox, G * G, (G - 1) * (G - 1) * 2, TEX_WATERBOX, 0, .false., .false.)
    iv = 0
    do iz = 1, G
      z = -46.0_c_float + real(iz - 1, c_float) * (92.0_c_float / real(G - 1, c_float))
      do ix = 1, G
        x = -46.0_c_float + real(ix - 1, c_float) * (92.0_c_float / real(G - 1, c_float))
        iv = iv + 1
        r = sqrt(x * x + z * z)
        fade = clamp01(1.0_c_float - max(0.0_c_float, (r - 16.0_c_float) / 28.0_c_float))
        fade = fade * fade * (3.0_c_float - 2.0_c_float * fade)
        fade = fade * fade
        g_mesh_waterbox%vx(iv) = x
        g_mesh_waterbox%vy(iv) = 23.5_c_float + 0.5_c_float * sin(x * 0.1_c_float) * cos(z * 0.1_c_float)
        g_mesh_waterbox%vz(iv) = z
        g_mesh_waterbox%u(iv)  = x * 0.045_c_float
        g_mesh_waterbox%v(iv)  = z * 0.045_c_float
        g_mesh_waterbox%cr(iv) = int(nint(real(COL_SHALLOW_CYAN(1) + 28) * fade), c_int16_t)
        g_mesh_waterbox%cg(iv) = int(nint(real(COL_SHALLOW_CYAN(2) + 36) * fade), c_int16_t)
        g_mesh_waterbox%cb(iv) = int(nint(real(COL_SHALLOW_CYAN(3) + 24) * fade), c_int16_t)
        g_mesh_waterbox%ca(iv) = int(max(0, min(52, nint(48.0_c_float * fade))), c_int16_t)
      end do
    end do
    it = 0
    do iz = 1, G - 1
      do ix = 1, G - 1
        v00 = (iz - 1) * G + ix; v10 = v00 + 1; v01 = v00 + G; v11 = v01 + 1
        it = it + 1; g_mesh_waterbox%tri_i(:, it) = [v00, v10, v01]
        it = it + 1; g_mesh_waterbox%tri_i(:, it) = [v10, v11, v01]
      end do
    end do
  end subroutine build_waterbox

  subroutine uw_build_environment_meshes()
    call build_seabed()
    call build_crag_and_arch()
    call build_boulder_and_turf()
    call build_waterbox()
  end subroutine uw_build_environment_meshes

end module uw_mesh_env
