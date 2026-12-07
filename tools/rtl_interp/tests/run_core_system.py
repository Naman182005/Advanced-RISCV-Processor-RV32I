import sys, os, random, glob
sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))
import sim

HERE = os.path.dirname(__file__)
RTL = os.path.abspath(os.path.join(HERE, "..", "..", "..", "rtl"))
M32 = 0xFFFFFFFF
NOP = 0x13

checks = 0
failures = 0
pname = ""
cyc_now = 0

def fail(msg):
    global failures
    failures += 1
    if failures <= 40:
        print("FAIL [%s] cycle=%d %s" % (pname, cyc_now, msg))

def chk(cond, msg):
    global checks
    checks += 1
    if not cond:
        fail(msg)

def chkv(msg, got, want):
    global checks
    checks += 1
    if got != want:
        fail("%s expected=%x got=%x" % (msg, want, got))

def sgn(x):
    return x - (1 << 32) if x >> 31 else x

def sx(v, bits):
    return v - (1 << bits) if v >> (bits - 1) else v

def enc_r(f7, rs2, rs1, f3, rd, op):
    return (f7 << 25) | (rs2 << 20) | (rs1 << 15) | (f3 << 12) | (rd << 7) | op

def enc_i(imm, rs1, f3, rd, op):
    return ((imm & 0xFFF) << 20) | (rs1 << 15) | (f3 << 12) | (rd << 7) | op

def enc_s(imm, rs2, rs1, f3, op):
    imm &= 0xFFF
    return ((imm >> 5) << 25) | (rs2 << 20) | (rs1 << 15) | (f3 << 12) | ((imm & 31) << 7) | op

def enc_b(imm, rs2, rs1, f3, op):
    imm &= 0x1FFF
    return (((imm >> 12) & 1) << 31) | (((imm >> 5) & 63) << 25) | (rs2 << 20) | (rs1 << 15) | (f3 << 12) | (((imm >> 1) & 15) << 8) | (((imm >> 11) & 1) << 7) | op

def enc_j(imm, rd, op):
    imm &= 0x1FFFFF
    return (((imm >> 20) & 1) << 31) | (((imm >> 1) & 1023) << 21) | (((imm >> 11) & 1) << 20) | (((imm >> 12) & 255) << 12) | (rd << 7) | op

