module ps2_ieee_ops
  use, intrinsic :: ieee_arithmetic
  implicit none
contains
  function div_r8(a, b) result(r)
    real(8), intent(in) :: a, b
    real(8) :: r
    r = a / b
  end function

  function sub_r8(a, b) result(r)
    real(8), intent(in) :: a, b
    real(8) :: r
    r = a - b
  end function

  function mul_r8(a, b) result(r)
    real(8), intent(in) :: a, b
    real(8) :: r
    r = a * b
  end function

  function sqrt_r8(a) result(r)
    real(8), intent(in) :: a
    real(8) :: r
    r = sqrt(a)
  end function

  function mul_r4(a, b) result(r)
    real(4), intent(in) :: a, b
    real(4) :: r
    r = a * b
  end function

  function class_r8_rt(x) result(c)
    real(8), intent(in) :: x
    type(ieee_class_type) :: c
    c = ieee_class(x)
  end function

  function value_r8_rt(c) result(r)
    type(ieee_class_type), intent(in) :: c
    real(8) :: r
    r = ieee_value(0.0d0, c)
  end function

  function isnan_r8_rt(x) result(ok)
    real(8), intent(in) :: x
    logical :: ok
    ok = ieee_is_nan(x)
  end function

  function isfin_r8_rt(x) result(ok)
    real(8), intent(in) :: x
    logical :: ok
    ok = ieee_is_finite(x)
  end function

  function isnan_r4_rt(x) result(ok)
    real(4), intent(in) :: x
    logical :: ok
    ok = ieee_is_nan(x)
  end function

  function isfin_r4_rt(x) result(ok)
    real(4), intent(in) :: x
    logical :: ok
    ok = ieee_is_finite(x)
  end function
end module ps2_ieee_ops
