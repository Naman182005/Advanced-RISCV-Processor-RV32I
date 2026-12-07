$ErrorActionPreference = "Stop"
Set-Location (Join-Path $PSScriptRoot "..\..")
New-Item -ItemType Directory -Force reports\interpreter, waves | Out-Null
$t = "tools\rtl_interp\tests"
python "$t\validate_interpreter.py" *> reports\interpreter\validate_interpreter.log
python "$t\run_unit_models.py" *> reports\interpreter\unit_models.log
python "$t\run_core_system.py" 120 both *> reports\interpreter\core_system.log
python "$t\mutation_check.py" *> reports\interpreter\mutation_check.log
python "$t\activity_compare.py" 24 *> reports\interpreter\activity_comparison.log
python "$t\make_waves.py" *> reports\interpreter\make_waves.log
Get-ChildItem reports\interpreter\*.log | ForEach-Object { Get-Content $_ -Tail 2 }
