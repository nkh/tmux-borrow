# lib/cmd/list.sh — the cmd_list command (#51). Sourced by bin/tum
# after lib/core.sh. Mechanically extracted from the original monolithic
# bin/tum; the function body is byte-for-byte identical to that history.

# ─── install / list / remove (FEAT-3) ───────────────────────────────────────
# Manage the layouts/utils installed under the data dir ($(DATADIR)/layouts,
# $(DATADIR)/utils). `tum borrow <name>` looks here as well as ~/.config/tum.
_tum_install_summary() {                    # _tum_install_summary <file> -> one-line summary
  local f="$1" line
  while IFS= read -r line; do
    [[ "$line" =~ ^[[:space:]]*# ]] && continue
    [[ "$line" =~ ^[[:space:]]*$ ]] && continue
    printf '%s' "${line:0:60}"; return 0
  done < "$f" 2>/dev/null
  printf '%s' "-"
}

cmd_list() {                                # cmd_list [--type layout|util] — list installed layouts + utils (FEAT-3)
  local type=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      -h|--help) tum_help list; return $? ;;
      --type) [[ $# -ge 2 ]] || { _tum_err "tum list: --type needs layout|util"; return 2; }; type="$2"; shift 2 ;;
      --type=*) type="${1#--type=}"; shift ;;
      --*) _tum_err "tum list: unknown option: $1"; return 2 ;;
      *) _tum_err "tum list: unexpected argument: $1"; return 2 ;;
    esac
  done
  case "$type" in ""|layout|util) ;; *) _tum_err "tum list: --type must be layout or util"; return 2 ;; esac
  local dd f name summ
  dd="$(_tum_datadir)"
  local -a kinds=()
  [[ -z "$type" || "$type" == layout ]] && kinds+=(layouts)
  [[ -z "$type" || "$type" == util ]]    && kinds+=(utils)
  local found=0
  for k in "${kinds[@]}"; do
    for f in "$dd/$k"/*.layout "$dd/$k"/*.util; do
      [[ -f "$f" ]] || continue
      name="$(basename "$f")"; name="${name%.*}"
      summ="$(_tum_install_summary "$f")"
      printf '%-16s %-6s %s\n' "$name" "${k%s}" "$summ"
      found=1
    done
  done
  (( found )) || { echo "(no layouts or utils installed in $dd)" >&2; return 1; }
}
