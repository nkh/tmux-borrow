#!/usr/bin/env bash
# t/steps/93-tags.sh — #30: richer `tags:` variant + `description:`.
# A .util may declare `tags:` (comma-separated category labels) and
# `description:` (human text). `tum ls` shows a Tags column (when any row has
# tags) and `tum ls --tag <label>` filters by a label (whitespace-trimmed).
# Runs against bash and perl.
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck disable=SC1091
source "$HERE/lib/assert.sh"
# shellcheck disable=SC1091
source "$HERE/lib/harness.sh"
# shellcheck disable=SC1091
source "$HERE/../bin/tum"

export TUM_SOCKET="$TUM_TEST_SOCKET"
tum_server_start

plan "93 — #30 tags: / description: / tum ls --tag"

XDG="$(mktemp -d)"; export XDG_CONFIG_HOME="$XDG"
mkdir -p "$XDG/tum"
printf 'command: sleep\nargs: 1000\ntags: monitoring, system\ndescription: process viewer\n' > "$XDG/tum/top.util"
printf 'command: sleep\nargs: 1000\ntags: database\n' > "$XDG/tum/db.util"

_tm new-session -d -s s93 -x 200 -y 24
host="$(_tm new-window -P -F '#{pane_id}' -t s93 -n w)"
export TUM_TARGET_PANE="$host"
cmd_borrow top >/dev/null
cmd_borrow db  >/dev/null

# T1: the Tags column appears (header + a label) when a row carries tags.
out="$(COLUMNS=200 cmd_ls 2>/dev/null)"
assert_contains "$out" "Tags" "T1: Tags column header shown"
assert_contains "$out" "monitoring" "T1: a tag label appears in the Tags column"

# T2: --tag monitoring lists only `top` (not `db`).
out="$(COLUMNS=200 cmd_ls --tag monitoring 2>/dev/null)"
assert_contains    "$out" "top" "T2: --tag monitoring lists top"
assert_not_contains "$out" "db"  "T2: --tag monitoring excludes db"

# T3: --tag database lists only `db` (not `top`).
out="$(COLUMNS=200 cmd_ls --tag database 2>/dev/null)"
assert_contains    "$out" "db"  "T3: --tag database lists db"
assert_not_contains "$out" "top" "T3: --tag database excludes top"

# T4: --tag <unknown> matches nothing -> silent (empty), rc 0.
out="$(COLUMNS=200 cmd_ls --tag nope 2>/dev/null)"; rc=$?
assert_eq "0" "$rc" "T4: --tag <unknown> exits 0"
assert_eq "" "$out" "T4: --tag <unknown> lists nothing"

# T5: `description:` is parsed and retrievable from the def rep.
desc="$(tum_defs_get description <<<"$(tum_defs_parse "$XDG/tum/top.util")")"
assert_eq "process viewer" "$desc" "T5: description: parses to its value"
