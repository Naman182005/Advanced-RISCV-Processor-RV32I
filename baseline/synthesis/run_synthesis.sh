#!/usr/bin/env bash
cd "$(dirname "$0")/.." || exit 1
mkdir -p reports

if ! command -v yosys >/dev/null 2>&1; then
    echo "yosys was not found on PATH. No synthesis was run and no reports were produced."
    exit 2
fi

if [ -n "$1" ]; then
    export LIBERTY="$(realpath "$1")"
fi

for lp in 0 1; do
    if ! LOW_POWER=$lp yosys -q -c synthesis/synth_yosys.tcl; then
        echo "yosys failed for LOW_POWER=$lp"
        exit 1
    fi
done

if [ -n "$LIBERTY" ] && command -v sta >/dev/null 2>&1; then
    for tag in baseline low_power; do
        TAG=$tag sta -no_splash -exit synthesis/sta_opensta.tcl
    done
else
    echo "OpenSTA step skipped: needs the sta executable and a Liberty file."
fi

echo "Synthesis finished. Reports are in the reports folder."
exit 0
