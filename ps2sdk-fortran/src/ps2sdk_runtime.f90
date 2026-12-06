module ps2sdk_runtime
  use, intrinsic :: iso_c_binding
  implicit none

  public

  interface
    subroutine ps2_fortran_write(buf, length) bind(C, name="ps2_fortran_write")
      import :: c_char, c_int
      character(kind=c_char), intent(in) :: buf(*)
      integer(c_int), value :: length
    end subroutine

    subroutine ps2_fortran_halt(exit_code) bind(C, name="ps2_fortran_halt")
      import :: c_int
      integer(c_int), value :: exit_code
    end subroutine

    function ps2_fortran_arena_capacity() bind(C, name="ps2_fortran_arena_capacity")
      import :: c_size_t
      integer(c_size_t) :: ps2_fortran_arena_capacity
    end function

    function ps2_fortran_arena_used() bind(C, name="ps2_fortran_arena_used")
      import :: c_size_t
      integer(c_size_t) :: ps2_fortran_arena_used
    end function

    function ps2_fortran_arena_hwm() bind(C, name="ps2_fortran_arena_hwm")
      import :: c_size_t
      integer(c_size_t) :: ps2_fortran_arena_hwm
    end function

    function ps2_fortran_heap_in_use() bind(C, name="ps2_fortran_heap_in_use")
      import :: c_size_t
      integer(c_size_t) :: ps2_fortran_heap_in_use
    end function

    function ps2_fortran_arena_baseline() bind(C, name="ps2_fortran_arena_baseline")
      import :: c_size_t
      integer(c_size_t) :: ps2_fortran_arena_baseline
    end function

    subroutine ps2_fortran_timers_init() bind(C, name="ps2_fortran_timers_init")
    end subroutine

    function ps2_fortran_timer_t0_ticks64() bind(C, name="ps2_fortran_timer_t0_ticks64")
      import :: c_int64_t
      integer(c_int64_t) :: ps2_fortran_timer_t0_ticks64
    end function

    function ps2_fortran_timer_t1_ticks64() bind(C, name="ps2_fortran_timer_t1_ticks64")
      import :: c_int64_t
      integer(c_int64_t) :: ps2_fortran_timer_t1_ticks64
    end function

    function ps2_fortran_timer_t0_rate_hz() bind(C, name="ps2_fortran_timer_t0_rate_hz")
      import :: c_int32_t
      integer(c_int32_t) :: ps2_fortran_timer_t0_rate_hz
    end function

    function ps2_fortran_timer_t1_rate_hz() bind(C, name="ps2_fortran_timer_t1_rate_hz")
      import :: c_int32_t
      integer(c_int32_t) :: ps2_fortran_timer_t1_rate_hz
    end function

    function ps2_fortran_timer_t0_overflows() bind(C, name="ps2_fortran_timer_t0_overflows")
      import :: c_int32_t
      integer(c_int32_t) :: ps2_fortran_timer_t0_overflows
    end function

    function ps2_fortran_timer_t1_overflows() bind(C, name="ps2_fortran_timer_t1_overflows")
      import :: c_int32_t
      integer(c_int32_t) :: ps2_fortran_timer_t1_overflows
    end function

    function ps2_fortran_ee_cycles32() bind(C, name="ps2_fortran_ee_cycles32")
      import :: c_int32_t
      integer(c_int32_t) :: ps2_fortran_ee_cycles32
    end function

    function ps2_fortran_ee_cycles64() bind(C, name="ps2_fortran_ee_cycles64")
      import :: c_int64_t
      integer(c_int64_t) :: ps2_fortran_ee_cycles64
    end function

    function ps2_fortran_entropy64() bind(C, name="ps2_fortran_entropy64")
      import :: c_int64_t
      integer(c_int64_t) :: ps2_fortran_entropy64
    end function

    ! Pure single-precision & COP2 VU0 accelerated math (libps2math.a)
    subroutine ps2_vsinf(x, y, n) bind(C, name="ps2_vsinf")
      import :: c_float, c_size_t
      real(c_float), intent(in) :: x(*)
      real(c_float), intent(out) :: y(*)
      integer(c_size_t), value :: n
    end subroutine

    subroutine ps2_vcosf(x, y, n) bind(C, name="ps2_vcosf")
      import :: c_float, c_size_t
      real(c_float), intent(in) :: x(*)
      real(c_float), intent(out) :: y(*)
      integer(c_size_t), value :: n
    end subroutine

    subroutine ps2_vsqrtf(x, y, n) bind(C, name="ps2_vsqrtf")
      import :: c_float, c_size_t
      real(c_float), intent(in) :: x(*)
      real(c_float), intent(out) :: y(*)
      integer(c_size_t), value :: n
    end subroutine

    function ps2_dot_r4(a, b, n) bind(C, name="ps2_dot_r4")
      import :: c_float, c_size_t
      real(c_float), intent(in) :: a(*), b(*)
      integer(c_size_t), value :: n
      real(c_float) :: ps2_dot_r4
    end function

    function ps2_sum_r4(a, n) bind(C, name="ps2_sum_r4")
      import :: c_float, c_size_t
      real(c_float), intent(in) :: a(*)
      integer(c_size_t), value :: n
      real(c_float) :: ps2_sum_r4
    end function

    subroutine ps2_sgemm_nn(m, n, k, a, lda, b, ldb, c, ldc) &
        bind(C, name="ps2_sgemm_nn")
      import :: c_int, c_float
      integer(c_int), value :: m, n, k, lda, ldb, ldc
      real(c_float), intent(in) :: a(*), b(*)
      real(c_float), intent(inout) :: c(*)
    end subroutine

    subroutine ps2_cop2_vsqrt4(in4, out4) bind(C, name="ps2_cop2_vsqrt4")
      import :: c_float
      real(c_float), intent(in) :: in4(4)
      real(c_float), intent(out) :: out4(4)
    end subroutine

    function ps2_cop2_dot_n4(a, b, n_quads) bind(C, name="ps2_cop2_dot_n4")
      import :: c_float, c_size_t
      real(c_float), intent(in) :: a(*), b(*)
      integer(c_size_t), value :: n_quads
      real(c_float) :: ps2_cop2_dot_n4
    end function

    function ps2_cop2_sum_n4(a, n_quads) bind(C, name="ps2_cop2_sum_n4")
      import :: c_float, c_size_t
      real(c_float), intent(in) :: a(*)
      integer(c_size_t), value :: n_quads
      real(c_float) :: ps2_cop2_sum_n4
    end function

    subroutine ps2_cop2_vsin4(in4, out4) bind(C, name="ps2_cop2_vsin4")
      import :: c_float
      real(c_float), intent(in) :: in4(4)
      real(c_float), intent(out) :: out4(4)
    end subroutine

    subroutine ps2_cop2_vcos4(in4, out4) bind(C, name="ps2_cop2_vcos4")
      import :: c_float
      real(c_float), intent(in) :: in4(4)
      real(c_float), intent(out) :: out4(4)
    end subroutine

    subroutine ps2_cop2_sgemm4x_col(m, n, k, a, lda, b, ldb, c, ldc) &
        bind(C, name="ps2_cop2_sgemm4x_col")
      import :: c_int, c_float
      integer(c_int), value :: m, n, k, lda, ldb, ldc
      real(c_float), intent(in) :: a(*), b(*)
      real(c_float), intent(inout) :: c(*)
    end subroutine
  end interface

