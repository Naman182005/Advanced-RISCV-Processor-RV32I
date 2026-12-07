# Low-Power 32-bit 5-Stage RISC-V Core

RV32I subset with custom SADD/CPOP extensions, built phase by phase. Verilog, Icarus Verilog, GTKWave.

## Verification status

| Phase | Modules | Status |
|---|---|---|
| 3 | `alu`, `immediate_generator`, `program_counter`, `register_file` | Run locally on Windows by the project owner: 0 failures |
| 4 | `decoder` | Run locally on Windows by the project owner: 0 failures |
| 5 | `forwarding_unit`, `hazard_detection_unit` | Run locally on Windows by the project owner: 0 failures |
| 6 | pipeline registers, `custom_alu_extension`, `branch_unit`, `riscv_core` | **Not yet simulated.** Written in an environment without Icarus Verilog. Only static review was possible. Run the tests and report the output |

Owner-reported Phase 3-5 totals: 7 suites, 653,735 checks, 0 failures (ALU 16,053; ImmGen 12,569; PC 1,038; RegFile 6,164; Decoder 415,715; Forwarding 105,622; Hazard 96,574).

Phase 3-5 RTL and testbenches are unchanged in Phase 6.

## Folder structure

```text
low_power_riscv_core/
├── rtl/
│   ├── defs.vh
│   ├── program_counter.v
│   ├── register_file.v
│   ├── immediate_generator.v
│   ├── alu.v
│   ├── decoder.v
│   ├── forwarding_unit.v
│   ├── hazard_detection_unit.v
│   ├── reset_sync.v
│   ├── if_id_reg.v
│   ├── id_ex_reg.v
│   ├── ex_mem_reg.v
│   ├── mem_wb_reg.v
│   ├── custom_alu_extension.v
│   ├── branch_unit.v
│   └── riscv_core.v
├── tb/
│   ├── models/
│   │   ├── sim_imem.v
│   │   └── sim_dmem.v
│   ├── unit/
│   │   ├── tb_alu.v
│   │   ├── tb_immediate_generator.v
│   │   ├── tb_program_counter.v
│   │   ├── tb_register_file.v
│   │   ├── tb_decoder.v
│   │   ├── tb_forwarding_unit.v
│   │   ├── tb_hazard_detection_unit.v
│   │   ├── tb_pipeline_registers.v
│   │   ├── tb_custom_alu_extension.v
│   │   └── tb_riscv_core.v
│   └── test_programs/
│       └── asm.vh
├── scripts/
│   ├── run_unit_tests.sh
│   └── run_unit_tests.bat
├── sim/
├── synthesis/
├── constraints/
├── reports/
├── docs/
└── README.md
```

`sim/` receives `.vvp` binaries, `.vcd` waveforms and `.log` files from the runners.

## Windows setup

1. Install Icarus Verilog for Windows (bleyer.org/icarus) and tick **Add executable folder(s) to the user PATH**. GTKWave is bundled.
2. Open a new terminal and check `iverilog -V`, `vvp -V`, `gtkwave --version`.
3. In VS Code, open the `low_power_riscv_core` folder and use the integrated terminal.

Always run from the project root.

## Running the tests

PowerShell or Command Prompt:

```
scripts\run_unit_tests.bat
```

Git Bash or WSL:

```
bash scripts/run_unit_tests.sh
```

Both runners compile and run the ten suites in order and **stop at the first** compile error, simulator error, `RESULT: FAIL`, or missing `RESULT: PASS`. They exit 0 only if all ten pass. Each testbench writes a log to `sim/<name>.log`. The testbenches report failure through the `RESULT:` line, which the runner converts to the exit code. From PowerShell, `$LASTEXITCODE` is 0 after a full pass and 1 after any failure.

Phase 5 suites on their own (PowerShell, from the project root):

