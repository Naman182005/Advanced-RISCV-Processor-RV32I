# Benchmark results

Produced by `tb/performance/tb_benchmark.v`. Cycles run from reset release to the cycle in which the end-marker store is in MEM.
CPI = cycles / instructions up to the marker. Every row was checked against an independently computed result.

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
| hazard | baseline | 913 | 611 | 1.494 | 180 | 59 | 60 | 59 | 1.7% | 480 |
| hazard | static | 913 | 611 | 1.494 | 180 | 59 | 60 | 59 | 1.7% | 480 |
| hazard | bimodal | 799 | 611 | 1.307 | 180 | 2 | 60 | 2 | 96.7% | 480 |
| hazard | gshare | 807 | 611 | 1.320 | 180 | 6 | 60 | 6 | 90.0% | 480 |
| loadstore | baseline | 519 | 359 | 1.445 | 32 | 62 | 64 | 62 | 3.1% | 193 |
| loadstore | static | 519 | 359 | 1.445 | 32 | 62 | 64 | 62 | 3.1% | 193 |
| loadstore | bimodal | 403 | 359 | 1.122 | 32 | 4 | 64 | 4 | 93.8% | 253 |
| loadstore | gshare | 417 | 359 | 1.161 | 32 | 11 | 64 | 11 | 82.8% | 246 |
| loop | baseline | 2005 | 1204 | 1.665 | 0 | 399 | 400 | 399 | 0.2% | 402 |
| loop | static | 2005 | 1204 | 1.665 | 0 | 399 | 400 | 399 | 0.2% | 402 |
| loop | bimodal | 1211 | 1204 | 1.005 | 0 | 2 | 400 | 2 | 99.5% | 800 |
| loop | gshare | 1219 | 1204 | 1.012 | 0 | 6 | 400 | 6 | 98.5% | 796 |
| mixed | baseline | 933 | 641 | 1.455 | 66 | 111 | 155 | 111 | 28.4% | 382 |
| mixed | static | 933 | 641 | 1.455 | 66 | 111 | 155 | 111 | 28.4% | 382 |
| mixed | bimodal | 787 | 641 | 1.227 | 66 | 38 | 155 | 38 | 75.5% | 446 |
| mixed | gshare | 821 | 641 | 1.280 | 66 | 55 | 155 | 55 | 64.5% | 432 |
