program test_oom
  use, intrinsic :: iso_c_binding
  use ps2_test_io
  implicit none

  interface
    function ps2_fortran_arena_capacity() bind(C, name="ps2_fortran_arena_capacity")
      import :: c_size_t
      integer(c_size_t) :: ps2_fortran_arena_capacity
    end function
  end interface

  character(kind=c_char, len=1), allocatable :: huge_buf(:), probe(:)
  integer(c_size_t) :: req_bytes
  integer :: st, failures
  character(len=128) :: line

  failures = 0
  req_bytes = ps2_fortran_arena_capacity() * 4_c_size_t

  write(line, '(A,I0)') "arena_cap=", int(ps2_fortran_arena_capacity())
  call out_line(trim(line))

  ! 1. Guarded ALLOCATE with STAT= exceeding arena_cap must fail cleanly without crashing.
  ! Pass the heap array itself to ps2_fortran_write(..., 0) when st == 0 so GCC -O2 cannot
  ! eliminate the malloc() call via -fbuiltin-malloc dead-allocation elimination.
  allocate(huge_buf(req_bytes), stat=st)
  if (st == 0 .and. allocated(huge_buf)) then
    huge_buf(1) = achar(42)
    call ps2_fortran_write(huge_buf, 0_c_int)
    deallocate(huge_buf)
  end if
  call check_bool("oom_stat_nonzero", st /= 0 .and. (.not. allocated(huge_buf)), failures)

  ! 2. Subsequent small allocation still succeeds cleanly
  allocate(probe(128), stat=st)
  if (st == 0 .and. allocated(probe)) then
    probe(1) = achar(7)
    call ps2_fortran_write(probe, 0_c_int)
    call check_bool("post_oom_small_alloc", probe(1) == achar(7), failures)
    deallocate(probe)
  else
    call check_bool("post_oom_small_alloc", .false., failures)
  end if

  ! 3. Now force unguarded OOM path: must emit OOM diagnostic via static buffer
  ! and terminate cleanly with nonzero exit code (never crash or recurse).
  call out_line("triggering unguarded OOM...")
  allocate(huge_buf(req_bytes))
  huge_buf(1) = achar(1)
  call ps2_fortran_write(huge_buf, 0_c_int)

  call out_line("FAIL unguarded_oom_returned")
  call out_line("__PS2_DONE__ 99")
  stop 99
end program test_oom
