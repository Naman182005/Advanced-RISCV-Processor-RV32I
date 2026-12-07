import sys, os, random
sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))
import sim

RTL = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", "..", "rtl"))
checks = 0
failures = 0

def build(files, top, **ov):
    return sim.build([os.path.join(RTL, f + ".v") for f in files], top, [RTL], {"SYNTHESIS": "1"}, ov)

def ok(cond, msg):
    global checks, failures
    checks += 1
    if not cond:
        failures += 1
        if failures <= 30:
            print("MISMATCH", msg)

def test_perf(width):
    d = build(["perf_counters"], "perf_counters", WIDTH=width)
    rnd = random.Random(10 + width)
    names = ["cycle_count", "instret_count", "load_use_stall_count", "redirect_count", "illegal_count"]
    m = [0] * 5
    mk = (1 << width) - 1
    d.S["rst_n"] = 0
    d.cycle()
    ok(all(d.S[n] == 0 for n in names), "perf reset")
    d.S["rst_n"] = 1
    for i in range(3000):
        r, il, st, rd = rnd.getrandbits(1), rnd.random() < 0.1, rnd.getrandbits(1), rnd.random() < 0.3
        d.S.update(retire=r, illegal_instr=int(il), load_use_stall=st, redirect_taken=int(rd))
        d.cycle()
        m[0] = (m[0] + 1) & mk
        m[1] = (m[1] + r) & mk
        m[2] = (m[2] + st) & mk
        m[3] = (m[3] + int(rd)) & mk
        m[4] = (m[4] + int(il)) & mk
        ok([d.S[n] for n in names] == m, "perf width=%d cycle %d got=%s exp=%s" % (width, i, [d.S[n] for n in names], m))
        if rnd.random() < 0.01:
            d.S["rst_n"] = 0
            d.settle()
            ok(all(d.S[n] == 0 for n in names), "perf async clear")
            d.S["rst_n"] = 1
            m = [0] * 5

def test_clock_gate():
    d = build(["clock_gate"], "clock_gate")
    S = d.S
    rnd = random.Random(11)

    def phase(clk, enable=None, test=None):
        S["clk"] = clk
        if enable is not None:
            S["enable"] = enable
        if test is not None:
            S["test_enable"] = test
        d.settle()
    for _ in range(2000):
        en, te = rnd.getrandbits(1), int(rnd.random() < 0.2)
        phase(0, en, te)
        ok(S["gclk"] == 0, "gclk low while clk low")
        phase(1)
        ok(S["gclk"] == (en | te), "gclk follows enable captured in low phase")
        late = rnd.getrandbits(1)
        phase(1, late, 1 - te)
        ok(S["gclk"] == (en | te), "enable change while clk high does not alter gclk")
        phase(0)
        ok(S["gclk"] == 0, "gclk falls with clk")

