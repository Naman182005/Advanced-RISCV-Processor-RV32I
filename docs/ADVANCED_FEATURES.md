# Advanced features

This document describes what the upgrade adds to the original core. The original pipeline, forwarding, hazard unit, SADD/CPOP and `LOW_POWER` structure are unchanged; with `BPRED=0` the core is cycle-identical to the original (all 14 original regression runs pass with the same check counts).

```mermaid
flowchart LR
  IF[IF: PC + BTB lookup] --> ID[ID: decode, CSR decode]
  ID --> EX[EX: ALU, branch resolve, CSR access]
  EX --> MEM[MEM] --> WB[WB: commit]
  BP[branch_predictor] -. prediction travels with the instruction .-> EX
  EX -- mispredict: flush + redirect --> IF
  RFP[regfile_parity] --> FU[fault_unit]
  FU -- halt --> ID
  EX --> HM[hazard_monitor record] --> WB
  WB --> PM[perf_monitor counters] --> CSR[csr_file]
  CSR -- mhwctl / mfaultctl --> BP
  CSR -- mhwctl --> PWR[isolation + bubble gating]
```

## New modules

| Module | Purpose |
|---|---|
| `branch_predictor` | BTB plus 2-bit counters; prediction in IF, check and training in EX |
| `csr_decoder`, `csr_file` | Zicsr legality and control registers; counter read mux |
| `perf_monitor` | 64-bit cycle and instret counters and 16 event counters |
| `hazard_monitor` | Classifies the instruction in EX and carries the record to WB |
| `regfile_parity` | Even parity shadow of the register file |
| `fault_unit` | Carries errors to MEM, records status, implements halt mode |

Existing `perf_counters` is kept and still drives the original `perf_*` outputs.

## Branch prediction

- **Baseline**: `BPRED=0`, static not-taken, exactly the original behaviour.
- **Dynamic**: `BPRED=1`. `BP_INDEX_BITS` sets the table size (2^n entries, default 16). `BP_HIST_BITS=0` is bimodal; a positive value XORs that many bits of global history into the counter index (gshare).
- A BTB entry stores a tag, a target and a jump flag. Conditional branches are predicted taken when the counter is 2 or 3 and the BTB hits; jumps are predicted taken on a hit. Counters reset to weakly not-taken (01).
- **Recovery**: every instruction reaching EX is compared with the prediction carried with it. A mismatch in direction or in target (this covers `JALR` and a non-branch that aliased in the BTB) flushes IF/ID and ID/EX and redirects to the correct PC. The penalty is two cycles, as before.
- **Correctness does not depend on table contents.** `tb_upgraded_core` overwrites the tables of one core with random values every few cycles and still gets the reference commit stream.
- **Trade-offs** (from `docs/BENCHMARKS.md`): the predictor removes almost all loop-branch flushes. A 2-bit counter keyed by PC alone cannot learn an alternating branch; gshare can, but spreads branches across more counters and can be slightly worse on short programs. Cost: the table is 16 x (tag + 32-bit target + 3 bits) of storage plus lookup in IF. Timing has not been measured (no synthesis tool was available).

## Performance and hazard monitoring

Counters are listed in `docs/CSR_MAP.md`. The hazard monitor does not recompute hazards; it observes the forwarding selects, branch outcome and memory enables of the instruction in EX and passes one record down to WB. A flush or halt clears the record in flight, so only committed instructions are counted. `tb_upgraded_core` checks every counter against a separate event model, on every program, in five configurations.

## Power optimisation

Existing mechanisms (clock gates on the register file and ID/EX data, enables on EX/MEM and MEM/WB data, operand isolation) are unchanged. Additions:

| Addition | Effect |
|---|---|
| Run-time operand isolation control (`mhwctl` bit 1) | Isolation can be switched off without rebuilding |
| ID/EX bubble gating (`mhwctl` bit 2) | The ID/EX data clock is also held off when ID/EX is about to receive a bubble (stall, flush, halt) |
| EX/MEM data enable also off while halted | No result registers load after a fault halt |

All gating uses the existing latch-and-AND `clock_gate`; there is no combinational clock gating. Measured effect on the `mixed` benchmark (`tb_power_modes`): ID/EX data clock edges 802 (baseline), 758 (LOW_POWER, bubble gating off), 654 (both on); custom-unit operand toggles 1354, 1310, 0. Behaviour, commit streams and cycle counts are identical in the three modes. These are toggle and edge counts from simulation. They are not power figures.

## Fault detection

- **Register file**: one parity bit and a written flag per register. A register is checked only after it has been written since reset (the array itself is not reset). A read served by the write-through bypass or by forwarding is not checked, because it did not come from the array.
- **Instruction and data memory**: the core has `imem_rparity`, `dmem_rparity` (inputs) and `dmem_wparity` (output) ports and the `IMEM_PARITY` / `DMEM_PARITY` parameters. The core-level path is not exercised by any test: the simulation memories do not store parity. `tb_fault_unit` tests the carry and reporting of these errors at unit level only.
- **Detection only.** Even parity detects an odd number of flipped bits and misses an even number (`tb_regfile_parity` checks both). Nothing is corrected and no ECC exists.
- **Handling**: report mode (default) sets sticky status bits, records the PC and counts the event; execution continues with the data as read. Halt mode (`mfaultctl` bit 3): the faulting instruction is discarded before it writes a register or memory, younger instructions are flushed, and the core stays stopped until reset. `fault_halted` and `fault_detected` outputs expose the state.
- Injection: `tb_fault_injection` flips each of the 32 bits of a register in turn, checks every one is reported once, checks an unread corrupted register is not reported, and runs halt mode.

## Limits

- No trap, interrupt or exception vector; faults are reported or halt the core.
- Byte/halfword accesses, caches and multi-cycle operations are still absent.
- CSR instructions serialise the pipeline.
