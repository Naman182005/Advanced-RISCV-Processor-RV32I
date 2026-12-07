import heapq
import os
import re
import sys

import rtlinterp as R
import sim

KEYWORDS = set("""always and assign automatic begin buf bit break byte case casex casez cell
chandle class config const continue cover deassign default defparam design disable dist do
edge else end endcase endfunction endgenerate endmodule endtask enum event expect export
extends extern final for force foreach forever fork function generate genvar global if iff
ifnone import incdir include initial inout input inside instance int integer interface
join large liblist library local localparam logic longint macromodule matches medium
modport module nand negedge new nmos nor not null or output package packed parameter pmos
posedge primitive priority program property protected pull0 pull1 pulldown pullup rand
randc randcase real realtime ref reg release repeat restrict return scalared sequence
shortint shortreal signed small solve specify specparam static string strong struct super
supply0 supply1 table tagged task this throughout time tran tri tri0 tri1 type typedef
union unique unsigned use uwire var vectored virtual void wait wand weak while wire with
within wor xnor xor before after assert assume""".split())

def strip_comments(text):
    return re.sub(r'("(?:\\.|[^"\\\n])*")|//[^\n]*|/\*.*?\*/',
                  lambda m: m.group(1) or " ", text, flags=re.S)

class Preproc(R.Preprocessor):

    def process(self, text):
        text = strip_comments(text).replace("\\\n", " ")
        lines, out = text.split("\n"), []
        for line in lines:
            m = re.match(r"\s*`define\s+(\w+)\(([^)]*)\)\s*(.*)", line)
            if m:
                if not hasattr(self, "macros"):
                    self.macros = {}
                self.macros[m.group(1)] = ([a.strip() for a in m.group(2).split(",")], m.group(3))
                continue
            out.append(line)
        return R.Preprocessor.process(self, "\n".join(out))

    def expand(self, line):
        macros = getattr(self, "macros", {})
        parts = re.split(r'("(?:\\.|[^"\\])*")', line)
        res = []
        for p in parts:
            if p.startswith('"'):
                res.append(p)
                continue
            while True:
                m = re.search(r"`(\w+)\(", p)
                if not m or m.group(1) not in macros:
                    break
                depth, i, args, cur = 1, m.end(), [], ""
                while depth:
                    ch = p[i]
                    if ch == "(":
                        depth += 1
                    elif ch == ")":
                        depth -= 1
                        if not depth:
                            break
                    if ch == "," and depth == 1:
                        args.append(cur)
                        cur = ""
                    else:
                        cur += ch
                    i += 1
                args.append(cur)
                formals, body = macros[m.group(1)]
                for f, a in zip(formals, args):
                    body = re.sub(r"\b%s\b" % re.escape(f), a.strip(), body)
                p = p[:m.start()] + body + p[i + 1:]
            res.append(R.Preprocessor.expand(self, p))
        return "".join(res)

WILD = r"(\d+'[bB][01_]*\?[01_?]*)"

def tokenize(text):
    toks = []
    for piece in re.split(r'("(?:\\.|[^"\\])*"|\d+\'[bB][01_]*\?[01_?]*|1\'b[xX])', text):
        if piece.startswith('"'):
            toks.append(("str", piece[1:-1]))
        elif piece in ("1'bx", "1'bX"):
            toks.append(("xlit", None))
        elif "?" in piece and re.fullmatch(WILD, piece):
            width, digits = piece.split("'")
            digits = digits[1:].replace("_", "")
            value = int(digits.replace("?", "0"), 2)
            care = int("".join("0" if c == "?" else "1" for c in digits), 2)
            toks.append(("wild", (int(width), value, care)))
        else:
            toks.extend(R.tokenize(piece))
    return toks

