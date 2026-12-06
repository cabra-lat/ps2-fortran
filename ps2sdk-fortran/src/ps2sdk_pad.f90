module ps2sdk_pad
  use, intrinsic :: iso_c_binding
  use ps2sdk_runtime
  use ps2sdk_remote, only: ps2_remote_apply_pad
  implicit none

  ! Button masks (libpad.h)
  integer(c_int), parameter :: PAD_SELECT   = int(z'0001', c_int)
  integer(c_int), parameter :: PAD_L3       = int(z'0002', c_int)
  integer(c_int), parameter :: PAD_R3       = int(z'0004', c_int)
  integer(c_int), parameter :: PAD_START    = int(z'0008', c_int)
  integer(c_int), parameter :: PAD_UP       = int(z'0010', c_int)
  integer(c_int), parameter :: PAD_RIGHT    = int(z'0020', c_int)
  integer(c_int), parameter :: PAD_DOWN     = int(z'0040', c_int)
  integer(c_int), parameter :: PAD_LEFT     = int(z'0080', c_int)
  integer(c_int), parameter :: PAD_L2       = int(z'0100', c_int)
  integer(c_int), parameter :: PAD_R2       = int(z'0200', c_int)
  integer(c_int), parameter :: PAD_L1       = int(z'0400', c_int)
  integer(c_int), parameter :: PAD_R1       = int(z'0800', c_int)
  integer(c_int), parameter :: PAD_TRIANGLE = int(z'1000', c_int)
  integer(c_int), parameter :: PAD_CIRCLE   = int(z'2000', c_int)
  integer(c_int), parameter :: PAD_CROSS    = int(z'4000', c_int)
  integer(c_int), parameter :: PAD_SQUARE   = int(z'8000', c_int)

  ! Pad states
  integer(c_int), parameter :: PAD_STATE_DISCONN  = 0_c_int
  integer(c_int), parameter :: PAD_STATE_FINDPAD  = 1_c_int
  integer(c_int), parameter :: PAD_STATE_FINDCTP1 = 2_c_int
  integer(c_int), parameter :: PAD_STATE_EXECCMD  = 5_c_int
  integer(c_int), parameter :: PAD_STATE_STABLE   = 6_c_int
  integer(c_int), parameter :: PAD_STATE_ERROR    = 7_c_int

  ! Request states
  integer(c_int), parameter :: PAD_RSTAT_COMPLETE = 0_c_int
  integer(c_int), parameter :: PAD_RSTAT_FAILED   = 1_c_int
  integer(c_int), parameter :: PAD_RSTAT_BUSY     = 2_c_int

  ! Pad types
  integer(c_int), parameter :: PAD_TYPE_NEJICON   = 2_c_int
  integer(c_int), parameter :: PAD_TYPE_KONAMIGUN = 3_c_int
  integer(c_int), parameter :: PAD_TYPE_DIGITAL   = 4_c_int
  integer(c_int), parameter :: PAD_TYPE_ANALOG    = 5_c_int
  integer(c_int), parameter :: PAD_TYPE_NAMCOGUN  = 6_c_int
  integer(c_int), parameter :: PAD_TYPE_DUALSHOCK = 7_c_int

  ! Mode query & actuator parameters
  integer(c_int), parameter :: PAD_MODECURID      = 1_c_int
  integer(c_int), parameter :: PAD_MODECUREXID    = 2_c_int
  integer(c_int), parameter :: PAD_MODECUROFFS    = 3_c_int
  integer(c_int), parameter :: PAD_MODETABLE      = 4_c_int
  integer(c_int), parameter :: PAD_MMODE_DIGITAL   = 0_c_int
  integer(c_int), parameter :: PAD_MMODE_DUALSHOCK = 1_c_int
  integer(c_int), parameter :: PAD_MMODE_UNLOCK    = 2_c_int
  integer(c_int), parameter :: PAD_MMODE_LOCK      = 3_c_int

  ! Indices into ps2_pad_t%press(:) (order matches ps2sdk_pad_c.c)
  integer, parameter :: PAD_PRESS_RIGHT    = 1
  integer, parameter :: PAD_PRESS_LEFT     = 2
  integer, parameter :: PAD_PRESS_UP       = 3
  integer, parameter :: PAD_PRESS_DOWN     = 4
  integer, parameter :: PAD_PRESS_TRIANGLE = 5
  integer, parameter :: PAD_PRESS_CIRCLE   = 6
  integer, parameter :: PAD_PRESS_CROSS    = 7
  integer, parameter :: PAD_PRESS_SQUARE   = 8
  integer, parameter :: PAD_PRESS_L1       = 9
  integer, parameter :: PAD_PRESS_R1       = 10
  integer, parameter :: PAD_PRESS_L2       = 11
  integer, parameter :: PAD_PRESS_R2       = 12

  type :: ps2_pad_t
    integer(c_int) :: state = PAD_STATE_DISCONN
    integer(c_int) :: mode = 0_c_int
    integer(c_int) :: buttons = 0_c_int
    integer(c_int) :: prev_buttons = 0_c_int
    integer(c_int) :: lx = 128_c_int
    integer(c_int) :: ly = 128_c_int
    integer(c_int) :: rx = 128_c_int
    integer(c_int) :: ry = 128_c_int
    integer(c_int) :: press(12) = 0_c_int
    logical :: ok = .false.
    logical :: connected = .false.
    integer :: step = 0
    logical :: port_opened = .false.
  end type ps2_pad_t

  public

  interface
    function padInit(mode) bind(C, name="padInit")
      import :: c_int
      integer(c_int), value :: mode
      integer(c_int) :: padInit
    end function

    function padEnd() bind(C, name="padEnd")
      import :: c_int
      integer(c_int) :: padEnd
    end function

    function padPortOpen(port, slot, padArea) bind(C, name="padPortOpen")
      import :: c_int, c_ptr
      integer(c_int), value :: port, slot
      type(c_ptr), value :: padArea
      integer(c_int) :: padPortOpen
    end function

    function padPortClose(port, slot) bind(C, name="padPortClose")
      import :: c_int
      integer(c_int), value :: port, slot
      integer(c_int) :: padPortClose
    end function

    function padGetState(port, slot) bind(C, name="padGetState")
      import :: c_int
      integer(c_int), value :: port, slot
      integer(c_int) :: padGetState
    end function

    function padGetReqState(port, slot) bind(C, name="padGetReqState")
      import :: c_int, c_int8_t
      integer(c_int), value :: port, slot
      integer(c_int8_t) :: padGetReqState
    end function

    function padGetPortMax() bind(C, name="padGetPortMax")
      import :: c_int
      integer(c_int) :: padGetPortMax
    end function

    function padGetSlotMax(port) bind(C, name="padGetSlotMax")
      import :: c_int
      integer(c_int), value :: port
      integer(c_int) :: padGetSlotMax
    end function

    function padInfoMode(port, slot, infoMode, idx) bind(C, name="padInfoMode")
      import :: c_int
      integer(c_int), value :: port, slot, infoMode, idx
      integer(c_int) :: padInfoMode
    end function

    function padSetMainMode(port, slot, mode, lock) bind(C, name="padSetMainMode")
      import :: c_int
      integer(c_int), value :: port, slot, mode, lock
      integer(c_int) :: padSetMainMode
    end function

    function padInfoPressMode(port, slot) bind(C, name="padInfoPressMode")
      import :: c_int
      integer(c_int), value :: port, slot
      integer(c_int) :: padInfoPressMode
    end function

    function padEnterPressMode(port, slot) bind(C, name="padEnterPressMode")
      import :: c_int
      integer(c_int), value :: port, slot
      integer(c_int) :: padEnterPressMode
    end function

    function padExitPressMode(port, slot) bind(C, name="padExitPressMode")
      import :: c_int
      integer(c_int), value :: port, slot
      integer(c_int) :: padExitPressMode
    end function

    function padInfoAct(port, slot, actuator, cmd) bind(C, name="padInfoAct")
      import :: c_int, c_int8_t
      integer(c_int), value :: port, slot, actuator, cmd
      integer(c_int8_t) :: padInfoAct
    end function

    function padSetActAlign(port, slot, actAlign) bind(C, name="padSetActAlign")
      import :: c_int, c_int8_t
      integer(c_int), value :: port, slot
      integer(c_int8_t), intent(in) :: actAlign(6)
      integer(c_int) :: padSetActAlign
    end function

    function padSetActDirect(port, slot, actAlign) bind(C, name="padSetActDirect")
      import :: c_int, c_int8_t
      integer(c_int), value :: port, slot
      integer(c_int8_t), intent(in) :: actAlign(6)
      integer(c_int) :: padSetActDirect
    end function

    ! C ABI bridges holding 64-byte aligned DMA buffers (ps2sdk_pad_c.c)
    function ps2_pad_open_default(port, slot) bind(C, name="ps2_pad_open_default")
      import :: c_int
      integer(c_int), value :: port, slot
      integer(c_int) :: ps2_pad_open_default
    end function

    function ps2_pad_read_status(port, slot, btns, lx, ly, rx, ry, mode, ok) &
        bind(C, name="ps2_pad_read_status")
      import :: c_int
      integer(c_int), value :: port, slot
      integer(c_int), intent(out) :: btns, lx, ly, rx, ry, mode, ok
      integer(c_int) :: ps2_pad_read_status
    end function

    function ps2_pad_read_pressure(port, slot, btns, axes4, press12, mode, ok) &
        bind(C, name="ps2_pad_read_pressure")
      import :: c_int
      integer(c_int), value :: port, slot
      integer(c_int), intent(out) :: btns, axes4(4), press12(12), mode, ok
      integer(c_int) :: ps2_pad_read_pressure
    end function
  end interface

