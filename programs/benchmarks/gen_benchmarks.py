import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
M = 0xFFFFFFFF

def r(f7, rs2, rs1, f3, rd, op):
    return (f7 << 25) | (rs2 << 20) | (rs1 << 15) | (f3 << 12) | (rd << 7) | op

def i(imm, rs1, f3, rd, op):
    return ((imm & 0xFFF) << 20) | (rs1 << 15) | (f3 << 12) | (rd << 7) | op

def s(imm, rs2, rs1):
    imm &= 0xFFF
    return ((imm >> 5) << 25) | (rs2 << 20) | (rs1 << 15) | (2 << 12) | ((imm & 31) << 7) | 0x23

def b(imm, rs2, rs1, f3):
    imm &= 0x1FFF
    return (((imm >> 12) & 1) << 31) | (((imm >> 5) & 63) << 25) | (rs2 << 20) | (rs1 << 15) | \
        (f3 << 12) | (((imm >> 1) & 15) << 8) | (((imm >> 11) & 1) << 7) | 0x63

def j(imm, rd):
    imm &= 0x1FFFFF
    return (((imm >> 20) & 1) << 31) | (((imm >> 1) & 1023) << 21) | (((imm >> 11) & 1) << 20) | \
        (((imm >> 12) & 255) << 12) | (rd << 7) | 0x6F

class Asm:
    def __init__(self):
        self.w = []
        self.labels = {}
        self.fix = []

    def pc(self):
        return len(self.w) * 4

    def label(self, n):
        self.labels[n] = self.pc()

    def emit(self, x):
        self.w.append(x & M)

    def br(self, f3, a, bb, target):
        self.fix.append((len(self.w), "b", target, a, bb, f3))
        self.w.append(0)

    def jal(self, rd, target):
        self.fix.append((len(self.w), "j", target, rd, 0, 0))
        self.w.append(0)

    def done(self):
        for idx, kind, target, a, bb, f3 in self.fix:
            off = self.labels[target] - idx * 4
            self.w[idx] = b(off, bb, a, f3) if kind == "b" else j(off, a)
        self.fix = []
        return self.w

    addi = lambda self, rd, rs, v: self.emit(i(v, rs, 0, rd, 0x13))
    add = lambda self, rd, a, c: self.emit(r(0, c, a, 0, rd, 0x33))
    sub = lambda self, rd, a, c: self.emit(r(0x20, c, a, 0, rd, 0x33))
    xor = lambda self, rd, a, c: self.emit(r(0, c, a, 4, rd, 0x33))
    and_ = lambda self, rd, a, c: self.emit(r(0, c, a, 7, rd, 0x33))
    andi = lambda self, rd, rs, v: self.emit(i(v, rs, 7, rd, 0x13))
    slli = lambda self, rd, rs, v: self.emit(i(v, rs, 1, rd, 0x13))
    srli = lambda self, rd, rs, v: self.emit(i(v, rs, 5, rd, 0x13))
    sadd = lambda self, rd, a, c: self.emit(r(0, c, a, 0, rd, 0x0B))
    cpop = lambda self, rd, a: self.emit(r(0, 0, a, 1, rd, 0x0B))
    lw = lambda self, rd, rs, v: self.emit(i(v, rs, 2, rd, 0x03))
    sw = lambda self, src, base, v: self.emit(s(v, src, base))
    bne = lambda self, a, c, t: self.br(1, a, c, t)
    beq = lambda self, a, c, t: self.br(0, a, c, t)
    blt = lambda self, a, c, t: self.br(4, a, c, t)
    bge = lambda self, a, c, t: self.br(5, a, c, t)
    lui = lambda self, rd, v: self.emit(((v & 0xFFFFF) << 12) | (rd << 7) | 0x37)

    def finish(self):
        self.sw(10, 0, 512)
        self.sw(0, 0, 1020)
        return self.done()

def sgn(x):
    return x - (1 << 32) if x >> 31 else x

def popcount(x):
    return bin(x & M).count("1")

def sadd(x, y):
    t = sgn(x) + sgn(y)
    return 0x7FFFFFFF if t > 0x7FFFFFFF else (0x80000000 if t < -0x80000000 else t & M)

def arith():
    a = Asm()
    a.addi(1, 0, 3); a.addi(2, 0, 5); a.addi(10, 0, 0); a.addi(9, 0, 150)
    a.label("L")
    a.add(3, 1, 2); a.xor(4, 3, 1); a.slli(5, 4, 3); a.sub(6, 5, 2)
    a.and_(7, 6, 3); a.add(10, 10, 7); a.addi(1, 1, 1); a.addi(2, 2, 3)
    a.addi(9, 9, -1); a.bne(9, 0, "L")
    exp = 0
    x1, x2 = 3, 5
    for _ in range(150):
        x3 = (x1 + x2) & M; x4 = x3 ^ x1; x5 = (x4 << 3) & M; x6 = (x5 - x2) & M
        exp = (exp + (x6 & x3)) & M
        x1 += 1; x2 += 3
    return a.finish(), exp

def custom():
    a = Asm()
    a.lui(1, 0x7FFF0); a.addi(2, 0, 1000); a.addi(10, 0, 0); a.addi(9, 0, 120)
    a.label("L")
    a.sadd(1, 1, 2); a.cpop(3, 1); a.add(10, 10, 3); a.slli(2, 2, 1)
    a.andi(2, 2, 2047); a.addi(2, 2, 1); a.addi(9, 9, -1); a.bne(9, 0, "L")
    x1, x2, exp = 0x7FFF0000, 1000, 0
    for _ in range(120):
        x1 = sadd(x1, x2); exp += popcount(x1)
        x2 = (((x2 << 1) & M) & 2047) + 1
    return a.finish(), exp & M