def test_pipeline_registers():
    rnd = random.Random(12)
    d = build(["if_id_reg"], "if_id_reg")
    mv, mpc, mi = 0, None, None
    d.S["rst_n"] = 0
    d.cycle()
    ok(d.S["if_id_valid"] == 0, "if_id reset")
    d.S["rst_n"] = 1
    mpc = mi = 0
    for _ in range(4000):
        st, fl, pc, ins = rnd.getrandbits(1), int(rnd.random() < 0.25), rnd.getrandbits(32), rnd.getrandbits(32)
        d.S.update(stall=st, flush=fl, if_pc=pc, if_instr=ins)
        d.cycle()
        mv = 0 if fl else (1 if not st else mv)
        if not st:
            mpc, mi = pc, ins
        ok(d.S["if_id_valid"] == mv and d.S["if_id_pc"] == mpc and d.S["if_id_instr"] == mi, "if_id model")
    ctl = ["alu_op", "op_a_sel", "op_b_sel", "res_sel", "custom_sel", "mem_read", "mem_write", "reg_write", "mem_to_reg",
           "branch", "jump", "jalr", "uses_rs1", "uses_rs2", "valid", "illegal"]
    widths = dict(alu_op=4, op_a_sel=2, res_sel=2)
    data = [("pc", 32), ("rs1_data", 32), ("rs2_data", 32), ("imm", 32), ("rs1", 5), ("rs2", 5), ("rd", 5), ("funct3", 3)]
    d = build(["id_ex_reg"], "id_ex_reg")
    d.S["rst_n"] = 0
    d.cycle(extra_clks=["clk_data"])
    ok(all(d.S["id_ex_" + c] == 0 for c in ctl), "id_ex reset")
    d.S["rst_n"] = 1
    mc = {c: 0 for c in ctl}
    md = {n: d.S["id_ex_" + n] for n, _ in data}
    for _ in range(4000):
        clear = int(rnd.random() < 0.25)
        d.S["clear"] = clear
        newc = {c: rnd.getrandbits(widths.get(c, 1)) for c in ctl}
        newd = {n: rnd.getrandbits(w) for n, w in data}
        for c in ctl:
            d.S["id_" + c] = newc[c]
        for n, _ in data:
            d.S["id_" + n] = newd[n]
        en = rnd.getrandbits(1)
        d.S["clk_data"] = 0
        before = dict(d.S)
        if en:
            d.cycle(extra_clks=["clk_data"])
        else:
            d.S["rst_n"] = 1
            d.cycle()
        mc = {c: (0 if clear else newc[c]) for c in ctl}
        if en:
            md = dict(newd)
        ok(all(d.S["id_ex_" + c] == mc[c] for c in ctl), "id_ex control model")
        ok(all(d.S["id_ex_" + n] == md[n] for n, _ in data), "id_ex data model en=%d" % en)
    for top, pre, cn, dn in [("ex_mem_reg", "ex_", ["mem_read", "mem_write", "reg_write", "mem_to_reg", "valid", "illegal"], [("result", 32), ("store_data", 32), ("rd", 5)]),
                              ("mem_wb_reg", "mem_", ["reg_write", "mem_to_reg", "valid", "illegal"], [("result", 32), ("load_data", 32), ("rd", 5)])]:
        d = build([top], top)
        outp = ("ex_mem_" if top == "ex_mem_reg" else "mem_wb_")
        inp = pre
        d.S["rst_n"] = 0
        d.cycle()
        ok(all(d.S[outp + c] == 0 for c in cn), top + " reset")
        d.S["rst_n"] = 1
        md = {n: d.S[outp + n] for n, _ in dn}
        for _ in range(3000):
            nc = {c: rnd.getrandbits(1) for c in cn}
            nd = {n: rnd.getrandbits(w) for n, w in dn}
            en = rnd.getrandbits(1)
            d.S["data_en"] = en
            for c in cn:
                d.S[inp + c] = nc[c]
            for n, _ in dn:
                d.S[inp + n] = nd[n]
            d.cycle()
            if en:
                md = dict(nd)
            ok(all(d.S[outp + c] == nc[c] for c in cn), top + " control model")
            ok(all(d.S[outp + n] == md[n] for n, _ in dn), top + " data model")

def test_reset_sync():
    d = build(["reset_sync"], "reset_sync")
    d.S["rst_n"] = 0
    d.cycle()
    ok(d.S["rst_sync_n"] == 0, "reset_sync asserted")
    d.S["rst_n"] = 1
    seq = []
    for _ in range(3):
        d.cycle()
        seq.append(d.S["rst_sync_n"])
    ok(seq == [0, 1, 1], "reset_sync releases after two clocks %s" % seq)
    d.S["rst_n"] = 0
    d.settle()
    ok(d.S["rst_sync_n"] == 0, "reset_sync asynchronous assert")

def main():
    for t, args in [(test_perf, (32,)), (test_perf, (8,)), (test_clock_gate, ()), (test_pipeline_registers, ()), (test_reset_sync, ())]:
        c0, f0 = checks, failures
        t(*args)
        print("%-24s checks=%d failures=%d" % (t.__name__ + str(args), checks - c0, failures - f0))
    print("[unit models via interpreter] checks=%d failures=%d" % (checks, failures))
    print("RESULT: PASS" if failures == 0 else "RESULT: FAIL")
    sys.exit(0 if failures == 0 else 1)

main()
