!! Pure Fortran MangoHud-style telemetry overlay for Sony PlayStation 2.
!! Emits layout primitives and run-length merged 5x7 bitmap glyphs through a
!! single renderer-agnostic callback (`emit_rect(x0, y0, x1, y1, r, g, b, a)`).
module ps2sdk_hud
  use, intrinsic :: iso_c_binding, only: c_int64_t, c_size_t
  use, intrinsic :: iso_fortran_env, only: real32
  use ps2sdk_runtime, only: ps2_timer_hz, ps2_fortran_heap_in_use
  implicit none
  private

  integer, public, parameter :: HUD_OFF      = 0
  integer, public, parameter :: HUD_COMPACT  = 1
  integer, public, parameter :: HUD_MANGOHUD = 2
  integer, public, parameter :: PS2_HUD_HIST_N = 60

  type, public :: ps2_hud_stats_t
    real(real32)      :: fps = 0.0_real32
    real(real32)      :: cpu_ms = 0.0_real32
    real(real32)      :: stage1_ms = 0.0_real32
    real(real32)      :: stage2_ms = 0.0_real32
    real(real32)      :: stage3_ms = 0.0_real32
    character(len=12) :: stage1_lbl = "VU0/MESH"
    character(len=12) :: stage2_lbl = "SHADE"
    character(len=12) :: stage3_lbl = "GS/GIF"
    integer           :: verts = 0
    integer           :: tris = 0
    integer           :: vram_kb = 0
    integer           :: heap_kb = -1
    character(len=8)  :: mode_label = "480P"
    character(len=16) :: preset_label = ""
    logical           :: remote_active = .false.
  end type ps2_hud_stats_t

  type, public :: ps2_hud_state_t
    integer            :: preset = HUD_MANGOHUD
    real(real32)       :: hist_ms(PS2_HUD_HIST_N) = 0.0_real32
    real(real32)       :: fps_hist_ms(PS2_HUD_HIST_N) = 0.0_real32
    integer            :: hist_idx = 0
    integer            :: sample_count = 0
    real(real32)       :: fps = 60.0_real32
    real(real32)       :: cpu_ms = 0.0_real32
    real(real32)       :: min_ms = 0.0_real32
    real(real32)       :: avg_ms = 0.0_real32
    real(real32)       :: max_ms = 0.0_real32
    real(real32)       :: low1_fps = 60.0_real32
    integer(c_int64_t) :: prev_ticks = 0_c_int64_t
  end type ps2_hud_state_t

  abstract interface
    subroutine ps2_hud_emit_rect_iface(x0, y0, x1, y1, r, g, b, a)
      integer, intent(in) :: x0, y0, x1, y1, r, g, b, a
    end subroutine ps2_hud_emit_rect_iface
  end interface

  public :: ps2_hud_emit_rect_iface
  public :: ps2_hud_init, ps2_hud_record, ps2_hud_cycle_preset, ps2_hud_render

  ! 5x7 monochrome bitmap font (ASCII 32..95 plus '|' mapped at slot 65).
  ! Each byte encodes 5 bits (MSB=bit 4 leftmost pixel, LSB=bit 0 rightmost pixel).
  integer, parameter :: FONT_GLYPHS = 65
  integer, parameter :: K_FONT5X7(7, FONT_GLYPHS) = reshape([ &
    0,  0,  0,  0,  0,  0,  0, & ! 32 ' '
    4,  4,  4,  4,  0,  0,  4, & ! 33 '!'
   10, 10,  0,  0,  0,  0,  0, & ! 34 '"'
   10, 31, 10, 10, 31, 10,  0, & ! 35 '#'
    4, 15, 20, 14,  5, 30,  4, & ! 36 '$'
   24, 25,  2,  4,  8, 19,  3, & ! 37 '%'
   12, 18, 20,  8, 21, 18, 13, & ! 38 '&'
    4,  4,  0,  0,  0,  0,  0, & ! 39 '''
    2,  4,  8,  8,  8,  4,  2, & ! 40 '('
    8,  4,  2,  2,  2,  4,  8, & ! 41 ')'
    0, 10,  4, 31,  4, 10,  0, & ! 42 '*'
    0,  4,  4, 31,  4,  4,  0, & ! 43 '+'
    0,  0,  0,  0,  4,  4,  8, & ! 44 ','
    0,  0,  0, 31,  0,  0,  0, & ! 45 '-'
    0,  0,  0,  0,  0, 12, 12, & ! 46 '.'
    0,  1,  2,  4,  8, 16,  0, & ! 47 '/'
   14, 17, 19, 21, 25, 17, 14, & ! 48 '0'
    4, 12,  4,  4,  4,  4, 14, & ! 49 '1'
   14, 17,  1,  2,  4,  8, 31, & ! 50 '2'
   31,  2,  4,  2,  1, 17, 14, & ! 51 '3'
    2,  6, 10, 18, 31,  2,  2, & ! 52 '4'
   31, 16, 30,  1,  1, 17, 14, & ! 53 '5'
    6,  8, 16, 30, 17, 17, 14, & ! 54 '6'
   31,  1,  2,  4,  8,  8,  8, & ! 55 '7'
   14, 17, 17, 14, 17, 17, 14, & ! 56 '8'
   14, 17, 17, 15,  1,  2, 12, & ! 57 '9'
    0, 12, 12,  0, 12, 12,  0, & ! 58 ':'
    0, 12, 12,  0, 12,  4,  8, & ! 59 ';'
    2,  4,  8, 16,  8,  4,  2, & ! 60 '<'
    0,  0, 31,  0, 31,  0,  0, & ! 61 '='
    8,  4,  2,  1,  2,  4,  8, & ! 62 '>'
   14, 17,  1,  2,  4,  0,  4, & ! 63 '?'
   14, 17, 23, 21, 23, 16, 14, & ! 64 '@'
   14, 17, 17, 31, 17, 17, 17, & ! 65 'A'
   30, 17, 17, 30, 17, 17, 30, & ! 66 'B'
   14, 17, 16, 16, 16, 17, 14, & ! 67 'C'
   30, 17, 17, 17, 17, 17, 30, & ! 68 'D'
   31, 16, 16, 30, 16, 16, 31, & ! 69 'E'
   31, 16, 16, 30, 16, 16, 16, & ! 70 'F'
   14, 17, 16, 23, 17, 17, 15, & ! 71 'G'
   17, 17, 17, 31, 17, 17, 17, & ! 72 'H'
   14,  4,  4,  4,  4,  4, 14, & ! 73 'I'
    7,  2,  2,  2,  2, 18, 12, & ! 74 'J'
   17, 18, 20, 24, 20, 18, 17, & ! 75 'K'
   16, 16, 16, 16, 16, 16, 31, & ! 76 'L'
   17, 27, 21, 21, 17, 17, 17, & ! 77 'M'
   17, 25, 21, 19, 17, 17, 17, & ! 78 'N'
   14, 17, 17, 17, 17, 17, 14, & ! 79 'O'
   30, 17, 17, 30, 16, 16, 16, & ! 80 'P'
   14, 17, 17, 17, 21, 18, 13, & ! 81 'Q'
   30, 17, 17, 30, 20, 18, 17, & ! 82 'R'
   15, 16, 16, 14,  1,  1, 30, & ! 83 'S'
   31,  4,  4,  4,  4,  4,  4, & ! 84 'T'
   17, 17, 17, 17, 17, 17, 14, & ! 85 'U'
   17, 17, 17, 17, 17, 10,  4, & ! 86 'V'
   17, 17, 17, 21, 21, 21, 10, & ! 87 'W'
   17, 17, 10,  4, 10, 17, 17, & ! 88 'X'
   17, 17, 10,  4,  4,  4,  4, & ! 89 'Y'
   31,  1,  2,  4,  8, 16, 31, & ! 90 'Z'
   14,  8,  8,  8,  8,  8, 14, & ! 91 '['
    0, 16,  8,  4,  2,  1,  0, & ! 92 '\'
   14,  2,  2,  2,  2,  2, 14, & ! 93 ']'
    4, 10, 17,  0,  0,  0,  0, & ! 94 '^'
    0,  0,  0,  0,  0,  0, 31, & ! 95 '_'
    4,  4,  4,  4,  4,  4,  4  & ! 124 '|' (slot 65)
  ], [7, FONT_GLYPHS])

contains

  subroutine ps2_hud_init(state, preset)
    type(ps2_hud_state_t), intent(inout) :: state
    integer,               intent(in), optional :: preset

    state%preset = HUD_MANGOHUD
    if (present(preset)) state%preset = max(HUD_OFF, min(HUD_MANGOHUD, preset))
    state%hist_ms = 0.0_real32
    state%fps_hist_ms = 0.0_real32
    state%hist_idx = 0
    state%sample_count = 0
    state%fps = 60.0_real32
    state%cpu_ms = 0.0_real32
    state%min_ms = 0.0_real32
    state%avg_ms = 0.0_real32
    state%max_ms = 0.0_real32
    state%low1_fps = 60.0_real32
    state%prev_ticks = 0_c_int64_t
  end subroutine ps2_hud_init

  subroutine ps2_hud_cycle_preset(state, next_preset)
    type(ps2_hud_state_t), intent(inout) :: state
    integer,               intent(in), optional :: next_preset

    if (present(next_preset)) then
      state%preset = max(HUD_OFF, min(HUD_MANGOHUD, next_preset))
    else
      state%preset = mod(state%preset + 1, 3)
    end if
  end subroutine ps2_hud_cycle_preset

  subroutine ps2_hud_record(state, cpu_ms, frame_ms, ticks_now)
    type(ps2_hud_state_t), intent(inout) :: state
    real(real32),          intent(in)    :: cpu_ms
    real(real32),          intent(in), optional :: frame_ms
    integer(c_int64_t),    intent(in), optional :: ticks_now

    real(real32) :: eff_frame_ms, dt_ms, inst_fps, sum_ms, mn, mx, worst_f_ms
    integer :: i, n

    eff_frame_ms = max(16.667_real32, cpu_ms)
    if (present(frame_ms)) then
      if (frame_ms > 0.01_real32) eff_frame_ms = frame_ms
    else if (present(ticks_now)) then
      if (state%prev_ticks > 0_c_int64_t .and. ticks_now > state%prev_ticks) then
        dt_ms = real(ticks_now - state%prev_ticks, real32) * 1000.0_real32 / &
                real(max(1_c_int64_t, ps2_timer_hz()), real32)
        if (dt_ms >= 0.5_real32 .and. dt_ms <= 500.0_real32) eff_frame_ms = dt_ms
      end if
      state%prev_ticks = ticks_now
    end if

    inst_fps = min(99.9_real32, 1000.0_real32 / max(1.0_real32, eff_frame_ms))
    if (state%sample_count == 0) then
      state%fps = inst_fps
    else
      state%fps = 0.85_real32 * state%fps + 0.15_real32 * inst_fps
    end if
    state%cpu_ms = max(0.0_real32, cpu_ms)

    state%hist_idx = mod(state%hist_idx, PS2_HUD_HIST_N) + 1
    state%sample_count = min(PS2_HUD_HIST_N, state%sample_count + 1)
    state%hist_ms(state%hist_idx) = state%cpu_ms
    state%fps_hist_ms(state%hist_idx) = eff_frame_ms

    n = state%sample_count
    mn = state%hist_ms(1)
    mx = state%hist_ms(1)
    sum_ms = 0.0_real32
    worst_f_ms = state%fps_hist_ms(1)
    do i = 1, n
      mn = min(mn, state%hist_ms(i))
      mx = max(mx, state%hist_ms(i))
      sum_ms = sum_ms + state%hist_ms(i)
      worst_f_ms = max(worst_f_ms, state%fps_hist_ms(i))
    end do
    state%min_ms = mn
    state%max_ms = mx
    state%avg_ms = sum_ms / real(n, real32)
    state%low1_fps = min(state%fps, 1000.0_real32 / max(1.0_real32, worst_f_ms))
  end subroutine ps2_hud_record

  subroutine emit_text(x0, y0, sx, sy, r, g, b, a, str, emit_rect)
    integer,          intent(in) :: x0, y0, sx, sy, r, g, b, a
    character(len=*), intent(in) :: str
    procedure(ps2_hud_emit_rect_iface) :: emit_rect

    integer :: len_s, i, ch, idx, row, bits, col, c0, gx, py0, py1, px0, px1, adv

    len_s = len_trim(str)
    if (len_s <= 0) return
    adv = 6 * sx

    do i = 1, len_s
      ch = iachar(str(i:i))
      if (ch >= 97 .and. ch <= 122) ch = ch - 32
      if (ch == 124) then
        idx = 65
      else if (ch >= 32 .and. ch <= 95) then
        idx = ch - 31
      else
        idx = 1
      end if
      if (idx == 1) cycle

      gx = x0 + (i - 1) * adv
      do row = 1, 7
        bits = K_FONT5X7(row, idx)
        if (bits == 0) cycle
        py0 = y0 + (row - 1) * sy
        py1 = y0 + row * sy
        col = 0
        do while (col < 5)
          do while (col < 5)
            if (btest(bits, 4 - col)) exit
            col = col + 1
          end do
          if (col >= 5) exit
          c0 = col
          do while (col < 5)
            if (.not. btest(bits, 4 - col)) exit
            col = col + 1
          end do
          px0 = gx + c0 * sx
          px1 = gx + col * sx
          call emit_rect(px0, py0, px1, py1, r, g, b, a)
        end do
      end do
    end do
  end subroutine emit_text

  subroutine fps_color(fps_val, r, g, b)
    real(real32), intent(in)  :: fps_val
    integer,      intent(out) :: r, g, b
    if (fps_val >= 54.0_real32) then
      r = 68;  g = 232; b = 136
    else if (fps_val >= 28.0_real32) then
      r = 248; g = 200; b = 72
    else
      r = 255; g = 84;  b = 92
    end if
  end subroutine fps_color

  subroutine format_f4_1(val, out_str)
    real(real32),     intent(in)  :: val
    character(len=4), intent(out) :: out_str
    real(real32) :: v
    v = max(0.0_real32, min(99.9_real32, val))
    write(out_str, '(F4.1)') v
    if (out_str(1:1) == ' ') out_str(1:1) = ' '
  end subroutine format_f4_1

  subroutine format_ms(val, out_str)
    real(real32),     intent(in)  :: val
    character(len=8), intent(out) :: out_str
    real(real32) :: v
    character(len=8) :: tmp
    v = max(0.0_real32, min(999.9_real32, val))
    write(tmp, '(F5.1,A)') v, "MS"
    out_str = adjustl(tmp)
  end subroutine format_ms

  subroutine format_count(n, out_str)
    integer,          intent(in)  :: n
    character(len=6), intent(out) :: out_str
    character(len=8) :: tmp, adj
    integer :: nv
    nv = max(0, n)
    if (nv >= 100000) then
      write(tmp, '(I0,A)') nv / 1000, "K"
    else if (nv >= 10000) then
      write(tmp, '(F4.1,A)') real(nv, real32) / 1000.0_real32, "K"
    else
      write(tmp, '(I0)') nv
    end if
    adj = adjustl(tmp)
    out_str = adj(1:6)
  end subroutine format_count

  subroutine emit_kv_row(tx, y, inner_w, sx, sy, key_str, val_str, vr, vg, vb, emit_rect)
    integer,          intent(in) :: tx, y, inner_w, sx, sy, vr, vg, vb
    character(len=*), intent(in) :: key_str, val_str
    procedure(ps2_hud_emit_rect_iface) :: emit_rect
    integer :: vlen, vx

    call emit_text(tx, y, sx, sy, 152, 192, 224, 128, trim(key_str), emit_rect)
    vlen = len_trim(val_str)
    if (vlen > 0) then
      vx = max(tx, tx + inner_w - vlen * 6 * sx)
      call emit_text(vx, y, sx, sy, vr, vg, vb, 128, trim(val_str), emit_rect)
    end if
  end subroutine emit_kv_row

  subroutine render_compact(state, stats, scr_w, sx, sy, mx, my, pad, emit_rect)
    type(ps2_hud_state_t), intent(in) :: state
    type(ps2_hud_stats_t), intent(in) :: stats
    integer,               intent(in) :: scr_w, sx, sy, mx, my, pad
    procedure(ps2_hud_emit_rect_iface) :: emit_rect

    real(real32) :: fps_use, cpu_use
    character(len=4) :: fps_s
    character(len=8) :: cpu_s, mode_s
    character(len=6) :: rem_s
    character(len=32) :: mid_s, end_s
    integer :: fr, fg, fb, rr, rg, rb
    integer :: accent_w, x0, y0, x1, y1, tx, ty, total_chars, box_w, box_h

    fps_use = merge(stats%fps, state%fps, stats%fps > 0.01_real32)
    cpu_use = merge(stats%cpu_ms, state%cpu_ms, stats%cpu_ms > 0.0_real32)
    call format_f4_1(fps_use, fps_s)
    call format_ms(cpu_use, cpu_s)
    mode_s = adjustl(stats%mode_label)
    if (len_trim(mode_s) == 0) mode_s = "480P"
    rem_s = merge("REMOTE", "IDLE  ", stats%remote_active)

    mid_s = " | CPU:" // trim(cpu_s) // " | " // trim(mode_s) // " |"
    end_s = " " // trim(rem_s)
    total_chars = 4 + len_trim(fps_s) + len_trim(mid_s) + len_trim(end_s)

    accent_w = max(2, 3 * sx)
    box_w = min(scr_w - 2 * mx, accent_w + 2 * pad + total_chars * 6 * sx)
    box_h = 2 * pad + 7 * sy
    x0 = mx; y0 = my
    x1 = x0 + box_w; y1 = y0 + box_h

    call emit_rect(x0, y0, x1, y1, 8, 14, 24, 96)
    call emit_rect(x0, y0, x0 + accent_w, y1, 40, 224, 140, 128)
    call emit_rect(x0 + accent_w, y0, x1, y0 + sy, 42, 114, 150, 92)
    call emit_rect(x0 + accent_w, y1 - sy, x1, y1, 36, 94, 128, 92)

    tx = x0 + accent_w + pad
    ty = y0 + pad
    call emit_text(tx, ty, sx, sy, 128, 224, 244, 128, "FPS:", emit_rect)
    tx = tx + 4 * 6 * sx

    call fps_color(fps_use, fr, fg, fb)
    call emit_text(tx, ty, sx, sy, fr, fg, fb, 128, trim(fps_s), emit_rect)
    tx = tx + len_trim(fps_s) * 6 * sx

    call emit_text(tx, ty, sx, sy, 222, 236, 246, 128, trim(mid_s), emit_rect)
    tx = tx + (len_trim(mid_s) + 1) * 6 * sx

    if (stats%remote_active) then
      rr = 68; rg = 232; rb = 136
    else
      rr = 148; rg = 172; rb = 196
    end if
    call emit_text(tx, ty, sx, sy, rr, rg, rb, 128, trim(rem_s), emit_rect)
  end subroutine render_compact

  subroutine render_mangohud(state, stats, scr_w, scr_h, sx, sy, mx, my, pad, line_h, gh, emit_rect)
    type(ps2_hud_state_t), intent(in) :: state
    type(ps2_hud_stats_t), intent(in) :: stats
    integer,               intent(in) :: scr_w, scr_h, sx, sy, mx, my, pad, line_h, gh
    procedure(ps2_hud_emit_rect_iface) :: emit_rect

    real(real32) :: fps_use, cpu_use, low1_use, scale_ms, v_ms
    character(len=4)  :: fps_s, low_s, min_s, avg_s, max_s
    character(len=8)  :: cpu_s, s1_s, s2_s, s3_s, mode_s, vram_s, heap_s
    character(len=6)  :: v_s, t_s
    character(len=16) :: vt_s, vh_s
    character(len=32) :: foot_s
    logical :: has_s1, has_s2, has_s3, has_preset
    integer :: cols, accent_w, inner_w, box_w, box_h, n_rows
    integer :: x0, y0, x1, y1, tx, cy, hero_h, hero_rx
    integer :: fr, fg, fb, lr, lg, lb, br, bg, bb, ba
    integer :: heap_kb_val, gx0, gy0, gx1, gy1, gw, j, idx, bx0, bx1, bh, y_ref
    integer :: div_y1, div_y2

    fps_use  = merge(stats%fps, state%fps, stats%fps > 0.01_real32)
    cpu_use  = merge(stats%cpu_ms, state%cpu_ms, stats%cpu_ms > 0.0_real32)
    low1_use = merge(state%low1_fps, fps_use, state%sample_count > 0)

    heap_kb_val = stats%heap_kb
    if (heap_kb_val < 0) heap_kb_val = int(ps2_fortran_heap_in_use() / 1024_c_size_t)

    has_s1     = (len_trim(stats%stage1_lbl) > 0)
    has_s2     = (len_trim(stats%stage2_lbl) > 0)
    has_s3     = (len_trim(stats%stage3_lbl) > 0)
    has_preset = (len_trim(stats%preset_label) > 0)

    n_rows = 4
    if (has_s1) n_rows = n_rows + 1
    if (has_s2) n_rows = n_rows + 1
    if (has_s3) n_rows = n_rows + 1
    if (has_preset) n_rows = n_rows + 1

    cols     = merge(22, 26, scr_w <= 320)
    accent_w = max(2, 3 * sx)
    inner_w  = cols * 6 * sx
    box_w    = min(scr_w - 2 * mx, accent_w + 2 * pad + inner_w)
    inner_w  = max(12 * 6 * sx, box_w - accent_w - 2 * pad)
    hero_h   = 16 * sy
    box_h    = 2 * pad + line_h + 3 * sy + hero_h + n_rows * line_h + 3 * sy + line_h + gh
    if (my + box_h > scr_h - 2) then
      box_h = max(60, scr_h - my - 2)
    end if

    x0 = mx; y0 = my
    x1 = x0 + box_w; y1 = y0 + box_h
    tx = x0 + accent_w + pad

    ! Card backdrop + header band + left 3px MangoHud accent strip + borders
    call emit_rect(x0, y0, x1, y1, 8, 14, 24, 96)
    call emit_rect(x0 + accent_w, y0, x1, y0 + pad + line_h + sy, 14, 26, 44, 108)
    call emit_rect(x0, y0, x0 + accent_w, y1, 40, 224, 140, 128)
    call emit_rect(x0 + accent_w, y0, x1, y0 + sy, 44, 118, 152, 92)
    call emit_rect(x0 + accent_w, y1 - sy, x1, y1, 32, 86, 118, 92)

    ! Header: PS2-FORTRAN (left) + mode_label (right)
    cy = y0 + pad
    mode_s = adjustl(stats%mode_label)
    if (len_trim(mode_s) == 0) mode_s = "480P"
    call emit_text(tx, cy, sx, sy, 84, 232, 244, 128, "PS2-FORTRAN", emit_rect)
    call emit_text(max(tx, tx + inner_w - len_trim(mode_s) * 6 * sx), cy, sx, sy, &
                   214, 230, 248, 128, trim(mode_s), emit_rect)

    div_y1 = cy + line_h
    call emit_rect(tx, div_y1, x1 - pad, div_y1 + sy, 42, 104, 138, 88)
    cy = div_y1 + 3 * sy

    ! Hero FPS line: 2x height FPS + FPS/CPU_MS + 1% LOW
    call format_f4_1(fps_use, fps_s)
    call fps_color(fps_use, fr, fg, fb)
    call emit_text(tx, cy, 2 * sx, 2 * sy, fr, fg, fb, 128, trim(fps_s), emit_rect)

    call format_ms(cpu_use, cpu_s)
    call format_f4_1(low1_use, low_s)
    call fps_color(low1_use, lr, lg, lb)

    hero_rx = tx + 4 * 6 * 2 * sx + 4 * sx
    call emit_text(hero_rx, cy, sx, sy, 150, 200, 224, 128, "FPS", emit_rect)
    call emit_text(max(hero_rx, tx + inner_w - len_trim(cpu_s) * 6 * sx), cy, sx, sy, &
                   244, 238, 222, 128, trim(cpu_s), emit_rect)

    call emit_text(hero_rx, cy + 8 * sy, sx, sy, 146, 184, 212, 128, "1% LOW", emit_rect)
    call emit_text(max(hero_rx, tx + inner_w - len_trim(low_s) * 6 * sx), cy + 8 * sy, sx, sy, &
                   lr, lg, lb, 128, trim(low_s), emit_rect)

    cy = cy + hero_h

    ! 2-column aligned telemetry rows
    call emit_kv_row(tx, cy, inner_w, sx, sy, "EE CPU", trim(cpu_s), 244, 238, 222, emit_rect)
    cy = cy + line_h

    if (has_s1) then
      call format_ms(stats%stage1_ms, s1_s)
      call emit_kv_row(tx, cy, inner_w, sx, sy, trim(stats%stage1_lbl), trim(s1_s), 130, 234, 220, emit_rect)
      cy = cy + line_h
    end if
    if (has_s2) then
      call format_ms(stats%stage2_ms, s2_s)
      call emit_kv_row(tx, cy, inner_w, sx, sy, trim(stats%stage2_lbl), trim(s2_s), 248, 212, 114, emit_rect)
      cy = cy + line_h
    end if
    if (has_s3) then
      call format_ms(stats%stage3_ms, s3_s)
      call emit_kv_row(tx, cy, inner_w, sx, sy, trim(stats%stage3_lbl), trim(s3_s), 168, 216, 255, emit_rect)
      cy = cy + line_h
    end if

    call format_count(stats%verts, v_s)
    call format_count(stats%tris, t_s)
    vt_s = trim(v_s) // "/" // trim(t_s)
    call emit_kv_row(tx, cy, inner_w, sx, sy, "VERTS/TRIS", trim(vt_s), 244, 212, 120, emit_rect)
    cy = cy + line_h

    write(vram_s, '(I0,A)') max(0, stats%vram_kb), "K"
    write(heap_s, '(I0,A)') max(0, heap_kb_val), "K"
    vh_s = trim(adjustl(vram_s)) // "/" // trim(adjustl(heap_s))
    call emit_kv_row(tx, cy, inner_w, sx, sy, "VRAM/HEAP", trim(vh_s), 144, 220, 255, emit_rect)
    cy = cy + line_h

    if (has_preset) then
      call emit_kv_row(tx, cy, inner_w, sx, sy, "PRESET", trim(stats%preset_label), 210, 228, 246, emit_rect)
      cy = cy + line_h
    end if

    if (stats%remote_active) then
      call emit_kv_row(tx, cy, inner_w, sx, sy, "REMOTE", "ON", 68, 232, 136, emit_rect)
    else
      call emit_kv_row(tx, cy, inner_w, sx, sy, "REMOTE", "IDLE", 148, 172, 196, emit_rect)
    end if
    cy = cy + line_h

    ! Footer divider + MIN / AVG / MAX + 60-sample frametime graph + 16.6MS line
    div_y2 = cy
    call emit_rect(tx, div_y2, x1 - pad, div_y2 + sy, 42, 104, 138, 88)
    cy = div_y2 + 3 * sy

    call format_f4_1(state%min_ms, min_s)
    call format_f4_1(state%avg_ms, avg_s)
    call format_f4_1(state%max_ms, max_s)
    if (cols >= 26) then
      foot_s = "MIN " // trim(adjustl(min_s)) // " AVG " // trim(adjustl(avg_s)) // &
               " MAX " // trim(adjustl(max_s))
    else
      foot_s = "MN:" // trim(adjustl(min_s)) // " AV:" // trim(adjustl(avg_s)) // &
               " MX:" // trim(adjustl(max_s))
    end if
    call emit_text(tx, cy, sx, sy, 176, 208, 232, 128, trim(foot_s), emit_rect)
    cy = cy + line_h

    gx0 = tx; gx1 = tx + inner_w
    gy0 = cy; gy1 = min(y1 - pad, gy0 + gh)
    if (gy1 <= gy0 + 4) return
    gw = max(PS2_HUD_HIST_N, gx1 - gx0)

    call emit_rect(gx0, gy0, gx1, gy1, 4, 8, 16, 110)

    scale_ms = max(25.0_real32, state%max_ms * 1.15_real32)
    do j = 0, PS2_HUD_HIST_N - 1
      idx = mod(state%hist_idx + j, PS2_HUD_HIST_N) + 1
      v_ms = state%hist_ms(idx)
      if (v_ms <= 0.01_real32) cycle
      bx0 = gx0 + (j * gw) / PS2_HUD_HIST_N
      bx1 = max(bx0 + 1, gx0 + ((j + 1) * gw) / PS2_HUD_HIST_N)
      bh  = max(1, min(gy1 - gy0, nint(v_ms * real(gy1 - gy0, real32) / scale_ms)))
      if (v_ms <= 14.3_real32) then
        br = 68;  bg = 232; bb = 136; ba = 118
      else if (v_ms <= 16.7_real32) then
        br = 248; bg = 200; bb = 72;  ba = 122
      else
        br = 255; bg = 84;  bb = 92;  ba = 124
      end if
      call emit_rect(bx0, gy1 - bh, bx1, gy1, br, bg, bb, ba)
    end do

    y_ref = gy1 - max(1, min(gy1 - gy0 - 1, nint(16.6_real32 * real(gy1 - gy0, real32) / scale_ms)))
    call emit_rect(gx0, y_ref, gx1, y_ref + sy, 255, 180, 64, 96)
  end subroutine render_mangohud

  subroutine ps2_hud_render(state, stats, scr_w, scr_h, emit_rect)
    type(ps2_hud_state_t), intent(in) :: state
    type(ps2_hud_stats_t), intent(in) :: stats
    integer,               intent(in) :: scr_w, scr_h
    procedure(ps2_hud_emit_rect_iface) :: emit_rect

    integer :: sx, sy, mx, my, pad, line_h, gh

    if (state%preset == HUD_OFF) return
    if (scr_w <= 0 .or. scr_h <= 0) return

    if (scr_w <= 320) then
      sx = 1; sy = 1; mx = 4;  my = 3;  pad = 3; line_h = 8;  gh = 16
    else if (scr_w == 640 .and. scr_h == 720) then
      sx = 1; sy = 2; mx = 12; my = 14; pad = 6; line_h = 18; gh = 52
    else if (scr_h <= 260) then
      sx = 1; sy = 1; mx = 8;  my = 5;  pad = 4; line_h = 8;  gh = 18
    else if (scr_w >= 900) then
      sx = 1; sy = 1; mx = 16; my = 12; pad = 6; line_h = 9;  gh = 26
    else
      sx = 1; sy = 1; mx = 12; my = 10; pad = 6; line_h = 9;  gh = 26
    end if

    if (state%preset == HUD_COMPACT) then
      call render_compact(state, stats, scr_w, sx, sy, mx, my, pad, emit_rect)
    else
      call render_mangohud(state, stats, scr_w, scr_h, sx, sy, mx, my, pad, line_h, gh, emit_rect)
    end if
  end subroutine ps2_hud_render

end module ps2sdk_hud
