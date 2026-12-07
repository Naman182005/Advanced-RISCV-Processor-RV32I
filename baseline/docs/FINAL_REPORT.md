# Final project report

## Scope

Low-Power 32-bit Five-Stage Pipelined RISC-V Processor with Custom ISA Extensions. Phases 1 and 2 produced the specification. Phases 3 to 12 produced the implementation, verification, low-power architecture, synthesis preparation and documentation.

## Phase status

| Phase | Deliverable | Status |
|---|---|---|
| 3 | ALU, immediate generator, PC, register file | Verified (owner, Icarus) |
| 4 | Decoder | Verified (owner, Icarus) |
| 5 | Forwarding unit, hazard detection unit | Verified (owner, Icarus) |
| 6 | Pipeline registers, custom extension, branch unit, core, memory models | RTL **Interpreted**: 135 programs, 824,389 checks, 0 failures. Testbenches Written. Owner's first run passed pipeline-register and custom-extension suites; core suite did not compile (`dist`, fixed, not re-run) |
| 7 | Performance counters | RTL **Interpreted**, counters checked every cycle. `tb_perf_counters.v` Written |
| 8 | Clock gate, enables, operand isolation, `LOW_POWER` | RTL **Interpreted**, both configurations lockstep-identical. `tb_clock_gate.v`, `tb_low_power_activity.v` Written. Latch behaviour not modelled |
| 9 | Yosys and OpenSTA scripts, SDC, source list | Written, not executed |
| 10 | Timing, area, power analysis | **Not run**: no Yosys, OpenSTA or Liberty. No numbers exist |
| 11 | Baseline versus optimized | Activity comparison **measured through the interpreter** (toggles, not power). Timing, area and power comparison not run |
| 12 | Documentation, diagrams, interview preparation | Written. Diagram `reference_program_timing.png` is model-derived and labelled; `reference_program_rtl_trace.png` and `waves/*.vcd` come from the interpreter |

## Why some work is not marked Verified

Verified means an Icarus run. This environment had no HDL simulator, no synthesis tool and no way to install one. To get real execution evidence anyway, the real RTL was run through a purpose-built interpreter (`tools/rtl_interp/`), calibrated against the owner's verified Phase 3 to 5 modules (370,497 checks, 0 failures) and checked by mutation testing (17 of 17 seeded faults detected). That evidence is labelled Interpreted. It found no RTL defect. It cannot exercise the Verilog testbenches, X-propagation or latch timing.

## Design decisions

- Parameter-selected baseline and optimized designs from one source, so equivalence can be tested by lockstep simulation rather than argued.
- A commit interface in the core so verification observes real retirements rather than a testbench-side shadow of the pipeline.
- Timing expectations from a per-instruction recurrence instead of a formula, validated against the Phase 2 reference program.
- Control flops reset, data flops not reset, so data registers can be gated and enabled without correctness risk.
- Verified Phase 3 to 5 modules were not modified. Integration changes were confined to new modules and the new core.

## Changes after the first Windows run

| Change | Reason |
|---|---|
| `dist` renamed to `skip_words` in `tb_riscv_core.v` | `dist` is a SystemVerilog keyword under `-g2012` |
| All identifiers in all files scanned against the SystemVerilog keyword list | Prevent the same class of error elsewhere. One further keyword (`before`) was found in a new testbench and renamed before delivery |

## Evidence still needed from a machine with the tools

1. Run `scripts\run_unit_tests.bat`. This is the first compile of the new testbenches and the most likely place for a first-run failure.
2. Run `scripts\summarize_results.ps1` and paste the result into `docs/TEST_RESULTS.md`.
3. Generate Icarus waveforms and compare with `waves/`.
4. Run `synthesis\run_synthesis.ps1 -Liberty <cells.lib>` with Yosys, OpenSTA and a Liberty library, then read `reports/`.
5. Update status labels only from those results.
