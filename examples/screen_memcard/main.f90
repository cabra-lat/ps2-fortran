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

  ! Buffers para leitura binaria do icon.sys (Fortran usa indice base-1)
  character(len=4)  :: magic
  character(len=68) :: raw_title
  character(len=64) :: raw_icon
  character(len=68) :: clean_title
  character(len=64) :: clean_icon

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

  inquire(file="mc0:BADATA-SYSTEM/icon.sys", exist=has_icon, iostat=ios)
  write(line, '(A,L1,A,I0)') "inquire(mc0:BADATA-SYSTEM/icon.sys) exist=", has_icon, " ios=", ios
  call both_out(trim(line))

  inquire(file="mc1:BADATA-SYSTEM/icon.sys", exist=has_icon, iostat=ios)
  write(line, '(A,L1,A,I0)') "inquire(mc1:BADATA-SYSTEM/icon.sys) exist=", has_icon, " ios=", ios
  call both_out(trim(line))

  if (has_icon) then
    open(unit=10, file="mc1:BADATA-SYSTEM/icon.sys", status="old", &
         access="stream", form="unformatted", action="read", iostat=ios)
    if (ios == 0) then
      read(10, pos=1, iostat=ios) magic        ! Offset 0x00: "PS2D"
      read(10, pos=193, iostat=ios) raw_title  ! Offset 0xC0 (192 + 1): Titulo Shift-JIS
      read(10, pos=261, iostat=ios) raw_icon   ! Offset 0x104 (260 + 1): Nome do icone
      close(10)

      call decode_sjis_title(raw_title, clean_title)
      call sanitize_ascii(raw_icon, clean_icon)

      write(line, '(A,A,A)') "icon.sys magic : [", magic, "]"
      call both_out(trim(line))
      write(line, '(A,A,A)') "icon.sys title : [", trim(clean_title), "]"
      call both_out(trim(line))
      write(line, '(A,A,A)') "icon.sys icon  : [", trim(clean_icon), "]"
      call both_out(trim(line))
    else
      write(line, '(A,I0)') "open(icon.sys) falhou, ios=", ios
      call both_out(trim(line))
    end if
  end if

  print '(A)', "stdout PRINT *: visible on ps2link console!"
  call both_out("__PS2_DONE__ 0")
  stop 0

contains

  subroutine decode_sjis_title(src, dst)
    character(len=*), intent(in) :: src
    character(len=*), intent(out) :: dst
    integer :: i, b1, b2, out_idx

    dst = ""
    out_idx = 1
    i = 1

    do while (i <= len(src))
      b1 = iachar(src(i:i))
      if (b1 == 0) exit

      ! Prefixo Shift-JIS 0x81 (pontuacao e espacos full-width)
      if (b1 == int(Z'81') .and. i < len(src)) then
        b2 = iachar(src(i+1:i+1))
        select case (b2)
          case (int(Z'40')); call push_char(dst, out_idx, ' ')
          case (int(Z'46')); call push_char(dst, out_idx, ':')
          case (int(Z'47')); call push_char(dst, out_idx, ';')
          case (int(Z'48')); call push_char(dst, out_idx, '?')
          case (int(Z'49')); call push_char(dst, out_idx, '!')
          case (int(Z'5B')); call push_char(dst, out_idx, '-')
          case (int(Z'5E')); call push_char(dst, out_idx, '/')
          case (int(Z'69')); call push_char(dst, out_idx, '(')
          case (int(Z'6A')); call push_char(dst, out_idx, ')')
          case default;      call push_char(dst, out_idx, '?')
        end select
        i = i + 2

      ! Prefixo Shift-JIS 0x82 (numeros e letras A-Z / a-z full-width)
      else if (b1 == int(Z'82') .and. i < len(src)) then
        b2 = iachar(src(i+1:i+1))
        if (b2 >= int(Z'4F') .and. b2 <= int(Z'58')) then
          ! Digitos '0'..'9' (0x824F -> 0x30)
          call push_char(dst, out_idx, achar(b2 - int(Z'1F')))
        else if (b2 >= int(Z'60') .and. b2 <= int(Z'79')) then
          ! Maiusculas 'A'..'Z' (0x8260 -> 0x41)
          call push_char(dst, out_idx, achar(b2 - int(Z'1F')))
        else if (b2 >= int(Z'81') .and. b2 <= int(Z'9A')) then
          ! Minusculas 'a'..'z' (0x8281 -> 0x61)
          call push_char(dst, out_idx, achar(b2 - int(Z'20')))
        else
          call push_char(dst, out_idx, '?')
        end if
        i = i + 2

      ! ASCII padrao de 1 byte
      else if (b1 >= 32 .and. b1 <= 126) then
        call push_char(dst, out_idx, achar(b1))
        i = i + 1
      else
        i = i + 1
      end if
    end do
  end subroutine decode_sjis_title

  subroutine push_char(dst, idx, ch)
    character(len=*), intent(inout) :: dst
    integer, intent(inout) :: idx
    character(len=1), intent(in) :: ch
    if (idx <= len(dst)) then
      dst(idx:idx) = ch
      idx = idx + 1
    end if
  end subroutine push_char

  subroutine sanitize_ascii(src, dst)
    character(len=*), intent(in) :: src
    character(len=*), intent(out) :: dst
    integer :: i, code, out_idx
    dst = ""
    out_idx = 1
    do i = 1, len(src)
      code = iachar(src(i:i))
      if (code == 0) exit
      if (code >= 32 .and. code <= 126) then
        if (out_idx <= len(dst)) then
          dst(out_idx:out_idx) = src(i:i)
          out_idx = out_idx + 1
        end if
      end if
    end do
  end subroutine sanitize_ascii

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
