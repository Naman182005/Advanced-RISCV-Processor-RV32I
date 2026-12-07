import sys, os, random
sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))
import sim

RTL = os.path.join(os.path.dirname(__file__), "..", "..", "..", "rtl")
INC = [RTL]
M32 = 0xFFFFFFFF
checks = 0
failures = 0

def rtl(name):
    return os.path.join(RTL, name + ".v")

def build(files, top, **ov):
    return sim.build([rtl(f) for f in files], top, INC, {"SYNTHESIS": "1"}, ov)

def ok(cond, msg):
    global checks, failures
    checks += 1
    if not cond:
        failures += 1
        if failures <= 30:
            print("MISMATCH", msg)

def sgn(x):
    return x - (1 << 32) if x >> 31 else x

def eval_comb(d, **inputs):
    for k, v in inputs.items():
        d.S[k] = v
    d.settle()

def test_alu():
    d = build(["alu"], "alu")
    rnd = random.Random(1)
    vals = [0, 1, 2, 31, 32, 0x7FFFFFFF, 0x80000000, 0xFFFFFFFF, 0x12345678, 0xDEADBEEF]
    pairs = [(a, b) for a in vals for b in vals] + [(rnd.getrandbits(32), rnd.getrandbits(32)) for _ in range(3000)]
    for op in range(11):
        for a, b in pairs:
            eval_comb(d, a=a, b=b, alu_op=op)
            sh = b & 31
            exp = {0: (a + b) & M32, 1: (a - b) & M32, 2: (a << sh) & M32, 3: int(sgn(a) < sgn(b)), 4: int(a < b),
                   5: a ^ b, 6: a >> sh, 7: (sgn(a) >> sh) & M32, 8: a | b, 9: a & b}.get(op, 0)
            ok(d.S["result"] == exp, "alu op=%d a=%x b=%x got=%x exp=%x" % (op, a, b, d.S["result"], exp))

def test_immgen():
    d = build(["immediate_generator"], "immediate_generator")
    rnd = random.Random(2)
    for _ in range(4000):
        ins = rnd.getrandbits(32)
        for sel in range(5):
            eval_comb(d, instr=ins, imm_sel=sel)
            b = lambda i: (ins >> i) & 1
            if sel == 0:
                exp = sgn(((ins >> 20) | (0xFFFFF000 if b(31) else 0)) & M32) & M32
            elif sel == 1:
                v = ((ins >> 25) << 5) | ((ins >> 7) & 31)
                exp = (v | (0xFFFFF000 if b(31) else 0)) & M32
            elif sel == 2:
                v = (b(31) << 12) | (b(7) << 11) | (((ins >> 25) & 63) << 5) | (((ins >> 8) & 15) << 1)
                exp = (v | (0xFFFFE000 if b(31) else 0)) & M32
            elif sel == 3:
                exp = ins & 0xFFFFF000
            else:
                v = (b(31) << 20) | (((ins >> 12) & 255) << 12) | (b(20) << 11) | (((ins >> 21) & 1023) << 1)
                exp = (v | (0xFFE00000 if b(31) else 0)) & M32
            ok(d.S["imm"] == exp, "imm sel=%d ins=%08x got=%08x exp=%08x" % (sel, ins, d.S["imm"], exp))

def test_pc():
    d = build(["program_counter"], "program_counter", RESET_VECTOR=0x100)
    rnd = random.Random(3)
    d.S["rst_n"] = 0
    d.cycle()
    ok(d.S["pc"] == 0x100, "pc reset")
    d.S["rst_n"] = 1
    pc = 0x100
    for _ in range(3000):
        st, rd, tgt = rnd.getrandbits(1), rnd.random() < 0.2, rnd.getrandbits(32) & ~3
        d.S["stall"], d.S["redirect_taken"], d.S["redirect_pc"] = st, int(rd), tgt
        d.cycle()
        pc = tgt if rd else (pc if st else (pc + 4) & M32)
        ok(d.S["pc"] == pc, "pc seq got=%x exp=%x" % (d.S["pc"], pc))
        if rnd.random() < 0.02:
            d.S["rst_n"] = 0
            d.settle()
            ok(d.S["pc"] == 0x100, "pc async reset")
            d.S["rst_n"] = 1
            pc = 0x100

def test_regfile():
    d = build(["register_file"], "register_file")
    rnd = random.Random(4)
    ref = [0] * 32
    for _ in range(6000):
        rd, rv = rnd.randrange(32), rnd.getrandbits(32)
        rw, v = rnd.getrandbits(1), rnd.getrandbits(1)
        r1, r2 = rnd.randrange(32), rnd.randrange(32)
        d.S.update(rd_addr=rd, rd_data=rv, reg_write=rw, valid=v, rs1_addr=r1, rs2_addr=r2)
        d.settle()
        en = rw and v and rd != 0
        e1 = 0 if r1 == 0 else (rv if en and rd == r1 else ref[r1])
        e2 = 0 if r2 == 0 else (rv if en and rd == r2 else ref[r2])
        ok(d.S["rs1_data"] == e1 and d.S["rs2_data"] == e2, "regfile read")
        d.cycle()
        if en:
            ref[rd] = rv

