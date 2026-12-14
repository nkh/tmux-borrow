#!/usr/bin/env perl
# tum.pl — a Perl rewrite of tum (tmux utility-pane manager).
# Single file, no external (CPAN) dependencies — Perl 5 core only.
# State-compatible with the Bash tum: the same @tum-* pane options and the same
# tum-hidden / tum-toggle-<host> stash sessions, so the two can manage the
# same workspace interchangeably.
#
# Design notes (the rewrite avoids defects flagged in the source-code analysis):
#  - State is read in ONE batched `tmux list-panes -a -F` call (scan_panes) with
#    a tab-delimited format parsed into hashes — no N+1 per-field reads and no
#    key=value; string re-parse (analysis F3/F4).
#  - One override variable per concept (%OPT), read uniformly by every command
#    (analysis F1/F2); --position is a single variable, leading or trailing.
#  - Env-inherited defaults are captured once at startup and restored on entry
#    (analysis F6): `_TUM_OPT_DRY_RUN=1 tum ...` survives reset.
#  - Names are validated; ;, =, control chars, and whitespace are rejected at
#    every parse site — utility/slot/session/--set/--tag (analysis F11).
#  - state_get distinguishes unset from tmux failure (analysis F9).
#  - resolve_action / resolve_target return their result (no side-effect
#    globals); the chooser menu goes to stderr so callers capture only the
#    result (analysis F5). resolve_action reuses hidden OR orphan instances,
#    skips pushed panes, honors home, and picks when several match.
#  - Layouts (multi-member borrow) are supported, parity with bash.
use strict;
use warnings;
use File::Glob qw(:bsd_glob);
use File::Basename qw(dirname basename);
use JSON::PP ();

our $TUM_VERSION = "0.10.0";

# option globals (single source of truth — analysis F1/F2). Declared before any
# sub that references it so the lexical is visible to the tmux wrapper below.
our %OPT;
our %DEF;   # env-inherited defaults, captured once at startup (analysis F6)
# reset working opts to the env-inherited defaults (F6): a value exported into the
# environment before tum runs (e.g. `_TUM_OPT_DRY_RUN=1 tum ...`) survives, and
# per-call --flags still reset cleanly on the next entry (no inter-call leak).
_capture_env_defaults();
reset_globals();

# ─── tmux wrapper ───────────────────────────────────────────────────────────
# Honors TUM_TMUX (binary) and TUM_SOCKET (-L). --dry-run prints the command to
# stderr and skips mutating subcommands; reads still run so logic stays sound.
our %READ_SUBS = map { $_ => 1 } qw(
  show-options show-hooks show-buffer show-environment show-messages
  list-panes list-sessions list-windows list-keys list-buffers list-clients
  list-environment display-message display-popup has-session info capture-pane
  server-info
);

# run a mutating tmux command (returns success)

# ─── option globals (single source of truth — analysis F1/F2) ───────────────
# %OPT / reset_globals declared near the top (before the tmux wrapper).

# ─── state model ────────────────────────────────────────────────────────────
our @STATE_FIELDS = qw(util host home slot geometry src layout session push position exit parkhost geompct windims anchor restorepolicy);
# scan_panes -> array of hashrefs, ONE tmux call (analysis F3/F4 fix).
# Format: pane_id \t util \t host \t ... (tab-separated raw @tum-* values).
# Built with single-quoted '#{@tum-' literals so Perl does not interpolate the
# @ sigil (the old "#{@tum-...}" form lost the leading # to Perl's @{...} deref).
our $SCAN_FMT = '#{pane_id}' . join('', map { "\t" . '#{@tum-' . $_ . '}' } @STATE_FIELDS);

# state_get <pane> <field> -> (value, status) where status: "set" | "unset" | "error"

# ─── panes & sessions ───────────────────────────────────────────────────────
# _pane_resolve_index <index> -> pane id (%N) at <index> in the current window
# (the focused/target pane's window), via list-panes. Mirror bash
# _tum_pane_resolve_index. Returns the id (truthy) on success; prints an error
# and returns "" (falsy) on out-of-range. Used by the dispatcher to turn
# `--pane <index>` into the resolved id in $OPT{pane}.
# _pane_override -> the validated $OPT{pane} id, or undef. Mirror bash
# _tum_pane_override. Returns the id on success; exits 2 on malformed/dead/
# unmanaged; returns undef when --pane was not given (caller falls back).

# ─── stash ────────────────────────────────────────────────────────────
our %SIDE_FLAGS = (right => "-h", left => "-h -b", bottom => "-v", top => "-v -b");

# ─── toggle lot name ────────────────────────────────────────────────────────

# ─── name validation (analysis F11) ─────────────────────────────────────────
# Rejects the characters that would corrupt the scan or the public
# tum:field=value; string API: ';', '=', control chars, and whitespace. Empty is
# allowed (means "unset"), matching the bash _tum_valid_name contract.
# _valid_or_die <value> <label> -> die with the standard message on rejection.

# ─── definitions (.util / .layout) ──────────────────────────────────────────
# FEAT-3: the data dir — TUM_DATA_DIR / installed share/tum / source root.
# _pick_def_path [extra-dir] -> full path of a picked .util/.layout (via picker).
# `tum borrow --picker [dir]` uses this: list every .util/.layout in the config
# dir(s) AND (if given) in <extra>, pop a chooser, return the full path. Items
# are "full-path\tname" so tpick shows the name (field 2) while the returned key
# (field 1) is the unambiguous full path. Parity with bash _tum_pick_def_path.
# defs_parse <file> -> hashref of key=>[values] (members keyed under __members__)
# special def keys (not member lines in a .layout, not env vars). Parity with
# bash _TUM_DEF_SPECIAL. NOTE: `input` is special (collected separately); there
# is NO `env:` directive — every other non-special key in a .util IS an env var.
our %DEF_SPECIAL = map { $_ => 1 } qw(command args cwd slot input use-process-env layout_id focus exit min-size restore-policy tags description);
# layout_get <attrs_string> <attr> -> value (undef if absent). Splits the member
# attr string on commas and returns the named attr's value. anchor defaults to
# "host". Mirrors bash tum_layout_get.

# ─── tpick (the selection tool; user-configurable, internal fallback) ────────
# The selection tool is `tpick`. Configurable via the TPICK env var or the
# @tum-picker tmux option. @tum-chooser is the legacy chooser contract
# ($script prompt items out) and wins if set. Behavior (parity with bash
# tum_picker/tum_chooser):
#   - @tum-chooser set  -> use it; ERROR if the script is not on PATH.
#   - TPICK/@tum-picker set -> use tpick; ERROR if the binary is not on PATH.
#   - neither set       -> internal numbered-list fallback (reads stdin).
# tpick() returns one item (scalar); tpick_multi() returns a list (for --multi).
our $PREVIEW;   # PICK-3: preview template for the next tpick call (set by pane pickers)
# _pane_preview -> a preview template that captures pane {1}'s screen, clipped
# to FZF_PREVIEW_LINES/COLUMNS by tum-clip-preview (ANSI-aware). Mirrors bash
# _tum_pane_preview. PICK-3: sized by fzf, not the popup size.

# ─── command resolution (trie) ──────────────────────────────────────────────
our %CMD;   # name => code ref

# ─── target resolution (name / ns:util / glob on full name) ─────────────────

# ─── global option parser (leading globals only — analysis F1 fix) ──────────

# ─── borrow / create ────────────────────────────────────────────────────────
# _exit_cmdstr <policy> <cmdstr> -> cmdstr wrapped for shell:* (parity with
# bash _tum_exit_cmdstr). For `shell` / `shell:<cmd>`, append `; exec <shell>`
# so a shell takes over after the utility's command exits (no dead pane, no
# remain-on-exit needed). close/keep/keep:failed pass through unchanged.
# _exit_apply <pane> <policy> -> set remain-on-exit for keep / keep:failed.
# Called right after split-window starts the command (same race note as bash:
# an instantly-exiting command can exit before the option lands; realistic
# keep/keep:failed commands are long-running, so this is deterministic in
# practice). close/shell need no remain-on-exit.
# ─── inputs / env / argv / validate (parity with bash tum_subst_inputs etc.) ──
our %_INPUTS;   # name -> value, filled by _prompt_inputs
# _prompt_inputs <parsed> -> 1 ok, die on failure. issue 1/2: each `input:` line
# is `<name> [default=<v>] [choices=<a,b>]`; shell out to tprompt (hard dep) with
# positional specs `name|prompt|default|values`. tprompt auto-selects --interactive
# (tty: prompts) or --scripted (pipe: uses defaults, errors without), and reads
# stdin answers one per input. Output `name=value` lines fill %_INPUTS.
# _subst_inputs <str> -> str with {{name}} replaced by the prompted value.
# _argv_tokenize <s> -> @tokens. Shell-like split: whitespace separates; single
# or double quotes group (and are removed); no expansion, no escapes. Mirrors
# bash tum_argv (rule B).
# _apply_env <parsed> -> @env_pairs ("key=val"). Honors use-process-env=yes: if
# the var is set in the shell environment, the shell value wins over the file.
# _validate <cmd> <parsed> -> 1 ok, die on bad command or invalid env key.
# _borrow_resolve <name> <host> -> ($action, $pane). Mirrors bash tum_resolve:
#   none   = a shown instance bound to this host (return its pane, no-op)
#   show   = a hidden reusable instance (pool or owned-by-host, not pushed, or
#            whose host is dead) -> unpark it; picker if several
#   create = none reusable -> create fresh
# _apply_sets <parsed> <sets_arrayref> -- apply `--set key=value` overrides to
# the parsed def: special keys (command/args/cwd/slot/exit/...) replace %p, env
# keys replace or append to __envs__. Parity with bash tum_defs_apply_set.
# ─── #29: opt-in destination size check (parity with bash _tum_min_size_check /
# _tum_size_check_run). Shared by the creators and the #28 pseudo-pane controller.
# _min_size_check <pane> <min-rows> -> 1 if large enough (or no min / unreachable),
# 0 if too small. A non-numeric or <=0 min means "no minimum"; a dead pane -> 1.
# _size_check_run <pane> <name> <declared-min> -> "" proceed (ok or warned),
# "warn" (warned, proceed), "refuse" (too small + refuse; caller kills the pane).
# Effective min: the .util's `min-size:` (opts the utility in) then @tum-min-pane-size.
# Mode: --check-minimum-size refuses; --check-size / @tum-check-small warn; a
# declared min-size: warns even with no flag. "" when there is no min or it's off.
# _def_label <file> -> picker display label: basename + "(min N)" if the .util
# declares min-size: + " [too small]" when a check is active and the current host
# pane is smaller than min. Layouts get the bare basename.
# _util_tags <util> -> the comma-joined `tags:` labels from the utility's .util
# definition ("" if no def or no tags). Used by `tum ls` for the Tags column and
# the --tag filter (#30). Parity with bash _tum_util_tags.
# ─── #28: interactive preview via a tum-controlled placeholder pane ───────────
# _preview_ctrl_write_perl <file> <out> <min> — write the perl controller that
# owns the modal key loop in the placeholder (parity with bash _tum_preview_ctrl_write).
# _preview_restore <snap> — resize each pane back to its captured width×height.
# borrow_preview <name> <host> <home> — parity with bash _tum_borrow_preview.
# Split an empty placeholder running the controller; block until place/cancel;
# on place re-split the host with the real utility at the chosen geometry; on
# cancel kill the placeholder and restore the window. No state until place.

# ─── layouts (multi-member borrow) — parity with bash _tum_borrow_layout ─────
# _slot_for <host> [declared] -> a free flip slot (globally unique, pool-based reuse).
# Charset matches bash: 1-9, 0, a-z (36 single-char slots). A freed slot (pane
# closed) is reused — scan_managed() only sees live panes. A3: the declared
# slot is honored only if free (exact test); the caller checks _slot_is_taken
# separately to error on a taken --tag (hard request) vs. fall back (a .util
# slot: hint).
# _slot_is_taken <slot> [except-pane] -> 1 if another pane owns <slot> globally,
# 0 if free. A3: the single uniqueness check shared by --tag (create) and
# cmd_tag (retag). [except-pane] lets cmd_tag exclude the pane being retagged.
# _create_member <anchor> <side> <size> <cmdstr> -> new pane id. <cmdstr> is a
# single sh command string (each token already quoted); tmux split-window runs
# it via its own sh -c, so `shell:` wrapping and multi-token adhoc commands work.
# _layout_reuse_target <name> <host> -> a hidden reusable pane id (undef if none).
# A hidden managed pane named <name> this host may show (pool or owned-by-host,
# not on the push stack). Mirrors bash _tum_layout_reuse_target.
# _layout_existing <name> <host> -> ($state, $pane): a shown (for this host) or
# hidden (pool/owned) instance of <name>, not on the push stack. Used by the
# idempotent layout borrow (0.10.0) so a second `tum borrow <layout>` rejoins
# instead of duplicating. Empty -> none, caller creates fresh.
# _member_def <name> -> a layout member's .util path. Resolve from the defs dirs
# first; when a layout was loaded BY PATH (--deffile), also look in the layout
# file's own directory so a self-contained layout works without installing.
# Parity with bash _tum_member_def.
# _member_util_cmdstr <mname> -> ($cmdstr, $exitv): parse the member's .util,
# build a single sh command string (with shell: wrapping) and resolve exit.
# borrow_layout <name> <host> <home> <tag> -> group slot. Each member resolves
# its own .util, splits beside its anchor (host or an earlier member), gets its
# own slot; a distinct group slot is stamped as layout=lid:gslot on every member.
# Member attrs (parity with bash _tum_borrow_layout):
#   command=<cmd> -> adhoc member (run verbatim, no .util, exit=close)
#   reuse=yes      -> bring a hidden instance into the group (join-pane); if
#                     none is hidden, create fresh and say so on stderr




# ─── flip ───────────────────────────────────────────────────────────────────
# _tum_is_toggle_pane <pane> -> true if the pane lives in a tum-toggle-<host>
# lot (managed by `tum toggle`, not `flip`). flip skips these, exactly like bash.
# _tum_target <host> [prompt] -> the pane flip should act on when no token is
# given: the focused pane if it is managed, else the single shown utility bound
# to the host (undef if none / ambiguous). Mirrors bash tum_target. PICK-1: each
# caller passes its own verb (default "flip: pick a pane").
# _hidden_reusable <host> -> hidden managed panes this host may show (pool: any;
# owned: only its home). Pushed panes and toggle panes are excluded.
# _flip_hide <pane> -> park (geom capture, move to lot, host cleared).
# _flip_show <pane> <host> -> unpark beside host AND restore the captured geom
# (bash _tum_flip_show calls tum_geom_restore after tum_unpark).
# _resolve_targets <tok> -> every managed pane matching the token (name/ns), shown OR hidden.
# _flip_label <pane> -> "util (state, slot)" for picker display (issue 11).
# ls_row($p, $live) -> tab-delimited `tum ls` row for one pane hashref (PICK-2:
# the ONE formatter cmd_ls and every picker call, so they can never drift).
# Fields: util layout host home type slot geom age pane state.
# _picker_rows(@items) -> align each "key\tf1\tf2..." item's fields to each
# column's max width, space-joined (like `tum ls`), keeping the key clean so the
# picker returns a bare pane id. PICK-2: pickers show the same columns as ls.
# _flip_slot <slot> <host> -> toggle the slot's bound pane (shown->hide,
# hidden->show), then echo its pane id. Mirrors bash _tum_flip_one slot branch.

# ─── toggle (per-host single slot) ──────────────────────────────────────────
# swap_target <want> <host> -> a hidden reusable pane id (undef if none). A
# single-char <want> is tried as a slot first, then as a name.
# _resolve_shown <want> -> a shown managed pane id matching name/slot (undef if none).
# cmd_swap [[name|slot]] — swap the focused utility (or a named outgoing) with a
# hidden one, preserving the outgoing's geometry and side (0/1/2 model, issue 16).


# ─── position ───────────────────────────────────────────────────────────────

# ─── break ──────────────────────────────────────────────────────────────────

# ─── select ─────────────────────────────────────────────────────────────────

# ─── install / list / remove (FEAT-3) ───────────────────────────────────────
# Mirror of bash cmd_install/cmd_list/cmd_remove — manage layouts/utils under
# the data dir (datadir()/layouts, datadir()/utils). `tum borrow <name>` looks
# here as well as the config dir (defs_path searches both).
# NOTE: the perl internal helper `cmd_list` (registered command names) already
# exists, so the FEAT-3 list command is cmd_list_installed and registered
# explicitly under "list" (like cmd_list_installed / "list").
use File::Copy qw(copy);
# _parse_type_opt <cmd> <@argv> -> ($type, @positional) ; handles --type val / --type=val

# ─── close ──────────────────────────────────────────────────────────────────
# _close_multi -- multi-select kill via tpick --multi. Marks every managed pane
# with "util (shown|hidden|orphan)", lets tpick pick one or more, kills them.
# Empty pick (cancel) -> exit 1, nothing killed.
# _live <pane> -> true if the pane id currently exists.

