program ps2_benchmarks
  use, intrinsic :: iso_c_binding
  use ps2_test_io
  implicit none

  integer, parameter :: NMAT = 64
  integer, parameter :: NVEC = 4096
  integer, parameter :: REPS_MAT = 5
  integer, parameter :: REPS_VEC = 20

  interface
    function ps2_fortran_ee_cycles64() bind(C, name="ps2_fortran_ee_cycles64")
      import :: c_int64_t
      integer(c_int64_t) :: ps2_fortran_ee_cycles64
    end function
    function ps2_fortran_timer_t0_ticks64() bind(C, name="ps2_fortran_timer_t0_ticks64")
      import :: c_int64_t
      integer(c_int64_t) :: ps2_fortran_timer_t0_ticks64
    end function
    subroutine bench_sink_array(arr, n) bind(C, name="bench_sink_array")
      import :: c_float, c_int
      real(c_float), intent(in) :: arr(*)
      integer(c_int), value :: n
    end subroutine
    subroutine bench_sink_scalar(v) bind(C, name="bench_sink_scalar")
      import :: c_float
      real(c_float), value :: v
    end subroutine
    subroutine bench_c_matmul_64(a, b, c, n) bind(C, name="bench_c_matmul_64")
      import :: c_float, c_int
      real(c_float), intent(in) :: a(*), b(*)
      real(c_float), intent(out) :: c(*)
      integer(c_int), value :: n
    end subroutine
    function bench_c_dot_4096(a, b, n) bind(C, name="bench_c_dot_4096")
      import :: c_float, c_int
      real(c_float), intent(in) :: a(*), b(*)
      integer(c_int), value :: n
      real(c_float) :: bench_c_dot_4096
    end function
    subroutine bench_c_sin_4096(in_arr, out_arr, n) bind(C, name="bench_c_sin_4096")
      import :: c_float, c_int
      real(c_float), intent(in) :: in_arr(*)
      real(c_float), intent(out) :: out_arr(*)
      integer(c_int), value :: n
    end subroutine
#ifdef USE_PS2_COP2
    function ps2_dot_r4(a, b, n) bind(C, name="ps2_dot_r4")
      import :: c_float, c_size_t
      real(c_float), intent(in) :: a(*), b(*)
      integer(c_size_t), value :: n
      real(c_float) :: ps2_dot_r4
    end function
    subroutine ps2_vsinf(in_arr, out_arr, n) bind(C, name="ps2_vsinf")
      import :: c_float, c_size_t
      real(c_float), intent(in) :: in_arr(*)
      real(c_float), intent(out) :: out_arr(*)
      integer(c_size_t), value :: n
    end subroutine
#endif
  end interface

  real(c_float) :: A(NMAT, NMAT), B(NMAT, NMAT), C_ref(NMAT, NMAT), C_f90(NMAT, NMAT)
  real(c_float) :: vx(NVEC), vy(NVEC), vsin_ref(NVEC), vsin_f90(NVEC), vsin_cop2(NVEC)
  integer :: i, j, rep
  integer(c_int64_t) :: c0, c1, best_f, best_c, best_v
  real(c_float) :: dot_f, dot_c, dot_cop2, max_err
  character(len=160) :: line

  do j = 1, NMAT
    do i = 1, NMAT
      A(i, j) = 0.01_c_float * real(mod(i + 3*j, 17) - 8, c_float)
      B(i, j) = 0.01_c_float * real(mod(5*i - j + 32, 19) - 9, c_float)
    end do
  end do

  do i = 1, NVEC
    vx(i) = -3.1415926_c_float + (6.2831852_c_float * real(i - 1, c_float)) / real(NVEC, c_float)
    vy(i) = 0.001_c_float * real(mod(i * 7, 23) - 11, c_float)
  end do

  c0 = ps2_fortran_timer_t0_ticks64()

  ! 1. MATMUL(64x64, REAL(4))
  call bench_c_matmul_64(A, B, C_ref, int(NMAT, c_int))
  C_f90 = matmul(A, B)
  max_err = maxval(abs(C_f90 - C_ref))

  best_c = huge(0_c_int64_t)
  do rep = 1, REPS_MAT
    c0 = ps2_fortran_ee_cycles64()
    call bench_c_matmul_64(A, B, C_ref, int(NMAT, c_int))
    c1 = ps2_fortran_ee_cycles64()
    call bench_sink_array(C_ref, int(NMAT * NMAT, c_int))
    if (c1 - c0 < best_c) best_c = c1 - c0
  end do

  best_f = huge(0_c_int64_t)
  do rep = 1, REPS_MAT
    c0 = ps2_fortran_ee_cycles64()
    C_f90 = matmul(A, B)
    c1 = ps2_fortran_ee_cycles64()
    call bench_sink_array(C_f90, int(NMAT * NMAT, c_int))
    if (c1 - c0 < best_f) best_f = c1 - c0
  end do

  write(line, '(A,I0,A,I0,A,ES10.3)') "BENCH matmul_64x64 c_cyc=", best_c, &
       " f90_cyc=", best_f, " max_err=", max_err
  call out_line(trim(line))

  ! 2. DOT_PRODUCT(n=4096)
  dot_c = bench_c_dot_4096(vx, vy, int(NVEC, c_int))
  dot_f = dot_product(vx, vy)
