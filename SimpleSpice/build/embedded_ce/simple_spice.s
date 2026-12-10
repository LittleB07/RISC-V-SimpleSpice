	.file	"simple_spice.c"
	.option nopic
	.attribute arch, "rv32i2p1_m2p0_zmmul1p0"
	.attribute unaligned_access, 0
	.attribute stack_align, 16
	.text
	.align	2
	.type	ordered, @function
ordered:
	slli	a5,a0,1
	beq	a5,zero,.L4
	bge	a0,zero,.L2
	not	a0,a0
	ret
.L4:
	li	a0,0
.L2:
	li	a5,-2147483648
	xor	a0,a0,a5
	ret
	.size	ordered, .-ordered
	.section	.text.startup,"ax",@progbits
	.align	2
	.globl	main
	.type	main, @function
main:
	addi	sp,sp,-80
	li	a5,1197129728
	sw	ra,76(sp)
	sw	s0,72(sp)
	sw	s1,68(sp)
	sw	s2,64(sp)
	sw	s3,60(sp)
	sw	s4,56(sp)
	sw	s5,52(sp)
	sw	s6,48(sp)
	sw	s7,44(sp)
	sw	s8,40(sp)
	sw	s9,36(sp)
	sw	s10,32(sp)
	sw	s11,28(sp)
	mv	a3,a5
	li	a4,1178304512
	mv	a2,a4
 #APP
# 12 "fp_zfinx.h" 1
	.insn r 0x53, 0, 8, s2, a3, a2
# 0 "" 2
# 10 "fp_zfinx.h" 1
	.insn r 0x53, 0, 0, a3, a3, a2
# 0 "" 2
# 13 "fp_zfinx.h" 1
	.insn r 0x53, 0, 12, s2, s2, a3
# 0 "" 2
 #NO_APP
	li	s1,1091567616
	mv	s10,s1
	mv	a3,a4
 #APP
# 10 "fp_zfinx.h" 1
	.insn r 0x53, 0, 0, a5, a5, a4
# 0 "" 2
# 13 "fp_zfinx.h" 1
	.insn r 0x53, 0, 12, a3, a3, a5
# 0 "" 2
# 12 "fp_zfinx.h" 1
	.insn r 0x53, 0, 8, s10, s10, a3
# 0 "" 2
 #NO_APP
	mv	s6,s1
	mv	s5,s1
	mv	a0,s10
	call	ordered
	mv	s0,a0
	li	a0,1060319232
	addi	a0,a0,819
	call	ordered
	bleu	s0,a0,.L11
	li	s3,1123024896
	mv	s4,s3
	li	a5,1065353216
 #APP
# 10 "fp_zfinx.h" 1
	.insn r 0x53, 0, 0, s4, s4, a5
# 0 "" 2
 #NO_APP
	li	s11,1060319232
	addi	s11,s11,819
 #APP
# 11 "fp_zfinx.h" 1
	.insn r 0x53, 0, 4, s11, s10, s11
# 0 "" 2
 #NO_APP
	li	a3,1148846080
 #APP
# 12 "fp_zfinx.h" 1
	.insn r 0x53, 0, 8, a3, s4, a3
# 0 "" 2
# 10 "fp_zfinx.h" 1
	.insn r 0x53, 0, 0, a3, s2, a3
# 0 "" 2
# 13 "fp_zfinx.h" 1
	.insn r 0x53, 0, 12, a3, s11, a3
# 0 "" 2
# 12 "fp_zfinx.h" 1
	.insn r 0x53, 0, 8, s3, s3, a3
# 0 "" 2
# 12 "fp_zfinx.h" 1
	.insn r 0x53, 0, 8, s4, s4, a3
# 0 "" 2
 #NO_APP
	li	s0,1148846080
	sw	a3,12(sp)
 #APP
# 12 "fp_zfinx.h" 1
	.insn r 0x53, 0, 8, s0, s4, s0
# 0 "" 2
 #NO_APP
	li	s8,1060319232
	addi	s8,s8,819
 #APP
# 10 "fp_zfinx.h" 1
	.insn r 0x53, 0, 0, s8, s0, s8
# 0 "" 2
 #NO_APP
	mv	s6,s1
	li	s7,1162756096
	mv	a2,s7
 #APP
# 12 "fp_zfinx.h" 1
	.insn r 0x53, 0, 8, a2, s3, a2
# 0 "" 2
# 11 "fp_zfinx.h" 1
	.insn r 0x53, 0, 4, s6, s6, a2
# 0 "" 2
# 11 "fp_zfinx.h" 1
	.insn r 0x53, 0, 4, s5, s6, s0
# 0 "" 2
 #NO_APP
	mv	a0,s5
	call	ordered
	li	a1,-1102262272
	addi	a1,a1,-819
	lw	a3,12(sp)
	li	a2,0
	bgtu	a0,a1,.L6
	li	s5,1045221376
	addi	s5,s5,-819
 #APP
