module ps2sdk_c_abi
  use, intrinsic :: iso_c_binding
  implicit none

  ! Raw C-ABI interfaces wrapped with ergonomic Fortran interfaces in sibling modules.
  ! Kept outside `use ps2sdk` so callers are not exposed to C-string pointer arguments.
  public

  interface
    ! Kernel / SIF / FileIO
    function c_SifIopReset(arg, mode) bind(C, name="SifIopReset")
      import :: c_char, c_int
      character(kind=c_char), intent(in) :: arg(*)
      integer(c_int), value :: mode
      integer(c_int) :: c_SifIopReset
    end function

    function c_SifIopReboot(arg) bind(C, name="SifIopReboot")
      import :: c_char, c_int
      character(kind=c_char), intent(in) :: arg(*)
      integer(c_int) :: c_SifIopReboot
    end function

    function c_SifLoadModule(path, arg_len, args) bind(C, name="SifLoadModule")
      import :: c_char, c_int, c_ptr
      character(kind=c_char), intent(in) :: path(*)
      integer(c_int), value :: arg_len
      type(c_ptr), value :: args
      integer(c_int) :: c_SifLoadModule
    end function

    function c_SifLoadStartModule(path, arg_len, args, mod_res) &
        bind(C, name="SifLoadStartModule")
      import :: c_char, c_int, c_ptr
      character(kind=c_char), intent(in) :: path(*)
      integer(c_int), value :: arg_len
      type(c_ptr), value :: args
      integer(c_int), intent(out) :: mod_res
      integer(c_int) :: c_SifLoadStartModule
    end function

    function c_SifExecModuleFile(path, arg_len, args, mod_res) &
        bind(C, name="SifExecModuleFile")
      import :: c_char, c_int, c_ptr
      character(kind=c_char), intent(in) :: path(*)
      integer(c_int), value :: arg_len
      type(c_ptr), value :: args
      integer(c_int), intent(out) :: mod_res
      integer(c_int) :: c_SifExecModuleFile
    end function

    function c_fioOpen(fname, mode) bind(C, name="fioOpen")
      import :: c_char, c_int
      character(kind=c_char), intent(in) :: fname(*)
      integer(c_int), value :: mode
      integer(c_int) :: c_fioOpen
    end function

    function c_fioRead(fd, buff, buff_size) bind(C, name="fioRead")
      import :: c_int, c_ptr
      integer(c_int), value :: fd, buff_size
      type(c_ptr), value :: buff
      integer(c_int) :: c_fioRead
    end function

    function c_fioWrite(fd, buff, buff_size) bind(C, name="fioWrite")
      import :: c_int, c_ptr
      integer(c_int), value :: fd, buff_size
      type(c_ptr), value :: buff
      integer(c_int) :: c_fioWrite
    end function

    function c_fioMkdir(dirname) bind(C, name="fioMkdir")
      import :: c_char, c_int
      character(kind=c_char), intent(in) :: dirname(*)
      integer(c_int) :: c_fioMkdir
    end function

    function c_fioRemove(name) bind(C, name="fioRemove")
      import :: c_char, c_int
      character(kind=c_char), intent(in) :: name(*)
      integer(c_int) :: c_fioRemove
    end function

    ! Debug / Screenshot
    function c_ps2_screenshot_file(filename, vram_addr, width, height, psm) &
        bind(C, name="ps2_screenshot_file")
      import :: c_char, c_int
      character(kind=c_char), intent(in) :: filename(*)
      integer(c_int), value :: vram_addr, width, height, psm
      integer(c_int) :: c_ps2_screenshot_file
    end function

    function c_ps2_screenshot(temp, vram_addr, x, y, width, height, psm) &
        bind(C, name="ps2_screenshot")
      import :: c_ptr, c_int
      type(c_ptr), value :: temp
      integer(c_int), value :: vram_addr, x, y, width, height, psm
      integer(c_int) :: c_ps2_screenshot
    end function

    subroutine c_ps2_scr_write(buf, length) bind(C, name="ps2_scr_write")
      import :: c_char, c_int
      character(kind=c_char), intent(in) :: buf(*)
      integer(c_int), value :: length
    end subroutine

    subroutine c_ps2_scr_write_at(col, row, buf, length) bind(C, name="ps2_scr_write_at")
      import :: c_char, c_int
      integer(c_int), value :: col, row, length
      character(kind=c_char), intent(in) :: buf(*)
    end subroutine

    subroutine c_ps2_tee_write(buf, length) bind(C, name="ps2_tee_write")
      import :: c_char, c_int
      character(kind=c_char), intent(in) :: buf(*)
      integer(c_int), value :: length
    end subroutine

    ! Memory Card C ABI
    function c_mcOpen(port, slot, name, mode) bind(C, name="mcOpen")
      import :: c_int, c_char
      integer(c_int), value :: port, slot, mode
      character(kind=c_char), intent(in) :: name(*)
      integer(c_int) :: c_mcOpen
    end function

    function c_mcMkDir(port, slot, name) bind(C, name="mcMkDir")
      import :: c_int, c_char
      integer(c_int), value :: port, slot
      character(kind=c_char), intent(in) :: name(*)
      integer(c_int) :: c_mcMkDir
    end function

    function c_mcChdir(port, slot, newDir, currentDir) bind(C, name="mcChdir")
      import :: c_int, c_char, c_ptr
      integer(c_int), value :: port, slot
      character(kind=c_char), intent(in) :: newDir(*)
      type(c_ptr), value :: currentDir
      integer(c_int) :: c_mcChdir
    end function

    function c_mcDelete(port, slot, name) bind(C, name="mcDelete")
      import :: c_int, c_char
      integer(c_int), value :: port, slot
      character(kind=c_char), intent(in) :: name(*)
      integer(c_int) :: c_mcDelete
    end function

    function c_mcGetEntSpace(port, slot, path) bind(C, name="mcGetEntSpace")
      import :: c_int, c_char
      integer(c_int), value :: port, slot
      character(kind=c_char), intent(in) :: path(*)
      integer(c_int) :: c_mcGetEntSpace
    end function

    function c_mcRename(port, slot, oldName, newName) bind(C, name="mcRename")
      import :: c_int, c_char
      integer(c_int), value :: port, slot
      character(kind=c_char), intent(in) :: oldName(*), newName(*)
      integer(c_int) :: c_mcRename
    end function

    function c_ps2_mc_list_dir(port, slot, path, max_ent, out_entries, out_count) &
        bind(C, name="ps2_mc_list_dir")
      import :: c_int, c_char, c_ptr
      integer(c_int), value :: port, slot, max_ent
      character(kind=c_char), intent(in) :: path(*)
      type(c_ptr), value :: out_entries
      integer(c_int), intent(out) :: out_count
      integer(c_int) :: c_ps2_mc_list_dir
    end function

    ! GS Graph
    subroutine c_graph_set_bgcolor(r, g, b) bind(C, name="graph_set_bgcolor")
      import :: c_int8_t
      integer(c_int8_t), value :: r, g, b
    end subroutine
  end interface

end module ps2sdk_c_abi