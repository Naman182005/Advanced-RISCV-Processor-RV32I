# Test results and status

## Status labels

| Label | Meaning |
|---|---|
| Written | Source exists. Reviewed by reading only |
| Interpreted | The real RTL source was executed by the project's own two-state cycle-based interpreter (`tools/rtl_interp/`). This is not Icarus Verilog and not an event-driven simulator. The Verilog testbenches were not executed |
| Compiled / Simulated | The Verilog source was compiled or simulated by Icarus Verilog |
| Verified | Simulated by Icarus and passing. Only the owner's Windows runs qualify |
| Synthesized | Run through Yosys |

## What this environment had

| Tool | Available | Note |
|---|---|---|
| iverilog, vvp | No | not installed; apt, pip, GitHub and Docker are blocked by the network proxy |
| gtkwave | No | same |
| yosys | No | same |
| OpenSTA / sta | No | same |
| verilator | No | same |
| Liberty cell library | No | none on disk and no way to download one |
| Python 3 | Yes | used to build the interpreter |

Consequence: the Verilog testbenches (`tb/unit/*.v`) could not be compiled or run here. No synthesis, timing, area or power report exists. Those remain open and are listed under "Not executed".

## Owner-reported results (Icarus Verilog, Windows)

| Suite | Checks | Result | Status |
|---|---|---|---|
| tb_alu | 16,053 | 0 failures | Verified |
| tb_immediate_generator | 12,569 | 0 failures | Verified |
| tb_program_counter | 1,038 | 0 failures | Verified |
| tb_register_file | 6,164 | 0 failures | Verified |
| tb_decoder | 415,715 | 0 failures | Verified |
| tb_forwarding_unit | 105,622 | 0 failures | Verified |
| tb_hazard_detection_unit | 96,574 | 0 failures | Verified |
| tb_pipeline_registers | not recorded | passed in the first Phase 6 run | Source changed since (clock-gate and enable ports). Re-run required |
| tb_custom_alu_extension | not recorded | passed in the first Phase 6 run | Unchanged since. Re-run to confirm |
| tb_riscv_core | n/a | did not compile (`dist` is a SystemVerilog keyword) | `dist` renamed to `skip_words`. Not run since |

The seven Phase 3 to 5 suites total 653,735 checks with 0 failures.

## Interpreter-executed results (this environment, real RTL, not Icarus)

Reproduce with `tools/rtl_interp/run_all.ps1` (Windows, needs Python 3) or `tools/rtl_interp/run_all.sh`. Logs are in `reports/interpreter/`.

| Run | Checks | Failures | Log |
|---|---|---|---|
| Interpreter calibration against the verified Phase 3 to 5 modules (ALU, decoder, immediate generator, PC, register file, forwarding, hazard) | 370,497 | 0 | `validate_interpreter.log` |
| Mutation check of the interpreter-based tests (17 seeded RTL faults) | 17 of 17 detected | 0 undetected | `mutation_check.log` |
| Unit-level model checks on the Phase 6 to 8 modules (pipeline registers, custom ALU, branch unit, perf counters, clock gate) | 38,073 | 0 | `unit_models.log` |
| Core system run, `LOW_POWER=0` and `LOW_POWER=1` in lockstep, 135 programs (directed plus 120 random) | 824,389 | 0 | `core_system.log` |
| Activity comparison, 24 programs, lockstep | 0 mismatches | 0 | `activity_comparison.log` |

The core system run checks commit order, write data, memory traffic, final register state against an instruction-set model, per-cycle timing against the timing oracle, and the five performance counters every cycle.

### What these results do and do not show

- They show the RTL source, as written, behaves as specified under a two-state model, in both configurations, and that the two configurations are cycle-identical on every program run.
- Calibration reproduces behaviour the owner's Icarus runs verified, and 17 of 17 seeded faults were caught. That gives reasonable confidence in the interpreter, not proof.
- They do not show that the Verilog testbenches compile or pass. Testbench-level mistakes, such as races, syntax, or unsupported constructs, remain possible.
- X-propagation and reset-time X behaviour are not modelled. `-DSIM_ZERO_REGS` style X handling is untested.
- Gate-level behaviour of the latch-based clock gate is not modelled. Only its intended function is.

