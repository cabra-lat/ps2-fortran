program pure_fortran_ps2
  use, intrinsic :: iso_c_binding
  use ps2sdk
  implicit none

  integer, parameter :: W = 640, H = 448, FRAMES = 60
  type(framebuffer_t) :: fb
  type(zbuffer_t) :: zb
  type(c_ptr) :: pkt, q
  type(ps2_pad_t) :: pad0
  type(ps2_mc_info_t) :: mc0_info, mc1_info
  type(ps2_mc_entry_t) :: mc_entries(16)
  type(sceCdCLOCK) :: rtc
  real(c_float) :: base_tri(2, 3), rot_tri(2, 3), rot(2, 2), xy(6)
  real :: angle, ca, sa
  integer :: frame, k, n_ent, mc_rc, cd_ok, shot_rc
  integer(c_int) :: dummy
  integer(c_int64_t) :: cyc0, cyc1
  real(4) :: a(32, 32), b(32, 32), c(32, 32)
  character(len=160) :: line
  character(len=128) :: rcmd, shot_name
  logical :: has_cmd, quit_req

  call ps2_remote_init()
  quit_req = .false.

  ! 1. Pure Fortran GS graphics setup & rotating triangle (no C hal_gs.c needed!)
  dummy = dma_channel_initialize(DMA_CHANNEL_GIF, c_null_ptr, 0_c_int)
  call dma_channel_fast_waits(DMA_CHANNEL_GIF)

  fb%width = int(W, c_int32_t)
  fb%height = int(H, c_int32_t)
  fb%mask = 0_c_int32_t
  fb%psm = GS_PSM_32
  fb%address = graph_vram_allocate(fb%width, fb%height, fb%psm, GRAPH_ALIGN_PAGE)

  zb%enable = DRAW_DISABLE
  zb%mask = 1_c_int32_t
  zb%method = ZTEST_METHOD_ALLPASS
  zb%zsm = GS_ZBUF_32
  zb%address = graph_vram_allocate(fb%width, fb%height, zb%zsm, GRAPH_ALIGN_PAGE)

  dummy = graph_initialize(fb%address, fb%width, fb%height, fb%psm, 0_c_int, 0_c_int)
  pkt = packet_init(256_c_int, PACKET_NORMAL)
  q = ps2_packet_data(pkt)
  q = draw_setup_environment(q, 0_c_int, fb, zb)
  call ps2_gs_present(pkt, q, wait_vsync=.false.)

  base_tri = reshape([0.0_c_float, -110.0_c_float, &
                      125.0_c_float,  95.0_c_float, &
                     -125.0_c_float,  95.0_c_float], [2, 3])

  do frame = 1, FRAMES
    call ps2_remote_poll()
    do
      call ps2_remote_pop_cmd(rcmd, has_cmd)
      if (.not. has_cmd) exit
      rcmd = adjustl(rcmd)
      if (index(rcmd, "SHOT") == 1) then
        if (len_trim(rcmd) > 5) then
          shot_name = adjustl(rcmd(6:))
        else
          shot_name = "host:pure_fortran_shot.tga"
        end if
        call ps2_gs_screenshot(trim(shot_name), fb, wait_finish=.true., status=shot_rc)
      else if (trim(rcmd) == "QUIT" .or. trim(rcmd) == "OSDSYS") then
        quit_req = .true.
      end if
    end do
    if (quit_req .or. ps2_remote_quit_requested()) exit

    angle = real(frame - 1) * 0.10471975
    ca = cos(angle)
    sa = sin(angle)
    rot = reshape([ca, sa, -sa, ca], [2, 2])
    rot_tri = matmul(rot, base_tri)
    do k = 1, 3
      xy(2*k - 1) = rot_tri(1, k) + 320.0_c_float
      xy(2*k)     = rot_tri(2, k) + 224.0_c_float
    end do

    call packet_reset(pkt)
    q = ps2_packet_data(pkt)
    q = draw_disable_tests(q, 0_c_int, zb)
    q = draw_clear(q, 0_c_int, 0.0_c_float, 0.0_c_float, real(W, c_float), real(H, c_float), &
                   12_c_int, 22_c_int, 54_c_int)
    q = ps2_gs_draw_tri(q, xy, 250, 190, 40)
    call ps2_gs_present(pkt, q, wait_vsync=.true.)
    write(line, '(A,I0,A,I0)') "FRAME=", frame, " ACTIVE=", merge(1, 0, ps2_remote_is_active())
    call ps2_remote_set_state(trim(line))
  end do

  call packet_free(pkt)
  dummy = dma_channel_shutdown(DMA_CHANNEL_GIF, 0_c_int)

  ! 2. Switch cleanly to TV text console & log simultaneously to TV + ps2link
  call ps2_scr_init(bg_rgb=ps2_rgb(10, 20, 44), fg_rgb=ps2_rgb(255, 255, 255), show_cursor=.false.)
  call ps2_con_line("=== pure_fortran_ps2: Zero-C PS2SDK Demo ===")
  write(line, '(A,I0,A)') "GS triangle: rendered ", FRAMES, " frames cleanly"
  call ps2_con_line(trim(line))

  ! 3. IOP SIO2/PAD/MC init + MemCard probe in pure Fortran
  call ps2_iop_init_sio()
  dummy = mcInit(MC_TYPE_MC)
  dummy = padInit(0_c_int)

  call ps2_mc_probe(0, mc0_info)
  call ps2_mc_probe(1, mc1_info)
  write(line, '(A,I0,A,I0,A,I0,A,I0)') "mc0 rc=", mc0_info%sync_rc, &
    " type=", mc0_info%card_type, " free_kb=", mc0_info%free_kb, " fmt=", mc0_info%formatted
  call ps2_con_line(trim(line))
  write(line, '(A,I0,A,I0,A,I0,A,I0)') "mc1 rc=", mc1_info%sync_rc, &
    " type=", mc1_info%card_type, " free_kb=", mc1_info%free_kb, " fmt=", mc1_info%formatted
  call ps2_con_line(trim(line))

  if (mc1_info%sync_rc >= -2 .and. mc1_info%card_type == MC_TYPE_PS2) then
    call ps2_mc_dir(1, "/*", mc_entries, n_ent, sync_rc=mc_rc)
    write(line, '(A,I0,A,I0)') "mc1 dir rc=", mc_rc, " entries=", n_ent
    call ps2_con_line(trim(line))
    if (n_ent > 0) then
      write(line, '(A,A,A,L1)') "mc1 first=[", trim(mc_entries(1)%name), "] dir=", mc_entries(1)%is_dir
      call ps2_con_line(trim(line))
    end if
  end if

  ! 4. Poll DualShock 2 pad port 0 briefly so mode/state settles
  do k = 1, 25
    call ps2_remote_poll()
    call ps2_pad_poll(0, pad0)
    if (pad0%ok .and. pad0%step >= 3) exit
    call ps2_wait_ms(16)
  end do
  write(line, '(A,I0,A,I0,A,L1,A,Z4.4,A,I0,A,I0,A)') "pad0 state=", pad0%state, &
    " mode=", pad0%mode, " ok=", pad0%ok, " btns=0x", pad0%buttons, &
    " L=(", pad0%lx, ",", pad0%ly, ")"
  call ps2_con_line(trim(line))

  ! 5. Read PS2 hardware RTC via libcdvd + EE COP0 cycle timing of Fortran MATMUL
  dummy = sceCdInit(SCECd_INoD)
  cd_ok = int(sceCdReadClock(rtc))
  write(line, '(A,I0,A,I2.2,A,I2.2,A,I2.2,A,I2.2,A,I2.2,A,I2.2)') &
    "rtc ok=", cd_ok, " 20", ps2_cd_bcd_to_int(rtc%year), "-", &
    ps2_cd_bcd_to_int(rtc%month), "-", ps2_cd_bcd_to_int(rtc%day), " ", &
    ps2_cd_bcd_to_int(rtc%hour), ":", ps2_cd_bcd_to_int(rtc%minute), ":", &
    ps2_cd_bcd_to_int(rtc%second)
  call ps2_con_line(trim(line))

  a = 0.25_4
  b = 0.5_4
  cyc0 = ps2_fortran_ee_cycles64()
  c = matmul(a, b)
  cyc1 = ps2_fortran_ee_cycles64()
  write(line, '(A,F7.2,A,I0,A,I0)') "MATMUL(32x32) c(1,1)=", c(1, 1), &
    " cycles=", (cyc1 - cyc0), " arena_used=", ps2_fortran_arena_used()
  call ps2_con_line(trim(line))

  call ps2_remote_set_state("DONE")
  call ps2_remote_shutdown()
  call ps2_con_line("PURE_FORTRAN_PASS")
  call ps2_con_line("__PS2_DONE__ 0")
  stop 0
end program pure_fortran_ps2
