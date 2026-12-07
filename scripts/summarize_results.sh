#!/usr/bin/env bash
cd "$(dirname "$0")/.." || exit 1
mkdir -p reports
{
    echo "# Regression summary"
    echo
    echo "| Suite | Result | Summary line |"
    echo "|---|---|---|"
    for log in sim/*.log; do
        name=$(basename "$log" .log)
        result=$(grep "RESULT:" "$log" | tail -n 1)
        summary=$(grep "^\[tb_" "$log" | tail -n 1)
        echo "| $name | $result | $summary |"
    done
    echo
    echo "## Performance statistics"
    echo
    grep "^PERF" sim/tb_riscv_core_low_power.log 2>/dev/null | sed 's/^/- /'
    echo
    echo "## Switching activity, baseline versus low power"
    echo
    grep "^ACTIVITY" sim/tb_low_power_activity.log 2>/dev/null | sed 's/^/- /'
} > reports/regression_summary.md
echo "Wrote reports/regression_summary.md"
