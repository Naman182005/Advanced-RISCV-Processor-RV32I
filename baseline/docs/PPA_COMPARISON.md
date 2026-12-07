# Baseline versus low-power comparison

| Quantity | Baseline (`LOW_POWER=0`) | Low power (`LOW_POWER=1`) | Source |
|---|---|---|---|
| Functional equivalence | reference | cycle-identical, same commits, stores, counters, final state, 24 programs plus 135 in core run | interpreter |
| Performance impact | CPI 1.280 on random programs | identical, no cycle added | interpreter |
| Cell area | not measured | not measured | needs Yosys and Liberty |
| Critical-path delay | not measured | not measured | needs OpenSTA and Liberty |
| Power | not measured | not measured | needs OpenSTA, Liberty and activity data |

## Switching activity (toggle and edge counts, not power)

| Measure | Baseline | Low power | Reduction |
|---|---|---|---|
| ALU operand toggles | 31,428 | 27,156 | 13.5% |
| Custom operand toggles | 20,878 | 2,754 | 86.8% |
| Branch operand toggles | 20,878 | 4,746 | 77.2% |
| ID/EX data toggles | 53,780 | 49,969 | 7.0% |
| EX/MEM result toggles | 18,790 | 16,190 | 13.8% |
| Register-file clock edges | 6,888 | 1,621 | 76.4% |
| ID/EX data clock edges | 6,888 | 6,638 | 3.6% |

Measured by the project interpreter over 24 programs (`reports/interpreter/activity_comparison.log`). They indicate where dynamic power could fall. The gate cost of the added latches and masks, and any timing effect on the enable paths, is unknown until synthesis runs.
