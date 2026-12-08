# Advanced RISC-V Processor: Performance Monitoring, Branch Prediction, Power Optimisation and Fault Detection

A 32-bit, 5-stage pipelined RISC-V core (RV32I subset, SADD/CPOP custom instructions) upgraded from the Low-Power RISC-V project with:

- an optional dynamic branch predictor (BTB with bimodal or gshare 2-bit counters),
- a hardware performance monitor (64-bit cycle and instret counters, 16 event counters) read through CSRs,
- hazard and forwarding event classification that counts only committed instructions,
- run-time power controls on top of the existing clock gating and operand isolation,
- register-file parity detection with report or halt handling and a fault-injection testbench.

The original design is preserved in `baseline/` (untouched) and, with `BPRED=0`, the upgraded core behaves identically to it: all 14 original regression runs pass with the original check counts.

```mermaid
flowchart LR
  subgraph Pipeline
    IF --> ID --> EX --> MEM --> WB
  end
  BP[Branch predictor] --> IF
  EX -- mispredict --> BP
  WB --> MON[Performance monitor]
  MON --> CSR[CSR file]
  CSR --> BP
  CSR --> PWR[Power controls]
  RFP[Register parity] --> FU[Fault unit] --> CSR
```

## Status

Labels: **Written** (reviewed by reading only), **Interpreted** (executed by the project's own two-state runner in `tools/rtl_interp/`, not Icarus), **Simulated** (Icarus), **Synthesized** (Yosys).

| Area | Status |
|---|---|
| Original design, 14 regression runs | **Interpreted**: all pass with the check counts of your Icarus runs where those exist. Not re-run under Icarus |
| Branch predictor, performance monitor, hazard monitor, CSRs, power controls, register parity, fault unit | **Interpreted**: unit and system tests pass; 20 of 20 seeded faults detected |
| Benchmarks (7 programs, 4 configurations) | **Interpreted**; every result matches an independently computed value |
| Icarus Verilog, GTKWave | **Not run.** Neither was installed and package installs were blocked |
| Synthesis, timing, area, power (Yosys, OpenSTA) | **Not run.** Scripts and constraints are updated but no report exists. No numbers are quoted |
| Instruction/data memory parity at core level | **Written only**, untested at core level |
| Independent code review | **Not done** (the review agent failed on a rate limit) |

Details: `docs/VERIFICATION_RESULTS.md`, `docs/FINAL_UPGRADE_REPORT.md`.

## Quick start

Needs Python 3. Icarus Verilog is used automatically when installed; otherwise the bundled runner is used.

Windows (cmd or PowerShell):

```text
cd low_power_riscv_core
scripts\run_regression.bat        :: original + new tests
scripts\run_benchmarks.bat        :: benchmarks, writes reports\benchmark_results.md
scripts\run_all_tests.bat         :: everything
scripts\run_synthesis.bat [lib]   :: needs yosys on PATH (and a Liberty file for STA)
```

Linux/WSL: the same names with `.sh`. To select a tool: `python scripts/regress.py --tool iverilog` or `--tool interp`; to run one test: `python scripts/regress.py tb_csr`. Each script returns a non-zero exit code on any compile error, simulation error or missing `RESULT: PASS`, and exits with 2 if a required tool is missing.

## Configuration (parameters of `riscv_core`)

| Parameter | Default | Meaning |
|---|---|---|
| `LOW_POWER` | 1 | clock gating, enables, isolation (0 = baseline) |
| `BPRED` | 0 | 1 builds the dynamic predictor (0 keeps the original static not-taken behaviour) |
| `BP_INDEX_BITS` | 4 | predictor has 2^n entries |
| `BP_HIST_BITS` | 0 | 0 bimodal, >0 gshare history length |
| `RF_PARITY`, `IMEM_PARITY`, `DMEM_PARITY` | 1, 0, 0 | initial fault detection enables (also `mfaultctl`) |
| `HALT_ON_FAULT` | 0 | initial halt-on-fault setting |
| `EVENT_WIDTH` | 32 | width of event counters (up to 64) |

## Documentation

| Document | Content |
|---|---|
| `docs/ADVANCED_FEATURES.md` | Architecture of the additions, trade-offs, limits |
| `docs/CSR_MAP.md` | CSR addresses and fields, example program |
| `docs/BENCHMARKS.md` | Method and measured results |
| `docs/VERIFICATION_RESULTS.md` | What ran, what passed, what did not run |
| `docs/FINAL_UPGRADE_REPORT.md` | Engineering report |
| `docs/ARCHITECTURE.md`, `ISA_EXTENSIONS.md`, `LOW_POWER.md`, `SYNTHESIS.md`, `WINDOWS_GUIDE.md`, ... | Original documents (see notes in each where the upgrade changes them) |

## Layout note

The original flat `rtl/` layout is kept so existing scripts keep working. New testbenches are in `tb/unit`, `tb/integration`, `tb/fault_injection`, `tb/performance`; benchmark and assembly programs in `programs/`; `scripts/regress.py` is the single test runner behind all `.bat`/`.sh` wrappers.

## Original project notes

The sections below are from the original README. Limitations that the upgrade changes: CSRs now exist (Zicsr subset, `docs/CSR_MAP.md`); branch prediction is available with `BPRED=1`; the "no exceptions" limitation still holds (no traps).

## Folder structure

```text
low_power_riscv_core/
├── rtl/            synthesizable RTL (defs.vh and 24 modules)
├── tb/
│   ├── unit/       self-checking testbenches
│   ├── models/     sim_imem.v, sim_dmem.v
│   └── test_programs/asm.vh   instruction encoder functions
├── scripts/        run_unit_tests.bat/.sh, summarize_results.ps1/.sh
├── constraints/    riscv_core.sdc
├── synthesis/      Yosys and OpenSTA scripts, source list
├── reports/        STATUS.md; generated reports land here
├── sim/            simulation outputs (.vvp, .vcd, .log)
└── docs/           architecture, ISA, verification, low power, synthesis, guides, interview prep
```

## Documentation

| Document | Content |
|---|---|
| `docs/ARCHITECTURE.md` | Pipeline, control behaviour, module list, diagrams |
| `docs/ISA_EXTENSIONS.md` | SADD and CPOP encodings, operation, verification |
| `docs/VERIFICATION.md` | Methodology and test inventory |
| `docs/PERFORMANCE.md` | Counters and CPI |
| `docs/LOW_POWER.md` | Clock gating, enables, operand isolation, baseline versus optimized |
| `docs/SYNTHESIS.md` | Synthesis and timing flow |
| `docs/WINDOWS_GUIDE.md` | Setup, execution, waveforms, troubleshooting |
| `docs/TEST_RESULTS.md` | Recorded results and statuses |
| `docs/INTERVIEW_PREP.md` | Interview questions and answers |
| `docs/FINAL_REPORT.md` | Consolidated project report |
| `docs/PHASE3_5_NOTES.md` | Earlier per-phase notes |

## Limitations

- Word-only loads and stores. No byte or halfword accesses.
- Instruction fetch must be word aligned. `JALR` clears bit 0 of its target.
- No CSRs, interrupts or exceptions. Illegal instructions are reported on `illegal_instr` and have no architectural effect.
- No branch prediction, caches or multi-cycle operations.
- Performance counters are 32 bits and wrap. CPI is computed outside the hardware.
- The register file is a flip-flop array.
- No measured timing, area or power until `synthesis/run_synthesis.ps1` is run with a cell library.

## Future improvements

Branch prediction, byte and halfword accesses, CSR and exception support, a register-file macro or latch array, scan insertion using the `test_enable` input, a hardware CPI divider, formal checks of the forwarding and hazard logic, and power estimation with simulation activity.

## Architecture & Timing Diagrams

### Block Diagram
![Block Diagram](docs/diagrams/block_diagram.png)

### 5-Stage Pipeline Datapath
![Pipeline Datapath](docs/diagrams/datapath.png)

### RTL Trace & Timing
![RTL Trace](docs/diagrams/reference_program_rtl_trace.png)
![Timing Diagram](docs/diagrams/reference_program_timing.png)
