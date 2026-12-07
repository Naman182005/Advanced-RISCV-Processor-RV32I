import sys, os, random
sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))
spec_path = os.path.join(os.path.dirname(__file__), "run_core_system.py")
saved_argv = sys.argv
sys.argv = [sys.argv[0], "0", "base"]
core = type(sys)("core_system")
core.__dict__["__file__"] = spec_path
exec(compile(open(spec_path).read().replace("\nmain()\n", "\n"), spec_path, "exec"), core.__dict__)
sys.argv = saved_argv

PROGRAMS = int(sys.argv[1]) if len(sys.argv) > 1 else 24
LENGTH = 96

TOGGLE_NETS = {
    "alu operand toggles": ["alu_a_iso", "alu_b_iso"],
    "custom operand toggles": ["custom_a_iso", "custom_b_iso"],
    "branch operand toggles": ["branch_a_iso", "branch_b_iso"],
    "id_ex data toggles": ["id_ex_pc", "id_ex_rs1_data", "id_ex_rs2_data", "id_ex_imm"],
    "ex_mem result toggles": ["ex_mem_result"],
}
CLOCK_NETS = {"regfile clock edges": "clk_regfile", "id_ex data clock edges": "clk_id_ex_data"}

def popcount(x):
    return bin(x).count("1")

def main():
    files = sorted(core.glob.glob(os.path.join(core.RTL, "*.v")))
    machines = [core.Machine(0, files), core.Machine(1, files)]
    tog = [{k: 0 for k in TOGGLE_NETS} for _ in machines]
    edges = [{k: 0 for k in CLOCK_NETS} for _ in machines]
    ref_edges = 0
    rng = random.Random(0x10E7)
    mismatches = 0
    for p in range(PROGRAMS):
        prog = core_random(rng, LENGTH)
        for m in machines:
            m.load(prog)
            m.d.S["rst_n"] = 0
        for _ in range(3):
            for m in machines:
                m.step(lambda mm, d: None)
        for m in machines:
            m.d.S["rst_n"] = 1
        prev = [None, None]
        for c in range(3 * LENGTH):
            outs = []
            for i, m in enumerate(machines):
                def obs(mm, d, i=i):
                    S = d.S
                    if S["rst_sync_n"] != 1:
                        return
                    cur = {n: S[n] for nets in TOGGLE_NETS.values() for n in nets}
                    if prev[i] is not None:
                        for k, nets in TOGGLE_NETS.items():
                            tog[i][k] += sum(popcount(prev[i][n] ^ cur[n]) for n in nets)
                    prev[i] = cur
                    outs.append((i, S["retire"], S["commit_wdata"] if S["commit_reg_write"] else None))

                def after_edge(d, i=i):
                    if d.S["rst_sync_n"] == 1:
                        for k, n in CLOCK_NETS.items():
                            edges[i][k] += d.S[n]
                m.d.cycle(before_edge=m.edge, after_low=lambda d, m=m, obs=obs: (m.feed(d), obs(m, d)), after_edge=after_edge)
            if len(outs) == 2 and outs[0][1:] != outs[1][1:]:
                mismatches += 1
            if outs:
                ref_edges += 1
        for r in range(1, 32):
            if machines[0].regs.get(r, 0) != machines[1].regs.get(r, 0):
                mismatches += 1
        prev = [None, None]
    for k in list(TOGGLE_NETS) + list(CLOCK_NETS):
        if k in TOGGLE_NETS:
            b, l = tog[0][k], tog[1][k]
        else:
            b, l = edges[0][k], edges[1][k]
        permille = ((b - l) * 1000) // b if b else 0
        print("ACTIVITY %s baseline=%d low_power=%d reduction_permille=%d" % (k, b, l, permille))
    print("ACTIVITY reference clock edges=%d" % ref_edges)
    print("[activity comparison via interpreter] programs=%d lockstep_mismatches=%d" % (PROGRAMS, mismatches))
    print("RESULT: PASS" if mismatches == 0 and edges[1]["regfile clock edges"] <= edges[0]["regfile clock edges"] else "RESULT: FAIL")

def core_random(rng, n):
    return core.random_program(rng, n)

main()
