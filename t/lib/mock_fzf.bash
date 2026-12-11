# t/lib/mock_fzf.bash — force tum's internal numbered-list picker (no tpick)
# so a test step can exercise the fallback deterministically. Source AFTER
# bin/tum.
#
# The selection tool is `tpick` (configurable via TPICK env / @tum-picker).
# Since issue 18, tpick is AUTO-DEFAULTED when it is on PATH (no config needed),
# so merely unsetting TPICK / @tum-picker is no longer enough — tpick would
# still win. To force the internal fallback we set TUM_NO_TPICK=1 (the opt-out
# that disables the auto-default) AND unset TPICK / clear @tum-picker /
# @tum-chooser. (Do NOT point TPICK at a missing binary: that errors instead of
# falling back.)
#
# Usage in a step:
#   source "$HERE/lib/mock_fzf.bash"
#   printf '1\n' | tum_picker "pick" items out   # picks the first entry

export TUM_NO_TPICK=1
unset TPICK
_tm set-option -gu @tum-picker 2>/dev/null || true
_tm set-option -gu @tum-chooser 2>/dev/null || true
