#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
python3 scripts/check_open_listener_ownership.py
