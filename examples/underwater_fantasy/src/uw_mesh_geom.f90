!! Mesh allocation helpers, sculpted seabed topography, and 3-directional
!! underwater vertex lighting (Zenith Sunlight, Cyan Scatter, Magenta Rim).
module uw_mesh_geom
  use, intrinsic :: iso_c_binding
  use uw_types
  implicit none
  private

  integer(c_size_t), public, save :: g_geom_pool_bytes = 0_c_size_t

  public :: clamp01, alloc_mesh, seabed_height, compute_vertex_lit_3dir, compute_mesh_normals

contains

  pure real(c_float) function clamp01(x) result(res)
    real(c_float), intent(in) :: x
    res = max(0.0_c_float, min(1.0_c_float, x))
  end function clamp01

  subroutine alloc_mesh(m, nv, nt, tex_id, clut_ovr, cull, caustics)
    type(uw_mesh_t), intent(inout) :: m
    integer, intent(in) :: nv, nt, tex_id, clut_ovr
    logical, intent(in) :: cull, caustics
    m%nverts = nv
    m%ntris  = nt
    m%tex_id = tex_id
    m%clut_override = clut_ovr
    m%backface_cull = cull
    m%receive_caustics = caustics
    allocate(m%vx(nv), m%vy(nv), m%vz(nv))
    allocate(m%nx(nv), m%ny(nv), m%nz(nv))
    allocate(m%u(nv), m%v(nv))
    allocate(m%cr(nv), m%cg(nv), m%cb(nv), m%ca(nv))
    allocate(m%bone(nv))
    allocate(m%tri_i(3, nt))
    m%vx = 0.0_c_float; m%vy = 0.0_c_float; m%vz = 0.0_c_float
    m%nx = 0.0_c_float; m%ny = 1.0_c_float; m%nz = 0.0_c_float
    m%u  = 0.0_c_float; m%v  = 0.0_c_float
    m%cr = 180_c_int16_t; m%cg = 180_c_int16_t; m%cb = 180_c_int16_t; m%ca = 128_c_int16_t
    m%bone = 0_c_int16_t
    m%tri_i = 1
    g_geom_pool_bytes = g_geom_pool_bytes + int(nv, c_size_t) * 42_c_size_t + int(nt, c_size_t) * 12_c_size_t
  end subroutine alloc_mesh

  pure real(c_float) function seabed_height(x, z) result(h)
    real(c_float), intent(in) :: x, z
    real(c_float) :: dune, fluke_bowl, ship_chasm, grotto_slope, sponge_bank, dx, dz

    dune = 1.05_c_float * sin(x * 0.13_c_float + 0.5_c_float) * cos(z * 0.11_c_float) + &
           0.45_c_float * sin(x * 0.29_c_float - z * 0.25_c_float)

    ! Amphitheater depression cradling Whale Fluke Gorge (0, -24)
    dx = (x - HUB_FLUKE_X) / 14.0_c_float
    dz = (z - HUB_FLUKE_Z) / 14.0_c_float
    fluke_bowl = -1.25_c_float * exp(-(dx*dx + dz*dz))

    ! Canyon gorge around Breached Shipwreck (18, 2) with rising rocky canyon banks
    dx = (x - HUB_SHIP_X) / 11.0_c_float
    dz = (z - HUB_SHIP_Z) / 14.0_c_float
    ship_chasm = -1.80_c_float * exp(-(dx*dx + dz*dz)) + &
                 2.10_c_float * exp(-((dx - 0.85_c_float)**2 + dz*dz * 0.4_c_float) * 1.4_c_float)

    ! Rising terraced sponge canyon walls on west side (-20, -4)
    dx = (x - HUB_SPONGE_X) / 12.0_c_float
    dz = (z - HUB_SPONGE_Z) / 14.0_c_float
    sponge_bank = 1.65_c_float * exp(-((dx + 0.6_c_float)**2 + dz*dz) * 1.1_c_float)

    ! Purple Grotto rising basin floor south (+34)
    dx = (x - HUB_GROTTO_X) / 16.0_c_float
    dz = (z - HUB_GROTTO_Z) / 16.0_c_float
    grotto_slope = 0.90_c_float * exp(-(dx*dx + dz*dz))

    h = -9.6_c_float + dune + fluke_bowl + ship_chasm + sponge_bank + grotto_slope
  end function seabed_height

  pure subroutine compute_vertex_lit_3dir(nx, ny, nz, ao, tint_r, tint_g, tint_b, or, og, ob)
    real(c_float), intent(in) :: nx, ny, nz, ao
    integer, intent(in) :: tint_r, tint_g, tint_b
    integer(c_int16_t), intent(out) :: or, og, ob
    real(c_float) :: d1, d2, d3, lr, lg, lb

    d1 = max(0.0_c_float, nx * 0.25_c_float + ny * 0.94_c_float - nz * 0.22_c_float)
    d2 = max(0.0_c_float, -nx * 0.55_c_float + ny * 0.68_c_float + nz * 0.48_c_float)
    d3 = max(0.0_c_float, nx * 0.62_c_float - ny * 0.28_c_float + nz * 0.72_c_float)

    lr = (0.32_c_float + 0.62_c_float * d1 + 0.16_c_float * d2 + 0.14_c_float * d3) * ao
    lg = (0.44_c_float + 0.54_c_float * d1 + 0.30_c_float * d2 + 0.14_c_float * d3) * ao
    lb = (0.54_c_float + 0.36_c_float * d1 + 0.40_c_float * d2 + 0.24_c_float * d3) * ao

    or = int(max(12, min(250, nint(lr * real(tint_r)))), c_int16_t)
    og = int(max(14, min(250, nint(lg * real(tint_g)))), c_int16_t)
    ob = int(max(18, min(250, nint(lb * real(tint_b)))), c_int16_t)
  end subroutine compute_vertex_lit_3dir

  subroutine compute_mesh_normals(m, ao_floor, tr, tg, tb)
    type(uw_mesh_t), intent(inout) :: m
    real(c_float), intent(in) :: ao_floor
    integer, intent(in) :: tr, tg, tb
    integer :: i, i1, i2, i3
    real(c_float) :: ax, ay, az, bx, by, bz, cx, cy, cz, l, ao, miny, maxy, span

    m%nx = 0.0_c_float; m%ny = 0.0_c_float; m%nz = 0.0_c_float
    do i = 1, m%ntris
      i1 = m%tri_i(1, i); i2 = m%tri_i(2, i); i3 = m%tri_i(3, i)
      ax = m%vx(i2) - m%vx(i1); ay = m%vy(i2) - m%vy(i1); az = m%vz(i2) - m%vz(i1)
      bx = m%vx(i3) - m%vx(i1); by = m%vy(i3) - m%vy(i1); bz = m%vz(i3) - m%vz(i1)
      cx = ay * bz - az * by; cy = az * bx - ax * bz; cz = ax * by - ay * bx
      m%nx(i1) = m%nx(i1) + cx; m%ny(i1) = m%ny(i1) + cy; m%nz(i1) = m%nz(i1) + cz
      m%nx(i2) = m%nx(i2) + cx; m%ny(i2) = m%ny(i2) + cy; m%nz(i2) = m%nz(i2) + cz
      m%nx(i3) = m%nx(i3) + cx; m%ny(i3) = m%ny(i3) + cy; m%nz(i3) = m%nz(i3) + cz
    end do

    miny = minval(m%vy(1:m%nverts))
    maxy = maxval(m%vy(1:m%nverts))
    span = max(0.5_c_float, maxy - miny)

    do i = 1, m%nverts
      l = sqrt(m%nx(i)*m%nx(i) + m%ny(i)*m%ny(i) + m%nz(i)*m%nz(i))
      if (l > 1.0e-5_c_float) then
        m%nx(i) = m%nx(i) / l; m%ny(i) = m%ny(i) / l; m%nz(i) = m%nz(i) / l
      else
        m%nx(i) = 0.0_c_float; m%ny(i) = 1.0_c_float; m%nz(i) = 0.0_c_float
      end if
      ao = ao_floor + (1.0_c_float - ao_floor) * clamp01((m%vy(i) - miny) / span)
      ao = ao * (0.78_c_float + 0.22_c_float * clamp01(m%ny(i) * 0.5_c_float + 0.5_c_float))
      call compute_vertex_lit_3dir(m%nx(i), m%ny(i), m%nz(i), ao, tr, tg, tb, &
                                   m%cr(i), m%cg(i), m%cb(i))
    end do
  end subroutine compute_mesh_normals

end module uw_mesh_geom
