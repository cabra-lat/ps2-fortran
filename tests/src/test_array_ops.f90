module array_mod
  implicit none
contains
  subroutine auto_array_sub(n, s_out)
    integer, intent(in) :: n
    integer, intent(out) :: s_out
    integer :: auto_arr(n)
    integer :: i
    do i = 1, n
      auto_arr(i) = i * 2
    end do
    s_out = sum(auto_arr)
  end subroutine
end module array_mod

program test_array_ops
  use ps2_test_io
  use array_mod
  implicit none

  integer :: a(10), b(10), c(10), z(0), neg_res(5)
  integer :: r7(2,2,2,2,2,2,2)
  integer, allocatable :: dyn(:)
  integer :: i, s_auto, failures
  character(len=128) :: line

  failures = 0

  do i = 1, 10
    a(i) = i
    b(i) = 10 - i
  end do

  ! Array arithmetic and WHERE/FORALL masked ops
  c = a + b
  call check_bool("arith_sum", all(c == 10), failures)

  where (mod(a, 2) == 0)
    c = a * 10
  elsewhere
    c = -a
  end where
  call check_bool("where_mask", c(1) == -1 .and. c(2) == 20 .and. c(9) == -9 .and. c(10) == 100, failures)

  forall (i = 1:5) neg_res(i) = a(12 - 2*i)
  call check_bool("forall_rev", all(neg_res == [10, 8, 6, 4, 2]), failures)

  ! Negative stride section
  call check_bool("neg_stride_section", all(a(10:2:-2) == [10, 8, 6, 4, 2]), failures)

  ! Zero-size array
  call check_bool("zero_size_sum", sum(z) == 0 .and. size(z) == 0, failures)

  ! Rank-7 array
  r7 = 1
  r7(1,2,1,2,1,2,1) = 100
  call check_bool("rank7_sum", sum(r7) == 127 + 100, failures)

  ! Automatic array in module proc
  call auto_array_sub(6, s_auto)
  call check_bool("automatic_array", s_auto == 42, failures)

  ! Allocatable array
  allocate(dyn(8))
  dyn = [(i*i, i=1,8)]
  call check_bool("allocatable", sum(dyn) == 204, failures)
  deallocate(dyn)

  write(line, '(A,I0)') "SUMMARY failures=", failures
  call out_line(trim(line))
  call out_line("__PS2_DONE__ 0")
  if (failures /= 0) stop 1
  stop 0
end program test_array_ops
