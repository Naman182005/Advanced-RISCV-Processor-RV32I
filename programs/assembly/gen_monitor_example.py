import os

HERE = os.path.dirname(os.path.abspath(__file__))

def csr(addr, src, f3, rd):
    return (addr << 20) | (src << 15) | (f3 << 12) | (rd << 7) | 0x73

def addi(rd, rs, imm):
    return ((imm & 0xFFF) << 20) | (rs << 15) | (rd << 7) | 0x13

def bne(a, b, off):
    off &= 0x1FFF
    return (((off >> 12) & 1) << 31) | (((off >> 5) & 63) << 25) | (b << 20) | (a << 15) | (1 << 12) | \
        (((off >> 1) & 15) << 8) | (((off >> 11) & 1) << 7) | 0x63

def sw(src, base, imm):
    imm &= 0xFFF
    return ((imm >> 5) << 25) | (src << 20) | (base << 15) | (2 << 12) | ((imm & 31) << 7) | 0x23

PROGRAM = [
    ("csrrsi x0, 0x7C0, 8", csr(0x7C0, 8, 6, 0)),
    ("addi   x1, x0, 10", addi(1, 0, 10)),
    ("loop: addi x1, x1, -1", addi(1, 1, -1)),
    ("bne    x1, x0, loop", bne(1, 0, -4)),
    ("csrr   x10, 0xB02", csr(0xB02, 0, 2, 10)),
    ("csrr   x11, 0xB06", csr(0xB06, 0, 2, 11)),
    ("csrr   x12, 0xB07", csr(0xB07, 0, 2, 12)),
    ("csrr   x13, 0xB03", csr(0xB03, 0, 2, 13)),
    ("csrr   x14, 0xFC1", csr(0xFC1, 0, 2, 14)),
    ("csrr   x15, 0xFC0", csr(0xFC0, 0, 2, 15)),
    ("csrr   x16, 0x7C2", csr(0x7C2, 0, 2, 16)),
    ("csrr   x17, 0xB09", csr(0xB09, 0, 2, 17)),
    ("sw     x0, 1020(x0)", sw(0, 0, 1020)),
]

with open(os.path.join(HERE, "monitor_example.S"), "w") as f:
    for k, (text, word) in enumerate(PROGRAM):
        f.write("    %s\n" % text)
with open(os.path.join(HERE, "monitor_example.hex"), "w") as f:
    f.write("\n".join("%08x" % w for _, w in PROGRAM) + "\n")
