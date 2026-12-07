import rtlinterp as R

def mask(w):
    return (1 << w) - 1

def to_signed(x, w):
    return x - (1 << w) if x >> (w - 1) else x

class Sig:
    def __init__(self, width, signed, adim=None):
        self.width = width
        self.signed = signed
        self.adim = adim

class Scope:
    def __init__(self, path, design):
        self.path = path
        self.design = design
        self.params = {}
        self.names = {}

    def flat(self, name):
        return self.path + name

    def declare(self, name, width, signed, adim=None):
        f = self.flat(name)
        self.names[name] = f
        self.design.sigs[f] = Sig(width, signed, adim)
        if adim is not None:
            self.design.S[f] = {}
        else:
            self.design.S[f] = 0
        return f

    def lookup(self, name):
        if name in self.params:
            return ("param", self.params[name])
        if name in self.names:
            return ("sig", self.names[name])
        if "." in name:

            for flat in (self.path + name, name):
                if flat in self.design.sigs:
                    return ("sig", flat)
        raise KeyError("undeclared identifier %s in scope '%s'" % (name, self.path))

def extend(fn, w, sg, target):
    if w >= target:
        return fn
    if sg:
        return lambda S: to_signed(fn(S), w) & mask(target)
    return fn

class Design:
    def __init__(self, mods):
        self.mods = mods
        self.sigs = {}
        self.S = {}
        self.comb = []
        self.seq = []

    def const(self, node, scope):
        fn, w, sg = self.compile(node, scope, 32)
        v = fn(self.S)
        return to_signed(v, w) if sg else v

    def info(self, node, scope):
        k = node[0]
        if k == "num":
            return (node[1] if node[1] is not None else 32, node[3])
        if k == "id":
            kind, val = scope.lookup(node[1])
            if kind == "param":
                return (val[1], val[2])
            sg = self.sigs[val]
            return (sg.width, sg.signed)
        if k == "idx":
            base = node[1]
            if base[0] == "id":
                kind, val = scope.lookup(base[1])
                if kind == "sig" and self.sigs[val].adim is not None:
                    return (self.sigs[val].width, self.sigs[val].signed)
            return (1, False)
        if k == "part":
            m = self.const(node[2], scope)
            l = self.const(node[3], scope)
            return (m - l + 1, False)
        if k == "concat":
            return (sum(self.info(p, scope)[0] for p in node[1]), False)
        if k == "rep":
            return (self.const(node[1], scope) * self.info(node[2], scope)[0], False)
        if k == "un":
            if node[1] in ("~", "-", "+"):
                return self.info(node[2], scope)
            return (1, False)
        if k == "bin":
            op = node[1]
            wl, sl = self.info(node[2], scope)
            wr, sr = self.info(node[3], scope)
            if op in ("<<", ">>", "<<<", ">>>"):
                return (wl, sl)
            if op in ("==", "!=", "===", "!==", "<", "<=", ">", ">=", "&&", "||"):
                return (1, False)
            return (max(wl, wr), sl and sr)
        if k == "tern":
            wa, sa = self.info(node[2], scope)
            wb, sb = self.info(node[3], scope)
            return (max(wa, wb), sa and sb)
        if k == "sys":
            w, _ = self.info(node[2], scope)
            return (w, node[1] == "$signed")
        raise ValueError("info: " + str(node))

    def compile(self, node, scope, ctx):
        k = node[0]
        if k == "num":
            w = node[1] if node[1] is not None else 32
            v = node[2] & mask(w)
            return (lambda S: v), w, node[3]
        if k == "id":
            kind, val = scope.lookup(node[1])
            if kind == "param":
                v = val[0] & mask(val[1])
                return (lambda S: v), val[1], val[2]
            sg = self.sigs[val]
            name = val
            return (lambda S: S[name]), sg.width, sg.signed
        if k == "idx":
            base = node[1]
            kind, val = scope.lookup(base[1])
            if kind == "param":
                ifn, _, _ = self.compile(node[2], scope, 32)
                v = val[0] & mask(val[1])
                return (lambda S: (v >> ifn(S)) & 1), 1, False
            sg = self.sigs[val]
            ifn, iw, isg = self.compile(node[2], scope, 32)
            name = val
            if sg.adim is not None:
                return (lambda S: S[name].get(ifn(S), 0)), sg.width, sg.signed
            w = sg.width
            return (lambda S: (S[name] >> ifn(S)) & 1 if ifn(S) < w else 0), 1, False
        if k == "part":
            bfn, bw, _ = self.compile(node[1], scope, 32)
            m = self.const(node[2], scope)
            l = self.const(node[3], scope)
            mk = mask(m - l + 1)
            return (lambda S: (bfn(S) >> l) & mk), m - l + 1, False
        if k == "concat":
            parts = [self.compile(p, scope, 0) for p in node[1]]
            total = sum(p[1] for p in parts)

            def fn(S):
                v = 0
                for f, w, _ in parts:
                    v = (v << w) | f(S)
                return v
            return fn, total, False
        if k == "rep":
            cnt = self.const(node[1], scope)
            f, w, _ = self.compile(node[2], scope, 0)

            def fn2(S):
                one = f(S)
                v = 0
                for _ in range(cnt):
                    v = (v << w) | one
                return v
            return fn2, cnt * w, False
        if k == "un":
            op = node[1]
            ew, es = self.info(node[2], scope)
            if op in ("~", "-", "+"):
                W = max(ctx, ew)
                f, w, sg = self.compile(node[2], scope, W)
                f = extend(f, w, sg, W)
                m = mask(W)
                if op == "~":
                    return (lambda S: ~f(S) & m), W, es
                if op == "-":
                    return (lambda S: (-f(S)) & m), W, es
                return f, W, es
            f, w, sg = self.compile(node[2], scope, 0)
            m = mask(w)
            if op == "!":
                return (lambda S: 1 if f(S) == 0 else 0), 1, False
            if op == "&":
                return (lambda S: 1 if f(S) == m else 0), 1, False
            if op == "~&":
                return (lambda S: 0 if f(S) == m else 1), 1, False
            if op == "|":
                return (lambda S: 1 if f(S) != 0 else 0), 1, False
            if op == "~|":
                return (lambda S: 0 if f(S) != 0 else 1), 1, False
            if op == "^":
                return (lambda S: bin(f(S)).count("1") & 1), 1, False
            return (lambda S: 1 - (bin(f(S)).count("1") & 1)), 1, False
        if k == "bin":
            return self.compile_bin(node, scope, ctx)
        if k == "tern":
            cf, _, _ = self.compile(node[1], scope, 0)
            wa, sa = self.info(node[2], scope)
            wb, sb = self.info(node[3], scope)
            W = max(ctx, wa, wb)
            af, aw, asg = self.compile(node[2], scope, W)
            bf, bw, bsg = self.compile(node[3], scope, W)
            sg = sa and sb
            af = extend(af, aw, sg and asg, W)
            bf = extend(bf, bw, sg and bsg, W)
            return (lambda S: af(S) if cf(S) != 0 else bf(S)), W, sg
        if k == "sys":
            f, w, _ = self.compile(node[2], scope, 0)
            return f, w, node[1] == "$signed"
        raise ValueError("compile: " + str(node))

    def compile_bin(self, node, scope, ctx):
        op = node[1]
        wl, sl = self.info(node[2], scope)
        wr, sr = self.info(node[3], scope)
        if op in ("&&", "||"):
            lf, _, _ = self.compile(node[2], scope, 0)
            rf, _, _ = self.compile(node[3], scope, 0)
            if op == "&&":
                return (lambda S: 1 if (lf(S) != 0 and rf(S) != 0) else 0), 1, False
            return (lambda S: 1 if (lf(S) != 0 or rf(S) != 0) else 0), 1, False
        if op in ("==", "!=", "===", "!==", "<", "<=", ">", ">="):
            W = max(wl, wr)
            lf, lw, ls = self.compile(node[2], scope, W)
            rf, rw, rs = self.compile(node[3], scope, W)
            sg = sl and sr
            lf = extend(lf, lw, sg and ls, W)
            rf = extend(rf, rw, sg and rs, W)
            if sg:
                a = lambda S: to_signed(lf(S), W)
                b = lambda S: to_signed(rf(S), W)
            else:
                a, b = lf, rf
            table = {
                "==": lambda S: 1 if a(S) == b(S) else 0, "===": lambda S: 1 if a(S) == b(S) else 0,
                "!=": lambda S: 1 if a(S) != b(S) else 0, "!==": lambda S: 1 if a(S) != b(S) else 0,
                "<": lambda S: 1 if a(S) < b(S) else 0, "<=": lambda S: 1 if a(S) <= b(S) else 0,
                ">": lambda S: 1 if a(S) > b(S) else 0, ">=": lambda S: 1 if a(S) >= b(S) else 0,
            }
            return table[op], 1, False
        if op in ("<<", ">>", "<<<", ">>>"):
            W = max(ctx, wl)
            lf, lw, ls = self.compile(node[2], scope, W)
            lf = extend(lf, lw, sl and ls, W)
            rf, _, _ = self.compile(node[3], scope, 0)
            m = mask(W)
            if op in ("<<", "<<<"):
                return (lambda S: (lf(S) << rf(S)) & m), W, sl
            if op == ">>" or not sl:
                return (lambda S: lf(S) >> rf(S)), W, sl
            return (lambda S: (to_signed(lf(S), W) >> rf(S)) & m), W, sl
        W = max(ctx, wl, wr)
        sg = sl and sr
        lf, lw, ls = self.compile(node[2], scope, W)
        rf, rw, rs = self.compile(node[3], scope, W)
        lf = extend(lf, lw, sg and ls, W)
        rf = extend(rf, rw, sg and rs, W)
        m = mask(W)
        ops = {
            "+": lambda S: (lf(S) + rf(S)) & m,
            "-": lambda S: (lf(S) - rf(S)) & m,
            "*": lambda S: (lf(S) * rf(S)) & m,
            "&": lambda S: lf(S) & rf(S),
            "|": lambda S: lf(S) | rf(S),
            "^": lambda S: lf(S) ^ rf(S),
            "~^": lambda S: ~(lf(S) ^ rf(S)) & m,
        }
        return ops[op], W, sg

    def lvalue(self, node, scope):
        k = node[0]
        if k == "id":
            f = scope.lookup(node[1])[1]
            return ("id", f, None, None, self.sigs[f].width)
        if k == "idx":
            f = scope.lookup(node[1][1])[1]
            ifn, _, _ = self.compile(node[2], scope, 32)
            sg = self.sigs[f]
            if sg.adim is not None:
                return ("arr", f, ifn, None, sg.width)
            return ("bit", f, ifn, None, 1)
        if k == "part" and node[1][0] == "idx":

            f = scope.lookup(node[1][1][1])[1]
            ifn, _, _ = self.compile(node[1][2], scope, 32)
            m = self.const(node[2], scope)
            l = self.const(node[3], scope)
            return ("arrpart", f, ifn, l, m - l + 1)
        if k == "part":
            f = scope.lookup(node[1][1])[1]
            m = self.const(node[2], scope)
            l = self.const(node[3], scope)
            return ("part", f, None, l, m - l + 1)
        raise ValueError("unsupported lvalue " + str(node))

    @staticmethod
    def apply(S, kind, name, idx, aux, v, w):
        if kind == "id":
            S[name] = v
        elif kind == "arr":
            S[name][idx] = v
        elif kind == "arrpart":
            m = mask(w) << aux
            S[name][idx] = (S[name].get(idx, 0) & ~m) | ((v << aux) & m)
        elif kind == "bit":
            S[name] = (S[name] & ~(1 << idx)) | ((v & 1) << idx)
        else:
            m = mask(w) << aux
            S[name] = (S[name] & ~m) | ((v << aux) & m)

    def stmt(self, node, scope):
        k = node[0]
        if k == "blk":
            subs = [self.stmt(s, scope) for s in node[1]]

            def run(S, nba):
                for s in subs:
                    s(S, nba)
            return run
        if k == "assign":
            kind, name, ifn, aux, w = self.lvalue(node[1], scope)
            rf, rw, rs = self.compile(node[2], scope, w)
            rf = extend(rf, rw, rs, w)
            m = mask(w)
            nonblocking = node[3]
            sigw = self.sigs[name].width

            def run(S, nba):
                v = rf(S) & m
                idx = ifn(S) if ifn is not None else None
                if nonblocking:
                    nba.append((kind, name, idx, aux, v, w))
                else:
                    Design.apply(S, kind, name, idx, aux, v, w)
            return run
        if k == "if":
            cf, _, _ = self.compile(node[1], scope, 0)
            tf = self.stmt(node[2], scope)
            ef = self.stmt(node[3], scope) if node[3] is not None else None

            def run(S, nba):
                if cf(S) != 0:
                    tf(S, nba)
                elif ef is not None:
                    ef(S, nba)
            return run
        if k == "case":
            sw, _ = self.info(node[2], scope)
            arms = []
            for labels, body in node[3]:
                if labels is not None:
                    for lb in labels:
                        sw = max(sw, self.info(lb, scope)[0])
            sf, selw, _ = self.compile(node[2], scope, sw)
            default = None
            for labels, body in node[3]:
                bf = self.stmt(body, scope)
                if labels is None:
                    default = bf
                else:
                    lfs = [self.compile(lb, scope, sw)[0] for lb in labels]
                    arms.append((lfs, bf))
            m = mask(sw)

            def run(S, nba):
                v = sf(S) & m
                for lfs, bf in arms:
                    for lf in lfs:
                        if (lf(S) & m) == v:
                            bf(S, nba)
                            return
                if default is not None:
                    default(S, nba)
            return run
        if k == "for":
            init = self.stmt(node[1], scope)
            cf, _, _ = self.compile(node[2], scope, 0)
            step = self.stmt(node[3], scope)
            body = self.stmt(node[4], scope)

            def run(S, nba):
                init(S, nba)
                n = 0
                while cf(S) != 0:
                    body(S, nba)
                    step(S, nba)
                    n += 1
                    if n > 100000:
                        raise RuntimeError("loop limit")
            return run
        raise ValueError("stmt: " + str(node))

    def collect(self, node, scope, reads, writes, lhs=False):
        if node is None:
            return
        k = node[0]
        if k == "num":
            return
        if k == "id":
            kind, val = scope.lookup(node[1])
            if kind == "sig":
                (writes if lhs else reads).add(val)
            return
        if k in ("idx", "part"):
            self.collect(node[1], scope, reads, writes, lhs)
            for sub in node[2:]:
                self.collect(sub, scope, reads, writes, False)
            return
        if k == "concat":
            for p in node[1]:
                self.collect(p, scope, reads, writes, lhs)
            return
        if k == "rep":
            self.collect(node[2], scope, reads, writes)
            return
        if k == "un":
            self.collect(node[2], scope, reads, writes)
            return
        if k == "bin":
            self.collect(node[2], scope, reads, writes)
            self.collect(node[3], scope, reads, writes)
            return
        if k == "tern":
            for sub in node[1:]:
                self.collect(sub, scope, reads, writes)
            return
        if k == "sys":
            self.collect(node[2], scope, reads, writes)
            return
        if k == "blk":
            for s in node[1]:
                self.collect(s, scope, reads, writes)
            return
        if k == "assign":
            self.collect(node[1], scope, reads, writes, True)
            self.collect(node[2], scope, reads, writes)
            return
        if k == "if":
            self.collect(node[1], scope, reads, writes)
            self.collect(node[2], scope, reads, writes)
            self.collect(node[3], scope, reads, writes)
            return
        if k == "case":
            self.collect(node[2], scope, reads, writes)
            for labels, body in node[3]:
                for lb in labels or []:
                    self.collect(lb, scope, reads, writes)
                self.collect(body, scope, reads, writes)
            return
        if k == "for":
            for sub in node[1:]:
                self.collect(sub, scope, reads, writes)
            return
        raise ValueError("collect: " + str(node))

    def add_continuous(self, lhs, rhs, lscope, rscope):
        kind, name, ifn, aux, w = self.lvalue(lhs, lscope)
        rf, rw, rs = self.compile(rhs, rscope, w)
        rf = extend(rf, rw, rs, w)
        m = mask(w)
        reads, writes = set(), set()
        self.collect(rhs, rscope, reads, writes)
        writes.add(name)

        def run(S):
            Design.apply(S, kind, name, ifn(S) if ifn is not None else None, aux, rf(S) & m, w)
        self.comb.append({"reads": reads, "writes": writes, "run": run, "name": name})

    def elaborate(self, mname, path, overrides, top=False):
        mod = self.mods[mname]
        scope = Scope(path, self)
        for pname, rng, expr in mod["params"]:
            if pname in overrides:
                val = overrides[pname]
            else:
                val = self.const(expr, scope)
            w, sg = 32, True
            if rng is not None:
                w = self.const(rng[0], scope) - self.const(rng[1], scope) + 1
                sg = False
            scope.params[pname] = (val, w, sg)
        for p in mod["ports"]:
            w = 1
            if p["range"] is not None:
                w = self.const(p["range"][0], scope) - self.const(p["range"][1], scope) + 1
            scope.declare(p["name"], w, p["signed"])
        self.items(mod["items"], scope, path)
        return scope

    def items(self, items, scope, prefix):
        for it in items:
            k = it[0]
            if k == "param":
                _, pname, rng, expr = it
                val = self.const(expr, scope)
                w, sg = 32, True
                if rng is not None:
                    w = self.const(rng[0], scope) - self.const(rng[1], scope) + 1
                    sg = False
                scope.params[pname] = (val, w, sg)
            elif k == "decl":
                _, kind, signed, rng, dname, adim, init = it
                w = 32 if kind == "integer" else 1
                if rng is not None:
                    w = self.const(rng[0], scope) - self.const(rng[1], scope) + 1
                ad = None
                if adim is not None:
                    ad = (self.const(adim[0], scope), self.const(adim[1], scope))
                scope.declare(dname, w, signed, ad)
                if init is not None:
                    self.add_continuous(("id", dname), init, scope, scope)
            elif k == "assign":
                self.add_continuous(it[1], it[2], scope, scope)
            elif k == "always":
                self.add_always(it[1], it[2], scope)
            elif k == "genif":
                _, cond, tl, titems, el, eitems = it
                if self.const(cond, scope) != 0:
                    self.items(titems, scope, prefix + (tl + "." if tl else ""))
                else:
                    self.items(eitems, scope, prefix + (el + "." if el else ""))
            elif k == "inst":
                self.add_instance(it, scope, prefix)
            else:
                raise ValueError(it)

    def add_always(self, sens, body, scope):
        reads, writes = set(), set()
        self.collect(body, scope, reads, writes)
        run = self.stmt(body, scope)
        edges = [s for s in sens if s[0] in ("posedge", "negedge")]
        if not edges:
            self.comb.append({"reads": reads, "writes": writes, "run": (lambda S, r=run: self._run_comb(r, S)), "name": "always"})
            return
        clk = None
        asyncs = []
        for kind, name in edges:
            flat = scope.lookup(name)[1]
            if kind == "posedge" and clk is None:
                clk = flat
            elif kind == "negedge" or clk is not None:
                asyncs.append((flat, 0 if kind == "negedge" else 1))
        self.seq.append({"clk": clk, "async": asyncs, "run": run, "writes": writes})

    @staticmethod
    def _run_comb(run, S):
        nba = []
        run(S, nba)
        for item in nba:
            Design.apply(S, *item)

    def add_instance(self, it, scope, prefix):
        _, mname, params, iname, conns = it
        ov = {}
        cmod = self.mods[mname]
        for pn, expr in params.items():
            ov[pn] = self.const(expr, scope)
        cpath = prefix + iname + "."
        child = self.elaborate(mname, cpath, ov)
        for p in cmod["ports"]:
            expr = conns.get(p["name"])
            if expr is None:
                continue
            if p["dir"] == "input":
                self.add_continuous(("id", p["name"]), expr, child, scope)
            else:
                self.add_continuous(expr, ("id", p["name"]), scope, child)

    def finalize(self):
        procs = self.comb
        n = len(procs)
        writers = {}
        for i, p in enumerate(procs):
            for w in p["writes"]:
                writers.setdefault(w, []).append(i)
        indeg = [0] * n
        succ = [set() for _ in range(n)]
        for j, p in enumerate(procs):
            for r in p["reads"]:
                for i in writers.get(r, []):
                    if i != j and j not in succ[i]:
                        succ[i].add(j)
                        indeg[j] += 1
        order = []
        ready = [i for i in range(n) if indeg[i] == 0]
        while ready:
            i = ready.pop()
            order.append(i)
            for j in succ[i]:
                indeg[j] -= 1
                if indeg[j] == 0:
                    ready.append(j)
        self.cyclic = len(order) != n
        if self.cyclic:
            rest = [i for i in range(n) if i not in set(order)]
            order.extend(rest)
        self.order = [procs[i]["run"] for i in order]
        self.async_blocks = [b for b in self.seq if b["async"]]

    def settle(self):
        for _ in range(8 if self.cyclic else 1):
            for run in self.order:
                run(self.S)
        for _ in range(8):
            fired = False
            for b in self.async_blocks:
                for flat, level in b["async"]:
                    if self.S[flat] == level:
                        nba = []
                        b["run"](self.S, nba)
                        if nba:
                            for item in nba:
                                Design.apply(self.S, *item)
                        fired = True
                        break
            if not fired:
                break
            for run in self.order:
                run(self.S)

    def cycle(self, clk="clk", before_edge=None, after_low=None, extra_clks=(), after_edge=None):
        S = self.S
        S[clk] = 0
        for x in extra_clks:
            S[x] = 0
        self.settle()
        if after_low is not None:
            after_low(self)
        prev = {b["clk"]: S[b["clk"]] for b in self.seq}
        S[clk] = 1
        for x in extra_clks:
            S[x] = 1
        self.settle()
        if before_edge is not None:
            before_edge(self)
        nba = []
        for b in self.seq:
            if prev[b["clk"]] == 0 and S[b["clk"]] == 1:
                b["run"](S, nba)
        for item in nba:
            Design.apply(S, *item)
        self.settle()
        if after_edge is not None:
            after_edge(self)

def build(paths, top, include_dirs, defines=None, overrides=None):
    pp = R.Preprocessor(include_dirs, defines or {"SYNTHESIS": "1"})
    mods = {}
    for p in paths:
        mods.update(R.Parser(R.tokenize(pp.run(p))).parse_file())
    d = Design(mods)
    d.elaborate(top, "", overrides or {}, top=True)
    d.finalize()
    return d
