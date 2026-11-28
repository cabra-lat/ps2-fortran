program screen_memcard_demo
  use, intrinsic :: iso_c_binding
  implicit none

  interface
    subroutine hal_scr_ensure() bind(C, name="hal_scr_ensure")
    end subroutine

    subroutine ps2_fortran_write(buf, length) bind(C, name="ps2_fortran_write")
      import :: c_char, c_int
      character(kind=c_char), intent(in) :: buf(*)
      integer(c_int), value :: length
    end subroutine

    function hal_mc_init_and_probe(port, mtype, mfree, mfmt, entries) &
        bind(C, name="hal_mc_init_and_probe")
      import :: c_int
      integer(c_int), value :: port
      integer(c_int), intent(out) :: mtype, mfree, mfmt, entries
      integer(c_int) :: hal_mc_init_and_probe
    end function

    function hal_pad_probe(port, state, mode, btns, lx, ly, rx, ry) &
        bind(C, name="hal_pad_probe")
      import :: c_int
      integer(c_int), value :: port
      integer(c_int), intent(out) :: state, mode, btns, lx, ly, rx, ry
      integer(c_int) :: hal_pad_probe
    end function
  end interface

  integer(c_int) :: port, rc, mtype, mfree, mfmt, entries
  integer(c_int) :: pok, pst, pmode, pbtns, lx, ly, rx, ry
  logical :: has_icon
  integer :: ios
  character(len=160) :: line

  call hal_scr_ensure()

  call both_out("=== ps2-fortran: Screen + ps2link + MemCard + Pad Demo ===")

  do port = 0, 1
    rc = hal_mc_init_and_probe(port, mtype, mfree, mfmt, entries)
    write(line, '(A,I0,A,I0,A,I0,A,I0,A,I0,A,I0)') &
      "mc", port, ": rc=", rc, " type=", mtype, " free_kb=", mfree, &
      " fmt=", mfmt, " root_entries=", entries
    call both_out(trim(line))
  end do

  do port = 0, 1
    pok = hal_pad_probe(port, pst, pmode, pbtns, lx, ly, rx, ry)
    write(line, '(A,I0,A,I0,A,I0,A,I0,A,Z4.4,A,I0,A,I0,A,I0,A,I0,A)') &
      "pad", port, ": ok=", pok, " state=", pst, " mode=", pmode, &
      " btns=0x", pbtns, " L=(", lx, ",", ly, ") R=(", rx, ",", ry, ")"
    call both_out(trim(line))
  end do

  ! Test Fortran INQUIRE against mc0: and mc1: via hostfs/libcglue/fileio
  inquire(file="mc0:BADATA-SYSTEM/icon.sys", exist=has_icon, iostat=ios)
  write(line, '(A,L1,A,I0)') "inquire(mc0:BADATA-SYSTEM/icon.sys) exist=", has_icon, " ios=", ios
  call both_out(trim(line))
  inquire(file="mc1:BADATA-SYSTEM/icon.sys", exist=has_icon, iostat=ios)
  write(line, '(A,L1,A,I0)') "inquire(mc1:BADATA-SYSTEM/icon.sys) exist=", has_icon, " ios=", ios
  call both_out(trim(line))

  ! Standard Fortran PRINT * routed via newlib stdout -> libcglue -> ps2link
  print '(A)', "stdout PRINT *: visible on ps2link console!"
  call both_out("__PS2_DONE__ 0")
  stop 0

contains
  subroutine both_out(s)
    character(len=*), intent(in) :: s
    character(len=180) :: buf
    integer :: n
    n = min(len_trim(s), 178)
    if (n > 0) buf(1:n) = s(1:n)
    buf(n+1:n+1) = achar(10)
    call ps2_fortran_write(buf, int(n + 1, c_int))
  end subroutine both_out
end program screen_memcard_demo
