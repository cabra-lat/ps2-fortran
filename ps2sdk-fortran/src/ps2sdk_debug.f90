module ps2sdk_debug
  use, intrinsic :: iso_c_binding
  use ps2sdk_runtime
  implicit none

  public

  interface
    subroutine init_scr() bind(C, name="init_scr")
    end subroutine

    subroutine scr_clear() bind(C, name="scr_clear")
    end subroutine

    subroutine scr_clearline(y) bind(C, name="scr_clearline")
      import :: c_int
      integer(c_int), value :: y
    end subroutine

    subroutine scr_clearchar(x, y) bind(C, name="scr_clearchar")
      import :: c_int
      integer(c_int), value :: x, y
    end subroutine

    subroutine scr_putchar(x, y, color, ch) bind(C, name="scr_putchar")
      import :: c_int, c_int32_t
      integer(c_int), value :: x, y, ch
      integer(c_int32_t), value :: color
    end subroutine

    subroutine scr_setXY(x, y) bind(C, name="scr_setXY")
      import :: c_int
      integer(c_int), value :: x, y
    end subroutine

    function scr_getX() bind(C, name="scr_getX")
      import :: c_int
      integer(c_int) :: scr_getX
    end function

    function scr_getY() bind(C, name="scr_getY")
      import :: c_int
      integer(c_int) :: scr_getY
    end function

    subroutine scr_setbgcolor(color) bind(C, name="scr_setbgcolor")
      import :: c_int32_t
      integer(c_int32_t), value :: color
    end subroutine

    subroutine scr_setfontcolor(color) bind(C, name="scr_setfontcolor")
      import :: c_int32_t
      integer(c_int32_t), value :: color
    end subroutine

    subroutine scr_setcursorcolor(color) bind(C, name="scr_setcursorcolor")
      import :: c_int32_t
      integer(c_int32_t), value :: color
    end subroutine

    subroutine scr_setCursor(enable) bind(C, name="scr_setCursor")
      import :: c_int
      integer(c_int), value :: enable
    end subroutine

    function scr_getCursor() bind(C, name="scr_getCursor")
      import :: c_int
      integer(c_int) :: scr_getCursor
    end function

    subroutine scr_change_defaultcolor(idx, color) &
        bind(C, name="scr_change_defaultcolor")
      import :: c_int, c_int32_t
      integer(c_int), value :: idx
      integer(c_int32_t), value :: color
    end subroutine

    ! Non-variadic C ABI bridges from ps2sdk_debug_c.c
    subroutine ps2_scr_init_once() bind(C, name="ps2_scr_init_once")
    end subroutine

    subroutine ps2_scr_reinit() bind(C, name="ps2_scr_reinit")
    end subroutine
  end interface

  interface ps2_scr_write
    module procedure ps2_scr_write_str
    module procedure ps2_scr_write_len
  end interface

  interface ps2_scr_write_at
    module procedure ps2_scr_write_at_str
    module procedure ps2_scr_write_at_len
  end interface

  interface ps2_tee_write
    module procedure ps2_tee_write_str
    module procedure ps2_tee_write_len
  end interface

