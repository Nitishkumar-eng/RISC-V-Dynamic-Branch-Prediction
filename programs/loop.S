    li t0, 100
    li t1, 0
again:
    add t1, t1, t0
    addi t0, t0, -1
    bne t0, zero, again
    lui a0, 0x10
    sw t1, 0(a0)
    ebreak
