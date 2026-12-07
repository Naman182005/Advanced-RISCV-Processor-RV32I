# Report status

No synthesis, timing, area or power report exists. Environment check result:

| Requirement | Present |
|---|---|
| yosys | No |
| sta / OpenSTA | No |
| Liberty (.lib) cell library | No |
| iverilog, vvp, gtkwave | No |

Package installation (apt, pip, GitHub, Docker) is blocked by the network proxy, so none could be obtained. No substitute figures were produced.

Reproducible commands on a machine with the tools:

    powershell -ExecutionPolicy Bypass -File synthesis\run_synthesis.ps1 -Liberty path\to\cells.lib

Expected outputs:

| File | Needs |
|---|---|
| yosys_stat_baseline.rpt, yosys_stat_low_power.rpt | Yosys |
| sta_setup_*.rpt, sta_hold_*.rpt, sta_min_period_*.rpt | Yosys, OpenSTA, Liberty |
| sta_area_*.rpt, sta_power_*.rpt | Yosys, OpenSTA, Liberty |
| regression_summary.md | `scripts\summarize_results.ps1` after an Icarus run |

Interpreter evidence (not Icarus) is in `reports/interpreter/`.