#ifdef USE_PS2_COP2
  dot_cop2 = ps2_dot_r4(vx, vy, int(NVEC, c_size_t))
#else
  dot_cop2 = dot_f
#endif

  best_c = huge(0_c_int64_t)
  do rep = 1, REPS_VEC
    c0 = ps2_fortran_ee_cycles64()
    dot_c = bench_c_dot_4096(vx, vy, int(NVEC, c_int))
    c1 = ps2_fortran_ee_cycles64()
    call bench_sink_scalar(dot_c)
    if (c1 - c0 < best_c) best_c = c1 - c0
  end do

  best_f = huge(0_c_int64_t)
  do rep = 1, REPS_VEC
    c0 = ps2_fortran_ee_cycles64()
    dot_f = dot_product(vx, vy)
    c1 = ps2_fortran_ee_cycles64()
    call bench_sink_scalar(dot_f)
    if (c1 - c0 < best_f) best_f = c1 - c0
  end do

  best_v = 0_c_int64_t
#ifdef USE_PS2_COP2
  best_v = huge(0_c_int64_t)
  do rep = 1, REPS_VEC
    c0 = ps2_fortran_ee_cycles64()
    dot_cop2 = ps2_dot_r4(vx, vy, int(NVEC, c_size_t))
    c1 = ps2_fortran_ee_cycles64()
    call bench_sink_scalar(dot_cop2)
    if (c1 - c0 < best_v) best_v = c1 - c0
  end do
#endif

  write(line, '(A,I0,A,I0,A,I0,A,ES10.3)') "BENCH dot_4096 c_cyc=", best_c, &
       " f90_cyc=", best_f, " cop2_cyc=", best_v, " err=", abs(dot_f - dot_cop2)
  call out_line(trim(line))

  ! 3. SIN over n=4096
  call bench_c_sin_4096(vx, vsin_ref, int(NVEC, c_int))
  do i = 1, NVEC
    vsin_f90(i) = sin(vx(i))
  end do
#ifdef USE_PS2_COP2
  call ps2_vsinf(vx, vsin_cop2, int(NVEC, c_size_t))
  max_err = maxval(abs(vsin_cop2 - vsin_ref))
#else
  max_err = maxval(abs(vsin_f90 - vsin_ref))
#endif

  best_c = huge(0_c_int64_t)
  do rep = 1, REPS_VEC
    c0 = ps2_fortran_ee_cycles64()
    call bench_c_sin_4096(vx, vsin_ref, int(NVEC, c_int))
    c1 = ps2_fortran_ee_cycles64()
    call bench_sink_array(vsin_ref, int(NVEC, c_int))
    if (c1 - c0 < best_c) best_c = c1 - c0
  end do

  best_f = huge(0_c_int64_t)
  do rep = 1, REPS_VEC
    c0 = ps2_fortran_ee_cycles64()
    do i = 1, NVEC
      vsin_f90(i) = sin(vx(i))
    end do
    c1 = ps2_fortran_ee_cycles64()
    call bench_sink_array(vsin_f90, int(NVEC, c_int))
    if (c1 - c0 < best_f) best_f = c1 - c0
  end do

  best_v = 0_c_int64_t
#ifdef USE_PS2_COP2
  best_v = huge(0_c_int64_t)
  do rep = 1, REPS_VEC
    c0 = ps2_fortran_ee_cycles64()
    call ps2_vsinf(vx, vsin_cop2, int(NVEC, c_size_t))
    c1 = ps2_fortran_ee_cycles64()
    call bench_sink_array(vsin_cop2, int(NVEC, c_int))
    if (c1 - c0 < best_v) best_v = c1 - c0
  end do
#endif

  write(line, '(A,I0,A,I0,A,I0,A,ES10.3)') "BENCH sin_4096 c_cyc=", best_c, &
       " f90_cyc=", best_f, " cop2_cyc=", best_v, " max_err=", max_err
  call out_line(trim(line))

  call out_line("__PS2_DONE__ 0")
  stop 0
end program ps2_benchmarks