# ─── complete (idempotent ensure-visible) ───────────────────────────────────

# ─── ls ─────────────────────────────────────────────────────────────────────
# ─── color (parity with bash _tum_use_color / _tum_color / _tum_state_code) ───
our %_COL = (reset => "\033[0m", green => "\033[32m", yellow => "\033[33m",
            red => "\033[31m", cyan => "\033[36m");
# _color_mode_on <mode> -> 1 if color is on. issue 5 tri-state: always|auto|never.
# auto = no NO_COLOR + stdout is a tty.
# _tum_err($msg) — emit an error per the verbosity policy. Silent by default
# (most tum commands run via tmux bindings where stderr is lost; the exit code
# is the signal). --verbose/-v or @tum-verbose (read live) or inside a
# display-popup (TUM_IN_POPUP) -> stderr; --popup -> a tmux display-popup (with
# a stderr fallback when headless). Parity with bash _tum_err. The dispatcher's
# eval/die path and every `print STDERR ...; exit N` site route through this.
# _verbose() — true when success narration is on (-v/--verbose or @tum-verbose
# read live). SILENT-1: action commands (close/check --cleanup/config-set/save/
# adopt) stay quiet on a terminal unless -v. Parity with bash _tum_verbose_p.
# @tum-verbose is re-read live so the test harness's post-source set and a
# per-call -v both work.
# _say <fmt> [args...] — print a success confirmation to stdout only when
# narration is on. SILENT-1: scripts that want the confirmation pass -v.
# _result <id> — emit a result pane id (D1: silent at a tty, print when piped;
# -v forces print; --json prints {"pane":"<id>"}).
# tum_fmt_age <seconds> -> "3d"/"5h"/"2m"/"9s" (parity with bash tum_fmt_age).
# _ls_popup <content> — render in a sized tmux popup (stdout if no client).
# Uses `cat; read -n1 -s` (show content, wait for any key) instead of a pager:
# `less` left a "pager done" / "(END)" message leaking into the pane after the
# popup closed. Parity with bash _tum_ls_popup.
# _exit_dead <pane> <exit-policy> -> true if a keep/keep:failed pane's command
# has exited (remain-on-exit keeps it visible; ls labels it 'dead'). Queried
# per-pane — rare, only keep/keep:failed panes — exactly like bash cmd_ls.

# ─── status (glyphs) ────────────────────────────────────────────────────────
# _glyph <@tum-option> <default> -> the glyph (read from the global tmux option,
# falling back to <default>). Parity with bash _tum_glyph.

# ─── check (orphans) ────────────────────────────────────────────────────────

# ─── save (snapshot) ────────────────────────────────────────────────────────
# _json_str <s> -> a JSON string literal (double-quoted, " and \ escaped).
# ─── native tree engine (#51: replaced scripts/tum-tree.py) ──────────────────
# The V2 nested-tree reconstruction + replay, in perl. No Python in the runtime
# path. Used by cmd_save --window and cmd_restore. Mirrors lib/tree.sh (bash);
# both ports run the same guillotine algorithm. JSON via JSON::PP (core module).

# _tree_rects_to_tree(\@rects) -> nested node: {leaf=>N} | {h=>x,left=>,right=>}
# | {v=>y,top=>,bot=>} | {bag=>[N,...]}. @rects = [ [idx,l,t,r,b], ... ].

# _tree_reconstruct <window> -> JSON string (window + nested tree + pane records).

# _tree_build_node($node, $anchor, $panes, \%leaves) — recursively rebuild $node
# inside $anchor; fills %leaves (idx -> new pane id).

# _tree_stamp($pid, $rec, $host) — stamp recorded @tum-* onto $pid (host rebinds
# to the new host when empty).

# _tree_replay <file> [<session>] — rebuild the saved tree in a fresh session,
# stamp each leaf's recorded @tum-* state; print the new session name.


# cmd_restore <file> [--session <name>] — rebuild a window saved by
# `tum save --window` (split-window per the tree, stamp recorded @tum-* state).
# Prints the new session name. Native tree engine (_tree_replay; #51).

# ─── config (list/get/set) ──────────────────────────────────────────────────
# ─── config (issue 19: schema view + config-file persistence) ────────────────
our @CFG_ORDER = qw(popup popup-size picker chooser host-glyph borrowed-glyph
                   default-position hidden-session color common-commands verbose);
our @CFG_DEFAULTS = ("on","(tpick default)","(tpick auto)","(unset: internal)","(tum default)",
                    "(tum default)","right","tum-hidden","auto","(all)","off");
our @CFG_STATUS   = qw(honored honored honored honored honored honored
                      honored honored honored honored honored);
# The config file is auto-loaded by _config_autoload (mtime-guarded), so every
# key above is honored from ~/.config/tum/config. (`completion` is not here:
# shell completion is installed by `make install` and sourced from the shell rc
# — it is not a runtime \@tum-* toggle.)
# _config_autoload — read ~/.config/tum/config into @tum-* when it changes.
# Previously the file was read ONLY by `tum config --load`, so every file-based
# key (hidden-session, default-position, verbose, ...) was silently ignored at
# runtime. @tum-config-loaded stores the file mtime last read; re-load only when
# it changes, so edits take effect without `tum config --load` (and the
# steady-state cost is one stat + one show-options per tum call).
# _default_side — the default create side: @tum-default-position (from the config
# file), else "right". Read lazily at create time so it reflects edits.

# ─── push / pop / tag / adopt / cleanup / command / bindings / popup ─────
# _push_next_seq -> max(@tum-push) + 1 across all managed panes (parity with bash).
# _adopt_window -> adopt every other pane in the host's window as a managed
# group (parity with bash _tum_adopt_window). Each member gets util=adopt-<id>,
# src=adopted-window, a slot, and layout=<gid>:<gslot>. Prints the group slot.
# _tum_root -> the project/checkout root (parent of the bin/ dir holding $0).
# cmd_popup is removed (was: a popup alias for the old command launcher).

# ─── help ───────────────────────────────────────────────────────────────────
# _tum_manpath($base) -> path to a man/*.md help source. Parity with bash
# _tum_manpath: TUM_MAN_DIR override, then installed share/tum/man, then the
# source tree. The .md files are the help source of truth (the rendered .1/.5
# roff is only for `man tum-<cmd>`); both CLIs extract short help from them, so
# `tum <cmd> --help` and the manpage cannot drift — and bash/perl --help stay
# in sync without one shelling out to the other.

# _tum_help_cmd($cmd) -> SYNOPSIS + EXAMPLES from man/tum-$cmd.1.md. Parity
# with bash tum_help: emit the ## SYNOPSIS and ## EXAMPLES blocks, strip
# markdown bold/italic, and unescape pandoc \[ \]. Falls back to a notice.

# _tum_help_index($all) -> command index from man/tum.1.md COMMANDS section.
# Parity with bash tum_help_default: each `- **tum <cmd>**` bullet (a bullet may
# name two commands, e.g. push/pop) emits `tum %-11s <blurb>` using the next
# line as the blurb. @tum-common-commands filters the index unless $all is set.

our %BLURB = (
  bindings    => "List the tum bindings registered on this server (live); --reference: the suggested keymap",
  borrow      => "Attach a utility (or layout) beside the host pane",
  break       => "Promote a borrowed pane to a standalone window",
  check       => "List orphans; --cleanup re-homes them, --dead kills exited panes",
  close       => "Close borrowed panes via a picker; --all/--orphans",
  complete    => "Idempotently ensure a utility is shown",
  config      => "List, get, or set \@tum-* options",
  flip        => "Hide or show the thing bound to a slot",
  help        => "Show a command synopsis, or this index",
  adopt      => "Adopt the current pane as a utility",
  ls          => "List every utility pane with its state",
  pop         => "Reattach the top of the LIFO stack",
  position    => "Reposition a shown pane to a new side",
  push        => "Detach the focused pane onto the LIFO stack",
  restore     => "Rebuild panes from a tum save --window snapshot",
  save        => "Snapshot every managed pane (layout or JSON)",
  status      => "Emit status-bar glyphs for host/borrowed/orphan",
  swap        => "Exchange the focused utility with a hidden one",
  tag         => "Retag a borrowed pane to a new flip slot",
  toggle      => "One-key side-pane: hide, show, or create",
);

# ─── core commands: move / create / query / hide (the primitives the
# user-facing commands compose from). Parity with lib/cmd/{move,create,query,hide}.sh.
# Output is tty-aware via _core_emit: pane ids are printed when stdout is a pipe
# and silent in an interactive terminal (so scripts get the id without disturbing
# the terminal). --print-pane-id forces on; --quiet suppresses; --json is structured.


# _apply_size <pane> <size> — best-effort resize (WxH cells / W%xH% / N).

# _move_source($from,$from_tag,$exact) -> pane id (exit 1/2 on none/bad).


# _hide_resolve($target) -> pane id (exit 1/2 on none/bad).





sub _capture_env_defaults {
  %DEF = (
    position   => $ENV{_TUM_OPT_POSITION}   // "",
    no_popup   => $ENV{_TUM_OPT_NO_POPUP}   // 0,
    popup_size => $ENV{_TUM_OPT_POPUP_SIZE} // "",
    picker     => $ENV{_TUM_OPT_PICKER}     // 0,
    session    => $ENV{_TUM_OPT_SESSION}    // "",
    color      => $ENV{_TUM_OPT_COLOR}      // "auto",
    dry_run    => $ENV{_TUM_OPT_DRY_RUN}    // 0,
    verbose    => $ENV{_TUM_OPT_VERBOSE}    // 0,
    json       => $ENV{_TUM_OPT_JSON}       // 0,
    pane       => $ENV{_TUM_OPT_PANE}       // "",   # C2: --pane <id> override
    pool_session => "",                             # FEAT-3: --session on borrow → create in this named lot (per-call)
    group      => 0,                                 # A2: --group flag
    check_size => $ENV{_TUM_OPT_CHECK_SIZE} // 0,    # #29: warn if destination below min
    check_min  => $ENV{_TUM_OPT_CHECK_MIN}  // 0,    # #29: refuse too-small destinations
    preview    => $ENV{_TUM_OPT_PREVIEW}    // 0,    # #28: interactive placeholder preview
  );
}

sub reset_globals { %OPT = %DEF; }

