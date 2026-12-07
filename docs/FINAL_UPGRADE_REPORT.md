# Final upgrade report

## What the original project already had

5-stage pipeline with forwarding, load-use stall and EX-stage branch resolution (2-cycle penalty); SADD and CPOP; 5 basic 32-bit counters; `LOW_POWER` clock gating, enables and operand isolation; 14-run Icarus regression (7 suites verified by the owner, the rest never compiled); an RTL interpreter used when Icarus was unavailable; Yosys/OpenSTA scripts and a 10 ns SDC (never run).

## What was implemented

| Module | Feature | State |
|---|---|---|
| A | 64-bit cycle and instret, 16 event counters (stall, data hazard, control hazard, branch, mispredict, load-use, flush, memory access, fault, exception, forwarding by source, jump, correct prediction, EX idle, register writes), enable (`mcountinhibit`) and clear controls | Implemented, interpreted |
| B | Hazard classification at EX carried to WB so only committed instructions count; forwarding source monitoring | Implemented, interpreted |
| C | BTB + bimodal/gshare 2-bit predictor, static baseline, recovery, accuracy via counters, configurable size | Implemented, interpreted |
| D | Run-time isolation control, ID/EX bubble clock gating, halt-aware enables | Implemented, interpreted (activity counts only) |
| E | Register-file parity, fault status/PC/count, report and halt handling, injection testbench. Instruction/data memory parity ports and logic | RF: interpreted. Memory parity: written, **core-level path untested** |
| F | Zicsr subset, documented map in `docs/CSR_MAP.md`, assembly example | Implemented, interpreted |

Not implemented: ECC correction (detection only, stated everywhere), traps and interrupts, SystemVerilog assertions, a hardware CPI divider.

## Files

Modified: `rtl/riscv_core.v`, `rtl/defs.vh`, `tb/unit/tb_riscv_core.v` and `tb/unit/tb_low_power_activity.v` (new ports tied off, nothing else), `tb/test_programs/asm.vh` (CSR encoder appended), `tools/rtl_interp/rtlinterp.py` (comment stripping), `tools/rtl_interp/sim.py` (memory part-selects, hierarchical names, constant bit-selects), `tools/rtl_interp/tests/mutation_check.py` (two patterns), `synthesis/*`, `constraints/riscv_core.sdc`, `scripts/run_unit_tests.*`, `README.md`, `reports/STATUS.md`, `docs/SYNTHESIS.md`.

New RTL: `branch_predictor.v`, `csr_decoder.v`, `csr_file.v`, `perf_monitor.v`, `hazard_monitor.v`, `regfile_parity.v`, `fault_unit.v`.
New tests and support: 9 testbenches, `tb/models/core_harness.v`, `tb/test_programs/check.vh`, `tb/performance/tb_benchmark.v`, `tools/rtl_interp/tbsim.py`, `tools/rtl_interp/tests/mutation_check_new.py`, `scripts/regress.py`, `scripts/bench_report.py`, wrapper scripts, `programs/`.
New docs: `ADVANCED_FEATURES.md`, `CSR_MAP.md`, `BENCHMARKS.md`, `VERIFICATION_RESULTS.md`, this report. `baseline/` holds the untouched original project.

## Tools

Available: Python 3, gcc, make. Not available: Icarus Verilog, GTKWave, Yosys, OpenSTA, Verilator, a RISC-V toolchain, a Liberty library. Installs were blocked.

## Results

- Regression: 31 of 31 pass (14 original, 10 new, 7 benchmark runs); see `docs/VERIFICATION_RESULTS.md`.
- Original interpreter suite: passes with the original numbers; mutation checks 17/17 and 20/20.
- Failed tests in the final tree: none. Failures found and fixed during development: a testbench-runner bug (reproduced the decoder suite failing until casez wildcards were supported), a perf-monitor testbench alignment error, a power-mode testbench that deposited a value while the core was still in reset, a wrong stall-count expectation (CSR serialisation costs cycles), and three weak assertions exposed by mutants. No RTL defect was found by any test.
- Benchmarks (total over 7 programs): 11,466 cycles baseline, 9,218 with the 16-entry bimodal predictor (-19.6%), 8,754 with gshare 16/4 (-23.7%). Per-program results, including programs where gshare is worse than bimodal, are in `docs/BENCHMARKS.md`.
- Synthesis, timing, area, power: **none.** No Yosys, STA or library.
- Waveforms in `waves/upgraded/` are written by the bundled runner from RTL signals, not by Icarus.

## Known limitations

- Nothing was run under Icarus. Constructs that the bundled runner accepts and Icarus rejects are possible in the new testbenches; the new RTL was written in plain Verilog-2001 style and was parsed only by the bundled parser.
- No independent review took place.
- Predictor timing and area cost are unknown; the CSR read path and BTB lookup are likely critical-path contributors.
- Single-bit parity detection only; an even number of flipped bits is missed.
- CSR instructions stall the pipeline until it drains.
- The `.bat` wrappers were written but could only be exercised on Linux through their shell equivalents.

## Running on Windows

1. Install Python 3 (and, optionally, Icarus Verilog and GTKWave on PATH; without Icarus the bundled runner is used).
2. Unzip, open a terminal in `low_power_riscv_core`.
3. `scripts\run_regression.bat`, then `scripts\run_benchmarks.bat`.
4. If Icarus is installed, `python scripts\regress.py --tool iverilog` runs the same list natively. Please send back any compile error: it would be a real finding about code the bundled runner is too lenient to catch.
5. Synthesis: install Yosys (and OpenSTA with a Liberty file), then `scripts\run_synthesis.bat path\to\cells.lib`.

## Source files contain no comments

Every source file (.v, .vh, .py, .sh, .bat, .ps1, .tcl, .sdc, .S, .f, and the .svg diagram sources) was processed to remove comments, including the files under `baseline/`, which remain functionally identical to the original project. Shebang lines were not present. After removal the full regression was re-run on the stripped tree: 31 of 31 regress tests, the legacy suite, and both mutation checks (17/17 and 20/20) passed under the Python interpreter backend. Nothing was run under Icarus Verilog or Yosys, which are not available here. Strings such as `//` in Python integer division, regular expressions and Markdown text printed by scripts are code, not comments, and were kept.
