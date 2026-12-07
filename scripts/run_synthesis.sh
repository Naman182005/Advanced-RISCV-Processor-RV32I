#!/usr/bin/env bash
cd "$(dirname "$0")/.." || exit 1
exec bash synthesis/run_synthesis.sh "$@"
