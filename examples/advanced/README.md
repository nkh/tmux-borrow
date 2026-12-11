# examples/advanced - 30 borrowable layouts across 8 personas

Each `.layout` is a small group of utilities (3-5 panes) you borrow in one move: `tum borrow <slug>`. Members are interactive CLI/TUI tools (mtr, lazygit, k9s, lnav, ...). The 30 layouts come from a design pass over the personas tum serves - networking, dev, database, writing, docs, AI agents, ops, security.

## Structure

```
examples/advanced/
  networking/           # 5 layout(s) - Networking & internet debugging
  developers/           # 5 layout(s) - Developers
  database/             # 3 layout(s) - Database engineering
  writing/              # 2 layout(s) - Book & prose writing
  markdown-docs/        # 2 layout(s) - Markdown documentation
  ai-agents/            # 4 layout(s) - AI agents
  ops/                  # 6 layout(s) - Ops, containers, systems
  security-data-focus/  # 3 layout(s) - Security, data, focus
  members/              # stub .util files for every tool the layouts reference
```

## One-time install

The layouts borrow members BY NAME, so the member `.util` files must be on tum's load path. Copy the stubs into your tum config dir:

    cp examples/advanced/members/*.util ~/.config/tum/

Then borrow any layout:

    tum borrow net-triage        # mtr + dig + bandwhich around your host
    tum borrow full-stack-dev    # term + lazygit + logs
    tum borrow k8s-control       # k9s + stern + kubectl

## The member stubs

`members/*.util` are minimal stubs (`command: <tool>`, slot auto-assigned) so tum can launch SOMETHING for each member. They are starting points - refine args, env, cwd, and slot to taste. A few are special-cased so they do something useful out of the box:

- `term.util`           -> `command: bash` (a shell)
- `logs.util`           -> `command: tail -n 200 -f /var/log/syslog` (adjust the path)
- `kubectl-term.util`   -> `command: kubectl`
- `cargo-watch.util`    -> `command: cargo-watch`, `args: watch -x test`








## Layouts by category

### Networking & internet debugging

- `net-triage` (1) - Network triage: mtr, dig, bandwhich
- `latency-microscope` (2) - Latency microscope: gping, httping, mtr
- `dns-detective` (3) - DNS detective: dig, dnstrace, nslookup
- `http-forensics` (4) - HTTP forensics: httpie, jq, lnav
- `web-log-analyzer` (5) - Live web-log analyzer: goaccess, lnav, rg








### Developers

- `full-stack-dev` (6) - Full-stack dev: term, lazygit, logs
- `rust-tight-loop` (7) - Rust tight loop: cargo-watch, lazygit, term
- `git-deep-dive` (8) - Git deep-dive: lazygit, tig, gh
- `code-archaeology` (9) - Code archaeology: rg, tig, bat
- `refactor-cockpit` (10) - Refactor cockpit: rg, lazygit, term








### Database engineering

- `pg-workbench` (11) - Postgres workbench: pgcli, lnav, rg
- `two-db-compare` (12) - Two-database compare: pgcli, usql, jq
- `redis-inspector` (13) - Redis inspector: iredis, term, rg








### Book & prose writing

- `manuscript-station` (14) - Manuscript station: vale, wc-watch, pandoc-preview
- `long-form-research` (15) - Long-form research: glow, rg, fzf








### Markdown documentation

- `docs-preview-loop` (16) - Docs preview loop: glow, vale, rg
- `api-docs-live` (17) - API docs with live calls: glow, jq, httpie








### AI agents

- `agent-console` (18) - Agent console: aichat, lnav, term
- `pair-programming-ai` (19) - Pair-programming with AI: aider, lazygit, term
- `llm-playground` (20) - LLM playground: aichat, oterm, rg
- `agent-observatory` (21) - Agent observatory: lnav, bandwhich, htop








### Ops, containers, systems

- `docker-ops` (22) - Docker ops: lazydocker, dive, ctop
- `k8s-control` (23) - Kubernetes control: k9s, stern, kubectl-term
- `ci-pipeline-watcher` (24) - CI pipeline watcher: gh, lazygit, lnav
- `system-dashboard` (25) - System dashboard: btop, bandwhich, gping
- `disk-forensics` (26) - Disk forensics: ncdu, dust, duf
- `file-explorer-viewer` (27) - File explorer + viewer: yazi, bat, ncdu








### Security, data, focus

- `secrets-env-auditor` (28) - Secrets & env auditor: gitleaks, rg, term
- `data-pipeline-cockpit` (29) - Data pipeline cockpit: watchexec, lnav, duckdb
- `focus-station` (30) - Focus station: pomo, cmus, term








