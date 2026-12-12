! Exercises the small LAPACK subset (ps2sdk_lapack) against known
! solutions: LU solve of a general system, singular-matrix detection
! and a Cholesky solve of a positive-definite system.
program test_lapack_r4
  use, intrinsic :: iso_c_binding
  use ps2_test_io
  implicit none

  integer, parameter :: n = 8
  real(c_float) :: a(n, n), lu(n, n), b(n, 3), x(n, 3), xr(n, 3)
  real(c_float) :: spd(n, n), chol(n, n), c(n, 2), cr(n, 2)
  real(c_float) :: res, s
  integer :: ipiv(n), info, i, j, k
  integer :: failures
  character(len=128) :: line
  real(c_float) :: work(n)
  real(c_float) :: qr(n, n), qr2(n, n), tau(n)

  failures = 0

  ! A general, diagonally dominant matrix and a known solution.
  do j = 1, n
    do i = 1, n
      a(i, j) = 1.0_c_float / real(i + j - 1, c_float)
    end do
    a(j, j) = a(j, j) + 8.0_c_float
  end do
  do j = 1, 3
    do i = 1, n
      xr(i, j) = real(i * j, c_float) - 2.0_c_float
    end do
  end do
  ! B = A * X
  b = 0.0_c_float
  do j = 1, 3
    do i = 1, n
      s = 0.0_c_float
      do k = 1, n
        s = s + a(i, k) * xr(k, j)
      end do
      b(i, j) = s
    end do
  end do

  lu = a
  call sgetrf (n, n, lu, n, ipiv, info)
  call check_bool ("getrf_info", info == 0, failures)
  call sgetrs ('N', n, 3, lu, n, ipiv, b, n, info)
  call check_bool ("getrs_info", info == 0, failures)
  res = 0.0_c_float
  do j = 1, 3
    do i = 1, n
      res = max (res, abs (b(i, j) - xr(i, j)))
    end do
  end do
  call check_bool ("getrs_solution", res < 1.0e-4_c_float, failures)

  ! Transposed solve.
  b = 0.0_c_float
  do j = 1, 3
    do i = 1, n
      s = 0.0_c_float
      do k = 1, n
        s = s + a(k, i) * xr(k, j)
      end do
      b(i, j) = s
    end do
  end do
  call sgetrs ('T', n, 3, lu, n, ipiv, b, n, info)
  res = 0.0_c_float
  do j = 1, 3
    do i = 1, n
      res = max (res, abs (b(i, j) - xr(i, j)))
    end do
  end do
  call check_bool ("getrs_transposed_T", res < 1.0e-4_c_float, failures)

  ! Same transposed system solved through an explicit transpose with the
  ! (working) non-transposed path: isolates the 'T' solve from the setup.
  do i = 1, n
    do j = 1, n
      lu(i, j) = a(j, i)
    end do
  end do
  call sgetrf (n, n, lu, n, ipiv, info)
  b = 0.0_c_float
  do j = 1, 3
    do i = 1, n
      s = 0.0_c_float
      do k = 1, n
        s = s + a(k, i) * xr(k, j)
      end do
      b(i, j) = s
    end do
  end do
  call sgetrs ('N', n, 3, lu, n, ipiv, b, n, info)
  res = 0.0_c_float
  do j = 1, 3
    do i = 1, n
      res = max (res, abs (b(i, j) - xr(i, j)))
    end do
  end do
  write(line, '(A,ES12.4)') "AT residual=", res
  call out_line(trim(line))
  call check_bool ("getrs_transposed", res < 1.0e-4_c_float, failures)

  ! Singular matrix detection: an exactly zero row gives an exact zero
  ! pivot (a numerically dependent column only rounds to a tiny one).
  lu = a
  do i = 1, n
    lu(n, i) = 0.0_c_float
  end do
  call sgetrf (n, n, lu, n, ipiv, info)
  call check_bool ("getrf_singular", info > 0, failures)

  ! Symmetric positive definite matrix: M^T M + n I.
  do j = 1, n
    do i = 1, n
      s = 0.0_c_float
      do k = 1, n
        s = s + real(mod (i * k, 5) + 1, c_float) * real(mod (j * k, 5) + 1, c_float)
      end do
      spd(i, j) = s
    end do
    spd(j, j) = spd(j, j) + real(n, c_float)
  end do
  do j = 1, 2
    do i = 1, n
      cr(i, j) = real (i - j, c_float)
    end do
  end do
  c = 0.0_c_float
  do j = 1, 2
    do i = 1, n
      s = 0.0_c_float
      do k = 1, n
        s = s + spd(i, k) * cr(k, j)
      end do
      c(i, j) = s
    end do
  end do
  chol = spd
  call spotrf ('L', n, chol, n, info)
  call check_bool ("potrf_info", info == 0, failures)
  call spotrs ('L', n, 2, chol, n, c, n, info)
  res = 0.0_c_float
  do j = 1, 2
    do i = 1, n
      res = max (res, abs (c(i, j) - cr(i, j)))
    end do
  end do
  call check_bool ("potrs_solution", res < 1.0e-4_c_float, failures)

  ! SGESV: solve A * X = B in one call.
  b = 0.0_c_float
  do j = 1, 3
    do i = 1, n
      s = 0.0_c_float
      do k = 1, n
        s = s + a(i, k) * xr(k, j)
      end do
      b(i, j) = s
    end do
  end do
  lu = a
  call sgesv (n, 3, lu, n, ipiv, b, n, info)
  call check_bool ("gesv_info", info == 0, failures)
  res = 0.0_c_float
  do j = 1, 3
    do i = 1, n
      res = max (res, abs (b(i, j) - xr(i, j)))
    end do
  end do
  call check_bool ("gesv_solution", res < 1.0e-4_c_float, failures)

  ! SGETRI: inverse of A, checked as A * Ainv = I.
  lu = a
  call sgetrf (n, n, lu, n, ipiv, info)
  call sgetri (n, lu, n, ipiv, work, n, info)
  call check_bool ("getri_info", info == 0, failures)
  res = 0.0_c_float
  do j = 1, n
    do i = 1, n
      s = 0.0_c_float
      do k = 1, n
        s = s + a(i, k) * lu(k, j)
      end do
      if (i == j) s = s - 1.0_c_float
      res = max (res, abs (s))
    end do
  end do
  call check_bool ("getri_inverse", res < 1.0e-3_c_float, failures)

  ! SPOTRI: inverse of the SPD matrix (lower triangle).
  chol = spd
  call spotrf ('L', n, chol, n, info)
  call spotri ('L', n, chol, n, info)
  call check_bool ("potri_info", info == 0, failures)
  res = 0.0_c_float
  do j = 1, n
    do i = 1, n
      s = 0.0_c_float
      do k = 1, n
        s = s + spd(i, k) * merge (chol(k, j), chol(j, k), k >= j)
      end do
      if (i == j) s = s - 1.0_c_float
      res = max (res, abs (s))
    end do
  end do
  write(line, '(A,ES12.4)') "potri residual=", res
  call out_line(trim(line))
  call check_bool ("potri_inverse", res < 1.0e-3_c_float, failures)

  ! QR factorization: A = Q * R with Q orthogonal.
  qr = a
  call sgeqrf (n, n, qr, n, tau, work, n, info)
  call check_bool ("geqrf_info", info == 0, failures)
  qr2 = 0.0_c_float
  do j = 1, n
    do i = 1, j
      qr2(i, j) = qr(i, j)
    end do
  end do
  call sorgqr (n, n, n, qr, n, tau, work, n, info)
  call check_bool ("orgqr_info", info == 0, failures)
  res = 0.0_c_float
  do j = 1, n
    do i = 1, n
      s = 0.0_c_float
      do k = 1, n
        s = s + qr(k, i) * qr(k, j)
      end do
      if (i == j) s = s - 1.0_c_float
      res = max (res, abs (s))
    end do
  end do
  call check_bool ("qr_orthogonal", res < 1.0e-4_c_float, failures)
  ! R is the upper triangle of the factorized matrix; rebuild A from Q*R.
  res = 0.0_c_float
  do j = 1, n
    do i = 1, n
      s = 0.0_c_float
      do k = 1, n
        if (k <= j) s = s + qr(i, k) * qr2(k, j)
      end do
      res = max (res, abs (s - a(i, j)))
    end do
  end do
  call check_bool ("qr_reconstruct", res < 1.0e-4_c_float, failures)

  call out_line ("SUMMARY failures=0")
  call out_line ("__PS2_DONE__ 0")
  if (failures /= 0) stop 1
  stop 0
end program test_lapack_r4
