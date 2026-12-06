!! Real-time Multi-Resolution PS2 SDF Renderer (`480p`, `720p`, `1080i` + GT4 Jitter)
!! + Trimesh Physics Demo (`cabra-lat/sdf-fortran` + `ps2sdk`)
module sdf_ps2_demo
  use, intrinsic :: iso_c_binding
  use, intrinsic :: iso_fortran_env, only: int32, int64, real32
  use ps2sdk
  use sdf_core
  use ps2_sdf
  use ps2_sdf_gs
  implicit none
  private

  public :: sdf_ps2_run

  integer, parameter :: MAX_SN_V = 4096, MAX_SN_T = 8192
  integer, parameter :: SP_SEG = 16, SP_RING = 10
  integer, parameter :: SP_NV = 2 + (SP_RING - 1) * SP_SEG
  integer, parameter :: SP_NT = 2 * SP_SEG * (SP_RING - 1)
  integer, parameter :: NC = 3
  integer, parameter :: NV_M = 6, NT_M = 8, NE_M = 12
  integer, parameter :: FLOOR_ROWS = 11

  real(real32), parameter :: FLOOR_Y = -1.18_real32
  real(real32), parameter :: ORB_R   =  0.29_real32
  real(real32), parameter :: HERO_R  =  1.38_real32
  real(real32), parameter :: TAN_FOV =  0.42_real32
  real(real32), parameter :: ZERO_C(3) = [0.0_real32, 0.0_real32, 0.0_real32]

  type, bind(C) :: shade_params_t
    real(c_float) :: hero_c(3)
    real(c_float) :: hero_rot(3, 3)
    real(c_float) :: cam_pos(3)
    real(c_float) :: cam_rgt(3)
    real(c_float) :: cam_upv(3)
    real(c_float) :: cam_fwd(3)
    real(c_float) :: ldir(3)
    real(c_float) :: floor_y
    real(c_float) :: scr_w
    real(c_float) :: scr_h
    real(c_float) :: aspect
    real(c_float) :: tan_fov
  end type shade_params_t

  type :: camera_t
    real(real32) :: pos(3)    = [0.0_real32, 0.0_real32, 0.0_real32]
    real(real32) :: target(3) = [0.42_real32, -0.15_real32, 0.00_real32]
    real(real32) :: fwd(3)    = [0.0_real32, 0.0_real32, -1.0_real32]
    real(real32) :: rgt(3)    = [1.0_real32, 0.0_real32, 0.0_real32]
    real(real32) :: upv(3)    = [0.0_real32, 1.0_real32, 0.0_real32]
    real(real32) :: yaw       = 0.0_real32
    real(real32) :: pitch     = 0.275_real32
    real(real32) :: dist      = 5.40_real32
    real(real32) :: roll      = 0.0_real32
    real(real32) :: tan_fov   = TAN_FOV
  end type camera_t

  type :: mesh_buf_t
    integer :: cap_v = 0
    integer :: cap_t = 0
    integer :: nv = 0
    integer :: nt = 0
    real(real32),       allocatable :: pos(:, :)
    real(real32),       allocatable :: nrm(:, :)
    real(real32),       allocatable :: mat(:)
    integer(c_int32_t), allocatable :: tris(:, :)
    integer(c_int32_t), allocatable :: x16(:), y16(:), rx16(:), ry16(:)
    integer(c_int64_t), allocatable :: rgbaq_m(:), xyzf_m(:)
    integer(c_int64_t), allocatable :: rgbaq_r(:), xyzf_r(:)
  end type mesh_buf_t

  type :: orb_sim_t
    real(real32)   :: pos(3)        = [ 0.82_real32,  0.42_real32,  0.22_real32]
    real(real32)   :: vel(3)        = [ 2.65_real32, -0.85_real32, -0.04_real32]
    real(real32)   :: collider_c(3) = [ 1.62_real32, -0.34_real32,  0.15_real32]
    integer(c_int) :: impact_flash  = 0
    integer(c_int) :: dims_m(3)     = [19_c_int, 19_c_int, 19_c_int]
    integer(c_int) :: g_dims(3, 1)  = 0
    integer(c_int) :: g_off(1)      = 0
    integer(c_int) :: oct_i(3, NT_M)
    integer        :: edge_idx(2, NE_M)
    real(real32)   :: oct_v(3, NV_M)
    real(real32)   :: coll_grid(19 * 19 * 19)
    real(real32)   :: vorg(3, 1), vspc(3, 1)
    type(sdf_grid_bank_t) :: phys_bank
  end type orb_sim_t

  type :: hud_stats_t
    type(ps2_hud_state_t) :: mg
    integer(c_int64_t)    :: prev_tk  = 0_c_int64_t
    real(real32)          :: fps      = 60.0_real32
    real(real32)          :: cpu_ms   = 0.0_real32
    real(real32)          :: max_ms   = 0.0_real32
    real(real32)          :: p_imp_ms = 0.0_real32
    real(real32)          :: p_orb_ms = 0.0_real32
    real(real32)          :: p_up_ms  = 0.0_real32
    real(real32)          :: p_gs_ms  = 0.0_real32
  end type hud_stats_t

  type :: floor_cache_t
    real(real32) :: ul(FLOOR_ROWS), vl(FLOOR_ROWS), zcl(FLOOR_ROWS)
    real(real32) :: ur(FLOOR_ROWS), vr(FLOOR_ROWS), zcr(FLOOR_ROWS)
    integer      :: x16l(FLOOR_ROWS), y16l(FLOOR_ROWS), x16r(FLOOR_ROWS), y16r(FLOOR_ROWS)
    integer      :: rgb(3, FLOOR_ROWS)
    integer      :: py_horizon = 200
    integer      :: py_fog_end = 370
  end type floor_cache_t

  type :: scene_state_t
    type(camera_t)        :: cam
    type(mesh_buf_t)      :: hero_mesh
    type(mesh_buf_t)      :: orb_mesh
    type(orb_sim_t)       :: orb
    type(hud_stats_t)     :: hud
    type(floor_cache_t)   :: floor
    type(ps2_sdf_scene_t) :: ps2_sc
    type(ps2_pad_t)       :: pad0, pad1
    integer(c_int)        :: ops(NC)
    real(real32)          :: nd(SDF_NODE_STRIDE, NC), mats(NC)
    real(real32)          :: sp_u_pos(3, SP_NV), sp_u_nrm(3, SP_NV)
    real(real32)          :: hero_c(3)        = [-0.45_real32, 0.14_real32, 0.00_real32]
    real(real32)          :: hero_rot(3, 3)   = 0.0_real32
    real(real32)          :: morph_off(3)     = 0.0_real32
    real(real32)          :: cur_morph_w(3)   = 0.0_real32
    real(real32)          :: cur_rcav         = 0.66_real32
    real(real32)          :: cur_rcor         = 0.34_real32
    real(real32)          :: ldir(3)          = [0.65_real32, 0.88_real32, 0.58_real32]
    real(real32)          :: t_anim           = 0.0_real32
    real(real32)          :: dt               = 0.033_real32
    integer               :: sn_grid_n        = 12
    integer               :: cur_rmode        = GS_RES_1080I
    integer               :: debug_mode       = 1
    logical               :: manual_morph     = .false.
    logical               :: paused_anim      = .false.
    logical               :: use_1080i_jitter = .true.
    logical               :: gs_inited        = .false.
    integer(c_int64_t)    :: hz               = 1_c_int64_t
  end type scene_state_t

  interface
    subroutine c_ps2_mesh_shade_project(nv, pos_local, nrm_local, mat_arr, params, &
        out_x16, out_y16, out_rx16, out_ry16, &
        out_rgbaq_m, out_xyzf_m, out_rgbaq_r, out_xyzf_r) &
        bind(C, name="ps2_mesh_shade_project_c")
      import :: c_int32_t, c_int64_t, c_float, shade_params_t
      integer(c_int32_t),   value       :: nv
      real(c_float),        intent(in)  :: pos_local(*), nrm_local(*), mat_arr(*)
      type(shade_params_t), intent(in)  :: params
      integer(c_int32_t),   intent(out) :: out_x16(*), out_y16(*), out_rx16(*), out_ry16(*)
      integer(c_int64_t),   intent(out) :: out_rgbaq_m(*), out_xyzf_m(*), out_rgbaq_r(*), out_xyzf_r(*)
    end subroutine c_ps2_mesh_shade_project
  end interface

