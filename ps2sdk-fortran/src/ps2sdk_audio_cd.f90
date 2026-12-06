module ps2sdk_audio_cd
  use, intrinsic :: iso_c_binding
  use ps2sdk_runtime
  implicit none

  ! audsrv constants (audsrv.h)
  integer(c_int), parameter :: MIN_VOLUME                  = 0_c_int
  integer(c_int), parameter :: MAX_VOLUME                  = 100_c_int
  integer(c_int), parameter :: AUDSRV_ERR_NOERROR          = 0_c_int
  integer(c_int), parameter :: AUDSRV_ERR_NOT_INITIALIZED  = 1_c_int
  integer(c_int), parameter :: AUDSRV_ERR_RPC_FAILED       = 2_c_int
  integer(c_int), parameter :: AUDSRV_ERR_ARGS             = 5_c_int

  ! libcdvd constants (libcdvd-common.h)
  integer(c_int), parameter :: SCECd_INIT      = 0_c_int
  integer(c_int), parameter :: SCECd_INoD      = 1_c_int
  integer(c_int), parameter :: SCECd_EXIT      = 5_c_int
  integer(c_int), parameter :: SCECdMmodeCd    = 1_c_int
  integer(c_int), parameter :: SCECdMmodeDvd   = 2_c_int
  integer(c_int), parameter :: SCECdNODISC     = 0_c_int
  integer(c_int), parameter :: SCECdStatStop   = 0_c_int
  integer(c_int), parameter :: SCECdTrayOpen   = 0_c_int
  integer(c_int), parameter :: SCECdTrayClose  = 1_c_int
  integer(c_int), parameter :: SCECdTrayCheck  = 2_c_int

  type, bind(C) :: audsrv_fmt_t
    integer(c_int) :: freq
    integer(c_int) :: bits
    integer(c_int) :: channels
  end type audsrv_fmt_t

  type, bind(C) :: audsrv_adpcm_t
    integer(c_int) :: pitch
    integer(c_int) :: loop
    integer(c_int) :: channels
    type(c_ptr) :: buffer
    integer(c_int) :: size
  end type audsrv_adpcm_t

  type, bind(C) :: sceCdCLOCK
    integer(c_int8_t) :: stat
    integer(c_int8_t) :: second
    integer(c_int8_t) :: minute
    integer(c_int8_t) :: hour
    integer(c_int8_t) :: pad
    integer(c_int8_t) :: day
    integer(c_int8_t) :: month
    integer(c_int8_t) :: year
  end type sceCdCLOCK

  type :: ps2_rtc_t
    integer :: year = 2000
    integer :: month = 1
    integer :: day = 1
    integer :: hour = 0
    integer :: minute = 0
    integer :: second = 0
    integer :: stat = 0
  end type ps2_rtc_t

  public

  interface
    ! SPU2 audsrv
    function audsrv_init() bind(C, name="audsrv_init")
      import :: c_int
      integer(c_int) :: audsrv_init
    end function

    function audsrv_quit() bind(C, name="audsrv_quit")
      import :: c_int
      integer(c_int) :: audsrv_quit
    end function

    function audsrv_set_format(fmt) bind(C, name="audsrv_set_format")
      import :: c_int, audsrv_fmt_t
      type(audsrv_fmt_t), intent(inout) :: fmt
      integer(c_int) :: audsrv_set_format
    end function

    function audsrv_wait_audio(bytes) bind(C, name="audsrv_wait_audio")
      import :: c_int
      integer(c_int), value :: bytes
      integer(c_int) :: audsrv_wait_audio
    end function

    function audsrv_set_volume(volume) bind(C, name="audsrv_set_volume")
      import :: c_int
      integer(c_int), value :: volume
      integer(c_int) :: audsrv_set_volume
    end function

    function audsrv_play_audio(chunk, bytes) bind(C, name="audsrv_play_audio")
      import :: c_ptr, c_int
      type(c_ptr), value :: chunk
      integer(c_int), value :: bytes
      integer(c_int) :: audsrv_play_audio
    end function

    function audsrv_stop_audio() bind(C, name="audsrv_stop_audio")
      import :: c_int
      integer(c_int) :: audsrv_stop_audio
    end function

    function audsrv_get_error() bind(C, name="audsrv_get_error")
      import :: c_int
      integer(c_int) :: audsrv_get_error
    end function

    function audsrv_available() bind(C, name="audsrv_available")
      import :: c_int
      integer(c_int) :: audsrv_available
    end function

    function audsrv_queued() bind(C, name="audsrv_queued")
      import :: c_int
      integer(c_int) :: audsrv_queued
    end function

    function audsrv_adpcm_init() bind(C, name="audsrv_adpcm_init")
      import :: c_int
      integer(c_int) :: audsrv_adpcm_init
    end function

    function audsrv_adpcm_set_volume_and_pan(ch, vol, pan) &
        bind(C, name="audsrv_adpcm_set_volume_and_pan")
      import :: c_int
      integer(c_int), value :: ch, vol, pan
      integer(c_int) :: audsrv_adpcm_set_volume_and_pan
    end function

    function audsrv_load_adpcm(adpcm, buffer, size) &
        bind(C, name="audsrv_load_adpcm")
      import :: c_int, c_ptr, audsrv_adpcm_t
      type(audsrv_adpcm_t), intent(inout) :: adpcm
      type(c_ptr), value :: buffer
      integer(c_int), value :: size
      integer(c_int) :: audsrv_load_adpcm
    end function

    function audsrv_ch_play_adpcm(ch, adpcm) bind(C, name="audsrv_ch_play_adpcm")
      import :: c_int, audsrv_adpcm_t
      integer(c_int), value :: ch
      type(audsrv_adpcm_t), intent(inout) :: adpcm
      integer(c_int) :: audsrv_ch_play_adpcm
    end function

    function audsrv_free_adpcm(adpcm) bind(C, name="audsrv_free_adpcm")
      import :: c_int, audsrv_adpcm_t
      type(audsrv_adpcm_t), intent(inout) :: adpcm
      integer(c_int) :: audsrv_free_adpcm
    end function

    function audsrv_play_cd(track) bind(C, name="audsrv_play_cd")
      import :: c_int
      integer(c_int), value :: track
      integer(c_int) :: audsrv_play_cd
    end function

    function audsrv_stop_cd() bind(C, name="audsrv_stop_cd")
      import :: c_int
      integer(c_int) :: audsrv_stop_cd
    end function

    ! libcdvd (linked via libcdvd.a)
    function sceCdInit(mode) bind(C, name="sceCdInit")
      import :: c_int
      integer(c_int), value :: mode
      integer(c_int) :: sceCdInit
    end function

    function sceCdMmode(media) bind(C, name="sceCdMmode")
      import :: c_int
      integer(c_int), value :: media
      integer(c_int) :: sceCdMmode
    end function

    function sceCdSync(mode) bind(C, name="sceCdSync")
      import :: c_int
      integer(c_int), value :: mode
      integer(c_int) :: sceCdSync
    end function

    function sceCdReadClock(clock) bind(C, name="sceCdReadClock")
      import :: c_int, sceCdCLOCK
      type(sceCdCLOCK), intent(out) :: clock
      integer(c_int) :: sceCdReadClock
    end function

    function sceCdGetDiskType() bind(C, name="sceCdGetDiskType")
      import :: c_int
      integer(c_int) :: sceCdGetDiskType
    end function

    function sceCdStatus() bind(C, name="sceCdStatus")
      import :: c_int
      integer(c_int) :: sceCdStatus
    end function

    function sceCdDiskReady(mode) bind(C, name="sceCdDiskReady")
      import :: c_int
      integer(c_int), value :: mode
      integer(c_int) :: sceCdDiskReady
    end function

    function sceCdStop() bind(C, name="sceCdStop")
      import :: c_int
      integer(c_int) :: sceCdStop
    end function

    function sceCdTrayReq(param, traychk) bind(C, name="sceCdTrayReq")
      import :: c_int, c_int32_t
      integer(c_int), value :: param
      integer(c_int32_t), intent(out) :: traychk
      integer(c_int) :: sceCdTrayReq
    end function
  end interface

  interface ps2_audio_play
    module procedure ps2_audio_play_i16
    module procedure ps2_audio_play_i8
  end interface

