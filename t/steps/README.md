# t/steps/

One bash script per test step. Each sources `t/lib/assert.sh` + `t/lib/harness.sh` + `bin/tum`, starts the private tmux server (if it needs tmux), and runs a focused scenario. Run a single step with `make test-<id>` (e.g. `make test-15-close`); the id is the leading number.

## Steps by phase

**Phase 0 — scaffold**
- `00-scaffold.sh` — repo layout, Makefile targets, the `tum` entry point exists.








**Phase 1 — core (no tmux)**
- `01-defs.sh` — the `.util`/`.layout` flat key:value parser.
- `02-state.sh` — the `tum:` field codec (`util/host/home/slot/geom/src/lay/push`).
- `03-tmux.sh` — the `_tm` wrapper, `_tm_split/_tm_join/_tm_move/_tm_kill`.








**Phase 2 — borrow spine**
- `04-borrow-create.sh` · `05-borrow-reuse-host.sh` · `06-borrow-pool.sh` · `07-new-owned.sh` · `08-borrow-noname.sh` · `09-input.sh` · `10-env.sh` · `11-argv.sh` · `12-validate.sh`








**Phase 3 — flip / close / geometry**
- `13-flip-slot.sh` · `14-flip-context.sh` · `15-close.sh` (bare == `--multi`) · `16-geometry.sh`








**Phase 4 — push/pop, adopt, ls, check**
- `17-push-pop.sh` · `18-adopt.sh` · `19-ls.sh` · `20-check.sh`








**Phase 5 — layouts**
- `21-layout-parse.sh` · `22-layout-borrow.sh` · `23-layout-anchor.sh` · `24-layout-focus.sh`








**Phase 6 — chooser / keymap / status / popup**
- `25-chooser.sh` · `26-keymap.sh` · `27-status.sh` · `28-popup.sh`








**Phase 7 — completion / edge**
- `29-completion.sh` · `30-edge.sh`








**Extra / feature steps**
- `31-state-helpers.sh` · `32-state-dualwrite.sh` · `33-state-option.sh` · `34-state-scanners.sh` · `36-adhoc.sh` (adhoc `--` creation) · `37-chooser-preview.sh` (tpick integration; real-tpick assertions SKIP when tpick is absent) · `38-close-multi.sh` (`--multi`/`--all`) · `39-window-adopt.sh` · `40-toggle.sh` · `41-position.sh` (reposition + the `<side> [name]` form) · `42-break.sh` · `43-status-bar.sh` · `44-cleanup.sh` · `45-cli-overrides.sh` (`--tag`/`--set`/`--position`/`-f`, `tum tag`).