# 11 "fp_zfinx.h" 1
	.insn r 0x53, 0, 4, s1, s1, s5
# 0 "" 2
# 13 "fp_zfinx.h" 1
	.insn r 0x53, 0, 12, s0, s11, s2
# 0 "" 2
 #NO_APP
	mv	a3,s7
 #APP
# 13 "fp_zfinx.h" 1
	.insn r 0x53, 0, 12, a3, s1, a3
# 0 "" 2
# 10 "fp_zfinx.h" 1
	.insn r 0x53, 0, 0, s0, s0, a3
# 0 "" 2
 #NO_APP
	li	a5,1065353216
 #APP
# 13 "fp_zfinx.h" 1
	.insn r 0x53, 0, 12, a3, a5, s2
# 0 "" 2
 #NO_APP
	mv	a2,s7
 #APP
# 13 "fp_zfinx.h" 1
	.insn r 0x53, 0, 12, a2, a5, a2
# 0 "" 2
# 10 "fp_zfinx.h" 1
	.insn r 0x53, 0, 0, a3, a3, a2
# 0 "" 2
 #NO_APP
	li	a4,1148846080
	mv	a2,a4
 #APP
# 13 "fp_zfinx.h" 1
	.insn r 0x53, 0, 12, a5, a5, a2
# 0 "" 2
# 10 "fp_zfinx.h" 1
	.insn r 0x53, 0, 0, a5, a3, a5
# 0 "" 2
# 13 "fp_zfinx.h" 1
	.insn r 0x53, 0, 12, s0, s0, a5
# 0 "" 2
# 11 "fp_zfinx.h" 1
	.insn r 0x53, 0, 4, s11, s11, s0
# 0 "" 2
# 13 "fp_zfinx.h" 1
	.insn r 0x53, 0, 12, a3, s11, s2
# 0 "" 2
# 11 "fp_zfinx.h" 1
	.insn r 0x53, 0, 4, s1, s1, s0
# 0 "" 2
# 13 "fp_zfinx.h" 1
	.insn r 0x53, 0, 12, s3, s1, s7
# 0 "" 2
# 13 "fp_zfinx.h" 1
	.insn r 0x53, 0, 12, s4, s0, a4
# 0 "" 2
 #NO_APP
	li	a5,1060319232
	addi	a5,a5,819
 #APP
# 10 "fp_zfinx.h" 1
	.insn r 0x53, 0, 0, s8, s0, a5
# 0 "" 2
# 10 "fp_zfinx.h" 1
	.insn r 0x53, 0, 0, s6, s0, s5
# 0 "" 2
 #NO_APP
	li	a2,2
.L6:
	sw	a2,512(zero)
	sw	s10,516(zero)
	sw	s2,520(zero)
	sw	a3,524(zero)
	sw	s3,528(zero)
	sw	s4,532(zero)
	sw	s8,536(zero)
	sw	s0,540(zero)
	sw	s6,544(zero)
	sw	s5,548(zero)
	bne	a2,zero,.L7
	li	a0,1020592128
	addi	a0,a0,-524
 #APP
# 13 "fp_zfinx.h" 1
	.insn r 0x53, 0, 12, a0, s3, a0
# 0 "" 2
 #NO_APP
	li	t1,1123024896
 #APP
# 13 "fp_zfinx.h" 1
	.insn r 0x53, 0, 12, t1, t1, a0
# 0 "" 2
 #NO_APP
	li	a5,1065353216
 #APP
# 13 "fp_zfinx.h" 1
	.insn r 0x53, 0, 12, a5, a5, t1
# 0 "" 2
 #NO_APP
	li	a4,1117782016
	mv	a5,a4
	li	a6,2139095040
	beq	a5,zero,.L8
	mv	a6,a4
 #APP
# 13 "fp_zfinx.h" 1
	.insn r 0x53, 0, 12, a6, a6, s3
# 0 "" 2
 #NO_APP
.L8:
	beq	a4,zero,.L9
	li	a4,1065353216
 #APP
# 13 "fp_zfinx.h" 1
	.insn r 0x53, 0, 12, a4, a4, a6
# 0 "" 2
 #NO_APP
.L9:
	li	a5,1123024896
	li	t3,1065353216
 #APP
# 10 "fp_zfinx.h" 1
	.insn r 0x53, 0, 0, a5, a5, t3
# 0 "" 2
 #NO_APP
	li	a5,1142292480
 #APP
# 12 "fp_zfinx.h" 1
	.insn r 0x53, 0, 8, a3, s2, a5
# 0 "" 2
# 10 "fp_zfinx.h" 1
	.insn r 0x53, 0, 0, a5, s2, a5
