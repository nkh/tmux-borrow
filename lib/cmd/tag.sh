# lib/cmd/tag.sh — the cmd_tag command (#51). Sourced by bin/tum
# after lib/core.sh. Mechanically extracted from the original monolithic
# bin/tum; the function body is byte-for-byte identical to that history.

cmd_tag() {                               # cmd_tag <ref> <newtag> | <newtag> | --pane %id <newtag> — retag a pane's flip slot (A3)
  # A3 redesign: the slot IS the globally-unique instance tag. `tum tag` renames
  # it. Two-arg form: <ref> finds the pane to retag (matches its current tag OR
  # utility name); <newtag> is the new slot. Multiple <ref> matches -> picker.
  # One-arg form (no --pane): retag the focused borrowed pane. --pane: retag the
  # explicit pane. In every form the new tag must be globally free, or the
  # rename is refused (no two tags are the same).
  local ref="${1:-}" newtag="${2:-}" pane line id slotv utilv
  local -A _TUM_REC=()

  # resolve which pane to retag, and what the new tag is
  if [[ -n "${_TUM_OPT_PANE:-}" ]]; then        # C2: --pane %id <newtag>
    newtag="$ref"; ref=""
    [[ -n "$newtag" ]] || { _tum_err "tum tag: usage: tum tag --pane <id> <newtag>"; return 2; }
    _tum_valid_name "$newtag" "tag" || return $?
    pane="$(_tum_pane_override)" || return $?
  elif [[ -n "$newtag" ]]; then                 # two-arg: <ref> <newtag>
    _tum_valid_name "$ref" "ref" || return $?
    _tum_valid_name "$newtag" "tag" || return $?
    # find the pane(s) whose current slot == <ref> OR util name == <ref> (exact).
    # A slot match is unique (at most one); a util-name match can be many.
    local -a hits=()
    while IFS=$'\t' read -r line; do
      _tum_scan_record "$line"; id="${_TUM_REC[pane]}"
      [[ -n "${_TUM_REC[util]}" ]] || continue
      slotv="${_TUM_REC[slot]}"; utilv="${_TUM_REC[util]}"
      [[ "$slotv" == "$ref" || "$utilv" == "$ref" ]] || continue
      hits+=("$id")
    done < <(_tm list-panes -a -F "$_TUM_SCAN_COLS")
    case "${#hits[@]}" in
      0) _tum_err "tum tag: no pane matches '$ref' (no tag or utility named '$ref')"; return 1 ;;
      1) pane="${hits[0]}" ;;
      *) # multiple matches -> picker (label = "util (state, slot)")
         local pick
         pick="$(_tum_pick_multi "tag: pick a pane to retag to '$newtag'" "${hits[@]}")" || return 1
         [[ -n "$pick" ]] || return 1
         pane="$(head -1 <<<"$pick")" ;;
    esac
  else                                          # one-arg: <newtag> — resolve the target (BUG-1)
    newtag="$ref"; ref=""
    [[ -n "$newtag" ]] || { _tum_err "tum tag: usage: tum tag <ref> <newtag>  |  tum tag <newtag>  |  tum tag --pane <id> <newtag>"; return 2; }
    _tum_valid_name "$newtag" "tag" || return $?
    # BUG-1: resolve the target in priority order — focused borrowed pane first
    # (tum_target covers the focused + shown-beside-host cases), then a single
    # hidden reusable utility, then a picker over the hidden set, else error.
    # The hidden fallback is the piece that was missing (flip's helper reused).
    local _thost; _thost="$(tum_current_pane)"
    pane="$(tum_target "tag: pick a pane to retag to '$newtag'" 2>/dev/null)"
    if [[ -z "$pane" ]]; then
      local -a _hidden=() _h
      while IFS= read -r _h; do [[ -n "$_h" ]] && _hidden+=("$_h"); done < <(_tum_hidden_reusable "$_thost")
      case "${#_hidden[@]}" in
        0) _tum_err "tum tag: no borrowed pane focused here (or name one: tum tag <ref> <newtag>)"; return 1 ;;
        1) pane="${_hidden[0]}" ;;
        *) local _pick
           _pick="$(_tum_pick_multi "tag: pick a pane to retag to '$newtag'" "${_hidden[@]}")" || return 1
           [[ -n "$_pick" ]] || return 1
           pane="$(head -1 <<<"$_pick")" ;;
      esac
    fi
  fi

  # A3: global uniqueness — refuse if another pane already owns <newtag>.
  _tum_slot_is_taken "$newtag" "$pane" && {
    _tum_err "tum tag: tag '$newtag' is already in use by another utility"; return 1; }
  tum_state_set "$pane" slot "$newtag"
  _tum_result "$pane"
}