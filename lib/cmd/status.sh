# lib/cmd/status.sh — the cmd_status command (#51). Sourced by bin/tum
# after lib/core.sh. Mechanically extracted from the original monolithic
# bin/tum; the function body is byte-for-byte identical to that history.

# _tum_status_for <pane> -> the glyph string for one pane:
#  - a borrowed pane: <borrowed-glyph> <util>, with a leading ! if its host died
#  - a host pane: <host-glyph> if it has borrowed things attached, else empty
_tum_status_for() {
  local pane="$1" host_g borrowed_g
  host_g="$(_tum_glyph @tum-host-glyph "÷")"
  borrowed_g="$(_tum_glyph @tum-borrowed-glyph "§")"
  if tum_state_has_prefix "$pane"; then
    local utilv hostv allhost prefix=""
    utilv="$(tum_state_get "$pane" util)"
    hostv="$(tum_state_get "$pane" host)"
    if [[ -n "$hostv" ]]; then              # shown: orphan if the host pane is gone
      allhost="$(_tm list-panes -a -F '#{pane_id}')"
      grep -qx "$hostv" <<<"$allhost" || prefix="!"
    fi
    printf '%s%s %s\n' "$prefix" "$borrowed_g" "$utilv"
    return 0
  fi
  # host pane: show the glyph only when THIS pane actually parked a hidden
  # utility (parkhost == this pane). A pool utility parked from pane A must not
  # make pane B show the host glyph — only the parking pane gets the reminder
  # (issue A1). A shown utility is visible beside you already, so it does NOT
  # trigger a glyph.
  if [[ -n "$(_tum_hidden_parked_for "$pane")" ]]; then
    printf '%s\n' "$host_g"
  else
    printf '\n'
  fi
}

_tum_status_bar() {                        # -> aggregate bar string: <glyph> <live>/<orphan>/<detached>
  local id line hostv pushv allhost live=0 orphan=0 detached=0 glyph
  local -A _TUM_REC=()
  allhost="$(_tm list-panes -a -F '#{pane_id}')"
  while IFS= read -r line; do
    _tum_scan_record "$line"; id="${_TUM_REC[pane]}"
    [[ -n "${_TUM_REC[util]}" ]] || continue
    hostv="${_TUM_REC[host]}"
    pushv="${_TUM_REC[push]}"
    if [[ -n "$pushv" ]]; then detached=$((detached+1))
    elif [[ -z "$hostv" ]]; then detached=$((detached+1))
    elif grep -qx "$hostv" <<<"$allhost"; then live=$((live+1))
    else orphan=$((orphan+1)); fi
  done < <(_tm list-panes -a -F "$_TUM_SCAN_COLS")
  glyph="$(_tum_glyph @tum-borrowed-glyph "§")"
  printf '%s %d/%d/%d\n' "$glyph" "$live" "$orphan" "$detached"
}

cmd_status() {                              # cmd_status [pane_id|--bar] -> glyph string / aggregate bar
  local pane="${1:-}"
  if [[ "$pane" == "--bar" ]]; then _tum_status_bar; return $?; fi
  [[ -n "$pane" ]] || pane="$(tum_current_pane)"
  _tum_status_for "$pane"
}
