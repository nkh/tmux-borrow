# lib/cmd/bindings.sh — the cmd_bindings command (#51). Sourced by bin/tum
# after lib/core.sh. Mechanically extracted from the original monolithic
# bin/tum; the function body is byte-for-byte identical to that history.

_tum_popup_size() {                         # -> WxH[%] from --popup-size / TUM_POPUP_SIZE / @tum-popup-size, else default 80%x60%
  # FEAT-2: accepts both cells (100x40) and percent (80%x60%). The default is
  # percent (80%x60%) so the popup scales with the window; a cell size is used
  # verbatim. tmux display-popup accepts both forms, so callers pass W/H as-is.
  local sz="${_TUM_OPT_POPUP_SIZE:-${TUM_POPUP_SIZE:-}}"
  [[ -n "$sz" ]] || sz="$(_tm show-options -v -g @tum-popup-size 2>/dev/null || true)"
  [[ -n "$sz" ]] || sz="80%x60%"            # default 80% x 60% (width x height)
  printf '%s\n' "$sz"
}

cmd_bindings() {                          # cmd_bindings [--popup|-p] — list every binding (stdout; --popup wraps in a read-only display-popup)
  # `tum bindings` prints the binding table to stdout (parsed from
  # tum-bindings.conf — the same source `tum bindings` uses, so the two no
  # longer disagree). `--popup`/`-p` wraps the same text in a read-only tmux
  # display-popup (a quick reminder; press Enter to close). It NEVER runs
  # anything — it is read-only. `--list` is a deprecated alias for
  # the default (stdout), kept for back-compat.
  local popup=0
  while [[ $# -gt 0 ]]; do
    case "$1" in
      -h|--help) tum_help bindings; return $? ;;
      --popup|-p) popup=1; shift ;;
      --list) shift ;;   # deprecated alias for the default (stdout)
      *) _tum_err "tum bindings: unknown option: $1"; return 2 ;;
    esac
  done
  local conf="" cand
  for cand in "${TUM_DATA_DIR:-}" "$_TUM_ROOT/share/tum" "$_TUM_ROOT/scripts"; do
    [[ -n "$cand" && -f "$cand/tum-bindings.conf" ]] && { conf="$cand/tum-bindings.conf"; break; }
  done
  [[ -n "$conf" ]] || { _tum_err "tum bindings: tum-bindings.conf not found"; return 1; }
  local body
  body="$(printf 'tum-borrow key bindings (edit %s to remap):\n\n' "$conf"
    awk '
      /^bind-key -T[[:space:]]/ {
        tbl=$3; key=$4
        if (match($0, /tum [a-z]+/)) summ=substr($0, RSTART, RLENGTH)
        else if (match($0, /switch-client -T [a-z-]+/)) summ=substr($0, RSTART, RLENGTH)
        else summ="(shell)"
        printf "  %-10s %-7s %s\n", tbl, key, summ
      }
    ' "$conf")"
  if (( popup )); then
    # read-only reminder popup; press Enter to close. Never runs a binding.
    local tmp sz W H rc
    tmp="$(mktemp)"; printf '%s\n' "$body" > "$tmp"
    sz="$(_tum_popup_size)"; W="${sz%%x*}"; H="${sz#*x}"
    # FEAT-2: pass W/H as-is — cells (100x40) and percent (80%x60%) both work.
    _tm display-popup -E -w "$W" -h "$H" "less -eXR '$tmp' 2>/dev/null || { cat '$tmp'; printf '\\nPress Enter to close: '; read -r; }" 2>/dev/null
    rc=$?; rm -f "$tmp"
    # headless (no client) or popup unavailable -> fall back to stdout so the
    # list still shows. Never an error.
    (( rc )) && { printf '%s\n' "$body"; return 0; }
    return 0
  fi
  printf '%s\n' "$body"
}
