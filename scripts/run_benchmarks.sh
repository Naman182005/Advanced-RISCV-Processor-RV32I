#!/usr/bin/env bash
cd "$(dirname "$0")/.." || exit 1
PY="${PYTHON:-python3}"
command -v "$PY" >/dev/null 2>&1 || { echo "ERROR: python3 not found"; exit 2; }
"$PY" scripts/regress.py --group bench "$@"
status=$?
if [ $status -eq 0 ]; then "$PY" scripts/bench_report.py || status=1; fi
exit $status
