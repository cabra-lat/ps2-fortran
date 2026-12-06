!! Pure-Fortran PS2 VU1 XGKICK PATH1 3D Demo:
!! Renders a colorful lit rotating 3D Torus + faceted Icosahedral Crystal + orbiting
!! octahedra 100% through VU1 double-buffered XTOP + transform + dual-light Gouraud
!! shading + frustum CLIPw + DIV/MULq perspective + FTOI4 + XGKICK PATH1 + 24-bit Z-buffer.
program vu1_demo_main
  use, intrinsic :: iso_c_binding
  use ps2sdk
  use vu1_lit3d_mod, only: vu1_lit3d_ucode, vu1_lit3d_count
  implicit none

  integer, parameter :: SCR_W = 640
  integer, parameter :: SCR_H = 448
  integer, parameter :: BATCH_VERTS = 84   ! 28 triangles per VU1 double-buffered batch
  integer, parameter :: BATCH_MAX_QW = 2 + 3 * BATCH_VERTS

  ! Mesh counts
  integer, parameter :: TORUS_U = 24, TORUS_V = 16
  integer, parameter :: TORUS_TRIS = TORUS_U * TORUS_V * 2
  integer, parameter :: ICO_TRIS = 20
  integer, parameter :: OCT_TRIS = 8
  integer, parameter :: NUM_ORBS = 4
  integer, parameter :: TOTAL_TRIS = TORUS_TRIS + ICO_TRIS + NUM_ORBS * OCT_TRIS
  integer, parameter :: TOTAL_VERTS = TOTAL_TRIS * 3

  ! Double-buffered geometry storage (each object built into static aligned batch buffers)
  type :: vu_mesh_t
    integer :: n_verts = 0
    integer :: n_batches = 0
    integer(c_int32_t), allocatable :: raw(:)
    real(c_float), contiguous, pointer :: qf(:,:,:) => null()
    integer(c_int32_t), contiguous, pointer :: qi(:,:,:) => null()
    integer, allocatable :: batch_verts(:)
    integer, allocatable :: batch_qwc(:)
  end type vu_mesh_t

  type(framebuffer_t) :: fb
  type(zbuffer_t) :: zb
  type(c_ptr) :: gif_pkt, q_gif
  type(vu1_packet_t) :: vu_pkt
  type(ps2_pad_t) :: pad0

  type(vu_mesh_t), target :: mesh_torus, mesh_ico, mesh_oct

  ! 64-byte aligned VU1 global constant buffers (15 qwords per object)
  integer(c_int32_t), allocatable, target :: glob_raw(:)
  real(c_float), contiguous, pointer :: glob_f(:,:,:) => null()

  real(c_float) :: mat_proj(4,4), mat_view(4,4), mat_vp(4,4)
  real(c_float) :: mat_m(4,4), mat_mvp(4,4), mat_rot(4,4)
  real(c_float) :: t_ang, dt
  integer(c_int64_t) :: t0, t1, sum_ticks, hz
  integer :: frame, n_bench_frames, total_batches, k, dummy
  logical :: remote_mode, exit_req, shot_saved
  character(len=256) :: line

  call ps2_log_line("VU1_DEMO: initializing IOP + PAD + REMOTE + GS + VIF1/VU1...")
  call ps2_iop_init_sio()
  call ps2_pad_init()
  call ps2_remote_init()
  call ps2_fortran_timers_init()
  hz = max(1_c_int64_t, ps2_timer_hz())

  call ps2_gs_init_screen(fb, zb, width=SCR_W, height=SCR_H, &
                          psm=GS_PSM_32, zsm=GS_ZBUF_24, &
                          z_enable=.true., z_method=ZTEST_METHOD_GREATER_EQUAL, &
                          interlace=.false., vsync=.false.)

  call ps2_vu1_init()
  call ps2_vu1_upload_microcode(vu1_lit3d_ucode, 0)
  call ps2_vu1_init_double_buffer(16, 496)

  write(line, '(A,I0,A,I0,A,I0)') &
    "VU1_DEMO: uploaded microcode=", vu1_lit3d_count, &
    " insns | total_tris=", TOTAL_TRIS, " | total_verts=", TOTAL_VERTS
  call ps2_log_line(trim(line))

  gif_pkt = packet_init(64_c_int, PACKET_NORMAL)
  call ps2_vu1_pkt_init(vu_pkt, 256)

  call init_globals_buf(6)
  call build_torus_mesh(mesh_torus, 1.38_c_float, 0.48_c_float)
  call build_icosahedron_mesh(mesh_ico, 0.72_c_float)
  call build_octahedron_mesh(mesh_oct, 0.24_c_float)

  call make_perspective(mat_proj, 48.0_c_float * 3.14159265_c_float / 180.0_c_float, &
                        real(SCR_W, c_float) / real(SCR_H, c_float), 1.0_c_float, 30.0_c_float)
  call make_lookat(mat_view, [0.0_c_float, 1.15_c_float, 5.25_c_float], &
                             [0.0_c_float, 0.0_c_float, 0.0_c_float], &
                             [0.0_c_float, 1.0_c_float, 0.0_c_float])
  mat_vp = matmul(mat_proj, mat_view)

  remote_mode = detect_remote_mode()
  exit_req = .false.
  shot_saved = .false.
  t_ang = 0.72_c_float
  dt = 0.035_c_float

  if (.not. remote_mode) then
    n_bench_frames = 60
    sum_ticks = 0_c_int64_t
    do frame = 1, n_bench_frames
      t0 = ps2_timer_ticks()
      call render_scene(t_ang, total_batches, wait_vsync=.false.)
      t1 = ps2_timer_ticks()
      sum_ticks = sum_ticks + (t1 - t0)

      if (frame == 32) then
        call ps2_gs_screenshot("host:vu1_demo.tga", fb, wait_finish=.true.)
        shot_saved = .true.
        call ps2_log_line("VU1_DEMO: saved host:vu1_demo.tga")
      end if

      call process_remote_cmds(exit_req)
      if (exit_req) exit
      t_ang = t_ang + dt
    end do

    if (.not. shot_saved) then
      call ps2_gs_screenshot("host:vu1_demo.tga", fb, wait_finish=.true.)
      call ps2_log_line("VU1_DEMO: saved host:vu1_demo.tga")
    end if

    write(line, '(A,I0,A,I0,A,I0,A,F6.2,A)') &
      "VU1_DEMO STATS: frames=", n_bench_frames, " tris=", TOTAL_TRIS, &
      " xtop_batches=", total_batches, &
      " avg_frame_ms=", (real(sum_ticks, c_float) * 1000.0_c_float / real(hz, c_float)) / real(n_bench_frames, c_float), &
      " (100% VU1 XGKICK PATH1)"
    call ps2_log_line(trim(line))
  else
    call ps2_log_line("VU1_DEMO: remote/interactive mode active (SHOT, BENCH, QUIT)")
    frame = 0
    do
      call ps2_remote_poll()
      call process_remote_cmds(exit_req)
      if (exit_req .or. ps2_remote_quit_requested()) exit

      call ps2_pad_poll(0, pad0)
      if (ps2_pad_held(pad0, PAD_START) .and. ps2_pad_held(pad0, PAD_SELECT)) exit

      call render_scene(t_ang, total_batches, wait_vsync=.true.)
      frame = frame + 1
      t_ang = t_ang + dt

      write(line, '(A,I0,A,I0,A,I0)') "FRAME=", frame, " TRIS=", TOTAL_TRIS, " BATCHES=", total_batches
      call ps2_remote_set_state(trim(line))
    end do
  end if

  call ps2_remote_shutdown()
  call ps2_vu1_pkt_free(vu_pkt)
  call packet_free(gif_pkt)
  call ps2_gs_shutdown()
  dummy = dma_channel_shutdown(DMA_CHANNEL_VIF1, 0_c_int)
  call ps2_log_line("__PS2_DONE__ 0")
  stop 0