def test_forwarding():
    d = build(["forwarding_unit"], "forwarding_unit")
    rnd = random.Random(5)
    for _ in range(60000):
        s = dict(id_ex_rs1=rnd.randrange(4), id_ex_rs2=rnd.randrange(4), id_ex_uses_rs1=rnd.getrandbits(1),
                 id_ex_uses_rs2=rnd.getrandbits(1), ex_mem_rd=rnd.randrange(4), ex_mem_reg_write=rnd.getrandbits(1),
                 ex_mem_valid=rnd.getrandbits(1), ex_mem_mem_read=rnd.getrandbits(1), mem_wb_rd=rnd.randrange(4),
                 mem_wb_reg_write=rnd.getrandbits(1), mem_wb_valid=rnd.getrandbits(1))
        eval_comb(d, **s)

        def sel(rs, uses):
            if uses and s["ex_mem_valid"] and s["ex_mem_reg_write"] and not s["ex_mem_mem_read"] and s["ex_mem_rd"] != 0 and s["ex_mem_rd"] == rs:
                return 1
            if uses and s["mem_wb_valid"] and s["mem_wb_reg_write"] and s["mem_wb_rd"] != 0 and s["mem_wb_rd"] == rs:
                return 2
            return 0
        ok(d.S["fwd_a_sel"] == sel(s["id_ex_rs1"], s["id_ex_uses_rs1"]), "fwd_a %s" % s)
        ok(d.S["fwd_b_sel"] == sel(s["id_ex_rs2"], s["id_ex_uses_rs2"]), "fwd_b %s" % s)

def test_hazard():
    d = build(["hazard_detection_unit"], "hazard_detection_unit")
    rnd = random.Random(6)
    for _ in range(40000):
        s = dict(id_valid=rnd.getrandbits(1), id_rs1=rnd.randrange(4), id_rs2=rnd.randrange(4), id_uses_rs1=rnd.getrandbits(1),
                 id_uses_rs2=rnd.getrandbits(1), id_ex_valid=rnd.getrandbits(1), id_ex_mem_read=rnd.getrandbits(1),
                 id_ex_rd=rnd.randrange(4), redirect_taken=rnd.getrandbits(1))
        eval_comb(d, **s)
        m = (s["id_uses_rs1"] and s["id_rs1"] == s["id_ex_rd"]) or (s["id_uses_rs2"] and s["id_rs2"] == s["id_ex_rd"])
        hz = int(bool(s["id_ex_valid"] and s["id_ex_mem_read"] and s["id_ex_rd"] != 0 and s["id_valid"] and m))
        ok(d.S["load_use_hazard"] == hz, "hazard %s" % s)
        ok(d.S["load_use_stall"] == int(hz and not s["redirect_taken"]), "stall %s" % s)
        ok(d.S["flush_if_id"] == s["redirect_taken"] and d.S["flush_id_ex"] == s["redirect_taken"], "flush %s" % s)

def enc_r(f7, rs2, rs1, f3, rd, op):
    return (f7 << 25) | (rs2 << 20) | (rs1 << 15) | (f3 << 12) | (rd << 7) | op