def branch_heavy():

    a = Asm()
    a.addi(10, 0, 0); a.addi(8, 0, 40)
    a.label("outer")
    a.addi(9, 0, 8); a.addi(5, 0, 0)
    a.label("inner")
    a.andi(6, 9, 1)
    a.beq(6, 0, "even")
    a.addi(10, 10, 3)
    a.label("even")
    a.andi(7, 9, 3)
    a.bne(7, 0, "skip")
    a.addi(10, 10, 5)
    a.label("skip")
    a.addi(5, 5, 1); a.addi(9, 9, -1); a.bne(9, 0, "inner")
    a.addi(8, 8, -1); a.bne(8, 0, "outer")
    exp = 0
    for _ in range(40):
        for n in range(8, 0, -1):
            if n & 1: exp += 3
            if n & 3 == 0: exp += 5
    return a.finish(), exp

def loop():
    a = Asm()
    a.addi(10, 0, 0); a.addi(9, 0, 400)
    a.label("L")
    a.add(10, 10, 9); a.addi(9, 9, -1); a.bne(9, 0, "L")
    return a.finish(), sum(range(1, 401))

def loadstore():
    a = Asm()
    a.addi(1, 0, 0); a.addi(2, 0, 32); a.addi(5, 0, 1)
    a.label("fill")
    a.slli(4, 1, 2); a.sw(5, 4, 0); a.add(5, 5, 1); a.addi(5, 5, 2); a.addi(1, 1, 1)
    a.bne(1, 2, "fill")
    a.addi(1, 0, 0); a.addi(10, 0, 0)
    a.label("sum")
    a.slli(4, 1, 2); a.lw(6, 4, 0); a.add(10, 10, 6); a.addi(1, 1, 1); a.bne(1, 2, "sum")
    v, exp = 1, 0
    for k in range(32):
        exp += v; v = v + k + 2
    return a.finish(), exp & M

def hazard():

    a = Asm()
    a.addi(1, 0, 4); a.addi(2, 0, 8); a.addi(3, 0, 12); a.addi(4, 0, 0)
    a.sw(2, 1, 0); a.sw(3, 2, 0); a.sw(4, 3, 0)
    a.addi(10, 0, 0); a.addi(9, 0, 60)
    a.label("L")
    a.addi(5, 0, 4)
    a.lw(5, 5, 0); a.lw(5, 5, 0); a.lw(5, 5, 0)
    a.add(6, 5, 9); a.add(7, 6, 6); a.add(8, 7, 6); a.add(10, 10, 8)
    a.addi(9, 9, -1); a.bne(9, 0, "L")
    exp = 0
    for n in range(60, 0, -1):
        x6 = 0 + n; x7 = 2 * x6; x8 = x7 + x6; exp += x8
    return a.finish(), exp

def mixed():

    a = Asm()
    data = [37, 5, 91, 12, 64, 3, 78, 21, 50, 9, 86, 30]
    for k, d in enumerate(data):
        a.addi(1, 0, d); a.sw(1, 0, 4 * k)
    a.addi(8, 0, len(data) - 1)
    a.label("pass")
    a.addi(1, 0, 0)
    a.label("cmp")
    a.slli(2, 1, 2); a.lw(3, 2, 0); a.lw(4, 2, 4)
    a.bge(4, 3, "noswap")
    a.sw(4, 2, 0); a.sw(3, 2, 4)
    a.label("noswap")
    a.addi(1, 1, 1); a.bne(1, 8, "cmp")
    a.addi(8, 8, -1); a.bne(8, 0, "pass")
    a.addi(1, 0, 0); a.addi(10, 0, 0); a.addi(7, 0, len(data))
    a.label("chk")
    a.slli(2, 1, 2); a.lw(3, 2, 0); a.addi(4, 1, 1)
    a.add(5, 3, 0)
    a.sub(5, 5, 0)
    a.add(6, 5, 0)
    a.add(10, 10, 6)
    a.xor(10, 10, 4)
    a.addi(1, 1, 1); a.bne(1, 7, "chk")
    srt = sorted(data)
    exp = 0
    for k, v in enumerate(srt):
        exp = ((exp + v) ^ (k + 1)) & M
    return a.finish(), exp

PROGRAMS = [("arith", arith), ("custom", custom), ("branch", branch_heavy), ("loop", loop),
            ("loadstore", loadstore), ("hazard", hazard), ("mixed", mixed)]

if __name__ == "__main__":
    out = sys.argv[1] if len(sys.argv) > 1 else HERE
    with open(os.path.join(out, "expected.hex"), "w") as eh:
        for _, fn in PROGRAMS:
            eh.write("%08x\n" % fn()[1])
    with open(os.path.join(out, "expected.txt"), "w") as ex:
        for name, fn in PROGRAMS:
            words, expected = fn()
            with open(os.path.join(out, name + ".hex"), "w") as f:
                f.write("\n".join("%08x" % w for w in words) + "\n")
            ex.write("%s %d %d\n" % (name, len(words), expected))
            print("%-10s %4d words, expected result %d" % (name, len(words), expected))
