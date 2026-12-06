!! Matrix utilities, guard-band clipper primitives, and R5900 COP2 VU0 kernels.
module uw_math_cop2
  use, intrinsic :: iso_c_binding
  use ps2sdk
  use uw_types
  implicit none
  private

  integer, public, parameter :: COP2_BATCH_VERTS = 1024
  integer, public, parameter :: COP2_TRIG_MAX = 512
  integer, public, parameter :: CLIP_MAX_VERTS = 12

  real(c_float), target, save :: s_mvp_raw(20)
  real(c_float), target, save :: s_vin_raw(4 * COP2_BATCH_VERTS + 4)
  real(c_float), target, save :: s_vout_raw(4 * COP2_BATCH_VERTS + 4)
  real(c_float), target, save :: s_trig_in_raw(COP2_TRIG_MAX + 4)
  real(c_float), target, save :: s_trig_s_raw(COP2_TRIG_MAX + 4)
  real(c_float), target, save :: s_trig_c_raw(COP2_TRIG_MAX + 4)

  real(c_float), contiguous, pointer, public, save :: g_mvp(:,:) => null()
  real(c_float), contiguous, pointer, public, save :: g_vin(:,:) => null()
  real(c_float), contiguous, pointer, public, save :: g_vout(:,:) => null()
  real(c_float), contiguous, pointer, save :: g_tin(:) => null()
  real(c_float), contiguous, pointer, public, save :: g_tsin(:) => null()
  real(c_float), contiguous, pointer, public, save :: g_tcos(:) => null()

  integer(c_int64_t), public, save :: g_cop2_cycles = 0_c_int64_t
  integer(c_int64_t), public, save :: g_cop2_calls = 0_c_int64_t

  type, public :: clip_vtx_t
    real(c_float) :: x, y, z, w, s, t, r, g, b, a
  end type clip_vtx_t

  public :: uw_cop2_init, uw_cop2_scratch_bytes, uw_cop2_reset_frame_counters
  public :: uw_cop2_sincos_batch, uw_cop2_transform_chunk
  public :: mat4_identity, mat4_mul, mat4_perspective, mat4_lookat, mat4_trs
  public :: uw_fog_byte, uw_z24_from_w, uw_clip_poly_plane, uw_clip_tri_frustum

