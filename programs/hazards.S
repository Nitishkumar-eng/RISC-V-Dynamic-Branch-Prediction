    lui a0, 0x10
    li t0, -1
    sw t0, 0(a0)
    lw t1, 0(a0)
    add t2, t1, t1
    sh t2, 2(a0)
    lb t3, 2(a0)
    lbu t4, 2(a0)
    lh t5, 2(a0)
    lhu t6, 2(a0)
    sb t4, 1(a0)
    beq t3, t5, safe
    sw zero, 0(a0)
    .word 0xffffffff
safe:
    jal ra, subroutine
    lw zero, 0(a0)
    fence
    ebreak
subroutine:
    auipc s0, 0
    addi ra, ra, 1
    jalr zero, 0(ra)
    sw zero, 0(a0)
