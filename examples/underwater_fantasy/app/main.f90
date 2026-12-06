!! Underwater Fantasy entrypoint for Sony PlayStation 2:
!! Single-ELF live interactive world + ps2sdk_remote bridge + MangoHud overlay
!! (`SELECT` toggles HUD presets, `TRIANGLE` toggles manual DS2 camera, `L2/R2` switches res),
!! plus full 60s Gate 3 benchmark & 6-pose capture via `bench` / `BENCH` / `FILMSTRIP`.
program underwater_fantasy_main
  use, intrinsic :: iso_c_binding
  use, intrinsic :: iso_fortran_env, only: real32
  use ps2sdk
  use stdlib_sorting, only: sort
  use uw_types
  use uw_gs_vram, only: g_res_mode, g_vram_peak_words
  use uw_gs_dma
  use uw_math_cop2
  use uw_textures
  use uw_meshes
  use uw_alpha_sort
  use uw_sim
  use uw_render_fx, only: uw_render_fx_init
  use uw_renderer
  implicit none

  integer, parameter :: FLY_FRAMES = 1800
  real(c_float), parameter :: DT_FIXED = 1.0_c_float / 30.0_c_float
  real(c_float), parameter :: POSE_TIMES(6) = [ &
    2.0_c_float, 11.0_c_float, 20.0_c_float, 31.0_c_float, 44.0_c_float, 51.0_c_float ]

  type(ps2_hud_state_t) :: hud_state
  type(ps2_hud_stats_t) :: hud_stats
  integer(c_int64_t) :: rate_hz
  integer(c_size_t) :: steady_arena
  integer(c_int) :: dummy
  integer :: qwc_val
  real(c_float) :: t_sec, active_ms, total_ms
  logical :: manual_mode, paused, exit_req, has_rendered, needs_rerender
  character(len=256) :: line

  call ps2_log_line("BOOT: ps2sdk init starting...")
  call ps2_iop_init_sio()
  call ps2_pad_init()
  call ps2_remote_init()
  call ps2_log_line("BOOT: iop+pad+remote ok, gs_init...")

  call uw_gs_init(RES_480P)
  call uw_cop2_init()
  call ps2_log_line("BOOT: gs+cop2 ok, textures_init...")
  call uw_textures_init()
  call ps2_log_line("BOOT: textures ok, meshes_init...")
  call uw_meshes_init()
  call ps2_log_line("BOOT: meshes ok, sim_init...")
  call uw_sim_init()
  call uw_render_fx_init()

  ! Pre-warm float internal formatting buffer before recording steady-state arena
  write(line, '(F6.2)') 0.0_c_float
  write(line, '(A,I0,A,I0,A,I0,A,I0)') &
    "GEOMETRY seabed_tris=", g_mesh_seabed%ntris, &
    " ship_tris=", g_mesh_ship_hull%ntris, &
    " whale_tris=", g_mesh_whale_stone%ntris, &
    " crag_tris=", g_mesh_crag%ntris + g_mesh_arch%ntris
  call ps2_log_line(trim(line))

  steady_arena = ps2_fortran_arena_used()
  call uw_print_memory_map(steady_arena, steady_arena)

  call ps2_fortran_timers_init()
  rate_hz = max(1_c_int64_t, ps2_timer_hz())

  call ps2_hud_init(hud_state, HUD_MANGOHUD)
  hud_stats%stage1_lbl = "SIM/AI"
  hud_stats%stage2_lbl = "SCENE"
  hud_stats%stage3_lbl = "ALPHA/FX"

  t_sec = 0.0_c_float
  manual_mode = .false.
  paused = .false.
  exit_req = .false.
  has_rendered = .false.
  needs_rerender = .false.
  qwc_val = 0
  active_ms = 0.0_c_float
  total_ms = 0.0_c_float

  call process_remote_cmds(exit_req)

  if (.not. exit_req) then
    call ps2_log_line("UW_FANTASY PLAY: live single-ELF mode " // &
      "(Sel=MangoHud, Tri=Manual/Auto, L2/R2=Res, Start+Sel or QUIT=exit)")
    call graph_wait_vsync()

    do
      call ps2_remote_poll()
      call process_remote_cmds(exit_req)
      if (exit_req .or. ps2_remote_quit_requested()) exit

      call step_and_render_one(wait_vsync_mode=.false.)
      has_rendered = .true.
      needs_rerender = .false.
      if (.not. paused) t_sec = t_sec + DT_FIXED
      call publish_remote_state()

      if (ps2_pad_held(g_pad0, PAD_START) .and. ps2_pad_held(g_pad0, PAD_SELECT)) exit
    end do
  end if

  call ps2_remote_shutdown()
  dummy = dma_channel_shutdown(DMA_CHANNEL_GIF, 0_c_int)
  call ps2_scr_init(bg_rgb=ps2_rgb(12, 64, 108), fg_rgb=ps2_rgb(244, 238, 222), show_cursor=.false.)
  call ps2_con_line("UNDERWATER_FANTASY_COMPLETE")
  call ps2_con_line("__PS2_DONE__ 0")
  stop 0

