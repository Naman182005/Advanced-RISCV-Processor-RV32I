# Verification results (upgrade)

All results below were produced in this session by running the RTL and testbenches in this repository, from the final tree. The logs are in `sim/logs/` and `reports/`.

## Which tool ran the tests

**Icarus Verilog was not available and could not be installed. None of the results below are Icarus results.** The testbenches were executed by `tools/rtl_interp/tbsim.py`, an event-driven two-state Verilog runner written on top of the interpreter your project already contained. It is not a conforming simulator (no X/Z, its own `$random`, accepts some code Icarus may reject). Calibration:

- The seven suites you verified under Icarus (ALU, immediate generator, PC, register file, decoder, forwarding, hazard detection) were run unmodified and reproduce your Icarus check counts exactly: 16,053 / 12,569 / 1,038 / 6,164 / 415,715 / 105,622 / 96,574, all with 0 failures.
- Testbenches that had never been compiled (`tb_riscv_core`, `tb_low_power_activity`, `tb_pipeline_registers`, `tb_custom_alu_extension`, `tb_perf_counters`, `tb_clock_gate`) now ran and passed here.
- `scripts/regress.py --tool iverilog` runs the same list under Icarus when it is installed. That has **not** been run.

## Results

`scripts/regress.py --group all`: 31 of 31 passed (14 original, 10 new, 7 benchmark runs). Total checks counted in the summary lines: 1857884.

| Test | Result | Summary |
|---|---|---|
| tb_alu | PASS | [tb_alu] checks=16053 failures=0 |
| tb_immediate_generator | PASS | [tb_immediate_generator] checks=12569 failures=0 |
| tb_program_counter | PASS | [tb_program_counter] checks=1038 failures=0 |
| tb_register_file | PASS | [tb_register_file] checks=6164 failures=0 |
| tb_decoder | PASS | [tb_decoder] checks=415715 failures=0 |
| tb_forwarding_unit | PASS | [tb_forwarding_unit] checks=105622 failures=0 |
| tb_hazard_detection_unit | PASS | [tb_hazard_detection_unit] checks=96574 failures=0 |
| tb_pipeline_registers | PASS | [tb_pipeline_registers] checks=55674 failures=0 |
| tb_custom_alu_extension | PASS | [tb_custom_alu_extension] checks=40124 failures=0 |
| tb_riscv_core_baseline | PASS | [tb_riscv_core] programs=135 instructions=5422 reference_cycles=6984 checks=416369 failures=0 |
| tb_perf_counters | PASS | [tb_perf_counters] checks=7131 failures=0 cpi_x1000=1808 |
| tb_clock_gate | PASS | [tb_clock_gate] checks=6970 failures=0 gclk_edges=1240 |
| tb_riscv_core_low_power | PASS | [tb_riscv_core] programs=135 instructions=5422 reference_cycles=6984 checks=416369 failures=0 |
| tb_low_power_activity | PASS | [tb_low_power_activity] programs=24 checks=81626 failures=0 |
| tb_branch_predictor | PASS | [tb_branch_predictor] checks=826 failures=0 |
| tb_perf_monitor | PASS | [tb_perf_monitor] checks=1673 failures=0 |
| tb_hazard_monitor | PASS | [tb_hazard_monitor] checks=2001 failures=0 |
| tb_csr | PASS | [tb_csr] checks=131098 failures=0 |
| tb_regfile_parity | PASS | [tb_regfile_parity] checks=2081 failures=0 |
| tb_fault_unit | PASS | [tb_fault_unit] checks=26 failures=0 |
| tb_power_modes | PASS | [tb_power_modes] checks=1291 failures=0 |
| tb_upgraded_core | PASS | [tb_upgraded_core] programs=41 checks=40349 failures=0 |
| tb_monitor_example | PASS | [tb_monitor_example] checks=9 failures=0 |
| tb_fault_injection | PASS | [tb_fault_injection] checks=93 failures=0 |
| tb_benchmark_arith | PASS | [tb_benchmark arith] checks=16 failures=0 |
| tb_benchmark_custom | PASS | [tb_benchmark custom] checks=16 failures=0 |
| tb_benchmark_branch | PASS | [tb_benchmark branch] checks=16 failures=0 |
| tb_benchmark_loop | PASS | [tb_benchmark loop] checks=16 failures=0 |
| tb_benchmark_loadstore | PASS | [tb_benchmark loadstore] checks=112 failures=0 |
| tb_benchmark_hazard | PASS | [tb_benchmark hazard] checks=25 failures=0 |
| tb_benchmark_mixed | PASS | [tb_benchmark mixed] checks=238 failures=0 |

## Other executed checks

| Check | Result |
|---|---|
| Original interpreter suite (`tools/rtl_interp/run_all.sh`) on the upgraded RTL | validation 370,497 checks / 0 failures; unit models 38,073 / 0; core system 135 programs, 824,389 checks / 0; mutation check 17 of 17 detected; activity comparison 0 lockstep mismatches |
| Mutation check on the new logic (`tools/rtl_interp/tests/mutation_check_new.py`) | 20 of 20 seeded faults detected. The first run detected 17 of 20; the survivors exposed three test gaps (halt-mode retirement, strict activity reduction, flush counter through the CSR path), which were closed and the run repeated |
| Original mutation check | needed two patterns updated because the lines they match were edited; then 17 of 17 |

## What each new test shows

| Test | Feature | Notes |
|---|---|---|
| `tb_branch_predictor` | Predictor unit | 2-bit hysteresis, tags, target change, false-taken recovery, flush, disable, reset |
| `tb_perf_monitor` | Counters | 600 random cycles against a model, narrow width to hit wrap-around, inhibit, clear, 64-bit carry |
| `tb_hazard_monitor` | Hazard records | 2,000 random cycles against the definition, kill on halt |
| `tb_csr` | CSR decode and registers | All 4,096 addresses x 8 funct3 x zero/non-zero source for legality; read mux; CSRRW/S/C; strobes |
| `tb_regfile_parity` | Parity | Every bit of every register on both ports; double-bit errors are not detected (documented limit) |
| `tb_fault_unit` | Fault pipeline | Unit level: IF to MEM carry through a stall, flush, set-versus-clear, halt |
| `tb_power_modes` | Power controls | Same behaviour in three modes; clock edges and toggles strictly lower |
| `tb_upgraded_core` | Whole core, 41 programs | Reference, bimodal-16, gshare-4 (heavy aliasing), bimodal-2 with `LOW_POWER=0`, and a core whose predictor tables are randomised during the run. All must produce the same commit stream, store stream, registers and memory as the reference, and every counter is checked against an independent event model. Mid-program reset included |
| `tb_monitor_example` | CSR from software | Assembly example reads the monitors |
| `tb_fault_injection` | Fault detection | Software counters, `mcountinhibit`, clear strobe, illegal CSR accesses, single-bit injection at all 32 positions, unread errors not reported, halt mode (no memory write, no retire, sticky, reset releases) |
| `tb_benchmark_*` | Benchmarks | See `docs/BENCHMARKS.md` |

## Not tested

- Compilation or simulation under Icarus Verilog; synthesis; timing; area; power.
- Instruction-memory and data-memory parity at core level (the memory models carry no parity; only `fault_unit` is tested for these paths).
- SystemVerilog assertions (the toolchain available does not support them).
- Gate-level behaviour of the clock-gate latch; X-propagation.
- A deliberately wrong recovery PC made the integration test hang until the timeout rather than fail cleanly. That counts as detected, but it is a poor failure mode in the testbench.
