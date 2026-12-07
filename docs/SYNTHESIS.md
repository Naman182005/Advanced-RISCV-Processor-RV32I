# Synthesis, timing and power flow

Status: scripts and constraints are written. Synthesis has not been run in the development environment because no synthesis tool was available. No result in this project comes from a synthesis tool.

## Files

| File | Purpose |
|---|---|
| `synthesis/sources.f` | Ordered source list, no testbench or model files |
| `synthesis/synth_yosys.tcl` | Yosys script: read, set `LOW_POWER`, flatten, optionally map to a Liberty library, write statistics and a netlist |
| `synthesis/sta_opensta.tcl` | OpenSTA script: setup, hold, minimum period, area and power reports |
| `synthesis/run_synthesis.ps1`, `.sh` | Run both configurations (baseline and low power) and the STA step if available |
| `constraints/riscv_core.sdc` | 100 MHz clock, uncertainty, input and output delays, false path on the asynchronous reset input |

## Running

Install Yosys (and OpenSTA with a Liberty library for timing). With the OSS CAD Suite on Windows, open its shell, then from the project root:

```
powershell -File synthesis\run_synthesis.ps1
powershell -File synthesis\run_synthesis.ps1 -Liberty path\to\cells.lib
```

Without a Liberty file the Yosys statistics report generic gate counts only. Timing, area in library units and power need a Liberty file.

## Outputs

`reports/yosys_stat_baseline.rpt`, `reports/yosys_stat_low_power.rpt`, and with STA `reports/sta_setup_*.rpt`, `sta_hold_*.rpt`, `sta_min_period_*.rpt`, `sta_area_*.rpt`, `sta_power_*.rpt`.

## Reading the results

- Maximum frequency is the reciprocal of (clock period minus worst setup slack) from `sta_setup_*.rpt`, or the value in `sta_min_period_*.rpt`.
- Compare the two configurations in the Yosys statistics (cells, flip-flops, latches) and in the STA area and power reports.
- The gated-clock enable paths (`d_valid`, the register-file write enable) are ordinary timing paths to the clock-gate latch. Check that they meet setup.

## Synthesis notes

- The RTL uses no delays, no initial blocks outside `ifndef SYNTHESIS`, and no unsupported constructs. The only latch is the one in `clock_gate`, which is intentional.
- The register file is a flip-flop array. A real flow would normally use a register-file macro or latches; that is a future improvement.
- Power estimation in OpenSTA without switching activity input is a default-activity estimate. For meaningful power, supply activity from simulation.

## Upgrade additions

`scripts/run_synthesis.sh` / `.bat` call `synthesis/run_synthesis.*`, which now synthesizes three configurations: `baseline` (LOW_POWER=0), `low_power` (LOW_POWER=1) and `upgraded` (LOW_POWER=1, BPRED=1). `synthesis/sources.f` lists all RTL files. No Yosys or OpenSTA was available, so these scripts and the SDC changes are untested; see `reports/STATUS.md`.
