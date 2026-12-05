#!/usr/bin/env bash
# t/steps/49-version.sh — Step 3 (0.10.0): version flag.
# `tum -V` / `tum --version` print 0.10.0 and exit 0. Extra args are ignored.
# `tum borrow -V` is an error (top-level only). No tmux needed.
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck disable=SC1091
source "$HERE/lib/assert.sh"
# shellcheck disable=SC1091
source "$HERE/../bin/tum"

plan "49 — version flag (-V / --version)"

# --- A. the version constant ---
assert_eq '0.10.0' "$TUM_VERSION" "A: TUM_VERSION is 0.10.0"

# --- B. tum -V prints the version, exit 0 ---
out="$(tum -V)"; rc=$?
assert_eq '0.10.0' "$out" "B: tum -V prints 0.10.0"
assert_eq 0 "$rc" "B: tum -V exits 0"

# --- C. tum --version prints the version, exit 0 ---
out="$(tum --version)"; rc=$?
assert_eq '0.10.0' "$out" "C: tum --version prints 0.10.0"
assert_eq 0 "$rc" "C: tum --version exits 0"

# --- D. extra args after -V are ignored ---
out="$(tum -V extra-arg --foo)"; rc=$?
assert_eq '0.10.0' "$out" "D: tum -V extra ignores extras"
assert_eq 0 "$rc" "D: tum -V extra exits 0"

# --- E. tum borrow -V is an error (top-level only) ---
tum borrow -V >/dev/null 2>&1; rc=$?
[[ $rc -ne 0 ]] && ok "E: tum borrow -V errors (rc=$rc)" || fail "E: tum borrow -V should error"

# --- F. -V works even with leading global options ---
out="$(tum --no-popup -V)"; rc=$?
assert_eq '0.10.0' "$out" "F: tum --no-popup -V prints 0.10.0"
assert_eq 0 "$rc" "F: tum --no-popup -V exits 0"
