!! Pure standard Fortran 2008 kernels annotated with OpenMP-like !$vu0 / !$vu1 directives.
!! Compiles unmodified with host gfortran (CPU fallback) AND lowers to PS2 COP2 (VU0) +
!! dual-issue VU1 XTOP + XGKICK PATH1 microcode under scripts/fpm-ps2.sh.
module vu_omp_scene
  use, intrinsic :: iso_c_binding, only: c_float, c_int32_t
  implicit none
  private

  public :: step_orbs_vu0, render_lit_mesh_vu1

contains

  subroutine step_orbs_vu0(n, pos, vel, acc_g, drag, dt_v)
    !! Advance N 4D vectors (x,y,z,w) under gravity + viscous drag (VU0 COP2 SIMD on PS2).
    integer, intent(in) :: n
    real(c_float), intent(inout) :: pos(4, *), vel(4, *)
    real(c_float), intent(in) :: acc_g(4), drag, dt_v
    integer :: i

    !$vu0 simd uniform(acc_g, drag, dt_v) inout(pos, vel)
    do i = 1, n
      vel(:, i) = (vel(:, i) + acc_g * dt_v) * drag
      pos(:, i) = pos(:, i) + vel(:, i) * dt_v
    end do
    !$vu0 end simd
  end subroutine step_orbs_vu0

  subroutine render_lit_mesh_vu1(n_verts, mvp, mrot, sc, off, &
                                 l1_dir, l1_col, amb, maxc, l2_dir, l2_col, &
                                 pos, nrm, col, out_rgba, out_xyz)
    !! Transform, dual-light Gouraud shade, clip, perspective-divide, and rasterize/kick N vertices.
    integer, intent(in) :: n_verts
    real(c_float), intent(in) :: mvp(4, 4), mrot(3, 3)
    real(c_float), intent(in) :: sc(4), off(4), l1_dir(4), l1_col(4), amb(4), maxc(4), l2_dir(4), l2_col(4)
    real(c_float), intent(in) :: pos(4, *), nrm(4, *), col(4, *)
    integer(c_int32_t), intent(out) :: out_rgba(4, *), out_xyz(4, *)

    real(c_float) :: p(4), wn(3), lit(4), c_out(4), p_scr(4), w_inv, nd1, nd2
    integer :: i

    !$vu1 parallel do batch(84) prim(triangle_gouraud) &
    !$vu1   uniform(mvp, mrot, sc, off, l1_dir, l1_col, amb, maxc, l2_dir, l2_col) &
    !$vu1   in(pos, nrm, col) kick(rgbaq=out_rgba, xyz2=out_xyz)
    do i = 1, n_verts
      p = matmul(mvp, pos(:, i))
      wn = matmul(mrot, nrm(1:3, i))
      w_inv = 1.0_c_float / p(4)
      nd1 = max(0.0_c_float, dot_product(wn(1:3), l1_dir(1:3)))
      nd2 = max(0.0_c_float, dot_product(wn(1:3), l2_dir(1:3)))
      lit = amb + l1_col * nd1 + l2_col * nd2
      c_out = min(col(:, i) * lit, maxc)
      p_scr = off + p * w_inv * sc
      out_rgba(:, i) = int(c_out)
      out_xyz(1:3, i) = int(p_scr(1:3) * 16.0_c_float)
      out_xyz(4, i) = merge(0, 32768, all(abs(p(1:3)) <= abs(p(4))))
    end do
    !$vu1 end parallel do
  end subroutine render_lit_mesh_vu1

end module vu_omp_scene
