/* R5900 COP2 (VU0 macro mode) 128-bit vector assembly kernels.
 * Assembled with -mfix-r5900; all loops maintain >= 7 instructions or explicit
 * padding so the R5900 short-loop hardware erratum never triggers.
 * Every lqc2/sqc2 pointer MUST be 16-byte aligned (verified by C wrappers).
 */
	.text
	.set noreorder
	.align 4

/* Constants for 4-wide SIMD sin/cos evaluation */
	.section .rodata.ps2_cop2,"a",@progbits
	.align 4
.L_trig_consts:
	/* vf20: [0]=2/pi, [1]=pi/2_hi, [2]=pi/2_mid, [3]=pi/2_lo */
	.float 0.63661977236758134
	.float 1.5703125
	.float 4.83751297e-4
	.float 7.54978995e-8
	/* vf21: sin coeffs: c1=1.0, c3=-1/6, c5=1/120, c7=-1/5040 */
	.float 1.0
	.float -0.16666667
	.float 0.0083333338
	.float -0.0001984127
	/* vf22: cos coeffs: k0=1.0, k2=-0.5, k4=1/24, k6=-1/720 */
	.float 1.0
	.float -0.5
	.float 0.041666668
	.float -0.0013888889

	.text

/* void ps2_cop2_vsqrt4(const float *in4, float *out4)
 * Computes 4 single-precision square roots using VU0 Q-unit + COP2.
 */
	.globl ps2_cop2_vsqrt4
	.ent ps2_cop2_vsqrt4
ps2_cop2_vsqrt4:
	lqc2	$vf1, 0($a0)
	vsub.xyzw $vf2, $vf0, $vf0
	vsqrt	$Q, $vf1x
	vwaitq
	vaddq.x	$vf2, $vf0, $Q
	vsqrt	$Q, $vf1y
	vwaitq
	vaddq.y	$vf2, $vf0, $Q
	vsqrt	$Q, $vf1z
	vwaitq
	vaddq.z	$vf2, $vf0, $Q
	vsqrt	$Q, $vf1w
	vwaitq
	vaddq.w	$vf2, $vf2, $Q
	vsub.w	$vf2, $vf2, $vf0	/* subtract vf0w (= 1.0) so w holds sqrt(in4[3]) */
	sqc2	$vf2, 0($a1)
	jr	$ra
	nop
	.end ps2_cop2_vsqrt4

/* float ps2_cop2_sum_n4(const float *a, size_t n_quads)
 * Sums n_quads * 4 aligned floats using two 128-bit COP2 accumulators.
 */
	.globl ps2_cop2_sum_n4
	.ent ps2_cop2_sum_n4
ps2_cop2_sum_n4:
	vsub.xyzw $vf1, $vf0, $vf0
	vsub.xyzw $vf2, $vf0, $vf0
	beqz	$a1, .Lsum_done
	nop
	srl	$t0, $a1, 1		/* pairs of quads */
	beqz	$t0, .Lsum_tail
	nop
.Lsum_loop2:
	lqc2	$vf3, 0($a0)
	lqc2	$vf4, 16($a0)
	vadd.xyzw $vf1, $vf1, $vf3
	vadd.xyzw $vf2, $vf2, $vf4
	addiu	$a0, $a0, 32
	addiu	$t0, $t0, -1
	nop				/* >= 7 insns in loop for R5900 erratum */
	bnez	$t0, .Lsum_loop2
	nop
.Lsum_tail:
	andi	$t1, $a1, 1
	beqz	$t1, .Lsum_done
	nop
	lqc2	$vf3, 0($a0)
	vadd.xyzw $vf1, $vf1, $vf3
.Lsum_done:
	vadd.xyzw $vf1, $vf1, $vf2
	addiu	$sp, $sp, -16
	sqc2	$vf1, 0($sp)
	lwc1	$f0, 0($sp)
	lwc1	$f1, 4($sp)
	lwc1	$f2, 8($sp)
	lwc1	$f3, 12($sp)
	add.s	$f0, $f0, $f1
	add.s	$f2, $f2, $f3
	add.s	$f0, $f0, $f2
	jr	$ra
	addiu	$sp, $sp, 16
	.end ps2_cop2_sum_n4

/* float ps2_cop2_dot_n4(const float *a, const float *b, size_t n_quads)
 * Dot product over n_quads * 4 aligned floats using dual COP2 128-bit lanes.
 */
	.globl ps2_cop2_dot_n4
	.ent ps2_cop2_dot_n4
