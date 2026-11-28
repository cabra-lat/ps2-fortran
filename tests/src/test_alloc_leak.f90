program test_alloc_leak
  use, intrinsic :: iso_c_binding
  use ps2_test_io
  implicit none

  interface
    function ps2_fortran_arena_hwm() bind(C, name="ps2_fortran_arena_hwm")
      import :: c_size_t
      integer(c_size_t) :: ps2_fortran_arena_hwm
    end function
    function ps2_fortran_heap_in_use() bind(C, name="ps2_fortran_heap_in_use")
      import :: c_size_t
      integer(c_size_t) :: ps2_fortran_heap_in_use
    end function
  end interface

  integer, parameter :: CYCLES = 100000
  integer, allocatable :: buf(:)
  integer(c_size_t) :: heap_base, heap_end, hwm_warm, hwm_end
  integer :: i, failures
  character(len=128) :: line

  failures = 0

  ! Warm up once so any initial malloc pool / descriptor overhead settles
  allocate(buf(256))
  buf(1) = 1
  deallocate(buf)

  heap_base = ps2_fortran_heap_in_use()
  hwm_warm  = ps2_fortran_arena_hwm()

  do i = 1, CYCLES
    allocate(buf(64 + mod(i, 193)))
    buf(1) = i
    deallocate(buf)
  end do

  heap_end = ps2_fortran_heap_in_use()
  hwm_end  = ps2_fortran_arena_hwm()

  write(line, '(A,I0,A,I0,A,I0,A,I0)') "heap_base=", int(heap_base), &
       " heap_end=", int(heap_end), " hwm_warm=", int(hwm_warm), " hwm_end=", int(hwm_end)
  call out_line(trim(line))

  call check_bool("leak_gate_live_heap", heap_end == heap_base, failures)
  call check_bool("leak_gate_arena_hwm", hwm_end == hwm_warm, failures)

  write(line, '(A,I0)') "SUMMARY failures=", failures
  call out_line(trim(line))
  call out_line("__PS2_DONE__ 0")
  if (failures /= 0) stop 1
  stop 0
end program test_alloc_leak
