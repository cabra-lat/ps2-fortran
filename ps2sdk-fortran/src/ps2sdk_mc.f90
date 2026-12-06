module ps2sdk_mc
  use, intrinsic :: iso_c_binding
  use ps2sdk_runtime
  implicit none

  integer(c_int), parameter :: MC_WAIT        = 0_c_int
  integer(c_int), parameter :: MC_NOWAIT      = 1_c_int
  integer(c_int), parameter :: MC_TYPE_MC     = 0_c_int
  integer(c_int), parameter :: MC_TYPE_XMC    = 1_c_int

  integer(c_int), parameter :: MC_TYPE_NONE   = 0_c_int
  integer(c_int), parameter :: MC_TYPE_PSX    = 1_c_int
  integer(c_int), parameter :: MC_TYPE_PS2    = 2_c_int
  integer(c_int), parameter :: MC_TYPE_POCKET = 3_c_int

  integer(c_int), parameter :: MC_FORMATTED   = 1_c_int
  integer(c_int), parameter :: MC_UNFORMATTED = 0_c_int

  integer(c_int32_t), parameter :: MC_ATTR_READABLE   = int(z'0001', c_int32_t)
  integer(c_int32_t), parameter :: MC_ATTR_WRITEABLE  = int(z'0002', c_int32_t)
  integer(c_int32_t), parameter :: MC_ATTR_EXECUTABLE = int(z'0004', c_int32_t)
  integer(c_int32_t), parameter :: MC_ATTR_PROTECTED  = int(z'0008', c_int32_t)
  integer(c_int32_t), parameter :: MC_ATTR_FILE       = int(z'0010', c_int32_t)
  integer(c_int32_t), parameter :: MC_ATTR_SUBDIR     = int(z'0020', c_int32_t)

  type, bind(C) :: ps2_mc_entry_c_t
    integer(c_int32_t) :: size_bytes
    integer(c_int32_t) :: attr
    character(kind=c_char) :: name(32)
  end type ps2_mc_entry_c_t

  type :: ps2_mc_info_t
    integer(c_int) :: sync_rc = -1_c_int
    integer(c_int) :: card_type = MC_TYPE_NONE
    integer(c_int) :: free_kb = 0_c_int
    integer(c_int) :: formatted = 0_c_int
  end type ps2_mc_info_t

  type :: ps2_mc_entry_t
    character(len=32) :: name = ""
    integer :: size_bytes = 0
    integer :: attr = 0
    logical :: is_dir = .false.
  end type ps2_mc_entry_t

  public

  interface
    function mcInit(mctype) bind(C, name="mcInit")
      import :: c_int
      integer(c_int), value :: mctype
      integer(c_int) :: mcInit
    end function

    function mcReset() bind(C, name="mcReset")
      import :: c_int
      integer(c_int) :: mcReset
    end function

    function mcSync(mode, cmd, result) bind(C, name="mcSync")
      import :: c_int, c_ptr
      integer(c_int), value :: mode
      type(c_ptr), value :: cmd
      integer(c_int), intent(out) :: result
      integer(c_int) :: mcSync
    end function

    function mcGetInfo(port, slot, mtype, free_clusters, format) &
        bind(C, name="mcGetInfo")
      import :: c_int
      integer(c_int), value :: port, slot
      integer(c_int), intent(out) :: mtype, free_clusters, format
      integer(c_int) :: mcGetInfo
    end function

    function mcClose(fd) bind(C, name="mcClose")
      import :: c_int
      integer(c_int), value :: fd
      integer(c_int) :: mcClose
    end function

    function mcSeek(fd, offset, origin) bind(C, name="mcSeek")
      import :: c_int
      integer(c_int), value :: fd, offset, origin
      integer(c_int) :: mcSeek
    end function

    function mcRead(fd, buffer, size) bind(C, name="mcRead")
      import :: c_int, c_ptr
      integer(c_int), value :: fd, size
      type(c_ptr), value :: buffer
      integer(c_int) :: mcRead
    end function

    function mcWrite(fd, buffer, size) bind(C, name="mcWrite")
      import :: c_int, c_ptr
      integer(c_int), value :: fd, size
      type(c_ptr), value :: buffer
      integer(c_int) :: mcWrite
    end function

    function mcFlush(fd) bind(C, name="mcFlush")
      import :: c_int
      integer(c_int), value :: fd
      integer(c_int) :: mcFlush
    end function

    function mcFormat(port, slot) bind(C, name="mcFormat")
      import :: c_int
      integer(c_int), value :: port, slot
      integer(c_int) :: mcFormat
    end function

    ! C ABI bridges holding 64-byte aligned DMA buffers (ps2sdk_mc_c.c)
    function ps2_mc_get_info_sync(port, slot, out_type, out_free, out_fmt) &
        bind(C, name="ps2_mc_get_info_sync")
      import :: c_int
      integer(c_int), value :: port, slot
      integer(c_int), intent(out) :: out_type, out_free, out_fmt
      integer(c_int) :: ps2_mc_get_info_sync
    end function
  end interface

  interface mcChdir
    module procedure mc_chdir_f
    module procedure mc_chdir_ptr
  end interface

  interface ps2_mc_read
    module procedure ps2_mc_read_bytes
    module procedure ps2_mc_read_str
    module procedure ps2_mc_read_ptr
  end interface

  interface ps2_mc_write
    module procedure ps2_mc_write_bytes
    module procedure ps2_mc_write_str
    module procedure ps2_mc_write_ptr
  end interface

