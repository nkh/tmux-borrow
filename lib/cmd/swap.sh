# lib/cmd/swap.sh — the cmd_swap command (#51). Sourced by bin/tum
# after lib/core.sh. Mechanically extracted from the original monolithic
# bin/tum; the function body is byte-for-byte identical to that history.

cmd_swap() {                               # cmd_swap [[name|slot]] — swap the focused utility with a hidden one (0/1/2 model)
  _tum_reset_overrides
  local -a args=()
  while [[ $# -gt 0 ]]; do
    case "$1" in
      -h|--help) tum_help swap; return $? ;;
      --picker|-P) shift ;;
      *) args+=("$1"); shift ;;
    esac
  done
  (( ${#args[@]} > 2 )) && { _tum_err "tum swap: too many arguments (usage: tum swap [[out] in])"; return 2; }
  # 0-arg: outgoing = focused, incoming = pick from every hidden pane.
  # 1-arg: outgoing = focused, incoming = that name/slot.
  # 2-arg: outgoing = <args[0]> (a shown managed pane by name/slot), incoming = <args[1]>.
  local focused host outgoing want
  focused="$(tum_current_pane)"
  if (( ${#args[@]} == 2 )); then
    outgoing="$(_tum_resolve_shown "${args[0]}")" || { _tum_err "tum swap: no shown managed pane '${args[0]}' to swap out"; return 1; }
    want="${args[1]}"
  else
    outgoing="$focused"
    want="${args[0]:-}"   # empty for 0-arg -> _tum_swap_target matches every hidden pane
  fi
  # the outgoing pane must be a managed utility (we park it). The host itself
  # cannot be parked, so swap with the host focused is an error — `tum flip`
  # brings a hidden pane in without parking anything.
  if ! tum_state_has_prefix "$outgoing"; then
    echo "tum swap: the outgoing pane is not a borrowed utility; nothing to swap out (try 'tum flip $want')" >&2
    return 1
  fi
  # the incoming rejoins beside the outgoing's parent (its @tum-host), not the
  # outgoing itself — the outgoing is about to be parked into the lot.
  host="$(tum_state_get "$outgoing" host)"
  [[ -n "$host" ]] || { _tum_err "tum swap: outgoing pane has no host to rejoin"; return 1; }
  local incoming
  incoming="$(_tum_swap_target "$want")" || { _tum_err "tum swap: no hidden '$want' to bring in"; return 1; }
  [[ -n "$incoming" ]] || { _tum_err "tum swap: no hidden '$want' to bring in"; return 1; }
  # capture the outgoing's place: its geometry and the side it sits on.
  local geom side
  geom="$(tum_state_get "$outgoing" geometry 2>/dev/null)"
  side="$(tum_state_get "$outgoing" position 2>/dev/null)"
  [[ -n "$side" ]] || side="right"          # default side if none recorded
  # park the outgoing (tum_park re-captures geometry; we keep our own copy).
  tum_park "$outgoing" || { _tum_err "tum swap: could not park the outgoing pane"; return 1; }
  # bring the incoming into the outgoing's place: rejoin on the same side, then
  # resize to the captured geometry so the swap preserves the spot.
  tum_state_set "$incoming" position "$side"
  if ! tum_unpark "$incoming" "$host"; then
    # rollback: unpark failed — restore the outgoing to its place, park incoming.
    echo "tum swap: could not bring '$want' in; rolling back" >&2
    tum_state_set "$outgoing" position "$side"
    tum_unpark "$outgoing" "$host" 2>/dev/null || true
    tum_park "$incoming" 2>/dev/null || true
    return 1
  fi
  [[ -n "$geom" ]] && { tum_state_set "$incoming" geometry "$geom"; tum_geom_restore "$incoming" 2>/dev/null || true; }
  _tum_result "$incoming"
}