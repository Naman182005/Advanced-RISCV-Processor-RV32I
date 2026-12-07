import re
import os

class Preprocessor:
    def __init__(self, include_dirs, defines=None):
        self.include_dirs = include_dirs
        self.defines = dict(defines or {})

    def run(self, path):
        text = open(path).read()
        return self.process(text)

    def process(self, text):
        text = re.sub(r"//[^\n]*|/\*.*?\*/", " ", text, flags=re.S)
        out = []
        stack = []
        active = True
        for line in text.split("\n"):
            s = line.strip()
            m = re.match(r"`(ifdef|ifndef|else|endif|include|define|timescale)\b\s*(.*)", s)
            if m:
                d, rest = m.groups()
                if d == "ifdef":
                    stack.append(active)
                    active = active and (rest.split()[0] in self.defines)
                    continue
                if d == "ifndef":
                    stack.append(active)
                    active = active and (rest.split()[0] not in self.defines)
                    continue
                if d == "else":
                    parent = stack[-1]
                    active = parent and not active
                    continue
                if d == "endif":
                    active = stack.pop()
                    continue
                if not active:
                    continue
                if d == "include":
                    name = re.search(r'"([^"]+)"', rest).group(1)
                    for base in self.include_dirs:
                        p = os.path.join(base, name)
                        if os.path.exists(p):
                            out.append(self.process(open(p).read()))
                            break
                    else:
                        raise FileNotFoundError(name)
                    continue
                if d == "define":
                    parts = rest.split(None, 1)
                    self.defines[parts[0]] = parts[1] if len(parts) > 1 else "1"
                    continue
                continue
            if not active:
                continue
            out.append(self.expand(line))
        return "\n".join(out)

    def expand(self, line):
        def sub(m):
            name = m.group(1)
            if name in self.defines:
                return self.expand(self.defines[name])
            raise KeyError("undefined macro " + name)
        return re.sub(r"`(\w+)", sub, line)

TOKEN_RE = re.compile(
    r"\s*(?:"
    r"(?P<num>(?:\d[\d_]*)?\s*'[sS]?[bBoOdDhH][0-9a-fA-FxXzZ_?]+|\d[\d_]*)"
    r"|(?P<sys>\$\w+)"
    r"|(?P<id>[A-Za-z_]\w*)"
    r"|(?P<op>===|!==|<<<|>>>|==|!=|<=|>=|<<|>>|&&|\|\||~&|~\||~\^|[-+*/%&|^~!<>=?:;,.()\[\]{}#@])"
    r")"
)

def tokenize(text):
    pos = 0
    toks = []
    n = len(text)
    while pos < n:
        if text[pos:].strip() == "":
            break
        m = TOKEN_RE.match(text, pos)
        if not m:
            raise SyntaxError("bad token near: " + text[pos:pos + 40])
        pos = m.end()
        if m.group("num") is not None:
            toks.append(("num", parse_number(m.group("num"))))
        elif m.group("sys") is not None:
            toks.append(("sys", m.group("sys")))
        elif m.group("id") is not None:
            toks.append(("id", m.group("id")))
        else:
            toks.append(("op", m.group("op")))
    return toks

def parse_number(s):
    s = s.replace("_", "").replace(" ", "")
    if "'" not in s:
        return (None, int(s), True)
    wtxt, rest = s.split("'")
    signed = False
    if rest[0] in "sS":
        signed = True
        rest = rest[1:]
    base = rest[0].lower()
    digits = rest[1:].lower().replace("x", "0").replace("z", "0").replace("?", "0")
    val = int(digits, {"b": 2, "o": 8, "d": 10, "h": 16}[base])
    width = int(wtxt) if wtxt else None
    if width is not None:
        val &= (1 << width) - 1
    return (width, val, signed)