### Performance (measured through the interpreter, identical in both configurations)

| Program | Instructions | Cycles | CPI | Load-use stalls | Redirects |
|---|---|---|---|---|---|
| reference program | 9 | 16 | 1.777 | 1 | 1 |
| single instruction | 1 | 5 | 5.000 | 0 | 0 |
| alu ops | 26 | 30 | 1.153 | 0 | 0 |
| forward ex/mem | 5 | 9 | 1.800 | 0 | 0 |
| forward mem/wb | 6 | 10 | 1.666 | 0 | 0 |
| load use variants | 11 | 18 | 1.636 | 3 | 0 |
| load use branch | 6 | 13 | 2.166 | 1 | 1 |
| branch types | 20 | 36 | 1.800 | 0 | 6 |
| jumps | 8 | 20 | 2.500 | 0 | 4 |
| back to back redirects | 5 | 15 | 3.000 | 0 | 3 |
| x0 handling | 6 | 10 | 1.666 | 0 | 0 |
| custom ops | 13 | 18 | 1.384 | 1 | 0 |
| illegal instructions | 7 | 11 | 1.571 | 0 | 0 |
| loads and stores | 13 | 19 | 1.461 | 2 | 0 |
| two nops | 2 | 6 | 3.000 | 0 | 0 |
| random programs | 5303 | 6791 | 1.280 | 68 | 489 |

CPI is cycles divided by retired instructions, including the 4-cycle pipeline fill. The reference program gives 9 instructions in 16 cycles, matching the Phase 2 oracle.

### Switching activity, baseline versus low power (measured through the interpreter, 24 programs)

These are toggle and clock-edge counts of the real RTL signals. They are an activity proxy. They are not power and must not be quoted as power.

| Measure | Baseline | Low power | Reduction |
|---|---|---|---|
| alu operand toggles | 31428 | 27156 | 13.5% |
| custom operand toggles | 20878 | 2754 | 86.8% |
| branch operand toggles | 20878 | 4746 | 77.2% |
| id_ex data toggles | 53780 | 49969 | 7.0% |
| ex_mem result toggles | 18790 | 16190 | 13.8% |
| regfile clock edges | 6888 | 1621 | 76.4% |
| id_ex data clock edges | 6888 | 6638 | 3.6% |

## Waveforms

`waves/*.vcd` were written by the interpreter from the real RTL signals. They are not Icarus output and not model-derived charts. They open in GTKWave (`docs/gtkwave_core.tcl`). Icarus-produced waveforms still need to be generated on a machine with `vvp`.

| File | Content |
|---|---|
| reference_program_baseline.vcd | Phase 2 reference program, `LOW_POWER=0` |
| reference_program_low_power.vcd | same, `LOW_POWER=1` |
| custom_ops_low_power.vcd | SADD and CPOP program |
| load_use_variants_low_power.vcd | load-use stall cases |

## Not executed

| Item | Reason | Command to run it |
|---|---|---|
| Compile and run of all 14 testbench runs under Icarus | no iverilog | `scripts\run_unit_tests.bat` |
| Icarus waveforms | no vvp, gtkwave | `vvp sim\tb_riscv_core.vvp` after the runner, then `gtkwave -S docs\gtkwave_core.tcl` |
| Yosys synthesis, baseline and low power | no yosys, no Liberty | `synthesis\run_synthesis.ps1 -Liberty <cells.lib>` |
| Timing (setup, hold, minimum period) | no OpenSTA, no Liberty | same script |
| Area | no Yosys, no Liberty | same script |
| Power | no OpenSTA, no Liberty, no activity file | same script, then `reports\sta_power_*.rpt` |
| Baseline versus optimized timing, area, power | depends on the above | same script |

Nothing in this table has a number. No timing, area or power value in the documentation is measured.

## After you run on Windows

Run `scripts\run_unit_tests.bat`, then `scripts\summarize_results.ps1`. Paste the Icarus results into the owner table above and change the labels. If a testbench fails where the interpreter passed, the cause is in the testbench or in a construct the interpreter does not model, and it is worth reporting.
