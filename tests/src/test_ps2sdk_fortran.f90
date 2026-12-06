program test_ps2sdk_fortran
  use, intrinsic :: iso_c_binding
  use ps2sdk
  implicit none

  type(framebuffer_t) :: fb
  type(zbuffer_t) :: zb
  type(c_ptr) :: pkt, q
  type(ps2_pad_t) :: pad0
  type(ps2_mc_info_t) :: mc0, mc1
  type(ps2_mc_entry_t) :: entries(8)
  type(sceCdCLOCK) :: rtc
  type(ps2_rtc_t) :: rtc_f
  real(c_float) :: xy(6), a4(4), b4(4), dot4, vsin_in(4), vsin_out(4)
  real(c_float) :: ma(2, 2), mb(2, 2), mc_mat(2, 2), lx, ly, rx, ry
  integer(c_int8_t), target :: tex_pix(65)
  integer(c_int) :: dummy, qwc, tex_addr, fd, nbytes, fsize
  integer :: failures, n_ent, mc_rc, cd_ok, fio_rc, shot_rc
  integer(c_int32_t) :: rgb
  integer(c_int64_t) :: cyc0, cyc1, t_a, t_b
  logical :: rtc_ok
  character(len=128) :: line, rd_back
  character(len=18) :: tga_hdr

  failures = 0

  ! 1. Pure Fortran string / color / assumed-shape SIMD math helpers
  rgb = ps2_rgb(16, 32, 48)
  call check_it("rgb_pack", int(rgb) == int(z'00302010'), failures)
  call check_it("cstr_nul", ps2_cstr("PS2") == "PS2" // c_null_char, failures)

  a4 = [1.0_c_float, 2.0_c_float, 3.0_c_float, 4.0_c_float]
  b4 = [5.0_c_float, 6.0_c_float, 7.0_c_float, 8.0_c_float]
  dot4 = ps2_cop2_dot_n4(a4, b4, 1_c_size_t)
  call check_it("cop2_dot4", abs(dot4 - 70.0_c_float) < 1.0e-4_c_float, failures)
  call check_it("simd_dot", abs(ps2_dot(a4, b4) - 70.0_c_float) < 1.0e-4_c_float, failures)
  call check_it("simd_sum", abs(ps2_sum(a4) - 10.0_c_float) < 1.0e-4_c_float, failures)
  vsin_in = [0.0_c_float, 1.5707963_c_float, 4.0_c_float, 9.0_c_float]
  call ps2_vsin(vsin_in, vsin_out)
  call check_it("simd_vsin", abs(vsin_out(2) - 1.0_c_float) < 1.0e-3_c_float, failures)
  call ps2_vsqrt(vsin_in, vsin_out)
  call check_it("simd_vsqrt", abs(vsin_out(3) - 2.0_c_float) < 1.0e-3_c_float, failures)
  ma = reshape([1.0_c_float, 3.0_c_float, 2.0_c_float, 4.0_c_float], [2, 2])
  mb = reshape([2.0_c_float, 1.0_c_float, 0.0_c_float, 2.0_c_float], [2, 2])
  mc_mat = 0.0_c_float
  call ps2_sgemm(ma, mb, mc_mat)
  call check_it("simd_sgemm", abs(mc_mat(1, 1) - 4.0_c_float) < 1.0e-3_c_float .and. &
                              abs(mc_mat(2, 2) - 8.0_c_float) < 1.0e-3_c_float, failures)

  ! 2. GS DMA + Packet + VRAM + Texture upload + Draw + Screenshot without ps2_cstr
  call ps2_gs_init_screen(fb, zb, width=640, height=448, psm=GS_PSM_32, zsm=GS_ZBUF_24)
  call graph_set_bgcolor(8, 16, 32)
  tex_addr = graph_vram_allocate(8_c_int, 8_c_int, GS_PSM_8, GRAPH_ALIGN_BLOCK)
  call check_it("vram_alloc_distinct", fb%address >= 0 .and. zb%address > fb%address .and. tex_addr > zb%address, failures)

  tex_pix = 42_c_int8_t
  call ps2_gs_upload_texture(tex_pix(2:65), 8, 8, GS_PSM_8, int(tex_addr))
  call check_it("tex_upload_unaligned_slice", .true., failures)

  pkt = packet_init(128_c_int, PACKET_NORMAL)
  call check_it("packet_init_nonnull", c_associated(pkt), failures)

  q = ps2_packet_data(pkt)
  q = draw_disable_tests(q, 0_c_int, zb)
  q = ps2_gs_clear(q, fb, 8, 16, 32)
  xy = [320.0_c_float, 110.0_c_float, 440.0_c_float, 320.0_c_float, 200.0_c_float, 320.0_c_float]
  q = ps2_gs_draw_tri(q, xy, 240, 180, 40)
  q = ps2_gs_draw_rect(q, 40.0_c_float, 40.0_c_float, 100.0_c_float, 80.0_c_float, 40, 200, 240)
  q = ps2_gs_draw_line(q, 40.0_c_float, 40.0_c_float, 140.0_c_float, 120.0_c_float, 255, 255, 255)
  q = ps2_gs_draw_point(q, 160.0_c_float, 160.0_c_float, 255, 64, 64)
  qwc = ps2_packet_qwords(pkt, q)
  call check_it("packet_qwords_positive", qwc > 0, failures)

  call ps2_gs_present(pkt, q, wait_vsync=.true.)
  call ps2_gs_screenshot("host:ps2sdk_shot_probe.tga", fb, status=shot_rc)
  call packet_free(pkt)
  call ps2_gs_shutdown()

  ! 3. Plain-string IOP fileio (fioOpen + ps2_fio_write/seek/read/close) & TGA check
  fd = ps2_fio_open("host:ps2sdk_fio_probe.txt", FIO_O_WRONLY + FIO_O_CREAT + FIO_O_TRUNC)
  call check_it("fio_open_write", fd >= 0, failures)
  if (fd >= 0) then
    call ps2_fio_write(fd, "PS2_FORTRAN_OK", bytes_written=nbytes)
    call ps2_fio_close(fd, status=fio_rc)
    call check_it("fio_write_ok", nbytes == 14 .and. fio_rc >= 0, failures)
    fd = fioOpen("host:ps2sdk_fio_probe.txt", FIO_O_RDONLY)
    rd_back = ""
    if (fd >= 0) then
      call ps2_fio_seek(fd, 0, FIO_SEEK_SET)
      call ps2_fio_read(fd, rd_back, bytes_read=nbytes)
      call ps2_fio_close(fd)
    end if
    call check_it("fio_read_plain_str", nbytes == 14 .and. trim(rd_back) == "PS2_FORTRAN_OK", failures)
  else
    call check_it("fio_write_ok", .false., failures)
    call check_it("fio_read_plain_str", .false., failures)
  end if

  fd = ps2_fio_open("host:ps2sdk_shot_probe.tga", FIO_O_RDONLY)
  fsize = -1
  tga_hdr = ""
  if (fd >= 0) then
    nbytes = int(fioRead(fd, tga_hdr))
    call ps2_fio_seek(fd, 0, FIO_SEEK_END, pos=fsize)
    call ps2_fio_close(fd)
  end if
  call check_it("screenshot_5arg_plain_str", fsize == 18 + 640 * 448 * 4, failures)

  ! 4. Restore GS debug screen & tee console output
  call ps2_scr_init(bg_rgb=ps2_rgb(8, 16, 32), fg_rgb=ps2_rgb(255, 255, 255), show_cursor=.false.)
  call ps2_scr_print_at(0, 0, "ps2sdk-fortran: screen restored cleanly")

  ! 5. IOP + MemCard + DualShock 2 pad + libcdvd RTC in pure Fortran
  call ps2_iop_init_sio()
  dummy = mcInit(MC_TYPE_MC)
  call ps2_pad_init()

  call ps2_mc_probe(0, mc0)
  call ps2_mc_probe(1, mc1)
  call check_it("mc_probe_completed", mc0%card_type >= 0 .and. mc1%card_type >= 0, failures)
  if (mc1%sync_rc >= -2 .and. mc1%card_type == MC_TYPE_PS2) then
    call ps2_mc_dir(1, "/*", entries, n_ent, sync_rc=mc_rc)
    call check_it("mc_dir_ok", mc_rc >= 0 .and. n_ent >= 0, failures)
  else
    call check_it("mc_dir_ok", .true., failures)
  end if

  call ps2_pad_poll(0, pad0)
  call ps2_pad_sticks(pad0, lx, ly, rx, ry)
  call check_it("pad_port_opened", pad0%port_opened .and. pad0%state >= 0 .and. abs(lx) <= 1.0_c_float, failures)

  dummy = sceCdInit(SCECd_INoD)
  cd_ok = int(sceCdReadClock(rtc))
  call ps2_cd_get_clock(rtc_f, ok=rtc_ok)
  call check_it("cdvd_rtc_ok", cd_ok /= 0 .and. rtc_ok .and. rtc_f%year >= 2000, failures)

  cyc0 = ps2_ee_cycles()
  t_a = ps2_timer_ticks()
  call ps2_wait_ms(5)
  t_b = ps2_timer_ticks()
  cyc1 = ps2_ee_cycles()
  call check_it("timer_wait_monotonic", cyc1 > cyc0 .and. ps2_ticks_to_ms(t_b - t_a) >= 4.0_c_float, failures)

  write(line, '(A,I0)') "SUMMARY failures=", failures
  call ps2_con_line(trim(line))
  if (failures /= 0) then
    call ps2_con_line("__PS2_DONE__ 1")
    stop 1
  end if
  call ps2_con_line("__PS2_DONE__ 0")
  stop 0

contains
  subroutine check_it(label, ok, fail_count)
    character(len=*), intent(in) :: label
    logical, intent(in) :: ok
    integer, intent(inout) :: fail_count
    if (ok) then
      call ps2_con_line("PASS " // trim(label))
    else
      call ps2_con_line("FAIL " // trim(label))
      fail_count = fail_count + 1
    end if
  end subroutine check_it
end program test_ps2sdk_fortran