contains

  pure integer function ps2_cd_bcd_to_int(b) result(res)
    integer(c_int8_t), intent(in) :: b
    integer :: u
    u = iand(int(b), 255)
    res = (u / 16) * 10 + mod(u, 16)
  end function ps2_cd_bcd_to_int

  integer(c_int) function audsrv_play_adpcm(adpcm) result(rc)
    type(audsrv_adpcm_t), intent(inout) :: adpcm
    rc = audsrv_ch_play_adpcm(-1_c_int, adpcm)
  end function audsrv_play_adpcm

  integer(c_int) function audsrv_adpcm_set_volume(ch, vol) result(rc)
    integer(c_int), intent(in) :: ch, vol
    rc = audsrv_adpcm_set_volume_and_pan(ch, vol, 0_c_int)
  end function audsrv_adpcm_set_volume

  subroutine ps2_cd_get_clock(rtc, ok, auto_init)
    type(ps2_rtc_t), intent(out) :: rtc
    logical, intent(out), optional :: ok
    logical, intent(in), optional :: auto_init
    type(sceCdCLOCK) :: raw
    logical :: do_init
    integer(c_int) :: dummy, rc

    do_init = .true.
    if (present(auto_init)) do_init = auto_init
    if (do_init) dummy = sceCdInit(SCECd_INoD)

    rc = sceCdReadClock(raw)
    rtc%stat   = iand(int(raw%stat), 255)
    rtc%year   = 2000 + ps2_cd_bcd_to_int(raw%year)
    rtc%month  = ps2_cd_bcd_to_int(raw%month)
    rtc%day    = ps2_cd_bcd_to_int(raw%day)
    rtc%hour   = ps2_cd_bcd_to_int(raw%hour)
    rtc%minute = ps2_cd_bcd_to_int(raw%minute)
    rtc%second = ps2_cd_bcd_to_int(raw%second)
    if (present(ok)) ok = (rc /= 0_c_int)
  end subroutine ps2_cd_get_clock

  subroutine ps2_audio_init(freq, bits, channels, volume, status)
    integer, intent(in), optional :: freq, bits, channels, volume
    integer, intent(out), optional :: status
    type(audsrv_fmt_t) :: fmt
    integer(c_int) :: rc

    rc = audsrv_init()
    if (rc == AUDSRV_ERR_NOERROR) then
      fmt%freq     = 48000_c_int; if (present(freq))     fmt%freq     = int(freq, c_int)
      fmt%bits     = 16_c_int;    if (present(bits))     fmt%bits     = int(bits, c_int)
      fmt%channels = 2_c_int;     if (present(channels)) fmt%channels = int(channels, c_int)
      rc = audsrv_set_format(fmt)
      if (rc == AUDSRV_ERR_NOERROR .and. present(volume)) then
        rc = audsrv_set_volume(int(volume, c_int))
      end if
    end if
    if (present(status)) status = int(rc)
  end subroutine ps2_audio_init

  subroutine ps2_audio_play_i16(samples, written)
    integer(c_int16_t), contiguous, target, intent(in) :: samples(:)
    integer, intent(out), optional :: written
    integer(c_int) :: rc
    if (size(samples) <= 0) then
      if (present(written)) written = 0
      return
    end if
    rc = audsrv_play_audio(c_loc(samples(1)), int(size(samples) * 2, c_int))
    if (present(written)) written = int(rc)
  end subroutine ps2_audio_play_i16

  subroutine ps2_audio_play_i8(samples, written)
    integer(c_int8_t), contiguous, target, intent(in) :: samples(:)
    integer, intent(out), optional :: written
    integer(c_int) :: rc
    if (size(samples) <= 0) then
      if (present(written)) written = 0
      return
    end if
    rc = audsrv_play_audio(c_loc(samples(1)), int(size(samples), c_int))
    if (present(written)) written = int(rc)
  end subroutine ps2_audio_play_i8

  subroutine ps2_audio_shutdown()
    integer(c_int) :: dummy
    dummy = audsrv_stop_audio()
    dummy = audsrv_quit()
  end subroutine ps2_audio_shutdown

end module ps2sdk_audio_cd
