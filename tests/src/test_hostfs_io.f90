program test_hostfs_io
  implicit none
  integer :: ios
  character(len=64) :: line

  print *, "Hello from formatted external stdout on PS2!"
  open(unit=11, file="host:ps2_hostfs_roundtrip.txt", status="replace", action="write", iostat=ios)
  if (ios /= 0) stop 2
  write(11, '(A,1X,I0)') "HOSTFS_OK", 2026
  close(11)

  open(unit=11, file="host:ps2_hostfs_roundtrip.txt", status="old", action="read", iostat=ios)
  if (ios /= 0) stop 3
  read(11, '(A)', iostat=ios) line
  close(11)
  if (ios /= 0 .or. trim(line) /= "HOSTFS_OK 2026") stop 4
  print *, trim(line)
  print *, "__PS2_DONE__ 0"
  stop 0
end program test_hostfs_io
