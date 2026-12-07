# CSR register map

Zicsr instructions (`CSRRW`, `CSRRS`, `CSRRC` and the immediate forms) use the standard encoding on the SYSTEM opcode. `ECALL` and `EBREAK` keep their original behaviour (legal, no effect). There is no trap mechanism, so there is no `mtvec` or `mepc`.

Rules enforced by `rtl/csr_decoder.v`:

- An address that is not listed below is an illegal instruction (counted by the exception counter, no architectural effect).
- A write to a read-only register is an illegal instruction. `CSRRS`/`CSRRC` with `x0` or a zero immediate does not write, so it is a legal read.
- A CSR instruction waits in ID until EX and MEM are empty, so every older instruction has retired when it reads. Each back-to-back CSR instruction costs two stall cycles, counted in the stall counter.

## Counters (read-only, machine and user aliases)

| Address | Name | Notes |
|---|---|---|
| 0xB00 / 0xB80 | `mcycle` / `mcycleh` | 64-bit, counts from reset release |
| 0xB02 / 0xB82 | `minstret` / `minstreth` | 64-bit, instructions that retire (illegal ones excluded) |
| 0xC00 / 0xC80, 0xC02 / 0xC82 | `cycle`, `instret` (and high halves) | aliases of the above |
| 0xB03 .. 0xB12 | `mhpmcounter3..18` | event counters below; high half at 0xB83 .. 0xB92 |

Event counters are `EVENT_WIDTH` bits wide (default 32, parameter of `riscv_core`, maximum 64) and wrap. The high-half addresses read zero while `EVENT_WIDTH` is 32. Counting happens at write-back from a record carried down the pipeline, so wrong-path and flushed instructions are never counted.

| Index (address) | Event |
|---|---|
| 3 (0xB03) | stall cycles: load-use stalls plus CSR serialisation stalls |
| 4 (0xB04) | data hazards: committed instructions that needed at least one forwarded operand |
| 5 (0xB05) | control hazards: committed branches plus jumps |
| 6 (0xB06) | conditional branches |
| 7 (0xB07) | branch mispredictions |
| 8 (0xB08) | load-use hazards (one per stall cycle) |
| 9 (0xB09) | pipeline flushes (any redirect that discards fetched instructions) |
| 10 (0xB0A) | memory accesses (loads and stores) |
| 11 (0xB0B) | fault events (parity errors, one per faulting instruction) |
| 12 (0xB0C) | exceptions (illegal instructions, including illegal CSR accesses) |
| 13 (0xB0D) | operands forwarded from EX/MEM |
| 14 (0xB0E) | operands forwarded from MEM/WB |
| 15 (0xB0F) | jumps (`JAL`, `JALR`) |
| 16 (0xB10) | correctly predicted conditional branches |
| 17 (0xB11) | cycles with no valid instruction in EX |
| 18 (0xB12) | register-file writes |

CPI is `mcycle / minstret`, computed by software (no divider in hardware). Prediction accuracy is `counter16 / counter6`.

## Control and status

| Address | Name | Access | Fields |
|---|---|---|---|
| 0x320 | `mcountinhibit` | RW | bit *n* stops counter index *n* (0 cycle, 2 instret, 3..18 events). Bit 1 is hard-wired to 0 |
| 0x7C0 | `mhwctl` | RW | bit 0 branch predictor enable (reads 0 and cannot be set when built with `BPRED=0`); bit 1 operand isolation enable; bit 2 ID/EX bubble clock gating enable; bit 3 write-1 strobe that clears all counters (reads 0). Reset value 0b111 with predictor present, else 0b110 |
| 0x7C1 | `mfaultctl` | RW | bit 0 register-file parity; bit 1 instruction-memory parity; bit 2 data-memory parity; bit 3 halt on fault. Reset follows the `RF_PARITY`, `IMEM_PARITY`, `DMEM_PARITY`, `HALT_ON_FAULT` parameters |
| 0x7C2 | `mfaultstat` | RW1C | bit 0 register file, bit 1 instruction memory, bit 2 data memory. Sticky. Cleared by `CSRRW`/`CSRRC` with the bits to clear. A new fault wins over a simultaneous clear |
| 0x7C3 | `mfaultpc` | RO | PC of the most recent faulting instruction |
| 0xFC0 | `mpwrstat` | RO | bit 0 built with `LOW_POWER`; bit 1 isolation active; bit 2 bubble gating active; bit 3 core halted by a fault |
| 0xFC1 | `mbpinfo` | RO | bits 7:0 index bits (table has 2^n entries); bits 15:8 history bits; bit 16 predictor present |

0x7Cx is in the machine custom read/write range and 0xFCx in the machine custom read-only range of the privileged specification, so neither collides with a standard CSR. The counter addresses follow the standard `mcycle`/`minstret`/`mhpmcounter` layout, but the event assignment is this design's own (the standard leaves it implementation-defined).

## Example

`programs/assembly/monitor_example.S` clears the counters, runs a 10-iteration loop and reads the monitors back. It runs in `tb/integration/tb_monitor_example.v`, which checks `minstret` = 22, 10 branches, 2 mispredictions, 2 flushes, 6 CSR stall cycles, `mbpinfo` = 0x00010004 and `mpwrstat` = 7.