class TbParser(R.Parser):
    def name(self):
        n = self.expect("id")[1]
        if n in KEYWORDS:
            raise SyntaxError("reserved word used as identifier: " + n)
        return n

    def parse_module(self):
        self.expect("id", "module")
        mod = {"name": self.name(), "params": [], "ports": [], "items": []}
        if self.accept("op", "#"):
            self.expect("op", "(")
            while True:
                self.expect("id", "parameter")
                rng = self.parse_range() if self.at("op", "[") else None
                pname = self.name()
                self.expect("op", "=")
                mod["params"].append((pname, rng, self.parse_expr()))
                if not self.accept("op", ","):
                    break
            self.expect("op", ")")
        if self.accept("op", "("):
            while not self.at("op", ")"):
                direction = self.expect("id")[1]
                kind = "wire"
                if self.at("id") and self.peek()[1] in ("wire", "reg"):
                    kind = self.next()[1]
                signed = bool(self.accept("id", "signed"))
                rng = self.parse_range() if self.at("op", "[") else None
                mod["ports"].append({"dir": direction, "kind": kind, "signed": signed,
                                     "range": rng, "name": self.name()})
                self.accept("op", ",")
            self.expect("op", ")")
        self.expect("op", ";")
        mod["items"] = self.parse_items("endmodule")
        self.expect("id", "endmodule")
        return mod

    def parse_decl(self):
        kind = self.next()[1]
        signed = bool(self.accept("id", "signed"))
        rng = self.parse_range() if self.at("op", "[") else None
        if kind == "time":
            kind, rng = "integer", None
        res = []
        while True:
            dname = self.name()
            adim = self.parse_range() if self.at("op", "[") else None
            init = None
            if self.accept("op", "="):
                init = self.parse_expr()
            res.append(("decl", kind, signed or kind == "integer", rng, dname, adim, init))
            if not self.accept("op", ","):
                break
        self.expect("op", ";")
        return res

    def parse_subprogram(self):
        kind = self.next()[1]
        ret_signed, ret_rng = False, None
        if kind == "function":
            if self.accept("id", "integer"):
                ret_signed, ret_rng = True, (("num", None, 31, True), ("num", None, 0, True))
            else:
                ret_signed = bool(self.accept("id", "signed"))
                ret_rng = self.parse_range() if self.at("op", "[") else None
        name = self.name()
        self.expect("op", ";")
        args, decls = [], []
        while self.at("id") and self.peek()[1] in ("input", "reg", "integer", "time"):
            if self.accept("id", "input"):
                signed = bool(self.accept("id", "signed"))
                rng = self.parse_range() if self.at("op", "[") else None
                while True:
                    a = self.name()
                    args.append(a)
                    decls.append(("decl", "reg", signed, rng, a, None, None))
                    if not self.accept("op", ","):
                        break
                self.expect("op", ";")
            else:
                decls.extend(self.parse_decl())
        body = self.parse_stmt()
        self.expect("id", "end" + kind)
        return [("sub", kind, name, ret_signed, ret_rng, args, decls, body)]

    def parse_item(self):
        tk = self.peek()
        if tk[0] == "id" and tk[1] in ("wire", "reg", "integer", "time"):
            return self.parse_decl()
        if tk[0] == "id" and tk[1] in ("task", "function"):
            return self.parse_subprogram()
        if tk == ("id", "initial"):
            self.next()
            return [("initial", self.parse_stmt())]
        if tk == ("id", "always"):
            self.next()
            if self.at("op", "#"):
                return [("clockgen", self.parse_stmt())]
            self.expect("op", "@")
            return [("always", self.parse_sens(), self.parse_stmt())]
        return super().parse_item()

    def parse_sens(self):
        if self.accept("op", "*"):
            return [("star", None)]
        self.expect("op", "(")
        if self.accept("op", "*"):
            self.expect("op", ")")
            return [("star", None)]
        sens = []
        while True:
            kind = "level"
            if self.at("id", "posedge") or self.at("id", "negedge"):
                kind = self.next()[1]
            sens.append((kind, self.dotted()))
            if not (self.accept("id", "or") or self.accept("op", ",")):
                break
        self.expect("op", ")")
        return sens

    def dotted(self):
        n = self.expect("id")[1]
        while self.accept("op", "."):
            n += "." + self.expect("id")[1]
        return n

    def parse_stmt(self):
        tk = self.peek()
        if tk == ("op", "#"):
            self.next()
            delay = self.parse_primary()
            return ("delay", delay, self.parse_stmt())
        if tk == ("op", "@"):
            self.next()
            sens = self.parse_sens()
            return ("event", sens, self.parse_stmt())
        if tk[0] == "id" and tk[1] in ("repeat", "while"):
            self.next()
            self.expect("op", "(")
            e = self.parse_expr()
            self.expect("op", ")")
            return (tk[1], e, self.parse_stmt())
        if tk == ("id", "forever"):
            self.next()
            return ("while", ("num", 1, 1, False), self.parse_stmt())
        if tk[0] == "sys":
            self.next()
            args = self.parse_args()
            self.expect("op", ";")
            return ("systask", tk[1], args)
        if tk[0] == "id" and tk[1] not in KEYWORDS and self.peek(1) == ("op", "."):
            j = 1
            while self.peek(j) == ("op", ".") and self.peek(j + 1)[0] == "id":
                j += 2
            if self.peek(j) in (("op", ";"), ("op", "(")):
                name = self.dotted()
                args = self.parse_args()
                self.expect("op", ";")
                return ("call", name, args)
        if tk[0] == "id" and tk[1] not in KEYWORDS and self.peek(1)[0] == "op" and self.peek(1)[1] in ("(", ";"):
            self.next()
            args = self.parse_args()
            self.expect("op", ";")
            return ("call", tk[1], args)
        return super().parse_stmt()

    def parse_args(self):
        args = []
        if self.accept("op", "("):
            while not self.at("op", ")"):
                args.append(self.parse_expr())
                self.accept("op", ",")
            self.expect("op", ")")
        return args

    def parse_lvalue(self):
        if self.at("id") and self.peek(1) == ("op", "."):
            name = self.dotted()
            self.t.insert(self.i, ("id", name))
        return super().parse_lvalue()

    def parse_primary(self):
        tk = self.peek()
        if tk[0] == "xlit":
            self.next()
            return ("xlit",)
        if tk[0] == "wild":
            self.next()
            return ("wild",) + tk[1]
        if tk[0] == "str":
            self.next()
            return ("str", tk[1])
        if tk[0] == "sys":
            self.next()
            return ("sys", tk[1], self.parse_args())
        if tk[0] == "id":
            n = self.dotted()
            if self.at("op", "("):
                return ("fcall", n, self.parse_args())
            return ("id", n)
        return super().parse_primary()

