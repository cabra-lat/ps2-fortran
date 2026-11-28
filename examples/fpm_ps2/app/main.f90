program fpm_ps2_main
  use, intrinsic :: iso_c_binding
  use ps2_fpm_math
  implicit none

  real :: vec(4), nrm
  integer(c_int32_t) :: csum
  character(len=128) :: line

  vec = [3.0, 4.0, 12.0, 0.0]
  nrm = fpm_norm2(vec)
  csum = ps2_fpm_add_c(19_c_int32_t, 23_c_int32_t)

  write(line, '(A,F6.2,A,I0)') "fpm_ps2: norm=", nrm, " c_add=", csum
  call fpm_log(trim(line))

  if (abs(nrm - 13.0) < 1e-4 .and. csum == 42) then
    call fpm_log("__PS2_DONE__ 0")
    stop 0
  else
    call fpm_log("__PS2_DONE__ 1")
    stop 1
  end if
end program fpm_ps2_main
