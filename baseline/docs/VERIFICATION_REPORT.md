# Verification report

Interpreter-based verification is kept separate from Icarus verification. Details and logs: `docs/TEST_RESULTS.md`, `reports/interpreter/`.

## Stage table

| Stage | Module or feature | Tool | Compilation | Simulation | Checks | Failures | Evidence | Remaining limitations |
|---|---|---|---|---|---|---|---|---|
| 1 | Environment inspection | shell | n/a | n/a | n/a | n/a | `reports/STATUS.md` | iverilog, vvp, gtkwave, yosys, sta, verilator absent; apt, pip (DNS to pypi.org fails) and GitHub unreachable |
| 2 | Architecture and ISA | review, interpreter | n/a | n/a | n/a | n/a | `docs/ARCHITECTURE.md`, `docs/ISA_EXTENSIONS.md` | none beyond below |
| 3 | ALU, immediate generator, PC, register file | Icarus (owner) | pass | pass | 35,824 | 0 | owner-reported | log not in this ZIP |
| 4 | Decoder | Icarus (owner) | pass | pass | 415,715 | 0 | owner-reported | same |
| 5 | Forwarding, hazard detection | Icarus (owner) | pass | pass | 202,196 | 0 | owner-reported | same |
| 3-5 | Same modules, calibration of interpreter | interpreter | n/a | pass | 370,497 | 0 | `validate_interpreter.log` | not Icarus |
| 6 | Pipeline registers, custom ALU, branch unit | interpreter | n/a | pass | 38,073 | 0 | `unit_models.log` | testbenches not compiled |
| 6 | Core, both configurations | interpreter | n/a | pass | 824,389 | 0 | `core_system.log` | `tb_riscv_core.v` not compiled since `dist` fix |
| 7 | Performance counters | interpreter | n/a | pass | within the above | 0 | `core_system.log` PERF lines | `tb_perf_counters.v` not run; overflow behaviour tested only in model checks |
| 8 | Clock gate, enables, isolation, LOW_POWER 0/1 | interpreter | n/a | pass | within the above | 0 | `core_system.log`, `activity_comparison.log` | latch and X behaviour not tested |
| 9 | Yosys synthesis | none | n/a | not run | n/a | n/a | `docs/SYNTHESIS_RESULTS.md` | no Yosys |
| 10 | Timing, area, power | none | n/a | not run | n/a | n/a | same | no OpenSTA, no Liberty |
| 11 | Baseline vs optimized | interpreter | n/a | pass | 0 lockstep mismatches | 0 | `activity_comparison.log` | activity only |
| 12 | Regression, waveforms, docs, ZIP | interpreter | n/a | pass | n/a | 0 | `waves/*.vcd`, logs | no Icarus logs or VCDs |

Interpreter mutation check: 17 of 17 seeded faults detected (`mutation_check.log`).

## Corrections recorded

| Change | Reason | Rerun |
|---|---|---|
| `dist` renamed `skip_words`, `before` renamed `edges_before` | SystemVerilog keywords under `-g2012` | not re-run on Icarus |
| Testbench timing races fixed in pipeline-register, perf-counter and clock-gate testbenches | found by review | not re-run on Icarus |

No RTL defect was found by any executed run.

## Known limitations

- The interpreter is a custom two-state tool. It does not run the Verilog testbenches, and it models no X, Z, delays or latch timing.
- No Icarus log, Icarus VCD, synthesis netlist, timing, area or power result exists.
