    .section .text.start,"ax",@progbits
    .globl _start
_start:
    li sp, 4096       // 数据内存共 4096 字节，sp 从末端向低地址移动。
    call main
1:
    j 1b
