# Verification methodology

## Execution status

See `docs/TEST_RESULTS.md`. The Phase 3 to 5 suites were run under Icarus by the owner. The Phase 6 to 8 RTL was executed by the project interpreter (`tools/rtl_interp/`), calibrated against the verified modules and mutation-tested. The Phase 6 to 8 Verilog testbenches have not been compiled or run.

## Levels

1. Unit tests for every combinational and sequential block. Each is self-checking, prints `RESULT: PASS` or `RESULT: FAIL`, counts checks and failures, and writes a VCD file to `sim/`.
2. A system test (`tb_riscv_core`) that runs whole programs on the core and compares every observable effect with an independent model.
3. An equivalence test (`tb_low_power_activity`) that runs the baseline and low-power cores in lockstep.

## Unit tests

| Suite | Content |
|---|---|
| tb_alu, tb_immediate_generator, tb_program_counter, tb_register_file | Directed and random tests of the Phase 3 blocks |
| tb_decoder | Every opcode and funct combination, illegal encodings, control contract |
| tb_forwarding_unit, tb_hazard_detection_unit | Exhaustive and directed input sweeps |
| tb_pipeline_registers | Reset, flush, stall, bubble, valid and illegal propagation, data enables, gated data clock, seeded random against a cycle-accurate model |
| tb_custom_alu_extension | Phase 2 vectors, saturation boundaries, all single-bit CPOP cases, 20,000 random cases |
| tb_perf_counters | Every counter against a model each cycle, asynchronous clear, wrap-around of a narrow instance |
| tb_clock_gate | No pulse created or truncated by enable changes while the clock is high, test enable, exact pulse width, 2,000 random cycles |

## System test

- **Reference model.** The testbench contains an instruction-set model written from the RISC-V specification and the custom-instruction definition. It executes each program and produces the architectural trace: which register each instruction writes and with what value, which stores occur, and the final register and memory state.
- **Timing model.** Cycle expectations come from a per-instruction recurrence, not from a closed-form formula. With `F` the cycle in which an instruction is fetched, it writes back in cycle `F + 4 + stall`, where `stall` is 1 when it depends on the immediately preceding load. The next fetch is at `F + 1 + stall`, or `F + 3 + stall` after a taken redirect. The recurrence reproduces the Phase 2 reference program: write-back in cycles 5, 6, 7, 8, 9, 11, 12, 13 and 16, one stall, one redirect.
- **Commit checking.** Every retirement and illegal event is checked for kind, destination register, written value and cycle number against the model. Every store is checked for address, data and cycle. The performance counters are checked against the observed events every cycle.
- **Termination and drain.** The test ends only after the last expected instruction has retired. It then runs 14 further cycles and checks that registers and memory still match, that no illegal event or store occurs, and that no stall or redirect occurs.
- **Programs.** About 15 directed programs (reference program, ALU operations, both forwarding paths, load-use cases, all six branch types taken and not taken, JAL and JALR, back-to-back redirects, x0 handling, SADD and CPOP, illegal instructions, load/store sequences) and 120 seeded random programs of 48 instructions with a high density of register dependences.
- **Configurations.** The suite is built twice, once with `LOW_POWER=0` and once with `LOW_POWER=1`, so any difference between the configurations shows up as a failure in only one of them.

## Equivalence test

`tb_low_power_activity` instantiates both configurations on identical memories and compares, every cycle, the fetch address, retire and illegal flags, committed register writes, store address and data, and all five performance counters. After each program it compares all registers and the first 64 words of data memory.

## Test programs

`tb/test_programs/asm.vh` is a function library that encodes instructions (`a_addi`, `a_lw`, `a_beq`, `a_sadd` and so on), so programs in the testbenches read as assembly.

## Honest limits

- Coverage is measured by what the tests exercise, not by a coverage tool.
- The model and the RTL were written by the same author. An error in a shared misunderstanding of the specification would not be caught. The custom instruction semantics and the Phase 2 reference program provide independent anchors.
- Unaligned accesses, byte and halfword accesses, CSRs and exceptions are outside the design and untested.
