# lib/cmd/flip.sh — the cmd_flip command (#51). Sourced by bin/tum
# after lib/core.sh. Mechanically extracted from the original monolithic
# bin/tum; the function body is byte-for-byte identical to that history.

_tum_flip_hide() {                         # _tum_flip_hide <pane> -> stash, host cleared, geom captured
  tum_park "$1"
}

# _tum_flip_picker -> list every flippable pane for the current host (shown +
# hidden, per the --picker rule) and flip the picked one.
_tum_flip_picker() {
  local host="$1" id line hostv pushv homev allhost pick
  local -a cands=()
  local -A _TUM_REC=()
  allhost="$(_tm list-panes -a -F '#{pane_id}')"
  while IFS= read -r line; do
    _tum_scan_record "$line"; id="${_TUM_REC[pane]}"
    [[ -n "${_TUM_REC[util]}" ]] || continue
    pushv="${_TUM_REC[push]}"
    [[ -z "$pushv" ]] || continue
    _tum_is_toggle_pane "$id" && continue
    hostv="${_TUM_REC[host]}"
    homev="${_TUM_REC[home]}"
    if [[ -n "$hostv" && "$hostv" == "$host" ]]; then cands+=("$id")
    elif [[ -z "$hostv" ]] && { [[ -z "$homev" ]] || [[ "$homev" == "$host" ]]; }; then cands+=("$id")
    fi
  done < <(_tm list-panes -a -F "$_TUM_SCAN_COLS")
  case "${#cands[@]}" in
    0) return 1 ;;                       # nothing to flip -> silent (rc 1: no-op, non-zero)
    1) _tum_flip_target "${cands[0]}" 2>/dev/null || { local h; h="$(tum_state_get "${cands[0]}" host)"; [[ -n "$h" ]] && _tum_flip_hide "${cands[0]}" || _tum_flip_show "${cands[0]}" "$host"; _tum_result "${cands[0]}"; } ;;
    *) local pick pp
       pick="$(_tum_pick_multi "flip: pick a pane" "${cands[@]}")" || return 1
       [[ -n "$pick" ]] || return 1
       while IFS= read -r pp; do
         [[ -n "$pp" ]] || continue
         hostv="$(tum_state_get "$pp" host)"
         [[ -n "$hostv" ]] && _tum_flip_hide "$pp" || _tum_flip_show "$pp" "$host"
         _tum_result "$pp"
       done <<<"$pick" ;;
  esac
}

