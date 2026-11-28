program pad_screen_interactive
  use, intrinsic :: iso_c_binding
  implicit none

  integer(c_int), parameter :: PAD_SELECT   = int(z'0001', c_int)
  integer(c_int), parameter :: PAD_START    = int(z'0008', c_int)
  integer(c_int), parameter :: PAD_TRIANGLE = int(z'1000', c_int)
  integer(c_int), parameter :: PAD_CIRCLE   = int(z'2000', c_int)
  integer(c_int), parameter :: PAD_CROSS    = int(z'4000', c_int)
  integer(c_int), parameter :: PAD_SQUARE   = int(z'8000', c_int)
  integer(c_int), parameter :: PAD_UP       = int(z'0010', c_int)
  integer(c_int), parameter :: PAD_RIGHT    = int(z'0020', c_int)
  integer(c_int), parameter :: PAD_DOWN     = int(z'0040', c_int)
  integer(c_int), parameter :: PAD_LEFT     = int(z'0080', c_int)

  interface
    subroutine hal_pad_scr_init() bind(C, name="hal_pad_scr_init")
    end subroutine

    subroutine hal_scr_print_at(col, row, s, len) bind(C, name="hal_scr_print_at")
      import :: c_char, c_int
      integer(c_int), value :: col, row, len
      character(kind=c_char), intent(in) :: s(*)
    end subroutine

    subroutine hal_link_print(s, len) bind(C, name="hal_link_print")
      import :: c_char, c_int
      character(kind=c_char), intent(in) :: s(*)
      integer(c_int), value :: len
    end subroutine

    subroutine hal_pad_poll(port, rumble, st, mode, btns, lx, ly, rx, ry) &
        bind(C, name="hal_pad_poll")
      import :: c_int
      integer(c_int), value :: port, rumble
      integer(c_int), intent(out) :: st, mode, btns, lx, ly, rx, ry
    end subroutine

    function hal_mc_probe(port, mtype, mfree, entries, fname, max_name) &
        bind(C, name="hal_mc_probe")
      import :: c_char, c_int
      integer(c_int), value :: port, max_name
      integer(c_int), intent(out) :: mtype, mfree, entries
      character(kind=c_char), intent(out) :: fname(*)
      integer(c_int) :: hal_mc_probe
    end function

    subroutine hal_wait_frame() bind(C, name="hal_wait_frame")
    end subroutine

    function ps2_fortran_ee_cycles64() bind(C, name="ps2_fortran_ee_cycles64")
      import :: c_int64_t
      integer(c_int64_t) :: ps2_fortran_ee_cycles64
    end function

    function ps2_fortran_arena_used() bind(C, name="ps2_fortran_arena_used")
      import :: c_size_t
      integer(c_size_t) :: ps2_fortran_arena_used
    end function
  end interface

  integer(c_int) :: pst0, pmode0, btns0, lx0, ly0, rx0, ry0
  integer(c_int) :: pst1, pmode1, btns1, lx1, ly1, rx1, ry1
  integer(c_int) :: prev_btns0, pressed0, rumble
  integer(c_int) :: rc0, t0, f0, e0, rc1, t1, f1, e1
  character(len=32) :: sample0, sample1
  character(len=96) :: line, status_msg
  integer :: frame
  real(4) :: matA(32, 32), matB(32, 32), matC(32, 32), vec(256)
  integer(c_int64_t) :: cyc0, cyc1
  integer :: i, j

  call hal_pad_scr_init()
  prev_btns0 = 0
  frame = 0
  status_msg = "Press X=MATMUL  O=MemCard  []=Rumble  /\=Trig/SIN  START+SEL=Exit"

  do j = 1, 32
    do i = 1, 32
      matA(i, j) = 0.01 * real(mod(i + j, 17) - 8)
      matB(i, j) = 0.01 * real(mod(3*i - j + 16, 13) - 6)
    end do
  end do
  do i = 1, 256
    vec(i) = 0.02 * real(i - 128)
  end do

  call print_row(1, "====================================================================")
  call print_row(2, "     GNU gfortran (GCC 15.2.0) on Sony PlayStation 2 EE (R5900)     ")
  call print_row(3, "     Screen + DualShock 2 Pad + Memory Card Interactive Console     ")
  call print_row(4, "====================================================================")
  call print_row(6, "Actions on Pad 1:")
  call print_row(7, "  [X] Cross    : Run Fortran MATMUL(32x32, REAL(4)) benchmark")
  call print_row(8, "  [O] Circle   : Probe Memory Cards mc0: and mc1:")
  call print_row(9, "  [/\\] Triangle: Run vectorized SIN(256) + DOT_PRODUCT + Arena stats")
  call print_row(10,"  [[]] Square  : DualShock 2 rumble test (hold)")
  call print_row(11,"  START+SELECT : Exit cleanly back to ps2link")

  call link_line("pad_screen: interactive console live on GS TV!")

  do
    frame = frame + 1
    rumble = 0
    if (iand(prev_btns0, PAD_SQUARE) /= 0) rumble = 1

    call hal_pad_poll(0_c_int, rumble, pst0, pmode0, btns0, lx0, ly0, rx0, ry0)
    call hal_pad_poll(1_c_int, 0_c_int, pst1, pmode1, btns1, lx1, ly1, rx1, ry1)
    pressed0 = iand(btns0, not(prev_btns0))
    prev_btns0 = btns0

    write(line, '(A,I7,A,I0,A,I0,A,Z4.4)') &
      "Frame: ", frame, "   Pad1 st=", pst0, " mode=", pmode0, " btns=0x", btns0
    call print_row(13, line)

    write(line, '(A,I3,A,I3,A,I3,A,I3,A,A)') &
      "  L=(", lx0, ",", ly0, ") R=(", rx0, ",", ry0, ")  DPad: ", trim(format_dpad(btns0))
    call print_row(14, line)

    write(line, '(A,I0,A,I0,A,Z4.4,A,I3,A,I3,A)') &
      "Pad2 st=", pst1, " mode=", pmode1, " btns=0x", btns1, " L=(", lx1, ",", ly1, ")"
    call print_row(15, line)

    if (iand(pressed0, PAD_CROSS) /= 0) then
      cyc0 = ps2_fortran_ee_cycles64()
      matC = matmul(matA, matB)
      cyc1 = ps2_fortran_ee_cycles64()
      write(status_msg, '(A,I0,A,F8.4)') &
        "MATMUL(32x32) cycles=", (cyc1 - cyc0), " C(1,1)=", matC(1, 1)
      call link_line(trim(status_msg))
    else if (iand(pressed0, PAD_CIRCLE) /= 0) then
      rc0 = hal_mc_probe(0_c_int, t0, f0, e0, sample0, 32_c_int)
      rc1 = hal_mc_probe(1_c_int, t1, f1, e1, sample1, 32_c_int)
      write(status_msg, '(A,I0,A,I0,A,A,A,I0,A,I0)') &
        "mc0 free=", f0, "KB entries=", e0, " [", trim(sample0), &
        "] | mc1 free=", f1, "KB entries=", e1
      call link_line(trim(status_msg))
    else if (iand(pressed0, PAD_TRIANGLE) /= 0) then
      cyc0 = ps2_fortran_ee_cycles64()
      vec = sin(vec)
      cyc1 = ps2_fortran_ee_cycles64()
      write(status_msg, '(A,I0,A,F8.5,A,I0)') &
        "SIN(256) cycles=", (cyc1 - cyc0), " sum=", sum(vec), &
        " arena_used=", int(ps2_fortran_arena_used())
      call link_line(trim(status_msg))
    else if (iand(btns0, PAD_SQUARE) /= 0) then
      status_msg = "Rumble active on Pad 1! (DualShock 2 actuators)"
    end if

    call print_row(17, "Last Action:")
    call print_row(18, "  " // status_msg(1:68))

    if (iand(btns0, PAD_START) /= 0 .and. iand(btns0, PAD_SELECT) /= 0) then
      call print_row(20, "Exiting cleanly on START+SELECT...")
      call link_line("pad_screen: START+SELECT pressed")
      exit
    end if

#ifdef AUTO_EXIT_FRAMES
    if (frame >= AUTO_EXIT_FRAMES) then
      call print_row(20, "Auto-demo frames complete.")
      exit
    end if
#endif

    call hal_wait_frame()
  end do

  call link_line("__PS2_DONE__ 0")
  stop 0

contains
  subroutine print_row(row, text)
    integer, intent(in) :: row
    character(len=*), intent(in) :: text
    character(len=74) :: padded
    padded = ' '
    if (len_trim(text) > 0) padded = text
    call hal_scr_print_at(2_c_int, int(row, c_int), padded, 72_c_int)
  end subroutine print_row

  subroutine link_line(text)
    character(len=*), intent(in) :: text
    character(len=128) :: buf
    integer :: n
    n = min(len_trim(text), 126)
    if (n > 0) buf(1:n) = text(1:n)
    buf(n+1:n+1) = achar(10)
    call hal_link_print(buf, int(n + 1, c_int))
  end subroutine link_line

  pure function format_dpad(b) result(res)
    integer(c_int), intent(in) :: b
    character(len=8) :: res
    res = "........"
    if (iand(b, PAD_UP) /= 0)    res(1:1) = "U"
    if (iand(b, PAD_DOWN) /= 0)  res(2:2) = "D"
    if (iand(b, PAD_LEFT) /= 0)  res(3:3) = "L"
    if (iand(b, PAD_RIGHT) /= 0) res(4:4) = "R"
    if (iand(b, PAD_CROSS) /= 0)    res(5:5) = "X"
    if (iand(b, PAD_CIRCLE) /= 0)   res(6:6) = "O"
    if (iand(b, PAD_SQUARE) /= 0)   res(7:7) = "S"
    if (iand(b, PAD_TRIANGLE) /= 0) res(8:8) = "T"
  end function format_dpad
end program pad_screen_interactive
