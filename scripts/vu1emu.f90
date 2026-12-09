! VU microcode emulator for the subset emitted by the vu-elf GCC backend.
! Models the documented non-interlocking pipeline: register writes become
! visible LAT cycles after issue; reads return the committed value.
!
! Usage: vu1emu CODE.bin MEM.bin OUT.bin
!   CODE.bin : raw microcode words (8 bytes each)
!   MEM.bin  : initial VU data memory (int32 words, optional)
!   OUT.bin  : final VU data memory dump (int32 words)
program vu1emu
  use, intrinsic :: iso_fortran_env, only: int64, int32, real32
  implicit none

  integer, parameter :: NL = 4
  integer(int32) :: vf(0:31, NL), vi(0:15)
  integer(int32) :: mem(0:1023, NL)
  integer(int64) :: code(0:4095)
  integer :: ncode, pc, limit, cycle, stat, i, k
  logical :: ended, pending
  integer :: pending_target

  ! Delayed-write queue modelling the non-interlocking pipeline.
  integer, parameter :: LAT_VI = 2, LAT_VF = 4, LAT_BR = 2
  integer :: qn = 0
  integer(int32) :: vi_hist(0:15, 0:31)
  integer :: hist_head = 0
  integer :: q_kind(0:255), q_reg(0:255), q_lane(0:255), q_ready(0:255)
  integer(int32) :: q_val(0:255)

  character(len=256) :: codefile, infile, outfile
  call get_command_argument (1, codefile)
  call get_command_argument (2, infile)
  call get_command_argument (3, outfile)

  call load_code (trim (codefile))
  if (trim (infile) == "-") then
    call setup_default_mem ()
  else
    call load_mem (trim (infile))
  end if

  vf = 0
  vi = 0
  limit = 20000
  pc = 0
  ended = .false.
  pending = .false.
  do cycle = 1, limit
    call commit_writes ()
    hist_head = mod (hist_head + 1, 32)
    vi_hist (:, hist_head) = vi
    if (pc < 0 .or. pc >= ncode) then
      print '(A,I0)', "PC OUT OF RANGE: ", pc
      exit
    end if
    call exec_bundle (code(pc))
    if (ended) exit
    if (pending) then
      pc = pending_target
      pending = .false.
    else
      pc = pc + 1
    end if
  end do
  if (.not. ended) print '(A,I0)', "NO END BIT within cycles: ", limit
  print '(A,I0)', "stopped at pc=", pc
  print '(A,16(I0,1X))', "vi = ", vi
  do i = 4, 15
    print '(A,I0,A,4(1X,I0))', "q", i, " int:", mem (i, :)
    print '(A,I0,A,4(1X,F8.3))', "q", i, " flt:", (transfer (mem (i, k), 1.0), k = 1, 4)
  end do
  call dump_mem (trim (outfile))
  stop 0