contains

  subroutine ps2_pad_init(status)
    integer, intent(out), optional :: status
    integer(c_int) :: rc
    rc = padInit(0_c_int)
    if (present(status)) status = int(rc)
  end subroutine ps2_pad_init

  pure real(c_float) function ps2_pad_axis(raw_val, deadzone, invert) result(res)
    integer(c_int), intent(in) :: raw_val
    real(c_float), intent(in), optional :: deadzone
    logical, intent(in), optional :: invert
    real(c_float) :: v, dz, sgn
    dz = 0.12_c_float
    if (present(deadzone)) dz = max(0.0_c_float, min(0.95_c_float, deadzone))
    sgn = 1.0_c_float
    if (present(invert)) then
      if (invert) sgn = -1.0_c_float
    end if
    v = (real(raw_val, c_float) - 127.5_c_float) / 127.5_c_float
    if (abs(v) <= dz) then
      res = 0.0_c_float
    else
      res = sgn * sign((abs(v) - dz) / (1.0_c_float - dz), v)
    end if
    res = max(-1.0_c_float, min(1.0_c_float, res))
  end function ps2_pad_axis

  subroutine ps2_pad_sticks(pad, lx, ly, rx, ry, deadzone)
    type(ps2_pad_t), intent(in) :: pad
    real(c_float), intent(out) :: lx, ly, rx, ry
    real(c_float), intent(in), optional :: deadzone
    lx = ps2_pad_axis(pad%lx, deadzone)
    ly = ps2_pad_axis(pad%ly, deadzone)
    rx = ps2_pad_axis(pad%rx, deadzone)
    ry = ps2_pad_axis(pad%ry, deadzone)
  end subroutine ps2_pad_sticks

  pure real(c_float) function ps2_pad_pressure(pad, btn_idx) result(res)
    type(ps2_pad_t), intent(in) :: pad
    integer, intent(in) :: btn_idx
    if (btn_idx < 1 .or. btn_idx > 12) then
      res = 0.0_c_float
    else
      res = max(0.0_c_float, min(1.0_c_float, real(pad%press(btn_idx), c_float) / 255.0_c_float))
    end if
  end function ps2_pad_pressure

  pure logical function ps2_pad_held(pad, mask) result(res)
    type(ps2_pad_t), intent(in) :: pad
    integer(c_int), intent(in) :: mask
    res = (iand(pad%buttons, mask) == mask)
  end function ps2_pad_held

  pure logical function ps2_pad_just_pressed(pad, mask) result(res)
    type(ps2_pad_t), intent(in) :: pad
    integer(c_int), intent(in) :: mask
    integer(c_int) :: newly
    newly = iand(pad%buttons, not(pad%prev_buttons))
    res = (iand(newly, mask) /= 0_c_int)
  end function ps2_pad_just_pressed

  subroutine ps2_pad_poll(port, pad, dualshock_setup, rumble_small, rumble_big)
    integer, intent(in) :: port
    type(ps2_pad_t), intent(inout) :: pad
    logical, intent(in), optional :: dualshock_setup
    integer, intent(in), optional :: rumble_small, rumble_big

    integer(c_int) :: p, modes, i, rc, ok_flag, axes4(4), btns_raw
    integer(c_int32_t) :: r_btn, r_lx, r_ly, r_rx, r_ry
    integer(c_int8_t) :: align(6), act(6)
    logical :: do_ds

    do_ds = .true.
    if (present(dualshock_setup)) do_ds = dualshock_setup

    p = int(port, c_int)
    pad%prev_buttons = pad%buttons

    if (.not. pad%port_opened) then
      if (ps2_pad_open_default(p, 0_c_int) /= 0_c_int) then
        pad%port_opened = .true.
      end if
    end if

    pad%state = padGetState(p, 0_c_int)
    pad%connected = (pad%state == PAD_STATE_STABLE .or. pad%state == PAD_STATE_FINDCTP1)

    if (pad%state == PAD_STATE_DISCONN) then
      pad%step = 0
      pad%mode = 0_c_int
      pad%buttons = 0_c_int
      pad%lx = 128_c_int; pad%ly = 128_c_int
      pad%rx = 128_c_int; pad%ry = 128_c_int
      pad%press = 0_c_int
      pad%ok = .false.
    else if (.not. pad%connected) then
      pad%buttons = 0_c_int
      pad%lx = 128_c_int; pad%ly = 128_c_int
      pad%rx = 128_c_int; pad%ry = 128_c_int
      pad%press = 0_c_int
      pad%ok = .false.
    else
      if (do_ds .and. pad%state == PAD_STATE_STABLE) then
        if (pad%step == 0) then
          modes = padInfoMode(p, 0_c_int, PAD_MODETABLE, -1_c_int)
          do i = 0, modes - 1
            if (padInfoMode(p, 0_c_int, PAD_MODETABLE, i) == PAD_TYPE_DUALSHOCK) then
              rc = padSetMainMode(p, 0_c_int, PAD_MMODE_DUALSHOCK, PAD_MMODE_UNLOCK)
              exit
            end if
          end do
          pad%step = 1
        else if (pad%step == 1) then
          if (int(padInfoAct(p, 0_c_int, -1_c_int, 0_c_int)) > 0) then
            align = [0_c_int8_t, 1_c_int8_t, -1_c_int8_t, -1_c_int8_t, -1_c_int8_t, -1_c_int8_t]
            rc = padSetActAlign(p, 0_c_int, align)
          end if
          pad%step = 2
        else if (pad%step == 2) then
          pad%step = 3
        end if

        if (pad%step == 3 .and. (present(rumble_small) .or. present(rumble_big))) then
          act = 0_c_int8_t
          if (present(rumble_small)) act(1) = ps2_u8_to_i8(merge(1, 0, rumble_small /= 0))
          if (present(rumble_big))   act(2) = ps2_u8_to_i8(rumble_big)
          rc = padSetActDirect(p, 0_c_int, act)
        end if
      end if

      rc = ps2_pad_read_pressure(p, 0_c_int, btns_raw, axes4, pad%press, pad%mode, ok_flag)
      pad%mode = padInfoMode(p, 0_c_int, PAD_MODECURID, 0_c_int)
      if (rc /= 0_c_int .and. ok_flag /= 0_c_int) then
        pad%buttons = btns_raw
        pad%lx = axes4(1)
        pad%ly = axes4(2)
        pad%rx = axes4(3)
        pad%ry = axes4(4)
        pad%ok = .true.
      else
        pad%buttons = 0_c_int
        pad%lx = 128_c_int; pad%ly = 128_c_int
        pad%rx = 128_c_int; pad%ry = 128_c_int
        pad%ok = .false.
      end if
    end if

    r_btn = int(pad%buttons, c_int32_t)
    r_lx  = int(pad%lx, c_int32_t)
    r_ly  = int(pad%ly, c_int32_t)
    r_rx  = int(pad%rx, c_int32_t)
    r_ry  = int(pad%ry, c_int32_t)
    if (ps2_remote_apply_pad(int(port, c_int32_t), r_btn, r_lx, r_ly, r_rx, r_ry) /= 0_c_int32_t) then
      pad%buttons   = int(r_btn, c_int)
      pad%lx        = int(r_lx,  c_int)
      pad%ly        = int(r_ly,  c_int)
      pad%rx        = int(r_rx,  c_int)
      pad%ry        = int(r_ry,  c_int)
      pad%connected = .true.
      pad%ok        = .true.
      if (pad%mode == 0_c_int) pad%mode = PAD_TYPE_DUALSHOCK
    end if
  end subroutine ps2_pad_poll

end module ps2sdk_pad
