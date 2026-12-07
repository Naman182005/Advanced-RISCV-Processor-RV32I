#!/usr/bin/env bash

cd "$(dirname "$0")/.." || exit 1
exec "${PYTHON:-python3}" scripts/regress.py --group original "$@"
