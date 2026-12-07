! vu1pp - VU1 annotation preprocessor (pure Fortran, no Python).
!
! Expands directives of the form
!
!   !$vu1 kernel(copy) dst(y) src(x) n(n)
!   do i = 1, n
!     y(i) = x(i)
!   end do
!
! into
!
!   call vu1_copy_qwords(y, x, n)
!
! The loop is optional.  When present, the header and body are checked
! against the kernel template, so the annotation cannot silently disagree
! with the code it replaces.  Unknown kernels, missing clauses and
! mismatched loops are fatal errors (reported with the line number).
!
! Usage: vu1pp < input.f90 > output.f90
program vu1pp
  implicit none

  integer, parameter :: MAX_LINES = 100000, MAX_LEN = 1024
  character(len=MAX_LEN), allocatable :: lines(:)
  character(len=MAX_LEN) :: line, body
  integer :: n_lines, i, pos, ios, lineno
  character(len=64) :: kernel, dst, src, src2, nval, iv, want

  allocate (lines(MAX_LINES))
  n_lines = 0
  do
    read (*, '(A)', iostat=ios) line
    if (ios /= 0) exit
    n_lines = n_lines + 1
    lines(n_lines) = line
  end do

  i = 1
  do while (i <= n_lines)
    line = lines(i)
    if (index(adjustl(line), '!$vu1') == 1) then
      lineno = i
      call parse_directive (line, kernel, dst, src, src2, nval, lineno)
      i = i + 1
      ! Optional loop right after the directive.
      do while (i <= n_lines .and. len_trim(lines(i)) == 0)
        i = i + 1
      end do
      if (i <= n_lines .and. starts_do(strip(lines(i))) .and. trim(kernel) == 'dot') &
        call fatal(lineno, "kernel dot does not support the loop form")
      if (i <= n_lines .and. starts_do(strip(lines(i)))) then
        iv = do_index(strip(lines(i)))
        if (do_last(strip(lines(i))) /= trim(nval)) &
          call fatal(lineno, "loop bound does not match n(" // trim(nval) // ")")
        i = i + 1
        do while (i <= n_lines .and. .not. starts_enddo(strip(lines(i))))
          body = strip(lines(i))
          if (len_trim(body) > 0) then
            select case (trim(kernel))
            case ('add')
              want = trim(dst) // "(" // trim(iv) // ")=" // trim(src) // &
                     "(" // trim(iv) // ")+" // trim(src2) // "(" // trim(iv) // ")"
            case default
              want = trim(dst) // "(" // trim(iv) // ")=" // trim(src) // "(" // trim(iv) // ")"
            end select
            if (body /= want) &
              call fatal(lineno, "loop body does not match kernel " // trim(kernel))
          end if
          i = i + 1
        end do
        if (i > n_lines) call fatal(lineno, "unterminated loop")
        i = i + 1
      end if
      select case (trim(kernel))
      case ('copy')
        write (*, '(A)') 'call vu1_copy_qwords(' // trim(dst) // ', ' // &
                        trim(src) // ', ' // trim(nval) // ')'
      case ('add')
        write (*, '(A)') 'call vu1_add_qwords(' // trim(dst) // ', ' // &
                        trim(src) // ', ' // trim(src2) // ', ' // &
                        trim(nval) // ')'
      case ('dot')
        write (*, '(A)') trim(dst) // ' = vu1_dot(' // trim(src) // ', ' // &
                        trim(src2) // ', ' // trim(nval) // ')'
      case default
        call fatal(lineno, "unknown kernel '" // trim(kernel) // "'")
      end select
    else
      write (*, '(A)') trim(line)
      i = i + 1
    end if
  end do

contains

  subroutine fatal (lineno, msg)
    integer, intent(in) :: lineno
    character(len=*), intent(in) :: msg
    write (0, '(A,I0,A)') 'vu1pp: line ', lineno, ': ' // msg
    stop 1
  end subroutine fatal

  subroutine parse_directive (line, kernel, dst, src, src2, nval, lineno)
    character(len=*), intent(in) :: line
    character(len=*), intent(out) :: kernel, dst, src, src2, nval
    integer, intent(in) :: lineno
    character(len=MAX_LEN) :: rest, tok
    integer :: p

    kernel = ''; dst = ''; src = ''; src2 = ''; nval = ''
    rest = adjustl(line)
    do
      rest = adjustl(rest)
      if (len_trim(rest) == 0) exit
      p = index(rest, ' ')
      if (p == 0) then
        tok = rest; rest = ''
      else
        tok = rest(1:p - 1); rest = rest(p + 1:)
      end if
      if (index(tok, 'kernel(') == 1) then
        kernel = value_of(tok)
      else if (index(tok, 'dst(') == 1) then
        dst = value_of(tok)
      else if (index(tok, 'src2(') == 1) then
        src2 = value_of(tok)
      else if (index(tok, 'src(') == 1) then
        src = value_of(tok)
      else if (index(tok, 'n(') == 1) then
        nval = value_of(tok)
      else if (tok /= '!$vu1') then
        call fatal(lineno, "bad clause '" // trim(tok) // "'")
      end if
    end do
    if (kernel == '' .or. dst == '' .or. src == '' .or. nval == '') &
      call fatal(lineno, "directive needs kernel(), dst(), src() and n()")
    if ((trim(kernel) == 'add' .or. trim(kernel) == 'dot') .and. src2 == '') &
      call fatal(lineno, "kernel " // trim(kernel) // " needs src2()")
  end subroutine parse_directive

  function value_of (tok) result (val)
    character(len=*), intent(in) :: tok
    character(len=64) :: val
    integer :: p, q
    p = index(tok, '(')
    q = index(tok, ')')
    if (p == 0 .or. q <= p) then
      val = ''
    else
      val = tok(p + 1:q - 1)
    end if
  end function value_of

  ! Remove all blanks so statements can be compared token by token.
  function strip (s) result (r)
    character(len=*), intent(in) :: s
    character(len=len(s)) :: r
    integer :: k, j
    j = 1
    do k = 1, len(s)
      if (s(k:k) /= ' ' .and. s(k:k) /= char(9)) then
        r(j:j) = s(k:k)
        j = j + 1
      end if
    end do
    r(j:) = ''
  end function strip

  logical function starts_do (s)
    character(len=*), intent(in) :: s
    starts_do = index(s, 'do') == 1 .and. index(s, '=') > 2
  end function starts_do

  logical function starts_enddo (s)
    character(len=*), intent(in) :: s
    starts_enddo = (s == 'enddo' .or. s == 'end')
  end function starts_enddo

  ! do i = 1, n  ->  i
  function do_index (s) result (iv)
    character(len=*), intent(in) :: s
    character(len=64) :: iv
    integer :: p
    p = index(s, '=')
    iv = s(3:p - 1)
  end function do_index

  ! do i = 1, n  ->  n
  function do_last (s) result (last)
    character(len=*), intent(in) :: s
    character(len=64) :: last
    integer :: p
    p = index(s, '=', back=.true.)
    last = s(p + 1:)
    p = index(last, ',')
    if (p > 0) last = last(p + 1:)
  end function do_last

end program vu1pp