# 0 "" 2
# 13 "fp_zfinx.h" 1
	.insn r 0x53, 0, 12, a3, a3, a5
# 0 "" 2
 #NO_APP
	li	a3,1162756096
	mv	a1,a3
	li	t4,1176256512
 #APP
# 12 "fp_zfinx.h" 1
	.insn r 0x53, 0, 8, a5, a1, t4
# 0 "" 2
# 10 "fp_zfinx.h" 1
	.insn r 0x53, 0, 0, a1, a1, t4
# 0 "" 2
# 13 "fp_zfinx.h" 1
	.insn r 0x53, 0, 12, a5, a5, a1
# 0 "" 2
# 12 "fp_zfinx.h" 1
	.insn r 0x53, 0, 8, a1, a4, a5
# 0 "" 2
# 10 "fp_zfinx.h" 1
	.insn r 0x53, 0, 0, a1, t3, a1
# 0 "" 2
# 13 "fp_zfinx.h" 1
	.insn r 0x53, 0, 12, a1, t3, a1
# 0 "" 2
# 12 "fp_zfinx.h" 1
	.insn r 0x53, 0, 8, a5, a5, a1
# 0 "" 2
# 12 "fp_zfinx.h" 1
	.insn r 0x53, 0, 8, a5, a0, a5
# 0 "" 2
 #NO_APP
	li	a1,-2147483648
	xor	a5,a5,a1
 #APP
# 12 "fp_zfinx.h" 1
	.insn r 0x53, 0, 8, a1, s2, t1
# 0 "" 2
# 10 "fp_zfinx.h" 1
	.insn r 0x53, 0, 0, s2, s2, t1
# 0 "" 2
# 13 "fp_zfinx.h" 1
	.insn r 0x53, 0, 12, a1, a1, s2
# 0 "" 2
# 13 "fp_zfinx.h" 1
	.insn r 0x53, 0, 12, a3, t3, a3
# 0 "" 2
# 10 "fp_zfinx.h" 1
	.insn r 0x53, 0, 0, a3, a3, a4
# 0 "" 2
# 13 "fp_zfinx.h" 1
	.insn r 0x53, 0, 12, a3, t3, a3
# 0 "" 2
 #NO_APP
	sw	a0,552(zero)
	li	a0,1020592128
	sw	t1,556(zero)
	addi	a0,a0,-524
 #APP
# 13 "fp_zfinx.h" 1
	.insn r 0x53, 0, 12, a0, a0, s4
# 0 "" 2
 #NO_APP
	sw	a0,560(zero)
	sw	a6,564(zero)
	sw	a5,568(zero)
	sw	a1,576(zero)
	sw	a3,580(zero)
	li	a4,1142292480
 #APP
# 10 "fp_zfinx.h" 1
	.insn r 0x53, 0, 0, a4, a1, a4
# 0 "" 2
# 13 "fp_zfinx.h" 1
	.insn r 0x53, 0, 12, a1, a1, a4
# 0 "" 2
# 12 "fp_zfinx.h" 1
	.insn r 0x53, 0, 8, a5, a5, a1
# 0 "" 2
 #NO_APP
	sw	a5,572(zero)
.L10:
	li	a4,1397768192
	addi	a4,a4,837
	sw	a4,584(zero)
	lw	a5,308(zero)
	lw	a0,568(zero)
	lw	a1,576(zero)
	lw	a3,580(zero)
	xor	a5,a5,a0
	xor	a5,a5,a2
	xor	a5,a5,a1
	xor	a5,a5,a3
	xor	a5,a5,a4
	sw	a5,588(zero)
	lw	ra,76(sp)
	lw	s0,72(sp)
	li	a5,24576
	addi	a5,a5,13
	sw	a5,20(zero)
	lw	s1,68(sp)
	lw	s2,64(sp)
	lw	s3,60(sp)
	lw	s4,56(sp)
	lw	s5,52(sp)
	lw	s6,48(sp)
	lw	s7,44(sp)
	lw	s8,40(sp)
	lw	s9,36(sp)
	lw	s10,32(sp)
	lw	s11,28(sp)
	li	a0,0
	addi	sp,sp,80
	jr	ra
.L11:
	mv	s8,s10
	li	a2,1
	li	s0,0
	li	s4,0
	li	s3,0
	li	a3,0
	j	.L6
.L7:
	li	a5,2143289344
	sw	a5,564(zero)
	sw	a5,560(zero)
	sw	a5,556(zero)
	sw	a5,552(zero)
	sw	a5,580(zero)
	sw	a5,576(zero)
	sw	a5,572(zero)
	sw	a5,568(zero)
	j	.L10
	.size	main, .-main
	.ident	"GCC: (xPack GNU RISC-V Embedded GCC x86_64) 15.2.0"
	.section	.note.GNU-stack,"",@progbits