contains

  logical function detect_remote_mode() result(res)
    integer :: argc, i
    character(len=64) :: arg
    res = .false.
    argc = command_argument_count()
    do i = 1, argc
      call get_command_argument(i, arg)
      if (trim(arg) == "remote") res = .true.
      if (trim(arg) == "bench" .or. trim(arg) == "autotest") then
        res = .false.
        return
      end if
    end do
  end function detect_remote_mode

  subroutine process_remote_cmds(req_exit)
    logical, intent(inout) :: req_exit
    character(len=128) :: cmd, fname
    logical :: has_cmd
    do
      call ps2_remote_pop_cmd(cmd, has_cmd)
      if (.not. has_cmd) exit
      cmd = adjustl(cmd)
      if (index(cmd, "SHOT") == 1) then
        if (len_trim(cmd) > 5) then
          fname = adjustl(cmd(6:))
        else
          fname = "host:vu1_demo.tga"
        end if
        call ps2_gs_screenshot(trim(fname), fb, wait_finish=.true.)
        call ps2_log_line("VU1_DEMO CAPTURE: " // trim(fname))
      else if (trim(cmd) == "QUIT" .or. trim(cmd) == "OSDSYS") then
        req_exit = .true.
      end if
    end do
  end subroutine process_remote_cmds

  subroutine init_globals_buf(max_objs)
    integer, intent(in) :: max_objs
    integer(c_intptr_t) :: raw_addr
    integer :: off_w
    allocate(glob_raw(4 * 15 * max_objs + 16))
    raw_addr = transfer(c_loc(glob_raw(1)), 0_c_intptr_t)
    off_w = 1 + int(mod(64_c_intptr_t - mod(raw_addr, 64_c_intptr_t), 64_c_intptr_t) / 4_c_intptr_t)
    call c_f_pointer(c_loc(glob_raw(off_w)), glob_f, [4, 15, max_objs])
  end subroutine init_globals_buf

  subroutine fill_object_globals(slot, m_model)
    integer, intent(in) :: slot
    real(c_float), intent(in) :: m_model(4, 4)
    real(c_float) :: l1(3), l2(3)

    mat_mvp = matmul(mat_vp, m_model)
    glob_f(:, 1:4, slot) = mat_mvp
    ! Screen scale & offset (XYOFFSET_1 = 2048,2048 from draw_setup_environment)
    glob_f(:, 5, slot) = [ real(SCR_W, c_float) * 0.5_c_float, -real(SCR_H, c_float) * 0.5_c_float, -500000.0_c_float, 0.0_c_float ]
    glob_f(:, 6, slot) = [ 2048.0_c_float + real(SCR_W, c_float) * 0.5_c_float, &
                           2048.0_c_float + real(SCR_H, c_float) * 0.5_c_float, 524000.0_c_float, 0.0_c_float ]
    ! 3x3 rotation part for world-space normals
    glob_f(:, 7, slot) = [ m_model(1,1), m_model(2,1), m_model(3,1), 0.0_c_float ]
    glob_f(:, 8, slot) = [ m_model(1,2), m_model(2,2), m_model(3,2), 0.0_c_float ]
    glob_f(:, 9, slot) = [ m_model(1,3), m_model(2,3), m_model(3,3), 0.0_c_float ]

    l1 = [ 0.55_c_float, 0.80_c_float, 0.65_c_float ]
    l1 = l1 / sqrt(dot_product(l1, l1))
    l2 = [ -0.75_c_float, -0.35_c_float, 0.45_c_float ]
    l2 = l2 / sqrt(dot_product(l2, l2))

    glob_f(:, 10, slot) = [ l1(1), l1(2), l1(3), 0.0_c_float ]
    glob_f(:, 11, slot) = [ 1.15_c_float, 1.08_c_float, 0.96_c_float, 0.0_c_float ]  ! warm key light
    glob_f(:, 12, slot) = [ 0.22_c_float, 0.26_c_float, 0.36_c_float, 1.0_c_float ]  ! cool ambient
    glob_f(:, 13, slot) = [ 255.0_c_float, 255.0_c_float, 255.0_c_float, 255.0_c_float ]
    glob_f(:, 14, slot) = [ l2(1), l2(2), l2(3), 0.0_c_float ]
    glob_f(:, 15, slot) = [ 0.28_c_float, 0.46_c_float, 0.72_c_float, 0.0_c_float ]  ! cool rim fill
  end subroutine fill_object_globals

  subroutine emit_mesh_to_vif1(mesh, glob_slot, batches_accum)
    type(vu_mesh_t), intent(in) :: mesh
    integer, intent(in) :: glob_slot
    integer, intent(inout) :: batches_accum
    integer :: b

    ! Ensure VU1 finishes any prior object before overwriting globals 0..14
    call ps2_vu1_pkt_add_tag(vu_pkt, DMA_TAG_CNT, 0, c_null_ptr, vif1_flushe(), vif1_nop())
    ! Upload per-object globals to VU1 mem 0..14 (non-double-buffered)
    call ps2_vu1_pkt_add_unpack_ref(vu_pkt, 0, c_loc(glob_f(1, 1, glob_slot)), 15, dbl_buf=.false.)

    ! Stream all batches through VU1 double-buffer (XTOP)
    do b = 1, mesh%n_batches
      call ps2_vu1_pkt_add_unpack_ref(vu_pkt, 0, c_loc(mesh%qi(1, 1, b)), mesh%batch_qwc(b), dbl_buf=.true.)
      call ps2_vu1_pkt_add_mscal(vu_pkt, addr=0, do_flush=.true.)
      batches_accum = batches_accum + 1
    end do
  end subroutine emit_mesh_to_vif1

  integer(c_int32_t) function read_ee_reg(addr) result(val)
    !GCC$ ATTRIBUTES NOINLINE :: read_ee_reg
    integer(c_int64_t), intent(in) :: addr
    integer(c_int32_t), pointer, volatile :: regp
    call c_f_pointer(transfer(int(addr, c_intptr_t), c_null_ptr), regp)
    val = regp
  end function read_ee_reg

  subroutine write_ee_reg(addr, val)
    integer(c_int64_t), intent(in) :: addr
    integer(c_int32_t), intent(in) :: val
    integer(c_int32_t), pointer, volatile :: regp
    call c_f_pointer(transfer(int(addr, c_intptr_t), c_null_ptr), regp)
    regp = val
  end subroutine write_ee_reg

  subroutine dump_vu1_qw(tag, qw_idx)
    character(len=*), intent(in) :: tag
    integer, intent(in) :: qw_idx
    integer(c_int64_t) :: base
    character(len=256) :: msg
    base = int(z'1100C000', c_int64_t) + int(qw_idx, c_int64_t) * 16_c_int64_t
    write(msg, '(A,A,I0,A,4(1X,Z8.8))') trim(tag), " qw=", qw_idx, ":", &
      read_ee_reg(base), read_ee_reg(base + 4_c_int64_t), &
      read_ee_reg(base + 8_c_int64_t), read_ee_reg(base + 12_c_int64_t)
    call ps2_log_line(trim(msg))
  end subroutine dump_vu1_qw

  integer function wait_vif1_gif_idle(max_iters) result(rc)
    integer, intent(in) :: max_iters
    integer :: it
    integer(c_int32_t) :: vstat, gstat
    rc = -1
    do it = 1, max_iters
      vstat = iand(read_ee_reg(int(z'10003C00', c_int64_t)), int(z'1F00000F', c_int32_t))
      gstat = iand(read_ee_reg(int(z'10003020', c_int64_t)), int(z'00000E00', c_int32_t))
      if (vstat == 0_c_int32_t .and. gstat == 0_c_int32_t) then
        rc = 0
        return
      end if
    end do
  end function wait_vif1_gif_idle

  subroutine render_scene(ang, batches_out, wait_vsync)
    real(c_float), intent(in) :: ang
    integer, intent(out) :: batches_out
    logical, intent(in) :: wait_vsync
    real(c_float) :: orb_ang, ox, oy, oz
    integer :: i, vif_rc, idle_rc
    integer(c_int) :: qwc_gif, rc

    ! 1. Clear framebuffer + 24-bit Z-buffer on GS (PATH3)
    call packet_reset(gif_pkt)
    q_gif = ps2_packet_data(gif_pkt)
    q_gif = draw_disable_tests(q_gif, 0_c_int, zb)
    q_gif = ps2_gs_clear(q_gif, fb, 12, 18, 38)
    q_gif = draw_enable_tests(q_gif, 0_c_int, zb)
    q_gif = draw_finish(q_gif)
    qwc_gif = ps2_packet_qwords(gif_pkt, q_gif)
    call FlushCache(WRITEBACK_DCACHE)
    rc = dma_channel_send_normal(DMA_CHANNEL_GIF, ps2_packet_data(gif_pkt), qwc_gif, 0_c_int, 0_c_int)
    call draw_wait_finish()

    ! 2. Build VIF1 DMA chain for all 3D geometry via VU1 XGKICK PATH1
    call ps2_vu1_pkt_reset(vu_pkt)
    batches_out = 0

    ! Torus (built in XY plane, gently tilted so ring hole + inner crystal are wide open)
    call make_euler_trs(mat_m, 0.0_c_float, 0.0_c_float, 0.0_c_float, &
                        0.58_c_float + 0.22_c_float * sin(ang), 0.42_c_float * cos(ang * 0.8_c_float), ang * 0.5_c_float, 1.0_c_float)
    call fill_object_globals(1, mat_m)
    call emit_mesh_to_vif1(mesh_torus, 1, batches_out)

    ! Inner faceted Icosahedral Crystal (counter-rotating)
    call make_euler_trs(mat_m, 0.0_c_float, 0.0_c_float, 0.0_c_float, &
                        -ang * 1.1_c_float, -ang * 0.85_c_float, ang * 0.5_c_float, 1.0_c_float)
    call fill_object_globals(2, mat_m)
    call emit_mesh_to_vif1(mesh_ico, 2, batches_out)

    ! 4 Orbiting Octahedra
    do i = 1, NUM_ORBS
      orb_ang = ang * 1.35_c_float + real(i - 1, c_float) * (3.14159265_c_float * 0.5_c_float)
      ox = 2.05_c_float * cos(orb_ang)
      oy = 0.55_c_float * sin(orb_ang * 2.0_c_float)
      oz = 1.95_c_float * sin(orb_ang)
      call make_euler_trs(mat_m, ox, oy, oz, ang * 2.1_c_float + real(i, c_float), &
                          ang * 1.7_c_float, 0.0_c_float, 1.0_c_float)
      call fill_object_globals(2 + i, mat_m)
      call emit_mesh_to_vif1(mesh_oct, 2 + i, batches_out)
    end do

    ! Wait for VU1 + XGKICK PATH1 completion before next frame/screenshot
    call ps2_vu1_pkt_add_flush(vu_pkt)
    qwc_gif = ps2_vu1_pkt_qwords(vu_pkt)
    call ps2_vu1_pkt_send(vu_pkt, wait_done=.true., timeout=50000000, status=vif_rc)
    idle_rc = wait_vif1_gif_idle(5000000)
    if (vif_rc /= 0 .or. idle_rc /= 0) call handle_vif1_timeout(probe_kind=3, pkt_qwc=qwc_gif)

    if (wait_vsync) call graph_wait_vsync()
  end subroutine render_scene

  subroutine handle_vif1_timeout(probe_kind, pkt_qwc)
    integer, intent(in) :: probe_kind
    integer(c_int), intent(in) :: pkt_qwc
    integer(c_int) :: rc
    character(len=256) :: diag_line

    write(diag_line, '(A,I0,A,Z8.8,A,I0,7(1X,A,Z8.8))') "VU1_DEMO TIMEOUT kind=", probe_kind, &
      " pkt_base=", transfer(vu_pkt%base_ptr, 0_c_intptr_t), " pkt_qwc=", pkt_qwc, &
      "D1_CHCR=", read_ee_reg(int(z'10009000', c_int64_t)), &
      "D1_QWC=",  read_ee_reg(int(z'10009020', c_int64_t)), &
      "D1_TADR=", read_ee_reg(int(z'10009030', c_int64_t)), &
      "VIF1_STAT=", read_ee_reg(int(z'10003C00', c_int64_t)), &
      "VIF1_ERR=",  read_ee_reg(int(z'10003C20', c_int64_t)), &
      "VIF1_CYCLE=", read_ee_reg(int(z'10003C40', c_int64_t)), &
      "GIF_STAT=",  read_ee_reg(int(z'10003020', c_int64_t))
    call ps2_log_line(trim(diag_line))
    write(diag_line, '(A,7(1X,A,Z8.8))') "VU1_DEMO VIF1_2:", &
      "VIF1_NUM=",  read_ee_reg(int(z'10003C60', c_int64_t)), &
      "VIF1_CODE=", read_ee_reg(int(z'10003C80', c_int64_t)), &
      "VIF1_BASE=", read_ee_reg(int(z'10003CA0', c_int64_t)), &
      "VIF1_OFST=", read_ee_reg(int(z'10003CB0', c_int64_t)), &
      "VIF1_TOPS=", read_ee_reg(int(z'10003CC0', c_int64_t)), &
      "VIF1_TOP=",  read_ee_reg(int(z'10003CE0', c_int64_t)), &
      "GS_CSR=",    read_ee_reg(int(z'12001000', c_int64_t))
    call ps2_log_line(trim(diag_line))

    ! Reset hung DMA/GIF/VIF1 before touching VU1 memory so PS2Link never wedges
    call write_ee_reg(int(z'10009000', c_int64_t), 0_c_int32_t)
    call write_ee_reg(int(z'10003000', c_int64_t), 1_c_int32_t)
    call write_ee_reg(int(z'10003C10', c_int64_t), 1_c_int32_t)

    if (probe_kind == 1) then
      call dump_vu1_qw("VU1_MEM raw_giftag", 200)
      call dump_vu1_qw("VU1_MEM raw_rgbaq0", 201)
      call dump_vu1_qw("VU1_MEM raw_xyz2_0", 202)
    else if (probe_kind == 2) then
      call dump_vu1_qw("VU1_MEM mvp0", 0)
      call dump_vu1_qw("VU1_MEM b1_cnt", 16)
      call dump_vu1_qw("VU1_MEM b1_gifin", 17)
      call dump_vu1_qw("VU1_MEM ico_gifout", 198)
      call dump_vu1_qw("VU1_MEM ico_v0_rgbaq", 199)
      call dump_vu1_qw("VU1_MEM ico_v0_xyz2", 200)
      call dump_vu1_qw("VU1_MEM ico_v59_rgbaq", 317)
      call dump_vu1_qw("VU1_MEM ico_v59_xyz2", 318)
    else
      call dump_vu1_qw("VU1_MEM mvp0", 0)
      call dump_vu1_qw("VU1_MEM buf0_cnt", 16)
      call dump_vu1_qw("VU1_MEM buf0_gifin", 17)
      call dump_vu1_qw("VU1_MEM buf0_gifout", 270)
      call dump_vu1_qw("VU1_MEM buf0_v0_rgbaq", 271)
      call dump_vu1_qw("VU1_MEM buf0_v0_xyz2", 272)
      call dump_vu1_qw("VU1_MEM buf1_cnt", 512)
      call dump_vu1_qw("VU1_MEM buf1_gifin", 513)
      call dump_vu1_qw("VU1_MEM buf1_gifout", 766)
      call dump_vu1_qw("VU1_MEM buf1_v0_rgbaq", 767)
      call dump_vu1_qw("VU1_MEM buf1_v0_xyz2", 768)
    end if

    call ps2_remote_shutdown()
    call ps2_vu1_pkt_free(vu_pkt)
    call packet_free(gif_pkt)
    call ps2_gs_shutdown()
    rc = dma_channel_shutdown(DMA_CHANNEL_VIF1, 0_c_int)
    call ps2_log_line("__PS2_DONE__ 1")
    stop 0
  end subroutine handle_vif1_timeout

  ! -------------------------------------------------------------------------
  ! Mesh Allocation & Packing into Double-Buffered VU1 Batches
  ! -------------------------------------------------------------------------

  subroutine alloc_vu_mesh(mesh, n_verts)
    type(vu_mesh_t), target, intent(inout) :: mesh
    integer, intent(in) :: n_verts
    integer(c_intptr_t) :: raw_addr
    integer :: nb, off_w, b, rem

    mesh%n_verts = n_verts
    nb = (n_verts + BATCH_VERTS - 1) / BATCH_VERTS
    mesh%n_batches = nb
    allocate(mesh%batch_verts(nb), mesh%batch_qwc(nb))
    allocate(mesh%raw(4 * BATCH_MAX_QW * nb + 16))
    raw_addr = transfer(c_loc(mesh%raw(1)), 0_c_intptr_t)
    off_w = 1 + int(mod(64_c_intptr_t - mod(raw_addr, 64_c_intptr_t), 64_c_intptr_t) / 4_c_intptr_t)
    call c_f_pointer(c_loc(mesh%raw(off_w)), mesh%qf, [4, BATCH_MAX_QW, nb])
    call c_f_pointer(c_loc(mesh%raw(off_w)), mesh%qi, [4, BATCH_MAX_QW, nb])

    rem = n_verts
    do b = 1, nb
      mesh%batch_verts(b) = min(BATCH_VERTS, rem)
      mesh%batch_qwc(b) = 2 + 3 * mesh%batch_verts(b)
      rem = rem - mesh%batch_verts(b)
    end do
  end subroutine alloc_vu_mesh

  subroutine set_batch_headers(mesh)
    type(vu_mesh_t), intent(inout) :: mesh
    integer :: b, nv
    integer(c_int64_t) :: tag_lo, tag_hi, prim_val

    ! PRIM = TRIANGLE(3) | IIP_GOURAUD(8) = 11
    prim_val = 11_c_int64_t
    tag_hi = int(z'51', c_int64_t)  ! reg0=RGBAQ(1), reg1=XYZ2(5)

    do b = 1, mesh%n_batches
      nv = mesh%batch_verts(b)
      mesh%qi(1:3, 1, b) = 0_c_int32_t
      mesh%qi(4, 1, b)   = int(nv, c_int32_t)

      tag_lo = ior(ior(int(nv, c_int64_t), ishft(1_c_int64_t, 15)), &
                   ior(ishft(1_c_int64_t, 46), &
                       ior(ishft(prim_val, 47), ishft(2_c_int64_t, 60))))
      mesh%qi(1, 2, b) = int(iand(tag_lo, int(z'FFFFFFFF', c_int64_t)), c_int32_t)
      mesh%qi(2, 2, b) = int(iand(ishft(tag_lo, -32), int(z'FFFFFFFF', c_int64_t)), c_int32_t)
      mesh%qi(3, 2, b) = int(iand(tag_hi, int(z'FFFFFFFF', c_int64_t)), c_int32_t)
      mesh%qi(4, 2, b) = int(iand(ishft(tag_hi, -32), int(z'FFFFFFFF', c_int64_t)), c_int32_t)
    end do
  end subroutine set_batch_headers

  subroutine write_vertex(mesh, v_idx, pos, nrm, col)
    type(vu_mesh_t), intent(inout) :: mesh
    integer, intent(in) :: v_idx
    real(c_float), intent(in) :: pos(3), nrm(3), col(3)
    integer :: b, local_v, nv

    b = (v_idx - 1) / BATCH_VERTS + 1
    local_v = mod(v_idx - 1, BATCH_VERTS) + 1
    nv = mesh%batch_verts(b)

    mesh%qf(:, 2 + local_v, b)          = [ pos(1), pos(2), pos(3), 1.0_c_float ]
    mesh%qf(:, 2 + nv + local_v, b)     = [ nrm(1), nrm(2), nrm(3), 0.0_c_float ]
    mesh%qf(:, 2 + 2*nv + local_v, b)   = [ col(1), col(2), col(3), 128.0_c_float ]
  end subroutine write_vertex

  subroutine torus_point(u, v, r_maj, r_min, p, n, c)
    real(c_float), intent(in) :: u, v, r_maj, r_min
    real(c_float), intent(out) :: p(3), n(3), c(3)
    real(c_float) :: cu, su, cv, sv, rr
    cu = cos(u); su = sin(u)
    cv = cos(v); sv = sin(v)
    rr = r_maj + r_min * cv
    p = [ rr * cu, rr * su, r_min * sv ]
    n = [ cu * cv, su * cv, sv ]
    c = [ 120.0_c_float + 115.0_c_float * cos(u), &
          125.0_c_float + 110.0_c_float * cos(u + 2.094395_c_float), &
          135.0_c_float + 105.0_c_float * cos(u + 4.188790_c_float) ]
  end subroutine torus_point

  subroutine build_torus_mesh(mesh, r_maj, r_min)
    type(vu_mesh_t), intent(inout) :: mesh
    real(c_float), intent(in) :: r_maj, r_min
    integer :: iu, iv, idx
    real(c_float) :: u0, u1, v0, v1, twopi
    real(c_float) :: p00(3), n00(3), c00(3), p10(3), n10(3), c10(3)
    real(c_float) :: p11(3), n11(3), c11(3), p01(3), n01(3), c01(3)

    call alloc_vu_mesh(mesh, TORUS_TRIS * 3)
    call set_batch_headers(mesh)
    twopi = 2.0_c_float * 3.14159265_c_float
    idx = 0
    do iu = 0, TORUS_U - 1
      u0 = twopi * real(iu, c_float) / real(TORUS_U, c_float)
      u1 = twopi * real(iu + 1, c_float) / real(TORUS_U, c_float)
      do iv = 0, TORUS_V - 1
        v0 = twopi * real(iv, c_float) / real(TORUS_V, c_float)
        v1 = twopi * real(iv + 1, c_float) / real(TORUS_V, c_float)
        call torus_point(u0, v0, r_maj, r_min, p00, n00, c00)
        call torus_point(u1, v0, r_maj, r_min, p10, n10, c10)
        call torus_point(u1, v1, r_maj, r_min, p11, n11, c11)
        call torus_point(u0, v1, r_maj, r_min, p01, n01, c01)

        idx = idx + 1; call write_vertex(mesh, idx, p00, n00, c00)
        idx = idx + 1; call write_vertex(mesh, idx, p10, n10, c10)
        idx = idx + 1; call write_vertex(mesh, idx, p11, n11, c11)

        idx = idx + 1; call write_vertex(mesh, idx, p00, n00, c00)
        idx = idx + 1; call write_vertex(mesh, idx, p11, n11, c11)
        idx = idx + 1; call write_vertex(mesh, idx, p01, n01, c01)
      end do
    end do
  end subroutine build_torus_mesh

  subroutine emit_flat_tri(mesh, idx, p0, p1, p2, col)
    type(vu_mesh_t), intent(inout) :: mesh
    integer, intent(inout) :: idx
    real(c_float), intent(in) :: p0(3), p1(3), p2(3), col(3)
    real(c_float) :: e1(3), e2(3), fn(3), len_fn
    e1 = p1 - p0
    e2 = p2 - p0
    fn(1) = e1(2)*e2(3) - e1(3)*e2(2)
    fn(2) = e1(3)*e2(1) - e1(1)*e2(3)
    fn(3) = e1(1)*e2(2) - e1(2)*e2(1)
    len_fn = sqrt(max(1.0e-8_c_float, dot_product(fn, fn)))
    fn = fn / len_fn
    idx = idx + 1; call write_vertex(mesh, idx, p0, fn, col)
    idx = idx + 1; call write_vertex(mesh, idx, p1, fn, col)
    idx = idx + 1; call write_vertex(mesh, idx, p2, fn, col)
  end subroutine emit_flat_tri

  subroutine build_icosahedron_mesh(mesh, rad)
    type(vu_mesh_t), intent(inout) :: mesh
    real(c_float), intent(in) :: rad
    real(c_float) :: t, inv_len, v(3, 12), col(3)
    integer :: faces(3, 20), f, idx

    t = (1.0_c_float + sqrt(5.0_c_float)) * 0.5_c_float
    inv_len = rad / sqrt(1.0_c_float + t * t)
    v(:, 1)  = [-1.0_c_float,  t, 0.0_c_float] * inv_len
    v(:, 2)  = [ 1.0_c_float,  t, 0.0_c_float] * inv_len
    v(:, 3)  = [-1.0_c_float, -t, 0.0_c_float] * inv_len
    v(:, 4)  = [ 1.0_c_float, -t, 0.0_c_float] * inv_len
    v(:, 5)  = [ 0.0_c_float,-1.0_c_float,  t] * inv_len
    v(:, 6)  = [ 0.0_c_float, 1.0_c_float,  t] * inv_len
    v(:, 7)  = [ 0.0_c_float,-1.0_c_float, -t] * inv_len
    v(:, 8)  = [ 0.0_c_float, 1.0_c_float, -t] * inv_len
    v(:, 9)  = [  t, 0.0_c_float,-1.0_c_float] * inv_len
    v(:, 10) = [  t, 0.0_c_float, 1.0_c_float] * inv_len
    v(:, 11) = [ -t, 0.0_c_float,-1.0_c_float] * inv_len
    v(:, 12) = [ -t, 0.0_c_float, 1.0_c_float] * inv_len

    faces = reshape([ &
       1,12, 6,   1, 6, 2,   1, 2, 8,   1, 8,11,   1,11,12, &
       2, 6,10,   6,12, 5,  12,11, 3,  11, 8, 7,   8, 2, 9, &
       4,10, 5,   4, 5, 3,   4, 3, 7,   4, 7, 9,   4, 9,10, &
       5,10, 6,   3, 5,12,   7, 3,11,   9, 7, 8,  10, 9, 2  ], [3, 20])

    call alloc_vu_mesh(mesh, ICO_TRIS * 3)
    call set_batch_headers(mesh)
    idx = 0
    do f = 1, 20
      col = [ 245.0_c_float, 175.0_c_float + 45.0_c_float * sin(real(f, c_float)), &
              55.0_c_float + 55.0_c_float * cos(real(f, c_float)) ]
      call emit_flat_tri(mesh, idx, v(:, faces(1, f)), v(:, faces(2, f)), v(:, faces(3, f)), col)
    end do
  end subroutine build_icosahedron_mesh

  subroutine build_octahedron_mesh(mesh, rad)
    type(vu_mesh_t), intent(inout) :: mesh
    real(c_float), intent(in) :: rad
    real(c_float) :: v(3, 6), col(3)
    integer :: faces(3, 8), f, idx

    v(:, 1) = [ rad, 0.0_c_float, 0.0_c_float ]
    v(:, 2) = [-rad, 0.0_c_float, 0.0_c_float ]
    v(:, 3) = [ 0.0_c_float, rad * 1.35_c_float, 0.0_c_float ]
    v(:, 4) = [ 0.0_c_float,-rad * 1.35_c_float, 0.0_c_float ]
    v(:, 5) = [ 0.0_c_float, 0.0_c_float, rad ]
    v(:, 6) = [ 0.0_c_float, 0.0_c_float,-rad ]

    faces = reshape([ &
       1,3,5,  5,3,2,  2,3,6,  6,3,1, &
       5,4,1,  2,4,5,  6,4,2,  1,4,6 ], [3, 8])

    call alloc_vu_mesh(mesh, OCT_TRIS * 3)
    call set_batch_headers(mesh)
    idx = 0
    do f = 1, 8
      col = [ 90.0_c_float + 40.0_c_float * mod(f, 2), 235.0_c_float, 240.0_c_float ]
      call emit_flat_tri(mesh, idx, v(:, faces(1, f)), v(:, faces(2, f)), v(:, faces(3, f)), col)
    end do
  end subroutine build_octahedron_mesh

  ! -------------------------------------------------------------------------
  ! Column-major 4x4 Matrix Math
  ! -------------------------------------------------------------------------

  subroutine make_perspective(m, fovy_rad, aspect, zn, zf)
    real(c_float), intent(out) :: m(4,4)
    real(c_float), intent(in) :: fovy_rad, aspect, zn, zf
    real(c_float) :: f
    m = 0.0_c_float
    f = 1.0_c_float / tan(fovy_rad * 0.5_c_float)
    m(1,1) = f / aspect
    m(2,2) = f
    m(3,3) = (zf + zn) / (zn - zf)
    m(3,4) = (2.0_c_float * zf * zn) / (zn - zf)
    m(4,3) = -1.0_c_float
  end subroutine make_perspective

  subroutine make_lookat(m, eye, target, up)
    real(c_float), intent(out) :: m(4,4)
    real(c_float), intent(in) :: eye(3), target(3), up(3)
    real(c_float) :: f(3), s(3), u(3)

    f = target - eye
    f = f / sqrt(dot_product(f, f))
    s(1) = f(2)*up(3) - f(3)*up(2)
    s(2) = f(3)*up(1) - f(1)*up(3)
    s(3) = f(1)*up(2) - f(2)*up(1)
    s = s / sqrt(dot_product(s, s))
    u(1) = s(2)*f(3) - s(3)*f(2)
    u(2) = s(3)*f(1) - s(1)*f(3)
    u(3) = s(1)*f(2) - s(2)*f(1)

    m = 0.0_c_float
    m(1, 1:3) = s
    m(2, 1:3) = u
    m(3, 1:3) = -f
    m(1, 4) = -dot_product(s, eye)
    m(2, 4) = -dot_product(u, eye)
    m(3, 4) =  dot_product(f, eye)
    m(4, 4) = 1.0_c_float
  end subroutine make_lookat

  subroutine make_euler_trs(m, tx, ty, tz, rx, ry, rz, sc)
    real(c_float), intent(out) :: m(4,4)
    real(c_float), intent(in) :: tx, ty, tz, rx, ry, rz, sc
    real(c_float) :: cx, sx, cy, sy, cz, sz

    cx = cos(rx); sx = sin(rx)
    cy = cos(ry); sy = sin(ry)
    cz = cos(rz); sz = sin(rz)

    m = 0.0_c_float
    m(1,1) = sc * (cy * cz)
    m(2,1) = sc * (cy * sz)
    m(3,1) = sc * (-sy)
    m(1,2) = sc * (sx * sy * cz - cx * sz)
    m(2,2) = sc * (sx * sy * sz + cx * cz)
    m(3,2) = sc * (sx * cy)
    m(1,3) = sc * (cx * sy * cz + sx * sz)
    m(2,3) = sc * (cx * sy * sz - sx * cz)
    m(3,3) = sc * (cx * cy)
    m(1,4) = tx
    m(2,4) = ty
    m(3,4) = tz
    m(4,4) = 1.0_c_float
  end subroutine make_euler_trs

end program vu1_demo_main