ps2_cop2_dot_n4:
	vsub.xyzw $vf1, $vf0, $vf0
	vsub.xyzw $vf2, $vf0, $vf0
	beqz	$a2, .Ldot_done
	nop
	srl	$t0, $a2, 1
	beqz	$t0, .Ldot_tail
	nop
.Ldot_loop2:
	lqc2	$vf3, 0($a0)
	lqc2	$vf4, 0($a1)
	lqc2	$vf5, 16($a0)
	lqc2	$vf6, 16($a1)
	vmul.xyzw $vf7, $vf3, $vf4
	vmul.xyzw $vf8, $vf5, $vf6
	vadd.xyzw $vf1, $vf1, $vf7
	vadd.xyzw $vf2, $vf2, $vf8
	addiu	$a0, $a0, 32
	addiu	$a1, $a1, 32
	addiu	$t0, $t0, -1
	bnez	$t0, .Ldot_loop2
	nop
.Ldot_tail:
	andi	$t1, $a2, 1
	beqz	$t1, .Ldot_done
	nop
	lqc2	$vf3, 0($a0)
	lqc2	$vf4, 0($a1)
	vmul.xyzw $vf7, $vf3, $vf4
	vadd.xyzw $vf1, $vf1, $vf7
.Ldot_done:
	vadd.xyzw $vf1, $vf1, $vf2
	addiu	$sp, $sp, -16
	sqc2	$vf1, 0($sp)
	lwc1	$f0, 0($sp)
	lwc1	$f1, 4($sp)
	lwc1	$f2, 8($sp)
	lwc1	$f3, 12($sp)
	add.s	$f0, $f0, $f1
	add.s	$f2, $f2, $f3
	add.s	$f0, $f0, $f2
	jr	$ra
	addiu	$sp, $sp, 16
	.end ps2_cop2_dot_n4

/* void ps2_cop2_vsin4(const float *in4, float *out4)
 * 4-lane SIMD range-reduced sinf on COP2 for |x| < ~2^20.
 * Evaluates sin(r) on all 4 lanes and cos(r) on all 4 lanes in parallel,
 * then blends quadrant sign/parity in scalar GPRs or branchless select.
 */
	.globl ps2_cop2_vsin4
	.ent ps2_cop2_vsin4
ps2_cop2_vsin4:
	la	$t0, .L_trig_consts
	lqc2	$vf20, 0($t0)		/* 2/pi, pi2_hi, pi2_mid, pi2_lo */
	lqc2	$vf21, 16($t0)		/* sin coeffs */
	lqc2	$vf22, 32($t0)		/* cos coeffs */
	lqc2	$vf1, 0($a0)		/* x[0..3] */

	/* k = round_nearest_trunc(x * (2/pi)) via vftoi0/vitof0 (exact round toward 0 on +/-0.5 bias) */
	vmulx.xyzw $vf2, $vf1, $vf20x	/* fn = x * (2/pi) */
	/* Add copysign(0.5, fn): use scalar-like bias or simple half step via vftoi0 after +/-0.5 */
	li	$t1, 0x3f000000		/* +0.5f */
	li	$t2, 0x80000000
	/* For clean nearest rounding across signs, compute k in COP2 using vftoi0(fn +/- 0.5) */
	addiu	$sp, $sp, -48
	sqc2	$vf2, 0($sp)
	lw	$t3, 0($sp)
	lw	$a4, 4($sp)
	lw	$a5, 8($sp)
	lw	$a6, 12($sp)
	and	$a7, $t3, $t2
	or	$a7, $a7, $t1
	sw	$a7, 16($sp)
	and	$a7, $a4, $t2
	or	$a7, $a7, $t1
	sw	$a7, 20($sp)
	and	$a7, $a5, $t2
	or	$a7, $a7, $t1
	sw	$a7, 24($sp)
	and	$a7, $a6, $t2
	or	$a7, $a7, $t1
	sw	$a7, 28($sp)
	lqc2	$vf3, 16($sp)		/* +/- 0.5 bias */
	vadd.xyzw $vf2, $vf2, $vf3
	vftoi0.xyzw $vf4, $vf2		/* integer k[0..3] */
	sqc2	$vf4, 16($sp)		/* save int32 quadrants k[0..3] */
	vitof0.xyzw $vf5, $vf4		/* float fk[0..3] */

	/* Cody-Waite reduction: r = ((x - fk*pi2_hi) - fk*pi2_mid) - fk*pi2_lo */
	vmuly.xyzw $vf6, $vf5, $vf20y
	vsub.xyzw  $vf1, $vf1, $vf6
	vmulz.xyzw $vf6, $vf5, $vf20z
	vsub.xyzw  $vf1, $vf1, $vf6
	vmulw.xyzw $vf6, $vf5, $vf20w
	vsub.xyzw  $vf1, $vf1, $vf6	/* r[0..3] */

	vmul.xyzw  $vf7, $vf1, $vf1	/* r2 = r * r */

	/* poly_sin: r * (1 + r2 * (-1/6 + r2 * (1/120 + r2 * (-1/5040)))) */
	vmulw.xyzw $vf8, $vf7, $vf21w
	vaddz.xyzw $vf8, $vf8, $vf21z
	vmul.xyzw  $vf8, $vf8, $vf7
	vaddy.xyzw $vf8, $vf8, $vf21y
	vmul.xyzw  $vf8, $vf8, $vf7
	vaddx.xyzw $vf8, $vf8, $vf21x
	vmul.xyzw  $vf8, $vf8, $vf1	/* sin_poly[0..3] */

	/* poly_cos: 1 + r2 * (-0.5 + r2 * (1/24 + r2 * (-1/720))) */
	vmulw.xyzw $vf9, $vf7, $vf22w
	vaddz.xyzw $vf9, $vf9, $vf22z
	vmul.xyzw  $vf9, $vf9, $vf7
	vaddy.xyzw $vf9, $vf9, $vf22y
	vmul.xyzw  $vf9, $vf9, $vf7
	vaddx.xyzw $vf9, $vf9, $vf22x	/* cos_poly[0..3] */

	sqc2	$vf8, 0($sp)		/* sin_poly */
	sqc2	$vf9, 32($sp)		/* cos_poly */

	/* Select sin/cos and flip sign per quadrant (k & 3) */
	li	$t8, 0