class Parser:
    def __init__(self, toks):
        self.t = toks
        self.i = 0

    def peek(self, k=0):
        return self.t[self.i + k] if self.i + k < len(self.t) else ("eof", None)

    def next(self):
        tok = self.t[self.i]
        self.i += 1
        return tok

    def at(self, kind, val=None, k=0):
        tk = self.peek(k)
        return tk[0] == kind and (val is None or tk[1] == val)

    def accept(self, kind, val=None):
        if self.at(kind, val):
            return self.next()
        return None

    def expect(self, kind, val=None):
        if not self.at(kind, val):
            raise SyntaxError("expected %s %s got %s at token %d" % (kind, val, self.peek(), self.i))
        return self.next()

    def parse_file(self):
        mods = {}
        while self.peek()[0] != "eof":
            m = self.parse_module()
            mods[m["name"]] = m
        return mods

    def parse_range(self):
        self.expect("op", "[")
        msb = self.parse_expr()
        self.expect("op", ":")
        lsb = self.parse_expr()
        self.expect("op", "]")
        return (msb, lsb)

    def parse_module(self):
        self.expect("id", "module")
        name = self.expect("id")[1]
        mod = {"name": name, "params": [], "ports": [], "items": []}
        if self.accept("op", "#"):
            self.expect("op", "(")
            while True:
                self.expect("id", "parameter")
                rng = None
                if self.at("op", "["):
                    rng = self.parse_range()
                pname = self.expect("id")[1]
                self.expect("op", "=")
                mod["params"].append((pname, rng, self.parse_expr()))
                if not self.accept("op", ","):
                    break
            self.expect("op", ")")
        self.expect("op", "(")
        if not self.at("op", ")"):
            while True:
                direction = self.expect("id")[1]
                kind = "wire"
                if self.at("id") and self.peek()[1] in ("wire", "reg"):
                    kind = self.next()[1]
                signed = bool(self.accept("id", "signed"))
                rng = self.parse_range() if self.at("op", "[") else None
                pname = self.expect("id")[1]
                mod["ports"].append({"dir": direction, "kind": kind, "signed": signed, "range": rng, "name": pname})
                if not self.accept("op", ","):
                    break
        self.expect("op", ")")
        self.expect("op", ";")
        mod["items"] = self.parse_items("endmodule")
        self.expect("id", "endmodule")
        return mod

    def parse_items(self, end):
        items = []
        while not self.at("id", end):
            items.extend(self.parse_item())
        return items

    def parse_item(self):
        tk = self.peek()
        if tk == ("id", "generate"):
            self.next()
            items = self.parse_items("endgenerate")
            self.expect("id", "endgenerate")
            return items
        if tk == ("id", "if"):
            self.next()
            self.expect("op", "(")
            cond = self.parse_expr()
            self.expect("op", ")")
            then_label, then_items = self.parse_gen_block()
            else_label, else_items = None, []
            if self.accept("id", "else"):
                else_label, else_items = self.parse_gen_block()
            return [("genif", cond, then_label, then_items, else_label, else_items)]
        if tk[0] == "id" and tk[1] in ("parameter", "localparam"):
            self.next()
            rng = self.parse_range() if self.at("op", "[") else None
            res = []
            while True:
                pname = self.expect("id")[1]
                self.expect("op", "=")
                res.append(("param", pname, rng, self.parse_expr()))
                if not self.accept("op", ","):
                    break
            self.expect("op", ";")
            return res
        if tk[0] == "id" and tk[1] in ("wire", "reg", "integer"):
            kind = self.next()[1]
            signed = bool(self.accept("id", "signed"))
            rng = self.parse_range() if self.at("op", "[") else None
            res = []
            while True:
                dname = self.expect("id")[1]
                adim = self.parse_range() if self.at("op", "[") else None
                init = None
                if self.accept("op", "="):
                    init = self.parse_expr()
                res.append(("decl", kind, signed or kind == "integer", rng, dname, adim, init))
                if not self.accept("op", ","):
                    break
            self.expect("op", ";")
            return res
        if tk == ("id", "assign"):
            self.next()
            lhs = self.parse_lvalue()
            self.expect("op", "=")
            rhs = self.parse_expr()
            self.expect("op", ";")
            return [("assign", lhs, rhs)]
        if tk == ("id", "always"):
            self.next()
            self.expect("op", "@")
            sens = self.parse_sens()
            return [("always", sens, self.parse_stmt())]
        if tk == ("id", "initial"):
            self.next()
            self.parse_stmt()
            return []
        if tk[0] == "id":
            return [self.parse_instance()]
        raise SyntaxError("unexpected item token %s at %d" % (tk, self.i))

    def parse_gen_block(self):
        self.expect("id", "begin")
        label = None
        if self.accept("op", ":"):
            label = self.expect("id")[1]
        items = []
        while not self.at("id", "end"):
            items.extend(self.parse_item())
        self.expect("id", "end")
        return label, items

    def parse_sens(self):
        if self.accept("op", "*"):
            return [("star", None)]
        self.expect("op", "(")
        if self.accept("op", "*"):
            self.expect("op", ")")
            return [("star", None)]
        sens = []
        while True:
            if self.at("id", "posedge") or self.at("id", "negedge"):
                kind = self.next()[1]
                sens.append((kind, self.expect("id")[1]))
            else:
                sens.append(("level", self.expect("id")[1]))
            if not (self.accept("id", "or") or self.accept("op", ",")):
                break
        self.expect("op", ")")
        return sens

    def parse_instance(self):
        mname = self.expect("id")[1]
        params = {}
        if self.accept("op", "#"):
            self.expect("op", "(")
            while True:
                self.expect("op", ".")
                pn = self.expect("id")[1]
                self.expect("op", "(")
                params[pn] = self.parse_expr()
                self.expect("op", ")")
                if not self.accept("op", ","):
                    break
            self.expect("op", ")")
        iname = self.expect("id")[1]
        self.expect("op", "(")
        conns = {}
        if not self.at("op", ")"):
            while True:
                self.expect("op", ".")
                pn = self.expect("id")[1]
                self.expect("op", "(")
                conns[pn] = None if self.at("op", ")") else self.parse_expr()
                self.expect("op", ")")
                if not self.accept("op", ","):
                    break
        self.expect("op", ")")
        self.expect("op", ";")
        return ("inst", mname, params, iname, conns)

    def parse_lvalue(self):
        if self.at("op", "{"):
            self.next()
            parts = []
            while True:
                parts.append(self.parse_lvalue())
                if not self.accept("op", ","):
                    break
            self.expect("op", "}")
            return ("concat", parts)
        name = self.expect("id")[1]
        node = ("id", name)
        while self.at("op", "["):
            self.next()
            a = self.parse_expr()
            if self.accept("op", ":"):
                b = self.parse_expr()
                self.expect("op", "]")
                node = ("part", node, a, b)
            else:
                self.expect("op", "]")
                node = ("idx", node, a)
        return node

    def parse_stmt(self):
        tk = self.peek()
        if tk == ("op", ";"):
            self.next()
            return ("blk", [])
        if tk == ("id", "begin"):
            self.next()
            if self.accept("op", ":"):
                self.expect("id")
            stmts = []
            while not self.at("id", "end"):
                stmts.append(self.parse_stmt())
            self.expect("id", "end")
            return ("blk", stmts)
        if tk == ("id", "if"):
            self.next()
            self.expect("op", "(")
            cond = self.parse_expr()
            self.expect("op", ")")
            then = self.parse_stmt()
            els = None
            if self.accept("id", "else"):
                els = self.parse_stmt()
            return ("if", cond, then, els)
        if tk[0] == "id" and tk[1] in ("case", "casez", "casex"):
            kind = self.next()[1]
            self.expect("op", "(")
            sel = self.parse_expr()
            self.expect("op", ")")
            arms = []
            while not self.at("id", "endcase"):
                if self.accept("id", "default"):
                    self.accept("op", ":")
                    arms.append((None, self.parse_stmt()))
                else:
                    labels = []
                    while True:
                        labels.append(self.parse_expr())
                        if not self.accept("op", ","):
                            break
                    self.expect("op", ":")
                    arms.append((labels, self.parse_stmt()))
            self.expect("id", "endcase")
            return ("case", kind, sel, arms)
        if tk == ("id", "for"):
            self.next()
            self.expect("op", "(")
            init = self.parse_assign_stmt()
            self.expect("op", ";")
            cond = self.parse_expr()
            self.expect("op", ";")
            step = self.parse_assign_stmt()
            self.expect("op", ")")
            return ("for", init, cond, step, self.parse_stmt())
        st = self.parse_assign_stmt()
        self.expect("op", ";")
        return st

    def parse_assign_stmt(self):
        lhs = self.parse_lvalue()
        if self.accept("op", "="):
            return ("assign", lhs, self.parse_expr(), False)
        self.expect("op", "<=")
        return ("assign", lhs, self.parse_expr(), True)

    BIN_LEVELS = [
        ["||"], ["&&"], ["|"], ["^", "~^"], ["&"],
        ["==", "!=", "===", "!=="],
        ["<", "<=", ">", ">="],
        ["<<", ">>", "<<<", ">>>"],
        ["+", "-"], ["*", "/", "%"],
    ]

    def parse_expr(self):
        cond = self.parse_bin(0)
        if self.accept("op", "?"):
            a = self.parse_expr()
            self.expect("op", ":")
            b = self.parse_expr()
            return ("tern", cond, a, b)
        return cond

    def parse_bin(self, level):
        if level == len(self.BIN_LEVELS):
            return self.parse_unary()
        left = self.parse_bin(level + 1)
        while self.peek()[0] == "op" and self.peek()[1] in self.BIN_LEVELS[level]:
            op = self.next()[1]
            right = self.parse_bin(level + 1)
            left = ("bin", op, left, right)
        return left

    def parse_unary(self):
        tk = self.peek()
        if tk[0] == "op" and tk[1] in ("~", "!", "-", "+", "&", "|", "^", "~&", "~|", "~^"):
            self.next()
            return ("un", tk[1], self.parse_unary())
        return self.parse_postfix()

    def parse_postfix(self):
        node = self.parse_primary()
        while self.at("op", "["):
            self.next()
            a = self.parse_expr()
            if self.accept("op", ":"):
                b = self.parse_expr()
                self.expect("op", "]")
                node = ("part", node, a, b)
            else:
                self.expect("op", "]")
                node = ("idx", node, a)
        return node

    def parse_primary(self):
        tk = self.next()
        if tk[0] == "num":
            w, v, s = tk[1]
            return ("num", w, v, s)
        if tk[0] == "id":
            return ("id", tk[1])
        if tk[0] == "sys":
            self.expect("op", "(")
            e = self.parse_expr()
            self.expect("op", ")")
            return ("sys", tk[1], e)
        if tk == ("op", "("):
            e = self.parse_expr()
            self.expect("op", ")")
            return e
        if tk == ("op", "{"):
            first = self.parse_expr()
            if self.at("op", "{"):
                self.next()
                inner = []
                while True:
                    inner.append(self.parse_expr())
                    if not self.accept("op", ","):
                        break
                self.expect("op", "}")
                self.expect("op", "}")
                return ("rep", first, ("concat", inner))
            parts = [first]
            while self.accept("op", ","):
                parts.append(self.parse_expr())
            self.expect("op", "}")
            return ("concat", parts)
        raise SyntaxError("bad primary %s at %d" % (tk, self.i))
