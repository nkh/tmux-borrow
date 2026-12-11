# lib/cmd/config.sh — the cmd_config command (#51). Sourced by bin/tum
# after lib/core.sh. Mechanically extracted from the original monolithic
# bin/tum; the function body is byte-for-byte identical to that history.

_tum_config_file() {                       # _tum_config_file -> the config file path ($XDG_CONFIG_HOME/tum/config)
  printf '%s/tum/config\n' "${XDG_CONFIG_HOME:-$HOME/.config}"
}

# _tum_config_load <file> — read key=value lines and set @tum-* globals (issue 19).
_tum_config_load() {
  local file="$1" k v
  [[ -f "$file" ]] || return 0
  while IFS='=' read -r k v || [[ -n "$k" ]]; do
    [[ "$k" =~ ^[a-z][a-z-]*$ ]] || continue   # skip comments / blanks
    _tm set-option -g "@tum-$k" "$v" 2>/dev/null || true
  done < "$file"
}

# _tum_config_write <file> <key> <val> — upsert one key=value line (issue 19).
_tum_config_write() {
  local file="$1" key="$2" val="$3" dir
  dir="$(dirname "$file")"; mkdir -p "$dir" 2>/dev/null
  if [[ -f "$file" ]] && grep -q "^$key=" "$file" 2>/dev/null; then
    local tmp; tmp="$(mktemp)"
    awk -v k="$key" -v v="$val" 'BEGIN{FS=OFS="="} $1==k{$2=v} {print}' "$file" > "$tmp" && mv "$tmp" "$file"
  else
    printf '%s=%s\n' "$key" "$val" >> "$file"
  fi
}

# _tum_config_init <file> — write a commented default config file (issue 19).
_tum_config_init() {
  local file="$1" dir i k
  dir="$(dirname "$file")"; mkdir -p "$dir" 2>/dev/null
  [[ -f "$file" ]] && { _tum_err "tum config: $file already exists (not overwritten)"; return 1; }
  {
    printf '# tum config — key=value lines (uncomment to set). tum config --load re-reads this.\n'
    for i in "${!_TUM_CFG_ORDER[@]}"; do
      printf '# %s=%s\t(%s)\n' "${_TUM_CFG_ORDER[i]}" "${_TUM_CFG_DEFAULTS[i]}" "${_TUM_CFG_STATUS[i]}"
    done
  } > "$file"
  echo "tum config: wrote $file"
}

cmd_config() {                             # cmd_config [--schema|--load|--init] [key [value]] — schema view + get/set (issue 19)
  # `tum config` prints the full schema: every known key, its current value (or
  # (unset)), its default, and whether it is honored or a no-op. `tum config <key>`
  # gets one; `tum config <key> <value>` sets @tum-<key> live AND persists it to
  # the config file. `--load` re-reads the file into @tum-* (after a server
  # restart); `--init` writes a commented default config file.
  local cfg; cfg="$(_tum_config_file)"
  while [[ $# -gt 0 ]]; do
    case "$1" in
      -h|--help) tum_help config 2>/dev/null || { echo "tum config [--schema|--load|--init] [key [value]]" >&2; return 0; } ;;
      --list|--schema) shift ;;   # the default; print the schema table
      --load) _tum_config_load "$cfg"; _tum_err "tum config: loaded $cfg"; return $? ;;
      --init) _tum_config_init "$cfg"; return $? ;;
      *) break ;;
    esac
  done
  local key="${1:-}" val="${2:-}"
  if [[ -z "$key" ]]; then
    printf '%-18s %-20s %-20s %s\n' "KEY" "VALUE" "DEFAULT" "STATUS"
    local i k cur
    for i in "${!_TUM_CFG_ORDER[@]}"; do
      k="${_TUM_CFG_ORDER[i]}"
      cur="$(_tm show-options -g -v "@tum-$k" 2>/dev/null)"
      printf '%-18s %-20s %-20s %s\n' "$k" "${cur:-(unset)}" "${_TUM_CFG_DEFAULTS[i]}" "${_TUM_CFG_STATUS[i]}"
    done
  # also show any set @tum-* keys not in the schema (custom) — but skip internal
  # markers. @tum-config-loaded is the autoload stamp (a unix timestamp, not user
  # config); per-pane @tum-* state is never global so it does not appear here.
  # Only real user config shows as custom. (Read only the key — the first field —
  # so a value with spaces does not overflow the KEY column.)
  local seen; seen="$(printf '%s\n' "${_TUM_CFG_ORDER[@]}")"
  while IFS= read -r k; do
    [[ -n "$k" ]] || continue
    grep -qx "$k" <<<"$seen" && continue
    [[ "$k" == "config-loaded" ]] && continue
    cur="$(_tm show-options -g -v "@tum-$k" 2>/dev/null)"
    printf '%-18s %-20s %-20s %s\n' "$k" "${cur:-(unset)}" "-" "custom"
  done < <(_tm show-options -g 2>/dev/null | awk '/^@tum-/{k=$1; sub(/^@tum-/,"",k); print k}')
    return 0
  fi
  if [[ $# -lt 2 ]]; then
    local v; v="$(_tm show-options -g -v "@tum-$key" 2>/dev/null)"
    [[ -n "$v" ]] && printf '%s\n' "$v" || return 1
    return 0
  fi
  _tm set-option -g "@tum-$key" "$val" 2>/dev/null || { _tum_err "tum config: could not set @tum-$key"; return 1; }
  _tum_config_write "$cfg" "$key" "$val"
  _tum_say 'tum config: @tum-%s=%s (live; saved to %s)\n' "$key" "$val" "$cfg"
}
