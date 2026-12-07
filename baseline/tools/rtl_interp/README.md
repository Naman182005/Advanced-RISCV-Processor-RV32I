# RTL interpreter

A two-state, cycle-based interpreter that executes the project's real Verilog RTL source (`rtl/*.v`). It exists because the authoring environment had no Icarus Verilog. It is not a replacement for Icarus.

What it does: parses the RTL, settles combinational logic in dependency order, applies async resets, and updates registers on clock edges with non-blocking semantics. The Python instruction-set model and timing oracle in `tests/` drive it and check results.

What it does not do: run the Verilog testbenches, model X or Z, model delays or glitches, or model the latch inside `clock_gate.v` at gate level.

Run everything: `python tools\rtl_interp\tests\...` individually, or `tools\rtl_interp\run_all.ps1` (Windows) / `run_all.sh`. Needs Python 3 only. Logs go to `reports/interpreter/`, waveforms to `waves/`.

| Script | Purpose |
|---|---|
| validate_interpreter.py | calibration against the owner-verified Phase 3 to 5 module behaviour |
| run_unit_models.py | Phase 6 to 8 module checks |
| run_core_system.py N both | core programs, both configurations in lockstep |
| mutation_check.py | seeds 17 RTL faults and requires each to be detected |
| activity_compare.py | baseline versus low-power toggle counts |
| make_waves.py | VCD output |