```
iverilog -g2012 -Wall -I rtl -o sim/tb_forwarding_unit.vvp rtl/forwarding_unit.v tb/unit/tb_forwarding_unit.v
vvp sim/tb_forwarding_unit.vvp

iverilog -g2012 -Wall -I rtl -o sim/tb_hazard_detection_unit.vvp rtl/hazard_detection_unit.v rtl/decoder.v tb/unit/tb_hazard_detection_unit.v
vvp sim/tb_hazard_detection_unit.vvp

gtkwave sim\tb_forwarding_unit.vcd
gtkwave sim\tb_hazard_detection_unit.vcd
```

The register file suite needs `-DSIM_ZERO_REGS` (the runners add it): a simulation-only initializer so unwritten registers read 0 instead of X.

## Phase 6: Pipeline integration

`rtl/riscv_core.v` integrates the five stages. Memory is external (Harvard, zero wait state, combinational read): the core exposes `imem_addr/imem_rdata` and `dmem_addr/dmem_wdata/dmem_re/dmem_we/dmem_be/dmem_rdata` (`dmem_be` is always `4'b1111`; only word loads and stores exist).

- Reset: asynchronous assert, synchronous release through `reset_sync` (two flops). Cycle 1 is the first period with the synchronized reset released and PC at the reset vector.
- Redirect (taken branch, JAL, JALR) is resolved in EX: IF/ID and ID/EX are flushed, 2-cycle penalty. JALR clears bit 0 of the target; misaligned fetch is unsupported.
- Load-use hazard: 1-cycle stall (PC and IF/ID hold, ID/EX bubble). Redirect has priority over a stall.
- Forwarding: EX/MEM and MEM/WB results into EX; register file write-through bypass covers WB to ID.
- Pipeline registers: control flops have asynchronous reset and are cleared by flush or bubble; data flops have no reset.
- `custom_alu_extension.v`: SADD (32-bit signed saturating add) and CPOP (population count, `rs2` field must be 0).
- Commit interface (synthesizable, observes the WB stage): `retire`, `illegal_instr`, `commit_reg_write`, `commit_rd`, `commit_wdata`. `retire` is a legal instruction leaving WB; `illegal_instr` is an illegal one.

### Core testbench (`tb/unit/tb_riscv_core.v`)

- Expected architectural state comes from an instruction-set model inside the testbench. Expected timing comes from a per-instruction recurrence, not from a closed-form cycle formula: with the cycle in which instruction `i` is fetched called `F`, it writes back at `F + 4 + stall`, where `stall` is 1 for a load-use dependence on the immediately preceding load. The next fetch is at `F + 1 + stall`, or `F + 3 + stall` after a taken redirect. This reproduces the Phase 2 reference program (WB cycles 5, 6, 7, 8, 9, 11, 12, 13, 16).
- Every retirement is checked against the commit ports: legal or illegal, destination register, written value, and cycle number. Every store is checked for address, data and cycle. Stall and redirect counts are checked.
- After the last expected instruction retires, the testbench runs 14 more cycles and checks that registers and memory still match, no illegal event or store occurs, and no stall or redirect occurs.
- Programs: about 15 directed programs (reference program with literal expectations, forwarding, load-use, branches, jumps, back-to-back redirects, x0, SADD/CPOP, illegal instructions, loads/stores) and 120 seeded random programs of 48 instructions.
- The testbench probes `dut.load_use_stall`, `dut.redirect_taken`, `dut.rst_sync_n`, `dut.u_regfile.regs` and `u_dmem.mem` hierarchically. These probes exist only in the testbench.

### Limitations

- No HDL simulation of Phase 6 has been run by the author of this code.
- Word-only loads and stores; no byte or halfword accesses.
- Instruction fetch must be word aligned.
- No CSRs, interrupts or exceptions. Illegal instructions retire as `illegal_instr` events with no architectural effect.
- No performance counters, clock gating, scan or synthesis flow (later phases).

## Phase 5: Forwarding and hazard detection

Both units are combinational and standalone. Neither contains pipeline registers; Phase 6 wires them to the pipeline. Names follow Phase 2.

