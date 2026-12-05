# lib/cmd/remove.sh — the cmd_remove command (#51). Sourced by bin/tum
# after lib/core.sh. Mechanically extracted from the original monolithic
# bin/tum; the function body is byte-for-byte identical to that history.

cmd_remove() {                              # cmd_remove <name> [--type layout|util] — remove an installed layout/util (FEAT-3)
  local type="" name=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      -h|--help) tum_help remove; return $? ;;
      --type) [[ $# -ge 2 ]] || { _tum_err "tum remove: --type needs layout|util"; return 2; }; type="$2"; shift 2 ;;
      --type=*) type="${1#--type=}"; shift ;;
      --*) _tum_err "tum remove: unknown option: $1"; return 2 ;;
      *) name="$1"; shift ;;
    esac
  done
  [[ -n "$name" ]] || { _tum_err "tum remove: usage: tum remove <name> [--type layout|util]"; return 2; }
  local dd hits=() f
  dd="$(_tum_datadir)"
  for f in "$dd/layouts/$name.layout" "$dd/utils/$name.util"; do [[ -f "$f" ]] && hits+=("$f"); done
  case "${#hits[@]}" in
    0) _tum_err "tum remove: no installed layout or util named '$name'"; return 1 ;;
    1) ;;
    *) # ambiguous (both a layout and a util) — require --type
       [[ -n "$type" ]] || { _tum_err "tum remove: '$name' is both a layout and a util; use --type layout|util"; return 2; }
       hits=() ; [[ "$type" == layout ]] && [[ -f "$dd/layouts/$name.layout" ]] && hits+=("$dd/layouts/$name.layout")
       [[ "$type" == util    ]] && [[ -f "$dd/utils/$name.util"    ]] && hits+=("$dd/utils/$name.util")
       (( ${#hits[@]} )) || { _tum_err "tum remove: no '$type' named '$name'"; return 1; }
       ;;
  esac
  rm -f "${hits[0]}" || { _tum_err "tum remove: failed to remove '${hits[0]}'"; return 1; }
  _tum_result "${hits[0]}"
  echo "removed: ${hits[0]}" >&2
}