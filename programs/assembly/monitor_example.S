    csrrsi x0, 0x7C0, 8
    addi   x1, x0, 10
    loop: addi x1, x1, -1
    bne    x1, x0, loop
    csrr   x10, 0xB02
    csrr   x11, 0xB06
    csrr   x12, 0xB07
    csrr   x13, 0xB03
    csrr   x14, 0xFC1
    csrr   x15, 0xFC0
    csrr   x16, 0x7C2
    csrr   x17, 0xB09
    sw     x0, 1020(x0)