sub tmux {
  my @args = @_;
  my $bin = $ENV{TUM_TMUX} || "tmux";
  my @pre = defined $ENV{TUM_SOCKET} ? (-L => $ENV{TUM_SOCKET}, "-f", "/dev/null") : ();
  if ($OPT{dry_run}) {
    my $cmd = join(" ", map { _shquote($_) } @args);
    print STDERR "tum# (dry-run) tmux $cmd\n";
    return "" if !$READ_SUBS{$args[0] // ""};   # mutating -> skip
  }
  # Fork without a shell (2-arg "-|" open) so args with tabs/format chars are
  # passed verbatim; redirect the child's stderr to /dev/null to suppress tmux
  # noise (has-session "can't find session", etc.) unless TUM_DEBUG is set.
  my $pid = open(my $fh, "-|") // die "tum: cannot run tmux: $!\n";
  if ($pid == 0) {
    open(STDERR, ">", "/dev/null") unless $ENV{TUM_DEBUG};
    exec { $bin } $bin, @pre, @args;
    exit 127;
  }
  my $out = do { local $/; <$fh> }; $out = "" unless defined $out;
  $out =~ s/\r?\n+\z//;   # strip ALL trailing newlines (chomp is a no-op under slurp)
  close($fh);  # ignore non-zero: callers check the string
  return $out;
}

sub tmux_ok { my $o = tmux(@_); return $? == 0; }   # scalar check

sub _shquote { my $s = shift; $s =~ s/'/'\\''/g; return "'$s'"; }

sub tmut { tmux(@_); return $? == 0; }

sub scan_panes {
  my @out;
  my $raw = tmux("list-panes", "-a", "-F", $SCAN_FMT);
  for my $line (split /\n/, $raw) {
    next unless length $line;
    my @f = split /\t/, $line, -1;
    next unless @f >= 1 + scalar @STATE_FIELDS;
    my $p = { pane => $f[0] };
    $p->{$STATE_FIELDS[$_]} = $f[$_+1] for 0 .. $#STATE_FIELDS;
    push @out, $p;
  }
  return @out;
}

sub scan_managed { return grep { $_->{util} ne "" } scan_panes(); }

sub state_get {
  my ($pane, $field) = @_;
  my $v = tmux("show-options", "-p", "-v", "-t", $pane, "\@tum-$field");
  return ("", "error") if $? != 0;
  return ("", "unset") if !defined $v || $v eq "" || $v eq "''";
  return ($v, "set");
}

sub state_getv { my ($v,$s) = state_get(@_); return $s eq "set" ? $v : ""; }

sub state_set { my ($pane,$field,$val) = @_; tmut("set-option", "-p", "-t", $pane, "\@tum-$field", $val); }

sub state_wipe { my $pane = shift; tmut("set-option", "-pu", "-t", $pane, "\@tum-$_") for @STATE_FIELDS; }

sub current_pane {
  return $ENV{TUM_TARGET_PANE} if $ENV{TUM_TARGET_PANE};
  my $p = tmux("display-message", "-p", "#{pane_id}");
  return $p;
}

sub _pane_resolve_index {
  my $idx = shift;
  my $host = current_pane();
  my $win = (defined $host && length $host) ? tmux("display-message","-p","-t",$host,"#{window_id}") : "";
  my $out = length $win
    ? tmux("list-panes","-t",$win,"-F","#{pane_index} #{pane_id}")
    : tmux("list-panes","-F","#{pane_index} #{pane_id}");
  for my $line (split /\n/, $out // "") {
    my ($n, $id) = split / /, $line, 2;
    return $id if defined $n && $n eq $idx && defined $id && length $id;
  }
  _tum_err("tum: --pane index $idx is out of range (no pane at index $idx in this window)");
  return "";
}

sub _pane_override {
  return undef unless length($OPT{pane} // "");
  my $p = $OPT{pane};
  $p =~ /^%\d+$/ or do { _tum_err("tum: --pane needs a pane index (0,1,2…) or --pane-id a pane id like %5 (got '$p')"); exit 2; };
  length(tmux("display-message","-p","-t",$p,"#{pane_id}")) or do { _tum_err("tum: --pane $p does not exist"); exit 2; };
  (state_get($p,"util"))[1] eq "set" or do { _tum_err("tum: --pane $p is not a tum-managed pane"); exit 2; };
  return $p;
}

sub hidden_session {
  # Honor the @tum-hidden-session config option (issue: "hidden-session is no
  # use — the runtime derives it internally"). Precedence: config option, then
  # the TUM_HIDDEN_SESSION env var, then the historical default "tum-hidden".
  my $v = tmux("show-options","-v","-g","\@tum-hidden-session");
  return $v if defined $v && length $v;
  return $ENV{TUM_HIDDEN_SESSION} || "tum-hidden";
}

sub ensure_session {
  my $name = shift;
  my $has = tmux("has-session", "-t", $name);
  return 1 if $? == 0;
  tmut("new-session", "-d", "-s", $name, "-x", "200", "-y", "200");
  tmut("set-option", "-t", $name, "\@tum-managed", "1");
  tmut("set-option", "-t", $name, "window-size", "manual");
  return 1;
}

sub kill_if_empty {
  my $name = shift;
  my $n = tmux("list-panes", "-t", $name, "-F", "#{pane_id}", "2>/dev/null");
  return unless $? == 0;
  my @panes = grep { length } split /\n/, $n;
  tmut("kill-session", "-t", $name) if @panes == 0;
}

sub geom_capture {           # capture WxH + window dims + percent + anchor (geometry rework)
  my $pane = shift;
  my $g = tmux("display-message", "-p", "-t", $pane, "#{pane_width}x#{pane_height}");
  state_set($pane, "geometry", $g) if $g;
  # NOTE: a second regex later in the SAME && chain clears $1/$2 (perl's
  # capture vars are global), so the capture match runs FIRST and copies out
  # before the window-dims comparisons (same trap as bash BASH_REMATCH).
  my ($W, $H) = (undef, undef);
  if (defined($g) && $g =~ /^(\d+)x(\d+)$/) { $W = $1; $H = $2; }
  my $wv = tmux("display-message","-p","-t",$pane,"#{window_width}") // "";
  my $hv = tmux("display-message","-p","-t",$pane,"#{window_height}") // "";
  if (defined($W) && defined($wv) && $wv =~ /^\d+$/ && defined($hv) && $hv =~ /^\d+$/ && $wv > 0 && $hv > 0) {
    state_set($pane,"windims","${wv}x${hv}");
    state_set($pane,"geompct", int(($W*100 + $wv/2)/$wv)."x".int(($H*100 + $hv/2)/$hv));
  }
  state_set($pane,"anchor", geom_anchor($pane) // "");
}

sub geom_anchor {             # the pane id this utility splits beside (tree parent)
  my $pane = shift;
  my ($pl,$pt,$pr,$pb) = map { tmux("display-message","-p","-t",$pane,"#{pane_$_}") // "" } qw(left top right bottom);
  return "" unless $pl =~ /^\d+$/;
  my $win = tmux("display-message","-p","-t",$pane,"#{window_id}");
  my ($best,$bd) = ("", 999999);
  for my $line (split /\n/, tmux("list-panes","-t",$win,"-F","#{pane_left}\t#{pane_top}\t#{pane_right}\t#{pane_bottom}\t#{pane_id}")) {
    my ($l,$t,$r,$b,$id) = split /\t/, $line;
    next unless defined($l) && $l =~ /^\d+$/;
    my $d;
    if    ($b > $pt && $t < $pb && $r <= $pl) { $d = $pl - $r }
    elsif ($r > $pl && $l < $pr && $b <= $pt) { $d = $pt - $b }
    elsif ($b > $pt && $t < $pb && $l >= $pr) { $d = $l - $pr }
    elsif ($r > $pl && $l < $pr && $t >= $pb) { $d = $t - $pb }
    else { next }
    if ($d < $bd) { $bd = $d; $best = $id }
  }
  return $best;
}

sub geom_floor {              # min cols/rows any pane may be squeezed to (default 20x6)
  my $m = tmux("show-options","-g","-v","\@tum-min-pane-size") // "";
  return "$1x$2" if $m =~ /^(\d+)x(\d+)$/;
  return "20x6";
}

sub geom_policy {             # "restore" (window unchanged) | "follow" (changed)
  my ($pane, $host) = @_;
  my $g = state_getv($pane, "geometry");
  return "follow" unless length $g;
  my $wd = state_getv($pane, "windims");
  my $live = "";
  if (defined $host && length $host) { $live = tmux("display-message","-p","-t",$host,"#{window_width}x#{window_height}") // ""; }
  return ($live ne "" && $live eq $wd) ? "restore" : "follow";
}

sub geom_show_policy {        # per-pane @tum-restore-policy > global > auto
  my ($pane, $host) = @_;
  my $v = state_getv($pane, "restorepolicy");
  $v = tmux("show-options","-g","-v","\@tum-restore-policy") // "" unless length $v;
  return $v if $v eq "restore" || $v eq "follow";
  return geom_policy($pane, $host);
}

sub join_sized {              # join-pane with -l (cells/percent) — one atomic sized join
  my ($pane, $tgt, $side, $size) = @_;
  my $flags = $SIDE_FLAGS{$side} // "-h";
  my @base = ("join-pane", split(/ /, $flags));
  my $axis = ($side eq "top" || $side eq "bottom") ? "h" : "w";
  my @withl;
  if ($size =~ /^(\d+)%x(\d+)%$/) { push @withl, "-l", ($axis eq "w" ? $1 : $2)."%"; }
  elsif ($size =~ /^(\d+)x(\d+)$/) { push @withl, "-l", ($axis eq "w" ? $1 : $2); }
  elsif ($size =~ /^(\d+)%$/) { push @withl, "-l", $1."%"; }
  elsif ($size =~ /^\d+$/) { push @withl, "-l", $size; }
  tmut(@base, @withl, "-s", $pane, "-t", $tgt, "-d") and return 1;
  tmut(@base, "-s", $pane, "-t", $tgt, "-d") and return 1;
  return 0;
}

sub geom_join_size {          # the -l spec for a show ("" = plain 50/50 join)
  my ($pane, $host, $policy) = @_;
  $policy //= geom_show_policy($pane, $host);
  return "" unless $policy eq "restore";
  my $g = state_getv($pane, "geometry");
  return "" unless $g =~ /^(\d+)x(\d+)$/;
  my ($W,$H) = ($1,$2);
  my ($fw,$fh) = split /x/, geom_floor();
  my $winw = tmux("display-message","-p","-t",$host,"#{window_width}") // "";
  my $winh = tmux("display-message","-p","-t",$host,"#{window_height}") // "";
  return "" unless $winw =~ /^\d+$/ && $winh =~ /^\d+$/;
  $W = $winw - $fw if $W > $winw - $fw;
  $H = $winh - $fh if $H > $winh - $fh;
  return "${W}x${H}";
}

sub geom_restore {           # resize a pane to its recorded geometry (WxH)
  my $pane = shift;
  my $g = state_getv($pane, "geometry");
  return unless $g =~ /^(\d+)x(\d+)$/;
  tmut("resize-pane", "-t", $pane, "-x", $1, "-y", $2);
}

sub park {           # hide a shown pane into its lot (parity with bash tum_park)
  my $pane = shift;
  my $lot = state_getv($pane, "session");
  if (!length $lot) { $lot = hidden_session(); state_set($pane, "session", $lot); }
  ensure_session($lot);
  geom_capture($pane);
  # A1: record which host parked this pane, so the status glyph shows ONLY on
  # that host — not on every host that COULD reuse a pool utility.
  state_set($pane, "parkhost", state_getv($pane, "host") // "");
  tmut("move-pane", "-s", $pane, "-t", "$lot:") or do { print STDERR "tum: could not park $pane (move-pane failed)\n"; return 0; };
  state_set($pane, "host", "");
  return 1;
}

sub side_flags { my $s = shift; return $SIDE_FLAGS{$s}; }

sub unpark {         # show a hidden pane beside its host, sized join (geometry rework)
  my ($pane, $host) = @_;
  my $side = state_getv($pane, "position");
  $side = "right" unless length $side;
  my $policy = geom_show_policy($pane, $host);
  $policy = "restore" if $OPT{strict};
  my $anchor = state_getv($pane, "anchor");
  my $tgt = $host;
  my ($fw, $fh) = split /x/, geom_floor();
  if (length $anchor) {
    if (tmux_ok("display-message","-p","-t",$anchor,"#{pane_id}")) {
      my $aw = tmux("display-message","-p","-t",$anchor,"#{pane_width}") // "";
      my $same_win = (tmux("display-message","-p","-t",$anchor,"#{window_id}") // "")
                  eq (tmux("display-message","-p","-t",$host,"#{window_id}") // "");
      $tgt = $anchor if $same_win && $aw =~ /^\d+$/ && int($aw/2) >= $fw;
    }
  }
  my $size = geom_join_size($pane, $host, $policy);
  # region clamp: the restore size must fit the join TARGET region (not just the window)
  if (length $size && $size =~ /^(\d+)x(\d+)$/) {
    my ($W,$H) = ($1,$2);
    my $tw = tmux("display-message","-p","-t",$tgt,"#{pane_width}") // "";
    my $th = tmux("display-message","-p","-t",$tgt,"#{pane_height}") // "";
    if ($side eq "right" || $side eq "left") { $size = "" if $tw !~ /^\d+$/ || $W > $tw - $fw; }
    else                                     { $size = "" if $th !~ /^\d+$/ || $H > $th - $fh; }
  }
  # join_sized with an EMPTY size is a plain 50/50 join beside $tgt — the
  # anchor-region fallback (bash parity: bash's _tum_join_sized handles the
  # empty size inline; the plain-join fallback below only fires when the
  # join itself fails).
  my $ok = join_sized($pane, $tgt, $side, $size);
  unless ($ok) {
    my @try = ($side ? (side_flags($side) || "-h", "-h", "-v") : ("-h", "-v"));
    for my $flags (@try) {
      my @f = split / /, $flags;
      tmut("join-pane", @f, "-s", $pane, "-t", $host, "-d") and $ok = 1 and last;
    }
  }
  unless ($ok) { print STDERR "tum: could not unpark $pane beside $host\n"; return 0; }
  state_set($pane, "host", $host);
  state_set($pane, "parkhost", "");   # A1: clear the parkhost (no longer parked)
  my $lot = state_getv($pane, "session");
  kill_if_empty($lot) if $lot;
  return 1;
}

sub toggle_session { my $host = shift; $host =~ s/^%//; return "tum-toggle-$host"; }

sub cleanup_toggle_sessions {   # reap dead-host toggle lots
  my %live = map { $_ => 1 } split /\n/, tmux("list-panes", "-a", "-F", "#{pane_id}");
  for my $s (split /\n/, tmux("list-sessions", "-F", "#{session_name}")) {
    next unless $s =~ /^tum-toggle-(.+)$/;
    my $hostid = $1;
    next if $live{"%$hostid"};   # host alive -> keep
    tmut("kill-session", "-t", $s);
  }
}

sub valid_name {
  my $n = shift;
  return 1 unless defined $n && length $n;
  return 0 if $n =~ /[;=\x00-\x1f\s]/;
  return 1;
}

sub _valid_or_die {
  my ($v, $lbl) = @_;
  valid_name($v) or die "tum: invalid $lbl (rejected control/';'/'=' characters): $v\n";
}

sub defs_dirs {
  my @d = ( ($ENV{XDG_CONFIG_HOME} ? "$ENV{XDG_CONFIG_HOME}/tum" : ()),
            ($ENV{HOME} ? "$ENV{HOME}/.config/tum" : ()),
            ($ENV{HOME} ? "$ENV{HOME}/.tum" : ()) );
  return grep { -d } @d;
}

sub datadir {
  return $ENV{TUM_DATA_DIR} if defined $ENV{TUM_DATA_DIR} && length $ENV{TUM_DATA_DIR};
  my $r = _tum_root();
  return -d "$r/share/tum" ? "$r/share/tum" : $r;
}

sub defs_path {
  my $name = shift;
  # 1. config dir
  for my $d (defs_dirs()) {
    for my $ext (qw(.util .layout)) {
      my $f = "$d/$name$ext";
      return $f if -f $f;
    }
  }
  # 2. data dir (layouts/ + utils/, installed by `make install`)
  my $dd = datadir();
  for my $cand ("$dd/layouts/$name.layout", "$dd/utils/$name.util") {
    return $cand if -f $cand;
  }
  # 3. source-tree examples/ fallback (running out of the checkout, before install)
  my $r = _tum_root();
  for my $cand ("$r/examples/$name.layout", "$r/examples/$name.util") {
    return $cand if -f $cand;
  }
  return undef;
}

sub _pick_def_path {
  my ($extra) = @_;
  my @items;
  for my $d (defs_dirs()) {
    push @items, map { "$_\t" . _def_label($_) } (bsd_glob("$d/*.util"), bsd_glob("$d/*.layout"));
  }
  if (defined $extra && length $extra && -d $extra) {
    push @items, map { "$_\t" . _def_label($_) } (bsd_glob("$extra/*.util"), bsd_glob("$extra/*.layout"));
  }
  return undef unless @items;
  my @sel = tpick("borrow: pick a utility or layout", @items);
  return $sel[0];
}

sub defs_parse {
  my $file = shift;
  open(my $fh, "<", $file) or return undef;
  my %p; my @members; my @inputs; my @envs;
  my $is_layout = ($file =~ /\.layout\z/);
  while (my $line = <$fh>) {
    chomp $line; $line =~ s/\r$//;
    next if $line =~ /^\s*#/ || $line =~ /^\s*$/;
    $line =~ s/\s+#.*//;            # strip inline comment (# preceded by ws)
    $line =~ s/^\s+|\s+$//g;
    next unless length $line;
    my ($k, $v) = split /:\s*/, $line, 2;
    $v //= ""; $v =~ s/^\s+//;
    next unless length $k;
    if    ($k eq "input")     { push @inputs, $v; }              # input: <name> (may repeat)
    elsif ($DEF_SPECIAL{$k}) { $p{$k} = $v; }                    # command/exit/layout_id/...
    elsif ($is_layout)        { push @members, { name => $k, attrs => $v }; }  # member line
    else                      { push @envs, "$k=$v"; }           # .util: an env var
  }
  close $fh;
  $p{__members__} = \@members if @members;
  $p{__inputs__} = \@inputs if @inputs;
  $p{__envs__} = \@envs if @envs;
  return \%p;
}

sub layout_get {
  my ($attrs, $attr) = @_;
  return undef unless defined $attrs;
  for my $part (split /,/, $attrs) {
    $part =~ s/^\s+|\s+$//g;
    next unless length $part;
    my ($pk, $pv) = split /=/, $part, 2;
    next unless defined $pk;
    $pk =~ s/^\s+|\s+$//g;
    return $pv if $pk eq $attr;
  }
  return "host" if $attr eq "anchor";   # anchor defaults to host when absent
  return undef;
}

sub defs_get { my ($p,$k) = @_; return $p->{$k}; }

sub _pane_preview {
  my $tm = $ENV{TUM_TMUX} || "tmux";
  my $sock = $ENV{TUM_SOCKET} // "";
  my $clip = _tum_root() . "/scripts/tum-clip-preview";
  $clip = "$ENV{TUM_DATA_DIR}/tum-clip-preview" unless -x $clip;
  my $cap = length($sock) ? "$tm -L $sock capture-pane -p -J -e -t {1}" : "$tm capture-pane -p -J -e -t {1}";
  return "$cap 2>/dev/null | \Q$clip\E";
}

sub tpick       { my $p = shift; my @r = _tpick_run($p, [@_], 0, $PREVIEW); return $r[0]; }

sub tpick_multi { my $p = shift; return _tpick_run($p, [@_], 1, $PREVIEW); }

sub _tpick_run {
  my ($prompt, $items, $multi, $preview) = @_;
  my @items = @$items;
  return () unless @items;
  my $itemsf = "/tmp/tum-pick-$$-" . int(rand(100000));
  open(my $if, ">", $itemsf) or do { print STDERR "tum: tpick: cannot write $itemsf\n"; return (); };
  print $if join("\n", @items), "\n"; close $if;
  my $outf = "$itemsf.out";
  my @result;
  # @tum-chooser (legacy) wins if set; error if set-but-not-found.
  my $chooser = tmux("show-options","-v","-g","\@tum-chooser");
  if (defined $chooser && length $chooser) {
    if (!can_run($chooser)) {
      print STDERR "tum: \@tum-chooser set to '$chooser' but not found on PATH\n";
      unlink $itemsf, $outf; return ();
    }
    my $rc = system($chooser, $prompt, $itemsf, $outf);
    if ($rc == 0 && -s $outf) {
      open(my $of, "<", $outf); @result = grep { length } split /\n/, do { local $/; <$of> }; close $of;
    }
    unlink $itemsf, $outf; return @result;
  }
  # tpick: TPICK env / @tum-picker option, else AUTO-DEFAULT to the `tpick`
  # binary on PATH (issue 18 — install tpick, get popups, zero config). Not
  # configured and not on PATH -> internal numbered-list fallback.
  my $tpick = $ENV{TPICK};
  unless (defined $tpick && length $tpick) {
    my $o = tmux("show-options","-v","-g","\@tum-picker");
    $tpick = (defined $o && length $o) ? $o : "";
  }
  # Inside a display-popup (TUM_IN_POPUP=1, set by the keymap's display-popup -E
  # bindings): tmux cannot nest a second display-popup, and tpick without
  # --popup may exit non-interactively (the "tum command does nothing" symptom).
  # Force the internal numbered-list chooser, which reads from the popup's TTY.
  $tpick = "" if defined $ENV{TUM_IN_POPUP} && length $ENV{TUM_IN_POPUP};
  $tpick = "tpick" if !length($tpick) && !length($ENV{TUM_NO_TPICK} // "") && !length($ENV{TUM_IN_POPUP} // "") && can_run("tpick");
  if (length $tpick) {
    if (!can_run($tpick)) {
      print STDERR "tum: tpick set to '$tpick' but not found on PATH\n";
      unlink $itemsf, $outf; return ();
    }
    my @args = ("--prompt", $prompt);
    push @args, "--multi" if $multi;
    push @args, "--preview", $preview if defined $preview && length $preview;
    my $pid = open(my $ph, "-|");
    if (!defined $pid) { unlink $itemsf, $outf; return (); }
    if ($pid == 0) { exec($tpick, @args, $itemsf); exit 127; }
    my $sel = do { local $/; <$ph> }; close $ph;
    unlink $itemsf, $outf;
    return () unless defined $sel && length $sel;
    chomp $sel;
    @result = grep { length } split /\n/, $sel;
    @result = map { (my $f = $_) =~ s/\t.*//; $f; } @result;   # field 1 (before any tab)
    return @result;
  }
  # not configured -> internal numbered-list fallback. Format "<n) <item>" (no
  # leading space) matches bash so tests can grep `^<n) <name>$`.
  unlink $itemsf, $outf;
  if (@items == 1 && !$multi) { (my $f = $items[0]) =~ s/\t.*//; return ($f); }
  print STDERR "$prompt:\n";
  for my $i (0 .. $#items) { print STDERR sprintf("%d) %s\n", $i+1, $items[$i]); }
  if ($multi) {
    print STDERR "items (comma/space list, 1-", scalar(@items), "): ";
    my $line = <STDIN>; return () unless defined $line;
    chomp $line; $line =~ s/^\s+|\s+$//g;
    my @nums = grep { /^\d+$/ && $_ >= 1 && $_ <= @items } split /[\s,]+/, $line;
    return map { (my $f = $items[$_ - 1]) =~ s/\t.*//; $f; } @nums;
  }
  print STDERR "pick (1-", scalar @items, "): ";
  my $line = <STDIN>; return () unless defined $line;
  chomp $line; $line =~ s/^\s+|\s+$//g;
  return () unless $line =~ /^(\d+)$/ && $1 >= 1 && $1 <= @items;
  (my $f = $items[$1 - 1]) =~ s/\t.*//; return $f;
}

sub can_run { my $c = shift; my $p = `sh -c 'command -v $c' 2>/dev/null`; chomp $p; return $p ? 1 : 0; }

sub full_name {
  my $p = shift;
  my $u = $p->{util}; my $lay = $p->{layout};
  $lay =~ s/:.*// if defined $lay;   # namespace before ':'
  return (defined $lay && length $lay) ? "$lay:$u" : $u;
}

sub name_matches {
  my ($pat, $name) = @_;
  # bash _tum_name_matches: if the token has no glob chars, append '*' (prefix
  # match); then match the whole name OR any ':'-separated part (so "top"
  # matches "dev:top"). Translate * ? to regex.
  my $glob = $pat;
  unless ($glob =~ /[*?\[]/) { $glob .= "*"; }
  my $re = $glob;
  $re =~ s/([+().^\$|])/\\$1/g;
  $re =~ s/\*/.*/g; $re =~ s/\?/./g;
  return 1 if $name =~ /^$re$/;
  for my $part (split /:/, $name) { return 1 if $part =~ /^$re$/; }
  return 0;
}

sub resolve_target {   # -> pane hashref matching the token (shown OR hidden, by
                        # name or ns:util). Mirrors bash _tum_target_resolve: scans
                        # every managed pane so `flip <name>` can show a hidden pane.
  my $tok = shift;
  for my $p (scan_managed()) {
    return $p if $tok eq full_name($p) || name_matches($tok, full_name($p));
  }
  return undef;
}

sub parse_global_opts {
  my $argv = shift;
  my @rest;
  my $i = 0;
  while ($i < @$argv) {
    my $a = $argv->[$i];
    if    ($a eq "--position" || $a eq "--side") {
      die "tum: $a needs a side\n" unless $i+1 < @$argv;
      $OPT{position} = $argv->[$i+1]; $i += 2; next;
    }
    elsif ($a eq "--no-popup")    { $OPT{no_popup} = 1; $i++; next; }
    elsif ($a eq "--popup")       { $OPT{popup} = 1; $i++; next; }   # surface errors in a tmux display-popup (binding-friendly)
    elsif ($a eq "--popup-size")  { die "tum: --popup-size needs WxH\n" unless $i+1 < @$argv; $OPT{popup_size} = $argv->[$i+1]; $i += 2; next; }
    elsif ($a eq "--picker")      { $OPT{picker} = 1; $i++; next; }
    elsif ($a eq "--session")     { die "tum: --session needs a name\n" unless $i+1 < @$argv; _valid_or_die($argv->[$i+1], "session"); $OPT{session} = $argv->[$i+1]; $i += 2; next; }
    elsif ($a eq "--color")       { $OPT{color} = "always"; $i++; next; }       # issue 5: bare --color = always
    elsif ($a =~ /^--color=(.*)$/) { $OPT{color} = $1; $i++; next; }            # --color=always|auto|never
    elsif ($a eq "-v" || $a eq "--verbose") { $OPT{verbose} = 1; $i++; next; }  # D1: narrate
    elsif ($a eq "--json")        { $OPT{json} = 1; $i++; next; }               # D1: structured output
    elsif ($a eq "--dry-run")     { $OPT{dry_run} = 1; $i++; next; }
    elsif ($a eq "--pane")        { die "tum: --pane needs a pane index (0,1,2…)\n" unless $i+1 < @$argv; my $v=$argv->[$i+1]; die "tum: --pane needs a pane index (0,1,2…), got '$v' (use --pane-id %N for a tmux pane id)\n" unless $v =~ /^\d+$/; $OPT{pane} = $v; $i += 2; next; }
    elsif ($a eq "--pane-id")     { die "tum: --pane-id needs a pane id like %5\n" unless $i+1 < @$argv; my $v=$argv->[$i+1]; die "tum: --pane-id needs a pane id like %5 (got '$v')\n" unless $v =~ /^%\d+$/; $OPT{pane} = $v; $i += 2; next; }
    else { last; }   # first non-global (the command token) stops the leading parse
  }
  # collect from $i — INCLUDES the command token, so the caller can shift it.
  while ($i < @$argv) { push @rest, $argv->[$i]; $i++; }
  return \@rest;
}

sub _exit_cmdstr {
  my ($policy, $cmdstr) = @_;
  return $cmdstr unless defined $policy && length $policy;
  if    ($policy eq "shell")   { return "$cmdstr; exec \"\${SHELL:-bash}\""; }
  elsif ($policy =~ /^shell:/) { my $c = $'; return "$cmdstr; exec $c"; }
  else                         { return $cmdstr; }
}

sub _exit_apply {
  my ($pane, $policy) = @_;
  return unless defined $policy && ($policy eq "keep" || $policy eq "keep:failed");
  tmut("set-option", "-p", "-t", $pane, "remain-on-exit", "on");
}

sub _prompt_inputs {
  my $p = shift;
  my $inputs = $p->{__inputs__} || [];
  %_INPUTS = ();
  return 1 unless @$inputs;
  unless (can_run("tprompt")) {
    print STDERR "tum: input declarations require tprompt (not found on PATH); install tprompt or remove the input: lines\n";
    return 0;
  }
  # tprompt >= 0.8.4: answers come from the terminal when interactive or from
  # --answers-from <file> when scripted (piped stdin is deprecated). A field
  # without default= is marked required (!name) so tprompt itself fails
  # naming the input; the ! is stripped from tprompt's output names.
  my @specs;
  my @missing; # declaration-order names without default= (for synthesis)
  for my $raw (@$inputs) {
    next unless length $raw;
    my ($name, $def, $ch);
    for my $w (split /\s+/, $raw) {
      if    (!defined $name)          { $name = $w; }
      elsif ($w =~ /^default=(.*)$/)  { $def = $1; }
      elsif ($w =~ /^choices=(.*)$/)  { $ch = $1; }
    }
    next unless defined $name;
    my $spec_name = $name;
    if (!defined $def || $def eq "") { $spec_name = "!$name"; push @missing, $name; }
    push @specs, "$spec_name|$name|" . (defined $def ? $def : "") . "|" . (defined $ch ? $ch : "");
  }
  return 1 unless @specs;
  my $cmd = "tprompt --no-tmux --error-message";
  my $interactive = -t STDIN ? 1 : 0;
  my $ansf;
  if (!$interactive) {
    # scripted: tee our stdin into a temp answers file, one line per input
    $ansf = "/tmp/tum-answers.$$.tmp";
    open my $ah, ">", $ansf or do { print STDERR "tum: input prompting failed: cannot write $ansf\n"; return 0 };
    while (my $l = <STDIN>) { print $ah $l }
    close $ah;
    $cmd .= " --answers-from " . _shquote($ansf);
  }
  $cmd .= " -- " . join(" ", map { _shquote($_) } @specs);
  my $out = `$cmd 2>/tmp/tum-tp-$$\.err`;
  my $rc = $? >> 8;
  my $err = "";
  if (open my $eh, "<", "/tmp/tum-tp-$$\.err") {
    $err = do { local $/; <$eh> };
    close $eh;
  }
  chomp $err;
  unlink "/tmp/tum-tp-$$\.err";
  unlink $ansf if defined $ansf;
  if ($rc != 0) {
    # --error-message names the input; if tprompt was silent anyway, do it
    # ourselves so the operator always knows which input is missing.
    if ($err eq "") { $err = "tum: missing input: " . join(" ", @missing) . "\n" if @missing; }
    if ($err ne "") { print STDERR "tum: input prompting failed: $err\n"; }
    else            { chomp $out; print STDERR "tum: input prompting failed: $out\n"; }
    return 0;
  }
  for my $line (split /\n/, $out) {
    if ($line =~ /^([^=]+)=(.*)$/) { $_INPUTS{$1} = $2; }
  }
  return 1;
}

sub _subst_inputs {
  my $str = shift;
  for my $name (keys %_INPUTS) {
    my $val = $_INPUTS{$name};
    $str =~ s/\{\{$name\}\}/$val/g;
  }
  return $str;
}

sub _argv_tokenize {
  my $s = shift;
  my @toks; my $token = ""; my $quote = ""; my $in_token = 0;
  for my $ch (split //, $s) {
    if (length $quote) {
      if ($ch eq $quote) { $quote = ""; }
      else { $token .= $ch; $in_token = 1; }
    } elsif ($ch eq "'" || $ch eq '"') {
      $quote = $ch; $in_token = 1;
    } elsif ($ch eq " " || $ch eq "\t") {
      if ($in_token) { push @toks, $token; $token = ""; $in_token = 0; }
    } else {
      $token .= $ch; $in_token = 1;
    }
  }
  push @toks, $token if $in_token;
  return @toks;
}

sub _apply_env {
  my $p = shift;
  my $upe = defs_get($p,"use-process-env") // "";
  my @out;
  for my $line (@{$p->{__envs__} || []}) {
    my ($k, $v) = split /=/, $line, 2;
    $v //= "";
    if ($upe eq "yes" && exists $ENV{$k}) { $v = $ENV{$k}; }
    push @out, "$k=$v";
  }
  return @out;
}

sub _validate {
  my ($cmd, $p) = @_;
  if ($cmd =~ m{/}) {
    die "tum: command not executable: $cmd\n" unless -x $cmd;
  } else {
    die "tum: command not found: $cmd\n" unless can_run($cmd);
  }
  for my $line (@{$p->{__envs__} || []}) {
    my $k = ($line =~ /^([^=]+)/) ? $1 : "";
    unless ($k =~ /^[A-Za-z_][A-Za-z0-9_]*$/) {
      die "tum: invalid env key (not a variable name): $k\n";
    }
  }
  return 1;
}

sub _borrow_resolve {
  my ($name, $host) = @_;
  my %live = map { $_ => 1 } split /\n/, tmux("list-panes","-a","-F","#{pane_id}");
  my @hidden;
  for my $p (scan_managed()) {
    next unless defined $p->{util} && $p->{util} eq $name;
    my $hostv = $p->{host};
    if (defined $hostv && $hostv eq $host) { return ("none", $p->{pane}); }
    if (!length $hostv || !$live{$hostv}) {
      next if length $p->{push};
      my $homev = $p->{home};
      next unless !length $homev || $homev eq $host;
      push @hidden, $p;
    }
  }
  return ("create", undef) unless @hidden;
  return ("show", $hidden[0]{pane}) if @hidden == 1;
  return ("show", tpick("borrow $name: pick an instance", _picker_rows(map { $_->{pane}."\t".ls_row($_, \%live) } @hidden)));
}

sub adhoc_create {
  my ($host, $home, $name, $slot, @cmd) = @_;
  die "tum: adhoc command not found: $cmd[0]\n" unless can_run($cmd[0]);
  my $side = $OPT{position} || _default_side();
  my $pane;
  if ($OPT{bg}) {
    # --bg / FEAT-3 --session: create directly in a pool lot. --session X uses
    # the NAMED lot X; plain --bg uses the default hidden.
    my $hidden = length($OPT{pool_session}) ? $OPT{pool_session} : hidden_session();
    ensure_session($hidden);
    $pane = tmux("new-window", "-d", "-t", $hidden, "-P", "-F", "#{pane_id}", @cmd);
  } else {
    my @f = split / /, side_flags($side) || "-h";
    $pane = tmux("split-window", @f, "-F", "#{pane_id}", "-P", "-d", "-t", $host, @cmd);
  }
  die "tum: could not split for adhoc pane\n" unless $OPT{dry_run} || ($? == 0 && length $pane);
  my $sthost = $OPT{bg} ? "" : $host;   # bg: stamp host empty (hidden in the pool)
  _init_state($pane, $name, $sthost, $home, $slot, "adhoc", "close");
  state_set($pane, "session", $OPT{pool_session}) if length($OPT{pool_session});   # FEAT-3: borrow --session X → pane belongs to lot X
  return $pane;
}

sub _init_state {
  my ($pane,$util,$host,$home,$slot,$src,$exit) = @_;
  $exit = "close" unless defined $exit && length $exit;
  state_set($pane,"util",$util); state_set($pane,"host",$host);
  state_set($pane,"home",$home); state_set($pane,"slot",$slot);
  state_set($pane,"geometry",""); state_set($pane,"src",$src);
  state_set($pane,"layout",""); state_set($pane,"session","");
  state_set($pane,"push",""); state_set($pane,"position",$OPT{position}||"right");
  state_set($pane,"exit",$exit);
  state_set($pane,"start",time());   # creation time, for `tum ls` Age (issue 12)
}

sub _apply_sets {
  my ($p, $sets) = @_;
  return unless $sets && @$sets;
  my %override;
  for my $s (@$sets) { my ($k,$v) = split /=/, $s, 2; $override{$k} = (defined $v ? $v : ""); }
  for my $k (keys %override) {
    if ($DEF_SPECIAL{$k}) {
      $p->{$k} = $override{$k};
    } else {
      my @new; my $found = 0;
      for my $e (@{$p->{__envs__} || []}) {
        my ($ek) = split /=/, $e, 2;
        if (defined $ek && $ek eq $k) { push @new, "$k=$override{$k}"; $found = 1; }
        else { push @new, $e; }
      }
      push @new, "$k=$override{$k}" unless $found;
      $p->{__envs__} = \@new;
    }
  }
}

sub _min_size_check {
  my ($pane, $min) = @_;
  return 1 unless defined $min && $min =~ /^[0-9]+$/ && $min > 0;
  my $h = tmux("display-message","-p","-t",$pane,"#{pane_height}");
  return 1 unless defined $h && $h =~ /^[0-9]+$/;
  return ($h >= $min) ? 1 : 0;
}

sub _size_check_run {
  my ($pane, $name, $declared) = @_;
  my $min = (defined $declared && length $declared) ? $declared
          : tmux("show-options","-g","-v","\@tum-min-pane-size");
  return "" unless defined $min && length $min;
  my $mode = "";
  $mode = "refuse" if $OPT{check_min};
  $mode = "warn"   if !$mode && $OPT{check_size};
  if (!$mode) { my $cs = tmux("show-options","-g","-v","\@tum-check-small") // ""; $mode = "warn" if $cs =~ /^(on|1)$/; }
  $mode = "warn"   if !$mode && defined $declared && length $declared;
  return "" unless $mode;
  if (!_min_size_check($pane, $min)) {
    my $h = tmux("display-message","-p","-t",$pane,"#{pane_height}") // "?";
    print STDERR "tum borrow: '$name' destination pane is too small ($h rows < min $min)\n";
    return "refuse" if $mode eq "refuse";
    return "warn";
  }
  return "";
}

sub _def_label {
  my ($f) = @_;
  my $base = basename($f);
  return $base unless $f =~ /\.util\z/;
  my $p = defs_parse($f); my $mn = $p ? defs_get($p, "min-size") : undef;
  return $base unless defined $mn && length $mn;
  $base = "$base (min $mn)";
  my $check = $OPT{check_size} || $OPT{check_min};
  if (!$check) { my $cs = tmux("show-options","-g","-v","\@tum-check-small") // ""; $check = 1 if $cs =~ /^(on|1)$/; }
  if ($check) {
    my $hh = tmux("display-message","-p","-t",current_pane(),"#{pane_height}") // 0;
    $base = "$base [too small]" if $hh =~ /^[0-9]+$/ && $hh < $mn;
  }
  return $base;
}

sub _util_tags {
  my $u = shift;
  my $f = defs_path($u);
  return "" unless defined $f && -f $f;
  my $p = defs_parse($f);
  return $p ? (defs_get($p, "tags") // "") : "";
}

sub _preview_ctrl_write_perl {
  my ($file, $out, $min, $sidef, $contentf) = @_; $min //= 0; $contentf //= "";
  # geometry rework: $sidef (two lines: 1 join target, 2 current side) lets the
  # controller CYCLE the placeholder across sides (o/i = left/right of the host,
  # u/d = top/bottom) and record the chosen side for the place step — parity
  # with the bash controller (U9). Echo is off for the whole loop (stty -echo).
  # The -L socket AND the tmux binary path are BAKED IN via the SOCKFLAG /
  # BINPATH tokens (the controller pane's env does NOT reliably carry
  # TUM_SOCKET or TUM_TMUX — tmux strips unknown vars from pane envs, and the
  # binary need not be on the pane's PATH at all — and a bare `tmux` inside a
  # pane hits the "sessions should be nested" wall, so the runtime env
  # fallback is not enough).
  my $sock = $ENV{TUM_SOCKET} // "";
  my $sockpair = length($sock) ? qq{"-L", "$sock"} : "";
  my $bin = $ENV{TUM_TMUX} // "tmux";
  $bin =~ s/"/\\"/g;
  my $body = <<'CTRL';
#!/usr/bin/perl
use strict; use warnings;
my ($out, $min, $sidef, $contentf) = @ARGV; $min //= 0; $sidef //= ""; $contentf //= "";
my $pane = $ENV{TMUX_PANE} // "";
sub tmcmd { my @a = ("BINPATH", SOCKFLAG, @_); return @a; }
sub tm { system(tmcmd(@_)) == 0; }
sub tmq { open(my $p, "-|", tmcmd(@_)) or return ""; my $r = <$p>; close $p; $r //= ""; chomp $r; $r; }
sub show {
  system("clear");
  print "tum preview (interactive) \x{2014} Enter: place   q/Esc: cancel   hjkl/HJKL: resize   o/i: side left/right   u/d: side top/bottom\n";
  # live-content preview: replay the hidden pane's captured content under the banner
  if (length $contentf && -e $contentf && -s $contentf) {
    print "\x{2500}\x{2500} content \x{2500}\x{2500}\n";
    open(my $cf, "<", $contentf) or return; print while <$cf>; close $cf;
  }
}
sub write_out { my ($v) = @_; open(my $f, ">", $out) or return; print $f "$v\n"; close $f; }
sub read_sidef { my $tgt = ""; my $side = ""; if (length $sidef && -e $sidef) { local $/; open(my $f, "<", $sidef) or return ("",""); my $c = <$f> // ""; close $f; my @l = split /\n/, $c; $tgt = $l[0] // ""; $side = $l[1] // ""; } return ($tgt, $side); }
sub write_sidef { my ($tgt, $side) = @_; return unless length $sidef; open(my $f, ">", $sidef) or return; print $f "$tgt\n$side\n"; close $f; }
sub side_flip {   # side_flip <newside>: move the placeholder to the other side of the host
  my ($ns) = @_;
  return unless length $sidef;
  my ($tgt, $side) = read_sidef();
  return unless length $tgt;
  my $f = $ns eq "right" ? "-h" : $ns eq "left" ? "-h -b" : $ns eq "bottom" ? "-v" : $ns eq "top" ? "-v -b" : "";
  return unless length $f;
  my @fl = split / /, $f;
  # The join is the whole point: only record the new side when it SUCCEEDED,
  # so a failed join can never be remembered as a move that never happened.
  unless (tm("join-pane", @fl, "-s", $pane, "-t", $tgt, "-d")) {
    print STDERR "tum preview: could not move pane to $ns (join-pane failed)\n";
    return;
  }
  write_sidef($tgt, $ns);
}
system("stty", "raw", "-echo");
show();
my $k = "";
while (1) {
  my $n = sysread(STDIN, $k, 1);
  last unless defined $n && $n == 1;
  if    ($k eq "h") { tm("resize-pane","-t",$pane,"-L",1); }
  elsif ($k eq "j") { tm("resize-pane","-t",$pane,"-D",1); }
  elsif ($k eq "k") { tm("resize-pane","-t",$pane,"-U",1); }
  elsif ($k eq "l") { tm("resize-pane","-t",$pane,"-R",1); }
  elsif ($k eq "H") { tm("resize-pane","-t",$pane,"-L",5); }
  elsif ($k eq "J") { tm("resize-pane","-t",$pane,"-D",5); }
  elsif ($k eq "K") { tm("resize-pane","-t",$pane,"-U",5); }
  elsif ($k eq "L") { tm("resize-pane","-t",$pane,"-R",5); }
  elsif ($k eq "o") { side_flip("left"); }
  elsif ($k eq "i") { side_flip("right"); }
  elsif ($k eq "u") { side_flip("top"); }
  elsif ($k eq "d") { side_flip("bottom"); }
  elsif ($k eq "q" || $k eq "\e") { write_out("cancel"); last; }
  elsif ($k eq "\n" || $k eq "\r") { write_out("place"); last; }
  if ($min =~ /^[0-9]+$/ && $min > 0) {
    my $h = tmq("display-message","-p","-t",$pane,"#{pane_height}");
    if ($h =~ /^[0-9]+$/ && $h < $min) { show(); printf "  too small (%s rows < min %s)\n", $h, $min; }
  }
}
system("stty", "sane");
CTRL
  $body =~ s/SOCKFLAG/$sockpair/e;
  # BINPATH sits inside quotes in the template ("BINPATH"); the /e makes the
  # replacement the interpolated path text only — no quotes, no \Q escapes.
  $body =~ s/BINPATH/$bin/g;
  open(my $fh, ">", $file) or die "tum: cannot write preview controller: $!\n";
  print $fh $body; close $fh;
}

sub _preview_restore {
  my ($snap) = @_;
  for my $line (split /\n/, $snap) {
    my ($pid, $l, $t, $w, $h) = split / /, $line;
    next unless defined $pid && length $pid;
    tmux("resize-pane", "-t", $pid, "-x", $w, "-y", $h);
  }
}

sub borrow_preview {
  my ($name, $host, $home) = @_;
  my $def = $OPT{deffile} || defs_path($name);
  die "tum: no definition for '$name'\n" unless $def && -f $def;
  my $p = defs_parse($def) or die "tum: cannot parse $def\n";
  _apply_sets($p, $OPT{sets}) if $OPT{sets};
  my $cmd = defs_get($p,"command") or die "tum: '$name' has no command\n";
  _prompt_inputs($p) or exit 1;
  $cmd = _subst_inputs($cmd);
  my $cwd = _subst_inputs(defs_get($p,"cwd") // "");
  my $min = defs_get($p,"min-size") // "";
  _validate($cmd, $p);
  my @toks = map { _subst_inputs($_) } _argv_tokenize(defs_get($p,"args") // "");
  my $declared = (defined $OPT{tag} && length $OPT{tag}) ? $OPT{tag} : (defs_get($p,"slot") // "");
  my $slot = _slot_for($host, $declared);
  my $exitv = defs_get($p,"exit") // "close"; $exitv = "close" unless length $exitv;
  my $cmdstr = _shquote($cmd);
  $cmdstr .= " " . join(" ", map { _shquote($_) } @toks) if @toks;
  $cmdstr = _exit_cmdstr($exitv, $cmdstr);
  my @ea = _apply_env($p);
  my $side = $OPT{position} || _default_side();
  my @sf = split / /, (side_flags($side) // "-h");
  my $win = tmux("display-message","-p","-t",$host,"#{window_id}");
  my $snap = tmux("list-panes","-t",$win,"-F","#{pane_id} #{pane_left} #{pane_top} #{pane_width} #{pane_height}") // "";
  my $out = "/tmp/tum-prev-out-$$-" . int(rand(100000)); unlink $out;
  my $ctrl = "/tmp/tum-prev-ctrl-$$-" . int(rand(100000));
  my $sidef = "/tmp/tum-prev-side-$$-" . int(rand(100000)); unlink $sidef;
  open(my $sfh, ">", $sidef) or die "tum: cannot write $sidef\n"; print $sfh "$host\n$side\n"; close $sfh;
  _preview_ctrl_write_perl($ctrl, $out, $min, $sidef);
  my $pane = tmux("split-window", @sf, "-F", "#{pane_id}", "-P", "-d", "-t", $host, "perl $ctrl $out " . ($min || 0) . " $sidef");
  die "tum: preview split failed\n" unless defined $pane && length $pane;
  for (my $i=0; $i<600; $i++) { last if -e $out; select(undef,undef,undef,0.1); }
  my $outcome = "";
  if (-e $out) { local $/; open(my $f, "<", $out); $outcome = <$f> // ""; close $f; }
  chomp $outcome;   # NOTE: outside the local $/ block — chomp is a no-op under slurp mode
  # the side the user cycled to (unchanged when no side key was pressed)
  my $placed_side = $side;
  if (-e $sidef) { local $/; open(my $f, "<", $sidef); my $c = <$f> // ""; close $f; my @l = split /\n/, $c; $placed_side = $l[1] // $side; }
  unlink $ctrl, $out, $sidef;
  my @psf = split / /, (side_flags($placed_side) // "-h");   # flags for the chosen side
  if ($outcome eq "place") {
    my $gw = tmux("display-message","-p","-t",$pane,"#{pane_width}") // "";
    my $gh = tmux("display-message","-p","-t",$pane,"#{pane_height}") // "";
    my $sz = ($placed_side eq "right" || $placed_side eq "left") ? $gw : $gh;
    tmux("kill-pane", "-t", $pane);
    my @a = ("split-window", @psf, "-F", "#{pane_id}", "-P", "-d", "-t", $host);
    push @a, "-l", $sz if length $sz;
    push @a, "-c", $cwd if length $cwd;
    push @a, "-e", $_ for @ea;
    push @a, $cmdstr;
    $pane = tmux(@a);
    die "tum: preview place split failed\n" unless defined $pane && length $pane;
    _exit_apply($pane, $exitv);
    my $probe = tmux("display-message","-p","-t",$pane,"#{pane_id}");
    unless (defined $probe && length $probe) { print STDERR "tum borrow: '$name' exited immediately after preview place\n"; exit 1; }
    _init_state($pane,$name,$host,$home,$slot,"defined",$exitv);
    state_set($pane, "position", $placed_side);
    geom_capture($pane);   # geometry rework: record the placed geometry + anchor
    tmux("select-pane", "-t", $pane);   # geometry rework: focus lands on the placed pane
    my $eff = (length $min) ? $min : (tmux("show-options","-g","-v","\@tum-min-pane-size") // "");
    if (length $eff && !_min_size_check($pane, $eff)) {
      my $h = tmux("display-message","-p","-t",$pane,"#{pane_height}") // "?";
      print STDERR "tum borrow: '$name' pane is too small ($h rows < min $eff)\n";
    }
    _result($pane);
  } else {
    tmux("kill-pane", "-t", $pane);
    _preview_restore($snap);
    exit 1;
  }
}

sub borrow_create {
  my ($name,$host,$home,$tag,$sets) = @_;
  # A3: an explicit --tag is a hard request — error if another pane owns it,
  # instead of silently auto-assigning a different slot (the old fall-back).
  # A .util file's slot: default is a hint (falls back); only --tag errors.
  if (defined $tag && length $tag) {
    die "tum borrow: --tag '$tag' is already in use by another utility\n" if _slot_is_taken($tag);
  }
  my $def = $OPT{deffile} || defs_path($name);
  die "tum: no definition for '$name'\n" unless $def && -f $def;
  my $p = defs_parse($def) or die "tum: cannot parse $def\n";
  _apply_sets($p, $sets);                    # --set key=value overrides command/args/env
  my $cmd = defs_get($p,"command") or die "tum: '$name' has no command\n";
  _prompt_inputs($p) or exit 1;             # prompt for {{placeholders}} (issue 1/2)
  $cmd = _subst_inputs($cmd);                # command/cwd are single values
  my $cwd = _subst_inputs(defs_get($p,"cwd") // "");
  _validate($cmd, $p);                       # command exists + env keys valid (die on bad)
  # tokenize args shell-like, substitute PER TOKEN (a quoted placeholder whose
  # value has spaces stays one token)
  my @toks = map { _subst_inputs($_) } _argv_tokenize(defs_get($p,"args") // "");
  # --tag wins over the .util's declared slot (parity with bash); conflict-resolved.
  my $declared = (defined $tag && length $tag) ? $tag : (defs_get($p,"slot") // "");
  my $slot = _slot_for($host, $declared);
  my $exitv = defs_get($p,"exit") // "close"; $exitv = "close" unless length $exitv;
  # single sh command string (each token single-quoted); tmux split-window runs
  # it via its own sh -c, so `shell:` wrapping works as one command.
  my $cmdstr = _shquote($cmd);
  $cmdstr .= " " . join(" ", map { _shquote($_) } @toks) if @toks;
  $cmdstr = _exit_cmdstr($exitv, $cmdstr);
  my @ea = _apply_env($p);
  my $side = $OPT{position} || _default_side();
  my @a;
  if ($OPT{bg}) {
    # --bg / FEAT-3 --session: create directly in a pool lot (no host split, no
    # flash). --session X uses the NAMED lot X; plain --bg uses the default hidden.
    my $hidden = length($OPT{pool_session}) ? $OPT{pool_session} : hidden_session();
    ensure_session($hidden);
    @a = ("new-window", "-d", "-t", $hidden, "-P", "-F", "#{pane_id}");
  } else {
    my @f = split / /, side_flags($side) || "-h";
    @a = ("split-window", @f, "-F", "#{pane_id}", "-P", "-d", "-t", $host);
  }
  push @a, "-c", $cwd if length $cwd;
  push @a, "-e", $_ for @ea;
  push @a, $cmdstr;
  my $pane = tmux(@a);
  # in --dry-run the split is traced but not run (pane empty); don't die, so the
  # state-stamping set-option traces that follow are still emitted.
  die "tum: could not create '$name' (split-window failed)\n" unless $OPT{dry_run} || ($? == 0 && length $pane);
  # #29: opt-in destination size check. Skip --bg (pool pane; not the destination)
  # and --dry-run. On refuse the just-split pane is killed cleanly (no state yet).
  if (!$OPT{bg} && !$OPT{dry_run}) {
    my $dmin = defs_get($p, "min-size");
    my $r = _size_check_run($pane, $name, $dmin);
    if ($r eq "refuse") { tmux("kill-pane","-t",$pane); exit 1; }
  }
  _exit_apply($pane, $exitv);
  my $sthost = $OPT{bg} ? "" : $host;   # bg: stamp host empty (hidden in the pool)
  _init_state($pane,$name,$sthost,$home,$slot,"defined",$exitv);
  state_set($pane, "session", $OPT{pool_session}) if length($OPT{pool_session});   # FEAT-3: borrow --session X → pane belongs to lot X
  # per-utility restore policy (geometry rework): `restore-policy: restore|follow`
  # in the .util stamps the pane-scope override for every later show.
  my $rp = defs_get($p, "restore-policy") // "";
  state_set($pane, "restorepolicy", $rp) if $rp eq "restore" || $rp eq "follow";
  return $pane;
}

sub borrow_show { my ($pane,$host) = @_; unpark($pane,$host); geom_restore($pane); }

sub _slot_for {
  my ($host, $declared) = @_;
  my %taken;
  for my $p (scan_managed()) { $taken{$p->{slot}} = 1 if $p->{slot} ne ""; }
  return $declared if defined $declared && length $declared && !$taken{$declared};
  for my $c (1,2,3,4,5,6,7,8,9,0,'a'..'z') {
    return "$c" unless $taken{"$c"};
  }
  warn "tum: all 36 slots taken; reusing z — address this pane by name\n";
  return "z";
}

sub _slot_is_taken {
  my ($query, $except) = @_;
  return 0 unless defined $query && length $query;
  for my $p (scan_managed()) {
    next if defined $except && $p->{pane} eq $except;
    return 1 if defined $p->{slot} && $p->{slot} eq $query;
  }
  return 0;
}

sub _create_member {
  my ($anchor, $side, $size, $cmdstr) = @_;
  my %sf = (right => ["-h"], left => ["-h","-b"], bottom => ["-v"], top => ["-v","-b"]);
  die "tum: bad side '$side'\n" unless defined $side && exists $sf{$side};
  my @f = @{$sf{$side}};
  $size =~ s/c\z// if defined $size;          # Nc -> N (cells)
  my @sz = (defined $size && length $size) ? ("-l", $size) : ();
  my $pane = tmux("split-window", @f, @sz, "-F","#{pane_id}","-P","-d","-t",$anchor,$cmdstr);
  die "tum: member split failed\n" unless $OPT{dry_run} || ($? == 0 && length $pane);
  return $pane;
}

sub _layout_reuse_target {
  my ($name, $host) = @_;
  for my $p (scan_managed()) {
    next unless $p->{util} eq $name;
    next unless $p->{host} eq "" && $p->{push} eq "";
    next unless $p->{home} eq "" || $p->{home} eq $host;
    return $p->{pane};
  }
  return undef;
}

sub _layout_existing {
  my ($name, $host) = @_;
  for my $p (scan_managed()) {
    next unless $p->{util} eq $name;
    next unless $p->{push} eq "";
    if ($p->{host} ne "") {                     # shown — only if it belongs to this host
      next unless $p->{host} eq $host;
      return ("shown", $p->{pane});
    }
    next unless $p->{home} eq "" || $p->{home} eq $host;   # hidden: pool or owned-by-host
    return ("hidden", $p->{pane});
  }
  return ();
}

sub _member_def {
  my $m = shift;
  my $f = defs_path($m);
  return $f if defined $f && -f $f;
  if ($OPT{deffile}) {
    my $d = dirname($OPT{deffile});
    return "$d/$m.util" if -f "$d/$m.util";
  }
  return undef;
}

sub _member_util_cmdstr {
  my ($uname, $largs, $mname) = @_;                       # #11: $uname = utility= name (else member); $largs = layout args override
  $mname //= $uname;
  my $mdef = _member_def($uname);
  die "tum borrow: layout member '$mname' has no definition\n" unless defined $mdef && -f $mdef;
  my $mp = defs_parse($mdef) or die "tum: cannot parse $mdef\n";
  my $cmd = defs_get($mp,"command") or die "tum borrow: member '$mname' has no command\n";
  my $args = (defined $largs && length $largs) ? $largs : (defs_get($mp,"args") // "");   # #11: layout args= wins
  my @args = split /\s+/, $args;
  my $exitv = defs_get($mp,"exit") // "close"; $exitv = "close" unless length $exitv;
  my $cmdstr = _shquote($cmd);
  $cmdstr .= " " . join(" ", map { _shquote($_) } @args) if @args;
  $cmdstr = _exit_cmdstr($exitv, $cmdstr);
  return ($cmdstr, $exitv);
}

sub borrow_layout {
  my ($name, $host, $home, $tag) = @_;
  my $def = $OPT{deffile} || defs_path($name);
  die "tum borrow: no definition for '$name'\n" unless $def && -f $def;
  die "tum borrow: '$name' is not a layout\n" unless $def =~ /\.layout\z/;
  my $p = defs_parse($def) or die "tum: cannot parse $def\n";
  my $lid = $p->{layout_id} || $name;
  my $members = $p->{__members__} || [];
  die "tum borrow: layout '$name' has no members\n" unless @$members;
  my %pane_of = (host => $host);
  my @mpanes;
  for my $m (@$members) {
    my $mname = $m->{name};
    my $attrs = $m->{attrs};
    my $anchor = layout_get($attrs, "anchor") // "host";
    my $side   = layout_get($attrs, "side") // "right";
    my $size   = layout_get($attrs, "size");
    my $command = layout_get($attrs, "command");
    my $reuse   = layout_get($attrs, "reuse");
    my $anchorpane = $pane_of{$anchor};
    die "tum borrow: member '$mname' anchor '$anchor' not yet created\n" unless defined $anchorpane;
    my ($pane, $exitv);
    if (defined $command && length $command) {
      # adhoc member: run the command verbatim with no .util (exit=close).
      # expand $VAR / ${VAR:-default} env refs so a member can run $EDITOR, etc.
      # (the layout file is user-controlled/trusted — command= already runs
      # arbitrary commands; this only expands variable refs, no command subst.)
      if (index($command, '$') >= 0) {
        $command =~ s/\$\{(\w+)(?::-([^}]*))?\}/defined $ENV{$1} ? $ENV{$1} : (defined $2 ? $2 : "")/ge;
        $command =~ s/\$(\w+)/defined $ENV{$1} ? $ENV{$1} : ""/ge;
      }
      my @tok = split /\s+/, $command;
      my $cmdstr = join(" ", map { _shquote($_) } @tok);
      $exitv = "close";
      $pane = _create_member($anchorpane, $side, $size, $cmdstr);
      _exit_apply($pane, $exitv);
      _init_state($pane, $mname, $host, $home, _slot_for($host), "defined", $exitv);
    } else {
      # #11: an explicit utility=<name> names the .util (the member name may
      # differ from the utility it runs); layout args= overrides the .util's args.
      my $utility = layout_get($attrs, "utility");
      my $uname = (defined $utility && length $utility) ? $utility : $mname;
      my $largs = layout_get($attrs, "args");
      # Idempotent (0.10.0): before creating, reuse any existing instance of
      # this member for this host — shown OR hidden — so a second `tum borrow
      # <layout>` rejoins instead of duplicating. `reuse=yes` is now the default.
      my ($fstate, $fpane) = _layout_existing($mname, $host);
      if (defined $fpane) {
        if ($fstate eq "hidden") {
          tmut("join-pane","-h","-s",$fpane,"-t",$anchorpane,"-d")
            or die "tum borrow: member '$mname' reuse join failed\n";
        }
        my $mslot = _slot_for($host);
        (my $cstr, $exitv) = _member_util_cmdstr($uname, $largs, $mname);
        state_set($fpane, "util", $mname);
        state_set($fpane, "host", $host);
        state_set($fpane, "home", $home);
        state_set($fpane, "slot", $mslot);
        state_set($fpane, "exit", $exitv);
        _exit_apply($fpane, $exitv);
        print STDERR "tum borrow: reusing existing '$fstate' instance of member '$mname'\n" if $OPT{verbose};
        $pane = $fpane;
      } else {
        my ($cstr, $ev) = _member_util_cmdstr($uname, $largs, $mname);
        $exitv = $ev;
        $pane = _create_member($anchorpane, $side, $size, $cstr);
        _exit_apply($pane, $exitv);
        _init_state($pane, $mname, $host, $home, _slot_for($host), "defined", $exitv);
      }
    }
    $pane_of{$mname} = $pane;
    push @mpanes, $pane;
  }
  my $gslot = _slot_for($host, $tag);   # group slot (declared if --tag)
  state_set($_, "layout", "$lid:$gslot") for @mpanes;
  my $focus = $p->{focus} // "host";
  tmut("select-pane","-t",$pane_of{$focus}) if $focus ne "host" && $pane_of{$focus};
  return $gslot;
}

sub resolve_action {   # -> ($action, $pane_hashref_or_undef). Mirrors bash tum_resolve:
  # already-bound here -> none; hidden OR orphan (host dead), not pushed, home
  # empty-or-here -> reuse (picker if several); else create. (analysis F3/F4/F5)
  my $name = shift;
  my $host = current_pane();
  my %live = map { $_ => 1 } split /\n/, tmux("list-panes","-a","-F","#{pane_id}");
  my @hidden;
  for my $p (scan_managed()) {
    next unless $p->{util} eq $name;
    return ("none", $p) if $p->{host} eq $host;          # already shown here
    next unless $p->{host} eq "" || !$live{$p->{host}};  # hidden or orphan
    next if $p->{push} ne "";                            # pushed -> on the stack, skip
    next unless $p->{home} eq "" || $p->{home} eq $host; # pool or owned-by-this-host
    push @hidden, $p;
  }
  return ("create", undef) unless @hidden;
  return ("show", $hidden[0]) if @hidden == 1;
  my $pick = tpick("borrow $name: pick an instance", _picker_rows(map { $_->{pane}."\t".ls_row($_, \%live) } @hidden));
  # cancel -> ("show", undef) so cmd_borrow reports "cancelled" (exit 1), NOT create
  return ("show", undef) unless defined $pick;
  return ("show", (grep { $_->{pane} eq $pick } @hidden)[0]);
}

sub _tum_is_toggle_pane { my $pane = shift; my $s = state_getv($pane,"session"); return defined $s && $s =~ /^tum-toggle-/; }

sub _tum_target {
  my $host = shift;
  my $prompt = shift // "flip: pick a pane";
  my ($fv,$fs) = state_get($host,"util");
  return $host if $fs eq "set";
  my @shown = grep { $_->{host} eq $host } scan_managed();
  return undef if !@shown;
  return $shown[0]{pane} if @shown == 1;
  # several shown -> chooser picks which to flip (mirrors bash tum_target).
  # PICK-2: items are full tum ls rows (shared ls_row formatter), not "util (state)".
  my %live = map { $_=>1 } split /\n/, tmux("list-panes","-a","-F","#{pane_id}");
  return tpick($prompt, _picker_rows(map { $_->{pane}."\t".ls_row($_, \%live) } @shown));
}

sub _hidden_reusable {
  my $host = shift;
  return grep { $_->{host} eq "" && $_->{push} eq "" && !_tum_is_toggle_pane($_->{pane})
                   && ($_->{home} eq "" || $_->{home} eq $host) } scan_managed();
}

sub _flip_hide { return park(shift); }

sub _flip_show { my ($pane,$host) = @_; unpark($pane,$host) or return 0; return 1; }   # geom rides the join

sub _resolve_targets {
  my $tok = shift;
  return grep { $tok eq full_name($_) || name_matches($tok, full_name($_)) } scan_managed();
}

sub _flip_label {
  my $pane = shift;
  my $util = state_getv($pane, "util") // "?";
  my $slot = state_getv($pane, "slot") // "-";
  my $host = state_getv($pane, "host") // "";
  return "$util (" . (length($host) ? "shown" : "hidden") . ", slot $slot)";
}

sub ls_row {
  my ($p, $live) = @_;
  my $st = _state_label($p, $live);
  $st = "dead" if _exit_dead($p->{pane}, $p->{exit});
  my $st0 = tmux("display-message","-p","-t",$p->{pane},"#{\@tum-start}");
  my $age = "-";
  if (defined $st0 && $st0 =~ /^([0-9]+)$/) { $age = tum_fmt_age(time() - $1); }
  my $type = $p->{home} ? "owned" : "pool";
  return join("\t",
    $p->{util}||"-", $p->{layout}||"-", $p->{host}||"-", $p->{home}||"-",
    $type, $p->{slot}||"-", $p->{geometry}||"-", $age, $p->{pane}, $st);
}

sub _picker_rows {
  my @items = @_;
  my @parsed; my @w;
  for my $it (@items) {
    my ($key, @f) = split /\t/, $it, -1;
    push @parsed, [$key, @f];
    for my $i (0..$#f) { my $l = length($f[$i]); $w[$i] = $l if !defined $w[$i] || $l > $w[$i]; }
  }
  my @out;
  for my $p (@parsed) {
    my $key = shift @$p;
    my @f = @$p;
    my $label = join(" ", map { sprintf("%-*s", $w[$_]+0, ($f[$_] eq "" ? "-" : $f[$_])) } 0..$#f);
    push @out, "$key\t$label";
  }
  return @out;
}

sub _flip_slot {
  my ($slot, $host) = @_;
  # 1. a SHOWN managed pane with this slot (ANYWHERE — issue 22: flip <slot> is
  #    global, since slots are globally unique). Pool or owned-by-this-host ->
  #    hide; owned-by-another host is denied.
  for my $p (scan_managed()) {
    next unless $p->{slot} eq $slot && $p->{host} ne "";
    next if _tum_is_toggle_pane($p->{pane});
    if ($p->{home} ne "" && $p->{home} ne $host) {
      print STDERR "tum flip: slot '$slot' is owned by another host\n"; return 1;
    }
    _flip_hide($p->{pane}); _result($p->{pane}); return 0;
  }
  # 2. a HIDDEN managed pane with this slot, reusable by this host -> show
  for my $p (scan_managed()) {
    next unless $p->{slot} eq $slot && $p->{host} eq "" && $p->{push} eq "";
    next if _tum_is_toggle_pane($p->{pane});
    next unless $p->{home} eq "" || $p->{home} eq $host;
    _flip_show($p->{pane}, $host); print "$p->{pane}\n"; return 0;
  }
  # 3. a GROUP slot: members whose layout ends :<slot> and belong to this host
  #    -> toggle every member (any shown -> hide all; all hidden -> show all).
  my (@gshown, @ghidden);
  for my $p (scan_managed()) {
    my $lay = $p->{layout};
    next unless defined $lay && $lay =~ /:(.+)$/;
    my $gslot = $1;
    next unless $gslot eq $slot;
    if ($p->{host} eq $host) { push @gshown, $p->{pane}; }
    elsif ($p->{host} eq "" && $p->{push} eq "") {
      next unless $p->{home} eq "" || $p->{home} eq $host;
      push @ghidden, $p->{pane};
    }
  }
  if (@gshown) { _flip_hide($_) for @gshown; _result($_) for @gshown; return 0; }
  if (@ghidden) { _flip_show($_, $host) for @ghidden; _result($_) for @ghidden; return 0; }
  return 1;   # nothing bound to this slot -> silent (rc 1; not-found)
}

sub swap_target {
  my ($want, $host) = @_;
  my @hidden;
  for my $p (scan_managed()) {
    next unless $p->{host} eq "";                       # hidden only
    next if $p->{push} ne "";                           # not on the push stack
    next unless $p->{home} eq "" || $p->{home} eq $host;  # pool or owned-by-host
    if    (!length($want)) { push @hidden, $p; }   # 0-arg: match every hidden pane
    elsif (length($want) == 1 && $p->{slot} eq $want) { push @hidden, $p; }
    elsif ($p->{util} eq $want) { push @hidden, $p; }
  }
  return undef unless @hidden;
  return $hidden[0]{pane} if @hidden == 1;
  my %live = map { $_=>1 } split /\n/, tmux("list-panes","-a","-F","#{pane_id}");
  return tpick("swap: pick an instance", _picker_rows(map { $_->{pane}."\t".ls_row($_, \%live) } @hidden));
}

sub _resolve_shown {
  my $want = shift;
  for my $p (scan_managed()) {
    next unless $p->{host} ne "";   # shown only
    if ((length($want) == 1 && $p->{slot} eq $want) || $p->{util} eq $want) { return $p->{pane}; }
  }
  return undef;
}

sub _reposition {
  my ($pane,$host,$side) = @_;
  my $flags = side_flags($side) or do { print STDERR "tum: bad side '$side'\n"; return 0; };
  ensure_session(hidden_session());
  geom_capture($pane);
  tmut("move-pane","-s",$pane,"-t",hidden_session().":") or do { print STDERR "tum position: could not park $pane\n"; return 0; };
  state_set($pane,"host","");
  my @f = split / /, $flags;
  tmut("join-pane",@f,"-s",$pane,"-t",$host,"-d") or do { print STDERR "tum position: could not rejoin $pane\n"; return 0; };
  state_set($pane,"host",$host); state_set($pane,"position",$side);
  geom_capture($pane);
  return 1;
}

sub _select_focus {   # _select_focus <pane> -> switch the client to <pane>'s window+pane
  my $p = shift;
  my $w = tmux("display-message","-p","-t",$p,"#{window_id}");
  tmux("select-window","-t",$w) if defined $w && length $w;
  tmux("select-pane","-t",$p);
  _result($p);
}

sub _install_summary {   # _install_summary <file> -> first non-comment/non-blank line
  my $f = shift;
  open(my $fh, "<", $f) or return "-";
  while (my $l = <$fh>) { chomp $l; next if $l =~ /^\s*#/; next if $l =~ /^\s*$/; return substr($l, 0, 60); }
  return "-";
}

sub _parse_type_opt {
  my $cmd = shift;
  my @argv = @_;
  my ($type, @rest);
  my $i = 0;
  while ($i < @argv) {
    my $a = $argv[$i];
    if    ($a eq "-h" || $a eq "--help") { cmd_help($cmd); exit 0; }
    elsif ($a eq "--type") { $i+1 < @argv or do { _tum_err("tum $cmd: --type needs layout|util"); exit 2; }; $type = $argv[$i+1]; $i += 2; next; }
    elsif ($a =~ /^--type=(.*)$/) { $type = $1; $i++; next; }
    elsif ($a =~ /^-/) { _tum_err("tum $cmd: unknown option: $a"); exit 2; }
    else { push @rest, $a; $i++; }
  }
  return ($type, @rest);
}

sub _close_multi {
  my %live = map { $_=>1 } split /\n/, tmux("list-panes","-a","-F","#{pane_id}");
  my @items = _picker_rows(map { $_->{pane}."\t".ls_row($_, \%live) } scan_managed());
  unless (@items) { exit 1; }   # nothing to close -> silent (rc 1)
  my @picks = tpick_multi("close: mark panes to close", @items);
  unless (@picks) { exit 1; }   # cancel -> silent (rc 1)
  _kill($_) for @picks;
  _say("closed %d %s\n", scalar @picks, (@picks==1?"pane":"panes"));
}

sub _live { my $id = shift; my %h = map { $_=>1 } split /\n/, tmux("list-panes","-a","-F","#{pane_id}"); return $h{$id} ? 1 : 0; }

sub _kill { my $p = shift; tmut("kill-pane","-t",$p); }

sub _close_globs {
  my ($sess, $all, @globs) = @_;
  my %live = map { $_=>1 } split /\n/, tmux("list-panes","-a","-F","#{pane_id}");
  my (@kills, @items);
  for my $p (scan_managed()) {
    next if defined $sess && ($p->{session} ne $sess);
    if (@globs) { next unless grep { name_matches($_, full_name($p)) || $_ eq full_name($p) } @globs; }
    push @kills, $p->{pane};
    push @items, $p->{pane}."\t".ls_row($p, \%live);
  }
  unless (@kills) { _tum_err("tum close: nothing matched"); exit 1; }
  # one match, or --all/-a: close directly (no picker).
  if (@kills == 1 || $all) {
    _kill($_) for @kills;
    _say("closed %d %s\n", scalar @kills, (@kills==1?"pane":"panes"));
    return;
  }
  # more than one match: multi-select picker (cancel -> nothing closed, rc 1).
  my @picks = tpick_multi("close: mark panes to close", _picker_rows(@items));
  unless (@picks) { exit 1; }   # cancel -> silent (rc 1)
  _kill($_) for @picks;
  _say("closed %d %s\n", scalar @picks, (@picks==1?"pane":"panes"));
}

sub _close_orphans {
  my %live = map { $_=>1 } split /\n/, tmux("list-panes","-a","-F","#{pane_id}");
  my @orph;
  for my $p (scan_managed()) { push @orph, $p->{pane} if $p->{host} ne "" && !$live{$p->{host}}; }
  if (@orph) { _kill($_) for @orph; _say("closed %d %s\n", scalar @orph, (@orph==1?"orphan":"orphans")); }
  else { exit 1; }   # no orphans -> silent (rc 1)
}

sub _close_all {
  my @all = map { $_->{pane} } scan_managed();
  unless (@all) { exit 1; }   # nothing to close -> silent (rc 1)
  _kill($_) for @all;
  _say("closed %d %s\n", scalar @all, (@all==1?"pane":"panes"));
}

sub _close_picker {
  my %live = map { $_=>1 } split /\n/, tmux("list-panes","-a","-F","#{pane_id}");
  my @items = _picker_rows(map { $_->{pane}."\t".ls_row($_, \%live) } scan_managed());
  unless (@items) { exit 1; }   # nothing to close -> silent (rc 1)
  my $pick = tpick("close: pick a pane", @items);
  unless ($pick) { exit 1; }   # cancel -> silent (rc 1)
  _kill($pick); _say("closed 1 pane\n");
}

sub _color_mode_on { my $m = shift // "auto"; return 1 if $m eq "always"; return 0 if $m eq "never"; return ((!defined $ENV{NO_COLOR} || !length $ENV{NO_COLOR}) && -t STDOUT) ? 1 : 0; }

sub _use_color { return _color_mode_on($OPT{color}); }

sub _color { my ($code, $text) = @_; return _use_color() ? "$code$text$_COL{reset}" : $text; }

sub _tum_err {
  my ($msg) = @_;
  my $verbose = $OPT{verbose} // 0;
  unless ($verbose) {
    my $cv = tmux("show-options","-g","-v","\@tum-verbose");
    $verbose = 1 if defined $cv && ($cv eq "on" || $cv eq "1");
  }
  my $in_popup = defined $ENV{TUM_IN_POPUP} && length $ENV{TUM_IN_POPUP};
  if ($verbose || $in_popup) {
    print STDERR "$msg\n";
  } elsif ($OPT{popup} || 0) {
    my $tmp = "/tmp/tum-err-$$-" . int(rand(100000));
    open(my $fh, ">", $tmp) or do { print STDERR "$msg\n"; return; };
    print $fh "$msg\n"; close $fh;
    # FEAT-2: --popup-size / TUM_POPUP_SIZE / @tum-popup-size / default; cells or percent
    my $sz = (defined $OPT{popup_size} && length $OPT{popup_size}) ? $OPT{popup_size}
           : ($ENV{TUM_POPUP_SIZE} // tmux("show-options","-v","-g","\@tum-popup-size") // "80%x60%");
    $sz = "80%x60%" unless defined $sz && length $sz && $sz =~ /^(\d+%?)x(\d+%?)$/;
    my ($w,$h) = ($1,$2);
    my @a = ("display-popup","-E","-w",$w,"-h",$h,
      "cat '$tmp'; printf '\\nPress Enter to close: '; read -r; rm -f '$tmp'");
    tmux(@a);
    print STDERR "$msg\n" unless $? == 0;   # popup failed (headless) -> stderr fallback
    unlink $tmp;
  }
}

sub _verbose {
  return 1 if $OPT{verbose};
  my $cv = tmux("show-options","-g","-v","\@tum-verbose");
  return (defined $cv && ($cv eq "on" || $cv eq "1")) ? 1 : 0;
}

sub _say { my $fmt = shift; if (_verbose()) { printf $fmt, @_; } }

sub _result { my $id = shift // ""; if ($OPT{json}) { print "{\"pane\":\"$id\"}\n"; } elsif ($OPT{verbose} || !(-t STDOUT)) { print "$id\n"; } }

sub _state_code {
  my $st = shift;
  return $_COL{green}  if $st eq "shown";
  return $_COL{yellow} if $st eq "hidden";
  return $_COL{red}    if $st eq "orphan";
  return $_COL{cyan}   if $st eq "pushed";
  return "";
}

sub tum_fmt_age {
  my $s = shift // 0;
  my $d = int($s/86400); my $h = int(($s%86400)/3600); my $m = int(($s%3600)/60);
  return "${d}d" if $d > 0;
  return "${h}h" if $h > 0;
  return "${m}m" if $m > 0;
  return "${s}s";
}

sub _ls_popup {
  my ($content) = @_;
  my $clients = tmux("list-clients","-F","#{client_name}");
  unless (defined $clients && length $clients) { print $content; return; }   # headless -> stdout
  my $tmp = "/tmp/tum-lspopup-$$-" . int(rand(100000));
  open(my $fh, ">", $tmp) or do { print $content; return; };
  print $fh $content; close $fh;
  # FEAT-2: --popup-size / TUM_POPUP_SIZE / @tum-popup-size / default; cells (100x40) or percent (80%x60%)
  my $sz = (defined $OPT{popup_size} && length $OPT{popup_size}) ? $OPT{popup_size}
         : ($ENV{TUM_POPUP_SIZE} // tmux("show-options","-v","-g","\@tum-popup-size") // "80%x60%");
  $sz = "80%x60%" unless defined $sz && length $sz && $sz =~ /^(\d+%?)x(\d+%?)$/;
  if ($sz =~ /^(\d+%?)x(\d+%?)$/) {
    my ($w,$h) = ($1,$2);
    my $cmd = "cat '$tmp'; printf '\\n-- press any key to dismiss --'; read -n1 -s 2>/dev/null; rm -f '$tmp'";
    tmux("display-popup","-E","-w",$w,"-h",$h,$cmd);
    print $content unless $? == 0;   # popup failed -> fall back to stdout
  } else {
    print $content;
  }
  unlink $tmp;
}

sub _exit_dead {
  my ($pane, $exit) = @_;
  return 0 unless defined $exit && ($exit eq "keep" || $exit eq "keep:failed");
  my $d = tmux("display-message", "-p", "-t", $pane, "#{pane_dead}");
  return defined $d && $d eq "1";
}

sub _state_label {
  my ($p,$live) = @_;
  return "pushed" if $p->{push} ne "";
  return "hidden" if $p->{host} eq "";
  return $live->{$p->{host}} ? "shown" : "orphan";
}

sub _glyph {
  my ($opt, $def) = @_;
  my $g = tmux("show-options","-v","-g",$opt);
  return (defined $g && length $g) ? $g : $def;
}

sub _json_str {
  my $s = shift // "";
  $s =~ s/\\/\\\\/g; $s =~ s/"/\\"/g;
  return "\"$s\"";
}

sub _tree_rects_to_tree {
  my $rs = shift;
  return { leaf => $rs->[0][0] } if @$rs == 1;
  my ($L,$T,$R,$B) = (1e9,1e9,0,0);
  for my $r (@$rs) { my ($l,$t,$rr,$b)=@$r[1,2,3,4]; $L=$l if $l<$L; $T=$t if $t<$T; $R=$rr if $rr>$R; $B=$b if $b>$B; }
  # vertical cut (full-height edge x in (L,R)) -> h node (left | right)
  my %ex; $ex{$_}++ for (map { ($_->[1], $_->[3]) } @$rs);
  for my $x (sort { $a <=> $b } keys %ex) {
    next if $x <= $L || $x >= $R;
    my (@left,@right); my $ok=1;
    for my $r (@$rs) { my ($l,$rr)=@$r[1,3]; if ($rr<=$x){push @left,$r} elsif($l>=$x){push @right,$r} else {$ok=0;last} }
    if ($ok && @left && @right) {
      return { h=>$x, left=>_tree_rects_to_tree(\@left), right=>_tree_rects_to_tree(\@right) };
    }
  }
  # horizontal cut (full-width edge y in (T,B)) -> v node (top / bot)
  my %ey; $ey{$_}++ for (map { ($_->[2], $_->[4]) } @$rs);
  for my $y (sort { $a <=> $b } keys %ey) {
    next if $y <= $T || $y >= $B;
    my (@top,@bot); my $ok=1;
    for my $r (@$rs) { my ($t,$b)=@$r[2,4]; if ($b<=$y){push @top,$r} elsif($t>=$y){push @bot,$r} else {$ok=0;last} }
    if ($ok && @top && @bot) {
      return { v=>$y, top=>_tree_rects_to_tree(\@top), bot=>_tree_rects_to_tree(\@bot) };
    }
  }
  return { bag => [ map { $_->[0] } @$rs ] };
}

sub _tree_reconstruct {
  my ($win) = @_;
  my $win_id = tmux("display-message","-p","-t",$win,"#{window_id}");
  $win_id = $win unless defined $win_id && length $win_id;
  my $fmt = '#{pane_id}' . "\t" . '#{pane_left}' . "\t" . '#{pane_top}' . "\t" . '#{pane_right}' . "\t" . '#{pane_bottom}';
  $fmt .= "\t" . '#{@tum-' . $_ . '}' for @STATE_FIELDS;
  my $raw = tmux("list-panes","-t",$win,"-F",$fmt);
  my (@panes, @rects);
  my $idx = 0;
  for my $line (split /\n/, $raw) {
    next unless length $line;
    my @f = split /\t/, $line, -1;
    next unless @f >= 5;
    my ($pid,$l,$t,$r,$b) = @f[0..4];
    my %state; $state{$STATE_FIELDS[$_]} = $f[5+$_] // "" for 0..$#STATE_FIELDS;
    my $live = tmux("display-message","-p","-t",$pid,"#{pane_current_command}");
    my $cwd  = tmux("display-message","-p","-t",$pid,"#{pane_current_path}");
    my %rec = %state;
    $rec{pane} = $pid; $rec{rect} = [$l+0,$t+0,$r+0,$b+0];
    $rec{live_command} = $live; $rec{cwd} = $cwd;
    push @panes, \%rec;
    push @rects, [$idx, $l+0, $t+0, $r+0, $b+0];
    $idx++;
  }
  die "tum save: no panes in window\n" unless @panes;
  my $tree = _tree_rects_to_tree(\@rects);
  return JSON::PP->new->ascii->encode({ window=>$win_id, tree=>$tree, panes=>\@panes });
}

sub _tree_build_node {
  my ($node, $anchor, $panes, $leaves) = @_;
  if (exists $node->{leaf}) { $leaves->{$node->{leaf}} = $anchor; return; }
  if (exists $node->{bag})  { $leaves->{$node->{bag}[0]} = $anchor if @{$node->{bag}}; return; }
  my ($cut, $dir, $ka, $kb);
  if (exists $node->{h}) { ($cut,$dir,$ka,$kb) = ($node->{h},"-h","left","right"); }
  elsif (exists $node->{v}) { ($cut,$dir,$ka,$kb) = ($node->{v},"-v","top","bot"); }
  else { return; }
  my $rect = tmux("display-message","-p","-t",$anchor,"#{pane_left} #{pane_top} #{pane_right} #{pane_bottom}");
  my ($l,$t,$r,$b) = split / /, $rect;
  my ($span,$size);
  if ($dir eq "-h") { $span = $r-$l; $size = int(($r-$cut)*100/($span||1)); }
  else             { $span = $b-$t; $size = int(($b-$cut)*100/($span||1)); }
  $size = 1 if $size < 1; $size = 99 if $size > 99;
  my $newp = tmux("split-window",$dir,"-l","${size}%","-P","-F","#{pane_id}","-d","-t",$anchor);
  _tree_build_node($node->{$ka}, $anchor, $panes, $leaves);
  _tree_build_node($node->{$kb}, $newp,  $panes, $leaves);
}

sub _tree_stamp {
  my ($pid, $rec, $host) = @_;
  for my $f (@STATE_FIELDS) {
    my $v = $rec->{$f} // "";
    $v = $host if $f eq "host" && $v eq "";
    state_set($pid, $f, $v) if length $v;
  }
}

sub _tree_replay {
  my ($file, $session) = @_;
  open(my $fh, "<", $file) or die "tum restore: cannot read $file: $!\n";
  my $blob = do { local $/; <$fh> }; close $fh;
  my $snap = JSON::PP->new->decode($blob);
  my $tree = $snap->{tree}; my $panes = $snap->{panes};
  my $hsess = $session // "tum-restore-$$";
  my $anchor = tmux("new-session","-d","-s",$hsess,"-x","120","-y","40","-P","-F","#{pane_id}");
  die "tum restore: cannot create session $hsess\n" unless defined $anchor && length $anchor;
  my %leaves;
  _tree_build_node($tree, $anchor, $panes, \%leaves);
  for my $idx (keys %leaves) { _tree_stamp($leaves{$idx}, $panes->[$idx], $anchor); }
  tmux("select-pane","-t",$anchor);
  print "$hsess\n";
}

sub _config_file { return ($ENV{XDG_CONFIG_HOME} || "$ENV{HOME}/.config") . "/tum/config"; }

sub _config_load {
  my $f = shift; return unless -f $f;
  open(my $fh, "<", $f) or return;
  while (my $line = <$fh>) {
    chomp $line;
    next unless $line =~ /^([a-z][a-z-]*)=(.*)$/;
    tmut("set-option","-g","\@tum-$1",$2);
  }
  close $fh;
}

sub _config_autoload {
  my $cfg = _config_file(); return unless -f $cfg;
  my $mtime = (stat($cfg))[9] // 0;
  my $loaded = tmux("show-options","-g","-v","\@tum-config-loaded");
  $loaded = "" unless defined $loaded;
  chomp $loaded if defined $loaded;
  return if "$loaded" eq "$mtime";
  _config_load($cfg);
  tmut("set-option","-g","\@tum-config-loaded",$mtime);
}

sub _default_side {
  my $v = tmux("show-options","-v","-g","\@tum-default-position");
  return (defined $v && length $v) ? $v : "right";
}

sub _config_write {
  my ($f,$key,$val) = @_;
  my $dir = dirname($f);
  system("mkdir","-p",$dir) unless -d $dir;
  my @lines = ();
  if (-f $f) { open(my $fh,"<",$f) or return; @lines = <$fh>; close $fh; chomp @lines; }
  my $found = 0;
  for my $l (@lines) { if ($l =~ /^\Q$key\E=/) { $l = "$key=$val"; $found = 1; } }
  push @lines, "$key=$val" unless $found;
  open(my $oh,">",$f) or return; print $oh join("\n", @lines), "\n"; close $oh;
}

sub _config_init {
  my $f = shift; my $dir = dirname($f);
  system("mkdir","-p",$dir) unless -d $dir;
  if (-f $f) { _tum_err("tum config: $f already exists (not overwritten)"); exit 1; }
  open(my $fh,">",$f) or do { _tum_err("tum config: cannot write $f"); exit 1; };
  print $fh "# tum config — key=value lines (uncomment to set). tum config --load re-reads this.\n";
  for my $i (0..$#CFG_ORDER) { printf $fh "# %s=%s\t(%s)\n", $CFG_ORDER[$i], $CFG_DEFAULTS[$i], $CFG_STATUS[$i]; }
  close $fh; print "tum config: wrote $f\n";
}

sub _push_next_seq {
  my $max = 0;
  for my $p (scan_managed()) {
    my $v = $p->{push};
    $max = $v if defined $v && $v =~ /^\d+$/ && $v > $max;
  }
  return $max + 1;
}

sub _adopt_window {
  my $hide = shift // 0;     # C4: --hide parks every member hidden after adoption
  my $sess = shift // "";    # FEAT-3: --session parks every member into this named lot
  my $host = current_pane();
  my $win = tmux("display-message","-p","-t",$host,"#{window_id}");
  my @members;
  for my $id (split /\n/, tmux("list-panes","-t",$win,"-F","#{pane_id}")) {
    next unless length $id && $id ne $host;
    next if (state_get($id,"util"))[1] eq "set";   # already managed
    push @members, $id;
  }
  unless (@members) { _tum_err("tum adopt --others: no other panes to adopt here"); exit 1; }
  my $gid = "winadopt-$$-" . int(rand(65535));
  for my $m (@members) {
    my $slot = _slot_for($host);
    _init_state($m, "adopt-$m", $host, "", $slot, "adopted-window", "close");
  }
  my $gslot = _slot_for($host);
  state_set($_, "layout", "$gid:$gslot") for @members;
  # C4: --hide parks every member hidden. FEAT-3: --session <name> parks every
  # member into the NAMED lot (set each member's session first so park moves it
  # there instead of the default hidden lot). Host-independent, like --hidden.
  if ($hide || length $sess) {
    if (length $sess) {
      ensure_session($sess) or do { _tum_err("tum adopt: cannot create session $sess"); exit 1; };
      state_set($_, "session", $sess) for @members;
    }
    park($_) for @members;
  }
  printf STDERR "adopted %d pane(s) as group slot %s\n", scalar(@members), $gslot if _verbose();
  print "$gslot\n";
  exit 0;
}

sub _bindings_tsv {
  # issue 21: the config dir is the canonical location for the user-facing TSV;
  # generate it there from a bundled/installed source if it is missing.
  my $cfg = ($ENV{XDG_CONFIG_HOME} || "$ENV{HOME}/.config") . "/tum";
  my $tsv = "$cfg/tum-bindings.tsv";
  return $tsv if -f $tsv;
  my $src;
  for my $c ($ENV{TUM_DATA_DIR}, _tum_root() . "/scripts") {
    next unless defined $c && length $c && -f "$c/tum-bindings.tsv";
    $src = "$c/tum-bindings.tsv"; last;
  }
  if (defined $src) {
    system("mkdir","-p",$cfg) unless -d $cfg;
    if (-d $cfg && system("cp",$src,$tsv) == 0 && -f $tsv) { return $tsv; }
    return $src;   # config dir not writable -> use the source directly
  }
  return undef;
}

sub _tum_root {
  my $d = $0;
  $d = dirname($d);
  $d = dirname($d) if -d "$d/../bin";   # bin/tum.pl -> root; installed -> stay
  return $d;
}

sub _tum_manpath {
  my $b = shift;
  return "$ENV{TUM_MAN_DIR}/$b" if defined $ENV{TUM_MAN_DIR} && length $ENV{TUM_MAN_DIR} && -f "$ENV{TUM_MAN_DIR}/$b";
  my $r = _tum_root();
  return "$r/share/tum/man/$b" if -f "$r/share/tum/man/$b";
  return "$r/man/$b";
}

sub _tum_help_cmd {
  my $cmd = shift;
  my $md = _tum_manpath("tum-$cmd.1.md");
  unless (defined $md && -f $md) { print "tum $cmd — (no manpage yet; see man/tum-$cmd.1.md)\n"; return; }
  open(my $fh, "<", $md) or do { print "tum $cmd — (no manpage yet; see man/tum-$cmd.1.md)\n"; return; };
  my $s = 0;
  while (my $l = <$fh>) {
    chomp $l;
    if    ($l =~ /^## SYNOPSIS/) { $s = 1; print "SYNOPSIS\n"; next; }
    elsif ($l =~ /^## EXAMPLES/) { $s = 2; print "\nEXAMPLES\n"; next; }
    elsif ($l =~ /^## /)         { $s = 0; next; }
    elsif ($s == 1 || $s == 2) {
      next if $l =~ /^```$/;
      $l =~ s/\*\*//g; $l =~ s/\*//g;
      $l =~ s/\\\[/[/g; $l =~ s/\\\]/]/g;
      print "$l\n";
    }
  }
  close $fh;
}

sub _tum_help_index {
  my $all = shift // 0;
  my $md = _tum_manpath("tum.1.md");
  my @out;
  if (defined $md && -f $md && open(my $fh, "<", $md)) {
    # Read each `**tum <cmd>**` bullet and emit a one-sentence blurb. A
    # description can wrap across several indented lines (e.g. `tum move`,
    # `tum query`); join them and take the first sentence so the blurb does
    # not end mid-clause on a comma. `**` bold markers are stripped. A bullet
    # may name two commands (`push` / `pop`).
    my $in = 0; my %seen; my ($b, $desc);
    while (defined(my $line = <$fh>)) {
      chomp $line;
      if    ($line =~ /^## COMMANDS/) { $in = 1; $b = ""; next; }
      elsif ($line =~ /^## / && $in)  { $in = 0; next; }
      elsif ($in && $line =~ /^- /)   {
        if (defined $b && length $b) { push @out, _emit_block($b, $desc, \%seen); }
        $b = $line; $desc = ""; next;
      }
      elsif ($in && defined $b && length $b && $line =~ /^[[:space:]]+/) {
        (my $c = $line) =~ s/^\s+//;
        $desc = (defined $desc && length $desc) ? "$desc $c" : $c; next;
      }
      elsif ($in && defined $b && length $b) { push @out, _emit_block($b, $desc, \%seen); $b = undef; }
    }
    if ($in && defined $b && length $b) { push @out, _emit_block($b, $desc, \%seen); }
    close $fh;
    @out = grep { length } @out;
  }
  @out = map { sprintf("tum %-11s %s", $_, _cmd_blurb($_)) } cmd_list() unless @out;
  if (!$all) {
    my $cc = tmux("show-options","-g","-v","\@tum-common-commands");
    chomp $cc if defined $cc;
    if (defined $cc && length $cc) {
      my %keep = map { $_ => 1 } grep { length } split(/[, ]+/, $cc);
      @out = grep { my ($c) = /^tum\s+(\S+)/; defined $c && $keep{$c} } @out;
    }
  }
  print join("\n", @out), "\n";
}

# _emit_block($bullet, $desc) -> one "tum <cmd>  blurb" line per command named
# in the bullet. $desc is the joined description block; we strip `**` and take
# the first sentence (up to the first ". " or the whole string).
sub _emit_block {
  my ($b, $desc, $seen) = @_;
  $desc //= "";
  $desc =~ s/\*\*//g;
  my $q = index($desc, ". ");
  $desc = substr($desc, 0, $q + 1) if $q > 0;    # +1: keep the period (parity with awk substr)
  my @p = split /\*\*tum /, $b, -1;
  my @lines;
  for my $i (1 .. $#p) {
    my $c = $p[$i]; $c =~ s/\*\*.*//;
    next if !length $c;
    next if $seen->{$c}++;
    push @lines, sprintf("tum %-11s %s", $c, $desc);
  }
  return @lines;
}

sub _cmd_blurb { return $BLURB{$_[0]} // "—"; }

sub _core_emit {
  my ($print, $quiet, @ids) = @_;
  return if $quiet;
  if ($OPT{json}) { print "[" . join(",", map { "{\"pane\":\"$_\"}" } @ids) . "]\n"; }
  elsif ($OPT{verbose} || $print || !(-t STDOUT)) { print "$_\n" for @ids; }
}

sub _apply_size {
  my ($pane, $size) = @_;
  if    ($size =~ /^(\d+)%x(\d+)%$/) { tmut("resize-pane","-t",$pane,"-x","$1%","-y","$2%"); }
  elsif ($size =~ /^(\d+)x(\d+)$/)    { tmut("resize-pane","-t",$pane,"-x",$1,"-y",$2); }
  elsif ($size =~ /^(\d+)$/)          { tmut("resize-pane","-t",$pane,"-x",$1); }
  else { _tum_err("tum: bad size '$size' (want WxH, W%xH%, or N)"); exit 2; }
}

sub _move_source {
  my ($from, $from_tag, $exact) = @_;
  if (defined (my $op = _pane_override())) { return $op; }   # --pane / --pane-id global
  if (defined $from && length $from) {
    length(tmux("display-message","-p","-t",$from,"#{pane_id}")) or do { _tum_err("tum move: source pane $from does not exist"); exit 2; };
    return $from;
  }
  if (defined $from_tag && length $from_tag) {
    my @m = grep { (defined $_->{slot} && $_->{slot} eq $from_tag) || (defined $_->{util} && $_->{util} eq $from_tag) } scan_managed();
    if (!@m) { _tum_err("tum move: no pane tagged '$from_tag'"); exit 1; }
    return $m[0]{pane} if @m == 1;
    if ($exact) { _tum_err("tum move: tag '$from_tag' matches ".scalar(@m)." panes -- use --from <pane-id>"); exit 1; }
    my $pick = tpick("move: pick a pane", map { $_->{pane} } @m) or exit 1;
    return $pick;
  }
  my $focused = current_pane();
  my ($fv,$fs) = state_get($focused,"util");
  return $focused if $fs eq "set";
  my @shown = grep { defined $_->{host} && $_->{host} eq $focused } scan_managed();
  if (!@shown) { _tum_err("tum move: no source pane (use --from <pane-id> or --from-tag <tag>)"); exit 1; }
  return $shown[0]{pane} if @shown == 1;
  if ($exact) { _tum_err("tum move: several candidates -- use --from <pane-id> or --from-tag <tag>"); exit 1; }
  my $pick = tpick("move: pick a pane", map { $_->{pane} } @shown) or exit 1;
  return $pick;
}

sub _hide_resolve {
  my ($t) = @_;
  if (defined (my $op = _pane_override())) { return $op; }
  if (!defined $t || !length $t) {
    my $focused = current_pane();
    my ($fv,$fs) = state_get($focused,"util");
    return $focused if $fs eq "set";
    my @shown = grep { defined $_->{host} && $_->{host} eq $focused } scan_managed();
    if (!@shown) { _tum_err("tum hide: nothing shown to stash (use 'tum hide <tag>' or '--pane-id %N')"); exit 1; }
    if (@shown == 1) { return $shown[0]{pane}; }
    _tum_err("tum hide: several panes shown -- pick one with 'tum hide <tag>' or '--pane-id %N'"); exit 1;
  }
  if ($t =~ /^%/) {
    length(tmux("display-message","-p","-t",$t,"#{pane_id}")) or do { _tum_err("tum hide: pane $t does not exist"); exit 2; };
    my ($uv,$us) = state_get($t,"util");
    $us eq "set" or do { _tum_err("tum hide: $t is not a tum-managed pane"); exit 2; };
    return $t;
  }
  my $tag = $t; $tag =~ s/^tag://;
  my @m = grep { (defined $_->{slot} && $_->{slot} eq $tag) || (defined $_->{util} && $_->{util} eq $tag) } scan_managed();
  if (!@m) { _tum_err("tum hide: no pane tagged '$tag'"); exit 1; }
  return $m[0]{pane} if @m == 1;
  my $pick = tpick("hide: pick a pane", map { $_->{pane} } @m) or exit 1;
  return $pick;
}

sub main {
  my @argv = @ARGV;
  reset_globals();   # F6: restore env-inherited defaults before parsing --flags
  _config_autoload();   # read ~/.config/tum/config when it changes (hidden-session, etc.)
  # @tum-color config (issue 5) overrides the env default; a --color flag below wins.
  my $cc = tmux("show-options","-g","-v","\@tum-color"); chomp $cc if defined $cc;
  $OPT{color} = $cc if defined $cc && length $cc;
  # @tum-verbose (config file) is NOT read here for $OPT{verbose}: like bash, the
  # per-command verbose flag is stale from source/reset time so info messages
  # (e.g. cmd_ls "(no managed panes)") stay silent in the test harness even though
  # the harness sets @tum-verbose=on for _tum_err. _tum_err reads @tum-verbose LIVE
  # (so errors still surface under verbose/popup); info messages use $OPT{verbose}
  # (the -v flag / env default) only.
  # -f/--profile before the command
  my @pre;
  while (@argv && ($argv[0] eq "-f" || $argv[0] eq "--profile")) { push @pre, $argv[0], $argv[1]; splice @argv, 0, 2; }
  my $rest = eval { parse_global_opts(\@argv) };
  if ($@) { chomp(my $e=$@); _tum_err($e); exit 2; }
  unshift @$rest, @pre;
  my $cmd = shift @$rest // "";
  if ($cmd eq "-V" || $cmd eq "--version") { print "$TUM_VERSION\n"; exit 0; }
  if ($cmd eq "-h" || $cmd eq "--help" || $cmd eq "") { cmd_help(undef); exit 0; }
  if ($cmd eq "help") { cmd_help($rest->[0]); exit 0; }
  if ($cmd eq "--all-commands") { _tum_help_index(1); exit 0; }   # parity: full index, ignore @tum-common-commands
  # ── position-independent global options (FEAT-3/#3) ─────────────────────
  # Mirror bash: one pass strips the recognized GLOBAL flags out of @$rest
  # (before OR after the command token) into %OPT, respecting a literal `--`.
  # `tum --session X borrow top` == `tum borrow top --session X`. Command-owned
  # flags (--popup on bindings, --picker on close/select/swap, --json on save,
  # --position on borrow/complete/new) stay with the command's own parser.
  eval {
    my @nr; my $dd = 0;
    for (my $i = 0; $i < @$rest; $i++) {
      my $a = $rest->[$i];
      if ($dd) { push @nr, $a; next; }
      if    ($a eq "--")              { push @nr, "--"; $dd = 1; next; }
      elsif ($a eq "--session")       { $i+1 < @$rest or die "tum $cmd: --session needs a name\n"; _valid_or_die($rest->[$i+1], "session"); $OPT{session} = $rest->[$i+1]; $i++; next; }
      elsif ($a eq "--pane")          { $i+1 < @$rest or die "tum $cmd: --pane needs a pane index (0,1,2…)\n"; my $v=$rest->[$i+1]; die "tum $cmd: --pane needs a pane index (0,1,2…), got '$v' (use --pane-id %N for a tmux pane id)\n" unless $v =~ /^\d+$/; $OPT{pane} = $v; $i++; next; }
      elsif ($a eq "--pane-id")       { $i+1 < @$rest or die "tum $cmd: --pane-id needs a pane id like %5\n"; my $v=$rest->[$i+1]; die "tum $cmd: --pane-id needs a pane id like %5 (got '$v')\n" unless $v =~ /^%\d+$/; $OPT{pane} = $v; $i++; next; }
      elsif ($a eq "--popup-size")    { $i+1 < @$rest or die "tum $cmd: --popup-size needs WxH\n"; $OPT{popup_size} = $rest->[$i+1]; $i++; next; }
      elsif ($a eq "--no-popup")      { $OPT{no_popup} = 1; next; }
      elsif ($a eq "--color")         { $OPT{color} = "always"; next; }
      elsif ($a =~ /^--color=(.*)$/)  { $OPT{color} = $1; next; }
      elsif ($a eq "-v" || $a eq "--verbose") { $OPT{verbose} = 1; next; }
      elsif ($a eq "-d" || $a eq "--dry-run") { $OPT{dry_run} = 1; next; }
      else                            { push @nr, $a; next; }
    }
    @$rest = @nr;
  };
  if ($@) { chomp(my $e=$@); _tum_err($e); exit 2; }
  # --session accept-list + ensure the lot exists (mirror bash). The pane
  # commands (plus adopt/close/restore) accept it; everything else rejects.
  # `toggle` is rejected everywhere. borrow/adopt/complete do their own
  # placement; the move commands only need the session to exist (they scan every
  # managed pane, including parked ones in OTHER lots — see tum-session.7).
  if (length $OPT{session}) {
    my %acc = map { $_ => 1 } qw(adopt borrow complete create flip hide move pop position query restore swap toggle close);
    unless ($acc{$cmd}) { _tum_err("tum $cmd: --session is not supported"); exit 2; }
    if ($OPT{session} eq "toggle") { _tum_err("tum $cmd: --session toggle is not allowed (ambiguous with the tum-toggle-* lots)"); exit 2; }
    if ($cmd =~ /^(flip|toggle|swap|pop|position|restore)$/) {
      ensure_session($OPT{session}) or do { _tum_err("tum $cmd: cannot create session $OPT{session}"); exit 1; };
    }
  }
  # --pane accept-list + resolve (mirror bash). --pane <index> (a bare number)
  # is resolved to the pane id at that index in the current window via
  # list-panes; --pane-id <id> (%N) is already an id.
  if (length $OPT{pane}) {
    my %pacc = map { $_ => 1 } qw(adopt flip hide move push pop break position tag close);
    unless ($pacc{$cmd}) { _tum_err("tum $cmd: --pane is not supported"); exit 2; }
    if ($OPT{pane} =~ /^\d+$/) {
      $OPT{pane} = _pane_resolve_index($OPT{pane}) or exit 2;
    } elsif ($OPT{pane} !~ /^%\d+$/) {
      _tum_err("tum $cmd: --pane needs a pane index (0,1,2…) or --pane-id a pane id like %5 (got \"$OPT{pane}\")"); exit 2;
    }
  }
  if ($rest->[0] && ($rest->[0] eq "-h" || $rest->[0] eq "--help")) { cmd_help($cmd); exit 0; }
  my ($st,$resolved) = cmd_resolve($cmd);
  if    ($st eq "OK")    {
    # Wrap the dispatch so a `die` (validation/usage error) exits 2, matching
    # the bash `return 2` convention; explicit `exit` in cmds is unaffected.
    eval { $CMD{$resolved}->(@$rest) };
    if ($@) { chomp(my $e=$@); _tum_err($e); exit 2; }
  }
  elsif ($st eq "AMBIG") { print STDERR "tum: '$cmd' is ambiguous: ".join(", ", @$resolved)."\n"; exit 2; }
  else                   { _tum_err("tum: unknown command '$cmd' (try 'tum --help')"); exit 2; }
}

sub geom_side_of {           # the side of its anchor a pane sits on (default right)
  my $pane = shift;
  my $a = geom_anchor($pane);
  return "right" unless length $a;
  my $pl = tmux("display-message","-p","-t",$pane,"#{pane_left}") // "";
  my $pt = tmux("display-message","-p","-t",$pane,"#{pane_top}") // "";
  my $al = tmux("display-message","-p","-t",$a,"#{pane_left}") // "";
  my $at = tmux("display-message","-p","-t",$a,"#{pane_top}") // "";
  return "right" unless $pl =~ /^\d+$/ && $al =~ /^\d+$/;
  return "right" if $pl == $al && $pt == $at;
  return "right"  if $pl > $al;
  return "left"    if $pl < $al;
  return "bottom" if $pt > $at;
  return "top"    if $pt < $at;
  return "right";
}
