# Interview preparation

Short answers to the questions an RTL or VLSI interviewer is likely to ask about this project. Everything stated here is something you can point to in the source.

## 30-second summary

A 32-bit, five-stage pipelined RISC-V core (RV32I subset) with two custom instructions: SADD (signed saturating add) and CPOP (population count). It has full data forwarding, load-use stall detection, branch resolution in EX with a two-cycle penalty, hardware performance counters, and low-power features (clock gating, register enables, operand isolation) selectable by a parameter, so the baseline and optimized designs come from the same source. Verification is self-checking: unit tests for every block, a system test against an instruction-set model with a timing model, and a lockstep equivalence test between baseline and low-power cores.

## Architecture questions

**Why five stages?** It is the classic balance between clock period and hazard cost for a teaching-scale core, and it matches the RISC-V reference pipelines most interviewers know.

**Where are branches resolved and what does it cost?** In EX. A taken branch or jump flushes IF/ID and ID/EX, so the penalty is two cycles. Predict-not-taken is implicit. A branch predictor would cut the penalty and is listed as future work.

**How does forwarding work?** The forwarding unit compares the EX source register numbers with the destination of the instruction in EX/MEM and MEM/WB and selects the register file value, the EX/MEM result, or the write-back data. EX/MEM has priority because it is the newer value. Only valid, register-writing, non-x0 producers forward, and a load in EX/MEM never forwards its (not yet available) data.

**Why does a load-use hazard still stall?** The loaded data exists only at the end of MEM, one cycle after the dependent instruction wants it in EX. The hazard unit holds the PC and IF/ID for one cycle and inserts a bubble in ID/EX.

**What if a stall and a redirect coincide?** The redirect wins. The hazard unit masks the stall when a redirect is taken. This also cannot happen with a real load-use hazard because the instruction in EX cannot be both a load and a branch.

**How is the reset handled?** Asynchronous assert, synchronous release through a two-flop synchronizer, so every flop leaves reset in the same cycle and there is no recovery/removal violation from the external pin.

**Why do pipeline data registers have no reset?** Reset on data flops costs area and power and buys nothing, because every consumer is qualified by a valid or control bit that is reset. This also made the data registers eligible for clock gating.

## Custom instruction questions

**Why saturation?** Signal-processing code wants an add that clamps instead of wrapping. Overflow is detected when both operands have the same sign and the sum has the other sign. The result is clamped to `0x7FFFFFFF` or `0x80000000`.

**Why is CPOP's rs2 field required to be zero?** So the encoding space stays clean for future instructions; a non-zero field decodes as illegal.

**Which opcode did you use?** Custom-0 (`0001011`), the opcode space RISC-V reserves for vendor extensions.

## Verification questions

**How do you know the cycle counts are right?** The testbench derives them from a per-instruction recurrence for fetch, stall and redirect behaviour, not from a closed-form formula. The recurrence reproduces the Phase 2 reference program (write-backs in cycles 5, 6, 7, 8, 9, 11, 12, 13, 16). Each retirement is checked against its expected cycle.

**How do you know the program finished?** The test waits for the last expected retirement, then runs a drain window and checks that registers and memory do not change, no store or illegal event appears, and no stall or redirect happens.

**What would your verification miss?** The model and the RTL share an author. Misreading the specification the same way twice would pass. There is no formal proof and no coverage tool, only directed and random tests.

**How do you verify the clock gate?** `tb_clock_gate` checks that the gated clock never rises while the clock is low, never falls while the clock is high, always has the same pulse width as the clock, and that an enable change during the high phase neither creates nor cuts a pulse.

## Low-power questions

**Why not gate the clock combinationally?** An enable that changes while the clock is high would glitch the gated clock. The latch makes the enable transparent only while the clock is low.

**How do you prove the optimized design is the same design?** `tb_low_power_activity` runs both cores in lockstep on identical programs and compares every observable output every cycle plus final state.

**How much power does it save?** The testbench counts toggles and clock edges, which are a proxy only. A power number needs synthesis with a cell library and activity data. Do not quote a percentage until `reports/` has real results.

## Debugging stories to prepare

Write down your own versions from these real issues in the project history:

- A testbench used an identifier that is a SystemVerilog keyword under `-g2012` (`dist`) and failed to compile. Lesson: scan identifiers against the keyword list, and compile with the same flags as the runner.
- A pipeline register used `if (!rst_n || clear)` inside an asynchronous-reset block. That is not a clean synchronous clear and `clear` is not in the sensitivity list. It was restructured into `if (!rst_n) ... else if (clear) ... else ...`.
- A hazard output named `stall` did not match the interface spec and was renamed `load_use_stall`.
- An undeclared signal in a testbench was caught only at compile time on the real tool. Lesson: static scripts are not a substitute for the simulator.

## Questions to ask them

Do they gate clocks with library ICG cells or inferred latches? How do they close timing on the enable path of a clock gate?

## Limitations you should state yourself

Word-only loads and stores, no CSRs, interrupts or exceptions, no branch prediction, no caches, flip-flop register file, and no measured timing, area or power until the synthesis scripts are run with a cell library.
