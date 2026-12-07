import os
import shutil
import subprocess
import sys
import tempfile

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", ".."))

MUTATIONS = [
    ("rtl/branch_predictor.v", "assign ex_correct_pc = ex_taken ? ex_target : (ex_pc + 32'd4);", "assign ex_correct_pc = ex_taken ? ex_target : (ex_pc + 32'd8);", "tb_branch_predictor"),
    ("rtl/branch_predictor.v", "(ex_taken & (ex_target != ex_pred_target))", "1'b0", "tb_branch_predictor"),
    ("rtl/branch_predictor.v", "(old_counter == 2'b11) ? 2'b11 : old_counter + 2'b01", "old_counter + 2'b01", "tb_branch_predictor"),
    ("rtl/branch_predictor.v", "(btb_tag[if_index] == if_pc[31:INDEX_BITS+2])", "1'b1", "tb_branch_predictor"),
    ("rtl/perf_monitor.v", "if (ev_retire && !inhibit[2])", "if (!inhibit[2])", "tb_perf_monitor"),
    ("rtl/perf_monitor.v", "cnt_flush <= cnt_flush + 1'b1;", "cnt_flush <= cnt_flush;", "tb_perf_monitor"),
    ("rtl/hazard_monitor.v", "wb_record  <= mem_kill ? 12'd0 : mem_record;", "wb_record  <= mem_record;", "tb_hazard_monitor"),
    ("rtl/hazard_monitor.v", "ex_valid & ex_branch & ~ex_mispredict,", "ex_valid & ex_branch,", "tb_hazard_monitor"),
    ("rtl/csr_file.v", "(funct3[1:0] == 2'b01) | (src_field != 5'd0)", "1'b1", "tb_csr"),
    ("rtl/csr_decoder.v", "assign csr_valid    = is_csr & known & (writable | ~writes);", "assign csr_valid    = is_csr & known;", "tb_csr"),
    ("rtl/regfile_parity.v", "parity[rd_addr] <= ^rd_data;", "parity[rd_addr] <= ~^rd_data;", "tb_regfile_parity"),
    ("rtl/regfile_parity.v", "& ~(write_en & (rd_addr == rs1_addr))", "", "tb_regfile_parity"),
    ("rtl/fault_unit.v", "status <= (status & ~status_clear) | new_status;", "status <= (status | new_status);", "tb_fault_unit"),
    ("rtl/fault_unit.v", "if (halt_now)\n                halted <= 1'b1;", "if (1'b0)\n                halted <= 1'b1;", "tb_fault_unit"),
    ("rtl/riscv_core.v", "assign csr_stall      = d_csr & (id_ex_valid | ex_mem_valid)", "assign csr_stall      = d_csr & 1'b0 & (id_ex_valid | ex_mem_valid)", "tb_monitor_example"),
    ("rtl/riscv_core.v", "assign dmem_we    = ex_mem_valid & ex_mem_mem_write & ~(mem_carried_fault & fault_ctrl[3]);", "assign dmem_we    = ex_mem_valid & ex_mem_mem_write;", "tb_fault_injection"),
    ("rtl/riscv_core.v", ".mem_valid(ex_mem_valid & ~halt_now),", ".mem_valid(ex_mem_valid),", "tb_fault_injection"),
    ("rtl/riscv_core.v", "wire iso_on = (LOW_POWER != 0) & iso_enable;", "wire iso_on = (LOW_POWER != 0);", "tb_power_modes"),
    ("rtl/riscv_core.v", "wire id_ex_data_enable = d_valid & ~(bubble_gate_enable & id_ex_bubble);", "wire id_ex_data_enable = d_valid;", "tb_power_modes"),
    ("rtl/riscv_core.v", ".ev_flush(wb_flush),", ".ev_flush(1'b0),", "tb_monitor_example"),
]

def main():
    caught, skipped = 0, 0
    work = tempfile.mkdtemp()
    for i, (path, old, new, test) in enumerate(MUTATIONS):
        d = os.path.join(work, "m%d" % i)
        for sub in ("rtl", "tb", "tools", "scripts", "synthesis", "programs"):
            shutil.copytree(os.path.join(ROOT, sub), os.path.join(d, sub))
        target = os.path.join(d, path)
        text = open(target).read()
        if old not in text:
            print("mutation %2d: pattern not found in %s: %s" % (i, path, old[:50]))
            skipped += 1
            continue
        open(target, "w").write(text.replace(old, new, 1))
        try:
            r = subprocess.run([sys.executable, "scripts/regress.py", "--tool", "interp", test], cwd=d,
                               capture_output=True, text=True, timeout=300)
            detected = r.returncode != 0
            how = "FAIL" if detected else "passed"
        except subprocess.TimeoutExpired:
            detected, how = True, "TIMEOUT"
        caught += int(detected)
        print("mutation %2d: %-24s %-48s %-20s -> %s" % (i, path, old[:46].replace("\n", " "), test,
                                                           "DETECTED (%s)" % how if detected else "NOT DETECTED"))
        shutil.rmtree(d, ignore_errors=True)
    shutil.rmtree(work, ignore_errors=True)
    print("[mutation check, new logic] mutations=%d detected=%d not_applied=%d" % (len(MUTATIONS), caught, skipped))
    ok = caught == len(MUTATIONS)
    print("RESULT: PASS" if ok else "RESULT: FAIL")
    sys.exit(0 if ok else 1)

main()
