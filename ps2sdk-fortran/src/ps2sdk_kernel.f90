module ps2sdk_kernel
  use, intrinsic :: iso_c_binding
  use ps2sdk_runtime
  implicit none

  ! Cache operations for FlushCache / EnableCache / DisableCache
  integer(c_int32_t), parameter :: WRITEBACK_DCACHE      = 0_c_int32_t
  integer(c_int32_t), parameter :: INVALIDATE_DCACHE     = 1_c_int32_t
  integer(c_int32_t), parameter :: INVALIDATE_ICACHE     = 2_c_int32_t
  integer(c_int32_t), parameter :: CPU_DATA_CACHE        = 1_c_int32_t
  integer(c_int32_t), parameter :: CPU_INSTRUCTION_CACHE = 2_c_int32_t

  ! EE thread status flags
  integer(c_int), parameter :: THS_RUN         = 1_c_int
  integer(c_int), parameter :: THS_READY       = 2_c_int
  integer(c_int), parameter :: THS_WAIT        = 4_c_int
  integer(c_int), parameter :: THS_SUSPEND     = 8_c_int
  integer(c_int), parameter :: THS_WAITSUSPEND = 12_c_int
  integer(c_int), parameter :: THS_DORMANT     = 16_c_int

  ! Low-level PS2SDK fileio open / seek modes (io_common.h)
  integer(c_int), parameter :: FIO_O_RDONLY = 1_c_int
  integer(c_int), parameter :: FIO_O_WRONLY = 2_c_int
  integer(c_int), parameter :: FIO_O_RDWR   = 3_c_int
  integer(c_int), parameter :: FIO_O_NBLOCK = int(z'0010', c_int)
  integer(c_int), parameter :: FIO_O_APPEND = int(z'0100', c_int)
  integer(c_int), parameter :: FIO_O_CREAT  = int(z'0200', c_int)
  integer(c_int), parameter :: FIO_O_TRUNC  = int(z'0400', c_int)
  integer(c_int), parameter :: FIO_O_EXCL   = int(z'0800', c_int)
  integer(c_int), parameter :: FIO_O_NOWAIT = int(z'8000', c_int)
  integer(c_int), parameter :: FIO_SEEK_SET = 0_c_int
  integer(c_int), parameter :: FIO_SEEK_CUR = 1_c_int
  integer(c_int), parameter :: FIO_SEEK_END = 2_c_int
  integer(c_int), parameter :: FIO_WAIT     = 0_c_int
  integer(c_int), parameter :: FIO_NOWAIT   = 1_c_int

  type, bind(C) :: ee_sema_t
    integer(c_int) :: count
    integer(c_int) :: max_count
    integer(c_int) :: init_count
    integer(c_int) :: wait_threads
    integer(c_int32_t) :: attr
    integer(c_int32_t) :: option
  end type ee_sema_t

  type, bind(C) :: ee_thread_t
    integer(c_int) :: status
    type(c_funptr) :: func
    type(c_ptr) :: stack
    integer(c_int) :: stack_size
    type(c_ptr) :: gp_reg
    integer(c_int) :: initial_priority
    integer(c_int) :: current_priority
    integer(c_int32_t) :: attr
    integer(c_int32_t) :: option
  end type ee_thread_t

  logical, save, private :: s_iop_sio_loaded = .false.

  public

  interface
    ! Kernel thread / cache / sync primitives
    subroutine FlushCache(operation) bind(C, name="FlushCache")
      import :: c_int32_t
      integer(c_int32_t), value :: operation
    end subroutine

    subroutine iFlushCache(operation) bind(C, name="iFlushCache")
      import :: c_int32_t
      integer(c_int32_t), value :: operation
    end subroutine

    function EnableCache(cache) bind(C, name="EnableCache")
      import :: c_int32_t
      integer(c_int32_t), value :: cache
      integer(c_int32_t) :: EnableCache
    end function

    function DisableCache(cache) bind(C, name="DisableCache")
      import :: c_int32_t
      integer(c_int32_t), value :: cache
      integer(c_int32_t) :: DisableCache
    end function

    function GetCop0(reg_id) bind(C, name="GetCop0")
      import :: c_int32_t
      integer(c_int32_t), value :: reg_id
      integer(c_int32_t) :: GetCop0
    end function

    function GetThreadId() bind(C, name="GetThreadId")
      import :: c_int32_t
      integer(c_int32_t) :: GetThreadId
    end function

    function SleepThread() bind(C, name="SleepThread")
      import :: c_int32_t
      integer(c_int32_t) :: SleepThread
    end function

    function WakeupThread(thread_id) bind(C, name="WakeupThread")
      import :: c_int32_t
      integer(c_int32_t), value :: thread_id
      integer(c_int32_t) :: WakeupThread
    end function

    function RotateThreadReadyQueue(priority) bind(C, name="RotateThreadReadyQueue")
      import :: c_int32_t
      integer(c_int32_t), value :: priority
      integer(c_int32_t) :: RotateThreadReadyQueue
    end function

    function DelayThread(microsec) bind(C, name="DelayThread")
      import :: c_int32_t
      integer(c_int32_t), value :: microsec
      integer(c_int32_t) :: DelayThread
    end function

    function CreateThread(thread) bind(C, name="CreateThread")
      import :: ee_thread_t, c_int32_t
      type(ee_thread_t), intent(inout) :: thread
      integer(c_int32_t) :: CreateThread
    end function

    function DeleteThread(thread_id) bind(C, name="DeleteThread")
      import :: c_int32_t
      integer(c_int32_t), value :: thread_id
      integer(c_int32_t) :: DeleteThread
    end function

    function StartThread(thread_id, args) bind(C, name="StartThread")
      import :: c_int32_t, c_ptr
      integer(c_int32_t), value :: thread_id
      type(c_ptr), value :: args
      integer(c_int32_t) :: StartThread
    end function

    subroutine ExitThread() bind(C, name="ExitThread")
    end subroutine

    subroutine ExitDeleteThread() bind(C, name="ExitDeleteThread")
    end subroutine

    function CreateSema(sema) bind(C, name="CreateSema")
      import :: ee_sema_t, c_int32_t
      type(ee_sema_t), intent(inout) :: sema
      integer(c_int32_t) :: CreateSema
    end function

    function DeleteSema(sema_id) bind(C, name="DeleteSema")
      import :: c_int32_t
      integer(c_int32_t), value :: sema_id
      integer(c_int32_t) :: DeleteSema
    end function

    function SignalSema(sema_id) bind(C, name="SignalSema")
      import :: c_int32_t
      integer(c_int32_t), value :: sema_id
      integer(c_int32_t) :: SignalSema
    end function

    function WaitSema(sema_id) bind(C, name="WaitSema")
      import :: c_int32_t
      integer(c_int32_t), value :: sema_id
      integer(c_int32_t) :: WaitSema
    end function

    function PollSema(sema_id) bind(C, name="PollSema")
      import :: c_int32_t
      integer(c_int32_t), value :: sema_id
      integer(c_int32_t) :: PollSema
    end function

    function GetTimerSystemTime() bind(C, name="GetTimerSystemTime")
      import :: c_int64_t
      integer(c_int64_t) :: GetTimerSystemTime
    end function

    function StartTimerSystemTime() bind(C, name="StartTimerSystemTime")
      import :: c_int32_t
      integer(c_int32_t) :: StartTimerSystemTime
    end function

    ! SIF RPC / IOP Module Loader / SBV patches
    subroutine sceSifInitRpc(mode) bind(C, name="sceSifInitRpc")
      import :: c_int
      integer(c_int), value :: mode
    end subroutine

    subroutine sceSifExitRpc() bind(C, name="sceSifExitRpc")
    end subroutine

    function SifIopSync() bind(C, name="SifIopSync")
      import :: c_int
      integer(c_int) :: SifIopSync
    end function

    function SifIopIsAlive() bind(C, name="SifIopIsAlive")
      import :: c_int
      integer(c_int) :: SifIopIsAlive
    end function

    function SifLoadFileInit() bind(C, name="SifLoadFileInit")
      import :: c_int
      integer(c_int) :: SifLoadFileInit
    end function

    subroutine SifLoadFileExit() bind(C, name="SifLoadFileExit")
    end subroutine

    function SifLoadModuleBuffer(ptr, size, arg_len, args) &
        bind(C, name="SifLoadModuleBuffer")
      import :: c_ptr, c_int
      type(c_ptr), value :: ptr
      integer(c_int), value :: size, arg_len
      type(c_ptr), value :: args
      integer(c_int) :: SifLoadModuleBuffer
    end function

    function sbv_patch_enable_lmb() bind(C, name="sbv_patch_enable_lmb")
      import :: c_int
      integer(c_int) :: sbv_patch_enable_lmb
    end function

    function sbv_patch_disable_prefix_check() bind(C, name="sbv_patch_disable_prefix_check")
      import :: c_int
      integer(c_int) :: sbv_patch_disable_prefix_check
    end function

    function sbv_patch_fileio() bind(C, name="sbv_patch_fileio")
      import :: c_int
      integer(c_int) :: sbv_patch_fileio
    end function

    function fioClose(fd) bind(C, name="fioClose")
      import :: c_int
      integer(c_int), value :: fd
      integer(c_int) :: fioClose
    end function

    function fioLseek(fd, offset, whence) bind(C, name="fioLseek")
      import :: c_int
      integer(c_int), value :: fd, offset, whence
      integer(c_int) :: fioLseek
    end function
  end interface

  interface SifLoadModule
    module procedure sif_load_module_f
    module procedure sif_load_module_c
  end interface

  interface SifLoadStartModule
    module procedure sif_load_start_module_f
    module procedure sif_load_start_module_c
  end interface

  interface SifExecModuleFile
    module procedure sif_exec_module_file_f
    module procedure sif_exec_module_file_c
  end interface

  interface fioRead
    module procedure fio_read_ptr
    module procedure fio_read_str
    module procedure fio_read_bytes
  end interface

  interface fioWrite
    module procedure fio_write_ptr
    module procedure fio_write_str
    module procedure fio_write_str_n
    module procedure fio_write_bytes
  end interface

  interface ps2_fio_read
    module procedure ps2_fio_read_str_sub
    module procedure ps2_fio_read_bytes_sub
  end interface

  interface ps2_fio_write
    module procedure ps2_fio_write_str_sub
    module procedure ps2_fio_write_bytes_sub
  end interface

