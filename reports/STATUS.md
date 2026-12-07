# Report status

No synthesis, timing, area or power report exists. Environment during the upgrade:

| Requirement | Present |
|---|---|
| yosys | No |
| sta / OpenSTA | No |
| Liberty (.lib) cell library | No |
| iverilog, vvp, gtkwave | No |
| Python 3 | Yes (used for the bundled runner) |

Package installation was blocked, so none could be obtained. No substitute figures were produced.

Reproducible commands on a machine with the tools:

    scripts\run_synthesis.bat path\to\cells.lib       (Windows)
    bash scripts/run_synthesis.sh path/to/cells.lib   (Linux)

This runs three configurations (baseline, low_power, upgraded) and writes `yosys_stat_*.rpt`, `sta_setup_*.rpt`, `sta_hold_*.rpt`, `sta_min_period_*.rpt`, `sta_area_*.rpt`, `sta_power_*.rpt`. The 10 ns clock constraint is unchanged. The new ports (`imem_rparity`, `dmem_rparity`, `dmem_wparity`, `fault_detected`, `fault_halted`) have I/O delays in `constraints/riscv_core.sdc`.

Points to look at when synthesis is first run (not yet checked by any tool): the BTB and register-file parity arrays infer memories without reset by design; the predictor counters were written as flat vectors so reset maps to flip-flops; the new CSR read path (counter mux into EX) is a likely timing path.

Execution evidence (interpreter, not Icarus): `sim/logs/`, `reports/regression_summary.md`, `reports/benchmark_results.md`, `reports/interpreter/`.
