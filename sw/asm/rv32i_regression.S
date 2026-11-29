/* Straight-line results are compared at retirement. Branches skip wrong-path stores. */
    .option norvc
    .section .text
    .globl _start
_start:
    lui   x1, 0x80001          /* data RAM at 0x80001000 */
    addi  x2, x0, -1
    addi  x3, x0, 1
    add   x4, x2, x3
    sub   x5, x3, x2
    slt   x6, x2, x3
    sltu  x7, x2, x3
    slti  x8, x2, 0
    sltiu x9, x3, -1
    and   x10, x2, x5
    or    x11, x5, x3
    xor   x12, x2, x3
    andi  x13, x12, 255
    ori   x14, x13, 1
    xori  x15, x14, -1
    slli  x16, x3, 31
    srli  x17, x16, 31
    srai  x18, x16, 31
    addi  x19, x0, 33
    sll   x20, x3, x19
    srl   x21, x16, x19
    sra   x22, x16, x19
    auipc x23, 0
    addi  x0, x0, 77
    sw    x2, 0(x1)
    sb    x16, 0(x1)
    addi  x24, x0, -128
    sb    x24, 1(x1)
    sh    x16, 2(x1)
    lb    x25, 1(x1)
    add   x26, x25, x3       /* immediate load-use dependency */
    lbu   x25, 1(x1)
    sh    x25, 2(x1)         /* forwarded load as store data */
    lh    x25, 0(x1)
    lhu   x26, 0(x1)
    lw    x27, 0(x1)
    sw    x27, 4(x1)
    fence rw, rw
    addi  x28, x0, 3
1:  addi  x28, x28, -1
    bne   x28, x0, 1b
    beq   x28, x0, 2f
    sw    x0, 0(x1)
2:  blt   x2, x3, 3f
    ecall
3:  bge   x3, x2, 4f
    ecall
4:  bltu  x3, x2, 5f
    ecall
5:  bgeu  x2, x3, 6f
    ecall
6:  jal   x29, subroutine
    jal   x0, finish
subroutine:
    addi  x30, x29, 1        /* JALR must clear bit zero */
    jalr  x0, 0(x30)
    sw    x0, 4(x1)
finish:
    lw    x31, 4(x1)
    .globl test_done
test_done:
    ebreak
    sw    x0, 0(x1)
