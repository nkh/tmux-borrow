# lib/cmd/restore.sh — the cmd_restore command (#51). Sourced by bin/tum
# after lib/core.sh. Mechanically extracted from the original monolithic
# bin/tum; the function body is byte-for-byte identical to that history.

cmd_restore() {
  local file="" session=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      -h|--help) tum_help restore 2>/dev/null || { echo "tum restore <file> [--session <name>]" >&2; return 0; } ;;
      --session) [[ $# -ge 2 ]] || { _tum_err "tum restore: $1 needs a name"; return 2; }; session="$2"; shift 2 ;;
      *) [[ -z "$file" ]] && file="$1" && shift || { _tum_err "tum restore: unexpected: $1"; return 2; } ;;
    esac
  done
  [[ -n "$file" ]] || { _tum_err "tum restore: needs a window-snapshot JSON file (from `tum save --window`)"; return 2; }
  [[ -f "$file" ]] || { _tum_err "tum restore: no such file: $file"; return 1; }
  # Native bash engine (lib/tree.sh) — #51 removed the python tum-tree.py.
  TUM_SOCKET="${TUM_SOCKET:-}" _tum_tree_replay "$file" "$session"
}