contains

  integer function align16_offset_f32(arr_ptr) result(off)
    type(c_ptr), intent(in) :: arr_ptr
    integer(c_intptr_t) :: addr, rem
    addr = transfer(arr_ptr, 0_c_intptr_t)
    rem = mod(addr, 16_c_intptr_t)
    if (rem == 0_c_intptr_t) then
      off = 1
    else
      off = 1 + int((16_c_intptr_t - rem) / 4_c_intptr_t)
    end if
  end function align16_offset_f32

  subroutine uw_cop2_init()
    integer :: o1, o2, o3, o4, o5, o6
    o1 = align16_offset_f32(c_loc(s_mvp_raw(1)))
    o2 = align16_offset_f32(c_loc(s_vin_raw(1)))
    o3 = align16_offset_f32(c_loc(s_vout_raw(1)))
    o4 = align16_offset_f32(c_loc(s_trig_in_raw(1)))
    o5 = align16_offset_f32(c_loc(s_trig_s_raw(1)))
    o6 = align16_offset_f32(c_loc(s_trig_c_raw(1)))

    call c_f_pointer(c_loc(s_mvp_raw(o1)), g_mvp, [4, 4])
    call c_f_pointer(c_loc(s_vin_raw(o2)), g_vin, [4, COP2_BATCH_VERTS])
    call c_f_pointer(c_loc(s_vout_raw(o3)), g_vout, [4, COP2_BATCH_VERTS])
    call c_f_pointer(c_loc(s_trig_in_raw(o4)), g_tin, [COP2_TRIG_MAX])
    call c_f_pointer(c_loc(s_trig_s_raw(o5)), g_tsin, [COP2_TRIG_MAX])
    call c_f_pointer(c_loc(s_trig_c_raw(o6)), g_tcos, [COP2_TRIG_MAX])
    g_cop2_cycles = 0_c_int64_t
    g_cop2_calls = 0_c_int64_t
  end subroutine uw_cop2_init

  integer(c_size_t) function uw_cop2_scratch_bytes() result(bytes)
    bytes = (size(s_mvp_raw) + size(s_vin_raw) + size(s_vout_raw) + &
             size(s_trig_in_raw) + size(s_trig_s_raw) + size(s_trig_c_raw)) * 4_c_size_t
  end function uw_cop2_scratch_bytes

  subroutine uw_cop2_reset_frame_counters()
    g_cop2_cycles = 0_c_int64_t
    g_cop2_calls = 0_c_int64_t
  end subroutine uw_cop2_reset_frame_counters

  subroutine uw_cop2_sincos_batch(angles, sout, cout, n)
    real(c_float), intent(in) :: angles(*)
    real(c_float), intent(out) :: sout(*), cout(*)
    integer, intent(in) :: n
    integer :: i, m, k
    integer(c_int64_t), parameter :: M32 = int(z'FFFFFFFF', c_int64_t)
    integer(c_int32_t) :: c0, c1

    m = ((min(n, COP2_TRIG_MAX) + 3) / 4) * 4
    do i = 1, min(n, COP2_TRIG_MAX)
      g_tin(i) = angles(i)
    end do
    do i = min(n, COP2_TRIG_MAX) + 1, m
      g_tin(i) = 0.0_c_float
    end do

    c0 = ps2_fortran_ee_cycles32()
    do k = 1, m, 4
      call ps2_cop2_vsin4(g_tin(k:k+3), g_tsin(k:k+3))
      call ps2_cop2_vcos4(g_tin(k:k+3), g_tcos(k:k+3))
    end do
    c1 = ps2_fortran_ee_cycles32()
    g_cop2_cycles = g_cop2_cycles + iand(int(c1, c_int64_t) - int(c0, c_int64_t), M32)
    g_cop2_calls = g_cop2_calls + int(m / 2, c_int64_t)

    do i = 1, min(n, COP2_TRIG_MAX)
      sout(i) = g_tsin(i)
      cout(i) = g_tcos(i)
    end do
  end subroutine uw_cop2_sincos_batch

  subroutine uw_cop2_transform_chunk(mvp, nverts)
    real(c_float), intent(in) :: mvp(4, 4)
    integer, intent(in) :: nverts
    integer(c_int64_t), parameter :: M32 = int(z'FFFFFFFF', c_int64_t)
    integer(c_int32_t) :: c0, c1
    g_mvp = mvp
    c0 = ps2_fortran_ee_cycles32()
    call ps2_cop2_sgemm4x_col(4_c_int, int(nverts, c_int), 4_c_int, &
                              g_mvp, 4_c_int, g_vin, 4_c_int, &
                              g_vout, 4_c_int)
    c1 = ps2_fortran_ee_cycles32()
    g_cop2_cycles = g_cop2_cycles + iand(int(c1, c_int64_t) - int(c0, c_int64_t), M32)
    g_cop2_calls = g_cop2_calls + 1_c_int64_t
  end subroutine uw_cop2_transform_chunk

  pure subroutine mat4_identity(m)
    real(c_float), intent(out) :: m(4, 4)
    m = 0.0_c_float
    m(1,1) = 1.0_c_float; m(2,2) = 1.0_c_float
    m(3,3) = 1.0_c_float; m(4,4) = 1.0_c_float
  end subroutine mat4_identity

  pure subroutine mat4_mul(a, b, out)
    real(c_float), intent(in) :: a(4, 4), b(4, 4)
    real(c_float), intent(out) :: out(4, 4)
    out = matmul(a, b)
  end subroutine mat4_mul

  pure subroutine mat4_perspective(fov_y_rad, aspect, zn, zf, p)
    real(c_float), intent(in) :: fov_y_rad, aspect, zn, zf
    real(c_float), intent(out) :: p(4, 4)
    real(c_float) :: f
    f = 1.0_c_float / tan(0.5_c_float * fov_y_rad)
    p = 0.0_c_float
    p(1,1) = f / aspect
    p(2,2) = -f
    p(3,3) = zf / (zf - zn)
    p(3,4) = -(zn * zf) / (zf - zn)
    p(4,3) = 1.0_c_float
  end subroutine mat4_perspective

  pure subroutine mat4_lookat(ex, ey, ez, tx, ty, tz, ux, uy, uz, v)
    real(c_float), intent(in) :: ex, ey, ez, tx, ty, tz, ux, uy, uz
    real(c_float), intent(out) :: v(4, 4)
    real(c_float) :: fx, fy, fz, rx, ry, rz, nux, nuy, nuz, invl

    fx = tx - ex; fy = ty - ey; fz = tz - ez
    invl = 1.0_c_float / max(1.0e-5_c_float, sqrt(fx*fx + fy*fy + fz*fz))
    fx = fx * invl; fy = fy * invl; fz = fz * invl

    rx = fy * uz - fz * uy; ry = fz * ux - fx * uz; rz = fx * uy - fy * ux
    invl = 1.0_c_float / max(1.0e-5_c_float, sqrt(rx*rx + ry*ry + rz*rz))
    rx = rx * invl; ry = ry * invl; rz = rz * invl

    nux = ry * fz - rz * fy; nuy = rz * fx - rx * fz; nuz = rx * fy - ry * fx

    v = 0.0_c_float
    v(1,1) = rx;  v(1,2) = ry;  v(1,3) = rz
    v(2,1) = nux; v(2,2) = nuy; v(2,3) = nuz
    v(3,1) = fx;  v(3,2) = fy;  v(3,3) = fz
    v(1,4) = -(rx*ex + ry*ey + rz*ez)
    v(2,4) = -(nux*ex + nuy*ey + nuz*ez)
    v(3,4) = -(fx*ex + fy*ey + fz*ez)
    v(4,4) = 1.0_c_float
  end subroutine mat4_lookat

  pure subroutine mat4_trs(tx, ty, tz, rx, ry, rz, sx, sy, sz, m)
    real(c_float), intent(in) :: tx, ty, tz, rx, ry, rz, sx, sy, sz
    real(c_float), intent(out) :: m(4, 4)
    real(c_float) :: cx, sx0, cy, sy0, cz, sz0

    cx = cos(rx); sx0 = sin(rx)
    cy = cos(ry); sy0 = sin(ry)
    cz = cos(rz); sz0 = sin(rz)

    m(1,1) = (cy * cz + sy0 * sx0 * sz0) * sx
    m(2,1) = (cx * sz0) * sx
    m(3,1) = (-sy0 * cz + cy * sx0 * sz0) * sx
    m(4,1) = 0.0_c_float

    m(1,2) = (-cy * sz0 + sy0 * sx0 * cz) * sy
    m(2,2) = (cx * cz) * sy
    m(3,2) = (sy0 * sz0 + cy * sx0 * cz) * sy
    m(4,2) = 0.0_c_float

    m(1,3) = (sy0 * cx) * sz
    m(2,3) = (-sx0) * sz
    m(3,3) = (cy * cx) * sz
    m(4,3) = 0.0_c_float

    m(1,4) = tx; m(2,4) = ty; m(3,4) = tz; m(4,4) = 1.0_c_float
  end subroutine mat4_trs

  pure integer function uw_fog_byte(dist) result(f8)
    real(c_float), intent(in) :: dist
    real(c_float) :: t
    if (dist <= FOG_START) then
      f8 = 255
    else if (dist >= FOG_END) then
      f8 = 0
    else
      t = (FOG_END - dist) / (FOG_END - FOG_START)
      f8 = max(0, min(255, nint(t * 255.0_c_float)))
    end if
  end function uw_fog_byte

  pure integer function uw_z24_from_w(w) result(z24)
    real(c_float), intent(in) :: w
    real(c_float) :: znorm
    znorm = CAM_NEAR / max(CAM_NEAR, w)
    z24 = max(1, min(16777215, nint(znorm * 16777214.0_c_float)))
  end function uw_z24_from_w

  pure real(c_float) function plane_eval(v, pid) result(d)
    type(clip_vtx_t), intent(in) :: v
    integer, intent(in) :: pid
    select case (pid)
      case (1); d = v%w - CAM_NEAR
      case (2); d = CAM_FAR - v%w
      case (3); d = v%x + v%w * 1.15_c_float
      case (4); d = v%w * 1.15_c_float - v%x
      case (5); d = v%y + v%w * 1.15_c_float
      case default; d = v%w * 1.15_c_float - v%y
    end select
  end function plane_eval

  subroutine uw_clip_poly_plane(poly_in, nin, plane_id, poly_out, nout)
    type(clip_vtx_t), intent(in) :: poly_in(*)
    integer, intent(in) :: nin, plane_id
    type(clip_vtx_t), intent(out) :: poly_out(*)
    integer, intent(out) :: nout
    type(clip_vtx_t) :: a, b, p
    real(c_float) :: da, db, frac
    integer :: i, prev_i

    nout = 0
    if (nin <= 0) return
    prev_i = nin
    do i = 1, nin
      a = poly_in(prev_i); b = poly_in(i)
      da = plane_eval(a, plane_id); db = plane_eval(b, plane_id)
      if ((da >= 0.0_c_float) .neqv. (db >= 0.0_c_float)) then
        frac = da / (da - db)
        p%x = a%x + frac * (b%x - a%x); p%y = a%y + frac * (b%y - a%y)
        p%z = a%z + frac * (b%z - a%z); p%w = a%w + frac * (b%w - a%w)
        p%s = a%s + frac * (b%s - a%s); p%t = a%t + frac * (b%t - a%t)
        p%r = a%r + frac * (b%r - a%r); p%g = a%g + frac * (b%g - a%g)
        p%b = a%b + frac * (b%b - a%b); p%a = a%a + frac * (b%a - a%a)
        if (nout < CLIP_MAX_VERTS) then
          nout = nout + 1; poly_out(nout) = p
        end if
      end if
      if (db >= 0.0_c_float) then
        if (nout < CLIP_MAX_VERTS) then
          nout = nout + 1; poly_out(nout) = b
        end if
      end if
      prev_i = i
    end do
  end subroutine uw_clip_poly_plane

  subroutine uw_clip_tri_frustum(v0, v1, v2, poly_out, nout)
    type(clip_vtx_t), intent(in) :: v0, v1, v2
    type(clip_vtx_t), intent(out) :: poly_out(*)
    integer, intent(out) :: nout
    type(clip_vtx_t) :: buf_a(CLIP_MAX_VERTS), buf_b(CLIP_MAX_VERTS)
    integer :: na, nb, pid

    buf_a(1) = v0; buf_a(2) = v1; buf_a(3) = v2
    na = 3
    do pid = 1, 6
      call uw_clip_poly_plane(buf_a, na, pid, buf_b, nb)
      if (nb < 3) then
        nout = 0
        return
      end if
      buf_a(1:nb) = buf_b(1:nb)
      na = nb
    end do
    poly_out(1:na) = buf_a(1:na)
    nout = na
  end subroutine uw_clip_tri_frustum

end module uw_math_cop2
