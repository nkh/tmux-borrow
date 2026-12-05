#!/usr/bin/env bash
# scripts/run-test.sh — indexed manual test runner for the tum project.
# Usage:
#   scripts/run-test.sh              # list all tests with indices
#   scripts/run-test.sh 13           # run test 13 (bash impl)
#   scripts/run-test.sh 13 perl      # run test 13 against the perl port
#   scripts/run-test.sh 13 p         # (same — 'p' is shorthand for perl)
#   scripts/run-test.sh all          # run the full bash suite
#   scripts/run-test.sh all perl     # run the full perl suite
#
# Each test runs against a private tmux server (socket tum-test), so your live
# tmux sessions are never touched. Output is shown live so you can watch the
# PASS/FAIL lines as they happen.
set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/.." && pwd)"
cd "$ROOT"

export PATH="/home/z/.local/bin:$PATH"

IMPL="bash"
if [[ "${2:-}" == "perl" || "${2:-}" == "p" ]]; then
  IMPL="perl"
fi
export TUM_IMPL="$IMPL"

# enumerate test steps (strip the .sh, sort numerically)
list_tests() {
  local i=0
  for f in $(ls t/steps/*.sh 2>/dev/null | sort -t/ -k3 -V); do
    local name="$(basename "$f" .sh)"
    i=$((i+1))
    printf '%3d  %s\n' "$i" "$name"
  done
}

if [[ -z "${1:-}" ]]; then
  echo "tum test runner — pick a test by index (or 'all'). Implementation: $IMPL"
  echo
  list_tests
  echo
  echo "Usage: $0 <index|all|name> [bash|perl]"
  exit 0
fi

if [[ "$1" == "all" ]]; then
  echo "=== running full suite ($IMPL) ==="
  make test 2>&1
  exit $?
fi

# resolve the argument: a number (index), or a step name
STEP=""
if [[ "$1" =~ ^[0-9]+$ ]]; then
  # numeric index -> map to the Nth test step
  local_i=0
  for f in $(ls t/steps/*.sh 2>/dev/null | sort -t/ -k3 -V); do
    local_i=$((local_i+1))
    if [[ "$local_i" -eq "$1" ]]; then
      STEP="$(basename "$f" .sh)"
      break
    fi
  done
  if [[ -z "$STEP" ]]; then
    echo "no test at index $1 (run '$0' with no args to list)" >&2
    exit 1
  fi
else
  STEP="$1"
fi

echo "=== test $STEP ($IMPL) ==="
make test-"$STEP" 2>&1