contains

  subroutine mesh_buf_alloc(mb, cap_v, cap_t)
    type(mesh_buf_t), intent(inout) :: mb
    integer,          intent(in)    :: cap_v, cap_t
    mb%cap_v = cap_v
    mb%cap_t = cap_t
    mb%nv = 0
    mb%nt = 0
    allocate(mb%pos(3, cap_v), mb%nrm(3, cap_v), mb%mat(cap_v))
    allocate(mb%tris(3, cap_t))
    allocate(mb%x16(cap_v), mb%y16(cap_v), mb%rx16(cap_v), mb%ry16(cap_v))
    allocate(mb%rgbaq_m(cap_v), mb%xyzf_m(cap_v), mb%rgbaq_r(cap_v), mb%xyzf_r(cap_v))
  end subroutine mesh_buf_alloc

  subroutine init_scene_state(sc)
    type(scene_state_t), intent(inout) :: sc
    integer(c_int) :: st

    call mesh_buf_alloc(sc%hero_mesh, MAX_SN_V, MAX_SN_T)
    call mesh_buf_alloc(sc%orb_mesh, SP_NV, SP_NT)

    associate (orb => sc%orb, cam => sc%cam)
      orb%collider_c = [1.62_real32, -0.34_real32, 0.15_real32]
      orb%oct_v = reshape([ &
         0.82_real32, 0.00_real32, 0.00_real32, -0.82_real32, 0.00_real32, 0.00_real32, &
         0.00_real32, 0.90_real32, 0.00_real32,  0.00_real32,-0.84_real32, 0.00_real32, &
         0.00_real32, 0.00_real32, 0.82_real32,  0.00_real32, 0.00_real32,-0.82_real32 ], [3, NV_M])
      orb%oct_v(1, :) = orb%oct_v(1, :) + orb%collider_c(1)
      orb%oct_v(2, :) = orb%oct_v(2, :) + orb%collider_c(2)
      orb%oct_v(3, :) = orb%oct_v(3, :) + orb%collider_c(3)
      orb%oct_i = reshape([ &
         0, 2, 4,   4, 1, 2,   1, 2, 5,   5, 0, 2, &
         4, 3, 0,   1, 4, 3,   5, 3, 1,   0, 5, 3 ], [3, NT_M])
      orb%edge_idx = reshape([ &
         1,3, 3,2, 2,4, 4,1,  5,3, 3,6, 6,4, 4,5,  1,5, 5,2, 2,6, 6,1 ], [2, NE_M])

      orb%dims_m = [19_c_int, 19_c_int, 19_c_int]
      st = compute_mesh_bounds_f32(orb%oct_v, int(NV_M, c_int), orb%dims_m, 0.45_real32, &
                                   orb%vorg(:, 1), orb%vspc(:, 1))
      st = voxelize_mesh_f32(orb%oct_v, int(NV_M, c_int), orb%oct_i, int(NT_M, c_int), &
                             orb%dims_m, orb%vorg(:, 1), orb%vspc(:, 1), 2_c_int, 2_c_int, orb%coll_grid)
      orb%g_dims(:, 1) = orb%dims_m
      orb%g_off(1) = 0_c_int
      st = build_and_validate_grid_bank(orb%coll_grid, size(orb%coll_grid, kind=c_int), &
        orb%g_off, orb%g_dims, orb%vorg, orb%vspc, 1_c_int, orb%phys_bank)

      sc%ops  = [SDF_PRIM_ROUND_BOX, SDF_PRIM_SPHERE, SDF_OP_SMOOTH_SUBTRACT]
      sc%mats = [1.0_real32, 2.0_real32, 1.0_real32]
      call init_unit_sphere(sc%sp_u_pos, sc%sp_u_nrm, sc%orb_mesh)

      cam%target  = [0.42_real32,-0.15_real32, 0.00_real32]
      cam%yaw     = 0.0_real32
      cam%pitch   = 0.275_real32
      cam%dist    = 5.40_real32
      cam%roll    = 0.0_real32
      cam%tan_fov = TAN_FOV

      sc%morph_off        = 0.0_real32
      sc%manual_morph     = .false.
      sc%paused_anim      = .false.
      sc%use_1080i_jitter = .true.
      sc%sn_grid_n        = 12
      sc%cur_rmode        = GS_RES_1080I
      sc%ldir             = [0.65_real32, 0.88_real32, 0.58_real32]
      sc%ldir             = sc%ldir / sqrt(dot_product(sc%ldir, sc%ldir))
      sc%hero_c           = [-0.45_real32, 0.14_real32, 0.00_real32]
      sc%dt               = 0.033_real32
      orb%pos             = [ 0.82_real32,  0.42_real32,  0.22_real32]
      orb%vel             = [ 2.65_real32, -0.85_real32, -0.04_real32]
      sc%t_anim           = 0.0_real32
      sc%gs_inited        = .false.
      sc%debug_mode       = 1
    end associate
    call ps2_hud_init(sc%hud%mg, HUD_MANGOHUD)
    call sdf_gs_set_1080i_jitter(sc%use_1080i_jitter)
    call compute_cam_basis(sc%cam)
  end subroutine init_scene_state

  subroutine sdf_ps2_run()
    type(scene_state_t), allocatable :: sc
    integer(c_int) :: st, dummy
    integer(c_int64_t) :: tk1
    logical :: exit_req

    call ps2_log_line("SDF_PS2: initializing IOP + PAD + REMOTE + timers + COP2 VU0 + multi-res GS...")
    call ps2_iop_init_sio()
    call ps2_pad_init()
    call ps2_remote_init()
    call ps2_fortran_timers_init()

    allocate(sc)
    sc%hz = max(1_c_int64_t, ps2_timer_hz())
    call init_scene_state(sc)

    exit_req = .false.
    call process_remote_cmds(sc, exit_req)

    if (.not. exit_req) then
      if (.not. sc%gs_inited) then
        call sdf_gs_init(sc%cur_rmode)
        sc%gs_inited = .true.
      end if
      call compute_cam_basis(sc%cam)
      call precompute_floor_mesh(sc%cam, sc%floor)
      call update_scene_nodes(sc, sc%t_anim)
      call ps2_sdf_prepare(sc%ops, sc%nd, sc%mats, int(NC, c_int), sc%ps2_sc, st)
      call render_impostors_and_gs(sc, tk1)
      call publish_remote_state(sc)
      call ps2_log_line("SDF_PS2 PLAY: live single-ELF mode (L-Stick/D-Pad+L1/R1=sphere, " // &
        "R-Stick/Pad1=cam, L2/R2=roll, Tri=res, Sq=grid, Sel=HUD/wire, Start+Sel or QUIT=exit)")

      do
        call ps2_remote_poll()
        call process_remote_cmds(sc, exit_req)
        if (exit_req .or. ps2_remote_quit_requested()) exit
        if (.not. sc%gs_inited) then
          call sdf_gs_init(sc%cur_rmode)
          sc%gs_inited = .true.
        end if
        call ps2_pad_poll(0, sc%pad0)
        call ps2_pad_poll(1, sc%pad1)
        call apply_pad_controls(sc)
        if (.not. sc%paused_anim) sc%t_anim = sc%t_anim + 0.032_real32
        call compute_cam_basis(sc%cam)
        call precompute_floor_mesh(sc%cam, sc%floor)
        call step_orb_physics(sc%orb, sc%hero_c, sc%dt)
        call update_scene_nodes(sc, sc%t_anim)
        call ps2_sdf_prepare(sc%ops, sc%nd, sc%mats, int(NC, c_int), sc%ps2_sc, st)
        call render_impostors_and_gs(sc, tk1)
        call publish_remote_state(sc)
        if (ps2_pad_held(sc%pad0, PAD_START) .and. ps2_pad_held(sc%pad0, PAD_SELECT)) exit
      end do
    end if

    call ps2_remote_shutdown()
    dummy = dma_channel_shutdown(DMA_CHANNEL_GIF, 0_c_int)
    call ps2_log_line("__PS2_DONE__ 0")
  end subroutine sdf_ps2_run

  subroutine process_remote_cmds(sc, exit_req)
    type(scene_state_t), intent(inout) :: sc
    logical,             intent(inout) :: exit_req
    character(len=128) :: rcmd, sname
    logical :: has_cmd
    integer :: val, ios, save_dbg

    do
      call ps2_remote_pop_cmd(rcmd, has_cmd)
      if (.not. has_cmd) exit
      rcmd = adjustl(rcmd)
      if (trim(rcmd) == "BENCH") then
        save_dbg = sc%debug_mode
        sc%debug_mode = 0
        call run_mode_suite(sc, GS_RES_480P,  "480p (640x448 PSM32)",               30, "host:pose_480p.tga", &
          0.75_real32, -0.25_real32, 0.28_real32, -0.14_real32)
        call run_mode_suite(sc, GS_RES_720P,  "720p (640x720 MAGH=1 -> 1280x720p)",  30, "host:pose_720p.tga", &
          1.65_real32,  0.55_real32, 0.42_real32,  0.22_real32)
        call run_mode_suite(sc, GS_RES_1080I, "1080i (960x540 MAGH=1 -> 1920x1080i)", 60, "host:pose_1.tga", &
          2.45_real32, -0.42_real32, 0.24_real32,  0.17_real32)
        call capture_filmstrip_seq(sc)
        sc%debug_mode = save_dbg
        sc%hud%prev_tk = 0_c_int64_t
        sc%gs_inited = .false.
      else if (trim(rcmd) == "FILMSTRIP") then
        save_dbg = sc%debug_mode
        call capture_filmstrip_seq(sc)
        sc%debug_mode = save_dbg
        sc%hud%prev_tk = 0_c_int64_t
        sc%gs_inited = .false.
      else if (index(rcmd, "SHOT") == 1) then
        if (len_trim(rcmd) > 5) then
          sname = adjustl(rcmd(6:))
        else
          sname = "host:remote_shot.tga"
        end if
        call sdf_gs_capture_tga(trim(sname))
        call ps2_log_line("SDF_PS2 CAPTURE: " // trim(sname) // " saved")
      else if (index(rcmd, "HUD ") == 1) then
        read(rcmd(5:), *, iostat=ios) val
        if (ios == 0) sc%debug_mode = max(0, min(3, val))
      else if (index(rcmd, "GRID ") == 1) then
        read(rcmd(6:), *, iostat=ios) val
        if (ios == 0 .and. (val == 12 .or. val == 16)) sc%sn_grid_n = val
      else if (index(rcmd, "RES ") == 1) then
        read(rcmd(5:), *, iostat=ios) val
        if (ios == 0 .and. val >= 1 .and. val <= 3) then
          sc%cur_rmode = val
          call sdf_gs_init(sc%cur_rmode)
          sc%gs_inited = .true.
        end if
      else if (index(rcmd, "JITTER") == 1) then
        if (len_trim(rcmd) > 7) then
          read(rcmd(8:), *, iostat=ios) val
          if (ios == 0) sc%use_1080i_jitter = (val /= 0)
        else
          sc%use_1080i_jitter = .not. sc%use_1080i_jitter
        end if
        call sdf_gs_set_1080i_jitter(sc%use_1080i_jitter)
      else if (trim(rcmd) == "RESET") then
        sc%cam%yaw = 0.0_real32; sc%cam%pitch = 0.275_real32
        sc%cam%dist = 5.40_real32; sc%cam%roll = 0.0_real32
        sc%morph_off = 0.0_real32; sc%manual_morph = .false.; sc%paused_anim = .false.
      else if (trim(rcmd) == "PAUSE") then
        sc%paused_anim = .not. sc%paused_anim
      else if (trim(rcmd) == "QUIT" .or. trim(rcmd) == "OSDSYS") then
        exit_req = .true.
      end if
    end do
  end subroutine process_remote_cmds

  subroutine publish_remote_state(sc)
    type(scene_state_t), intent(in) :: sc
    character(len=240) :: st_buf
    integer :: roll_deg

    associate (hud => sc%hud, hm => sc%hero_mesh, om => sc%orb_mesh)
      roll_deg = nint(sc%cam%roll * 57.29578_real32)
      write(st_buf, '(A,F4.1,A,F5.1,A,F5.1,A,F4.1,A,F4.1,A,F4.1,A,I0,A,I0,A,I0,A,I0,A,I0,A,I0,A,I0)') &
        "FPS=", min(99.9_real32, hud%fps), &
        " CPU=", min(999.9_real32, hud%cpu_ms), &
        "MS MAX=", min(999.9_real32, hud%max_ms), &
        "MS MESH=", min(99.9_real32, hud%p_imp_ms), &
        " SH=", min(99.9_real32, hud%p_up_ms), &
        " GS=", min(99.9_real32, hud%p_gs_ms), &
        " RES=", sc%cur_rmode, &
        " G=", sc%sn_grid_n, &
        " DBG=", sc%debug_mode, &
        " JIT=", merge(1, 0, sc%use_1080i_jitter), &
        " V=", hm%nv + om%nv, &
        " T=", hm%nt + om%nt, &
        " ROLL=", roll_deg
    end associate
    call ps2_remote_set_state(trim(st_buf))
  end subroutine publish_remote_state

  subroutine run_mode_suite(sc, rmode, label, n_bench, capture_path, cap_ang, cap_yaw, cap_pitch, cap_roll)
    type(scene_state_t), intent(inout) :: sc
    integer,             intent(in)    :: rmode, n_bench
    character(len=*),    intent(in)    :: label, capture_path
    real(real32),        intent(in)    :: cap_ang, cap_yaw, cap_pitch, cap_roll
    real(real32) :: sum_cpu_ms, sum_frame_ms, max_cpu_ms, cpu_ms, frame_ms
    integer(c_int64_t) :: tk0, tk1, tk2
    integer(c_int) :: st
    integer :: f
    character(len=256) :: msg

    call sdf_gs_init(rmode)
    call sdf_gs_set_1080i_jitter(sc%use_1080i_jitter)

    associate (orb => sc%orb, cam => sc%cam, hud => sc%hud, hm => sc%hero_mesh)
      orb%pos = [ 0.82_real32,  0.42_real32,  0.22_real32]
      orb%vel = [ 2.65_real32, -0.85_real32, -0.04_real32]
      orb%impact_flash = 0
      sum_cpu_ms = 0.0_real32; sum_frame_ms = 0.0_real32; max_cpu_ms = 0.0_real32

      do f = 1, n_bench
        sc%t_anim = real(f - 1, real32) * 0.045_real32
        tk0 = ps2_timer_ticks()
        cam%yaw   = 0.55_real32 * sin(sc%t_anim * 0.7_real32)
        cam%pitch = 0.28_real32 + 0.12_real32 * sin(sc%t_anim * 0.5_real32)
        cam%roll  = 0.22_real32 * sin(sc%t_anim * 0.9_real32)
        call compute_cam_basis(cam)
        call precompute_floor_mesh(cam, sc%floor)
        call step_orb_physics(orb, sc%hero_c, sc%dt)
        call update_scene_nodes(sc, sc%t_anim)
        call ps2_sdf_prepare(sc%ops, sc%nd, sc%mats, int(NC, c_int), sc%ps2_sc, st)
        call render_impostors_and_gs(sc, tk1)
        tk2 = ps2_timer_ticks()

        cpu_ms   = real(tk1 - tk0, real32) * 1000.0_real32 / real(sc%hz, real32)
        frame_ms = real(tk2 - tk0, real32) * 1000.0_real32 / real(sc%hz, real32)
        sum_cpu_ms   = sum_cpu_ms + cpu_ms
        sum_frame_ms = sum_frame_ms + frame_ms
        max_cpu_ms   = max(max_cpu_ms, cpu_ms)
      end do

      write(msg, '(A,A,A,F6.2,A,F5.2,A,F5.2,A,F5.2,A,I0,A,I0,A,F6.2,A,F6.2,A,F6.2,A)') &
        "SDF_PS2 BENCH [", trim(label), "]: avg_cpu=", sum_cpu_ms / real(n_bench, real32), &
        " ms (mesh=", hud%p_imp_ms, " sh=", hud%p_up_ms, " gs=", hud%p_gs_ms, &
        " V=", hm%nv, " T=", hm%nt, ") max=", max_cpu_ms, &
        " ms | vsync=", sum_frame_ms / real(n_bench, real32), " ms (", &
        (1000.0_real32 * real(n_bench, real32)) / max(0.01_real32, sum_frame_ms), " fps)"
      call ps2_log_line(trim(msg))

      orb%pos = [ 0.82_real32,  0.42_real32,  0.22_real32]
      orb%vel = [ 2.65_real32, -0.85_real32, -0.04_real32]
      orb%impact_flash = 0
      do f = 1, 20
        call step_orb_physics(orb, sc%hero_c, sc%dt)
      end do
      sc%t_anim = cap_ang
      cam%yaw   = cap_yaw
      cam%pitch = cap_pitch
      cam%roll  = cap_roll
      call compute_cam_basis(cam)
      call precompute_floor_mesh(cam, sc%floor)
      call update_scene_nodes(sc, sc%t_anim)
      call ps2_sdf_prepare(sc%ops, sc%nd, sc%mats, int(NC, c_int), sc%ps2_sc, st)
      call render_impostors_and_gs(sc, tk1)
      call sdf_gs_capture_tga(capture_path)
      call ps2_log_line("SDF_PS2 CAPTURE: " // trim(capture_path) // " saved")
    end associate
  end subroutine run_mode_suite

  subroutine compute_cam_basis(cam)
    type(camera_t), intent(inout) :: cam
    real(real32) :: wup(3), cp, sp, cy, sy, cr, sr, r0(3), u0(3)

    associate (pos => cam%pos, tgt => cam%target, fwd => cam%fwd, &
               rgt => cam%rgt, upv => cam%upv)
      cp = cos(cam%pitch); sp = sin(cam%pitch)
      cy = cos(cam%yaw);   sy = sin(cam%yaw)
      pos = tgt + [cam%dist * cp * sy, cam%dist * sp, cam%dist * cp * cy]
      fwd = tgt - pos
      fwd = fwd / max(1.0e-8_real32, sqrt(dot_product(fwd, fwd)))
      wup = [0.0_real32, 1.0_real32, 0.0_real32]
      r0 = [fwd(2)*wup(3) - fwd(3)*wup(2), &
            fwd(3)*wup(1) - fwd(1)*wup(3), &
            fwd(1)*wup(2) - fwd(2)*wup(1)]
      r0 = r0 / max(1.0e-8_real32, sqrt(dot_product(r0, r0)))
      u0 = [r0(2)*fwd(3) - r0(3)*fwd(2), &
            r0(3)*fwd(1) - r0(1)*fwd(3), &
            r0(1)*fwd(2) - r0(2)*fwd(1)]
      cr = cos(cam%roll); sr = sin(cam%roll)
      rgt = cr * r0 + sr * u0
      upv = -sr * r0 + cr * u0
    end associate
  end subroutine compute_cam_basis

  subroutine apply_pad_controls(sc)
    type(scene_state_t), intent(inout) :: sc
    real(real32) :: lx, ly, rx, ry, c_rx, c_ry, z_axis

    associate (pad0 => sc%pad0, pad1 => sc%pad1, cam => sc%cam)
      lx = real(pad0%lx - 128, real32) / 128.0_real32
      ly = real(pad0%ly - 128, real32) / 128.0_real32
      rx = real(pad0%rx - 128, real32) / 128.0_real32
      ry = real(pad0%ry - 128, real32) / 128.0_real32
      if (abs(lx) < 0.14_real32) lx = 0.0_real32
      if (abs(ly) < 0.14_real32) ly = 0.0_real32
      if (abs(rx) < 0.14_real32) rx = 0.0_real32
      if (abs(ry) < 0.14_real32) ry = 0.0_real32

      ! Pad 0 Left Stick / D-Pad + L1/R1: steer carving plasma sphere through cube
      if (ps2_pad_held(pad0, PAD_LEFT))  lx = -0.8_real32
      if (ps2_pad_held(pad0, PAD_RIGHT)) lx =  0.8_real32
      if (ps2_pad_held(pad0, PAD_UP))    ly = -0.8_real32
      if (ps2_pad_held(pad0, PAD_DOWN))  ly =  0.8_real32
      if (lx /= 0.0_real32 .or. ly /= 0.0_real32 .or. &
          ps2_pad_held(pad0, PAD_L1) .or. ps2_pad_held(pad0, PAD_R1)) then
        sc%manual_morph = .true.
        sc%morph_off(1) = max(-1.05_real32, min(1.05_real32, sc%morph_off(1) + lx * 0.045_real32))
        sc%morph_off(2) = max(-0.85_real32, min(0.85_real32, sc%morph_off(2) - ly * 0.045_real32))
        if (ps2_pad_held(pad0, PAD_L1)) sc%morph_off(3) = max(-0.95_real32, sc%morph_off(3) - 0.045_real32)
        if (ps2_pad_held(pad0, PAD_R1)) sc%morph_off(3) = min( 0.95_real32, sc%morph_off(3) + 0.045_real32)
      end if

      ! Pad 0 Right Stick OR Pad 1 Left Stick: orbit camera yaw & pitch
      c_rx = rx; c_ry = ry
      if (pad1%connected) then
        if (abs(pad1%lx - 128) > 18) c_rx = real(pad1%lx - 128, real32) / 128.0_real32
        if (abs(pad1%ly - 128) > 18) c_ry = real(pad1%ly - 128, real32) / 128.0_real32
      end if
      cam%yaw   = cam%yaw + c_rx * 0.042_real32
      cam%pitch = max(0.06_real32, min(0.95_real32, cam%pitch + c_ry * 0.032_real32))

      ! L2 / R2 (Pad 0 or Pad 1): smooth camera roll
      if (ps2_pad_held(pad0, PAD_L2) .or. ps2_pad_held(pad1, PAD_L2)) cam%roll = cam%roll - 0.035_real32
      if (ps2_pad_held(pad0, PAD_R2) .or. ps2_pad_held(pad1, PAD_R2)) cam%roll = cam%roll + 0.035_real32

      ! Pad 1 L1/R1 or Right Stick Y, or Pad 0 L3/R3: camera zoom
      if (ps2_pad_held(pad0, PAD_L3) .or. ps2_pad_held(pad1, PAD_L1)) &
        cam%dist = max(3.20_real32, cam%dist - 0.08_real32)
      if (ps2_pad_held(pad0, PAD_R3) .or. ps2_pad_held(pad1, PAD_R1)) &
        cam%dist = min(8.50_real32, cam%dist + 0.08_real32)
      if (pad1%connected) then
        z_axis = real(pad1%ry - 128, real32) / 128.0_real32
        if (abs(z_axis) >= 0.14_real32) then
          cam%dist = max(3.20_real32, min(8.50_real32, cam%dist + z_axis * 0.08_real32))
        end if
      end if

      if (ps2_pad_just_pressed(pad0, PAD_CIRCLE) .or. ps2_pad_just_pressed(pad1, PAD_CIRCLE)) then
        cam%yaw = 0.0_real32; cam%pitch = 0.275_real32; cam%dist = 5.40_real32; cam%roll = 0.0_real32
        sc%morph_off = 0.0_real32; sc%manual_morph = .false.; sc%debug_mode = 0
      end if
      if (.not. ps2_pad_held(pad0, PAD_START) .and. &
          (ps2_pad_just_pressed(pad0, PAD_SELECT) .or. ps2_pad_just_pressed(pad1, PAD_SELECT))) then
        sc%debug_mode = mod(sc%debug_mode + 1, 4)
      end if
      if (ps2_pad_just_pressed(pad0, PAD_CROSS) .or. ps2_pad_just_pressed(pad1, PAD_CROSS)) &
        sc%paused_anim = .not. sc%paused_anim
      if (ps2_pad_just_pressed(pad0, PAD_SQUARE) .or. ps2_pad_just_pressed(pad1, PAD_SQUARE)) &
        sc%sn_grid_n = merge(16, 12, sc%sn_grid_n == 12)
      if (ps2_pad_just_pressed(pad0, PAD_TRIANGLE) .or. ps2_pad_just_pressed(pad1, PAD_TRIANGLE)) then
        sc%cur_rmode = mod(sc%cur_rmode, 3) + 1
        call sdf_gs_init(sc%cur_rmode)
      end if
    end associate
  end subroutine apply_pad_controls

  subroutine precompute_floor_mesh(cam, fl)
    type(camera_t),      intent(in)    :: cam
    type(floor_cache_t), intent(inout) :: fl
    real(real32), parameter :: ROW_D(FLOOR_ROWS) = [ &
      54.0_real32, 32.0_real32, 21.0_real32, 14.0_real32, 9.8_real32, &
       7.0_real32,  5.1_real32,  3.7_real32,  2.6_real32, 1.75_real32, 1.05_real32 ]
    real(real32) :: fwd_xz(3), rgt_xz(3), fl_c(3), pl(3), pr(3), hw, zc_c, shade
    integer :: k, yh16, xh16

    associate (cpos => cam%pos, cfwd => cam%fwd)
      fwd_xz = [cfwd(1), 0.0_real32, cfwd(3)]
      fwd_xz = fwd_xz / max(1.0e-6_real32, sqrt(dot_product(fwd_xz, fwd_xz)))
      rgt_xz = [-fwd_xz(3), 0.0_real32, fwd_xz(1)]

      fl_c = [cpos(1), FLOOR_Y, cpos(3)] + 58.0_real32 * fwd_xz
      call project_pt(cam, fl_c, xh16, yh16, zc_c)
      fl%py_horizon = max(8, min(g_scr_h - 40, yh16 / 16 - 2048))
      fl%py_fog_end = fl%py_horizon + (g_scr_h - fl%py_horizon) / 2

      do k = 1, FLOOR_ROWS
        fl_c = [cpos(1), FLOOR_Y, cpos(3)] + ROW_D(k) * fwd_xz
        zc_c = max(0.4_real32, dot_product(fl_c - cpos, cfwd))
        hw = 1.35_real32 * zc_c * cam%tan_fov * g_scr_aspect
        pl = fl_c - hw * rgt_xz
        pr = fl_c + hw * rgt_xz
        fl%ul(k) = pl(1) * 0.72_real32; fl%vl(k) = pl(3) * 0.72_real32
        fl%ur(k) = pr(1) * 0.72_real32; fl%vr(k) = pr(3) * 0.72_real32
        call project_pt(cam, pl, fl%x16l(k), fl%y16l(k), fl%zcl(k))
        call project_pt(cam, pr, fl%x16r(k), fl%y16r(k), fl%zcr(k))

        shade = 0.65_real32 + 0.35_real32 * min(1.0_real32, real(k - 1, real32) / 7.5_real32)
        fl%rgb(1, k) = nint(118.0_real32 * shade)
        fl%rgb(2, k) = nint(124.0_real32 * shade)
        fl%rgb(3, k) = nint(132.0_real32 * shade)
      end do
    end associate
  end subroutine precompute_floor_mesh

  pure subroutine make_euler_quat(yaw, pitch, q_wxyz)
    real(real32), intent(in)  :: yaw, pitch
    real(real32), intent(out) :: q_wxyz(4)
    real(real32) :: cy, sy, cp, sp
    cy = cos(0.5_real32 * yaw);   sy = sin(0.5_real32 * yaw)
    cp = cos(0.5_real32 * pitch); sp = sin(0.5_real32 * pitch)
    q_wxyz = [cy * cp, cy * sp, sy * cp, -sy * sp]
  end subroutine make_euler_quat

  subroutine step_orb_physics(orb, hero_c, dt_s)
    type(orb_sim_t), intent(inout) :: orb
    real(real32),    intent(in)    :: hero_c(3), dt_s
    real(real32) :: vn, dv(3), r_dist, gn, ndist(3)
    real(real32) :: q_sample(3, 1), d_coll(1), g_coll(3, 1)
    integer(c_int) :: st

    associate (opos => orb%pos, ovel => orb%vel)
      dv = hero_c - opos
      ovel = ovel + [0.0_real32, -2.5_real32, 0.0_real32] * dt_s + dv * (1.15_real32 * dt_s)
      opos = opos + ovel * dt_s

      if (opos(2) < FLOOR_Y + ORB_R) then
        opos(2) = FLOOR_Y + ORB_R
        if (ovel(2) < 0.0_real32) ovel(2) = -0.88_real32 * ovel(2)
      end if

      q_sample(:, 1) = opos
      st = sample_grid_batch_f32(orb%coll_grid, orb%dims_m, orb%vorg(:, 1), orb%vspc(:, 1), &
        q_sample, 1_c_int, d_coll, g_coll, .true.)
      if (st == SDF_OK .and. d_coll(1) < ORB_R) then
        gn = sqrt(max(1.0e-12_real32, dot_product(g_coll(:, 1), g_coll(:, 1))))
        ndist = g_coll(:, 1) / gn
        opos = opos + ndist * (ORB_R - d_coll(1) + 0.005_real32)
        vn = dot_product(ovel, ndist)
        if (vn < 0.0_real32) ovel = ovel - 1.92_real32 * vn * ndist
        orb%impact_flash = 6
      else if (orb%impact_flash > 0) then
        orb%impact_flash = orb%impact_flash - 1
      end if

      dv = opos - hero_c
      r_dist = sqrt(max(1.0e-12_real32, dot_product(dv, dv)))
      if (r_dist < 1.52_real32) then
        ndist = dv / r_dist
        opos = hero_c + ndist * 1.52_real32
        vn = dot_product(ovel, ndist)
        if (vn < 0.0_real32) ovel = ovel - 1.85_real32 * vn * ndist
      end if
    end associate
  end subroutine step_orb_physics

  subroutine update_scene_nodes(sc, ang)
    type(scene_state_t), intent(inout) :: sc
    real(real32),        intent(in)    :: ang
    real(real32) :: q1(4), morph_rel(3), morph_local(3), w, x, y, z
    real(real32) :: bx, by, bz, brad, rcav, rcor

    call make_euler_quat(ang * 0.75_real32, 0.36_real32 * sin(ang * 0.65_real32), q1)
    w = q1(1); x = q1(2); y = q1(3); z = q1(4)

    associate (hrot => sc%hero_rot)
      hrot(:, 1) = [1.0_real32 - 2.0_real32*(y*y + z*z), 2.0_real32*(x*y + w*z), 2.0_real32*(x*z - w*y)]
      hrot(:, 2) = [2.0_real32*(x*y - w*z), 1.0_real32 - 2.0_real32*(x*x + z*z), 2.0_real32*(y*z + w*x)]
      hrot(:, 3) = [2.0_real32*(x*z + w*y), 2.0_real32*(y*z - w*x), 1.0_real32 - 2.0_real32*(x*x + y*y)]

      if (sc%manual_morph) then
        morph_rel = sc%morph_off
      else
        morph_rel = [ &
          0.68_real32 * cos(ang * 1.15_real32), &
          0.34_real32 * sin(ang * 1.65_real32), &
          0.56_real32 * sin(ang * 1.15_real32) ]
      end if
      morph_local = matmul(transpose(hrot), morph_rel)
    end associate

    bx   = 0.74_real32 + 0.08_real32 * sin(ang * 1.9_real32)
    by   = 0.74_real32 - 0.07_real32 * sin(ang * 1.9_real32)
    bz   = 0.74_real32 + 0.06_real32 * cos(ang * 1.5_real32)
    brad = 0.14_real32 + 0.02_real32 * sin(ang * 1.3_real32)
    rcav = 0.66_real32 + 0.07_real32 * sin(ang * 2.1_real32)
    rcor = 0.34_real32 + 0.03_real32 * cos(ang * 2.1_real32)
    sc%cur_morph_w = sc%hero_c + morph_rel
    sc%cur_rcav = rcav
    sc%cur_rcor = rcor

    sc%nd(:, 1) = sdf_make_node(params=[bx, by, bz, brad])
    sc%nd(:, 2) = sdf_make_node(pos=morph_local, params=[rcav])
    sc%nd(:, 3) = sdf_make_node(params=[0.22_real32])
  end subroutine update_scene_nodes

  subroutine draw_floor_shadow(cam, ldir, obj_c, rad_s, alpha_peak)
    type(camera_t), intent(in) :: cam
    real(real32),   intent(in) :: ldir(3), obj_c(3), rad_s
    integer,        intent(in) :: alpha_peak
    real(real32) :: h_obj, sh_cx, sh_cz, sr, p(3), uc(4), vc(4), zc4(4)
    integer :: x16(4), y16(4), k, a_eff
    real(real32), parameter :: ox(4) = [-1.0_real32, 1.0_real32,-1.0_real32, 1.0_real32]
    real(real32), parameter :: oz(4) = [-1.0_real32,-1.0_real32, 1.0_real32, 1.0_real32]

    h_obj = max(0.05_real32, obj_c(2) - FLOOR_Y)
    sh_cx = obj_c(1) - ldir(1) * (0.28_real32 * h_obj)
    sh_cz = obj_c(3) - ldir(3) * (0.28_real32 * h_obj)
    sr = rad_s * (1.0_real32 + 0.16_real32 * h_obj)
    a_eff = max(8, nint(real(alpha_peak, real32) / (1.0_real32 + 0.22_real32 * h_obj)))

    uc = [0.008_real32, 0.992_real32, 0.008_real32, 0.992_real32]
    vc = [0.008_real32, 0.008_real32, 0.992_real32, 0.992_real32]
    do k = 1, 4
      p = [sh_cx + ox(k)*sr, FLOOR_Y + 0.002_real32, sh_cz + oz(k)*sr]
      call project_pt(cam, p, x16(k), y16(k), zc4(k))
    end do
    call sdf_gs_draw_world_quad_tex(g_tex_shad, 64, 6, 6, &
      uc, vc, x16, y16, zc4, 128, 128, 128, a_eff, .true., .true., .true.)
  end subroutine draw_floor_shadow

  subroutine render_impostors_and_gs(sc, t_after_work)
    type(scene_state_t), intent(inout) :: sc
    integer(c_int64_t),  intent(out)   :: t_after_work
    type(shade_params_t) :: sp_hero, sp_orb
    real(real32) :: vz(NV_M), fz(NT_M), inv_khz, fn(3), e1(3), e2(3), fc(3), fn_len, ndl, rim_f
    real(real32) :: dt_ms, eff_frame_ms, tmp_z
    integer(c_int64_t) :: tp0, tp1, tp2, tp3
    integer(c_int) :: st
    integer :: e, k, j, tmp_i, ord(NT_M), i1, i2, i3, sx(NV_M), sy(NV_M), cr, cg, cb, ca, fr, fg, fb, fa

    call sdf_gs_set_1080i_jitter(sc%use_1080i_jitter)
    inv_khz = 1000.0_real32 / real(sc%hz, real32)
    tp0 = ps2_timer_ticks()

    associate (hm => sc%hero_mesh, om => sc%orb_mesh, cam => sc%cam, &
               orb => sc%orb, fl => sc%floor, hud => sc%hud)
      call ps2_sdf_extract_mesh(sc%ps2_sc, ZERO_C, 1.28_real32, sc%sn_grid_n, &
        hm%pos, hm%nrm, hm%mat, hm%tris, hm%nv, hm%nt, st)
      tp1 = ps2_timer_ticks()
      tp2 = tp1

      sp_hero = shade_params_t( &
        hero_c   = sc%hero_c, &
        hero_rot = sc%hero_rot, &
        cam_pos  = cam%pos, &
        cam_rgt  = cam%rgt, &
        cam_upv  = cam%upv, &
        cam_fwd  = cam%fwd, &
        ldir     = sc%ldir, &
        floor_y  = FLOOR_Y, &
        scr_w    = real(g_scr_w, c_float), &
        scr_h    = real(g_scr_h, c_float), &
        aspect   = g_scr_aspect, &
        tan_fov  = cam%tan_fov)
      call c_ps2_mesh_shade_project(int(hm%nv, c_int32_t), hm%pos, hm%nrm, hm%mat, sp_hero, &
        hm%x16, hm%y16, hm%rx16, hm%ry16, hm%rgbaq_m, hm%xyzf_m, hm%rgbaq_r, hm%xyzf_r)

      om%pos = sc%cur_rcor * sc%sp_u_pos
      sp_orb = sp_hero
      sp_orb%hero_c = sc%cur_morph_w
      sp_orb%hero_rot = reshape([ &
        1.0_c_float, 0.0_c_float, 0.0_c_float, &
        0.0_c_float, 1.0_c_float, 0.0_c_float, &
        0.0_c_float, 0.0_c_float, 1.0_c_float ], [3, 3])
      call c_ps2_mesh_shade_project(int(SP_NV, c_int32_t), om%pos, sc%sp_u_nrm, om%mat, sp_orb, &
        om%x16, om%y16, om%rx16, om%ry16, om%rgbaq_m, om%xyzf_m, om%rgbaq_r, om%xyzf_r)
      tp3 = ps2_timer_ticks()

      call sdf_gs_begin_frame(fl%py_horizon, 8, 18, 42, 46, 82, 120, 14, 24, 42)
      call sdf_gs_draw_floor_strips(FLOOR_ROWS, fl%ul, fl%vl, fl%x16l, fl%y16l, fl%zcl, &
        fl%ur, fl%vr, fl%x16r, fl%y16r, fl%zcr, fl%rgb)
      call sdf_gs_draw_fog_quad(fl%x16l(1), fl%y16l(1), fl%x16r(1), fl%y16r(1), &
        fl%x16l(5), fl%y16l(5), fl%x16r(5), fl%y16r(5), 46, 82, 120)

      if (dot_product(sc%cur_morph_w - sc%hero_c, cam%fwd) > 0.0_real32) then
        call sdf_gs_draw_mesh_packed(om%nt, om%tris, om%rx16, om%ry16, om%rgbaq_r, om%xyzf_r, .false., .true.)
        call sdf_gs_draw_mesh_packed(hm%nt, hm%tris, hm%rx16, hm%ry16, hm%rgbaq_r, hm%xyzf_r, .false., .true.)
      else
        call sdf_gs_draw_mesh_packed(hm%nt, hm%tris, hm%rx16, hm%ry16, hm%rgbaq_r, hm%xyzf_r, .false., .true.)
        call sdf_gs_draw_mesh_packed(om%nt, om%tris, om%rx16, om%ry16, om%rgbaq_r, om%xyzf_r, .false., .true.)
      end if

      call draw_floor_shadow(cam, sc%ldir, sc%hero_c, 1.85_real32, 86)
      call draw_floor_shadow(cam, sc%ldir, sc%hero_c, 1.05_real32, 64)
      call draw_floor_shadow(cam, sc%ldir, orb%collider_c, 1.15_real32, 62)

      if (sc%debug_mode /= 3) then
        call sdf_gs_draw_mesh_packed(hm%nt, hm%tris, hm%x16, hm%y16, hm%rgbaq_m, hm%xyzf_m, .true., .false.)
        call sdf_gs_draw_mesh_packed(om%nt, om%tris, om%x16, om%y16, om%rgbaq_m, om%xyzf_m, .true., .false.)
      end if
      if (sc%debug_mode >= 2) then
        call draw_multimesh_debug(sc, sc%debug_mode == 3)
      end if

      do e = 1, NV_M
        call project_pt(cam, orb%oct_v(:, e), sx(e), sy(e), vz(e))
      end do

      do k = 1, NT_M
        ord(k) = k
        i1 = orb%oct_i(1, k) + 1; i2 = orb%oct_i(2, k) + 1; i3 = orb%oct_i(3, k) + 1
        fz(k) = (vz(i1) + vz(i2) + vz(i3)) * 0.333333_real32
      end do
      do k = 2, NT_M
        tmp_i = ord(k); tmp_z = fz(k); j = k - 1
        do while (j >= 1)
          if (fz(j) >= tmp_z) exit
          ord(j + 1) = ord(j); fz(j + 1) = fz(j); j = j - 1
        end do
        ord(j + 1) = tmp_i; fz(j + 1) = tmp_z
      end do

      call sdf_gs_tri_begin()
      do k = 1, NT_M
        e = ord(k)
        i1 = orb%oct_i(1, e) + 1; i2 = orb%oct_i(2, e) + 1; i3 = orb%oct_i(3, e) + 1
        e1 = orb%oct_v(:, i2) - orb%oct_v(:, i1)
        e2 = orb%oct_v(:, i3) - orb%oct_v(:, i1)
        fc = (orb%oct_v(:, i1) + orb%oct_v(:, i2) + orb%oct_v(:, i3)) * 0.333333_real32 - orb%collider_c
        fn = [e1(2)*e2(3) - e1(3)*e2(2), e1(3)*e2(1) - e1(1)*e2(3), e1(1)*e2(2) - e1(2)*e2(1)]
        if (dot_product(fn, fc) < 0.0_real32) fn = -fn
        fn_len = sqrt(max(1.0e-12_real32, dot_product(fn, fn)))
        fn = fn / fn_len
        ndl = max(0.0_real32, dot_product(fn, sc%ldir))
        rim_f = (1.0_real32 - min(1.0_real32, abs(dot_product(fn, cam%fwd)))) ** 2
        if (orb%impact_flash > 0) then
          fr = min(255, nint(120.0_real32 + 125.0_real32 * ndl))
          fg = min(255, nint(210.0_real32 + 45.0_real32 * ndl))
          fb = 255
          fa = 84
        else
          fr = min(255, nint(14.0_real32 + 64.0_real32 * ndl + 32.0_real32 * rim_f))
          fg = min(255, nint(54.0_real32 + 150.0_real32 * ndl + 58.0_real32 * rim_f))
          fb = min(255, nint(116.0_real32 + 132.0_real32 * ndl + 68.0_real32 * rim_f))
          fa = nint(52.0_real32 + 26.0_real32 * ndl + 18.0_real32 * rim_f)
        end if
        call sdf_gs_tri_push(fr, fg, fb, fa, sx(i1), sy(i1), &
                             fr, fg, fb, fa, sx(i2), sy(i2), &
                             fr, fg, fb, fa, sx(i3), sy(i3))
      end do
      call sdf_gs_tri_end()

      if (orb%impact_flash > 0) then
        cr = 255; cg = 224; cb = 128; ca = 124
      else
        cr = 104; cg = 242; cb = 255; ca = 104
      end if
      call sdf_gs_line_begin()
      do e = 1, NE_M
        call sdf_gs_line_push(cr, cg, cb, ca, sx(orb%edge_idx(1, e)), sy(orb%edge_idx(1, e)), &
                              cr, cg, cb, ca, sx(orb%edge_idx(2, e)), sy(orb%edge_idx(2, e)))
      end do
      call sdf_gs_line_end()

      t_after_work = ps2_timer_ticks()
      hud%p_imp_ms = real(tp1 - tp0, real32) * inv_khz
      hud%p_orb_ms = real(tp2 - tp1, real32) * inv_khz
      hud%p_up_ms  = real(tp3 - tp2, real32) * inv_khz
      hud%p_gs_ms  = real(t_after_work - tp3, real32) * inv_khz
      hud%cpu_ms   = real(t_after_work - tp0, real32) * inv_khz
      eff_frame_ms = max(16.667_real32, hud%cpu_ms)
      if (hud%prev_tk > 0_c_int64_t .and. t_after_work > hud%prev_tk) then
        dt_ms = real(t_after_work - hud%prev_tk, real32) * inv_khz
        if (dt_ms > 1.0_real32 .and. dt_ms < 50.0_real32) eff_frame_ms = dt_ms
      end if
      hud%prev_tk = t_after_work
      call ps2_hud_record(hud%mg, hud%cpu_ms, frame_ms=eff_frame_ms)
      hud%fps    = hud%mg%fps
      hud%max_ms = hud%mg%max_ms

      if (sc%debug_mode >= 1) call draw_hud_overlay(sc)
      call sdf_gs_end_and_present()
    end associate
  end subroutine render_impostors_and_gs

  subroutine init_unit_sphere(u_pos, u_nrm, om)
    real(real32),     intent(out)   :: u_pos(3, SP_NV), u_nrm(3, SP_NV)
    type(mesh_buf_t), intent(inout) :: om
    integer :: r, s, s_next, v_idx, t_idx, base0, base1
    real(real32) :: theta, phi, st_v, ct_v
    real(real32), parameter :: PI = 3.14159265_real32, PI2 = 6.2831853_real32

    u_pos(:, 1) = [0.0_real32, 1.0_real32, 0.0_real32]
    v_idx = 2
    do r = 1, SP_RING - 1
      theta = PI * real(r, real32) / real(SP_RING, real32)
      st_v = sin(theta)
      ct_v = cos(theta)
      do s = 0, SP_SEG - 1
        phi = PI2 * real(s, real32) / real(SP_SEG, real32)
        u_pos(:, v_idx) = [st_v * sin(phi), ct_v, st_v * cos(phi)]
        v_idx = v_idx + 1
      end do
    end do
    u_pos(:, SP_NV) = [0.0_real32, -1.0_real32, 0.0_real32]
    u_nrm = u_pos
    om%mat = 2.0_real32
    om%nv = SP_NV
    om%nt = SP_NT

    t_idx = 1
    do s = 0, SP_SEG - 1
      s_next = mod(s + 1, SP_SEG)
      om%tris(:, t_idx) = [0_c_int32_t, int(1 + s, c_int32_t), int(1 + s_next, c_int32_t)]
      t_idx = t_idx + 1
    end do
    do r = 1, SP_RING - 2
      base0 = 1 + (r - 1) * SP_SEG
      base1 = 1 + r * SP_SEG
      do s = 0, SP_SEG - 1
        s_next = mod(s + 1, SP_SEG)
        om%tris(:, t_idx) = [int(base0 + s, c_int32_t), int(base1 + s, c_int32_t), int(base0 + s_next, c_int32_t)]
        t_idx = t_idx + 1
        om%tris(:, t_idx) = [int(base0 + s_next, c_int32_t), int(base1 + s, c_int32_t), int(base1 + s_next, c_int32_t)]
        t_idx = t_idx + 1
      end do
    end do
    base0 = 1 + (SP_RING - 2) * SP_SEG
    do s = 0, SP_SEG - 1
      s_next = mod(s + 1, SP_SEG)
      om%tris(:, t_idx) = [int(base0 + s, c_int32_t), int(SP_NV - 1, c_int32_t), int(base0 + s_next, c_int32_t)]
      t_idx = t_idx + 1
    end do
  end subroutine init_unit_sphere

  pure subroutine project_pt(cam, pt, x16, y16, zc)
    type(camera_t), intent(in)  :: cam
    real(real32),   intent(in)  :: pt(3)
    integer,        intent(out) :: x16, y16
    real(real32),   intent(out) :: zc
    real(real32) :: d(3), u, v, xs, ys

    d  = pt - cam%pos
    zc = max(0.25_real32, dot_product(d, cam%fwd))
    u  = dot_product(d, cam%rgt) / (zc * cam%tan_fov * g_scr_aspect)
    v  = dot_product(d, cam%upv) / (zc * cam%tan_fov)
    xs = 2048.0_real32 + 0.5_real32 * (u + 1.0_real32) * real(g_scr_w, real32)
    ys = 2048.0_real32 + 0.5_real32 * (1.0_real32 - v) * real(g_scr_h, real32)
    x16 = max(16, min(65520, nint(xs * 16.0_real32)))
    y16 = max(16, min(65520, nint(ys * 16.0_real32)))
  end subroutine project_pt

  subroutine draw_multimesh_debug(sc, xray)
    type(scene_state_t), intent(in) :: sc
    logical,             intent(in) :: xray
    integer :: k, i0, ia, ib, ic, t1_1, t1_2, t1_3, c2d, lr, lg, lb, la
    integer :: bx_s(8), by_s(8), p0x, p0y, p1x, p1y, s_a, s_b
    real(real32) :: bz_s(8), z0, z1, ed2, ang0, ang1, lp(3), wp(3), p0(3), p1(3), dv(3)
    real(real32), parameter :: HE = 1.28_real32, PI2 = 6.2831853_real32
    integer, parameter :: B_EDGES(2, 12) = reshape([ &
      1,2, 2,4, 4,3, 3,1,  5,6, 6,8, 8,7, 7,5,  1,5, 2,6, 3,7, 4,8 ], [2, 12])

    call sdf_gs_line_begin()

    associate (hm => sc%hero_mesh, cam => sc%cam)
      ! 1) Surface Nets multiresolution quad wireframe (color-coded by density & crater)
      do k = 1, hm%nt - 1, 2
        t1_1 = int(hm%tris(1, k)) + 1
        t1_2 = int(hm%tris(2, k)) + 1
        t1_3 = int(hm%tris(3, k)) + 1
        c2d = (hm%x16(t1_2) - hm%x16(t1_1)) * (hm%y16(t1_3) - hm%y16(t1_1)) - &
              (hm%y16(t1_2) - hm%y16(t1_1)) * (hm%x16(t1_3) - hm%x16(t1_1))
        if (.not. xray .and. c2d >= 0) cycle

        if (hm%tris(3, k) == hm%tris(2, k + 1)) then
          i0 = t1_1; ia = t1_2; ib = t1_3; ic = int(hm%tris(3, k + 1)) + 1
        else
          i0 = t1_1; ia = t1_3; ib = t1_2; ic = int(hm%tris(2, k + 1)) + 1
        end if

        if (hm%mat(i0) > 1.35_real32) then
          lr = 80;  lg = 255; lb = 255
        else
          dv = hm%pos(:, ia) - hm%pos(:, i0)
          ed2 = dot_product(dv, dv)
          if (ed2 < 0.042_real32) then
            lr = 72;  lg = 255; lb = 136
          else
            lr = 255; lg = 208; lb = 96
          end if
        end if
        la = merge(112, 38, c2d < 0)

        call sdf_gs_line_push(lr, lg, lb, la, hm%x16(i0), hm%y16(i0), lr, lg, lb, la, hm%x16(ia), hm%y16(ia))
        call sdf_gs_line_push(lr, lg, lb, la, hm%x16(ia), hm%y16(ia), lr, lg, lb, la, hm%x16(ib), hm%y16(ib))
        call sdf_gs_line_push(lr, lg, lb, la, hm%x16(ib), hm%y16(ib), lr, lg, lb, la, hm%x16(ic), hm%y16(ic))
        call sdf_gs_line_push(lr, lg, lb, la, hm%x16(ic), hm%y16(ic), lr, lg, lb, la, hm%x16(i0), hm%y16(i0))
      end do

      ! 2) Cube-local extraction bounding box ([-1.28, +1.28]^3 rotated with hero_rot)
      do k = 0, 7
        lp = [merge(HE, -HE, btest(k, 0)), merge(HE, -HE, btest(k, 1)), merge(HE, -HE, btest(k, 2))]
        wp = sc%hero_c + matmul(sc%hero_rot, lp)
        call project_pt(cam, wp, bx_s(k + 1), by_s(k + 1), bz_s(k + 1))
      end do
      do k = 1, 12
        s_a = B_EDGES(1, k); s_b = B_EDGES(2, k)
        call sdf_gs_line_push(196, 92, 255, 84, bx_s(s_a), by_s(s_a), &
                              196, 92, 255, 84, bx_s(s_b), by_s(s_b))
      end do

      ! 3) Live carving sphere (3 orthogonal rings + center crosshair)
      do k = 0, 15
        ang0 = PI2 * real(k, real32) / 16.0_real32
        ang1 = PI2 * real(k + 1, real32) / 16.0_real32
        p0 = sc%cur_morph_w + sc%cur_rcav * [cos(ang0), sin(ang0), 0.0_real32]
        p1 = sc%cur_morph_w + sc%cur_rcav * [cos(ang1), sin(ang1), 0.0_real32]
        call project_pt(cam, p0, p0x, p0y, z0); call project_pt(cam, p1, p1x, p1y, z1)
        call sdf_gs_line_push(255, 108, 72, 108, p0x, p0y, 255, 108, 72, 108, p1x, p1y)

        p0 = sc%cur_morph_w + sc%cur_rcav * [cos(ang0), 0.0_real32, sin(ang0)]
        p1 = sc%cur_morph_w + sc%cur_rcav * [cos(ang1), 0.0_real32, sin(ang1)]
        call project_pt(cam, p0, p0x, p0y, z0); call project_pt(cam, p1, p1x, p1y, z1)
        call sdf_gs_line_push(255, 108, 72, 108, p0x, p0y, 255, 108, 72, 108, p1x, p1y)

        p0 = sc%cur_morph_w + sc%cur_rcav * [0.0_real32, cos(ang0), sin(ang0)]
        p1 = sc%cur_morph_w + sc%cur_rcav * [0.0_real32, cos(ang1), sin(ang1)]
        call project_pt(cam, p0, p0x, p0y, z0); call project_pt(cam, p1, p1x, p1y, z1)
        call sdf_gs_line_push(255, 108, 72, 108, p0x, p0y, 255, 108, 72, 108, p1x, p1y)
      end do

      do k = 1, 3
        dv = 0.0_real32; dv(k) = 0.14_real32
        call project_pt(cam, sc%cur_morph_w - dv, p0x, p0y, z0)
        call project_pt(cam, sc%cur_morph_w + dv, p1x, p1y, z1)
        call sdf_gs_line_push(255, 255, 255, 128, p0x, p0y, 255, 255, 255, 128, p1x, p1y)
      end do
    end associate

    call sdf_gs_line_end()
  end subroutine draw_multimesh_debug

  subroutine draw_hud_overlay(sc)
    type(scene_state_t), intent(inout) :: sc
    type(ps2_hud_stats_t) :: st_h
    integer :: roll_deg, vram_kb
    character(len=5)  :: rmode_str
    character(len=16) :: preset_str

    if (g_scr_w <= 320) then
      rmode_str = "THMB"
      vram_kb = 580
    else if (g_scr_h == 720) then
      rmode_str = "720P"
      vram_kb = 2880
    else if (g_scr_w == 960) then
      rmode_str = "1080I"
      vram_kb = 3240
    else
      rmode_str = "480P"
      vram_kb = 3360
    end if

    if (g_scr_w <= 320 .or. sc%debug_mode == 3) then
      sc%hud%mg%preset = HUD_COMPACT
    else
      sc%hud%mg%preset = HUD_MANGOHUD
    end if

    roll_deg = max(-99, min(99, nint(sc%cam%roll * 57.29578_real32)))
    if (sc%debug_mode == 2) then
      write(preset_str, '(A,I0)') "WIRE G", sc%sn_grid_n
    else if (sc%use_1080i_jitter .and. sc%cur_rmode == GS_RES_1080I) then
      write(preset_str, '(A,I0,A,SP,I0,S)') "G", sc%sn_grid_n, " JT R", roll_deg
    else
      write(preset_str, '(A,I0,A,SP,I0,S)') "G", sc%sn_grid_n, " R", roll_deg
    end if

    st_h%fps           = sc%hud%fps
    st_h%cpu_ms        = sc%hud%cpu_ms
    st_h%stage1_ms     = sc%hud%p_imp_ms
    st_h%stage1_lbl    = "VU0/MESH"
    st_h%stage2_ms     = sc%hud%p_up_ms
    st_h%stage2_lbl    = "SHADE"
    st_h%stage3_ms     = sc%hud%p_gs_ms
    st_h%stage3_lbl    = "GS/GIF"
    st_h%verts         = sc%hero_mesh%nv + sc%orb_mesh%nv
    st_h%tris          = sc%hero_mesh%nt + sc%orb_mesh%nt
    st_h%vram_kb       = vram_kb
    st_h%heap_kb       = -1
    st_h%mode_label    = trim(rmode_str)
    st_h%preset_label  = trim(preset_str)
    st_h%remote_active = ps2_remote_is_active()

    call sdf_gs_sprite_begin()
    call ps2_hud_render(sc%hud%mg, st_h, g_scr_w, g_scr_h, sdf_gs_sprite_rect)
    call sdf_gs_sprite_end()
  end subroutine draw_hud_overlay

  subroutine capture_filmstrip_seq(sc)
    type(scene_state_t), intent(inout) :: sc
    integer :: i
    integer(c_int) :: st
    integer(c_int64_t) :: tk1
    character(len=32) :: fname

    call sdf_gs_init(GS_RES_THUMB)
    associate (orb => sc%orb, cam => sc%cam, hud => sc%hud)
      orb%pos = [ 0.82_real32,  0.42_real32,  0.22_real32]
      orb%vel = [ 2.65_real32, -0.85_real32, -0.04_real32]
      orb%impact_flash = 0
      hud%prev_tk = 0_c_int64_t
      call ps2_hud_init(hud%mg, HUD_COMPACT)
      do i = 1, 60
        sc%t_anim = 0.15_real32 + real(i - 1, real32) * 0.075_real32
        cam%yaw   = -0.60_real32 + real(i - 1, real32) * 0.022_real32
        cam%pitch = 0.24_real32 + 0.14_real32 * sin(real(i - 1, real32) * 0.14_real32)
        cam%roll  = -0.22_real32 + real(i - 1, real32) * 0.008_real32
        if (i <= 20) then
          sc%debug_mode = 0
        else if (i <= 35) then
          sc%debug_mode = 1
        else if (i <= 48) then
          sc%debug_mode = 2
        else
          sc%debug_mode = 3
        end if
        call step_orb_physics(orb, sc%hero_c, sc%dt)
        call compute_cam_basis(cam)
        call precompute_floor_mesh(cam, sc%floor)
        call update_scene_nodes(sc, sc%t_anim)
        call ps2_sdf_prepare(sc%ops, sc%nd, sc%mats, int(NC, c_int), sc%ps2_sc, st)
        call render_impostors_and_gs(sc, tk1)
        write(fname, '(A,I2.2,A)') "host:seq_", i, ".tga"
        call sdf_gs_capture_tga(trim(fname))
      end do
      sc%debug_mode = 0
      call ps2_log_line("SDF_PS2 FILMSTRIP: host:seq_01..60.tga saved")
    end associate
  end subroutine capture_filmstrip_seq

end module sdf_ps2_demo
