#!/usr/bin/env bash
# t/steps/48-trie.sh — Step 2 (0.9.0): cmdtrie prefix resolver.
# Verifies the name-only trie resolves unique prefixes, lists ambiguous ones,
# reports NONE for no match, and that the dispatcher uses it. The trie block is
# self-contained (only the _TUM_CMDS array), so section B resets the registry to
# a controlled set and exercises the resolver in isolation.
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck disable=SC1091
source "$HERE/lib/assert.sh"
# shellcheck disable=SC1091
source "$HERE/../bin/tum"

plan "48 — cmdtrie prefix resolver"

# --- A. full names resolve to themselves ---
assert_eq 'OK borrow'  "$(_tum_cmd_resolve borrow)"  "A: full name borrow"
assert_eq 'OK toggle'  "$(_tum_cmd_resolve toggle)"  "A: full name toggle"

# --- B. unique shortest prefix resolves ---
assert_eq 'OK borrow'  "$(_tum_cmd_resolve bo)"  "B: prefix bo -> borrow"
assert_eq 'OK break'   "$(_tum_cmd_resolve br)"  "B: prefix br -> break"
assert_eq 'OK flip'    "$(_tum_cmd_resolve f)"   "B: prefix f -> flip"
assert_eq 'OK adopt'   "$(_tum_cmd_resolve a)"   "B: prefix a -> adopt"
out_i="$(_tum_cmd_resolve i 2>/dev/null)"; rc_i=$?
assert_eq 0 "$rc_i" "B: prefix i -> install (FEAT-3 added install)"
assert_eq 'OK install' "$out_i" "B: prefix i -> install"
assert_eq 'AMBIG list ls' "$(_tum_cmd_resolve l)"   "B: prefix l -> AMBIG (list + ls, FEAT-3)"
# `new` is removed (use `tum borrow --new`); no command starts with 'n' now.
assert_eq 'NONE'       "$(_tum_cmd_resolve n 2>/dev/null)"   "B: prefix n -> NONE (new is gone)"

# b is ambiguous (borrow, break) — a Pass-5 table correction
out="$(_tum_cmd_resolve b 2>/dev/null)"; rc=$?
assert_eq 2 "$rc" "B: b ambiguous (borrow, break)"
assert_contains "$out" 'borrow' "B: b lists borrow"
assert_contains "$out" 'break'  "B: b lists break"

# --- C. ambiguous prefix lists every match ---
out="$(_tum_cmd_resolve c 2>/dev/null)"; rc=$?
assert_eq 2 "$rc" "C: ambiguous prefix returns 2"
assert_contains "$out" 'AMBIG' "C: AMBIG marker"
assert_contains "$out" 'check'      "C: lists check"
assert_contains "$out" 'close'      "C: lists close"
assert_contains "$out" 'complete'   "C: lists complete"

# p is ambiguous: position push pop popup
out="$(_tum_cmd_resolve p 2>/dev/null)"
assert_contains "$out" 'position' "C: p lists position"
assert_contains "$out" 'push'     "C: p lists push"
assert_contains "$out" 'pop'      "C: p lists pop"

# --- D. no match -> NONE, rc 1 ---
out="$(_tum_cmd_resolve zzz 2>/dev/null)"; rc=$?
assert_eq 'NONE' "$out" "D: no match -> NONE"
assert_eq 1 "$rc" "D: no match returns 1"

# empty prefix -> NONE
assert_eq 'NONE' "$(_tum_cmd_resolve '')" "D: empty prefix -> NONE"

# --- E. trie in isolation: reset the registry, exercise OK/AMBIG/NONE ---
# Save the real registry so sections G/H below see the full command set.
_TUM_CMDS_SAVE=("${_TUM_CMDS[@]}")
_TUM_CMDS=()
_tum_cmd_register alpha; _tum_cmd_register beta; _tum_cmd_register alto
# a matches alpha and alto -> ambiguous
out="$(_tum_cmd_resolve a 2>/dev/null)"; rc=$?
assert_eq 2 "$rc" "E: a ambiguous (alpha, alto)"
assert_contains "$out" 'alpha' "E: lists alpha"
assert_contains "$out" 'alto'  "E: lists alto"
# al matches alpha and alto -> still ambiguous
out="$(_tum_cmd_resolve al 2>/dev/null)"; rc=$?
assert_eq 2 "$rc" "E: al ambiguous (alpha, alto)"
assert_eq 'OK alpha' "$(_tum_cmd_resolve alp 2>/dev/null || true)" "E: alp -> alpha unique"
assert_eq 'OK alto'  "$(_tum_cmd_resolve alt 2>/dev/null || true)" "E: alt -> alto unique"
assert_eq 'OK beta'  "$(_tum_cmd_resolve b 2>/dev/null || true)"   "E: b -> beta unique"
assert_eq 'NONE'     "$(_tum_cmd_resolve z 2>/dev/null || true)"   "E: z -> NONE"
# exact match wins even when the token is a prefix of another (pop vs popup)
_tum_cmd_register pop; _tum_cmd_register popup
assert_eq 'OK pop' "$(_tum_cmd_resolve pop 2>/dev/null || true)" "E: exact pop wins over popup prefix"
# Restore the real registry.
_TUM_CMDS=("${_TUM_CMDS_SAVE[@]}")

# --- F. register is idempotent (re-register an existing command) ---
n="${#_TUM_CMDS[@]}"
_tum_cmd_register borrow
assert_eq "$n" "${#_TUM_CMDS[@]}" "F: duplicate register is a no-op"

# --- G. dispatcher integration: unknown command exits 2 ---
tum no-such-cmd >/dev/null 2>&1; assert_eq 2 "$?" "G: unknown command exits 2"

# --- H. dispatcher resolves a prefix to a real command (borrow --help) ---
out="$(tum bo --help 2>/dev/null)"
assert_contains "$out" 'borrow' "H: tum bo --help resolves to borrow"
