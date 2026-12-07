#!/bin/sh
cd "$(dirname "$0")/../.." || exit 1
mkdir -p reports/interpreter waves
set -e
python3 tools/rtl_interp/tests/validate_interpreter.py > reports/interpreter/validate_interpreter.log 2>&1
python3 tools/rtl_interp/tests/run_unit_models.py > reports/interpreter/unit_models.log 2>&1
python3 tools/rtl_interp/tests/run_core_system.py 120 both > reports/interpreter/core_system.log 2>&1
python3 tools/rtl_interp/tests/mutation_check.py > reports/interpreter/mutation_check.log 2>&1
python3 tools/rtl_interp/tests/activity_compare.py 24 > reports/interpreter/activity_comparison.log 2>&1
python3 tools/rtl_interp/tests/make_waves.py > reports/interpreter/make_waves.log 2>&1
tail -n 2 reports/interpreter/*.log
