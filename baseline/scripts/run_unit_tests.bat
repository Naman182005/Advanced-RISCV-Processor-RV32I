@echo off
setlocal
cd /d "%~dp0\.."
if not exist sim mkdir sim

call :run tb_alu alu.v "" ""
if errorlevel 1 goto :failed
call :run tb_immediate_generator immediate_generator.v "" ""
if errorlevel 1 goto :failed
call :run tb_program_counter program_counter.v "" ""
if errorlevel 1 goto :failed
call :run tb_register_file register_file.v "-DSIM_ZERO_REGS" ""
if errorlevel 1 goto :failed
call :run tb_decoder decoder.v "" ""
if errorlevel 1 goto :failed
call :run tb_forwarding_unit forwarding_unit.v "" ""
if errorlevel 1 goto :failed
call :run tb_hazard_detection_unit hazard_detection_unit.v "" "rtl\decoder.v"
if errorlevel 1 goto :failed

call :run tb_pipeline_registers if_id_reg.v "" "rtl\id_ex_reg.v rtl\ex_mem_reg.v rtl\mem_wb_reg.v rtl\clock_gate.v"
if errorlevel 1 goto :failed
call :run tb_custom_alu_extension custom_alu_extension.v "" ""
if errorlevel 1 goto :failed
call :run tb_riscv_core riscv_core.v "-DSIM_ZERO_REGS -I tb\test_programs -Ptb_riscv_core.LOW_POWER=0" "rtl\reset_sync.v rtl\program_counter.v rtl\if_id_reg.v rtl\decoder.v rtl\immediate_generator.v rtl\register_file.v rtl\hazard_detection_unit.v rtl\id_ex_reg.v rtl\forwarding_unit.v rtl\alu.v rtl\custom_alu_extension.v rtl\branch_unit.v rtl\ex_mem_reg.v rtl\mem_wb_reg.v rtl\perf_counters.v rtl\clock_gate.v tb\models\sim_imem.v tb\models\sim_dmem.v" tb_riscv_core_baseline
if errorlevel 1 goto :failed
call :run tb_perf_counters perf_counters.v "" ""
if errorlevel 1 goto :failed
call :run tb_clock_gate clock_gate.v "" ""
if errorlevel 1 goto :failed
call :run tb_riscv_core riscv_core.v "-DSIM_ZERO_REGS -I tb\test_programs -Ptb_riscv_core.LOW_POWER=1" "rtl\reset_sync.v rtl\program_counter.v rtl\if_id_reg.v rtl\decoder.v rtl\immediate_generator.v rtl\register_file.v rtl\hazard_detection_unit.v rtl\id_ex_reg.v rtl\forwarding_unit.v rtl\alu.v rtl\custom_alu_extension.v rtl\branch_unit.v rtl\ex_mem_reg.v rtl\mem_wb_reg.v rtl\perf_counters.v rtl\clock_gate.v tb\models\sim_imem.v tb\models\sim_dmem.v" tb_riscv_core_low_power
if errorlevel 1 goto :failed
call :run tb_low_power_activity riscv_core.v "-DSIM_ZERO_REGS -I tb\test_programs" "rtl\reset_sync.v rtl\program_counter.v rtl\if_id_reg.v rtl\decoder.v rtl\immediate_generator.v rtl\register_file.v rtl\hazard_detection_unit.v rtl\id_ex_reg.v rtl\forwarding_unit.v rtl\alu.v rtl\custom_alu_extension.v rtl\branch_unit.v rtl\ex_mem_reg.v rtl\mem_wb_reg.v rtl\perf_counters.v rtl\clock_gate.v tb\models\sim_imem.v tb\models\sim_dmem.v"
if errorlevel 1 goto :failed

echo ALL UNIT TESTS PASSED
exit /b 0

:failed
echo UNIT TESTS FAILED
exit /b 1

:run
set TOP=%1
set RTL=%2
set FLAGS=%~3
set EXTRA=%~4
set TAG=%~5
if "%TAG%"=="" set TAG=%TOP%
echo === %TAG% ===
iverilog -g2012 -Wall -I rtl %FLAGS% -o sim\%TAG%.vvp rtl\%RTL% %EXTRA% tb\unit\%TOP%.v
if errorlevel 1 (
    echo COMPILE FAILED: %TAG%
    exit /b 1
)
vvp sim\%TAG%.vvp > sim\%TAG%.log
set VVPSTATUS=%errorlevel%
type sim\%TAG%.log
if not "%VVPSTATUS%"=="0" (
    echo SIMULATION ERROR: %TAG%
    exit /b 1
)
findstr /C:"RESULT: FAIL" sim\%TAG%.log >nul
if not errorlevel 1 (
    echo --^> %TAG% FAILED
    exit /b 1
)
findstr /C:"RESULT: PASS" sim\%TAG%.log >nul
if errorlevel 1 (
    echo --^> %TAG% FAILED
    exit /b 1
)
echo --^> %TAG% PASSED
echo.
exit /b 0
