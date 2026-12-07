# Synthesis results

Status: **not executed.**

| Item | Result |
|---|---|
| Yosys | not installed |
| OpenSTA | not installed |
| Liberty library (for example Sky130) | not available |
| Netlist | not generated |
| Cell statistics, inferred latch check, unsupported-construct check | not run |

Installation was attempted: apt, pip (pypi.org does not resolve), GitHub and Docker are unreachable from the sandbox. No substitute numbers were produced.

## Expected on the first run

The `LOW_POWER=1` build contains latch-based clock gates, so Yosys will report latch cells. Those come from `clock_gate.v` by design. Any latch elsewhere would be a defect.

## Commands

    powershell -ExecutionPolicy Bypass -File synthesis\run_synthesis.ps1 -Liberty C:\path\to\sky130_fd_sc_hd__tt_025C_1v80.lib

Linux: `sh synthesis/run_synthesis.sh path/to/cells.lib`

Outputs go to `reports/`; see `reports/STATUS.md`.
