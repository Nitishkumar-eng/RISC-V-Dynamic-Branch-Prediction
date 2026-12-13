# Sort 64 deterministic, non-monotonic unsigned words in SRAM.
    lui a0,0x10
    addi a1,a0,256
    mv t0,a0
    li t1,7
init:
    slli t2,t1,5
    add t1,t1,t2
    addi t1,t1,13
    sw t1,0(t0)
    addi t0,t0,4
    bne t0,a1,init
    addi t0,a0,4
outer:
    lw t1,0(t0)
    mv t2,t0
inner:
    beq t2,a0,insert
    lw t3,-4(t2)
    bgeu t1,t3,insert
    sw t3,0(t2)
    addi t2,t2,-4
    j inner
insert:
    sw t1,0(t2)
    addi t0,t0,4
    bne t0,a1,outer
    ebreak
