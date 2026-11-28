program test_reject_noheap
  implicit none
  real, allocatable :: a(:)
  allocate(a(16))
  a = 1.0
  deallocate(a)
end program test_reject_noheap