### Forwarding unit (`rtl/forwarding_unit.v`)

| Port | Width | Meaning |
|---|---|---|
| `id_ex_rs1`, `id_ex_rs2` | 5 | source registers of the instruction in EX |
| `id_ex_uses_rs1`, `id_ex_uses_rs2` | 1 | decoder source-use flags carried through ID/EX |
| `ex_mem_rd`, `ex_mem_reg_write`, `ex_mem_valid`, `ex_mem_mem_read` | 5/1/1/1 | EX/MEM destination, write enable, valid, load flag |
| `mem_wb_rd`, `mem_wb_reg_write`, `mem_wb_valid` | 5/1/1 | MEM/WB destination, write enable, valid |
| `fwd_a_sel`, `fwd_b_sel` | 2 | `FWD_REGFILE` 00, `FWD_EXMEM` 01, `FWD_MEMWB` 10 (from `defs.vh`) |

An operand is forwarded from a stage only if the operand is used, the stage is valid, it writes a register, its `rd` is not `x0`, and `rd` equals the source register. EX/MEM additionally requires that it is not a load.

| Priority | Condition | Selected source |
|---|---|---|
| 1 | EX/MEM eligible and matches | EX/MEM result |
| 2 | MEM/WB eligible and matches | MEM/WB `wb_data` |
| 3 | otherwise | register file |

Notes:

- MEM/WB forwards `wb_data`, the value after the load/ALU mux, so load data is forwardable from MEM/WB and the unit needs no load flag for that stage.
- With a working load-use stall, a consumer is never in EX while its producing load is in EX/MEM. The load check is a safety gate. If it ever triggered, an EX/MEM load match falls through to the MEM/WB check and then the register file, so the unit never passes unloaded data. The testbench pins this behavior down (`LOAD_FALLTHRU`).
- Phase 2 relies on bubbles having `reg_write = 0` instead of checking `valid`. The `valid` terms here are redundant defensive guards, kept because the Phase 5 task requires them.
- The same selections apply to branch comparison and store data in EX; Phase 6 must feed the forwarded values there.

### Hazard detection unit (`rtl/hazard_detection_unit.v`)

| Port | Width | Meaning |
|---|---|---|
| `id_valid`, `id_rs1`, `id_rs2`, `id_uses_rs1`, `id_uses_rs2` | 1/5/5/1/1 | instruction in ID (decoder `valid`, `uses_rs1/2`, instruction register fields) |
| `id_ex_valid`, `id_ex_mem_read`, `id_ex_rd` | 1/1/5 | instruction in EX |
| `redirect_taken` | 1 | taken branch or jump resolved in EX (must already be qualified by EX valid) |
| `load_use_hazard` | out | raw condition |
| `load_use_stall` | out | hold PC and IF/ID, bubble ID/EX |
| `flush_if_id`, `flush_id_ex` | out | clear the wrong-path instructions |

```text
load_use_hazard = id_valid & id_ex_valid & id_ex_mem_read & (id_ex_rd != 0) &
                  ((id_uses_rs1 & id_rs1 == id_ex_rd) | (id_uses_rs2 & id_rs2 == id_ex_rd))
load_use_stall  = load_use_hazard & ~redirect_taken
flush_if_id     = redirect_taken
flush_id_ex     = redirect_taken
```

Redirect decision: Phase 1 and Phase 2 (section 7.5) give the flush outputs to the hazard unit, and `program_counter.v` already gives redirect priority over stall. So the hazard unit takes `redirect_taken`, and stall and flush can never be asserted together. `load_use_hazard` is kept unmasked so the Phase 6 testbench can assert that a hazard and a redirect never coincide (Phase 2 check A2); `load_use_stall` is the signal for the PC, IF/ID, ID/EX and the stall counter.

| `redirect_taken` | hazard | `load_use_stall` | `flush_if_id` / `flush_id_ex` |
|---|---|---|---|
| 0 | 0 | 0 | 0 |
| 0 | 1 | 1 | 0 |
| 1 | 0 | 0 | 1 |
| 1 | 1 | 0 | 1 |

