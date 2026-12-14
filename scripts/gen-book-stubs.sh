#!/usr/bin/env bash
# scripts/gen-book-stubs.sh — write the draft chapter stubs for the mdbook.
#
# The book's sidebar (SUMMARY.md) shows ALL twelve chapters plus the four
# appendices; only 1, 2, 3 and 8 are written. mdbook's create-missing would
# render an empty page for a missing file; this script instead writes a short
# honest stub ("forthcoming") lifted from docs/book/outline.md, so the shape
# of the book is visible without the outline and the stubs can never drift
# from it. Existing chapters are never touched.
#
# Usage: scripts/gen-book-stubs.sh [--check]
#   (no flags)  write the stub files
#   --check     exit 1 if any stub is missing or differs (for CI)
set -euo pipefail
cd "$(dirname "$0")/.."
BOOK=docs/book
OUTLINE="$BOOK/outline.md"
CHECK=0
[[ "${1:-}" == "--check" ]] && CHECK=1

# stub <file> <title> <outline-chapter-number> — body lifted from outline.md.
# The outline's chapter sections are "## Chapter N — <title>"; the appendices
# are one section, so appendix bodies are passed as literal text instead.
outline_body() {  # outline_body <chapter-number>
  awk -v n="$1" '
    index($0, "## Chapter " n " ") == 1 { on=1; next }
    on && /^## / { exit }
    on { print }
  ' "$OUTLINE" | sed -e 's/\[written\].*//' -e '/^[[:space:]]*$/d'
}

write_stub() {  # write_stub <file> <title> <body...>
  local file="$1" title="$2"; shift 2
  local tmp body
  body="$*"
  tmp="$(mktemp)"
  cat > "$tmp" <<EOF
# $title (forthcoming)

This chapter is not written yet. The plan below is lifted from
[outline.md](outline.md); when the chapter is written, it replaces this stub.

$body

---

*Everything else in the book is usable today: start at the
[introduction](README.md), or read the [outline](outline.md) for the shape of
the whole tour.*
EOF
  if (( CHECK )); then
    cmp -s "$tmp" "$BOOK/$file" || { echo "STUB DRIFT (or missing): $BOOK/$file" >&2; rm -f "$tmp"; exit 1; }
    rm -f "$tmp"
  else
    mv "$tmp" "$BOOK/$file"
  fi
}

write_stub ch04-adopt-break.md "Chapter 4 — Adopt and break, taming wild panes" "$(outline_body 4)"
write_stub ch05-lots-tags-sessions.md "Chapter 5 — Lots, tags, sessions" "$(outline_body 5)"
write_stub ch06-saving-the-moment.md "Chapter 6 — Saving the moment" "$(outline_body 6)"
write_stub ch07-dynamic-layouts.md "Chapter 7 — Dynamic layouts, your tmux as code" "$(outline_body 7)"
write_stub ch09-scripting.md "Chapter 9 — Scripting tum" "$(outline_body 9)"
write_stub ch10-keymaps.md "Chapter 10 — Keymaps and ergonomics" "$(outline_body 10)"
write_stub ch11-mcp.md "Chapter 11 — MCP: an AI that arranges your panes" "$(outline_body 11)"
write_stub ch12-cheatsheet.md "Chapter 12 — Cheat sheet and reference map" "$(outline_body 12)"
write_stub appendix-a-glossary.md "Appendix A — Glossary" \
  "The terms the book and the manpages share: stash, utility, host, lot, tag, owned versus pool, and the push stack — each with its one-line definition, so a chapter can use the word and point here instead of re-explaining."
write_stub appendix-b-layout-spec.md "Appendix B — The .layout spec" \
  "The full member-line grammar of the .layout DSL (anchor, side, size, command, reuse, focus), environment expansion, and the path-resolution rules — the reference behind chapters 7 and 8."
write_stub appendix-c-util-spec.md "Appendix C — The .util spec" \
  "Every .util field (command, args, cwd, slot, input, use-process-env, environment defaults), the {{placeholder}} create-time prompt mechanism, and the name-validation rules — the reference behind chapters 2 and 6."
write_stub appendix-d-manpage-xref.md "Appendix D — Manpage cross-reference" \
  "A table from each tum command to its manpage and to the book chapter that shows it in action, so the narrative layer and the reference layer stay bridged in both directions."
