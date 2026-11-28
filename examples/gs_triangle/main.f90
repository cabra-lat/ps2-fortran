program gs_triangle_example
  use, intrinsic :: iso_c_binding
  implicit none

  interface
    subroutine hal_gs_init(width, height) bind(C, name="hal_gs_init")
      import :: c_int
      integer(c_int), value :: width, height
    end subroutine

    subroutine hal_gs_begin_frame(r, g, b) bind(C, name="hal_gs_begin_frame")
      import :: c_int
      integer(c_int), value :: r, g, b
    end subroutine

    subroutine hal_gs_draw_triangle(xy, rgba) bind(C, name="hal_gs_draw_triangle")
      import :: c_float, c_int8_t
      real(c_float), intent(in) :: xy(6)
      integer(c_int8_t), intent(in) :: rgba(4)
    end subroutine

    subroutine hal_gs_present() bind(C, name="hal_gs_present")
    end subroutine

    subroutine hal_gs_shutdown() bind(C, name="hal_gs_shutdown")
    end subroutine

    subroutine ps2_fortran_write(buf, length) bind(C, name="ps2_fortran_write")
      import :: c_char, c_int
      character(kind=c_char), intent(in) :: buf(*)
      integer(c_int), value :: length
    end subroutine
  end interface

  integer, parameter :: W = 640, H = 448, FRAMES = 120
  real(c_float) :: base_verts(2, 3), rot_verts(2, 3), rot(2, 2), xy(6)
  integer(c_int8_t) :: rgba(4)
  real :: angle, ca, sa
  integer :: frame, k
  character(len=96) :: msg

  ! Base triangle centered at origin in screen pixels
  base_verts = reshape([ 0.0, -120.0,  130.0, 100.0, -130.0, 100.0 ], [2, 3])
  ! Unsigned RGBA bytes 240, 180, 40, 127 packed into signed c_int8_t (-16 = 240, -76 = 180)
  rgba = [ int(-16, c_int8_t), int(-76, c_int8_t), int(40, c_int8_t), int(127, c_int8_t) ]

  call hal_gs_init(int(W, c_int), int(H, c_int))

  do frame = 1, FRAMES
    angle = real(frame - 1) * 0.052359877
    ca = cos(angle)
    sa = sin(angle)
    rot = reshape([ ca, sa, -sa, ca ], [2, 2])
    rot_verts = matmul(rot, base_verts)

    do k = 1, 3
      xy(2*k - 1) = rot_verts(1, k) + 320.0
      xy(2*k)     = rot_verts(2, k) + 224.0
    end do

    call hal_gs_begin_frame(16_c_int, 24_c_int, 48_c_int)
    call hal_gs_draw_triangle(xy, rgba)
    call hal_gs_present()
  end do

  call hal_gs_shutdown()

  write(msg, '(A,I0,A)') 'gs_triangle: rendered ', FRAMES, ' frames via iso_c_binding'
  call log_line(trim(msg))
  stop 0

contains
  subroutine log_line(s)
    character(len=*), intent(in) :: s
    character(len=128) :: line
    integer :: n
    n = len_trim(s)
    line(1:n) = s(1:n)
    line(n+1:n+1) = achar(10)
    call ps2_fortran_write(line, int(n + 1, c_int))
  end subroutine
end program gs_triangle_example
