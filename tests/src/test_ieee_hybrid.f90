program test_ieee_hybrid
  use, intrinsic :: ieee_arithmetic
  use, intrinsic :: ieee_exceptions
  use, intrinsic :: ieee_features
  use ps2_test_io
  use ps2_ieee_ops
  implicit none

  real(4) :: r4, r4_sub, r4_max_bits, r4_nan_bits
  real(8) :: r8, qnan8, pinf8, ninf8, sub8, nan_arith8, inf_div8, sqrt_neg8, one8, zero8
  type(ieee_status_type) :: saved_status
  type(ieee_modes_type) :: saved_modes
  type(ieee_round_type) :: rmode
  type(ieee_features_type) :: feat
  integer :: failures, k
  character(len=128) :: line

  failures = 0
  r4 = 1.5_4
  r8 = 2.5d0
  one8 = 1.0d0
  zero8 = 0.0d0

  ! 1. Truthful REAL(4) non-IEEE hardware capability reporting
  call check_bool("r4_no_datatype", .not. ieee_support_datatype(r4), failures)
  call check_bool("r4_no_nan", .not. ieee_support_nan(r4), failures)
  call check_bool("r4_no_inf", .not. ieee_support_inf(r4), failures)
  call check_bool("r4_no_denormal", .not. ieee_support_denormal(r4), failures)
  call check_bool("r4_no_subnormal", .not. ieee_support_subnormal(r4), failures)
  call check_bool("r4_no_divide", .not. ieee_support_divide(r4), failures)
  call check_bool("r4_no_sqrt", .not. ieee_support_sqrt(r4), failures)
  call check_bool("r4_no_standard", .not. ieee_support_standard(r4), failures)
  call check_bool("r4_yes_io", ieee_support_io(r4), failures)

  ! 2. No-argument capability queries report .false. when ANY real kind is non-IEEE
  call check_bool("noarg_no_datatype", .not. ieee_support_datatype(), failures)
  call check_bool("noarg_no_nan", .not. ieee_support_nan(), failures)
  call check_bool("noarg_no_inf", .not. ieee_support_inf(), failures)
  call check_bool("noarg_no_standard", .not. ieee_support_standard(), failures)
  call check_bool("noarg_yes_io", ieee_support_io(), failures)
  call check_bool("no_rounding_support", .not. ieee_support_rounding(ieee_nearest), failures)
  call check_bool("no_flag_support", .not. ieee_support_flag(ieee_invalid), failures)
  call check_bool("no_halting_support", .not. ieee_support_halting(ieee_invalid), failures)

  ! 3. IEEE_SELECTED_REAL_KIND skips non-IEEE REAL(4) cleanly in favor of REAL(8)
  k = ieee_selected_real_kind(6, 30)
  call check_bool("selected_kind_p6_is_8", k == 8, failures)
  call check_bool("selected_kind_default_is_8", ieee_selected_real_kind() == 8, failures)
  call check_bool("selected_kind_p15_is_8", ieee_selected_real_kind(15) == 8, failures)
  call check_bool("selected_kind_p30_neg", ieee_selected_real_kind(30) < 0, failures)

  ! 4. Truthful REAL(8) soft-fp IEEE capability reporting
  call check_bool("r8_yes_datatype", ieee_support_datatype(r8), failures)
  call check_bool("r8_yes_nan", ieee_support_nan(r8), failures)
  call check_bool("r8_yes_inf", ieee_support_inf(r8), failures)
  call check_bool("r8_yes_denormal", ieee_support_denormal(r8), failures)
  call check_bool("r8_yes_subnormal", ieee_support_subnormal(r8), failures)
  call check_bool("r8_yes_divide", ieee_support_divide(r8), failures)
  call check_bool("r8_yes_sqrt", ieee_support_sqrt(r8), failures)
  call check_bool("r8_no_standard", .not. ieee_support_standard(r8), failures)

  ! 5. REAL(8) IEEE NaN, +Inf, -Inf, subnormals, and exceptions runtime arithmetic
  qnan8 = value_r8_rt(ieee_quiet_nan)
  pinf8 = value_r8_rt(ieee_positive_inf)
  ninf8 = value_r8_rt(ieee_negative_inf)

  call check_bool("r8_qnan_is_nan", isnan_r8_rt(qnan8), failures)
  call check_bool("r8_qnan_not_finite", .not. isfin_r8_rt(qnan8), failures)
  call check_bool("r8_qnan_ne_self", qnan8 /= qnan8, failures)
  call check_bool("r8_qnan_class", class_r8_rt(qnan8) == ieee_quiet_nan, failures)

  call check_bool("r8_pinf_not_nan", .not. isnan_r8_rt(pinf8), failures)
  call check_bool("r8_pinf_not_finite", .not. isfin_r8_rt(pinf8), failures)
  call check_bool("r8_pinf_gt_huge", pinf8 > mul_r8(huge(r8), 0.5d0), failures)
  call check_bool("r8_pinf_class", class_r8_rt(pinf8) == ieee_positive_inf, failures)
  call check_bool("r8_ninf_class", class_r8_rt(ninf8) == ieee_negative_inf, failures)

  inf_div8 = div_r8(one8, zero8)
  call check_bool("r8_div0_is_pinf", (.not. isfin_r8_rt(inf_div8)) .and. (inf_div8 > 0.0d0), failures)

  nan_arith8 = sub_r8(pinf8, inf_div8)
  call check_bool("r8_inf_minus_inf_nan", isnan_r8_rt(nan_arith8), failures)
  call check_bool("r8_inf_times_zero_nan", isnan_r8_rt(mul_r8(pinf8, zero8)), failures)

  sqrt_neg8 = sqrt_r8(-one8)
  call check_bool("r8_sqrt_neg1_nan", isnan_r8_rt(sqrt_neg8), failures)

  sub8 = mul_r8(tiny(r8), 0.25d0)
  call check_bool("r8_subnormal_nonzero", sub8 > 0.0d0 .and. sub8 < tiny(r8), failures)
  call check_bool("r8_subnormal_class", class_r8_rt(sub8) == ieee_positive_denormal, failures)

  ! 6. REAL(4) PS2 R5900 hardware FPU semantics preserved (-mhard-float + FTZ)
  call check_bool("r4_normal_finite", isfin_r4_rt(r4) .and. ieee_is_normal(r4), failures)
  r4_sub = mul_r4(tiny(r4), 0.25_4)
  call check_bool("r4_hw_ftz_zero", r4_sub == 0.0_4, failures)
  ! Bit patterns 0x7F800000 and 0x7FC00000 are normal/finite numbers on PS2 R5900 FPU
  r4_max_bits = transfer(int(z'7F800000'), r4)
  r4_nan_bits = transfer(int(z'7FC00000'), r4)
  call check_bool("r4_7f800000_finite", isfin_r4_rt(r4_max_bits), failures)
  call check_bool("r4_7fc00000_not_nan", .not. isnan_r4_rt(r4_nan_bits), failures)

  ! 7. IEEE_EXCEPTIONS / IEEE_FEATURES link & safe no-op roundtrip
  call ieee_get_status(saved_status)
  call ieee_set_status(saved_status)
  call ieee_get_modes(saved_modes)
  call ieee_set_modes(saved_modes)
  call ieee_get_rounding_mode(rmode)
  call check_bool("round_mode_query_ok", rmode == ieee_other .or. rmode == ieee_nearest .or. rmode == ieee_to_zero, failures)
  feat = ieee_nan
  call check_bool("ieee_features_constant", same_type_as(feat, ieee_nan), failures)

  write(line, '(A,I0)') "SUMMARY failures=", failures
  call out_line(trim(line))
  if (failures /= 0) then
    call out_line("__PS2_DONE__ 1")
    stop 1
  end if
  call out_line("__PS2_DONE__ 0")
  stop 0
end program test_ieee_hybrid