cmd_flip() {                               # cmd_flip [target...] [--picker] [--group] [--strict] [-i|--interactive] — multi-target flip (0.9.0)
  local -a targets=()
  while [[ $# -gt 0 ]]; do
    case "$1" in
      -h|--help) tum_help flip; return $? ;;
      -P|--picker)  _TUM_OPT_PICKER=1; shift ;;   # A3: set so _tum_flip_target honors it (leading or trailing)
      --group) _TUM_OPT_GROUP=1; shift ;;   # allow flipping a whole layout namespace (A2)
      --strict|--restore-geometry) _TUM_OPT_STRICT=1; shift ;;   # geometry rework: force the restore policy on the show side
      -i|--interactive) _TUM_OPT_INTERACTIVE=1; shift ;;   # geometry rework: interactive placement on the show side (#28 controller)
      --run|--) _tum_err "tum flip: --run is not accepted (use 'tum borrow --run <cmd>' to run a command)"; return 2 ;;
      --*) _tum_err "tum flip: unknown option: $1"; return 2 ;;
      *)         targets+=("$1"); shift ;;
    esac
  done
  if [[ -n "${_TUM_OPT_PANE:-}" ]]; then        # C2: act on the explicit pane id
    local _op host hostv
    _op="$(_tum_pane_override)" || return $?
    host="$(tum_current_pane)"
    hostv="$(tum_state_get "$_op" host 2>/dev/null)"
    if [[ -n "$hostv" ]]; then _tum_flip_hide "$_op" || return 1; else _tum_flip_show "$_op" "$host" || return 1; fi
    _tum_result "$_op"; return 0
  fi
  local host; host="$(tum_current_pane)"
  if (( ${_TUM_OPT_INTERACTIVE:-0} )); then
    # --interactive: show the hidden utility through the interactive placement
    # controller (U10). Only meaningful on the show side; a hide is immediate.
    _tum_flip_interactive "$host"; return $?
  fi
  if [[ ${#targets[@]} -eq 0 ]]; then
    if (( ${_TUM_OPT_PICKER:-0} )); then _tum_flip_picker "$host"; return $?; fi
    _tum_flip_one ""; return $?
  fi
  local t rc=0 r
  for t in "${targets[@]}"; do
    _tum_flip_target "$t" || r=$?
    [[ -n "${r:-}" ]] && rc=$r && r=""
  done
  return $rc
}

# _tum_flip_interactive <host> — U10: show a hidden reusable utility through the
# interactive placement controller: a placeholder joins beside the host where
# the pane would land; hjkl/HJKL resize it, o/i/u/d cycle the side (written to
# sidef line 2, target on line 1); Enter places (the pane unparks at the chosen
# side, focus lands on it), Esc/q cancels (window restored bit-identical).
_tum_flip_interactive() {
  local host="$1" pick pane out ctrl sidef snap win min ph side placed_side i outcome
  local -a hidden=() sflags=()
  local line id
  local -A _TUM_REC=()
  while IFS= read -r line; do
    _tum_scan_record "$line"; id="${_TUM_REC[pane]}"
    [[ -n "${_TUM_REC[util]}" ]] || continue
    [[ -z "${_TUM_REC[host]}" ]] || continue
    [[ -z "${_TUM_REC[push]}" ]] || continue
    _tum_is_toggle_pane "$id" && continue
    [[ -z "${_TUM_REC[home]}" || "${_TUM_REC[home]}" == "$host" ]] && hidden+=("$id")
  done < <(_tm list-panes -a -F "$_TUM_SCAN_COLS")
  case "${#hidden[@]}" in
    0) return 1 ;;
    1) pane="${hidden[0]}" ;;
    *) pick="$(_tum_pick_multi "flip interactive: pick a pane" "${hidden[@]}")" || return 1
       [[ -n "$pick" ]] || return 1
       pane="$(head -1 <<<"$pick")" ;;
  esac
  side="$(tum_state_get "$pane" position 2>/dev/null)"
  [[ -z "$side" ]] && side=right
  case "$side" in right) sflags=(-h);; left) sflags=(-h -b);; bottom) sflags=(-v);; top) sflags=(-v -b);; *) sflags=(-h);; esac
  win="$(_tm display-message -p -t "$host" '#{window_id}' 2>/dev/null)"
  snap="$(_tm list-panes -t "$win" -F '#{pane_id} #{pane_left} #{pane_top} #{pane_width} #{pane_height}' 2>/dev/null)"
  min="$(_tm show-options -g -v @tum-min-pane-size 2>/dev/null || true)"
  out="$(mktemp)"; rm -f "$out"; ctrl="$(mktemp)"; sidef="$(mktemp)"; rm -f "$sidef"
  # live-content preview (U9): snapshot the hidden pane's screen into a file
  # the placeholder replays under the banner — you see WHAT you are placing,
  # not just where. Empty snapshot -> no content section.
  contentf="$(_tum_capture_content "$pane")" || contentf=""
  printf '%s\n%s\n' "$host" "$side" > "$sidef"
  TUM_PREVIEW_SIDE="$side" _tum_preview_ctrl_write "$ctrl" "$out" "${min:-}" "$sidef" "$contentf"
  ph="$(_tm split-window "${sflags[@]}" -F '#{pane_id}' -P -d -t "$host" "bash $ctrl $out ${min:-0} $sidef${contentf:+ $contentf}")" \
    || { _tum_err "tum flip: interactive split failed"; rm -f "$ctrl" "$sidef"; return 1; }
  _tm select-pane -t "$ph" 2>/dev/null || true
  for ((i=0; i<600; i++)); do [[ -e "$out" ]] && break; sleep 0.1; done
  outcome="$(cat "$out" 2>/dev/null)"
  placed_side="$side"; [[ -s "$sidef" ]] && placed_side="$(sed -n '2p' "$sidef" 2>/dev/null)"
  [[ -z "$placed_side" ]] && placed_side="$side"
  rm -f "$ctrl" "$out" "$sidef"; [[ -n "$contentf" ]] && rm -f "$contentf"
  _tm kill-pane -t "$ph" 2>/dev/null || true
  case "$outcome" in
    place)
      # remember the chosen side, then unpark through the sized-join path
      tum_state_set "$pane" position "$placed_side"
      tum_unpark "$pane" "$host" || return 1
      _tm select-pane -t "$pane" 2>/dev/null || true
      _tum_result "$pane"; return 0 ;;
    *) _tum_preview_restore "$snap"; return 1 ;;
  esac
}
