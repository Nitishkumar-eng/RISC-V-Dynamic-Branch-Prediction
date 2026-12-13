    li t0, 100
    li t1, 0
again:
    andi t2, t0, 1
    beqz t2, skip
    addi t1, t1, 1
skip:
    addi t0, t0, -1
    bnez t0, again
    ebreak
