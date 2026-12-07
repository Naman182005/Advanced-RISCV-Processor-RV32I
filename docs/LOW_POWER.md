# Low-power architecture

All mechanisms are controlled by the `LOW_POWER` parameter of `riscv_core`. `LOW_POWER = 0` is the baseline, `LOW_POWER = 1` is the optimized design. Both build from the same source and give identical architectural behaviour.

## Mechanisms

| Mechanism | Where | Effect |
|---|---|---|
| Clock gating of the register file | `clock_gate` in `riscv_core`, enable `mem_wb_valid & mem_wb_reg_write & (mem_wb_rd != 0)` | The 31 x 32 register array only sees a clock edge when a write is committed |
| Clock gating of the ID/EX data registers | `clock_gate`, enable `d_valid` | PC, operands, immediate and register numbers only load when a valid instruction is in ID |
| Register enable control | `data_en` on `ex_mem_reg` and `mem_wb_reg` data flops | Result, store data and load data only load for valid instructions |
| Operand isolation | AND masks in `riscv_core` on the ALU, custom unit and branch unit inputs | The unit inputs are held at zero when the instruction in EX does not use that unit |

Control flops (valid, illegal, reg_write and so on) are never gated.

## Why the gating is safe

- The clock gate is the standard latch-and-AND cell: the enable is captured while the clock is low and held while it is high, so a late enable change cannot truncate or create a pulse. `tb_clock_gate` checks exactly this.
- Every gating enable comes from registered signals or logic that settles before the next rising edge.
- Gated data registers only ever hold data that is never consumed while the matching `valid` is low, because every consumer is qualified by a valid or control bit.
- `clock_gate` has a `test_enable` input so scan or test can force the clock on.
- There is no combinational clock gating.

## Switching activity

`tb_low_power_activity` runs the baseline core and the optimized core in lockstep on 24 random programs. It checks that both produce the same commit stream, store stream, performance counters, final registers and final memory. It also counts bit toggles on the ALU, custom and branch operand nets, ID/EX data, EX/MEM result, and clock edges on the two gated clocks. The log lines start with `ACTIVITY` and `scripts/summarize_results.ps1` copies them into `reports/regression_summary.md`.

Toggle counts measured by running the real RTL through the project interpreter (24 programs, 0 lockstep mismatches) are in `docs/TEST_RESULTS.md`: register-file clock edges fall 76.4%, custom-unit operand toggles 86.8%, branch-unit operand toggles 77.2%, ALU operand toggles 13.5%, ID/EX data toggles 7.0%. These come from the interpreter, not from `tb_low_power_activity.v`, which has not been run. They are activity counts, not power.

## What is not measured

Toggle counts are a proxy for dynamic power. They are not a power number. Power, area and timing need a synthesis and STA run with a cell library (`docs/SYNTHESIS.md`). Clock gating adds a latch and an AND gate per domain, and the gating enable adds a timing path, so the gain has to be confirmed with real reports.