Source usage comes from the decoder flags, never from opcode bits, so LUI, AUIPC, JAL, FENCE, ECALL and illegal instructions never stall even when immediate bits equal the load's `rd`. ADDI, LW and JALR check rs1 only, SW and branches check both, SADD checks both, and CPOP checks rs1 only.

### Test coverage

| Suite | Category | What it does | Checks |
|---|---|---|---|
| `tb_forwarding_unit` | Directed | 43 cases x 2 selects: each source and stage, priority, split sources, EX/MEM load, `x0`, no write, invalid stage, unused operands | 86 |
| | Exhaustive (reduced domain) | all 32,768 combinations with register numbers 0 to 3 for rs1, rs2 and both destinations plus every flag; covers every equality and zero pattern | 65,536 |
| | Random | 20,000 seeded cases, 3/4 of register numbers drawn from 0 to 7 so matches are frequent | 40,000 |
| `tb_hazard_detection_unit` | Directed | 28 cases x 4 outputs, including hazard with and without redirect | 112 |
| | Instruction context | 39 real instruction words through `decoder.v` against a load of `x5` in EX: ADD, SUB, SLL, ADDI, SLLI, LW, SW, branches, JALR, LUI, AUIPC, JAL, CPOP, SADD, FENCE, ECALL, illegal encodings, bubbles | 78 |
| | Exhaustive (reduced domain) | all 4,096 combinations with register numbers 0 to 3 and every flag, including redirect | 16,384 |
| | Random | 20,000 seeded cases | 80,000 |

Expected final lines (counts derived from the test code, not from a run):

```
[tb_forwarding_unit] directed_checks=86 exhaustive_checks=65536 random_checks=40000
[tb_forwarding_unit] checks=105622 failures=0
RESULT: PASS
[tb_hazard_detection_unit] directed_checks=112 context_checks=78 exhaustive_checks=16384 random_checks=80000
[tb_hazard_detection_unit] checks=96574 failures=0
RESULT: PASS
```

Full regression: 451,539 + 105,622 + 96,574 = 653,735 checks, ending in `ALL UNIT TESTS PASSED`.

Failures print the test name, the failing signal, expected and actual values, and the pipeline context (register numbers, use flags, valid and load flags, redirect). At most 50 failures are printed. The VCD covers the directed phases only.

### Limitations

- The reduced-domain sweeps are exhaustive over the equality and zero patterns of the register numbers, not over all 5-bit values. The random phases use the full range.
- The reference models in the testbenches were written by the same author as the RTL. The directed cases and the real-instruction context cases are the independent check.
- `tb_hazard_detection_unit` also compiles `decoder.v` to supply real source-use flags.
- `redirect_taken` is assumed to be qualified by the EX-stage valid bit upstream (Phase 6, in the branch unit).
- Nothing here exercises the units inside a pipeline. That is Phase 6.

## Phase 4: Instruction decoder

`rtl/decoder.v` is a combinational decoder and control unit for one instruction. Inputs are `instr[31:0]` and `instr_valid` (the IF/ID valid bit). It uses the `defs.vh` encodings, so its selects plug directly into `alu.v` and `immediate_generator.v`.

| Signal | Width | Meaning |
|---|---|---|
| `alu_op` | 4 | `ALU_*` from `defs.vh` |
| `op_a_sel` | 2 | `00` rs1, `01` PC, `10` zero |
| `op_b_sel` | 1 | `0` rs2, `1` immediate |
| `imm_sel` | 3 | I=0, S=1, B=2, U=3, J=4 (feeds `immediate_generator`) |
| `res_sel` | 2 | `00` ALU, `01` custom, `10` link (PC+4) |
| `custom_sel` | 1 | `0` SADD, `1` CPOP |
| `reg_write`, `mem_read`, `mem_write`, `mem_to_reg` | 1 each | |
| `branch`, `jump`, `jalr` | 1 each | `jump` covers JAL and JALR |
| `uses_rs1`, `uses_rs2` | 1 each | set only if the instruction really reads that register |
| `valid`, `illegal` | 1 each | |

