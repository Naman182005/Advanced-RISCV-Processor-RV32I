#!/usr/bin/env bash
cd "$(dirname "$0")/.." || exit 1
mkdir -p sim

run_test() {
    top=$1
    rtl=$2
    flags=$3
    extra=$4
    tag=${5:-$top}

    echo "=== $tag ==="
    if ! iverilog -g2012 -Wall -I rtl $flags -o "sim/$tag.vvp" "rtl/$rtl" $extra "tb/unit/$top.v"; then
        echo "COMPILE FAILED: $tag"
        exit 1
    fi

    if ! vvp "sim/$tag.vvp" > "sim/$tag.log"; then
        cat "sim/$tag.log"
        echo "SIMULATION ERROR: $tag"
        exit 1
    fi
    cat "sim/$tag.log"

    if grep -q "RESULT: FAIL" "sim/$tag.log" || ! grep -q "RESULT: PASS" "sim/$tag.log"; then
        echo "--> $tag FAILED"
        exit 1
    fi
    echo "--> $tag PASSED"
    echo
}

run_test tb_alu                    alu.v                    ""               ""
run_test tb_immediate_generator    immediate_generator.v    ""               ""
run_test tb_program_counter        program_counter.v        ""               ""
run_test tb_register_file          register_file.v          "-DSIM_ZERO_REGS" ""
run_test tb_decoder                decoder.v                ""               ""
run_test tb_forwarding_unit        forwarding_unit.v        ""               ""
run_test tb_hazard_detection_unit  hazard_detection_unit.v  ""               "rtl/decoder.v"

run_test tb_pipeline_registers     if_id_reg.v              ""               "rtl/id_ex_reg.v rtl/ex_mem_reg.v rtl/mem_wb_reg.v rtl/clock_gate.v"
run_test tb_custom_alu_extension   custom_alu_extension.v   ""               ""
run_test tb_riscv_core             riscv_core.v             "-DSIM_ZERO_REGS -I tb/test_programs -Ptb_riscv_core.LOW_POWER=0" "rtl/reset_sync.v rtl/program_counter.v rtl/if_id_reg.v rtl/decoder.v rtl/immediate_generator.v rtl/register_file.v rtl/hazard_detection_unit.v rtl/id_ex_reg.v rtl/forwarding_unit.v rtl/alu.v rtl/custom_alu_extension.v rtl/branch_unit.v rtl/ex_mem_reg.v rtl/mem_wb_reg.v rtl/perf_counters.v rtl/clock_gate.v tb/models/sim_imem.v tb/models/sim_dmem.v" tb_riscv_core_baseline
run_test tb_perf_counters          perf_counters.v          ""               ""
run_test tb_clock_gate             clock_gate.v             ""               ""
run_test tb_riscv_core             riscv_core.v             "-DSIM_ZERO_REGS -I tb/test_programs -Ptb_riscv_core.LOW_POWER=1" "rtl/reset_sync.v rtl/program_counter.v rtl/if_id_reg.v rtl/decoder.v rtl/immediate_generator.v rtl/register_file.v rtl/hazard_detection_unit.v rtl/id_ex_reg.v rtl/forwarding_unit.v rtl/alu.v rtl/custom_alu_extension.v rtl/branch_unit.v rtl/ex_mem_reg.v rtl/mem_wb_reg.v rtl/perf_counters.v rtl/clock_gate.v tb/models/sim_imem.v tb/models/sim_dmem.v" tb_riscv_core_low_power
run_test tb_low_power_activity     riscv_core.v             "-DSIM_ZERO_REGS -I tb/test_programs" "rtl/reset_sync.v rtl/program_counter.v rtl/if_id_reg.v rtl/decoder.v rtl/immediate_generator.v rtl/register_file.v rtl/hazard_detection_unit.v rtl/id_ex_reg.v rtl/forwarding_unit.v rtl/alu.v rtl/custom_alu_extension.v rtl/branch_unit.v rtl/ex_mem_reg.v rtl/mem_wb_reg.v rtl/perf_counters.v rtl/clock_gate.v tb/models/sim_imem.v tb/models/sim_dmem.v"

echo "ALL UNIT TESTS PASSED"
exit 0
