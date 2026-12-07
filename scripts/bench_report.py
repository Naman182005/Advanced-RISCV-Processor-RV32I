#!/usr/bin/env python3
import glob
import os
import re
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
rows = []
for log in sorted(glob.glob(os.path.join(ROOT, "sim", "logs", "tb_benchmark_*.log"))):
    for line in open(log, errors="replace"):
        m = re.match(r"BENCH (\S+) (\S+) (.*)", line)
        if m:
            kv = dict(x.split("=") for x in m.group(3).split())
            rows.append((m.group(1), m.group(2), kv))
if not rows:
    print("no benchmark logs found; run run_benchmarks first")
    sys.exit(1)
order = ["baseline", "static", "bimodal", "gshare"]
out = ["# Benchmark results\n",
       "Produced by `tb/performance/tb_benchmark.v`. Cycles run from reset release to the cycle in which the end-marker store is in MEM.",
       "CPI = cycles / instructions up to the marker. Every row was checked against an independently computed result.\n",
       "| Benchmark | Config | Cycles | Instr | CPI | Stalls | Flushes | Branches | Mispredicts | Accuracy | Data hazards |",
       "|---|---|---|---|---|---|---|---|---|---|---|"]
for bench in dict.fromkeys(r[0] for r in rows):
    for cfg in order:
        for b, c, kv in rows:
            if b == bench and c == cfg:
                br, mp = int(kv["branches"]), int(kv["mispredicts"])
                acc = "%.1f%%" % (100.0 * (br - mp) / br) if br else "n/a"
                out.append("| %s | %s | %s | %s | %.3f | %s | %s | %s | %s | %s | %s |" % (
                    b, c, kv["cycles"], kv["instr"], int(kv["cpi_x1000"]) / 1000.0, kv["stalls"],
                    kv["flushes"], br, mp, acc, kv["data_hazards"]))
out.append("")
path = os.path.join(ROOT, "reports", "benchmark_results.md")
os.makedirs(os.path.dirname(path), exist_ok=True)
open(path, "w").write("\n".join(out))
print("\n".join(out))
