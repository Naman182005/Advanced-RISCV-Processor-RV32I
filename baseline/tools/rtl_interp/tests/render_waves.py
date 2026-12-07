import sys, os
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

def parse_vcd(path):
    ids, vals, times = {}, {}, []
    t = 0
    with open(path) as f:
        for line in f:
            line = line.strip()
            if line.startswith("$var"):
                p = line.split()
                ids[p[3]] = (p[4], int(p[2]))
                vals[p[4]] = []
            elif line.startswith("#"):
                t = int(line[1:])
            elif line and line[0] in "01" and line[1:] in ids:
                vals[ids[line[1:]][0]].append((t, int(line[0])))
            elif line.startswith("b"):
                v, code = line[1:].split()
                vals[ids[code][0]].append((t, int(v, 2)))
    return vals

def value_at(series, t):
    cur = 0
    for tt, v in series:
        if tt <= t:
            cur = v
        else:
            break
    return cur

def render(vcd, png, title, first_cycle, last_cycle, signals):
    vals = parse_vcd(vcd)
    t0, t1 = first_cycle * 10, last_cycle * 10
    fig, axes = plt.subplots(len(signals), 1, figsize=(14, 0.55 * len(signals) + 1.2), sharex=True)
    for ax, (name, kind) in zip(axes, signals):
        series = vals[name]
        pts = sorted(set([t0, t1] + [t for t, _ in series if t0 <= t <= t1] + [t for t in range(t0, t1 + 1, 5)]))
        if kind == "bit":
            xs, ys = [], []
            for t in pts:
                v = value_at(series, t)
                if xs:
                    xs.append(t)
                    ys.append(ys[-1])
                xs.append(t)
                ys.append(v)
            ax.plot([x / 10 for x in xs], ys, drawstyle="default", color="#1f4e8c", linewidth=1.4)
            ax.set_ylim(-0.3, 1.3)
            ax.set_yticks([0, 1])
        else:
            changes = [t for t, _ in series if t0 <= t <= t1]
            marks = sorted(set([t0] + changes + [t1]))
            for a, b in zip(marks[:-1], marks[1:]):
                v = value_at(series, a)
                ax.add_patch(plt.Rectangle((a / 10, 0.1), (b - a) / 10, 0.8, fill=False, edgecolor="#1f4e8c"))
                if (b - a) >= 8:
                    txt = "%x" % v if kind == "hex" else str(v)
                    ax.text((a + b) / 20, 0.5, txt, ha="center", va="center", fontsize=7)
            ax.set_ylim(0, 1)
            ax.set_yticks([])
        ax.set_ylabel(name, rotation=0, ha="right", va="center", fontsize=8)
        for s in ("top", "right"):
            ax.spines[s].set_visible(False)
        ax.grid(axis="x", color="#dddddd", linewidth=0.5)
    axes[-1].set_xlabel("time in clock cycles (10 ns each) since the start of the trace; reset is released after cycle 3")
    axes[-1].set_xticks(range(first_cycle, last_cycle + 1))
    fig.suptitle(title, fontsize=10)
    fig.tight_layout(rect=(0, 0, 1, 0.97))
    fig.savefig(png, dpi=120)

if __name__ == "__main__":
    root = os.path.join(os.path.dirname(__file__), "..", "..", "..")
    sigs = [("clk", "bit"), ("pc", "hex"), ("if_id_valid", "bit"), ("id_ex_valid", "bit"), ("load_use_stall", "bit"),
            ("redirect_taken", "bit"), ("fwd_a_sel", "dec"), ("fwd_b_sel", "dec"), ("dmem_we", "bit"), ("retire", "bit"),
            ("commit_rd", "dec"), ("commit_wdata", "hex"), ("clk_regfile", "bit"), ("perf_instret", "dec")]
    title = "Phase 2 reference program, LOW_POWER=1: trace of the real RTL executed by tools/rtl_interp (custom interpreter, not Icarus Verilog)"
    render(os.path.join(root, "waves", "reference_program_low_power.vcd"), os.path.join(root, "docs", "diagrams", "reference_program_rtl_trace.png"), title, 3, 25, sigs)
    print("rendered")