.Lsin4_sel:
	sll	$t9, $t8, 2
	addu	$t3, $sp, $t9
	lw	$a4, 16($t3)		/* k[i] */
	andi	$a5, $a4, 1
	bnez	$a5, 1f
	nop
	lw	$a6, 0($t3)		/* sin */
	b	2f
	nop
1:
	lw	$a6, 32($t3)		/* cos */
2:
	andi	$a5, $a4, 2
	beqz	$a5, 3f
	nop
	xor	$a6, $a6, $t2
3:
	addu	$a7, $a1, $t9
	sw	$a6, 0($a7)
	addiu	$t8, $t8, 1
	sltiu	$a5, $t8, 4
	bnez	$a5, .Lsin4_sel
	nop

	jr	$ra
	addiu	$sp, $sp, 48
	.end ps2_cop2_vsin4

/* void ps2_cop2_vcos4(const float *in4, float *out4) */
	.globl ps2_cop2_vcos4
	.ent ps2_cop2_vcos4
ps2_cop2_vcos4:
	la	$t0, .L_trig_consts
	lqc2	$vf20, 0($t0)
	lqc2	$vf21, 16($t0)
	lqc2	$vf22, 32($t0)
	lqc2	$vf1, 0($a0)

	vmulx.xyzw $vf2, $vf1, $vf20x
	li	$t1, 0x3f000000
	li	$t2, 0x80000000
	addiu	$sp, $sp, -48
	sqc2	$vf2, 0($sp)
	lw	$t3, 0($sp)
	lw	$a4, 4($sp)
	lw	$a5, 8($sp)
	lw	$a6, 12($sp)
	and	$a7, $t3, $t2
	or	$a7, $a7, $t1
	sw	$a7, 16($sp)
	and	$a7, $a4, $t2
	or	$a7, $a7, $t1
	sw	$a7, 20($sp)
	and	$a7, $a5, $t2
	or	$a7, $a7, $t1
	sw	$a7, 24($sp)
	and	$a7, $a6, $t2
	or	$a7, $a7, $t1
	sw	$a7, 28($sp)
	lqc2	$vf3, 16($sp)
	vadd.xyzw $vf2, $vf2, $vf3
	vftoi0.xyzw $vf4, $vf2
	sqc2	$vf4, 16($sp)
	vitof0.xyzw $vf5, $vf4

	vmuly.xyzw $vf6, $vf5, $vf20y
	vsub.xyzw  $vf1, $vf1, $vf6
	vmulz.xyzw $vf6, $vf5, $vf20z
	vsub.xyzw  $vf1, $vf1, $vf6
	vmulw.xyzw $vf6, $vf5, $vf20w
	vsub.xyzw  $vf1, $vf1, $vf6

	vmul.xyzw  $vf7, $vf1, $vf1

	vmulw.xyzw $vf8, $vf7, $vf21w
	vaddz.xyzw $vf8, $vf8, $vf21z
	vmul.xyzw  $vf8, $vf8, $vf7
	vaddy.xyzw $vf8, $vf8, $vf21y
	vmul.xyzw  $vf8, $vf8, $vf7
	vaddx.xyzw $vf8, $vf8, $vf21x
	vmul.xyzw  $vf8, $vf8, $vf1

	vmulw.xyzw $vf9, $vf7, $vf22w
	vaddz.xyzw $vf9, $vf9, $vf22z
	vmul.xyzw  $vf9, $vf9, $vf7
	vaddy.xyzw $vf9, $vf9, $vf22y
	vmul.xyzw  $vf9, $vf9, $vf7
	vaddx.xyzw $vf9, $vf9, $vf22x

	sqc2	$vf8, 0($sp)
	sqc2	$vf9, 32($sp)

	/* cos(x) = sin(x + pi/2): add 1 to k */
	li	$t8, 0
