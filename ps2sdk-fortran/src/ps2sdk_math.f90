module ps2sdk_math
  use, intrinsic :: iso_c_binding
  use ps2sdk_runtime, only: ps2_vsinf, ps2_vcosf, ps2_vsqrtf, ps2_dot_r4, ps2_sum_r4, ps2_sgemm_nn
  implicit none

  ! Idiomatic assumed-shape Fortran wrappers over libps2math.a array/GEMM kernels.
  ! Kept in its own object file so binaries not using array math only link what they call.
  public :: ps2_vsin, ps2_vcos, ps2_vsqrt, ps2_dot, ps2_sum, ps2_sgemm

contains

  subroutine ps2_vsin(x, y)
    real(c_float), contiguous, intent(in) :: x(:)
    real(c_float), contiguous, intent(out) :: y(:)
    integer(c_size_t) :: n
    n = int(min(size(x), size(y)), c_size_t)
    if (n > 0_c_size_t) call ps2_vsinf(x, y, n)
  end subroutine ps2_vsin

  subroutine ps2_vcos(x, y)
    real(c_float), contiguous, intent(in) :: x(:)
    real(c_float), contiguous, intent(out) :: y(:)
    integer(c_size_t) :: n
    n = int(min(size(x), size(y)), c_size_t)
    if (n > 0_c_size_t) call ps2_vcosf(x, y, n)
  end subroutine ps2_vcos

  subroutine ps2_vsqrt(x, y)
    real(c_float), contiguous, intent(in) :: x(:)
    real(c_float), contiguous, intent(out) :: y(:)
    integer(c_size_t) :: n
    n = int(min(size(x), size(y)), c_size_t)
    if (n > 0_c_size_t) call ps2_vsqrtf(x, y, n)
  end subroutine ps2_vsqrt

  real(c_float) function ps2_dot(a, b) result(res)
    real(c_float), contiguous, intent(in) :: a(:), b(:)
    integer(c_size_t) :: n
    n = int(min(size(a), size(b)), c_size_t)
    if (n > 0_c_size_t) then
      res = ps2_dot_r4(a, b, n)
    else
      res = 0.0_c_float
    end if
  end function ps2_dot

  real(c_float) function ps2_sum(a) result(res)
    real(c_float), contiguous, intent(in) :: a(:)
    integer(c_size_t) :: n
    n = int(size(a), c_size_t)
    if (n > 0_c_size_t) then
      res = ps2_sum_r4(a, n)
    else
      res = 0.0_c_float
    end if
  end function ps2_sum

  subroutine ps2_sgemm(a, b, c)
    real(c_float), contiguous, intent(in) :: a(:,:), b(:,:)
    real(c_float), contiguous, intent(inout) :: c(:,:)
    integer(c_int) :: m, n, k, lda, ldb, ldc
    m   = int(size(a, 1), c_int)
    k   = int(min(size(a, 2), size(b, 1)), c_int)
    n   = int(size(b, 2), c_int)
    lda = max(1_c_int, int(size(a, 1), c_int))
    ldb = max(1_c_int, int(size(b, 1), c_int))
    ldc = max(1_c_int, int(size(c, 1), c_int))
    if (m <= 0 .or. n <= 0 .or. k <= 0) return
    if (size(c, 1) < m .or. size(c, 2) < n) return
    call ps2_sgemm_nn(m, n, k, a, lda, b, ldb, c, ldc)
  end subroutine ps2_sgemm

end module ps2sdk_math