# Reflected CRC-32 of bytes 0..255, two passes.
    li a0,-1
    li a1,0xedb88320
    li a2,512
    li a3,0
byte_loop:
    andi t0,a3,255
    xor a0,a0,t0
    li t1,8
bit_loop:
    andi t2,a0,1
    srli a0,a0,1
    beqz t2,next
    xor a0,a0,a1
next:
    addi t1,t1,-1
    bnez t1,bit_loop
    addi a3,a3,1
    bne a3,a2,byte_loop
    not a0,a0
    lui a4,0x10
    sw a0,0(a4)
    ebreak