class A:
    addi = staticmethod(lambda rd, rs1, imm: enc_i(imm, rs1, 0, rd, 0x13))
    slti = staticmethod(lambda rd, rs1, imm: enc_i(imm, rs1, 2, rd, 0x13))
    sltiu = staticmethod(lambda rd, rs1, imm: enc_i(imm, rs1, 3, rd, 0x13))
    xori = staticmethod(lambda rd, rs1, imm: enc_i(imm, rs1, 4, rd, 0x13))
    ori = staticmethod(lambda rd, rs1, imm: enc_i(imm, rs1, 6, rd, 0x13))
    andi = staticmethod(lambda rd, rs1, imm: enc_i(imm, rs1, 7, rd, 0x13))
    slli = staticmethod(lambda rd, rs1, sh: enc_i(sh, rs1, 1, rd, 0x13))
    srli = staticmethod(lambda rd, rs1, sh: enc_i(sh, rs1, 5, rd, 0x13))
    srai = staticmethod(lambda rd, rs1, sh: enc_i(0x400 | sh, rs1, 5, rd, 0x13))
    add = staticmethod(lambda rd, a, b: enc_r(0, b, a, 0, rd, 0x33))
    sub = staticmethod(lambda rd, a, b: enc_r(0x20, b, a, 0, rd, 0x33))
    sll = staticmethod(lambda rd, a, b: enc_r(0, b, a, 1, rd, 0x33))
    slt = staticmethod(lambda rd, a, b: enc_r(0, b, a, 2, rd, 0x33))
    sltu = staticmethod(lambda rd, a, b: enc_r(0, b, a, 3, rd, 0x33))
    xor = staticmethod(lambda rd, a, b: enc_r(0, b, a, 4, rd, 0x33))
    srl = staticmethod(lambda rd, a, b: enc_r(0, b, a, 5, rd, 0x33))
    sra = staticmethod(lambda rd, a, b: enc_r(0x20, b, a, 5, rd, 0x33))
    or_ = staticmethod(lambda rd, a, b: enc_r(0, b, a, 6, rd, 0x33))
    and_ = staticmethod(lambda rd, a, b: enc_r(0, b, a, 7, rd, 0x33))
    lui = staticmethod(lambda rd, imm20: ((imm20 & 0xFFFFF) << 12) | (rd << 7) | 0x37)
    auipc = staticmethod(lambda rd, imm20: ((imm20 & 0xFFFFF) << 12) | (rd << 7) | 0x17)
    lw = staticmethod(lambda rd, rs1, imm: enc_i(imm, rs1, 2, rd, 0x03))
    sw = staticmethod(lambda rs2, rs1, imm: enc_s(imm, rs2, rs1, 2, 0x23))
    beq = staticmethod(lambda a, b, imm: enc_b(imm, b, a, 0, 0x63))
    bne = staticmethod(lambda a, b, imm: enc_b(imm, b, a, 1, 0x63))
    blt = staticmethod(lambda a, b, imm: enc_b(imm, b, a, 4, 0x63))
    bge = staticmethod(lambda a, b, imm: enc_b(imm, b, a, 5, 0x63))
    bltu = staticmethod(lambda a, b, imm: enc_b(imm, b, a, 6, 0x63))
    bgeu = staticmethod(lambda a, b, imm: enc_b(imm, b, a, 7, 0x63))
    jal = staticmethod(lambda rd, imm: enc_j(imm, rd, 0x6F))
    jalr = staticmethod(lambda rd, rs1, imm: enc_i(imm, rs1, 0, rd, 0x67))
    sadd = staticmethod(lambda rd, a, b: enc_r(0, b, a, 0, rd, 0x0B))
    cpop = staticmethod(lambda rd, a: enc_r(0, 0, a, 1, rd, 0x0B))
    nop = staticmethod(lambda: NOP)
    illegal = staticmethod(lambda: 0xFFFFFFFF)

def m_sadd(x, y):
    t = sgn(x) + sgn(y)
    return 0x7FFFFFFF if t > 0x7FFFFFFF else (0x80000000 if t < -0x80000000 else t & M32)