.Lcos4_sel:
	sll	$t9, $t8, 2
	addu	$t3, $sp, $t9
	lw	$a4, 16($t3)
	addiu	$a4, $a4, 1
	andi	$a5, $a4, 1
	bnez	$a5, 1f
	nop
	lw	$a6, 0($t3)
	b	2f
	nop
1:
	lw	$a6, 32($t3)
2:
	andi	$a5, $a4, 2
	beqz	$a5, 3f
	nop
	xor	$a6, $a6, $t2
3:
	addu	$a7, $a1, $t9
	sw	$a6, 0($a7)
	addiu	$t8, $t8, 1
	sltiu	$a5, $t8, 4
	bnez	$a5, .Lcos4_sel
	nop

	jr	$ra
	addiu	$sp, $sp, 48
	.end ps2_cop2_vcos4

/* void ps2_cop2_sgemm4x_col(int m, int n, int k,
 *                           const float *a, int lda,
 *                           const float *b, int ldb,
 *                           float *c, int ldc)
 * Column-major C(m, n) = A(m, k) * B(k, n) where m is multiple of 4,
 * a, c, lda*4, ldc*4 are 16-byte aligned, and k >= 1.
 * Processes 4 rows x 4 columns in COP2 vector registers per k-step!
 */
	.globl ps2_cop2_sgemm4x_col
	.ent ps2_cop2_sgemm4x_col
ps2_cop2_sgemm4x_col:
	/* Stack args in MIPS N32: first 8 args in $a0..$a7 ($4..$11), 9th arg (ldc) at 0($sp) */
	lw	$t0, 0($sp)		/* ldc (elements) */
	sll	$t1, $a4, 2		/* lda_bytes = lda * 4 */
	sll	$t2, $a6, 2		/* ldb_bytes = ldb * 4 */
	sll	$t3, $t0, 2		/* ldc_bytes = ldc * 4 */

	/* Save callee-saved regs $s0..$s7 */
	addiu	$sp, $sp, -32
	sw	$s0, 0($sp)
	sw	$s1, 4($sp)
	sw	$s2, 8($sp)
	sw	$s3, 12($sp)
	sw	$s4, 16($sp)
	sw	$s5, 20($sp)
	sw	$s6, 24($sp)
	sw	$s7, 28($sp)

	/* Loop over column blocks j += 4 (while j + 4 <= n) */
	move	$s0, $zero		/* j = 0 */
.Lsg_j4:
	addiu	$v0, $s0, 4
	slt	$v1, $a1, $v0		/* n < j + 4 */
	bnez	$v1, .Lsg_j1_check
	nop

	/* Loop over row blocks i += 4 */
	move	$s1, $zero		/* i = 0 */
	/* b_col0 = b + j * ldb */
	mult	$s0, $t2
	mflo	$v0
	addu	$s2, $a5, $v0		/* b_col0 */
	addu	$s3, $s2, $t2		/* b_col1 */
	addu	$s4, $s3, $t2		/* b_col2 */
	addu	$s5, $s4, $t2		/* b_col3 */
	mult	$s0, $t3
	mflo	$v0
	addu	$s6, $a7, $v0		/* c_col0 */

