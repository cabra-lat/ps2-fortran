/* libvuomp - R5900 COP2 (VU0 macro mode) 128-bit kernels.
 *
 * Batched form: each entry point processes N quads (n4 = number of 4-float
 * groups) in one call, so the per-quad call overhead disappears.  Loops are
 * >= 7 instructions to stay clear of the R5900 short-loop erratum.  Pointers
 * must be 16-byte aligned; the C wrappers in vuomp.c guarantee that.
 */
	.text
	.set noreorder
	.align 4

/* void vuomp_cop2_copy_n4(float *dst, const float *src, size_t n4) */
	.globl vuomp_cop2_copy_n4
	.ent vuomp_cop2_copy_n4
vuomp_cop2_copy_n4:
	beqz	$a2, 2f
	nop
1:
	sltiu	$t0, $a2, 2
	bnez	$t0, 3f
	nop
	lqc2	$vf1, 0($a1)
	lqc2	$vf2, 16($a1)
	vnop
	sqc2	$vf1, 0($a0)
	sqc2	$vf2, 16($a0)
	addiu	$a0, $a0, 32
	addiu	$a1, $a1, 32
	addiu	$a2, $a2, -2
	b	1b
	nop
3:
	beqz	$a2, 2f
	nop
	lqc2	$vf1, 0($a1)
	vnop
	sqc2	$vf1, 0($a0)
2:
	jr	$ra
	nop
	.end vuomp_cop2_copy_n4

/* void vuomp_cop2_scale_n4(float *dst, const float *src, const float *splat, size_t n4) */
	.globl vuomp_cop2_scale_n4
	.ent vuomp_cop2_scale_n4
vuomp_cop2_scale_n4:
	beqz	$a3, 2f
	nop
	lqc2	$vf4, 0($a2)
1:
	sltiu	$t0, $a3, 2
	bnez	$t0, 3f
	nop
	lqc2	$vf1, 0($a1)
	lqc2	$vf5, 16($a1)
	vmul.xyzw $vf3, $vf1, $vf4
	vmul.xyzw $vf6, $vf5, $vf4
	sqc2	$vf3, 0($a0)
	sqc2	$vf6, 16($a0)
	addiu	$a0, $a0, 32
	addiu	$a1, $a1, 32
	addiu	$a3, $a3, -2
	b	1b
	nop
3:
	beqz	$a3, 2f
	nop
	lqc2	$vf1, 0($a1)
	vmul.xyzw $vf3, $vf1, $vf4
	sqc2	$vf3, 0($a0)
2:
	jr	$ra
	nop
	.end vuomp_cop2_scale_n4

/* void vuomp_cop2_add_n4(float *dst, const float *a, const float *b, size_t n4) */
	.globl vuomp_cop2_add_n4
	.ent vuomp_cop2_add_n4
vuomp_cop2_add_n4:
	beqz	$a3, 2f
	nop
1:
	sltiu	$t0, $a3, 2
	bnez	$t0, 3f
	nop
	lqc2	$vf1, 0($a1)
	lqc2	$vf2, 0($a2)
	lqc2	$vf5, 16($a1)
	lqc2	$vf6, 16($a2)
	vadd.xyzw $vf3, $vf1, $vf2
	vadd.xyzw $vf7, $vf5, $vf6
	sqc2	$vf3, 0($a0)
	sqc2	$vf7, 16($a0)
	addiu	$a0, $a0, 32
	addiu	$a1, $a1, 32
	addiu	$a2, $a2, 32
	addiu	$a3, $a3, -2
	b	1b
	nop
3:
	beqz	$a3, 2f
	nop
	lqc2	$vf1, 0($a1)
	lqc2	$vf2, 0($a2)
	vadd.xyzw $vf3, $vf1, $vf2
	sqc2	$vf3, 0($a0)
2:
	jr	$ra
	nop
	.end vuomp_cop2_add_n4

/* void vuomp_cop2_mul_n4(float *dst, const float *a, const float *b, size_t n4) */
	.globl vuomp_cop2_mul_n4
	.ent vuomp_cop2_mul_n4
vuomp_cop2_mul_n4:
	beqz	$a3, 2f
	nop
1:
	sltiu	$t0, $a3, 2
	bnez	$t0, 3f
	nop
	lqc2	$vf1, 0($a1)
	lqc2	$vf2, 0($a2)
	lqc2	$vf5, 16($a1)
	lqc2	$vf6, 16($a2)
	vmul.xyzw $vf3, $vf1, $vf2
	vmul.xyzw $vf7, $vf5, $vf6
	sqc2	$vf3, 0($a0)
	sqc2	$vf7, 16($a0)
	addiu	$a0, $a0, 32
	addiu	$a1, $a1, 32
	addiu	$a2, $a2, 32
	addiu	$a3, $a3, -2
	b	1b
	nop
3:
	beqz	$a3, 2f
	nop
	lqc2	$vf1, 0($a1)
	lqc2	$vf2, 0($a2)
	vmul.xyzw $vf3, $vf1, $vf2
	sqc2	$vf3, 0($a0)
2:
	jr	$ra
	nop
	.end vuomp_cop2_mul_n4

/* void vuomp_cop2_axpy_n4(float *y, const float *x, const float *splat, size_t n4)
 *   y = splat * x + y   (in place)
 * Two quads per iteration with independent VF registers to hide COP2 latency. */
	.globl vuomp_cop2_axpy_n4
	.ent vuomp_cop2_axpy_n4
vuomp_cop2_axpy_n4:
	beqz	$a3, 2f
	nop
	lqc2	$vf4, 0($a2)
1:
	sltiu	$t0, $a3, 2
	bnez	$t0, 3f
	nop
	lqc2	$vf1, 0($a1)
	lqc2	$vf2, 0($a0)
	lqc2	$vf5, 16($a1)
	lqc2	$vf6, 16($a0)
	vmul.xyzw $vf3, $vf1, $vf4
	vmul.xyzw $vf7, $vf5, $vf4
	vadd.xyzw $vf3, $vf3, $vf2
	vadd.xyzw $vf7, $vf7, $vf6
	sqc2	$vf3, 0($a0)
	sqc2	$vf7, 16($a0)
	addiu	$a0, $a0, 32
	addiu	$a1, $a1, 32
	addiu	$a3, $a3, -2
	b	1b
	nop
3:
	beqz	$a3, 2f
	nop
	lqc2	$vf1, 0($a1)
	lqc2	$vf2, 0($a0)
	vmul.xyzw $vf3, $vf1, $vf4
	vadd.xyzw $vf3, $vf3, $vf2
	sqc2	$vf3, 0($a0)
2:
	jr	$ra
	nop
	.end vuomp_cop2_axpy_n4
