#!/usr/bin/env bash
# t/steps/70-no-kill-wording.sh — Step 7 (issue 7): "kill" must not appear in
# user-facing prose. The verb is "close" everywhere a person reads it. The tmux
# primitives `kill-pane`/`kill-window`/`kill-server`/`kill-session` and the OS
# signal sense `kill -0`/`kill -9` are allowed (they name real things, not tum's
# close operation). Internal dev docs (implementation-roadmap, phase3-roadmap)
# are out of scope.
#
# Run:  make test-70-no-kill-wording   (pure grep; does not need tmux)
set -uo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck disable=SC1091
source "$HERE/lib/assert.sh"

plan "70 — no 'kill' wording in user-facing text"

ROOT="$(cd "$HERE/.." && pwd)"

# User-facing reference docs only.
USER_DOCS=(
  "$ROOT"/man/*.md
  "$ROOT"/README.md
  "$ROOT"/docs/getting-acquainted.md
  "$ROOT"/docs/design-overview.md
  "$ROOT"/docs/tmux-borrow-requirements.md
  "$ROOT"/docs/design-rationale.md
)

# Whole-word kill/kill(killed)/kill(kills)/kill(killing), excluding the tmux
# primitives and the OS signal sense. A match here is a bug.
forbid_re='\b(kill|kills|killed|killing)\b'
allow_re='kill-pane|kill-window|kill-server|kill-session|killp|kill -[09]'

viol="$(grep -rhIE "$forbid_re" "${USER_DOCS[@]}" 2>/dev/null | grep -vIE "$allow_re")"
if [[ -z "$viol" ]]; then
  ok "no forbidden 'kill' in user-facing prose"
else
  fail "forbidden 'kill' wording remains:"
  printf '%s\n' "$viol" >&2
fi

exit 0