Supported: LUI, AUIPC, JAL, JALR (funct3 000), BEQ/BNE/BLT/BGE/BLTU/BGEU, LW, SW, ADDI/SLTI/SLTIU/XORI/ORI/ANDI/SLLI/SRLI/SRAI, ADD/SUB/SLL/SLT/SLTU/XOR/SRL/SRA/OR/AND, SADD (`custom-0`, funct3 000, funct7 0), CPOP (`custom-0`, funct3 001, funct7 0, rs2 field 00000), FENCE (funct3 000), ECALL (`0x00000073`) and EBREAK (`0x00100073`). FENCE, ECALL and EBREAK are valid NOPs with all controls 0.

| Case | `valid` | `illegal` | Other outputs |
|---|---|---|---|
| `instr_valid = 0` (bubble) | 0 | 0 | all 0 |
| Illegal encoding | 1 | 1 | all 0, including `uses_rs1/rs2` |
| Legal instruction | 1 | 0 | per the control table |

- Illegal means anything outside the supported list: unknown opcodes (including `0x00000000`), reserved branch funct3, LB/LH/LBU/LHU/SB/SH, reserved funct7 on OP and shift-immediates, JALR with funct3 other than 0, bad custom-0 encodings, FENCE.I and other FENCE funct3, every CSR form, and any SYSTEM word other than exact ECALL/EBREAK.
- Decoding is deny-by-default and every output has a default assigned at the top of its `always @*` block.
- `reg_write` is forced to 0 when `rd == x0`.
- Fields an instruction does not use stay at their zero defaults (for example `op_b_sel = 0` and `imm_sel = I` for R-type).

Phase 4 test: 147 directed cases x 17 signals (2,499 checks), a 393,216-word opcode/funct3/funct7 sweep and 20,000 random words, 415,715 checks in total.

Phase 2 deviations: the control-unit duties are folded into `decoder.v` (Phase 2 had a separate `control_unit.v`), `res_sel` is kept instead of the task's `result_sel`, and `instr_valid` was added as an input.

## Design notes (Phase 3)

- `imm_sel`: I=0, S=1, B=2, U=3, J=4; 5 to 7 return 0.
- The register file stores `x1` to `x31`; `x0` reads as 0. Write enable and bypass share `reg_write & valid & (rd_addr != 0)`.
- The PC uses an active-low asynchronous reset with a `RESET_VECTOR` parameter. Priority is redirect, then stall, then PC+4.
- The ALU masks the shift amount to `b[4:0]` and returns 0 for undefined `alu_op` values.

## Common errors

- `Unable to open include file "defs.vh"`: missing `-I rtl`, or not in the project root.
- No VCD file: `sim/` missing or wrong working directory.
- `x` values in the register file test: `-DSIM_ZERO_REGS` not passed.
- `'iverilog' is not recognized`: PATH not updated; open a new terminal or rerun the installer with the PATH option.
- `tb_hazard_detection_unit` fails to compile with an unknown module `decoder`: the extra source `rtl/decoder.v` is missing from the command.
- `tb_riscv_core` fails to compile with a missing `asm.vh`: `-I tb/test_programs` is missing from the command.
- `tb_pipeline_registers` fails to compile with an unknown module: `rtl/id_ex_reg.v`, `rtl/ex_mem_reg.v` and `rtl/mem_wb_reg.v` are needed as extra sources.
- Core failures print `FAIL [<program>] cycle=<n> check=<name> expected=.. got=..`.
- Forwarding failures print `FAIL <case> signal=<fwd_a_sel|fwd_b_sel> expected=<bits> got=<bits> | rs1=.. rs2=.. uses=.. ex_mem{..} mem_wb{..}`. Hazard failures print the same style with `id_ex{..}` and `redirect`.

## Next phase

Phase 7 and later: not started.
