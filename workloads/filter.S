# 512 signed samples and an eight-tap moving average.
    lui a0,0x10
    mv t0,a0
    addi a1,a0,512
    li t1,11
fill:
    sb t1,0(t0)
    addi t1,t1,37
    addi t0,t0,1
    bne t0,a1,fill
    addi a1,a1,-7
    addi a2,a0,1024
window:
    mv t0,a0
    addi t1,t0,8
    li t2,0
tap:
    lb t3,0(t0)
    add t2,t2,t3
    addi t0,t0,1
    bne t0,t1,tap
    srai t2,t2,3
    sb t2,0(a2)
    addi a2,a2,1
    addi a0,a0,1
    bne a0,a1,window
    ebreak
