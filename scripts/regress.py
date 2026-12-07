#!/usr/bin/env python3
import argparse
import os
import shutil
import subprocess
import sys
import time

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
os.chdir(ROOT)

CORE = [l.strip() for l in open("synthesis/sources.f") if l.strip()]
MODELS = ["tb/models/sim_imem.v", "tb/models/sim_dmem.v"]
HARNESS = CORE + MODELS + ["tb/models/core_harness.v"]
INC = ["-I", "rtl", "-I", "tb/test_programs", "-I", "tb/models"]
BENCHES = ["arith", "custom", "branch", "loop", "loadstore", "hazard", "mixed"]
ZERO = ["-DSIM_ZERO_REGS"]

def t(name, files, tb, flags=(), group="new", param=None):
    return dict(name=name, files=files, tb=tb, flags=list(flags), group=group, param=param)

TESTS = [
    t("tb_alu", ["rtl/alu.v"], "tb/unit/tb_alu.v", group="original"),
    t("tb_immediate_generator", ["rtl/immediate_generator.v"], "tb/unit/tb_immediate_generator.v", group="original"),
    t("tb_program_counter", ["rtl/program_counter.v"], "tb/unit/tb_program_counter.v", group="original"),
    t("tb_register_file", ["rtl/register_file.v"], "tb/unit/tb_register_file.v", ZERO, "original"),
    t("tb_decoder", ["rtl/decoder.v"], "tb/unit/tb_decoder.v", group="original"),
    t("tb_forwarding_unit", ["rtl/forwarding_unit.v"], "tb/unit/tb_forwarding_unit.v", group="original"),
    t("tb_hazard_detection_unit", ["rtl/hazard_detection_unit.v", "rtl/decoder.v"], "tb/unit/tb_hazard_detection_unit.v", group="original"),
    t("tb_pipeline_registers", ["rtl/if_id_reg.v", "rtl/id_ex_reg.v", "rtl/ex_mem_reg.v", "rtl/mem_wb_reg.v", "rtl/clock_gate.v"], "tb/unit/tb_pipeline_registers.v", group="original"),
    t("tb_custom_alu_extension", ["rtl/custom_alu_extension.v"], "tb/unit/tb_custom_alu_extension.v", group="original"),
    t("tb_riscv_core_baseline", CORE + MODELS, "tb/unit/tb_riscv_core.v", ZERO, "original", "tb_riscv_core.LOW_POWER=0"),
    t("tb_perf_counters", ["rtl/perf_counters.v"], "tb/unit/tb_perf_counters.v", group="original"),
    t("tb_clock_gate", ["rtl/clock_gate.v"], "tb/unit/tb_clock_gate.v", group="original"),
    t("tb_riscv_core_low_power", CORE + MODELS, "tb/unit/tb_riscv_core.v", ZERO, "original", "tb_riscv_core.LOW_POWER=1"),
    t("tb_low_power_activity", CORE + MODELS, "tb/unit/tb_low_power_activity.v", ZERO, "original"),
    t("tb_branch_predictor", ["rtl/branch_predictor.v"], "tb/unit/tb_branch_predictor.v"),
    t("tb_perf_monitor", ["rtl/perf_monitor.v"], "tb/unit/tb_perf_monitor.v"),
    t("tb_hazard_monitor", ["rtl/hazard_monitor.v"], "tb/unit/tb_hazard_monitor.v"),
    t("tb_csr", ["rtl/csr_decoder.v", "rtl/csr_file.v"], "tb/unit/tb_csr.v"),
    t("tb_regfile_parity", ["rtl/regfile_parity.v"], "tb/unit/tb_regfile_parity.v"),
    t("tb_fault_unit", ["rtl/fault_unit.v"], "tb/unit/tb_fault_unit.v"),
    t("tb_power_modes", HARNESS, "tb/unit/tb_power_modes.v", ZERO),
    t("tb_upgraded_core", HARNESS, "tb/integration/tb_upgraded_core.v", ZERO),
    t("tb_monitor_example", HARNESS, "tb/integration/tb_monitor_example.v", ZERO),
    t("tb_fault_injection", HARNESS, "tb/fault_injection/tb_fault_injection.v", ZERO),
] + [t("tb_benchmark_" + b, HARNESS, "tb/performance/tb_benchmark.v", ZERO, "bench", "tb_benchmark.BENCH=%d" % i)
     for i, b in enumerate(BENCHES)]