contains

  subroutine sync_hud_stats()
    select case (g_res_mode)
      case (RES_720P);  hud_stats%mode_label = "720P"
      case (RES_1080I); hud_stats%mode_label = "1080I"
      case (RES_448I);  hud_stats%mode_label = "448I"
      case (RES_224P);  hud_stats%mode_label = "224P"
      case default;     hud_stats%mode_label = "480P"
    end select
    hud_stats%fps           = real(hud_state%fps, real32)
    hud_stats%cpu_ms        = real(hud_state%cpu_ms, real32)
    hud_stats%stage1_ms     = real(g_last_part_ms, real32)
    hud_stats%stage2_ms     = real(g_last_scene_ms, real32)
    hud_stats%stage3_ms     = real(g_last_fx_ms, real32)
    hud_stats%tris          = g_scene_tris
    hud_stats%verts         = g_scene_tris * 3
    hud_stats%vram_kb       = (g_vram_peak_words * 4) / 1024
    hud_stats%heap_kb       = -1
    hud_stats%preset_label  = merge("MANUAL", "TOUR  ", manual_mode)
    hud_stats%remote_active = ps2_remote_is_active()
  end subroutine sync_hud_stats

  subroutine step_and_render_one(wait_vsync_mode)
    logical, intent(in) :: wait_vsync_mode
    integer(c_int64_t) :: t0, t_mid, t1

    t0 = ps2_timer_ticks()
    call uw_sim_step(t_sec, DT_FIXED, manual_mode)
    if (ps2_pad_just_pressed(g_pad0, PAD_SELECT)) then
      call ps2_hud_cycle_preset(hud_state)
    end if
    if (g_req_res_mode /= g_res_mode) then
      call uw_gs_set_mode(g_req_res_mode)
      call uw_textures_upload_vram()
    end if

    call sync_hud_stats()
    call uw_render_frame(t_sec, wait_vsync=wait_vsync_mode, qwc_out=qwc_val, &
                         hud_state=hud_state, hud_stats=hud_stats)

    t_mid = ps2_timer_ticks()
    active_ms = real(t_mid - t0, c_float) * 1000.0_c_float / real(rate_hz, c_float)

    if (.not. wait_vsync_mode) then
      call graph_wait_vsync()
      t_mid = ps2_timer_ticks()
      if (real(t_mid - t0, c_float) * 1000.0_c_float / real(rate_hz, c_float) < 25.0_c_float) then
        call graph_wait_vsync()
      end if
      call uw_gs_present(wait_vblank=.false.)
    end if

    t1 = ps2_timer_ticks()
    total_ms = real(t1 - t0, c_float) * 1000.0_c_float / real(rate_hz, c_float)
    call ps2_hud_record(hud_state, real(active_ms, real32), frame_ms=real(total_ms, real32))
    call sync_hud_stats()
  end subroutine step_and_render_one

  subroutine process_remote_cmds(req_exit)
    logical, intent(inout) :: req_exit
    character(len=128) :: rcmd, sname
    logical :: has_cmd
    integer :: val, ios, k

    do
      call ps2_remote_pop_cmd(rcmd, has_cmd)
      if (.not. has_cmd) exit
      rcmd = adjustl(rcmd)

      if (trim(rcmd) == "BENCH") then
        call run_gate3_bench()
        call run_capture_pass()
        has_rendered = .true.
        needs_rerender = .false.
      else if (trim(rcmd) == "FILMSTRIP" .or. trim(rcmd) == "CAPTURE") then
        call run_capture_pass()
        has_rendered = .true.
        needs_rerender = .false.
      else if (index(rcmd, "SHOT") == 1) then
        if (len_trim(rcmd) > 5) then
          sname = adjustl(rcmd(6:))
        else
          sname = "host:uw_shot.tga"
        end if
        if (.not. has_rendered) then
          t_sec = POSE_TIMES(1) - 10.0_c_float * DT_FIXED
          do k = 1, 11
            call step_and_render_one(wait_vsync_mode=.true.)
            t_sec = t_sec + DT_FIXED
          end do
          has_rendered = .true.
          needs_rerender = .false.
        else if (needs_rerender) then
          call step_and_render_one(wait_vsync_mode=.true.)
          needs_rerender = .false.
        end if
        call uw_capture_tga(trim(sname))
        call ps2_log_line("UW_FANTASY CAPTURE: " // trim(sname) // " saved")
      else if (trim(rcmd) == "HUD") then
        call ps2_hud_cycle_preset(hud_state)
        needs_rerender = .true.
      else if (index(rcmd, "HUD ") == 1) then
        read(rcmd(5:), *, iostat=ios) val
        if (ios == 0) then
          call ps2_hud_cycle_preset(hud_state, next_preset=val)
          needs_rerender = .true.
        end if
      else if (index(rcmd, "RES ") == 1) then
        read(rcmd(5:), *, iostat=ios) val
        if (ios == 0 .and. val >= 1 .and. val <= NUM_RES_MODES) then
          g_req_res_mode = val
          call uw_gs_set_mode(g_req_res_mode)
          call uw_textures_upload_vram()
          needs_rerender = .true.
        end if
      else if (index(rcmd, "POSE ") == 1) then
        read(rcmd(6:), *, iostat=ios) val
        if (ios == 0 .and. val >= 1 .and. val <= 6) then
          manual_mode = .false.
          g_use_lookat = .true.
          t_sec = POSE_TIMES(val)
          needs_rerender = .true.
        end if
      else if (trim(rcmd) == "MANUAL") then
        manual_mode = .true.
        g_use_lookat = .false.
        needs_rerender = .true.
      else if (trim(rcmd) == "AUTO") then
        manual_mode = .false.
        g_use_lookat = .true.
        needs_rerender = .true.
      else if (trim(rcmd) == "PAUSE") then
        paused = .not. paused
      else if (trim(rcmd) == "RESET") then
        call uw_sim_init()
        t_sec = 0.0_c_float
        manual_mode = .false.
        paused = .false.
        needs_rerender = .true.
      else if (trim(rcmd) == "QUIT" .or. trim(rcmd) == "OSDSYS") then
        req_exit = .true.
      end if
    end do
  end subroutine process_remote_cmds

  subroutine publish_remote_state()
    character(len=220) :: st_buf
    write(st_buf, '(A,F4.1,A,F5.1,A,F4.1,A,F4.1,A,I0,A,I0,A,I0,A,I0)') &
      "FPS=", min(99.9_real32, hud_stats%fps), &
      " CPU=", min(999.9_real32, hud_stats%cpu_ms), &
      "MS SCENE=", min(99.9_real32, hud_stats%stage2_ms), &
      " FX=", min(99.9_real32, hud_stats%stage3_ms), &
      " TRIS=", hud_stats%tris, &
      " VRAM=", hud_stats%vram_kb, &
      "K RES=", g_res_mode, &
      " HUD=", hud_state%preset
    call ps2_remote_set_state(trim(st_buf))
  end subroutine publish_remote_state

  subroutine run_gate3_bench()
    real(c_float), save :: s_frame_ms(FLY_FRAMES)
    real(c_float) :: sum_ms, sum_act, sum_sort, max_sort, sum_part
    real(c_float) :: avg_ms, avg_act, p50_ms, p95_ms, p99_ms, max_ms, avg_sort, avg_part
    real(c_float) :: sum_qwc, max_qwc, bt_sec, b_act, b_tot
    integer(c_int64_t) :: t0, t_mid, t1, cyc_sum, cop2_calls_sum
    integer(c_size_t) :: end_arena
    integer :: f, b_qwc, save_hud
    logical :: b_manual

    save_hud = hud_state%preset
    hud_state%preset = HUD_OFF

    b_manual = .false.
    sum_act  = 0.0_c_float; sum_sort = 0.0_c_float; max_sort = 0.0_c_float
    sum_part = 0.0_c_float; sum_qwc  = 0.0_c_float; max_qwc  = 0.0_c_float
    cyc_sum  = 0_c_int64_t; cop2_calls_sum = 0_c_int64_t

    call graph_wait_vsync()
    do f = 1, FLY_FRAMES
      bt_sec = real(f - 1, c_float) * DT_FIXED
      t0 = ps2_timer_ticks()

      call uw_sim_step(bt_sec, DT_FIXED, b_manual)
      if (g_req_res_mode /= g_res_mode) then
        call uw_gs_set_mode(g_req_res_mode)
        call uw_textures_upload_vram()
      end if
      call uw_render_frame(bt_sec, wait_vsync=.false., qwc_out=b_qwc)

      t_mid = ps2_timer_ticks()
      b_act = real(t_mid - t0, c_float) * 1000.0_c_float / real(rate_hz, c_float)

      ! Strictly VSync-lock DISPFB flip in VBlank so native GS output never tears across fields
      call graph_wait_vsync()
      t_mid = ps2_timer_ticks()
      if (real(t_mid - t0, c_float) * 1000.0_c_float / real(rate_hz, c_float) < 25.0_c_float) then
        call graph_wait_vsync()
      end if
      call uw_gs_present(wait_vblank=.false.)

      t1 = ps2_timer_ticks()
      b_tot = real(t1 - t0, c_float) * 1000.0_c_float / real(rate_hz, c_float)

      s_frame_ms(f) = b_tot
      sum_act  = sum_act  + b_act
      sum_sort = sum_sort + g_last_sort_ms
      max_sort = max(max_sort, g_last_sort_ms)
      sum_part = sum_part + g_last_part_ms
      sum_qwc  = sum_qwc  + real(b_qwc, c_float)
      max_qwc  = max(max_qwc, real(b_qwc, c_float))
      cyc_sum  = cyc_sum  + g_cop2_cycles
      cop2_calls_sum = cop2_calls_sum + g_cop2_calls

      if (mod(f, 300) == 0) then
        write(line, '(A,I0,A,F6.2,A,F6.2,A,I0,A,I0)') &
          "PROGRESS frame=", f, " active_ms=", b_act, " total_ms=", b_tot, &
          " qwc=", b_qwc, " sorted=", g_sort_count
        call ps2_log_line(trim(line))
      end if
    end do

    end_arena = ps2_fortran_arena_used()

    call sort(s_frame_ms)
    sum_ms = 0.0_c_float
    do f = 1, FLY_FRAMES
      sum_ms = sum_ms + s_frame_ms(f)
    end do
    avg_ms   = sum_ms / real(FLY_FRAMES, c_float)
    avg_act  = sum_act / real(FLY_FRAMES, c_float)
    p50_ms   = s_frame_ms(900)
    p95_ms   = s_frame_ms(1710)
    p99_ms   = s_frame_ms(1782)
    max_ms   = s_frame_ms(FLY_FRAMES)
    avg_sort = sum_sort / real(FLY_FRAMES, c_float)
    avg_part = sum_part / real(FLY_FRAMES, c_float)

    call ps2_log_line("=== GATE 3 PERFORMANCE REPORT (60s @ 30 FPS) ===")
    write(line, '(A,F7.2,A,F7.2,A,F7.2,A,F7.2,A,F7.2,A,F7.2)') &
      "FRAME_MS active_avg=", avg_act, " paced_avg=", avg_ms, &
      " p50=", p50_ms, " p95=", p95_ms, " p99=", p99_ms, " max=", max_ms
    call ps2_log_line(trim(line))
    write(line, '(A,F6.3,A,F6.3,A,F6.3,A,I0)') &
      "SORT_MS avg=", avg_sort, " max=", max_sort, &
      " | PARTICLE_MS avg=", avg_part, " | particles=", NUM_PLANKTON + NUM_BUBBLES
    call ps2_log_line(trim(line))
    write(line, '(A,F8.1,A,F8.1,A,F6.2,A,I0,A,F7.2)') &
      "DMA avg_qwc=", sum_qwc / real(FLY_FRAMES, c_float), &
      " max_qwc=", max_qwc, &
      " | DMA_GIF_MBps=", ((sum_qwc / real(FLY_FRAMES, c_float)) * 16.0_c_float * 30.0_c_float) / 1048576.0_c_float, &
      " | COP2_calls/f=", cop2_calls_sum / FLY_FRAMES, &
      " | COP2_occ%=", (real(cyc_sum / FLY_FRAMES, c_float) / (294912000.0_c_float / 30.0_c_float)) * 100.0_c_float
    call ps2_log_line(trim(line))
    call uw_print_memory_map(steady_arena, end_arena)

    hud_state%preset = save_hud
  end subroutine run_gate3_bench

  subroutine run_capture_pass()
    integer :: k, f
    real(c_float) :: ct_sec
    logical :: c_manual
    character(len=64) :: fname

    call uw_sim_init()
    c_manual = .false.
    do k = 1, 60
      ct_sec = real(k - 1, c_float) * 1.0_c_float
      do f = 1, 5
        call uw_sim_step(ct_sec + real(f - 1, c_float) * 0.2_c_float, 0.2_c_float, c_manual)
      end do
      call uw_sim_set_scripted_camera(ct_sec)
      call uw_render_frame(ct_sec, wait_vsync=.true.)
      write(fname, '(A,I2.2,A)') "host:fly_", k, ".tga"
      call uw_capture_tga(trim(fname))
      if (mod(k, 5) == 0) then
        write(line, '(A,I0,A)') "CAPTURE progress=", k, "/60"
        call ps2_log_line(trim(line))
      end if

      do f = 1, 6
        if (abs(ct_sec - POSE_TIMES(f)) < 0.25_c_float) then
          write(fname, '(A,I0,A)') "host:pose_", f, ".tga"
          call uw_capture_tga(trim(fname))
        end if
      end do
    end do
  end subroutine run_capture_pass

end program underwater_fantasy_main