def test_decoder():
    d = build(["decoder"], "decoder")
    rnd = random.Random(7)
    cases = []
    for f3, f7, alu in [(0, 0, 0), (0, 0x20, 1), (1, 0, 2), (2, 0, 3), (3, 0, 4), (4, 0, 5), (5, 0, 6), (5, 0x20, 7), (6, 0, 8), (7, 0, 9)]:
        cases.append((enc_r(f7, 3, 4, f3, 5, 0x33), dict(alu_op=alu, op_a_sel=0, op_b_sel=0, res_sel=0, reg_write=1, mem_read=0, mem_write=0, mem_to_reg=0, branch=0, jump=0, jalr=0, uses_rs1=1, uses_rs2=1, illegal=0)))
    for f3, alu in [(0, 0), (2, 3), (3, 4), (4, 5), (6, 8), (7, 9)]:
        cases.append((enc_r(0, 3, 4, f3, 5, 0x13) & ~(0x1F << 20) | (0x123 << 20), dict(alu_op=alu, op_a_sel=0, op_b_sel=1, imm_sel=0, res_sel=0, reg_write=1, uses_rs1=1, uses_rs2=0, illegal=0)))
    cases.append(((5 << 7) | 0x37 | (0x12345 << 12), dict(op_a_sel=2, op_b_sel=1, imm_sel=3, reg_write=1, uses_rs1=0, uses_rs2=0, illegal=0)))
    cases.append(((5 << 7) | 0x17 | (0x12345 << 12), dict(op_a_sel=1, op_b_sel=1, imm_sel=3, reg_write=1, uses_rs1=0, uses_rs2=0, illegal=0)))
    cases.append(((5 << 7) | 0x6F, dict(imm_sel=4, res_sel=2, reg_write=1, jump=1, jalr=0, uses_rs1=0, illegal=0)))
    cases.append((enc_r(0, 0, 4, 0, 5, 0x67), dict(imm_sel=0, res_sel=2, reg_write=1, jump=1, jalr=1, uses_rs1=1, illegal=0)))
    cases.append((enc_r(0, 3, 4, 0, 0, 0x63), dict(imm_sel=2, branch=1, reg_write=0, uses_rs1=1, uses_rs2=1, illegal=0)))
    cases.append((enc_r(0, 0, 4, 2, 5, 0x03), dict(imm_sel=0, op_b_sel=1, reg_write=1, mem_read=1, mem_to_reg=1, uses_rs1=1, uses_rs2=0, illegal=0)))
    cases.append((enc_r(0, 3, 4, 2, 0, 0x23), dict(imm_sel=1, op_b_sel=1, reg_write=0, mem_write=1, uses_rs1=1, uses_rs2=1, illegal=0)))
    cases.append((enc_r(0, 3, 4, 0, 5, 0x0B), dict(res_sel=1, custom_sel=0, reg_write=1, uses_rs1=1, uses_rs2=1, illegal=0)))
    cases.append((enc_r(0, 0, 4, 1, 5, 0x0B), dict(res_sel=1, custom_sel=1, reg_write=1, uses_rs1=1, uses_rs2=0, illegal=0)))
    for ins, exp in cases:
        eval_comb(d, instr=ins, instr_valid=1)
        for k, v in exp.items():
            ok(d.S[k] == v, "decoder ins=%08x %s got=%d exp=%d" % (ins, k, d.S[k], v))
        ok(d.S["valid"] == 1, "decoder valid")
    for ins in [0xFFFFFFFF, enc_r(0, 3, 4, 3, 5, 0x0B), enc_r(0, 3, 4, 1, 5, 0x0B), enc_r(0x20, 3, 4, 2, 5, 0x33), 0x00000000]:
        eval_comb(d, instr=ins, instr_valid=1)
        ok(d.S["illegal"] == 1 and d.S["valid"] == 1, "decoder illegal ins=%08x" % ins)
        for k in ("reg_write", "mem_read", "mem_write", "branch", "jump", "uses_rs1", "uses_rs2"):
            ok(d.S[k] == 0, "illegal control %s ins=%08x" % (k, ins))
    for _ in range(3000):
        eval_comb(d, instr=rnd.getrandbits(32), instr_valid=0)
        for k in ("valid", "illegal", "reg_write", "mem_read", "mem_write", "branch", "jump", "uses_rs1", "uses_rs2"):
            ok(d.S[k] == 0, "bubble %s" % k)

def test_custom():
    d = build(["custom_alu_extension"], "custom_alu_extension")
    rnd = random.Random(8)

    def msadd(a, b):
        t = sgn(a) + sgn(b)
        return 0x7FFFFFFF if t > 0x7FFFFFFF else (0x80000000 if t < -0x80000000 else t & M32)
    for a, b, e in [(0x7FFFFFFF, 1, 0x7FFFFFFF), (0x80000000, M32, 0x80000000), (0xFFFFFFFB, 3, 0xFFFFFFFE)]:
        eval_comb(d, a=a, b=b, custom_sel=0)
        ok(d.S["result"] == e, "sadd phase2 vector %x+%x" % (a, b))
    for a, e in [(0, 0), (M32, 32), (0x80000001, 2)]:
        eval_comb(d, a=a, b=0, custom_sel=1)
        ok(d.S["result"] == e, "cpop phase2 vector %x" % a)
    for _ in range(20000):
        a, b = rnd.getrandbits(32), rnd.getrandbits(32)
        if rnd.random() < 0.4:
            a = rnd.choice([0x7FFFFFFF, 0x80000000, 0x7FFFFFF0, 0x80000010]) ^ rnd.getrandbits(4)
        eval_comb(d, a=a, b=b, custom_sel=0)
        ok(d.S["result"] == msadd(a, b), "sadd %x %x" % (a, b))
        eval_comb(d, a=a, b=b, custom_sel=1)
        ok(d.S["result"] == bin(a).count("1"), "cpop %x" % a)

def main():
    tests = [test_alu, test_immgen, test_pc, test_regfile, test_forwarding, test_hazard, test_decoder, test_custom]
    for t in tests:
        before_c, before_f = checks, failures
        t()
        print("%-18s checks=%d failures=%d" % (t.__name__, checks - before_c, failures - before_f))
    print("[interpreter validation] checks=%d failures=%d" % (checks, failures))
    print("RESULT: PASS" if failures == 0 else "RESULT: FAIL")
    sys.exit(0 if failures == 0 else 1)

main()
