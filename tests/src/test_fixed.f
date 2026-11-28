      PROGRAM TEST_FIXED
      USE PS2_TEST_IO
      IMPLICIT NONE
      INTEGER I, ACC, FAILURES
      CHARACTER*64 LINE
      FAILURES = 0
      ACC = 0
      DO 10 I = 1, 10
        ACC = ACC + I
   10 CONTINUE
      CALL CHECK_BOOL("fixed_form_loop", ACC .EQ. 55, FAILURES)
      WRITE(LINE, '(A,I0)') "SUMMARY failures=", FAILURES
      CALL OUT_LINE(TRIM(LINE))
      CALL OUT_LINE("__PS2_DONE__ 0")
      IF (FAILURES .NE. 0) STOP 1
      STOP 0
      END