def iss(prog):
    xr = [0] * 32
    mem = {}
    tr = []
    pc = 0
    while pc // 4 < len(prog) and len(tr) < 1024:
        ins = prog[pc // 4]
        op, rd, f3 = ins & 0x7F, (ins >> 7) & 31, (ins >> 12) & 7
        r1, r2, f7 = (ins >> 15) & 31, (ins >> 20) & 31, ins >> 25
        va, vb = xr[r1], xr[r2]
        imm_i = sx(ins >> 20, 12) & M32
        imm_s = sx(((ins >> 25) << 5) | ((ins >> 7) & 31), 12) & M32
        imm_b = sx((((ins >> 31) & 1) << 12) | (((ins >> 7) & 1) << 11) | (((ins >> 25) & 63) << 5) | (((ins >> 8) & 15) << 1), 13) & M32
        imm_u = ins & 0xFFFFF000
        imm_j = sx((((ins >> 31) & 1) << 20) | (((ins >> 12) & 255) << 12) | (((ins >> 20) & 1) << 11) | (((ins >> 21) & 1023) << 1), 21) & M32
        npc = (pc + 4) & M32
        wr = False
        wv = 0
        ill = False
        ld = st = u1 = u2 = red = False
        saddr = sdata = 0
        if op == 0x33:
            wr = u1 = u2 = True
            if f3 == 0 and f7 == 0: wv = (va + vb) & M32
            elif f3 == 0 and f7 == 0x20: wv = (va - vb) & M32
            elif f3 == 1 and f7 == 0: wv = (va << (vb & 31)) & M32
            elif f3 == 2 and f7 == 0: wv = int(sgn(va) < sgn(vb))
            elif f3 == 3 and f7 == 0: wv = int(va < vb)
            elif f3 == 4 and f7 == 0: wv = va ^ vb
            elif f3 == 5 and f7 == 0: wv = va >> (vb & 31)
            elif f3 == 5 and f7 == 0x20: wv = (sgn(va) >> (vb & 31)) & M32
            elif f3 == 6 and f7 == 0: wv = va | vb
            elif f3 == 7 and f7 == 0: wv = va & vb
            else: ill = True
        elif op == 0x13:
            wr = u1 = True
            sh = r2
            if f3 == 0: wv = (va + imm_i) & M32
            elif f3 == 2: wv = int(sgn(va) < sgn(imm_i))
            elif f3 == 3: wv = int(va < imm_i)
            elif f3 == 4: wv = va ^ imm_i
            elif f3 == 6: wv = va | imm_i
            elif f3 == 7: wv = va & imm_i
            elif f3 == 1 and f7 == 0: wv = (va << sh) & M32
            elif f3 == 5 and f7 == 0: wv = va >> sh
            elif f3 == 5 and f7 == 0x20: wv = (sgn(va) >> sh) & M32
            else: ill = True
        elif op == 0x37:
            wr = True; wv = imm_u
        elif op == 0x17:
            wr = True; wv = (pc + imm_u) & M32
        elif op == 0x03:
            wr = u1 = ld = True
            if f3 != 2: ill = True
            else: wv = mem.get(((va + imm_i) & M32) >> 2, 0)
        elif op == 0x23:
            u1 = u2 = st = True
            if f3 != 2: ill = True
            else:
                ea = (va + imm_s) & M32
                saddr, sdata = ea, vb
                mem[ea >> 2] = vb
        elif op == 0x63:
            u1 = u2 = True
            c = {0: va == vb, 1: va != vb, 4: sgn(va) < sgn(vb), 5: sgn(va) >= sgn(vb), 6: va < vb, 7: va >= vb}.get(f3)
            if c is None: ill = True
            elif c:
                npc = (pc + imm_b) & M32; red = True
        elif op == 0x6F:
            wr = True; wv = (pc + 4) & M32; npc = (pc + imm_j) & M32; red = True
        elif op == 0x67:
            wr = u1 = True; wv = (pc + 4) & M32
            npc = ((va + imm_i) & M32) & ~1; red = True
            if f3 != 0: ill = True
        elif op == 0x0B:
            wr = u1 = True
            if f3 == 0 and f7 == 0:
                u2 = True; wv = m_sadd(va, vb)
            elif f3 == 1 and f7 == 0 and r2 == 0:
                wv = bin(va).count("1")
            else: ill = True
        else:
            ill = True
        if ill:
            wr = ld = u1 = u2 = red = False
            npc = (pc + 4) & M32
        tr.append(dict(pc=pc, ins=ins, ill=ill, wr=wr and rd != 0, rd=rd, wv=wv, ld=ld, st=st, saddr=saddr,
                       sdata=sdata, u1=u1, u2=u2, r1=r1, r2=r2, red=red))
        if wr and not ill and rd != 0:
            xr[rd] = wv
        pc = npc
    return tr, xr, mem

def oracle(tr):
    f = 1
    stalls = redirects = illegal = 0
    for i, t in enumerate(tr):
        stl = 0
        if i > 0:
            p = tr[i - 1]
            if p["ld"] and not p["ill"] and p["rd"] != 0 and ((t["u1"] and t["r1"] == p["rd"]) or (t["u2"] and t["r2"] == p["rd"])):
                stl = 1
        t["stl"] = stl
        t["wcyc"] = f + 4 + stl
        stalls += stl
        illegal += int(t["ill"])
        if t["red"]:
            redirects += 1
            f += 3 + stl
        else:
            f += 1 + stl
    return stalls, redirects, illegal, (tr[-1]["wcyc"] if tr else 0)

class Machine:
    def __init__(self, low_power, files):
        self.d = sim.build(files, "riscv_core", [RTL], {"SYNTHESIS": "1"}, {"LOW_POWER": low_power})
        self.imem = {}
        self.dmem = {}
        self.low_power = low_power
        self.d.S["rst_n"] = 0
        self.regs = self.d.S["u_regfile.regs"]

    def load(self, prog):
        self.imem = {i: w for i, w in enumerate(prog)}
        self.dmem = {}
        self.regs.clear()

    def feed(self, d):
        S = d.S
        a = S["imem_addr"]
        S["imem_rdata"] = self.imem.get(a >> 2, NOP) if (a >> 2) < 1024 else NOP
        da = S["dmem_addr"]
        S["dmem_rdata"] = self.dmem.get(da >> 2, 0) if (S["dmem_re"] and (da >> 2) < 1024) else 0
        d.settle()

    def edge(self, d):
        S = d.S
        da = S["dmem_addr"]
        if S["dmem_we"] and (da >> 2) < 1024:
            self.dmem[da >> 2] = S["dmem_wdata"]

    def step(self, observer):
        def after_low(d):
            self.feed(d)
            observer(self, d)
        self.d.cycle(before_edge=self.edge, after_low=after_low)

OUT_NAMES = ["imem_addr", "retire", "illegal_instr", "commit_reg_write", "dmem_we", "dmem_re",
             "perf_cycles", "perf_instret", "perf_load_use_stalls", "perf_redirects", "perf_illegal"]

def run_program(name, prog, machines):
    global pname, cyc_now
    pname = name
    tr, xr, mem = iss(prog)
    stalls, redirects, illegal, last = oracle(tr)
    stores = [t for t in tr if t["st"]]
    for m in machines:
        m.load(prog)
        m.d.S["rst_n"] = 0
    for _ in range(3):
        for m in machines:
            m.step(lambda mm, d: None)
    for m in machines:
        m.d.S["rst_n"] = 1
    st = [dict(cyc=0, ev=0, ret_obs=0, ill_obs=0, sk=0, stall_obs=0, red_obs=0, ret_all=0, ill_all=0,
               final=-1, snap_stall=0, snap_red=0) for _ in machines]
    limit = last + 60
    done = [False] * len(machines)
    mid_outputs = [None] * len(machines)

    def make_obs(idx):
        s = st[idx]

        def obs(m, d):
            global cyc_now
            S = d.S
            if S["rst_sync_n"] != 1:
                mid_outputs[idx] = None
                return
            cyc_cfg = "lp%d" % m.low_power
            chkv(cyc_cfg + " perf cycles", S["perf_cycles"], s["cyc"])
            chkv(cyc_cfg + " perf instret", S["perf_instret"], s["ret_all"])
            chkv(cyc_cfg + " perf stalls", S["perf_load_use_stalls"], s["stall_obs"])
            chkv(cyc_cfg + " perf redirects", S["perf_redirects"], s["red_obs"])
            chkv(cyc_cfg + " perf illegal", S["perf_illegal"], s["ill_all"])
            s["cyc"] += 1
            cyc_now = s["cyc"]
            if S["retire"]: s["ret_all"] += 1
            if S["illegal_instr"]: s["ill_all"] += 1
            if S["load_use_stall"]: s["stall_obs"] += 1
            if S["redirect_taken"]: s["red_obs"] += 1
            chk(not (S["load_use_stall"] and S["redirect_taken"]), cyc_cfg + " stall+redirect exclusive")
            chk(S["imem_addr"] & 3 == 0, cyc_cfg + " fetch aligned")
            chk(not (S["retire"] and S["illegal_instr"]), cyc_cfg + " retire/illegal exclusive")
            if S["retire"] or S["illegal_instr"]:
                ev = s["ev"]
                if ev < len(tr):
                    t = tr[ev]
                    chk(bool(S["illegal_instr"]) == t["ill"], cyc_cfg + " illegal flag ev%d" % ev)
                    chk(bool(S["retire"]) == (not t["ill"]), cyc_cfg + " retire flag ev%d" % ev)
                    chkv(cyc_cfg + " retire cycle ev%d" % ev, s["cyc"], t["wcyc"])
                    chk(bool(S["commit_reg_write"]) == t["wr"], cyc_cfg + " commit_reg_write ev%d" % ev)
                    if t["wr"] and S["commit_reg_write"]:
                        chkv(cyc_cfg + " commit_rd ev%d" % ev, S["commit_rd"], t["rd"])
                        chkv(cyc_cfg + " commit_wdata ev%d" % ev, S["commit_wdata"], t["wv"])
                    if S["retire"]: s["ret_obs"] += 1
                    if S["illegal_instr"]: s["ill_obs"] += 1
                else:
                    chk(not S["illegal_instr"], cyc_cfg + " no illegal in padding")
                    chk(not S["commit_reg_write"], cyc_cfg + " no write in padding")
                s["ev"] += 1
            if S["dmem_we"]:
                chk(S["dmem_be"] == 15, cyc_cfg + " byte enable")
                if s["sk"] < len(stores):
                    t = stores[s["sk"]]
                    chkv(cyc_cfg + " store addr", S["dmem_addr"], t["saddr"])
                    chkv(cyc_cfg + " store data", S["dmem_wdata"], t["sdata"])
                    chkv(cyc_cfg + " store cycle", s["cyc"], t["wcyc"] - 1)
                else:
                    fail(cyc_cfg + " unexpected store")
                s["sk"] += 1
            if s["final"] >= 0:
                for r in range(1, 32):
                    chkv(cyc_cfg + " register x%d" % r, m.regs.get(r, 0), xr[r])
                for w in range(128):
                    chkv(cyc_cfg + " memory word %d" % w, m.dmem.get(w, 0), mem.get(w, 0))
                if s["cyc"] >= s["final"] + 14:
                    done[idx] = True
            elif s["ev"] >= len(tr):
                s["final"] = s["cyc"]
                s["snap_stall"] = s["stall_obs"]
                s["snap_red"] = s["red_obs"]
            if s["cyc"] > limit and not done[idx]:
                fail(cyc_cfg + " timeout before final retire")
                done[idx] = True
            mid_outputs[idx] = tuple(S[n] for n in OUT_NAMES) + ((S["commit_rd"], S["commit_wdata"]) if S["commit_reg_write"] else ()) + ((S["dmem_addr"], S["dmem_wdata"]) if S["dmem_we"] else ())
        return obs

    observers = [make_obs(i) for i in range(len(machines))]
    guard = 0
    while not all(done):
        for i, m in enumerate(machines):
            if not done[i]:
                m.step(observers[i])
        if len(machines) == 2 and mid_outputs[0] is not None and mid_outputs[1] is not None:
            chk(mid_outputs[0] == mid_outputs[1], "lockstep mismatch baseline=%s low_power=%s" % (mid_outputs[0], mid_outputs[1]))
        guard += 1
        if guard > limit + 100:
            fail("guard limit")
            break
    for i, m in enumerate(machines):
        s = st[i]
        tag = "lp%d" % m.low_power
        chkv(tag + " retire count", s["ret_obs"], len(tr) - illegal)
        chkv(tag + " illegal count", s["ill_obs"], illegal)
        chkv(tag + " store count", s["sk"], len(stores))
        chkv(tag + " stalls", s["snap_stall"], stalls)
        chkv(tag + " redirects", s["snap_red"], redirects)
        chkv(tag + " stalls after drain", s["stall_obs"], stalls)
        chkv(tag + " redirects after drain", s["red_obs"], redirects)
        chkv(tag + " final retire cycle", s["final"], last)
    return len(tr), last, stalls, redirects, tr, xr, mem

def directed():
    P = []
    a = A
    P.append(("reference program", [a.addi(1,0,5), a.addi(2,1,3), a.add(3,1,2), a.sw(3,0,0), a.lw(4,0,0), a.addi(5,4,1), a.addi(6,0,14), a.beq(5,6,12), a.addi(7,0,99), a.addi(7,0,98), a.addi(8,0,1)]))
    P.append(("single instruction", [a.addi(1,0,42)]))
    P.append(("alu ops", [a.addi(1,0,-7), a.addi(2,0,12), a.addi(3,0,3), a.nop(), a.nop(), a.nop(), a.add(4,1,2), a.sub(5,1,2), a.sll(6,2,3), a.srl(7,1,3), a.sra(8,1,3), a.slt(9,1,2), a.sltu(10,1,2), a.xor(11,1,2), a.or_(12,1,2), a.and_(13,1,2), a.slti(14,1,0), a.sltiu(15,1,1), a.xori(16,1,255), a.ori(17,2,240), a.andi(18,1,15), a.slli(19,2,4), a.srli(20,1,4), a.srai(21,1,4), a.lui(22,0x12345), a.auipc(23,1)]))
    P.append(("forward ex/mem", [a.addi(1,0,1), a.add(2,1,1), a.add(3,2,1), a.add(4,3,2), a.sub(5,4,3)]))
    P.append(("forward mem/wb", [a.addi(1,0,9), a.addi(2,0,4), a.add(3,1,2), a.nop(), a.add(4,3,1), a.sub(5,4,3)]))
    P.append(("load use variants", [a.addi(1,0,77), a.sw(1,0,8), a.lw(2,0,8), a.add(3,2,1), a.lw(4,0,8), a.add(5,1,4), a.lw(6,0,8), a.sw(6,0,12), a.lw(7,0,12), a.nop(), a.add(8,7,7)]))
    P.append(("load use branch", [a.addi(1,0,5), a.sw(1,0,0), a.lw(2,0,0), a.beq(2,1,8), a.addi(3,0,1), a.addi(4,0,2), a.addi(5,0,3)]))
    bt = [a.addi(1,0,-1), a.addi(2,0,1)]
    for f in (a.beq, a.bne, a.blt, a.bge, a.bltu, a.bgeu):
        bt += [f(1,2,8), a.addi(3,3,1), f(2,1,8) if f not in (a.beq, a.bne) else f(1,1,8), a.addi(3,3,1)]
    P.append(("branch types", bt))
    P.append(("jumps", [a.jal(1,8), a.addi(9,0,99), a.jal(2,4), a.addi(4,0,24), a.jalr(5,4,0), a.addi(6,0,66), a.addi(7,0,7), a.addi(4,0,40), a.jalr(8,4,1), a.addi(11,0,55), a.addi(10,0,10)]))
    P.append(("back to back redirects", [a.addi(1,0,1), a.beq(1,1,8), a.addi(2,0,1), a.beq(1,1,8), a.addi(3,0,1), a.jal(0,8), a.addi(4,0,1), a.addi(5,0,5)]))
    P.append(("x0 handling", [a.addi(0,0,5), a.add(1,0,0), a.addi(2,0,3), a.add(3,0,2), a.lw(0,0,0), a.add(4,0,2)]))
    P.append(("custom ops", [a.lui(1,0x80000), a.addi(2,0,-1), a.sadd(3,1,2), a.addi(4,0,1), a.lui(5,0x80000), a.addi(5,5,-1), a.sadd(6,5,4), a.cpop(7,6), a.cpop(8,1), a.sw(6,0,0), a.lw(9,0,0), a.cpop(10,9), a.sadd(11,9,9)]))
    P.append(("illegal instructions", [a.addi(1,0,1), a.illegal(), a.addi(2,1,1), a.illegal(), a.illegal(), enc_i(0,0,0,1,0x03), a.addi(3,2,1)]))
    P.append(("loads and stores", [a.addi(1,0,11), a.addi(2,0,22), a.sw(1,0,0), a.sw(2,0,4), a.lw(3,0,0), a.lw(4,0,4), a.sw(3,0,8), a.lw(5,0,8), a.add(6,4,5), a.sw(6,0,0), a.lw(7,0,0), a.lw(8,0,0), a.add(9,7,8)]))
    P.append(("two nops", [a.nop(), a.nop()]))
    return P

def random_program(rng, n):
    a = A
    prog = []
    for i in range(n):
        ra = 1 + rng.randrange(6)
        rb, rc = rng.randrange(7), rng.randrange(7)
        imm = rng.getrandbits(12)
        skip = min(1 + rng.randrange(3), n - i)
        sel = rng.randrange(40)
        w = [lambda: a.addi(ra, rb, imm), lambda: a.addi(ra, rb, imm), lambda: a.add(ra, rb, rc), lambda: a.sub(ra, rb, rc),
             lambda: a.xor(ra, rb, rc), lambda: a.or_(ra, rb, rc), lambda: a.and_(ra, rb, rc), lambda: a.sll(ra, rb, rc),
             lambda: a.srl(ra, rb, rc), lambda: a.sra(ra, rb, rc), lambda: a.slt(ra, rb, rc), lambda: a.sltu(ra, rb, rc),
             lambda: a.slli(ra, rb, imm & 31), lambda: a.srli(ra, rb, imm & 31), lambda: a.srai(ra, rb, imm & 31),
             lambda: a.lui(ra, rng.getrandbits(20)), lambda: a.auipc(ra, rng.getrandbits(20)), lambda: a.sadd(ra, rb, rc),
             lambda: a.sadd(ra, rb, rc), lambda: a.cpop(ra, rb), lambda: a.cpop(ra, rb),
             lambda: a.lw(ra, 0, (imm & 15) * 4), lambda: a.lw(ra, 0, (imm & 15) * 4), lambda: a.lw(ra, 0, (imm & 15) * 4),
             lambda: a.sw(rb, 0, (imm & 15) * 4), lambda: a.sw(rb, 0, (imm & 15) * 4),
             lambda: a.beq(rb, rc, skip * 4), lambda: a.bne(rb, rc, skip * 4), lambda: a.blt(rb, rc, skip * 4),
             lambda: a.bge(rb, rc, skip * 4), lambda: a.bltu(rb, rc, skip * 4), lambda: a.bgeu(rb, rc, skip * 4),
             lambda: a.jal(ra if rng.getrandbits(1) else 0, skip * 4), lambda: a.slti(ra, rb, imm),
             lambda: a.sltiu(ra, rb, imm), lambda: a.xori(ra, rb, imm), lambda: a.ori(ra, rb, imm),
             lambda: a.andi(ra, rb, imm), lambda: a.addi(ra, 0, imm & 255), lambda: a.illegal()][sel]
        prog.append(w())
    return prog

def main():
    nrand = int(sys.argv[1]) if len(sys.argv) > 1 else 120
    mode = sys.argv[2] if len(sys.argv) > 2 else "both"
    files = sorted(glob.glob(os.path.join(RTL, "*.v")))
    cfgs = {"both": (0, 1), "base": (0,), "lp": (1,)}[mode]
    machines = [Machine(c, files) for c in cfgs]
    tot_instr = tot_cycles = 0
    progs = directed()
    rng = random.Random(0xC0DE)
    for name, p in progs:
        n, last, stl, red, *_ = run_program(name, p, machines)
        print("PERF %s: instructions=%d cycles=%d cpi_x1000=%d load_use_stalls=%d redirects=%d" % (name, n, last, last * 1000 // n, stl, red))
    agg = [0, 0, 0, 0]
    for k in range(nrand):
        n, last, stl, red, *_ = run_program("random%d" % k, random_program(rng, 48), machines)
        agg = [agg[0] + n, agg[1] + last, agg[2] + stl, agg[3] + red]
    if nrand:
        print("PERF random programs: instructions=%d cycles=%d cpi_x1000=%d load_use_stalls=%d redirects=%d" % (agg[0], agg[1], agg[1] * 1000 // agg[0], agg[2], agg[3]))
    print("[core system via interpreter] configs=%s programs=%d checks=%d failures=%d" % (list(cfgs), len(progs) + nrand, checks, failures))
    print("RESULT: PASS" if failures == 0 else "RESULT: FAIL")
    sys.exit(0 if failures == 0 else 1)

main()