.Lsg_i4:
	sll	$v0, $s1, 2		/* i_bytes */
	addu	$t8, $a3, $v0		/* a_ptr = a + i*4 */
	move	$t9, $zero		/* p = 0 */
	/* Zero 4 vector accumulators */
	vsub.xyzw $vf1, $vf0, $vf0
	vsub.xyzw $vf2, $vf0, $vf0
	vsub.xyzw $vf3, $vf0, $vf0
	vsub.xyzw $vf4, $vf0, $vf0

	move	$a4, $s2		/* bp0 */
	move	$a6, $s3		/* bp1 */
	move	$t0, $s4		/* bp2 */
	move	$s7, $s5		/* bp3 */

.Lsg_k4:
	lqc2	$vf5, 0($t8)		/* A[i..i+3, p] */
	lw	$v0, 0($a4)		/* B[p, j] */
	lw	$v1, 0($a6)		/* B[p, j+1] */
	qmtc2	$v0, $vf6
	lw	$v0, 0($t0)		/* B[p, j+2] */
	qmtc2	$v1, $vf7
	lw	$v1, 0($s7)		/* B[p, j+3] */
	qmtc2	$v0, $vf8
	qmtc2	$v1, $vf9
	vmulx.xyzw $vf10, $vf5, $vf6x
	vmulx.xyzw $vf11, $vf5, $vf7x
	vmulx.xyzw $vf12, $vf5, $vf8x
	vmulx.xyzw $vf13, $vf5, $vf9x
	vadd.xyzw  $vf1, $vf1, $vf10
	vadd.xyzw  $vf2, $vf2, $vf11
	vadd.xyzw  $vf3, $vf3, $vf12
	vadd.xyzw  $vf4, $vf4, $vf13
	addu	$t8, $t8, $t1		/* a_ptr += lda_bytes */
	addiu	$a4, $a4, 4
	addiu	$a6, $a6, 4
	addiu	$t0, $t0, 4
	addiu	$s7, $s7, 4
	addiu	$t9, $t9, 1
	bne	$t9, $a2, .Lsg_k4
	nop

	/* Store C[i..i+3, j..j+3] */
	sll	$v1, $s1, 2
	addu	$v0, $s6, $v1		/* c_ptr0 */
	sqc2	$vf1, 0($v0)
	addu	$v0, $v0, $t3
	sqc2	$vf2, 0($v0)
	addu	$v0, $v0, $t3
	sqc2	$vf3, 0($v0)
	addu	$v0, $v0, $t3
	sqc2	$vf4, 0($v0)

	addiu	$s1, $s1, 4
	bne	$s1, $a0, .Lsg_i4
	nop

	addiu	$s0, $s0, 4
	b	.Lsg_j4
	nop

.Lsg_j1_check:
	slt	$v0, $s0, $a1
	beqz	$v0, .Lsg_done
	nop
.Lsg_j1:
	move	$s1, $zero
	mult	$s0, $t2
	mflo	$v0
	addu	$s2, $a5, $v0		/* b_col */
	mult	$s0, $t3
	mflo	$v0
	addu	$s6, $a7, $v0		/* c_col */
.Lsg_j1_i4:
	sll	$v0, $s1, 2
	addu	$t8, $a3, $v0
	move	$a4, $s2
	move	$t9, $zero
	vsub.xyzw $vf1, $vf0, $vf0
.Lsg_j1_k:
	lqc2	$vf5, 0($t8)
	lw	$v0, 0($a4)
	qmtc2	$v0, $vf6
	vmulx.xyzw $vf10, $vf5, $vf6x
	vadd.xyzw  $vf1, $vf1, $vf10
	addu	$t8, $t8, $t1
	addiu	$a4, $a4, 4
	addiu	$t9, $t9, 1
	bne	$t9, $a2, .Lsg_j1_k
	nop

	sll	$v1, $s1, 2
	addu	$v0, $s6, $v1
	sqc2	$vf1, 0($v0)
	addiu	$s1, $s1, 4
	bne	$s1, $a0, .Lsg_j1_i4
	nop

	addiu	$s0, $s0, 1
	bne	$s0, $a1, .Lsg_j1
	nop

.Lsg_done:
	lw	$s0, 0($sp)
	lw	$s1, 4($sp)
	lw	$s2, 8($sp)
	lw	$s3, 12($sp)
	lw	$s4, 16($sp)
	lw	$s5, 20($sp)
	lw	$s6, 24($sp)
	lw	$s7, 28($sp)
	jr	$ra
	addiu	$sp, $sp, 32
	.end ps2_cop2_sgemm4x_col