contains

  subroutine load_code (f)
    character(len=*) :: f
    integer(int64) :: w
    ncode = 0
    open (10, file=f, access='stream', form='unformatted', status='old', iostat=stat)
    if (stat /= 0) then
      print *, "cannot open code file ", f
      stop 1
    end if
    do
      read (10, iostat=stat) w
      if (stat /= 0) exit
      code(ncode) = w
      ncode = ncode + 1
    end do
    close (10)
  end subroutine load_code

  subroutine setup_default_mem
    integer :: k
    mem = 0
    mem(0, 1) = 1
    mem(1, 1) = 4
    mem(2, 1) = 5
    mem(3, 1) = 6
    do k = 1, 4
      mem(4, k) = transfer (0.5 * k, 0_int32)
      mem(5, k) = transfer (1.0 * k, 0_int32)
    end do
  end subroutine setup_default_mem

  subroutine load_mem (f)
    character(len=*) :: f
    integer(int32) :: w
    integer :: idx
    idx = 0
    open (11, file=f, access='stream', form='unformatted', status='old', iostat=stat)
    if (stat /= 0) return
    do
      read (11, iostat=stat) w
      if (stat /= 0) exit
      mem(idx / NL, mod (idx, NL) + 1) = w
      idx = idx + 1
    end do
    close (11)
  end subroutine load_mem

  subroutine dump_mem (f)
    character(len=*) :: f
    integer :: q, l
    open (12, file=f, access='stream', form='unformatted', status='replace')
    do q = 0, 1023
      do l = 1, NL
        write (12) mem(q, l)
      end do
    end do
    close (12)
  end subroutine dump_mem

  integer function maddr (base, off)
    integer, intent(in) :: base, off
    ! VU data memory is 1024 qwords; addresses wrap around.
    maddr = iand (base + off, 1023)
  end function maddr

  integer(int32) function u32 (w)
    integer(int64), intent(in) :: w
    u32 = int (iand (w, int (z'FFFFFFFF', int64)), int32)
  end function u32

  integer(int32) function field (w, pos, bits)
    integer(int32), intent(in) :: w
    integer, intent(in) :: pos, bits
    field = iand (ishft (w, -pos), ishft (1_int32, bits) - 1)
  end function field

  integer function sext11 (v)
    integer, intent(in) :: v
    sext11 = v
    if (v >= 1024) sext11 = v - 2048
  end function sext11

  subroutine branch (off)
    integer, intent(in) :: off
    pending = .true.
    ! The delay slot (pc+1, a NOP in kernel code) is skipped here.
    pending_target = pc + 1 + off
  end subroutine branch

  subroutine branch_reg (target)
    integer, intent(in) :: target
    pending = .true.
    pending_target = target
  end subroutine branch_reg

  subroutine exec_bundle (bundle)
    integer(int64), intent(in) :: bundle
    integer(int32) :: up, lo
    integer :: op, d, s, t, lane
    logical :: cond

    up = u32 (ishft (bundle, -32))
    lo = u32 (bundle)

    if (up == int (z'400002FF', int32)) then
      ended = .true.
    else if (up /= int (z'000002FF', int32)) then
      op = field (up, 0, 6)
      select case (op)
      case (int (z'28'), int (z'2A'), int (z'2C'))
        do lane = 0, NL - 1
          if (iand (field (up, 21, 4), ishft (1, 3 - lane)) == 0) cycle
          d = field (up, 6, 5); s = field (up, 11, 5); t = field (up, 16, 5)
          select case (op)
          case (int (z'28'))
            call write_vf (d, lane + 1, &
                           transfer (transfer (vf (s, lane + 1), 1.0) &
                                     + transfer (vf (t, lane + 1), 1.0), 0_int32))
          case (int (z'2A'))
            call write_vf (d, lane + 1, &
                           transfer (transfer (vf (s, lane + 1), 1.0) &
                                     * transfer (vf (t, lane + 1), 1.0), 0_int32))
          case (int (z'2C'))
            call write_vf (d, lane + 1, &
                           transfer (transfer (vf (s, lane + 1), 1.0) &
                                     - transfer (vf (t, lane + 1), 1.0), 0_int32))
          end select
        end do
      case default
        print '(A,Z8.8)', "UNKNOWN UPPER: ", up
        ended = .true.
      end select
    end if

    if (iand (lo, int (z'80000000', int32)) == 0) then
      op = field (lo, 25, 7)
      select case (op)
      case (int (z'00'))
        t = field (lo, 16, 5); s = field (lo, 11, 5)
        do i = 1, NL
          call write_vf (t, i, mem (maddr (vi (s), sext11 (field (lo, 0, 11))), i))
        end do
      case (int (z'01'))
        t = field (lo, 11, 5); s = field (lo, 16, 5)
        mem (maddr (vi (s), sext11 (field (lo, 0, 11))), :) = vf (t, :)
      case (int (z'04'), int (z'05'))
        d = field (lo, 16, 5); s = field (lo, 11, 5)
        lane = 0
        do i = 0, 3
          if (field (lo, 21, 4) == ishft (1, 3 - i)) lane = i
        end do
        if (op == 4) then
          call write_vi (d, mem (maddr (vi (s), sext11 (field (lo, 0, 11))), lane + 1))
        else
          mem (maddr (vi (s), sext11 (field (lo, 0, 11))), lane + 1) = vi (d)
        end if
      case (int (z'08'), int (z'09'))
        t = field (lo, 16, 5); s = field (lo, 11, 5)
        i = ior (ishft (field (lo, 21, 4), 11), field (lo, 0, 11))
        if (op == 8) then
          call write_vi (t, vi (s) + i)
        else
          call write_vi (t, vi (s) - i)
        end if
      case (int (z'20'), int (z'21'), int (z'24'), int (z'25'))
        ! B / BAL / JR / JALR.
        if (op == int (z'24') .or. op == int (z'25')) then
          s = field (lo, 11, 5)
          if (op == int (z'25')) &
            call write_vi (field (lo, 16, 5), mod (pc + 2, ncode))
          call branch_reg (vi_br (s))
        else
          if (op == int (z'21')) &
            call write_vi (field (lo, 16, 5), mod (pc + 2, ncode))
          call branch (sext11 (field (lo, 0, 11)))
        end if
      case (int (z'28'), int (z'29'))
        t = field (lo, 16, 5); s = field (lo, 11, 5)
        if (op == int (z'28')) then
          if (vi_br (s) == vi_br (t)) call branch (sext11 (field (lo, 0, 11)))
        else
          if (vi_br (s) /= vi_br (t)) call branch (sext11 (field (lo, 0, 11)))
        end if
      case (int (z'2C'), int (z'2D'), int (z'2E'), int (z'2F'))
        s = field (lo, 11, 5)
        select case (op)
        case (int (z'2C')); cond = vi_br (s) < 0
        case (int (z'2D')); cond = vi_br (s) >= 0
        case (int (z'2E')); cond = vi_br (s) > 0
        case default;      cond = vi_br (s) <= 0
        end select
        if (cond) call branch (sext11 (field (lo, 0, 11)))
      case default
        print '(A,Z8.8)', "UNKNOWN LOWER: ", lo
        ended = .true.
      end select
    else
      op = field (lo, 0, 6)
      select case (op)
      case (int (z'30'), int (z'31'))
        d = field (lo, 6, 5); s = field (lo, 11, 5); t = field (lo, 16, 5)
        if (op == int (z'30')) then
          call write_vi (d, vi (s) + vi (t))
        else
          call write_vi (d, vi (s) - vi (t))
        end if
      case (int (z'3C'), int (z'3D'))
        ! MTIR (vi <- vf lane) and MFIR (vf mask <- vi).
        d = field (lo, 16, 5); s = field (lo, 11, 5)
        if (op == int (z'3C')) then
          call write_vi (d, vf (s, field (lo, 21, 2) + 1))
        else
          do i = 0, 3
            if (iand (field (lo, 21, 4), ishft (1, 3 - i)) /= 0) &
              call write_vf (d, i + 1, vi (s))
          end do
        end if
      case default
        print '(A,Z8.8)', "UNKNOWN SPECIAL: ", lo
        ended = .true.
      end select
    end if
  end subroutine exec_bundle

  integer(int32) function vi_br (r)
    integer, intent(in) :: r
    vi_br = vi_hist (r, mod (hist_head - LAT_BR + 320, 32))
  end function vi_br

  subroutine write_vi (r, v)
    integer, intent(in) :: r
    integer(int32), intent(in) :: v
    qn = qn + 1
    q_kind(qn) = 1
    q_reg(qn) = r
    q_lane(qn) = 1
    q_val(qn) = v
    q_ready(qn) = cycle + LAT_VI
  end subroutine write_vi

  subroutine write_vf (r, lane, v)
    integer, intent(in) :: r, lane
    integer(int32), intent(in) :: v
    qn = qn + 1
    q_kind(qn) = 2
    q_reg(qn) = r
    q_lane(qn) = lane
    q_val(qn) = v
    q_ready(qn) = cycle + LAT_VF
  end subroutine write_vf

  subroutine commit_writes ()
    integer :: j, kk

    if (qn == 0) return
    kk = 0
    do j = 1, qn
      if (q_ready(j) <= cycle) then
        if (q_kind(j) == 1) then
          vi (q_reg(j)) = q_val(j)
        else
          vf (q_reg(j), q_lane(j)) = q_val(j)
        end if
      else
        kk = kk + 1
        q_kind(kk) = q_kind(j)
        q_reg(kk) = q_reg(j)
        q_lane(kk) = q_lane(j)
        q_val(kk) = q_val(j)
        q_ready(kk) = q_ready(j)
      end if
    end do
    qn = kk
  end subroutine commit_writes

end program vu1emu
