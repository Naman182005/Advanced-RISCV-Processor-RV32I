# Benchmarks: baseline versus upgraded

## Setup

| Item | Value |
|---|---|
| Programs | `programs/benchmarks/gen_benchmarks.py` assembles seven programs to `.hex`: arith, custom (SADD/CPOP), branch (nested loops with data-dependent branches), loop, loadstore, hazard (dependent ALU chains and pointer-chasing loads), mixed (bubble sort and checksum) |
| Correctness | Each program stores one result word. The expected value is computed by plain Python in the same script, not by the RTL. Every configuration in every run matched it, and all four configurations produced identical store streams |
| Configurations | **baseline**: `LOW_POWER=0`, static not-taken (the original design's behaviour). **static**: `LOW_POWER=1`, static not-taken. **bimodal**: 16-entry BTB with 2-bit counters. **gshare**: 16 entries, 4 history bits |
| Measurement | `tb/performance/tb_benchmark.v`, run through the project interpreter (`tools/rtl_interp/tbsim.py`), not Icarus. Cycles run from reset release to the cycle in which the end-marker store is in MEM. Counter values are the hardware counters read at the end |
| Cycle model | Cycle-accurate for this RTL. No memory latency is modelled (zero-wait-state memories) |

`baseline` and `static` have identical cycle counts on all programs, as expected: `LOW_POWER` changes activity, not timing.

## Cycles, baseline versus predictor

| Benchmark | Baseline cycles | Bimodal-16 cycles | Change | Gshare-16/4 cycles | Change |
|---|---|---|---|---|---|
| arith | 1807 | 1513 | -16.3% | 1521 | -15.8% |
| branch | 4085 | 3535 | -13.5% | 2991 | -26.8% |
| custom | 1207 | 973 | -19.4% | 981 | -18.7% |
| hazard | 912 | 798 | -12.5% | 806 | -11.6% |
| loadstore | 518 | 402 | -22.4% | 416 | -19.7% |
| loop | 2005 | 1211 | -39.6% | 1219 | -39.2% |
| mixed | 932 | 786 | -15.7% | 820 | -12.0% |
| **total** | 11466 | 9218 | -19.6% | 8754 | -23.7% |

Negative change means fewer cycles. These are totals over seven small programs; they are not a claim about other workloads.

## Full results

| Benchmark | Config | Cycles | Instr | CPI | Stalls | Flushes | Branches | Mispredicts | Accuracy | Data hazards |
|---|---|---|---|---|---|---|---|---|---|---|
| arith | baseline | 1807 | 1506 | 1.199 | 0 | 149 | 150 | 149 | 0.7% | 900 |
| arith | static | 1807 | 1506 | 1.199 | 0 | 149 | 150 | 149 | 0.7% | 900 |
| arith | bimodal | 1513 | 1506 | 1.004 | 0 | 2 | 150 | 2 | 98.7% | 900 |
| arith | gshare | 1521 | 1506 | 1.009 | 0 | 6 | 150 | 6 | 96.0% | 900 |
| branch | baseline | 4085 | 2644 | 1.545 | 0 | 719 | 1000 | 719 | 28.1% | 1040 |
| branch | static | 4085 | 2644 | 1.545 | 0 | 719 | 1000 | 719 | 28.1% | 1040 |
| branch | bimodal | 3535 | 2644 | 1.336 | 0 | 444 | 1000 | 444 | 55.6% | 1319 |
| branch | gshare | 2991 | 2644 | 1.131 | 0 | 172 | 1000 | 172 | 82.8% | 1238 |
| custom | baseline | 1207 | 966 | 1.249 | 0 | 119 | 120 | 119 | 0.8% | 600 |
| custom | static | 1207 | 966 | 1.249 | 0 | 119 | 120 | 119 | 0.8% | 600 |
| custom | bimodal | 973 | 966 | 1.007 | 0 | 2 | 120 | 2 | 98.3% | 600 |
| custom | gshare | 981 | 966 | 1.015 | 0 | 6 | 120 | 6 | 95.0% | 600 |
| hazard | baseline | 912 | 611 | 1.492 | 180 | 59 | 60 | 59 | 1.7% | 480 |
| hazard | static | 912 | 611 | 1.492 | 180 | 59 | 60 | 59 | 1.7% | 480 |
| hazard | bimodal | 798 | 611 | 1.306 | 180 | 2 | 60 | 2 | 96.7% | 480 |
| hazard | gshare | 806 | 611 | 1.319 | 180 | 6 | 60 | 6 | 90.0% | 480 |
| loadstore | baseline | 518 | 359 | 1.442 | 32 | 62 | 64 | 62 | 3.1% | 193 |
| loadstore | static | 518 | 359 | 1.442 | 32 | 62 | 64 | 62 | 3.1% | 193 |
| loadstore | bimodal | 402 | 359 | 1.119 | 32 | 4 | 64 | 4 | 93.8% | 253 |
| loadstore | gshare | 416 | 359 | 1.158 | 32 | 11 | 64 | 11 | 82.8% | 246 |
| loop | baseline | 2005 | 1204 | 1.665 | 0 | 399 | 400 | 399 | 0.2% | 402 |
| loop | static | 2005 | 1204 | 1.665 | 0 | 399 | 400 | 399 | 0.2% | 402 |
| loop | bimodal | 1211 | 1204 | 1.005 | 0 | 2 | 400 | 2 | 99.5% | 800 |
| loop | gshare | 1219 | 1204 | 1.012 | 0 | 6 | 400 | 6 | 98.5% | 796 |
| mixed | baseline | 932 | 641 | 1.453 | 66 | 111 | 155 | 111 | 28.4% | 382 |
| mixed | static | 932 | 641 | 1.453 | 66 | 111 | 155 | 111 | 28.4% | 382 |
| mixed | bimodal | 786 | 641 | 1.226 | 66 | 38 | 155 | 38 | 75.5% | 446 |
| mixed | gshare | 820 | 641 | 1.279 | 66 | 55 | 155 | 55 | 64.5% | 432 |

## Reading the numbers

- Loop-dominated programs (arith, custom, loop, hazard) have one backward branch taken almost every time. The static predictor flushes on every iteration; both dynamic predictors flush only on loop entry and exit. This is the best case for any dynamic predictor.
- On `branch`, which mixes an alternating branch (taken every other iteration) with a one-in-four branch and loop branches, the bimodal predictor reaches 55.6% accuracy and gshare 82.8%. The alternating pattern defeats a 2-bit counter indexed by PC alone and is captured by global history. On `loadstore` and `mixed` the situation reverses: gshare is slightly worse than bimodal because the history spreads each branch over several counters that need retraining. Neither predictor is better everywhere.
- `Stalls` are load-use and CSR-serialisation stalls. The predictor does not change them.
- `Data hazards` counts committed instructions that received a forwarded operand. The committed instruction stream is identical in every configuration, so the difference comes from spacing: after a flush the pipeline holds a two-cycle bubble, and a producer and consumer separated by that bubble need no forwarding. With fewer flushes the same instructions sit closer together and more of them are forwarded. This is a consequence of the model, not additional hazards.
- The misprediction penalty is unchanged at two cycles. The gain comes entirely from not mispredicting.

## Switching activity

`tb/unit/tb_power_modes.v` and the original `tb/unit/tb_low_power_activity.v` count toggles and clock edges in the RTL. These are activity counts, not power.