contains

  integer function mc_sync_wait(rc) result(res)
    integer(c_int), intent(in) :: rc
    integer(c_int) :: dummy, sync_ret
    if (rc < 0_c_int) then
      res = int(rc)
      return
    end if
    sync_ret = -1_c_int
    dummy = mcSync(MC_WAIT, c_null_ptr, sync_ret)
    res = int(sync_ret)
  end function mc_sync_wait

  integer(c_int) function mcOpen(port, slot, name, mode) result(rc)
    use ps2sdk_c_abi, only: c_mcOpen
    integer, intent(in) :: port, slot, mode
    character(len=*), intent(in) :: name
    rc = c_mcOpen(int(port, c_int), int(slot, c_int), ps2_cstr(name), int(mode, c_int))
  end function mcOpen

  integer(c_int) function mcMkDir(port, slot, name) result(rc)
    use ps2sdk_c_abi, only: c_mcMkDir
    integer, intent(in) :: port, slot
    character(len=*), intent(in) :: name
    rc = c_mcMkDir(int(port, c_int), int(slot, c_int), ps2_cstr(name))
  end function mcMkDir

  integer(c_int) function mc_chdir_f(port, slot, newDir, currentDir) result(rc)
    use ps2sdk_c_abi, only: c_mcChdir
    integer, intent(in) :: port, slot
    character(len=*), intent(in) :: newDir
    character(len=*), intent(out), optional :: currentDir
    character(kind=c_char), target :: cur_buf(1024)
    integer :: sync_rc
    if (present(currentDir)) then
      cur_buf = c_null_char
      rc = c_mcChdir(int(port, c_int), int(slot, c_int), ps2_cstr(newDir), c_loc(cur_buf(1)))
      if (rc >= 0_c_int) then
        sync_rc = mc_sync_wait(rc)
        rc = int(sync_rc, c_int)
        if (sync_rc >= 0) then
          call ps2_from_cstr(cur_buf, currentDir)
        else
          currentDir = ""
        end if
      else
        currentDir = ""
      end if
    else
      rc = c_mcChdir(int(port, c_int), int(slot, c_int), ps2_cstr(newDir), c_null_ptr)
    end if
  end function mc_chdir_f

  integer(c_int) function mc_chdir_ptr(port, slot, newDir, currentDir) result(rc)
    use ps2sdk_c_abi, only: c_mcChdir
    integer, intent(in) :: port, slot
    character(len=*), intent(in) :: newDir
    type(c_ptr), intent(in) :: currentDir
    rc = c_mcChdir(int(port, c_int), int(slot, c_int), ps2_cstr(newDir), currentDir)
  end function mc_chdir_ptr

  integer(c_int) function mcDelete(port, slot, name) result(rc)
    use ps2sdk_c_abi, only: c_mcDelete
    integer, intent(in) :: port, slot
    character(len=*), intent(in) :: name
    rc = c_mcDelete(int(port, c_int), int(slot, c_int), ps2_cstr(name))
  end function mcDelete

  integer(c_int) function mcGetEntSpace(port, slot, path) result(rc)
    use ps2sdk_c_abi, only: c_mcGetEntSpace
    integer, intent(in) :: port, slot
    character(len=*), intent(in) :: path
    rc = c_mcGetEntSpace(int(port, c_int), int(slot, c_int), ps2_cstr(path))
  end function mcGetEntSpace

  integer(c_int) function mcRename(port, slot, oldName, newName) result(rc)
    use ps2sdk_c_abi, only: c_mcRename
    integer, intent(in) :: port, slot
    character(len=*), intent(in) :: oldName, newName
    rc = c_mcRename(int(port, c_int), int(slot, c_int), ps2_cstr(oldName), ps2_cstr(newName))
  end function mcRename

  integer(c_int) function ps2_mc_list_dir(port, slot, path, max_ent, out_entries, out_count) result(rc)
    use ps2sdk_c_abi, only: c_ps2_mc_list_dir
    integer, intent(in) :: port, slot, max_ent
    character(len=*), intent(in) :: path
    type(ps2_mc_entry_c_t), target, intent(out) :: out_entries(*)
    integer(c_int), intent(out) :: out_count
    rc = c_ps2_mc_list_dir(int(port, c_int), int(slot, c_int), ps2_cstr(path), &
                           int(max_ent, c_int), c_loc(out_entries(1)), out_count)
  end function ps2_mc_list_dir

  subroutine ps2_mc_open(port, path, mode, fd, slot, status)
    integer, intent(in) :: port, mode
    character(len=*), intent(in) :: path
    integer, intent(out) :: fd
    integer, intent(in), optional :: slot
    integer, intent(out), optional :: status
    integer :: s, res
    s = 0
    if (present(slot)) s = slot
    res = mc_sync_wait(mcOpen(port, s, path, mode))
    fd = merge(res, -1, res >= 0)
    if (present(status)) status = res
  end subroutine ps2_mc_open

  subroutine ps2_mc_close(fd, status)
    integer, intent(in) :: fd
    integer, intent(out), optional :: status
    integer :: res
    res = mc_sync_wait(mcClose(int(fd, c_int)))
    if (present(status)) status = res
  end subroutine ps2_mc_close

  subroutine ps2_mc_read_ptr(fd, buf_ptr, size_bytes, bytes_read, status)
    integer, intent(in) :: fd, size_bytes
    type(c_ptr), intent(in) :: buf_ptr
    integer, intent(out), optional :: bytes_read, status
    integer :: res
    res = mc_sync_wait(mcRead(int(fd, c_int), buf_ptr, int(size_bytes, c_int)))
    if (present(bytes_read)) bytes_read = max(0, res)
    if (present(status)) status = res
  end subroutine ps2_mc_read_ptr

  subroutine ps2_mc_read_bytes(fd, buf, bytes_read, status)
    integer, intent(in) :: fd
    integer(c_int8_t), contiguous, target, intent(out) :: buf(:)
    integer, intent(out), optional :: bytes_read, status
    integer :: res
    if (size(buf) <= 0) then
      res = 0
    else
      res = mc_sync_wait(mcRead(int(fd, c_int), c_loc(buf(1)), int(size(buf), c_int)))
    end if
    if (present(bytes_read)) bytes_read = max(0, res)
    if (present(status)) status = res
  end subroutine ps2_mc_read_bytes

  subroutine ps2_mc_read_str(fd, str, bytes_read, status)
    integer, intent(in) :: fd
    character(len=*), intent(out) :: str
    integer, intent(out), optional :: bytes_read, status
    character(kind=c_char), target :: buf(1024)
    integer :: want, pos, chunk, got, total, i, res
    str = ""
    want = len(str)
    pos = 1
    total = 0
    res = 0
    do while (pos <= want)
      chunk = min(1024, want - pos + 1)
      got = mc_sync_wait(mcRead(int(fd, c_int), c_loc(buf(1)), int(chunk, c_int)))
      if (got < 0) then
        res = got
        exit
      end if
      if (got == 0) exit
      do i = 1, got
        str(pos + i - 1:pos + i - 1) = buf(i)
      end do
      total = total + got
      pos = pos + got
      res = total
      if (got < chunk) exit
    end do
    if (present(bytes_read)) bytes_read = total
    if (present(status)) status = res
  end subroutine ps2_mc_read_str

  subroutine ps2_mc_write_ptr(fd, buf_ptr, size_bytes, bytes_written, status)
    integer, intent(in) :: fd, size_bytes
    type(c_ptr), intent(in) :: buf_ptr
    integer, intent(out), optional :: bytes_written, status
    integer :: res
    res = mc_sync_wait(mcWrite(int(fd, c_int), buf_ptr, int(size_bytes, c_int)))
    if (present(bytes_written)) bytes_written = max(0, res)
    if (present(status)) status = res
  end subroutine ps2_mc_write_ptr

  subroutine ps2_mc_write_bytes(fd, buf, bytes_written, status)
    integer, intent(in) :: fd
    integer(c_int8_t), contiguous, target, intent(in) :: buf(:)
    integer, intent(out), optional :: bytes_written, status
    integer :: res
    if (size(buf) <= 0) then
      res = 0
    else
      res = mc_sync_wait(mcWrite(int(fd, c_int), c_loc(buf(1)), int(size(buf), c_int)))
    end if
    if (present(bytes_written)) bytes_written = max(0, res)
    if (present(status)) status = res
  end subroutine ps2_mc_write_bytes

  subroutine ps2_mc_write_str(fd, str, bytes_written, status)
    integer, intent(in) :: fd
    character(len=*), intent(in) :: str
    integer, intent(out), optional :: bytes_written, status
    character(kind=c_char), target :: buf(1024)
    integer :: want, pos, chunk, got, total, i, res
    want = len(str)
    pos = 1
    total = 0
    res = 0
    do while (pos <= want)
      chunk = min(1024, want - pos + 1)
      do i = 1, chunk
        buf(i) = str(pos + i - 1:pos + i - 1)
      end do
      got = mc_sync_wait(mcWrite(int(fd, c_int), c_loc(buf(1)), int(chunk, c_int)))
      if (got < 0) then
        res = got
        exit
      end if
      total = total + got
      pos = pos + got
      res = total
      if (got < chunk) exit
    end do
    if (present(bytes_written)) bytes_written = total
    if (present(status)) status = res
  end subroutine ps2_mc_write_str

  subroutine ps2_mc_seek(fd, offset, origin, pos, status)
    integer, intent(in) :: fd, offset, origin
    integer, intent(out), optional :: pos, status
    integer :: res
    res = mc_sync_wait(mcSeek(int(fd, c_int), int(offset, c_int), int(origin, c_int)))
    if (present(pos)) pos = max(0, res)
    if (present(status)) status = res
  end subroutine ps2_mc_seek

  subroutine ps2_mc_flush(fd, status)
    integer, intent(in) :: fd
    integer, intent(out), optional :: status
    integer :: res
    res = mc_sync_wait(mcFlush(int(fd, c_int)))
    if (present(status)) status = res
  end subroutine ps2_mc_flush

  subroutine ps2_mc_mkdir(port, path, slot, status)
    integer, intent(in) :: port
    character(len=*), intent(in) :: path
    integer, intent(in), optional :: slot
    integer, intent(out), optional :: status
    integer :: s, res
    s = 0
    if (present(slot)) s = slot
    res = mc_sync_wait(mcMkDir(port, s, path))
    if (present(status)) status = res
  end subroutine ps2_mc_mkdir

  subroutine ps2_mc_chdir(port, new_dir, current_dir, slot, status)
    integer, intent(in) :: port
    character(len=*), intent(in) :: new_dir
    character(len=*), intent(out), optional :: current_dir
    integer, intent(in), optional :: slot
    integer, intent(out), optional :: status
    integer :: s, res
    s = 0
    if (present(slot)) s = slot
    if (present(current_dir)) then
      res = int(mc_chdir_f(port, s, new_dir, current_dir))
    else
      res = mc_sync_wait(mc_chdir_f(port, s, new_dir))
    end if
    if (present(status)) status = res
  end subroutine ps2_mc_chdir

  subroutine ps2_mc_delete(port, path, slot, status)
    integer, intent(in) :: port
    character(len=*), intent(in) :: path
    integer, intent(in), optional :: slot
    integer, intent(out), optional :: status
    integer :: s, res
    s = 0
    if (present(slot)) s = slot
    res = mc_sync_wait(mcDelete(port, s, path))
    if (present(status)) status = res
  end subroutine ps2_mc_delete

  subroutine ps2_mc_rename(port, old_path, new_path, slot, status)
    integer, intent(in) :: port
    character(len=*), intent(in) :: old_path, new_path
    integer, intent(in), optional :: slot
    integer, intent(out), optional :: status
    integer :: s, res
    s = 0
    if (present(slot)) s = slot
    res = mc_sync_wait(mcRename(port, s, old_path, new_path))
    if (present(status)) status = res
  end subroutine ps2_mc_rename

  subroutine ps2_mc_format(port, slot, status)
    integer, intent(in) :: port
    integer, intent(in), optional :: slot
    integer, intent(out), optional :: status
    integer :: s, res
    s = 0
    if (present(slot)) s = slot
    res = mc_sync_wait(mcFormat(int(port, c_int), int(s, c_int)))
    if (present(status)) status = res
  end subroutine ps2_mc_format

  subroutine ps2_mc_probe(port, info, slot)
    integer, intent(in) :: port
    type(ps2_mc_info_t), intent(out) :: info
    integer, intent(in), optional :: slot
    integer(c_int) :: s
    s = 0_c_int
    if (present(slot)) s = int(slot, c_int)
    info%sync_rc = ps2_mc_get_info_sync(int(port, c_int), s, info%card_type, &
                                        info%free_kb, info%formatted)
  end subroutine ps2_mc_probe

  subroutine ps2_mc_dir(port, pattern, entries, count, sync_rc, slot)
    integer, intent(in) :: port
    character(len=*), intent(in) :: pattern
    type(ps2_mc_entry_t), intent(out) :: entries(:)
    integer, intent(out) :: count
    integer, intent(out), optional :: sync_rc
    integer, intent(in), optional :: slot

    type(ps2_mc_entry_c_t) :: raw(64)
    integer(c_int) :: s, max_ent, n_out, rc
    integer :: i

    s = 0_c_int
    if (present(slot)) s = int(slot, c_int)
    max_ent = int(min(size(entries), 64), c_int)
    rc = ps2_mc_list_dir(port, int(s), pattern, int(max_ent), raw, n_out)
    count = int(n_out)
    do i = 1, count
      call ps2_from_cstr(raw(i)%name, entries(i)%name)
      entries(i)%size_bytes = int(raw(i)%size_bytes)
      entries(i)%attr = int(raw(i)%attr)
      entries(i)%is_dir = (iand(raw(i)%attr, MC_ATTR_SUBDIR) /= 0_c_int32_t)
    end do
    if (present(sync_rc)) sync_rc = int(rc)
  end subroutine ps2_mc_dir

end module ps2sdk_mc
