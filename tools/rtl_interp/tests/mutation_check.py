import os, sys, shutil, subprocess, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))

MUTATIONS = [
    ("rtl/alu.v", "`ALU_SRA:  result = a_signed >>> shamt;", "`ALU_SRA:  result = a >> shamt;", "run_core_system.py"),
    ("rtl/hazard_detection_unit.v", "assign load_use_stall = load_use_hazard & ~redirect_taken;", "assign load_use_stall = 1'b0;", "run_core_system.py"),
    ("rtl/program_counter.v", "pc <= RESET_VECTOR", "pc <= 0", "validate_interpreter.py"),
    ("rtl/custom_alu_extension.v", "(a[31] == b[31])", "(a[30] == b[30])", "run_core_system.py"),
    ("rtl/forwarding_unit.v", "FWD_MEMWB", "FWD_REGFILE", "run_core_system.py"),
    ("rtl/branch_unit.v", "{jalr_sum[31:1], 1'b0}", "jalr_sum", "run_core_system.py"),
    ("rtl/riscv_core.v", ".enable(id_ex_data_enable),", ".enable(1'b0),", "run_core_system.py"),
    ("rtl/riscv_core.v", ".enable(regfile_write_enable),", ".enable(1'b0),", "run_core_system.py"),
    ("rtl/riscv_core.v", "wire branch_active = id_ex_valid & (id_ex_branch | id_ex_jalr);", "wire branch_active = id_ex_valid & id_ex_branch;", "run_core_system.py"),
    ("rtl/riscv_core.v", "wire custom_active = id_ex_valid & (id_ex_res_sel == `RES_CUSTOM);", "wire custom_active = 1'b0;", "run_core_system.py"),
    ("rtl/riscv_core.v", ".data_en((LOW_POWER != 0) ? ex_mem_valid : 1'b1),", ".data_en(1'b0),", "run_core_system.py"),
    ("rtl/riscv_core.v", ".flush(flush_if_id | stop),", ".flush(1'b0),", "run_core_system.py"),
    ("rtl/clock_gate.v", "if (!clk)", "if (1'b1)", "run_unit_models.py"),
    ("rtl/mem_wb_reg.v", "if (data_en) begin", "if (1'b1) begin", "run_unit_models.py"),
    ("rtl/id_ex_reg.v", "end else if (clear) begin", "end else if (1'b0) begin", "run_unit_models.py"),
    ("rtl/if_id_reg.v", "else if (flush)", "else if (1'b0)", "run_unit_models.py"),
    ("rtl/perf_counters.v", "if (redirect_taken)", "if (retire)", "run_unit_models.py"),
]

def main():
    caught = 0
    work = tempfile.mkdtemp()
    for i, (path, old, new, script) in enumerate(MUTATIONS):
        d = os.path.join(work, "m%d" % i)
        shutil.copytree(os.path.join(ROOT, "rtl"), os.path.join(d, "rtl"))
        shutil.copytree(os.path.join(ROOT, "tools"), os.path.join(d, "tools"))
        target = os.path.join(d, path)
        text = open(target).read()
        if old not in text:
            print("mutation %2d: pattern not found in %s" % (i, path))
            continue
        open(target, "w").write(text.replace(old, new, 1))
        args = [sys.executable, os.path.join("tests", script)]
        if script == "run_core_system.py":
            args += ["10", "both"]
        r = subprocess.run(args, cwd=os.path.join(d, "tools", "rtl_interp"), capture_output=True, text=True)
        detected = r.returncode != 0
        caught += int(detected)
        print("mutation %2d: %-28s %-48s -> %s" % (i, path, old[:48].replace("\n", " "), "DETECTED" if detected else "NOT DETECTED"))
    shutil.rmtree(work, ignore_errors=True)
    print("[mutation check] mutations=%d detected=%d" % (len(MUTATIONS), caught))
    print("RESULT: PASS" if caught == len(MUTATIONS) else "RESULT: FAIL")
    sys.exit(0 if caught == len(MUTATIONS) else 1)

main()
