# Performance monitoring

## Hardware counters

`perf_counters`, instantiated in `riscv_core`, runs from the first cycle after reset release:

| Output | Counts |
|---|---|
| `perf_cycles` | Clock cycles |
| `perf_instret` | Retired (legal) instructions |
| `perf_load_use_stalls` | Cycles in which the load-use stall is active |
| `perf_redirects` | Taken branches, JAL and JALR |
| `perf_illegal` | Illegal-instruction events |

The counters are 32 bits wide and wrap.

## CPI

CPI is cycles divided by retired instructions. It is computed outside the hardware (in the testbench log line `cpi_x1000`, which is CPI multiplied by 1000 in integer arithmetic) so the core carries no divider.

## Expected behaviour

An ideal pipeline fills in four cycles and then retires one instruction per cycle, so CPI approaches 1 for long programs. Each load-use stall adds one cycle. Each taken redirect adds two. For the Phase 2 reference program the timing model gives 9 instructions in 16 cycles from first fetch to last write-back (CPI about 1.78), with 1 stall and 1 redirect. That figure is dominated by pipeline fill and drain on a short program.

## Measured values

`tb_riscv_core` prints one `PERF` line per directed program and one aggregate line for the random programs. The same quantities were measured by running the real RTL through the project interpreter and are tabulated in `docs/TEST_RESULTS.md` (reference program: 9 instructions, 16 cycles; random programs: CPI 1.280 with 68 load-use stalls and 489 redirects over 5,303 instructions). They have not yet been reproduced by an Icarus run. Timing, area and power figures do not exist.