def command(test, tool):
    files = test["files"] + [test["tb"]]
    if tool == "iverilog":
        cmd = ["iverilog", "-g2012", "-Wall"] + INC + test["flags"]
        if test["param"]:
            cmd += ["-P" + test["param"]]
        return ["%s" % c for c in cmd] + ["-o", "sim/%s.vvp" % test["name"]] + files
    cmd = [sys.executable, "tools/rtl_interp/tbsim.py"] + INC + test["flags"]
    if test["param"]:
        cmd += ["-P" + test["param"]]
    return cmd + files

def main(argv=None):
    ap = argparse.ArgumentParser()
    ap.add_argument("--tool", default="auto", choices=["auto", "iverilog", "interp"])
    ap.add_argument("--group", default="default", choices=["default", "original", "new", "bench", "all"])
    ap.add_argument("names", nargs="*")
    args = ap.parse_args(argv)

    tool = args.tool
    if tool == "auto":
        tool = "iverilog" if shutil.which("iverilog") and shutil.which("vvp") else "interp"
    if tool == "iverilog" and not (shutil.which("iverilog") and shutil.which("vvp")):
        print("ERROR: iverilog/vvp not found on PATH")
        return 2
    print("tool: %s" % ("Icarus Verilog" if tool == "iverilog" else "project interpreter (tools/rtl_interp/tbsim.py, not Icarus)"))

    selected = [x for x in TESTS if (not args.names or x["name"] in args.names) and
                (args.names or args.group == "all" or x["group"] == args.group or
                 (args.group == "default" and x["group"] in ("original", "new")))]
    for n in args.names:
        if n not in [x["name"] for x in TESTS]:
            print("ERROR: unknown test " + n)
            return 2
    os.makedirs("sim/logs", exist_ok=True)
    os.makedirs("reports", exist_ok=True)
    rows, failed = [], 0
    for test in selected:
        name = test["name"]
        start = time.time()
        log = "sim/logs/%s.log" % name
        status, summary = "PASS", ""
        with open(log, "w") as fh:
            if tool == "iverilog":
                comp = subprocess.run(command(test, tool), stdout=fh, stderr=subprocess.STDOUT)
                if comp.returncode != 0:
                    status = "COMPILE FAIL"
                else:
                    run = subprocess.run(["vvp", "sim/%s.vvp" % name], stdout=fh, stderr=subprocess.STDOUT)
                    if run.returncode != 0:
                        status = "SIM ERROR"
            else:
                run = subprocess.run(command(test, tool), stdout=fh, stderr=subprocess.STDOUT)
                if run.returncode != 0:
                    status = "SIM ERROR"
        text = open(log, errors="replace").read()
        lines = text.splitlines()
        if status == "PASS" and ("RESULT: FAIL" in text or "RESULT: PASS" not in text):
            status = "FAIL"
        summ = [l for l in lines if l.startswith("[tb_")]
        summary = summ[-1] if summ else (lines[-1] if lines else "")
        if status != "PASS":
            failed += 1
            print("".join(l + "\n" for l in lines[-15:]))
        print("%-28s %-13s %5.1fs  %s" % (name, status, time.time() - start, summary))
        rows.append((name, status, summary))
    with open("reports/regression_summary.md", "w") as fh:
        fh.write("# Regression summary\n\nTool: %s\n\n| Test | Result | Summary |\n|---|---|---|\n" %
                 ("Icarus Verilog" if tool == "iverilog" else "project interpreter, not Icarus"))
        for r in rows:
            fh.write("| %s | %s | %s |\n" % r)
    print("%d of %d passed" % (len(rows) - failed, len(rows)))
    return 1 if failed else 0

if __name__ == "__main__":
    sys.exit(main())
