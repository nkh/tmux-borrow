# lib/cmd/push.sh — the cmd_push command (#51). Sourced by bin/tum
# after lib/core.sh. Mechanically extracted from the original monolithic
# bin/tum; the function body is byte-for-byte identical to that history.

_tm_move()  { _tm move-pane -s "$1" -t "$2" -d; }                                  # move pane to dst

# ─── flip / hide / geometry (Phase 3; geometry rework) ────────────────────────
tum_geom_capture() {                       # tum_geom_capture <pane> -> geom + geompct + windims + anchor
  # Geometry rework: capture records the pane's own WxH AND the context it
  # lives in, so a later show can tell "window unchanged -> restore exactly"
  # from "window changed -> fit today's window" (_tum_geom_policy).
  #   geometry = WxH cells          (kept: absolute size at capture)
  #   geompct  = WpHp percent       (NEW: fraction of the window at capture)
  #   windims  = WxH of the window  (NEW: unchanged-window detection)
  #   anchor   = %id of the pane the utility is joined BESIDE in the tree
  local pane="$1" g wv hv W H
  g="$(_tm display-message -p -t "$pane" '#{pane_width}x#{pane_height}')"
  tum_state_set "$pane" geometry "$g"
  wv="$(_tm display-message -p -t "$pane" '#{window_width}')"
  hv="$(_tm display-message -p -t "$pane" '#{window_height}')"
  # NOTE: bash clears BASH_REMATCH for every =~ in a compound [[ a && b ]], so
  # the shape checks and the capture match run as SEPARATE tests.
  if [[ "$g" =~ ^([0-9]+)x([0-9]+)$ ]]; then
    W="${BASH_REMATCH[1]:-0}"; H="${BASH_REMATCH[2]:-0}"
    if [[ "$wv" =~ ^[0-9]+$ ]] && [[ "$hv" =~ ^[0-9]+$ ]] && (( wv > 0 && hv > 0 )); then
      tum_state_set "$pane" windims "${wv}x${hv}"
      tum_state_set "$pane" geompct "$(( (W * 100 + wv / 2) / wv ))x$(( (H * 100 + hv / 2) / hv ))"
    fi
  fi
  tum_state_set "$pane" anchor "$(_tum_geom_anchor "$pane")"
}

# _tum_geom_anchor <pane> -> the pane id this utility splits beside (its tree
# parent), "" if none derivable. Adjacency: panes touch across a separator
# (pane_right/bottom are EXCLUSIVE bounds; a neighbor's left sits a separator
# width to the RIGHT of our right edge — 2+ cells). We pick, among band-sharing
# candidates, the nearest one by edge distance, so "B right of A, C under B"
# resolves B's anchor to A and C's anchor to B.
_tum_geom_anchor() {
  local pane="$1" pl pt pr pb l t r b id best="" bestd=999999 d
  pl="$(_tm display-message -p -t "$pane" '#{pane_left}')"
  pt="$(_tm display-message -p -t "$pane" '#{pane_top}')"
  pr="$(_tm display-message -p -t "$pane" '#{pane_right}')"
  pb="$(_tm display-message -p -t "$pane" '#{pane_bottom}')"
  [[ "$pl" =~ ^[0-9]+$ ]] || return 0
  while IFS=$'\t' read -r l t r b id; do
    [[ "$l" =~ ^[0-9]+$ ]] || continue
    d=""
    # neighbor to our LEFT (we are its right child): bands overlap, its right edge at/behind our left
    if (( b > pt && t < pb && r <= pl )); then d=$(( pl - r ))
    # neighbor ABOVE (we are its bottom child)
    elif (( r > pl && l < pr && b <= pt )); then d=$(( pt - b ))
    # neighbor to our RIGHT (we are its left child)
    elif (( b > pt && t < pb && l >= pr )); then d=$(( l - pr ))
    # neighbor BELOW (we are its top child)
    elif (( r > pl && l < pr && t >= pb )); then d=$(( t - pb ))
    else continue; fi
    (( d < bestd )) && { bestd=$d; best="$id"; }
  done < <(_tm list-panes -t "$(_tm display-message -p -t "$pane" '#{window_id}')" \
            -F '#{pane_left}	#{pane_top}	#{pane_right}	#{pane_bottom}	#{pane_id}')
  [[ -n "$best" ]] && printf '%s' "$best"
  return 0
}

# _tum_geom_side_of <pane> -> right|left|top|bottom: the side of its anchor
# the pane sits on (right if its left edge is beside a neighbor, top if its
# top edge is below one, …). Default "right" when no neighbor is derivable
# (a lone pane in the window, or an unresolvable tree).
_tum_geom_side_of() {
  local pane="$1" a
  a="$(_tum_geom_anchor "$pane")"
  [[ -z "$a" ]] && { printf 'right'; return 0; }
  local pl pt al at
  pl="$(_tm display-message -p -t "$pane" '#{pane_left}')"
  pt="$(_tm display-message -p -t "$pane" '#{pane_top}')"
  al="$(_tm display-message -p -t "$a" '#{pane_left}')"
  at="$(_tm display-message -p -t "$a" '#{pane_top}')"
  [[ "$pl" =~ ^[0-9]+$ && "$al" =~ ^[0-9]+$ ]] || { printf 'right'; return 0; }
  if (( pl > al )); then printf 'right'
  elif (( pl < al )); then printf 'left'
  elif (( pt > at )); then printf 'bottom'
  elif (( pt < at )); then printf 'top'
  else printf 'right'; fi
  return 0
}

# ─── push / pop (Phase 4) — a LIFO stack independent of pool/owned (N4) ────────
_tum_push_next_seq() {                     # -> max(push) + 1 across all managed panes
  local max=0 v id line
  local -A _TUM_REC=()
  while IFS= read -r line; do
    _tum_scan_record "$line"; id="${_TUM_REC[pane]}"
    [[ -n "${_TUM_REC[util]}" ]] || continue
    v="${_TUM_REC[push]}"
    [[ "$v" =~ ^[0-9]+$ ]] && [[ "$v" -gt "$max" ]] && max="$v"
  done < <(_tm list-panes -a -F "$_TUM_SCAN_COLS")
  echo $((max+1))
}

cmd_push() {                               # cmd_push — detach tum_target onto the stack
  local pane seq
  if [[ -n "${_TUM_OPT_PANE:-}" ]]; then        # C2: push the explicit pane id
    pane="$(_tum_pane_override)" || return $?
  else
    pane="$(tum_target "push: pick a pane")" || return 1
    [[ -z "$pane" ]] && return 1
  fi
  seq="$(_tum_push_next_seq)"
  tum_ensure_hidden
  tum_geom_capture "$pane"                 # record the shown size
  _tm_move "$pane" "$(tum_hidden_session):"
  tum_state_set "$pane" host ""            # detach (home untouched)
  tum_state_set "$pane" parkhost ""        # pushed panes don't carry a flip-host (issue A1)
  tum_state_set "$pane" push "$seq"        # onto the stack
  _tum_result "$pane"
}
