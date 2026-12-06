!! Zero-allocation O(N) back-to-front depth sorter using 16 coarse bins
!! and stdlib_sorting fallback on dense bins.
module uw_alpha_sort
  use, intrinsic :: iso_c_binding
  use ps2sdk
  use uw_types
  use stdlib_sorting, only: sort_index
  implicit none
  private

  type(uw_sort_item_t), public, save :: g_sort_items(MAX_SORT_ITEMS)
  integer(c_int32_t),   save :: s_bin_counts(SORT_BINS)
  integer(c_int32_t),   save :: s_bin_offsets(SORT_BINS)
  type(uw_sort_item_t), save :: s_bin_tmp(MAX_SORT_ITEMS)
  integer,              public, save :: g_sort_count = 0
  integer(c_int32_t),   save :: s_radix_keys(MAX_SORT_ITEMS)
  integer(c_int32_t),   save :: s_radix_idx(MAX_SORT_ITEMS)
  real(c_float),        public, save :: g_last_sort_ms = 0.0_c_float

  public :: uw_alpha_sort_bytes, uw_sort_item_kind, uw_sort_item_index
  public :: uw_alpha_sort_begin, uw_alpha_sort_push, uw_alpha_sort_execute

contains

  integer(c_size_t) function uw_alpha_sort_bytes() result(bytes)
    bytes = size(g_sort_items, kind=c_size_t) * 8_c_size_t
  end function uw_alpha_sort_bytes

  pure integer function uw_sort_item_kind(item) result(k)
    type(uw_sort_item_t), intent(in) :: item
    k = int(ishft(item%payload, -16))
  end function uw_sort_item_kind

  pure integer function uw_sort_item_index(item) result(idx)
    type(uw_sort_item_t), intent(in) :: item
    idx = int(iand(item%payload, 65535_c_int32_t))
  end function uw_sort_item_index

  subroutine uw_alpha_sort_begin()
    g_sort_count = 0
  end subroutine uw_alpha_sort_begin

  subroutine uw_alpha_sort_push(depth_cam, kind, idx)
    real(c_float), intent(in) :: depth_cam
    integer, intent(in) :: kind, idx
    integer(c_int32_t) :: dkey
    if (g_sort_count >= MAX_SORT_ITEMS) return
    if (depth_cam < CAM_NEAR .or. depth_cam > FOG_END + 10.0_c_float) return
    dkey = int(max(0, min(65535, nint(depth_cam * 590.0_c_float))), c_int32_t)
    g_sort_count = g_sort_count + 1
    g_sort_items(g_sort_count)%depth_key = dkey
    g_sort_items(g_sort_count)%payload   = ior(ishft(int(kind, c_int32_t), 16), &
                                               iand(int(idx, c_int32_t), 65535_c_int32_t))
  end subroutine uw_alpha_sort_push

  subroutine uw_alpha_sort_execute()
    integer(c_int64_t) :: t0, t1, rate
    integer :: i, b, pos, n, b_start, b_end, j
    type(uw_sort_item_t) :: key_item

    n = g_sort_count
    if (n <= 1) then
      g_last_sort_ms = 0.0_c_float
      return
    end if

    t0 = ps2_fortran_timer_t0_ticks64()

    s_bin_counts = 0
    do i = 1, n
      b = max(1, min(SORT_BINS, SORT_BINS - int(ishft(g_sort_items(i)%depth_key, -12))))
      s_bin_counts(b) = s_bin_counts(b) + 1
    end do

    s_bin_offsets(1) = 1
    do b = 2, SORT_BINS
      s_bin_offsets(b) = s_bin_offsets(b - 1) + s_bin_counts(b - 1)
    end do

    s_bin_counts = 0
    do i = 1, n
      b = max(1, min(SORT_BINS, SORT_BINS - int(ishft(g_sort_items(i)%depth_key, -12))))
      pos = s_bin_offsets(b) + s_bin_counts(b)
      s_bin_counts(b) = s_bin_counts(b) + 1
      s_bin_tmp(pos) = g_sort_items(i)
    end do

    do b = 1, SORT_BINS
      if (s_bin_counts(b) <= 0) cycle
      b_start = s_bin_offsets(b)
      b_end   = b_start + s_bin_counts(b) - 1
      if (s_bin_counts(b) == 1) then
        g_sort_items(b_start) = s_bin_tmp(b_start)
      else if (s_bin_counts(b) > 96) then
        do i = b_start, b_end
          s_radix_keys(i) = -s_bin_tmp(i)%depth_key
        end do
        call sort_index(s_radix_keys(b_start:b_end), s_radix_idx(1:s_bin_counts(b)))
        do i = 1, s_bin_counts(b)
          g_sort_items(b_start + i - 1) = s_bin_tmp(b_start + s_radix_idx(i) - 1)
        end do
      else
        do i = b_start + 1, b_end
          key_item = s_bin_tmp(i)
          j = i - 1
          do while (j >= b_start)
            if (s_bin_tmp(j)%depth_key >= key_item%depth_key) exit
            s_bin_tmp(j + 1) = s_bin_tmp(j)
            j = j - 1
          end do
          s_bin_tmp(j + 1) = key_item
        end do
        g_sort_items(b_start:b_end) = s_bin_tmp(b_start:b_end)
      end if
    end do

    t1 = ps2_fortran_timer_t0_ticks64()
    rate = max(1_c_int64_t, int(ps2_fortran_timer_t0_rate_hz(), c_int64_t))
    g_last_sort_ms = real(t1 - t0, c_float) * 1000.0_c_float / real(rate, c_float)
  end subroutine uw_alpha_sort_execute

end module uw_alpha_sort
