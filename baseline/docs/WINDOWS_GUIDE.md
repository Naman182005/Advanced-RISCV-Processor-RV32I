# Windows setup and execution guide

## 1. Install the tools

1. Install Icarus Verilog for Windows (the build from bleyer.org/icarus). Tick **Add executable folder(s) to the user PATH**. GTKWave is bundled.
2. Install VS Code (optional, any editor works).
3. Open a new PowerShell window and check the tools:

```powershell
iverilog -V
vvp -V
gtkwave --version
```

## 2. Extract the project

```powershell
Expand-Archive -Path "$HOME\Downloads\Low_Power_RISCV_Processor_Complete_Final.zip" -DestinationPath "$HOME\Projects" -Force
cd "$HOME\Projects\low_power_riscv_core"
```

If PowerShell blocks scripts, allow them for this window only:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
```

## 3. Run the complete regression

```powershell
scripts\run_unit_tests.bat
echo $LASTEXITCODE
```

The runner executes 14 simulation runs and stops at the first compile error, simulator error, `RESULT: FAIL` or missing `RESULT: PASS`. A full pass prints `ALL UNIT TESTS PASSED` and exit code 0.

Logs go to `sim\<name>.log`, waveforms to `sim\<name>.vcd`.

## 4. Summarize the results

```powershell
powershell -File scripts\summarize_results.ps1
Get-Content reports\regression_summary.md
```

## 5. Run one suite by hand

```powershell
iverilog -g2012 -Wall -I rtl -o sim/tb_clock_gate.vvp rtl/clock_gate.v tb/unit/tb_clock_gate.v
vvp sim/tb_clock_gate.vvp
```

The core suite, low-power configuration:

```powershell
$core = "rtl/reset_sync.v rtl/program_counter.v rtl/if_id_reg.v rtl/decoder.v rtl/immediate_generator.v rtl/register_file.v rtl/hazard_detection_unit.v rtl/id_ex_reg.v rtl/forwarding_unit.v rtl/alu.v rtl/custom_alu_extension.v rtl/branch_unit.v rtl/ex_mem_reg.v rtl/mem_wb_reg.v rtl/perf_counters.v rtl/clock_gate.v tb/models/sim_imem.v tb/models/sim_dmem.v"
$files = $core -split " "
iverilog -g2012 -Wall -I rtl -I tb/test_programs -DSIM_ZERO_REGS -Ptb_riscv_core.LOW_POWER=1 -o sim/tb_riscv_core.vvp rtl/riscv_core.v @files tb/unit/tb_riscv_core.v
vvp sim/tb_riscv_core.vvp
```

Baseline configuration: use `-Ptb_riscv_core.LOW_POWER=0`.

## 6. View waveforms

```powershell
gtkwave sim\tb_riscv_core.vcd --script docs\gtkwave_core.tcl
```

If your GTKWave build does not accept `--script`, use `-S docs\gtkwave_core.tcl`.

Things to look at in the core waveform:

- `load_use_stall` pulses for one cycle after a load whose result is used by the next instruction.
- `redirect_taken` pulses once per taken branch or jump, and `if_id_valid` and `id_ex_valid` drop for the two following cycles.
- `fwd_a_sel` and `fwd_b_sel` change to 1 (EX/MEM) or 2 (MEM/WB) on back-to-back dependences.
- `clk_regfile` only pulses when `commit_reg_write` is set in the previous half cycle.
- `perf_cycles` increments every cycle after reset release, `perf_instret` once per `retire`.

`tb_pipeline_registers.vcd`, `tb_clock_gate.vcd`, `tb_perf_counters.vcd` and `tb_low_power_activity.vcd` are the other waveforms.

## 7. Synthesis (optional)

See `docs/SYNTHESIS.md`.

## Common errors

| Symptom | Cause |
|---|---|
| `iverilog is not recognized` | PATH not updated. Open a new terminal or rerun the installer with the PATH option |
| Missing `asm.vh` | `-I tb/test_programs` missing |
| Unknown module in the core build | A file from the `$core` list is missing |
| `x` values in register reads | `-DSIM_ZERO_REGS` missing |
| No VCD created | `sim` folder missing or wrong working directory |
