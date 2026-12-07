# Architecture

![Block diagram](diagrams/block_diagram.png)

![Datapath](diagrams/datapath.png)

## Pipeline

| Stage | Work | Module(s) |
|---|---|---|
| IF | PC register, instruction fetch | `program_counter`, external instruction memory |
| ID | Decode, immediate, register read | `decoder`, `immediate_generator`, `register_file`, `hazard_detection_unit` |
| EX | Forwarding, ALU, custom ops, branch resolution, link value | `forwarding_unit`, `alu`, `custom_alu_extension`, `branch_unit` |
| MEM | Data memory access | external data memory |
| WB | Write-back select and register write | `mem_wb_reg`, `register_file` |

Pipeline registers: `if_id_reg`, `id_ex_reg`, `ex_mem_reg`, `mem_wb_reg`. Each splits into a control part (asynchronous reset, cleared on flush or bubble) and a data part (no reset).

## Memory interface

Harvard, zero wait state, combinational read. The core drives `imem_addr` and receives `imem_rdata`. Data accesses use `dmem_addr`, `dmem_wdata`, `dmem_re`, `dmem_we`, `dmem_be` and `dmem_rdata`. Only word loads and stores exist, so `dmem_be` is always `4'b1111`.

## Control behaviour

- A taken branch, `JAL` or `JALR` is resolved in EX. IF/ID and ID/EX are flushed. The penalty is two cycles.
- A load followed immediately by a dependent instruction stalls one cycle. The PC and IF/ID hold, ID/EX receives a bubble, older stages advance.
- A redirect has priority over a stall. The hazard unit masks the stall when a redirect is taken.
- Forwarding: EX/MEM result and MEM/WB write-back data go into the EX operands. The register file bypasses a same-cycle write to a read.
- Reset: asserted asynchronously, released synchronously through the two-flop `reset_sync`.
- `JALR` clears bit 0 of the target. Misaligned fetch is not supported.

## Pipeline contracts

| Contract | Rule |
|---|---|
| Bubble | `valid = 0` with every side-effect control zero |
| Illegal instruction | `valid = 1`, `illegal = 1`, all controls and `uses_rs*` zero |
| Squashing | Wrong-path instructions are removed no later than EX, so they never write memory or registers |
| Retire | `retire = mem_wb_valid & ~mem_wb_illegal`; an illegal event is `mem_wb_valid & mem_wb_illegal` |
| Forwarded value | The final result of the producing instruction, including link and custom results |

## Commit interface

`retire`, `illegal_instr`, `commit_reg_write`, `commit_rd`, `commit_wdata` observe the WB stage. They are ordinary synthesizable outputs of the core and are what the system testbench checks against the instruction-set model.

## Performance counters

`perf_counters` counts cycles, retired instructions, load-use stalls, branch redirects and illegal events from the first cycle after reset release. Counters are 32 bits wide and wrap.

## Low-power structure

`LOW_POWER = 1` (default) enables two clock gates, data-register enables and operand isolation. `LOW_POWER = 0` is the baseline. See `docs/LOW_POWER.md`.

## Module list

| Module | Purpose |
|---|---|
| `riscv_core` | Top level, integrates all stages |
| `reset_sync` | Asynchronous assert, synchronous release |
| `program_counter` | PC with redirect and stall |
| `if_id_reg`, `id_ex_reg`, `ex_mem_reg`, `mem_wb_reg` | Pipeline registers |
| `decoder` | Instruction decode and control generation |
| `immediate_generator` | I, S, B, U, J immediates |
| `register_file` | 31 registers, x0 hardwired to zero, write-through bypass |
| `hazard_detection_unit` | Load-use detection, flush and stall generation |
| `forwarding_unit` | Operand forwarding selects |
| `alu` | Ten integer operations |
| `custom_alu_extension` | SADD, CPOP |
| `branch_unit` | Branch condition, target, redirect |
| `perf_counters` | Performance monitoring |
| `clock_gate` | Latch-based clock gate |
