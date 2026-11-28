program test_intrinsics_array
  use ps2_test_io
  implicit none

  real :: a(3,2), b(2,3), c(3,3), zmat(0,3), zb(3,0), zc(0,0)
  real :: v1(4), v2(4), zvec(0)
  integer :: mat(2,3), tmat(3,2), r7(2,1,2,1,2,1,2)
  integer :: p_in(6), p_out(3), u_out(6), sp(2,3), eo(4), cs(4)
  logical :: mask(6), lvec(4)
  integer :: ml(1), mn(1), failures
  character(len=128) :: line

  failures = 0

  a = reshape([1.0, 2.0, 3.0, 4.0, 5.0, 6.0], [3, 2])
  b = reshape([7.0, 8.0, 9.0, 10.0, 11.0, 12.0], [2, 3])
  c = matmul(a, b)
  call check_bool("matmul_3x2_2x3", abs(c(1,1) - 39.0) < 1e-5 .and. abs(c(3,3) - 105.0) < 1e-5, failures)

  ! Zero-size matmul
  zc = matmul(zmat, zb)
  call check_bool("matmul_zero_size", size(zc) == 0, failures)

  ! Transpose
  mat = reshape([1, 2, 3, 4, 5, 6], [2, 3])
  tmat = transpose(mat)
  call check_bool("transpose", tmat(1,1) == 1 .and. tmat(1,2) == 2 .and. tmat(3,1) == 5, failures)

  ! DOT_PRODUCT, SUM, PRODUCT
  v1 = [1.0, 2.0, 3.0, 4.0]
  v2 = [5.0, 6.0, 7.0, 8.0]
  call check_bool("dot_product", abs(dot_product(v1, v2) - 70.0) < 1e-5, failures)
  call check_bool("dot_zero", abs(dot_product(zvec, zvec)) < 1e-6, failures)
  call check_bool("sum_neg_stride", abs(sum(v1(4:1:-2)) - 6.0) < 1e-5, failures)
  call check_bool("product_vec", abs(product(v1) - 24.0) < 1e-5, failures)
  call check_bool("product_zero", abs(product(zvec) - 1.0) < 1e-5, failures)

  ! MAXVAL, MINVAL, MAXLOC, MINLOC
  p_in = [3, 9, -2, 7, 1, 2]
  call check_bool("maxval_minval", maxval(p_in) == 9 .and. minval(p_in) == -2, failures)
  ml = maxloc(p_in)
  mn = minloc(p_in)
  call check_bool("maxloc_minloc", ml(1) == 2 .and. mn(1) == 3, failures)

  ! COUNT, ANY, ALL
  lvec = [.true., .false., .true., .true.]
  call check_bool("count_any_all", count(lvec) == 3 .and. any(lvec) .and. (.not. all(lvec)), failures)

  ! RESHAPE, PACK, UNPACK, SPREAD, MERGE, EOSHIFT, CSHIFT
  mask = (p_in > 2)
  p_out = pack(p_in, mask)
  call check_bool("pack", all(p_out == [3, 9, 7]), failures)

  u_out = unpack([10, 20, 30], mask, 0)
  call check_bool("unpack", all(u_out == [10, 20, 0, 30, 0, 0]), failures)

  sp = spread([10, 20], dim=2, ncopies=3)
  call check_bool("spread", all(sp(:,1) == [10, 20]) .and. all(sp(:,3) == [10, 20]), failures)

  call check_bool("merge", all(merge([1,2,3,4], [-1,-2,-3,-4], lvec) == [1,-2,3,4]), failures)

  eo = eoshift([1, 2, 3, 4], shift=2, boundary=99)
  cs = cshift([1, 2, 3, 4], shift=-1)
  call check_bool("eoshift_cshift", all(eo == [3, 4, 99, 99]) .and. all(cs == [4, 1, 2, 3]), failures)

  ! Rank-7 MAXVAL/SUM
  r7 = 5
  r7(2,1,2,1,2,1,2) = 42
  call check_bool("rank7_maxval", maxval(r7) == 42 .and. sum(r7) == 15*5 + 42, failures)

  write(line, '(A,I0)') "SUMMARY failures=", failures
  call out_line(trim(line))
  call out_line("__PS2_DONE__ 0")
  if (failures /= 0) stop 1
  stop 0
end program test_intrinsics_array