contains

  pure integer function ps2_c_str_len(s) result(n)
    character(len=*), intent(in) :: s
    integer :: nul_pos
    nul_pos = index(s, c_null_char)
    if (nul_pos > 0) then
      n = nul_pos - 1
    else
      n = len_trim(s)
    end if
  end function ps2_c_str_len

  pure function ps2_cstr(s) result(res)
    character(len=*), intent(in) :: s
    character(len=ps2_c_str_len(s)+1, kind=c_char) :: res
    integer :: n
    n = ps2_c_str_len(s)
    if (n > 0) res(1:n) = s(1:n)
    res(n+1:n+1) = c_null_char
  end function ps2_cstr

  subroutine ps2_from_cstr(c_buf, f_str)
    character(kind=c_char), intent(in) :: c_buf(*)
    character(len=*), intent(out) :: f_str
    integer :: i
    f_str = ""
    do i = 1, len(f_str)
      if (c_buf(i) == c_null_char) exit
      f_str(i:i) = c_buf(i)
    end do
  end subroutine ps2_from_cstr

  pure integer(c_int8_t) function ps2_u8_to_i8(v) result(res)
    integer, intent(in) :: v
    integer :: masked
    masked = iand(v, 255)
    if (masked >= 128) masked = masked - 256
    res = int(masked, c_int8_t)
  end function ps2_u8_to_i8

  subroutine ps2_log(msg)
    character(len=*), intent(in) :: msg
    character(len=512, kind=c_char) :: buf
    integer :: total, pos, chunk
    total = len_trim(msg)
    pos = 1
    do while (pos <= total)
      chunk = min(512, total - pos + 1)
      buf(1:chunk) = msg(pos:pos + chunk - 1)
      call ps2_fortran_write(buf, int(chunk, c_int))
      pos = pos + chunk
    end do
  end subroutine ps2_log

  subroutine ps2_log_line(msg)
    character(len=*), intent(in) :: msg
    character(len=512, kind=c_char) :: buf
    integer :: total, pos, chunk
    total = len_trim(msg)
    pos = 1
    do while (pos <= total)
      chunk = min(511, total - pos + 1)
      buf(1:chunk) = msg(pos:pos + chunk - 1)
      pos = pos + chunk
      if (pos > total) then
        buf(chunk+1:chunk+1) = achar(10)
        call ps2_fortran_write(buf, int(chunk + 1, c_int))
        return
      else
        call ps2_fortran_write(buf, int(chunk, c_int))
      end if
    end do
    buf(1:1) = achar(10)
    call ps2_fortran_write(buf, 1_c_int)
  end subroutine ps2_log_line

  subroutine ps2_halt(exit_code)
    integer, intent(in), optional :: exit_code
    integer(c_int) :: code
    code = 0_c_int
    if (present(exit_code)) code = int(exit_code, c_int)
    call ps2_fortran_halt(code)
  end subroutine ps2_halt

  integer(c_int64_t) function ps2_ee_cycles() result(cycles)
    cycles = ps2_fortran_ee_cycles64()
  end function ps2_ee_cycles

  integer(c_int64_t) function ps2_timer_ticks() result(ticks)
    ticks = ps2_fortran_timer_t0_ticks64()
  end function ps2_timer_ticks

  integer(c_int64_t) function ps2_timer_hz() result(hz)
    hz = max(1_c_int64_t, int(ps2_fortran_timer_t0_rate_hz(), c_int64_t))
  end function ps2_timer_hz

  real(c_float) function ps2_ticks_to_ms(dt_ticks) result(ms)
    integer(c_int64_t), intent(in) :: dt_ticks
    ms = real(dt_ticks, c_float) * 1000.0_c_float / real(ps2_timer_hz(), c_float)
  end function ps2_ticks_to_ms

end module ps2sdk_runtime
