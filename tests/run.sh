#!/usr/bin/env bash
# Headless tests (CI runs this too). Exit code = failed checks.
set -euo pipefail
cd "$(dirname "$0")/.."
# (cquit 2: reached only when the spec fails to load; a run quits by itself)
nvim --headless -u tests/minimal_init.lua -c "luafile tests/keydojo_spec.lua" -c "cquit 2"