contains

  integer(c_int) function ps2_screenshot_file(filename, vram_addr, width, height, psm) result(rc)
    use ps2sdk_c_abi, only: c_ps2_screenshot
    use ps2sdk_kernel, only: ps2_fio_open, ps2_fio_write, ps2_fio_close, &
                             FIO_O_WRONLY, FIO_O_CREAT, FIO_O_TRUNC, FlushCache, WRITEBACK_DCACHE
    character(len=*), intent(in) :: filename
    integer, intent(in) :: vram_addr, width, height, psm

    integer, parameter :: STRIP_ROWS = 16
    integer, parameter :: PSM_32 = 0, PSM_24 = 1, PSM_16 = 2
    integer :: fd, wrc, y_done, rows, y_vram, r_row, x, upx, bpp_src
    integer :: strip_bytes, row_src_bytes, src_off, dst_off, off64
    integer(c_int) :: s_rc
    integer(c_intptr_t) :: raw_addr, aligned_addr, uc_addr
    type(c_ptr) :: dma_ptr, uc_ptr
    integer(c_int8_t), allocatable, target :: in_raw(:), out_buf(:)
    integer(c_int8_t), pointer :: in_u8(:)
    integer(c_int16_t), pointer :: in_u16(:)
    integer(c_int8_t) :: hdr(18)

    rc = 0_c_int
    if (width <= 0 .or. height <= 0) return

    select case (psm)
      case (PSM_32); bpp_src = 4
      case (PSM_24); bpp_src = 3
      case (PSM_16); bpp_src = 2
      case default;  bpp_src = 4
    end select

    fd = int(ps2_fio_open(filename, int(FIO_O_WRONLY + FIO_O_CREAT + FIO_O_TRUNC)))
    if (fd < 0) return

    hdr = 0_c_int8_t
    hdr(3)  = 2_c_int8_t
    hdr(13) = ps2_u8_to_i8(iand(width, 255))
    hdr(14) = ps2_u8_to_i8(iand(ishft(width, -8), 255))
    hdr(15) = ps2_u8_to_i8(iand(height, 255))
    hdr(16) = ps2_u8_to_i8(iand(ishft(height, -8), 255))
    hdr(17) = 32_c_int8_t
    hdr(18) = 8_c_int8_t
    call ps2_fio_write(fd, hdr, bytes_written=wrc)
    if (wrc /= 18) then
      call ps2_fio_close(fd)
      return
    end if

    rows = min(STRIP_ROWS, height)
    row_src_bytes = width * bpp_src
    strip_bytes = rows * row_src_bytes

    allocate(in_raw(strip_bytes + 64))
    allocate(out_buf(rows * width * 4))

    raw_addr = transfer(c_loc(in_raw(1)), 0_c_intptr_t)
    off64 = 1 + int(mod(64_c_intptr_t - mod(raw_addr, 64_c_intptr_t), 64_c_intptr_t))
    dma_ptr = c_loc(in_raw(off64))
    aligned_addr = transfer(dma_ptr, 0_c_intptr_t)
    uc_addr = ior(aligned_addr, int(z'20000000', c_intptr_t))
    uc_ptr = transfer(uc_addr, c_null_ptr)
    call c_f_pointer(uc_ptr, in_u8, [strip_bytes])
    call c_f_pointer(uc_ptr, in_u16, [strip_bytes / 2])

    call FlushCache(WRITEBACK_DCACHE)

    y_done = 0
    do while (y_done < height)
      rows = min(STRIP_ROWS, height - y_done)
      y_vram = height - y_done - rows
      s_rc = c_ps2_screenshot(dma_ptr, int(vram_addr, c_int), 0_c_int, &
                              int(y_vram, c_int), int(width, c_int), int(rows, c_int), int(psm, c_int))
      if (s_rc == 0_c_int) then
        call ps2_fio_close(fd)
        deallocate(in_raw, out_buf)
        return
      end if

      dst_off = 0
      do r_row = rows - 1, 0, -1
        src_off = r_row * row_src_bytes
        if (psm == PSM_16) then
          src_off = r_row * width
          do x = 1, width
            upx = iand(int(in_u16(src_off + x)), 65535)
            out_buf(dst_off + 1) = ps2_u8_to_i8(iand(ishft(upx, -10), 31) * 8)
            out_buf(dst_off + 2) = ps2_u8_to_i8(iand(ishft(upx, -5), 31) * 8)
            out_buf(dst_off + 3) = ps2_u8_to_i8(iand(upx, 31) * 8)
            out_buf(dst_off + 4) = -1_c_int8_t
            dst_off = dst_off + 4
          end do
        else if (psm == PSM_24) then
          do x = 0, width - 1
            out_buf(dst_off + 1) = in_u8(src_off + x * 3 + 3)
            out_buf(dst_off + 2) = in_u8(src_off + x * 3 + 2)
            out_buf(dst_off + 3) = in_u8(src_off + x * 3 + 1)
            out_buf(dst_off + 4) = -1_c_int8_t
            dst_off = dst_off + 4
          end do
        else
          do x = 0, width - 1
            out_buf(dst_off + 1) = in_u8(src_off + x * 4 + 3)
            out_buf(dst_off + 2) = in_u8(src_off + x * 4 + 2)
            out_buf(dst_off + 3) = in_u8(src_off + x * 4 + 1)
            out_buf(dst_off + 4) = in_u8(src_off + x * 4 + 4)
            dst_off = dst_off + 4
          end do
        end if
      end do

      call ps2_fio_write(fd, out_buf(1:dst_off), bytes_written=wrc)
      if (wrc /= dst_off) then
        call ps2_fio_close(fd)
        deallocate(in_raw, out_buf)
        return
      end if
      y_done = y_done + rows
    end do

    call ps2_fio_close(fd)
    deallocate(in_raw, out_buf)
    rc = 1_c_int
  end function ps2_screenshot_file

  integer(c_int) function ps2_screenshot(temp, vram_addr, x, y, width, height, psm) result(rc)
    use ps2sdk_c_abi, only: c_ps2_screenshot
    type(c_ptr), intent(in) :: temp
    integer, intent(in) :: vram_addr, x, y, width, height, psm
    rc = c_ps2_screenshot(temp, int(vram_addr, c_int), int(x, c_int), int(y, c_int), &
                          int(width, c_int), int(height, c_int), int(psm, c_int))
  end function ps2_screenshot

  pure integer(c_int32_t) function ps2_rgb(r, g, b) result(col)
    integer, intent(in) :: r, g, b
    col = ior(ior(iand(r, 255), ishft(iand(g, 255), 8)), ishft(iand(b, 255), 16))
  end function ps2_rgb

  subroutine ps2_scr_init(bg_rgb, fg_rgb, show_cursor)
    integer(c_int32_t), intent(in), optional :: bg_rgb, fg_rgb
    logical, intent(in), optional :: show_cursor
    call ps2_scr_reinit()
    if (present(bg_rgb)) call scr_setbgcolor(bg_rgb)
    if (present(fg_rgb)) call scr_setfontcolor(fg_rgb)
    if (present(show_cursor)) then
      call scr_setCursor(merge(1_c_int, 0_c_int, show_cursor))
    else
      call scr_setCursor(0_c_int)
    end if
    call scr_clear()
  end subroutine ps2_scr_init

  subroutine emit_str_chunks(msg, append_nl, to_con)
    use ps2sdk_c_abi, only: c_ps2_scr_write, c_ps2_tee_write
    character(len=*), intent(in) :: msg
    logical, intent(in) :: append_nl, to_con
    character(len=512, kind=c_char) :: buf
    integer :: total, pos, chunk
    total = len_trim(msg)
    pos = 1
    do while (pos <= total)
      chunk = min(511, total - pos + 1)
      buf(1:chunk) = msg(pos:pos + chunk - 1)
      pos = pos + chunk
      if (pos > total .and. append_nl) then
        buf(chunk+1:chunk+1) = achar(10)
        chunk = chunk + 1
        if (to_con) then
          call c_ps2_tee_write(buf, int(chunk, c_int))
        else
          call c_ps2_scr_write(buf, int(chunk, c_int))
        end if
        return
      end if
      if (to_con) then
        call c_ps2_tee_write(buf, int(chunk, c_int))
      else
        call c_ps2_scr_write(buf, int(chunk, c_int))
      end if
    end do
    if (append_nl) then
      buf(1:1) = achar(10)
      if (to_con) then
        call c_ps2_tee_write(buf, 1_c_int)
      else
        call c_ps2_scr_write(buf, 1_c_int)
      end if
    end if
  end subroutine emit_str_chunks

  subroutine ps2_scr_write_str(msg)
    character(len=*), intent(in) :: msg
    call emit_str_chunks(msg, append_nl=.false., to_con=.false.)
  end subroutine ps2_scr_write_str

  subroutine ps2_scr_write_len(msg, length)
    use ps2sdk_c_abi, only: c_ps2_scr_write
    character(len=*), intent(in) :: msg
    integer(c_int), intent(in) :: length
    integer :: n
    n = max(0, min(int(length), len(msg)))
    if (n > 0) call c_ps2_scr_write(msg, int(n, c_int))
  end subroutine ps2_scr_write_len

  subroutine ps2_scr_write_at_str(col, row, msg)
    use ps2sdk_c_abi, only: c_ps2_scr_write_at
    integer, intent(in) :: col, row
    character(len=*), intent(in) :: msg
    integer :: n
    n = len_trim(msg)
    if (n > 0) then
      call c_ps2_scr_write_at(int(col, c_int), int(row, c_int), msg, int(n, c_int))
    end if
  end subroutine ps2_scr_write_at_str

  subroutine ps2_scr_write_at_len(col, row, msg, length)
    use ps2sdk_c_abi, only: c_ps2_scr_write_at
    integer, intent(in) :: col, row
    character(len=*), intent(in) :: msg
    integer(c_int), intent(in) :: length
    integer :: n
    n = max(0, min(int(length), len(msg)))
    if (n > 0) then
      call c_ps2_scr_write_at(int(col, c_int), int(row, c_int), msg, int(n, c_int))
    end if
  end subroutine ps2_scr_write_at_len

  subroutine ps2_tee_write_str(msg)
    character(len=*), intent(in) :: msg
    call emit_str_chunks(msg, append_nl=.false., to_con=.true.)
  end subroutine ps2_tee_write_str

  subroutine ps2_tee_write_len(msg, length)
    use ps2sdk_c_abi, only: c_ps2_tee_write
    character(len=*), intent(in) :: msg
    integer(c_int), intent(in) :: length
    integer :: n
    n = max(0, min(int(length), len(msg)))
    if (n > 0) call c_ps2_tee_write(msg, int(n, c_int))
  end subroutine ps2_tee_write_len

  subroutine ps2_scr_line(msg)
    character(len=*), intent(in) :: msg
    call emit_str_chunks(msg, append_nl=.true., to_con=.false.)
  end subroutine ps2_scr_line

  subroutine ps2_scr_print_at(col, row, msg)
    integer, intent(in) :: col, row
    character(len=*), intent(in) :: msg
    call ps2_scr_write_at_str(col, row, msg)
  end subroutine ps2_scr_print_at

  subroutine ps2_con_line(msg)
    character(len=*), intent(in) :: msg
    call emit_str_chunks(msg, append_nl=.true., to_con=.true.)
  end subroutine ps2_con_line

end module ps2sdk_debug
