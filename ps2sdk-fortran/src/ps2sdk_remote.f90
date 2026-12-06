module ps2sdk_remote
  use, intrinsic :: iso_c_binding
  implicit none
  private

  public :: ps2_remote_init, ps2_remote_poll, ps2_remote_set_state, ps2_remote_pop_cmd
  public :: ps2_remote_apply_pad, ps2_remote_quit_requested, ps2_remote_is_active
  public :: ps2_remote_is_host_boot, ps2_remote_shutdown

  logical, save :: s_host_boot = .false.
  logical, save :: s_host_poll = .false.

  interface
    subroutine ps2_remote_c_init(udp_port, host_boot, host_poll, ip_str) bind(C, name="ps2_remote_c_init")
      import :: c_int32_t, c_char
      integer(c_int32_t),     value      :: udp_port, host_boot, host_poll
      character(kind=c_char), intent(in) :: ip_str(*)
    end subroutine

    subroutine ps2_remote_c_enqueue(line, len_s) bind(C, name="ps2_remote_c_enqueue")
      import :: c_char, c_int32_t
      character(kind=c_char), intent(in) :: line(*)
      integer(c_int32_t),     value      :: len_s
    end subroutine

    subroutine ps2_remote_c_poll() bind(C, name="ps2_remote_c_poll")
    end subroutine

    subroutine ps2_remote_c_set_state(state_str, len_s) bind(C, name="ps2_remote_c_set_state")
      import :: c_char, c_int32_t
      character(kind=c_char), intent(in) :: state_str(*)
      integer(c_int32_t),     value      :: len_s
    end subroutine

    function ps2_remote_c_pop_cmd(out_buf, cap) bind(C, name="ps2_remote_c_pop_cmd") result(n_len)
      import :: c_char, c_int32_t
      character(kind=c_char), intent(out) :: out_buf(*)
      integer(c_int32_t),     value       :: cap
      integer(c_int32_t)                  :: n_len
    end function

    function ps2_remote_c_apply_pad(port, buttons, lx, ly, rx, ry) bind(C, name="ps2_remote_c_apply_pad") result(active)
      import :: c_int32_t
      integer(c_int32_t), value         :: port
      integer(c_int32_t), intent(inout) :: buttons, lx, ly, rx, ry
      integer(c_int32_t)                :: active
    end function

    function ps2_remote_c_quit_flag() bind(C, name="ps2_remote_c_quit_flag") result(q)
      import :: c_int32_t
      integer(c_int32_t) :: q
    end function

    function ps2_remote_c_is_active() bind(C, name="ps2_remote_c_is_active") result(act)
      import :: c_int32_t
      integer(c_int32_t) :: act
    end function

    subroutine ps2_remote_c_shutdown() bind(C, name="ps2_remote_c_shutdown")
    end subroutine
  end interface

contains

  subroutine ps2_remote_init(udp_port, enable_host_poll, ip_addr)
    integer,          intent(in), optional :: udp_port
    logical,          intent(in), optional :: enable_host_poll
    character(len=*), intent(in), optional :: ip_addr
    integer :: uport, argc, i, alen
    integer(c_int32_t) :: hb, hp
    character(len=128) :: arg0, argi
    character(kind=c_char) :: ip_c(32)
    character(len=32) :: ip_s

    uport = 5555
    if (present(udp_port)) uport = udp_port
    ip_s = "192.168.2.2"
    if (present(ip_addr)) ip_s = trim(ip_addr)

    call get_command_argument(0, arg0)
    s_host_boot = (index(arg0, "host:") == 1)
    s_host_poll = .false.
    if (present(enable_host_poll)) s_host_poll = enable_host_poll

    argc = command_argument_count()
    do i = 1, argc
      call get_command_argument(i, argi)
      alen = len_trim(argi)
      if (alen > 0) then
        if (trim(argi) == "remote") then
          s_host_poll = .true.
        end if
      end if
    end do

    hb = merge(1_c_int32_t, 0_c_int32_t, s_host_boot)
    hp = merge(1_c_int32_t, 0_c_int32_t, s_host_poll)
    alen = min(31, len_trim(ip_s))
    do i = 1, alen
      ip_c(i) = ip_s(i:i)
    end do
    ip_c(alen + 1) = c_null_char
    call ps2_remote_c_init(int(uport, c_int32_t), hb, hp, ip_c)

    do i = 1, argc
      call get_command_argument(i, argi)
      alen = len_trim(argi)
      if (alen <= 0) cycle
      if (trim(argi) == "remote") then
        cycle
      else if (trim(argi) == "bench" .or. trim(argi) == "autotest") then
        call enqueue_fortran_str("BENCH")
        call enqueue_fortran_str("QUIT")
      else if (trim(argi) == "filmstrip") then
        call enqueue_fortran_str("FILMSTRIP")
        call enqueue_fortran_str("QUIT")
      else
        call enqueue_fortran_str(trim(argi))
      end if
    end do
  end subroutine ps2_remote_init

  subroutine enqueue_fortran_str(str)
    character(len=*), intent(in) :: str
    character(kind=c_char) :: buf(128)
    integer :: n, k
    n = min(127, len_trim(str))
    if (n <= 0) return
    do k = 1, n
      buf(k) = str(k:k)
    end do
    call ps2_remote_c_enqueue(buf, int(n, c_int32_t))
  end subroutine enqueue_fortran_str

  subroutine ps2_remote_poll()
    call ps2_remote_c_poll()
  end subroutine ps2_remote_poll

  subroutine ps2_remote_set_state(state_str)
    character(len=*), intent(in) :: state_str
    character(kind=c_char) :: buf(256)
    integer :: n, k
    n = min(255, len_trim(state_str))
    if (n <= 0) return
    do k = 1, n
      buf(k) = state_str(k:k)
    end do
    call ps2_remote_c_set_state(buf, int(n, c_int32_t))
  end subroutine ps2_remote_set_state

  subroutine ps2_remote_pop_cmd(cmd, has_cmd)
    character(len=*), intent(out) :: cmd
    logical,          intent(out) :: has_cmd
    character(kind=c_char) :: buf(128)
    integer(c_int32_t) :: n
    integer :: k, out_cap

    cmd = ""
    n = ps2_remote_c_pop_cmd(buf, 128_c_int32_t)
    has_cmd = (n > 0_c_int32_t)
    if (.not. has_cmd) return
    out_cap = min(int(n), len(cmd))
    do k = 1, out_cap
      cmd(k:k) = buf(k)
    end do
  end subroutine ps2_remote_pop_cmd

  integer(c_int32_t) function ps2_remote_apply_pad(port, buttons, lx, ly, rx, ry) result(active)
    integer(c_int32_t), intent(in)    :: port
    integer(c_int32_t), intent(inout) :: buttons, lx, ly, rx, ry
    active = ps2_remote_c_apply_pad(port, buttons, lx, ly, rx, ry)
  end function ps2_remote_apply_pad

  logical function ps2_remote_quit_requested() result(res)
    res = (ps2_remote_c_quit_flag() /= 0_c_int32_t)
  end function ps2_remote_quit_requested

  logical function ps2_remote_is_active() result(res)
    res = (ps2_remote_c_is_active() /= 0_c_int32_t)
  end function ps2_remote_is_active

  logical function ps2_remote_is_host_boot() result(res)
    res = s_host_boot
  end function ps2_remote_is_host_boot

  subroutine ps2_remote_shutdown()
    call ps2_remote_c_shutdown()
  end subroutine ps2_remote_shutdown

end module ps2sdk_remote
