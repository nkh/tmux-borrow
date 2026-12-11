# lib/cmd/close.sh — the cmd_close command (#51). Sourced by bin/tum
# after lib/core.sh. Mechanically extracted from the original monolithic
# bin/tum; the function body is byte-for-byte identical to that history.

# _tum_name_matches <token> <name> -> 0 if the token (as a glob, trailing *
# implied when it has no glob chars) matches the full name OR any ':'-split
# part of it. Pure (no tmux), so the namespace-matching rules are testable.
#   `top`   matches top, dev:top, debug:top, dev:topping (the `top`/`topping` part)
#   `dev:t` matches dev:top, dev:tail (full name `dev:t*`), NOT debug:top
_tum_name_matches() {
  local token="$1" name="$2" glob part matched=0
  local -a parts
  glob="$token"
  [[ "$glob" == *'*'* || "$glob" == *'?'* || "$glob" == *'['* ]] || glob="${glob}*"
  [[ "$name" == $glob ]] && matched=1
  if [[ $matched -eq 0 ]]; then
    IFS=':' read -ra parts <<<"$name"
    for part in "${parts[@]}"; do [[ "$part" == $glob ]] && { matched=1; break; }; done
  fi
  return $(( 1 - matched ))
}

_tm_kill()  { _tm kill-pane -t "$1"; }

# _tum_close_orphans — kill every managed pane whose host pane is dead (host set
# but not present among live panes).
_tum_close_orphans() {
  _tum_cleanup_toggle_sessions             # always reap dead-host toggle lots (Step 19)
  local id line util hostv allhost closed=0
  local -A _TUM_REC=()
  allhost="$(_tm list-panes -a -F '#{pane_id}' 2>/dev/null)"
  while IFS= read -r line; do
    _tum_scan_record "$line"; id="${_TUM_REC[pane]}"
    util="${_TUM_REC[util]}"
    [[ -n "$util" ]] || continue
    hostv="${_TUM_REC[host]}"                    # F3: read from the scan row, not a per-pane tum_state_get
    [[ -n "$hostv" ]] || continue
    grep -qx "$hostv" <<<"$allhost" && continue   # host alive -> not an orphan
    _tm_kill "$id"; closed=$((closed+1))
  done < <(_tm list-panes -a -F "$_TUM_SCAN_COLS" 2>/dev/null)
  if (( closed )); then _tum_say 'closed %d %s\n' "$closed" "$(tum_plural "$closed" orphan orphans)"
  else return 1; fi   # no orphans -> silent (rc 1)
}

# _tum_close_many <all> <yes> — build managed-pane items (paneid<TAB>"util (state)"),
# pick with tpick --multi + a pane-capture preview (unless all+yes), and
# kill each selected pane. Used by `tum close --multi` and `tum close --all`.
_tum_close_many() {
  local all="$1" yes="$2" items out id line utilv hostv allhost key lbl preview killed raw
  local -A _TUM_REC=()
  items="$(mktemp)"; out="$(mktemp)"; raw="$(mktemp)"
  allhost="$(_tm list-panes -a -F '#{pane_id}')"
  while IFS= read -r line; do
    _tum_scan_record "$line"; id="${_TUM_REC[pane]}"
    [[ -n "${_TUM_REC[util]}" ]] || continue
    printf '%s\t%s\n' "$id" "$(_tum_ls_row_from_rec "$allhost")" >> "$raw"
  done < <(_tm list-panes -a -F "$_TUM_SCAN_COLS")
  _tum_picker_rows < "$raw" > "$items"; rm -f "$raw"
  [[ -s "$items" ]] || { rm -f "$items" "$out"; return 1; }
  if [[ "$all" -eq 1 && "$yes" -eq 1 ]]; then
    cp "$items" "$out"
  else
    preview="$(_tum_pane_preview)"
    tum_picker "close: mark panes to close" "$items" "$out" "$preview" --multi \
      || { rm -f "$items" "$out"; return 1; }
  fi
  closed=0
  while IFS= read -r line; do
    [[ -z "$line" ]] && continue
    key="${line%%$'\t'*}"
    [[ -n "$key" ]] && { _tm_kill "$key"; closed=$((closed+1)); }
  done < "$out"
  rm -f "$items" "$out"
  _tum_say 'closed %d %s\n' "$closed" "$(tum_plural "$closed" pane panes)"
  return 0
}

cmd_close() {                              # cmd_close [glob...] [--session X|--orphans|--all|--yes|--picker] (0.9.0)
  # Bare `tum close` opens the picker over every managed pane. With one or more
  # glob tokens, close every managed pane whose full name (<ns>:<util>) matches
  # any glob (via _tum_name_matches). --session X filters to a stash
  # session first. --orphans kills panes whose host pane is dead. --all kills
  # every managed pane (use --yes to skip confirmation). --session toggle
  # (literal) errors (ambiguous with the tum-toggle-* lots).
  local all=0 yes=0 orphans=0 picker=0 sess=""
  local -a globs=()
  while [[ $# -gt 0 ]]; do
    case "$1" in
      -h|--help) tum_help close; return $? ;;
      --all|-a)    all=1; shift ;;
      --yes|-y)    yes=1; shift ;;
      --orphans)   orphans=1; shift ;;
      --picker|--multi|-m) picker=1; shift ;;
      --session) [[ $# -ge 2 ]] || { _tum_err "tum close: --session needs a name"; return 2; }
                 _tum_valid_name "$2" "session" || return $?
                 sess="$2"; shift 2 ;;
      *) globs+=("$1"); shift ;;
    esac
  done
  # the dispatcher strips --session into _TUM_OPT_SESSION; honor it if set
  [[ -z "$sess" && -n "${_TUM_OPT_SESSION:-}" ]] && sess="$_TUM_OPT_SESSION"
  [[ "$sess" == "toggle" ]] && { _tum_err "tum close: --session toggle is not allowed (ambiguous with the tum-toggle-* lots)"; return 2; }

  if [[ -n "${_TUM_OPT_PANE:-}" ]]; then        # C2: close the explicit pane id
    local _op; _op="$(_tum_pane_override)" || return $?
    _tm_kill "$_op"
    _tum_say 'closed 1 pane\n'
    return 0
  fi
  if (( orphans )); then _tum_close_orphans; return $?; fi
  # globs (a name) come BEFORE the bare --all: `tum close foo --all` closes every
  # match of foo without a picker; `tum close foo` closes all matches too, but
  # shows a multi-select picker first when more than one matches (issue: close).
  if [[ ${#globs[@]} -gt 0 || -n "$sess" ]]; then _tum_close_globs "$sess" "$all" "${globs[@]}"; return $?; fi
  if (( all )); then _tum_close_many 1 "$yes"; return $?; fi
  if (( picker )); then _tum_close_many 0 "$yes"; return $?; fi
  # bare -> picker over every managed pane
  _tum_close_many 0 "$yes"
}