class Finish(Exception):
    pass

def pack(text):
    v = 0
    for ch in text.encode():
        v = (v << 8) | ch
    return v

class TbDesign(sim.Design):
    def __init__(self, mods, overrides=None):
        super().__init__(mods)
        self.top_overrides = overrides or {}
        self.initials = []
        self.clockgens = []
        self.tb_always = []
        self.subs = {}
        self.warnings = []
        self.time = 0
        self.seed_state = 1
        self.dump_file = None
        self.dump_prefixes = None
        self.dump_handle = None
        self.depth = 0

    def info(self, node, scope):
        k = node[0]
        if k == "wild":
            return (node[1], False)
        if k == "xlit":
            return (1, False)
        if k == "str":
            return (max(8, 8 * len(node[1])), False)
        if k == "fcall":
            sub = self.find_sub(node[1], scope)
            return (self.sigs[sub["ret"]].width, self.sigs[sub["ret"]].signed)
        if k == "sys":
            if node[1] in ("$signed", "$unsigned"):
                return (self.info(node[2][0], scope)[0], node[1] == "$signed")
            return (32, node[1] in ("$random", "$time"))
        return super().info(node, scope)

    def compile(self, node, scope, ctx):
        k = node[0]
        if k == "wild":
            raise ValueError("'?' literal is only supported as a casez label")
        if k == "str":
            v = pack(node[1])
            return (lambda S: v), max(8, 8 * len(node[1])), False
        if k == "fcall":
            sub = self.find_sub(node[1], scope)
            call = self.binder(sub, node[2], scope)
            ret = sub["ret"]
            sg = self.sigs[ret]

            def fn(S):
                call(S)
                sub["run"](S, [])
                return S[ret]
            return fn, sg.width, sg.signed
        if k == "sys":
            name = node[1]
            if name in ("$signed", "$unsigned"):
                f, w, _ = self.compile(node[2][0], scope, 0)
                return f, w, name == "$signed"
            if name == "$time":
                return (lambda S: self.time), 32, False
            if name == "$random":
                seed = scope.lookup(node[2][0][1])[1] if node[2] else None

                def rnd(S):
                    state = S[seed] if seed else self.seed_state
                    state = (state * 1664525 + 1013904223) & 0xFFFFFFFF
                    if seed:
                        S[seed] = state
                    else:
                        self.seed_state = state
                    x = state
                    x ^= x >> 16
                    return (x * 0x45D9F3B) & 0xFFFFFFFF
                return rnd, 32, True
            raise ValueError("unsupported system function " + name)
        if k == "idx" and node[1][0] != "id":
            bfn, bw, _ = self.compile(node[1], scope, 32)
            ifn, _, _ = self.compile(node[2], scope, 32)
            return (lambda S: (bfn(S) >> ifn(S)) & 1), 1, False
        return super().compile(node, scope, ctx)

    def compile_bin(self, node, scope, ctx):
        op = node[1]
        if ("xlit",) in (node[2], node[3]) and op in ("===", "!=="):

            v = int(op == "!==")
            return (lambda S: v), 1, False
        if op not in ("/", "%", "*"):
            return super().compile_bin(node, scope, ctx)
        wl, sl = self.info(node[2], scope)
        wr, sr = self.info(node[3], scope)
        W = max(ctx, wl, wr)
        sg = sl and sr
        lf, lw, ls = self.compile(node[2], scope, W)
        rf, rw, rs = self.compile(node[3], scope, W)
        lf = sim.extend(lf, lw, sg and ls, W)
        rf = sim.extend(rf, rw, sg and rs, W)
        m = sim.mask(W)

        def fn(S):
            a, b = lf(S), rf(S)
            if sg:
                a, b = sim.to_signed(a, W), sim.to_signed(b, W)
            if op == "*":
                return (a * b) & m
            if b == 0:
                return 0
            q = abs(a) // abs(b)
            if (a < 0) != (b < 0):
                q = -q
            return (q if op == "/" else a - b * q) & m
        return fn, W, sg

    def collect(self, node, scope, reads, writes, lhs=False):
        if node is None:
            return
        k = node[0]
        if k in ("wild", "xlit"):
            return
        if k in ("str", "fcall", "sys"):
            if k == "sys":
                for a in node[2]:
                    self.collect(a, scope, reads, writes)
            elif k == "fcall":
                for a in node[2]:
                    self.collect(a, scope, reads, writes)
            return
        return super().collect(node, scope, reads, writes, lhs)

    def find_sub(self, name, scope):
        key = scope.path + name
        if key not in self.subs:
            raise KeyError("unknown task or function " + key)
        return self.subs[key]

    def binder(self, sub, args, scope):
        if len(args) != len(sub["args"]):
            raise SyntaxError("argument count mismatch calling " + sub["name"])
        setters = []
        for formal, actual in zip(sub["args"], args):
            w = self.sigs[formal].width
            f, fw, fs = self.compile(actual, scope, w)
            f = sim.extend(f, fw, fs, w)
            setters.append((formal, f, sim.mask(w)))

        def bind(S):
            vals = [f(S) & m for _, f, m in setters]
            for (formal, _, _), v in zip(setters, vals):
                S[formal] = v
        return bind

    def proc(self, node, scope):
        k = node[0]
        if k == "delay":
            d, _, _ = self.compile(node[1], scope, 32)
            body = self.proc(node[2], scope)

            def g(S, nba):
                yield ("delay", d(S))
                yield from body(S, nba)
            return g
        if k == "event":
            events = [(kind, scope.lookup(n)[1]) for kind, n in node[1]]
            body = self.proc(node[2], scope)

            def g(S, nba):
                yield ("event", events)
                yield from body(S, nba)
            return g
        if k == "blk":
            subs = [self.proc(s, scope) for s in node[1]]

            def g(S, nba):
                for s in subs:
                    yield from s(S, nba)
            return g
        if k == "if":
            c, _, _ = self.compile(node[1], scope, 0)
            t = self.proc(node[2], scope)
            e = self.proc(node[3], scope) if node[3] is not None else None

            def g(S, nba):
                if c(S):
                    yield from t(S, nba)
                elif e is not None:
                    yield from e(S, nba)
            return g
        if k == "for":
            init = self.stmt(node[1], scope)
            c, _, _ = self.compile(node[2], scope, 0)
            step = self.stmt(node[3], scope)
            body = self.proc(node[4], scope)

            def g(S, nba):
                init(S, nba)
                while c(S):
                    yield from body(S, nba)
                    step(S, nba)
            return g
        if k == "while":
            c, _, _ = self.compile(node[1], scope, 0)
            body = self.proc(node[2], scope)

            def g(S, nba):
                while c(S):
                    yield from body(S, nba)
            return g
        if k == "repeat":
            c, _, _ = self.compile(node[1], scope, 0)
            body = self.proc(node[2], scope)

            def g(S, nba):
                for _ in range(c(S)):
                    yield from body(S, nba)
            return g
        if k == "case":
            sw = self.info(node[2], scope)[0]
            for labels, _ in node[3]:
                for lb in labels or []:
                    sw = max(sw, self.info(lb, scope)[0])
            sf = self.compile(node[2], scope, sw)[0]
            arms, default = [], None
            for labels, body in node[3]:
                if labels is None:
                    default = self.proc(body, scope)
                else:
                    arms.append(([self.compile(l, scope, sw)[0] for l in labels], self.proc(body, scope)))

            def g(S, nba):
                v = sf(S)
                for lfs, b in arms:
                    if any(f(S) == v for f in lfs):
                        yield from b(S, nba)
                        return
                if default:
                    yield from default(S, nba)
            return g
        if k == "call":
            sub = self.find_sub(node[1], scope)
            bind = self.binder(sub, node[2], scope)

            def g(S, nba):
                bind(S)
                yield from sub["gen"](S, nba)
            return g
        run = self.stmt(node, scope)

        def g(S, nba):
            run(S, nba)
            yield from ()
        return g

    def casez(self, node, scope):
        width = self.info(node[2], scope)[0]
        selector = self.compile(node[2], scope, width)[0]
        arms, default = [], None
        for labels, body in node[3]:
            run_body = self.stmt(body, scope)
            if labels is None:
                default = run_body
                continue
            tests = []
            for lb in labels:
                if lb[0] == "wild":
                    value, care = lb[2], lb[3]
                    tests.append((lambda S, v=value: v, care))
                else:
                    tests.append((self.compile(lb, scope, width)[0], sim.mask(width)))
            arms.append((tests, run_body))

        def run(S, nba):
            v = selector(S)
            for tests, run_body in arms:
                if any((v & care) == (f(S) & care) for f, care in tests):
                    run_body(S, nba)
                    return
            if default:
                default(S, nba)
        return run

    def stmt(self, node, scope):
        k = node[0]
        if k == "case" and node[1] == "casez":
            return self.casez(node, scope)
        if k == "systask":
            return self.systask(node[1], node[2], scope)
        if k == "assign":
            run = super().stmt(node, scope)
            return run
        if k in ("while", "repeat"):
            c, _, _ = self.compile(node[1], scope, 0)
            body = self.stmt(node[2], scope)

            def run(S, nba):
                if k == "while":
                    while c(S):
                        body(S, nba)
                else:
                    for _ in range(c(S)):
                        body(S, nba)
            return run
        if k == "call":
            sub = self.find_sub(node[1], scope)
            bind = self.binder(sub, node[2], scope)

            def run(S, nba):
                bind(S)
                sub["run"](S, nba)
            return run
        if k in ("delay", "event"):
            raise ValueError("timing control inside a function or clocked block")
        return super().stmt(node, scope)

    def collect_stmt_reads(self, node, scope):
        reads = set()
        self.collect(node, scope, reads, set())
        return reads

    def format_args(self, args, scope):
        items = []
        for a in args:
            if a[0] == "str":
                items.append(("str", a[1], None, None))
            else:
                w, sg = self.info(a, scope)
                items.append(("val", self.compile(a, scope, w)[0], w, sg))

        def render(S):
            if not items:
                return ""
            if items[0][0] != "str":
                return " ".join(str(f(S)) for _, f, _, _ in items)
            fmt, rest, out = items[0][1], list(items[1:]), []
            for tok in re.split(r"(%0?\d*[dhxbsctDHSB%])", fmt):
                if not tok.startswith("%") or len(tok) < 2:
                    out.append(tok)
                    continue
                if tok == "%%":
                    out.append("%")
                    continue
                kind, val, w, sg = rest.pop(0)
                spec = tok[-1].lower()
                if kind == "str":
                    out.append(val)
                    continue
                v = val(S)
                if spec == "d":
                    s = str(sim.to_signed(v, w) if sg else v)
                    if not tok[1] == "0":
                        s = s.rjust(11)
                elif spec in "hx":
                    s = format(v, "x")
                    if tok[1] != "0":
                        s = s.rjust((w + 3) // 4, "0")
                elif spec == "b":
                    s = format(v, "b")
                elif spec == "t":
                    s = str(v)
                elif spec == "c":
                    s = chr(v & 255)
                else:
                    s = v.to_bytes((v.bit_length() + 7) // 8, "big").decode(errors="replace")
                out.append(s)
            return "".join(out).replace("\\n", "\n").replace('\\"', '"')
        return render

    def systask(self, name, args, scope):
        if name in ("$display", "$write", "$error"):
            render = self.format_args(args, scope)
            end = "" if name == "$write" else "\n"
            return lambda S, nba: sys.stdout.write(render(S) + end)
        if name in ("$dumpoff", "$dumpon"):
            return lambda S, nba: None
        if name == "$finish" or name == "$stop":
            def finish(S, nba):
                raise Finish()
            return finish
        if name == "$dumpfile":
            def dumpfile(S, nba, p=args[0][1]):
                self.dump_file = p
            return dumpfile
        if name == "$dumpvars":
            prefixes = []
            for a in args[1:]:
                if a[1] in scope.names:
                    prefixes.append(scope.names[a[1]])
                else:
                    prefixes.append(scope.path + a[1] + ".")

            def dumpvars(S, nba):
                self.dump_prefixes = (self.dump_prefixes or []) + prefixes
            return dumpvars
        if name == "$readmemh":
            path_fn = self.format_args(args[:1], scope) if args[0][0] == "str" else None
            mem = scope.lookup(args[1][1])[1]
            if path_fn is None:
                pf = self.compile(args[0], scope, self.info(args[0], scope)[0])[0]

                def path_fn(S):
                    v = pf(S)
                    return v.to_bytes((v.bit_length() + 7) // 8, "big").decode()

            def readmemh(S, nba):
                i = 0
                with open(path_fn(S)) as fh:
                    for word in strip_comments(fh.read()).split():
                        if word.startswith("@"):
                            i = int(word[1:], 16)
                        else:
                            S[mem][i] = int(word, 16) & sim.mask(self.sigs[mem].width)
                            i += 1
            return readmemh
        raise ValueError("unsupported system task " + name)

    def items(self, items, scope, prefix):
        top = scope.path == ""
        subs = [it for it in items if it[0] == "sub"]
        for it in items:
            k = it[0]
            if k == "param" and top and it[1] in self.top_overrides:
                scope.params[it[1]] = (self.top_overrides[it[1]], 32, True)
            elif k == "sub":
                self.add_sub(it, scope)
            elif k == "initial":
                self.initials.append(self.proc(it[1], scope))
            elif k == "clockgen":
                self.clockgens.append(self.proc(it[1], scope))
            elif k == "always" and (top or self.has_timing(it[2]) or
                                    (it[1][0][0] != "star" and all(e == "negedge" for e, _ in it[1]))):
                events = [(e, scope.lookup(n)[1]) for e, n in it[1] if e != "star"]
                if events:
                    self.tb_always.append((events, self.proc(it[2], scope)))
                else:
                    super().items([it], scope, prefix)
            else:
                super().items([it], scope, prefix)

    def has_timing(self, node):
        if not isinstance(node, tuple):
            return False
        if node and node[0] in ("delay", "event"):
            return True
        for x in node:
            if isinstance(x, tuple) and self.has_timing(x):
                return True
            if isinstance(x, list) and any(self.has_timing(y) for y in x):
                return True
        return False

    def add_sub(self, it, scope):
        _, kind, name, ret_signed, ret_rng, args, decls, body = it
        inner = sim.Scope(scope.path, self)
        inner.params = dict(scope.params)
        inner.names = dict(scope.names)
        local = sim.Scope(scope.path + name + ".", self)
        local.params = scope.params
        for _, dkind, signed, rng, dname, adim, _init in decls:
            w = 32 if dkind == "integer" else 1
            if rng is not None:
                w = self.const(rng[0], scope) - self.const(rng[1], scope) + 1
            ad = (self.const(adim[0], scope), self.const(adim[1], scope)) if adim else None
            inner.names[dname] = local.declare(dname, w, signed, ad)
        sub = {"name": name, "args": [inner.names[a] for a in args], "ret": None}
        if kind == "function":
            w = 1
            if ret_rng is not None:
                w = self.const(ret_rng[0], scope) - self.const(ret_rng[1], scope) + 1
            sub["ret"] = local.declare(name, w, ret_signed)
            inner.names[name] = sub["ret"]

        self.subs[scope.path + name] = sub
        if self.has_timing(body) or self.calls_timed(body, scope):
            sub["timed"] = True
            sub["gen"] = self.proc(body, inner)
        else:
            sub["timed"] = False
            run = self.stmt(body, inner)
            sub["run"] = run

            def gen(S, nba, run=run):
                run(S, nba)
                yield from ()
            sub["gen"] = gen

    def calls_timed(self, node, scope):
        if isinstance(node, list):
            return any(self.calls_timed(n, scope) for n in node)
        if not isinstance(node, tuple):
            return False
        if len(node) == 3 and node[0] == "call":
            s = self.subs.get(scope.path + node[1])
            return bool(s and s["timed"])
        return any(self.calls_timed(n, scope) for n in node)

    def add_instance(self, it, scope, prefix):
        _, mname, params, iname, conns = it
        cmod = self.mods[mname]
        names = [p["name"] for p in cmod["ports"]]
        for c in conns:
            if c not in names:
                raise KeyError("%s%s: module %s has no port %s" % (prefix, iname, mname, c))
        for n in names:
            if n not in conns:
                self.warnings.append("port not connected: %s%s.%s" % (prefix, iname, n))
        super().add_instance(it, scope, prefix)
        cpath = prefix + iname + "."
        for p in cmod["ports"]:
            expr = conns.get(p["name"])
            if expr is None:
                continue
            have = self.sigs[cpath + p["name"]].width
            got = self.info(expr, scope)[0]
            if have != got:
                self.warnings.append("port width mismatch: %s%s port %d bits, connection %d bits"
                                     % (cpath, p["name"], have, got))

    def settle_comb(self):
        S = self.S
        for _ in range(8 if self.cyclic else 1):
            for run in self.order:
                run(S)
        for _ in range(8):
            fired = False
            for b in self.async_blocks:
                for flat, level in b["async"]:
                    if S[flat] == level:
                        nba = []
                        b["run"](S, nba)
                        before = [S[i[1]] if not i[0].startswith("arr") else None for i in nba]
                        for item in nba:
                            sim.Design.apply(S, *item)
                        if any(not i[0].startswith("arr") and S[i[1]] != x for i, x in zip(nba, before)):
                            fired = True
                        break
            if not fired:
                break
            for run in self.order:
                run(S)

    def run(self):
        S = self.S
        self.finalize()
        self.waiting = []
        self.timeq = []
        self.seqno = 0
        self.nba = []
        ready = []
        for g in self.initials:
            ready.append(g(S, self.nba))

        def forever(body):
            while True:
                yield from body(S, self.nba)
        ready += [forever(g) for g in self.clockgens]

        def triggered(events, body):
            while True:
                yield ("event", events)
                yield from body(S, self.nba)

        ready = [triggered(e, b) for e, b in self.tb_always] + ready

        edge_sigs = set()
        for b in self.seq:
            edge_sigs.add(b["clk"])
        self.prev = {}
        self.settle_comb()
        for s in edge_sigs:
            self.prev[s] = S[s]
        try:
            while True:
                self.run_ready(ready)
                ready = []
                while True:
                    self.settle_comb()
                    woken, clocked = self.detect(edge_sigs)
                    if not woken and not clocked and not self.nba:
                        break
                    for b in clocked:
                        b["run"](S, self.nba)
                    self.run_ready(woken)
                    self.settle_comb()
                    w2, c2 = self.detect(edge_sigs)
                    for b in c2:
                        b["run"](S, self.nba)
                    self.run_ready(w2)
                    pending, self.nba[:] = list(self.nba), []
                    for item in pending:
                        sim.Design.apply(S, *item)
                self.dump()
                if not self.timeq:
                    break
                t = self.timeq[0][0]
                self.time = t
                while self.timeq and self.timeq[0][0] == t:
                    ready.append(heapq.heappop(self.timeq)[2])
        except Finish:
            self.dump()
        finally:
            if self.dump_handle:
                self.dump_handle.close()

    def run_ready(self, gens):
        for g in gens:
            try:
                what = next(g)
            except StopIteration:
                continue
            if what[0] == "delay":
                self.seqno += 1
                heapq.heappush(self.timeq, (self.time + what[1], self.seqno, g))
            else:
                events = what[1]
                for _, s in events:
                    self.prev.setdefault(s, self.S[s])
                self.waiting.append((events, g))

    def detect(self, edge_sigs):
        S, prev = self.S, self.prev
        changed = {}
        for s, old in prev.items():
            new = S[s]
            if new != old:
                changed[s] = (old, new)
                prev[s] = new
        if not changed:
            return [], []

        def hit(kind, s):
            if s not in changed:
                return False
            old, new = changed[s]
            if kind == "posedge":
                return not (old & 1) and bool(new & 1)
            if kind == "negedge":
                return bool(old & 1) and not (new & 1)
            return True
        woken, still = [], []
        for events, g in self.waiting:
            if any(hit(k, s) for k, s in events):
                woken.append(g)
            else:
                still.append((events, g))
        self.waiting = still
        clocked = [b for b in self.seq if hit("posedge", b["clk"])]
        return woken, clocked

    def dump(self):
        if not self.dump_file or self.dump_prefixes is None:
            return
        S = self.S
        if self.dump_handle is None:
            d = os.path.dirname(self.dump_file)
            if d:
                os.makedirs(d, exist_ok=True)
            self.dump_handle = open(self.dump_file, "w")
            names = [n for n, s in self.sigs.items() if s.adim is None and
                     any(n == p or n.startswith(p) for p in self.dump_prefixes)]
            self.dumped = {}
            h = self.dump_handle
            h.write("$comment project RTL interpreter, not Icarus output $end\n$timescale 1ns $end\n")
            for i, n in enumerate(sorted(names)):
                code, x = "", i
                while True:
                    code += chr(33 + x % 94)
                    x //= 94
                    if not x:
                        break
                self.dumped[n] = [code, None]
                h.write("$var wire %d %s %s $end\n" % (self.sigs[n].width, code, n))
            h.write("$enddefinitions $end\n")
            self.dump_last = -1
        h = self.dump_handle
        if self.time > 20000:
            return
        for n, rec in self.dumped.items():
            v = S[n]
            if v != rec[1]:
                if self.dump_last != self.time:
                    h.write("#%d\n" % self.time)
                    self.dump_last = self.time
                rec[1] = v
                if self.sigs[n].width == 1:
                    h.write("%d%s\n" % (v, rec[0]))
                else:
                    h.write("b%s %s\n" % (format(v, "b"), rec[0]))

def load(files, include_dirs, defines):
    pp = Preproc(include_dirs, dict(defines))
    mods = {}
    for p in files:
        new = TbParser(tokenize(pp.run(p))).parse_file()
        for m in new:
            if m in mods:
                raise ValueError("duplicate module " + m)
        mods.update(new)
    return mods

def instantiated(items):
    for it in items:
        if it[0] == "inst":
            yield it[1]
        elif it[0] == "genif":
            yield from instantiated(it[3])
            yield from instantiated(it[5])

def main(argv):
    inc, defines, overrides, files = [], {}, {}, []
    i = 0
    while i < len(argv):
        a = argv[i]
        if a == "-I":
            i += 1
            inc.append(argv[i])
        elif a.startswith("-D"):
            defines[a[2:]] = "1"
        elif a.startswith("-P"):
            key, val = a[2:].split("=")
            overrides[key.split(".")[-1]] = int(val, 0)
        else:
            files.append(a)
        i += 1
    inc += list({os.path.dirname(f) or "." for f in files})
    mods = load(files, inc, defines)
    used = {m for mod in mods.values() for m in instantiated(mod["items"])}
    top = os.path.splitext(os.path.basename(files[-1]))[0]
    if top not in mods:
        top = [m for m in mods if m not in used][-1]
    d = TbDesign(mods, overrides)
    d.elaborate(top, "", {}, top=True)
    for w in d.warnings:
        print("interp-warning: " + w)
    d.run()

if __name__ == "__main__":
    sys.setrecursionlimit(10000)
    main(sys.argv[1:])
