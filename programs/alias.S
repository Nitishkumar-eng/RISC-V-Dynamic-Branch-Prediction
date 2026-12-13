    li t0, 40
    li t1, 0
first:
    beq zero, zero, second
    ebreak
    .org 264
second:
    bne zero, zero, done
    addi t1, t1, 1
    addi t0, t0, -1
    bnez t0, first
done:
    ebreak