contains

  integer(c_int) function SifIopReset(arg, mode) result(rc)
    use ps2sdk_c_abi, only: c_SifIopReset
    character(len=*), intent(in), optional :: arg
    integer, intent(in), optional :: mode
    integer(c_int) :: m
    m = 0_c_int
    if (present(mode)) m = int(mode, c_int)
    if (present(arg)) then
      rc = c_SifIopReset(ps2_cstr(arg), m)
    else
      rc = c_SifIopReset(ps2_cstr(""), m)
    end if
  end function SifIopReset

  integer(c_int) function SifIopReboot(arg) result(rc)
    use ps2sdk_c_abi, only: c_SifIopReboot
    character(len=*), intent(in), optional :: arg
    if (present(arg)) then
      rc = c_SifIopReboot(ps2_cstr(arg))
    else
      rc = c_SifIopReboot(ps2_cstr(""))
    end if
  end function SifIopReboot

  integer(c_int) function sif_load_module_f(path, args) result(mod_id)
    use ps2sdk_c_abi, only: c_SifLoadModule
    character(len=*), intent(in) :: path
    character(len=*), intent(in), optional :: args
    character(len=512, kind=c_char), target :: abuf
    integer :: alen
    if (present(args)) then
      alen = min(len_trim(args), 510)
      if (alen > 0) then
        abuf(1:alen) = args(1:alen)
        abuf(alen+1:alen+1) = c_null_char
        mod_id = c_SifLoadModule(ps2_cstr(path), int(alen + 1, c_int), c_loc(abuf(1:1)))
        return
      end if
    end if
    mod_id = c_SifLoadModule(ps2_cstr(path), 0_c_int, c_null_ptr)
  end function sif_load_module_f

  integer(c_int) function sif_load_module_c(path, arg_len, args) result(mod_id)
    use ps2sdk_c_abi, only: c_SifLoadModule
    character(len=*), intent(in) :: path
    integer(c_int), intent(in) :: arg_len
    type(c_ptr), intent(in) :: args
    mod_id = c_SifLoadModule(ps2_cstr(path), arg_len, args)
  end function sif_load_module_c

  integer(c_int) function sif_load_start_module_f(path, mod_res, args) result(mod_id)
    use ps2sdk_c_abi, only: c_SifLoadStartModule
    character(len=*), intent(in) :: path
    integer(c_int), intent(out) :: mod_res
    character(len=*), intent(in), optional :: args
    character(len=512, kind=c_char), target :: abuf
    integer :: alen
    if (present(args)) then
      alen = min(len_trim(args), 510)
      if (alen > 0) then
        abuf(1:alen) = args(1:alen)
        abuf(alen+1:alen+1) = c_null_char
        mod_id = c_SifLoadStartModule(ps2_cstr(path), int(alen + 1, c_int), c_loc(abuf(1:1)), mod_res)
        return
      end if
    end if
    mod_id = c_SifLoadStartModule(ps2_cstr(path), 0_c_int, c_null_ptr, mod_res)
  end function sif_load_start_module_f

  integer(c_int) function sif_load_start_module_c(path, arg_len, args, mod_res) result(mod_id)
    use ps2sdk_c_abi, only: c_SifLoadStartModule
    character(len=*), intent(in) :: path
    integer(c_int), intent(in) :: arg_len
    type(c_ptr), intent(in) :: args
    integer(c_int), intent(out) :: mod_res
    mod_id = c_SifLoadStartModule(ps2_cstr(path), arg_len, args, mod_res)
  end function sif_load_start_module_c

  integer(c_int) function sif_exec_module_file_f(path, mod_res, args) result(mod_id)
    use ps2sdk_c_abi, only: c_SifExecModuleFile
    character(len=*), intent(in) :: path
    integer(c_int), intent(out) :: mod_res
    character(len=*), intent(in), optional :: args
    character(len=512, kind=c_char), target :: abuf
    integer :: alen
    if (present(args)) then
      alen = min(len_trim(args), 510)
      if (alen > 0) then
        abuf(1:alen) = args(1:alen)
        abuf(alen+1:alen+1) = c_null_char
        mod_id = c_SifExecModuleFile(ps2_cstr(path), int(alen + 1, c_int), c_loc(abuf(1:1)), mod_res)
        return
      end if
    end if
    mod_id = c_SifExecModuleFile(ps2_cstr(path), 0_c_int, c_null_ptr, mod_res)
  end function sif_exec_module_file_f

  integer(c_int) function sif_exec_module_file_c(path, arg_len, args, mod_res) result(mod_id)
    use ps2sdk_c_abi, only: c_SifExecModuleFile
    character(len=*), intent(in) :: path
    integer(c_int), intent(in) :: arg_len
    type(c_ptr), intent(in) :: args
    integer(c_int), intent(out) :: mod_res
    mod_id = c_SifExecModuleFile(ps2_cstr(path), arg_len, args, mod_res)
  end function sif_exec_module_file_c

  integer(c_int) function fioOpen(fname, mode) result(fd)
    use ps2sdk_c_abi, only: c_fioOpen
    character(len=*), intent(in) :: fname
    integer, intent(in) :: mode
    fd = c_fioOpen(ps2_cstr(fname), int(mode, c_int))
  end function fioOpen

  integer(c_int) function fioMkdir(dirname) result(rc)
    use ps2sdk_c_abi, only: c_fioMkdir
    character(len=*), intent(in) :: dirname
    rc = c_fioMkdir(ps2_cstr(dirname))
  end function fioMkdir

  integer(c_int) function fioRemove(name) result(rc)
    use ps2sdk_c_abi, only: c_fioRemove
    character(len=*), intent(in) :: name
    rc = c_fioRemove(ps2_cstr(name))
  end function fioRemove

  integer(c_int) function fio_read_ptr(fd, buff, buff_size) result(rc)
    use ps2sdk_c_abi, only: c_fioRead
    integer, intent(in) :: fd, buff_size
    type(c_ptr), intent(in) :: buff
    rc = c_fioRead(int(fd, c_int), buff, int(buff_size, c_int))
  end function fio_read_ptr

  integer(c_int) function fio_read_bytes(fd, buf) result(rc)
    use ps2sdk_c_abi, only: c_fioRead
    integer, intent(in) :: fd
    integer(c_int8_t), contiguous, target, intent(out) :: buf(:)
    if (size(buf) <= 0) then
      rc = 0_c_int
      return
    end if
    rc = c_fioRead(int(fd, c_int), c_loc(buf(1)), int(size(buf), c_int))
  end function fio_read_bytes

  integer(c_int) function fio_read_str(fd, str) result(nread)
    use ps2sdk_c_abi, only: c_fioRead
    integer, intent(in) :: fd
    character(len=*), intent(out) :: str
    character(kind=c_char), target :: buf(1024)
    integer :: want, pos, chunk, got, i
    str = ""
    want = len(str)
    pos = 1
    nread = 0_c_int
    do while (pos <= want)
      chunk = min(1024, want - pos + 1)
      got = int(c_fioRead(int(fd, c_int), c_loc(buf(1)), int(chunk, c_int)))
      if (got < 0) then
        if (nread == 0_c_int) nread = int(got, c_int)
        return
      end if
      if (got == 0) exit
      do i = 1, got
        str(pos + i - 1:pos + i - 1) = buf(i)
      end do
      nread = nread + int(got, c_int)
      pos = pos + got
      if (got < chunk) exit
    end do
  end function fio_read_str

  integer(c_int) function fio_write_ptr(fd, buff, buff_size) result(rc)
    use ps2sdk_c_abi, only: c_fioWrite
    integer, intent(in) :: fd, buff_size
    type(c_ptr), intent(in) :: buff
    rc = c_fioWrite(int(fd, c_int), buff, int(buff_size, c_int))
  end function fio_write_ptr

  integer(c_int) function fio_write_bytes(fd, buf) result(rc)
    use ps2sdk_c_abi, only: c_fioWrite
    integer, intent(in) :: fd
    integer(c_int8_t), contiguous, target, intent(in) :: buf(:)
    if (size(buf) <= 0) then
      rc = 0_c_int
      return
    end if
    rc = c_fioWrite(int(fd, c_int), c_loc(buf(1)), int(size(buf), c_int))
  end function fio_write_bytes

  integer(c_int) function fio_write_str_n(fd, str, length) result(written)
    use ps2sdk_c_abi, only: c_fioWrite
    integer, intent(in) :: fd, length
    character(len=*), intent(in) :: str
    character(kind=c_char), target :: buf(1024)
    integer :: total, pos, chunk, i, w
    total = max(0, min(length, len(str)))
    pos = 1
    written = 0_c_int
    do while (pos <= total)
      chunk = min(1024, total - pos + 1)
      do i = 1, chunk
        buf(i) = str(pos + i - 1:pos + i - 1)
      end do
      w = int(c_fioWrite(int(fd, c_int), c_loc(buf(1)), int(chunk, c_int)))
      if (w < 0) then
        if (written == 0_c_int) written = int(w, c_int)
        return
      end if
      written = written + int(w, c_int)
      pos = pos + w
      if (w < chunk) exit
    end do
  end function fio_write_str_n

  integer(c_int) function fio_write_str(fd, str) result(written)
    integer, intent(in) :: fd
    character(len=*), intent(in) :: str
    written = fio_write_str_n(fd, str, len(str))
  end function fio_write_str

  integer(c_int) function ps2_fio_open(path, mode, status) result(fd)
    character(len=*), intent(in) :: path
    integer, intent(in) :: mode
    integer, intent(out), optional :: status
    fd = fioOpen(path, mode)
    if (present(status)) status = int(fd)
  end function ps2_fio_open

  subroutine ps2_fio_close(fd, status)
    integer, intent(in) :: fd
    integer, intent(out), optional :: status
    integer(c_int) :: rc
    rc = fioClose(int(fd, c_int))
    if (present(status)) status = int(rc)
  end subroutine ps2_fio_close

  subroutine ps2_fio_read_str_sub(fd, str, bytes_read, status)
    integer, intent(in) :: fd
    character(len=*), intent(out) :: str
    integer, intent(out), optional :: bytes_read, status
    integer(c_int) :: rc
    rc = fio_read_str(fd, str)
    if (present(bytes_read)) bytes_read = max(0, int(rc))
    if (present(status)) status = int(rc)
  end subroutine ps2_fio_read_str_sub

  subroutine ps2_fio_read_bytes_sub(fd, buf, bytes_read, status)
    integer, intent(in) :: fd
    integer(c_int8_t), contiguous, target, intent(out) :: buf(:)
    integer, intent(out), optional :: bytes_read, status
    integer(c_int) :: rc
    rc = fio_read_bytes(fd, buf)
    if (present(bytes_read)) bytes_read = max(0, int(rc))
    if (present(status)) status = int(rc)
  end subroutine ps2_fio_read_bytes_sub

  subroutine ps2_fio_write_str_sub(fd, str, bytes_written, status)
    integer, intent(in) :: fd
    character(len=*), intent(in) :: str
    integer, intent(out), optional :: bytes_written, status
    integer(c_int) :: rc
    rc = fio_write_str(fd, str)
    if (present(bytes_written)) bytes_written = max(0, int(rc))
    if (present(status)) status = int(rc)
  end subroutine ps2_fio_write_str_sub

  subroutine ps2_fio_write_bytes_sub(fd, buf, bytes_written, status)
    integer, intent(in) :: fd
    integer(c_int8_t), contiguous, target, intent(in) :: buf(:)
    integer, intent(out), optional :: bytes_written, status
    integer(c_int) :: rc
    rc = fio_write_bytes(fd, buf)
    if (present(bytes_written)) bytes_written = max(0, int(rc))
    if (present(status)) status = int(rc)
  end subroutine ps2_fio_write_bytes_sub

  subroutine ps2_fio_seek(fd, offset, whence, pos, status)
    integer, intent(in) :: fd, offset, whence
    integer, intent(out), optional :: pos, status
    integer(c_int) :: rc
    rc = fioLseek(int(fd, c_int), int(offset, c_int), int(whence, c_int))
    if (present(pos)) pos = max(0, int(rc))
    if (present(status)) status = int(rc)
  end subroutine ps2_fio_seek

  subroutine ps2_fio_mkdir(path, status)
    character(len=*), intent(in) :: path
    integer, intent(out), optional :: status
    integer(c_int) :: rc
    rc = fioMkdir(path)
    if (present(status)) status = int(rc)
  end subroutine ps2_fio_mkdir

  subroutine ps2_fio_remove(path, status)
    character(len=*), intent(in) :: path
    integer, intent(out), optional :: status
    integer(c_int) :: rc
    rc = fioRemove(path)
    if (present(status)) status = int(rc)
  end subroutine ps2_fio_remove

  integer(c_int) function ps2_iop_load_module(path, args, mod_res) result(mod_id)
    character(len=*), intent(in) :: path
    character(len=*), intent(in), optional :: args
    integer(c_int), intent(out), optional :: mod_res
    integer(c_int) :: tmp_res
    if (present(mod_res)) then
      if (present(args)) then
        mod_id = sif_load_start_module_f(path, mod_res, args)
      else
        mod_id = sif_load_start_module_f(path, mod_res)
      end if
    else if (present(args)) then
      mod_id = sif_load_start_module_f(path, tmp_res, args)
    else
      mod_id = sif_load_module_f(path)
    end if
  end function ps2_iop_load_module

  subroutine ps2_iop_reset(arg, mode, ok)
    character(len=*), intent(in), optional :: arg
    integer, intent(in), optional :: mode
    logical, intent(out), optional :: ok
    integer(c_int) :: rc
    rc = SifIopReset(arg, mode)
    do while (SifIopSync() == 0_c_int)
    end do
    if (present(ok)) ok = (rc /= 0_c_int)
  end subroutine ps2_iop_reset

  subroutine ps2_iop_init_sio(force_reload)
    logical, intent(in), optional :: force_reload
    logical :: do_init
    integer(c_int) :: rc

    do_init = .not. s_iop_sio_loaded
    if (present(force_reload)) then
      if (force_reload) do_init = .true.
    end if
    if (.not. do_init) return

    call sceSifInitRpc(0_c_int)
    if (ps2_iop_load_module("rom0:SIO2MAN") < 0) then
      rc = ps2_iop_load_module("rom0:XSIO2MAN")
    end if
    if (ps2_iop_load_module("rom0:MCMAN") < 0) then
      rc = ps2_iop_load_module("rom0:XMCMAN")
    end if
    if (ps2_iop_load_module("rom0:MCSERV") < 0) then
      rc = ps2_iop_load_module("rom0:XMCSERV")
    end if
    if (ps2_iop_load_module("rom0:PADMAN") < 0) then
      rc = ps2_iop_load_module("rom0:XPADMAN")
    end if
    s_iop_sio_loaded = .true.
  end subroutine ps2_iop_init_sio

  subroutine ps2_wait_t0_ticks(ticks)
    integer(c_int64_t), intent(in) :: ticks
    integer(c_int64_t) :: t0
    integer(c_int32_t) :: dummy
    t0 = ps2_fortran_timer_t0_ticks64()
    do while ((ps2_fortran_timer_t0_ticks64() - t0) < ticks)
      dummy = RotateThreadReadyQueue(0_c_int32_t)
    end do
  end subroutine ps2_wait_t0_ticks

  subroutine ps2_wait_ms(ms)
    integer, intent(in) :: ms
    integer(c_int64_t) :: ticks
    if (ms <= 0) return
    ticks = (int(ms, c_int64_t) * int(ps2_fortran_timer_t0_rate_hz(), c_int64_t)) / 1000_c_int64_t
    call ps2_wait_t0_ticks(ticks)
  end subroutine ps2_wait_ms

end module ps2sdk_kernel
