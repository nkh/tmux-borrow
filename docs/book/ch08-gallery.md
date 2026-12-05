# Chapter 8 — The gallery

> **What you'll be able to do after this chapter:** recognize a layout that fits your kind of work, borrow it in one command, and know which tools land where. You will have seen ten real layouts drawn out, each grounded in a `.layout` file that already ships with tum, so the picture and the command that produces it are the same thing.

## Browsable before instructional

A gallery is not a tutorial. It is a wall of pictures you scan until one makes you think "that is my kind of session," and only then do you care how it was built. This chapter is that wall. Every layout here is real — it lives under `tum/examples/advanced/` as a `.layout` file you can borrow today, and the member utilities it names have stub `.util` files beside it so the borrow works out of the box. The diagrams are ASCII for now (the screenshot harness is planned, not built); the `.layout` block under each diagram is quoted verbatim from the file, so the diagram and the spec cannot drift apart.

The common shape is worth naming up front, because nine of these ten layouts share it. A layout is a group of utilities attached to a host in one move: `tum borrow <slug>`. Each member declares an anchor (almost always `host`), a side (`right`, `left`, `bottom`, `top`), and a size (a percentage of the anchor). The result is a host pane — your editor, your REPL, whatever you are actually working in — surrounded by three or four tools on the sides you declared, all borrowed and stashable as a group with `tum flip <slug>` (chapter 7 covers the layout DSL in depth). The gallery's job is to show you which tools, on which sides, at which sizes, add up to a session that fits a particular kind of work.

### One-time setup

The advanced layouts borrow members by name, so the member stubs need to be on tum's load path once. Copy them into your config dir:

```
cp examples/advanced/members/*.util ~/.config/tum/
```

The stubs are minimal (`command: <tool>`, slot auto-assigned) so tum launches something for each member; refine args, cwd, env, and slot to taste once you know which layouts you keep. After the copy, any layout below is one command:

```
tum borrow git-deep-dive      # or any of the thirty in examples/advanced/
```

## full-stack-dev — the general workbench

The everyday shape: a shell on the right for running things, lazygit at the bottom for committing as you go, and a live log tail on the left so the service you are editing is always talking to you. The host is your editor in the middle. This is the layout to reach for when you do not have a more specific one, because every member is generically useful and the arrangement leaves the editor with the largest clear area.

```
+-- logs -+-- host --+-- term ---+
|         |          |           |
|         |          |           |
+---------+----------+           |
|---- lazygit (bottom 25%) ----+
```

```
layout_id: full-stack-dev
focus: host
term: anchor=host, side=right, size=40%
lazygit: anchor=host, side=bottom, size=25%
logs: anchor=host, side=left
```

The `logs` member has no `size`, so it takes the default; if you want it wider, add `size=35%`. Alex runs this layout against `ledger`: the editor on `ledger.go`, `tail -f` of the service log on the left, a shell on the right for `go test`, and lazygit at the bottom for staging the fix once the test passes. Stash the whole group with `tum flip full-stack-dev` when it is time to read a long doc full-width, and revive it with the same command.

## git-deep-dive — three views of history

When the question is "how did this code get this way," a single git view is rarely enough. lazygit on the right for interactive staging and branch hopping, tig at the bottom for scrolling the commit graph, and gh on the left for pull requests and CI checks. The host is the file or diff you are investigating. Three git front-ends, each strongest at a different thing, all visible at once.

```
+-- gh --+-- host --+-- lazygit +
|        |          |           |
|        |          |           |
+--------+----------+           |
|------ tig (bottom 30%) -----+
```

```
layout_id: git-deep-dive
focus: host
lazygit: anchor=host, side=right, size=50%
tig: anchor=host, side=bottom, size=30%
gh: anchor=host, side=left
```

lazygit gets the largest share (50%) because it is where the interactive work happens; tig's 30% is enough to read commit messages; gh on the left is a narrow column for `gh pr view` and `gh run watch`. The point of the layout is that you never context-switch between three full-screen git tools — they are all up, and your eyes move instead of your terminal.

## rust-tight-loop — the test/watch cycle

The tight edit-compile-test loop, automated: `cargo-watch` on the right runs your test suite every time a file changes, lazygit at the bottom to commit green tests immediately, and a shell on the left for adhoc `cargo run` or `cargo bench`. The host is your editor on `src/`. This is the test/watch loop the gallery exists to show, because doing it manually — save, switch to a pane, up-arrow, enter, switch back — is exactly the friction tum removes.

```
+-- term -+-- host --+ cargo-watch+
|         |          |            |
|         |          |            |
+---------+----------+            |
|---- lazygit (bottom 25%) ----+
```

```
layout_id: rust-tight-loop
focus: host
cargo-watch: anchor=host, side=right, size=40%
lazygit: anchor=host, side=bottom, size=25%
term: anchor=host, side=left
```

The `cargo-watch` member stub runs `cargo-watch watch -x test`, so the right pane is a live, re-running test report. Stash the group when you need to read compiler errors full-width (`tum flip rust-tight-loop`), revive it when you are ready for the next save. The same shape works for any watcher: swap `cargo-watch` for `watchexec` (the `data-pipeline-cockpit` layout does exactly that), `jest --watch`, or `entr`.

## pair-programming-ai — an AI in the pair seat

aider on the right is the AI pair-programmer that edits your repo from a terminal chat, lazygit at the bottom to review and commit what aider changed, and a shell on the left for the commands you run yourself. The host is the file aider is editing. This is pair-programming with an AI done in a way where every change is visible in git immediately, because lazygit is right there to show the diff before you accept it.

```
+-- term -+-- host --+-- aider --+
|         |          |           |
|         |          |           |
+---------+----------+           |
|---- lazygit (bottom 25%) ----+
```

```
layout_id: pair-programming-ai
focus: host
aider: anchor=host, side=right, size=45%
lazygit: anchor=host, side=bottom, size=25%
term: anchor=host, side=left
```

aider gets 45% because the conversation is the main event; the host (your editor, showing the file aider is rewriting) needs enough room to read the result. The discipline this layout quietly enforces — review every AI change in lazygit before it leaves your machine — is the reason to use it instead of a full-screen aider session.

## agent-observatory — watching an agent work

When an AI agent is running autonomously — writing code, calling tools, burning tokens — you want to watch what it is doing without it filling your screen. lnav on the right shows the agent's structured logs, bandwhich at the bottom shows network bandwidth per process (so you can see it hitting an API), and htop on the left shows CPU and memory. The host is whatever you are doing while the agent runs. This is the agent observatory: three telemetry panes around your work, none of them the agent's own terminal.

```
+-- htop -+-- host --+-- lnav ---+
|         |          |           |
|         |          |           |
+---------+----------+           |
|-- bandwhich (bottom 25%) ----+
```

```
layout_id: agent-observatory
focus: host
lnav: anchor=host, side=right, size=40%
bandwhich: anchor=host, side=bottom, size=25%
htop: anchor=host, side=left
```

The layout assumes the agent itself is running in another window or session (push it there with `tum push`, chapter 3, so it is out of your way but reachable). lnav is the centerpiece: it parses structured logs so you can filter by level or field instead of scrolling raw text. bandwhich catches the moment an agent starts hammering an endpoint; htop catches the moment it spins on a loop. Three angles on the same question: "is this agent doing something reasonable?"

## llm-playground — two models and a search

aichat on the right for one model, oterm at the bottom for another (an Ollama local model, typically), and rg on the left to search the codebase or docs you are asking about. The host is your scratch buffer for prompts and notes. This is the LLM playground: compare two models side by side on the same question, with ripgrep right there to pull the exact snippet you want to paste into the prompt.

```
+-- rg ---+-- host --+-- aichat -+
|         |          |           |
|         |          |           |
+---------+----------+           |
|---- oterm (bottom 30%) ------+
```

```
layout_id: llm-playground
focus: host
aichat: anchor=host, side=right, size=45%
oterm: anchor=host, side=bottom, size=30%
rg: anchor=host, side=left
```

oterm gets 30% (taller than the bottom panes in the other layouts) because a local model's output is the thing you are comparing, not a secondary feed. rg on the left is the underrated member: the difference between asking a model about code from memory and asking it about code you just grepped and pasted is large, and having ripgrep one keystroke away is what makes this a playground instead of two chat boxes.

## docs-preview-loop — write, render, lint

glow on the right renders the markdown you are writing, vale at the bottom lints the prose (style, spelling, terminology), and rg on the left searches the rest of the docs for cross-references and consistent wording. The host is your editor on the `.md` file. This is the markdown-docs preview loop, and it is the layout that makes writing docs in a terminal feel as tight as writing code: save, see the render update, see the lint results, fix, repeat.

```
+-- rg ---+-- host --+-- glow ---+
|         |          |           |
|         |          |           |
+---------+----------+           |
|---- vale (bottom 20%) -------+
```

```
layout_id: docs-preview-loop
focus: host
glow: anchor=host, side=right, size=45%
vale: anchor=host, side=bottom, size=20%
rg: anchor=host, side=left
```

vale gets only 20% — a lint report is a short thing, and you want glow (the render) to dominate the right. The `api-docs-live` layout is a sibling: it swaps vale for `jq` and glow stays, so you can render API docs on the right while firing live `httpie` calls and pretty-printing the JSON with jq at the bottom. Same shape, different middle tool, for the docs-that-call-APIs case.

## k8s-control — a Kubernetes cockpit

k9s on the right is the Kubernetes TUI for navigating pods, deployments, and services; stern at the bottom tails logs across many pods at once; and kubectl-term on the left is a shell with `kubectl` for the commands k9s does not cover. The host is whatever you are doing while you babysit a cluster. This is the ops cockpit: navigate in k9s, read logs in stern, run raw kubectl when you must.

```
+ kubectl +-- host --+--- k9s ---+
|         |          |           |
|         |          |           |
+---------+----------+           |
|---- stern (bottom 25%) ------+
```

```
layout_id: k8s-control
focus: host
k9s: anchor=host, side=right, size=50%
stern: anchor=host, side=bottom, size=25%
kubectl-term: anchor=host, side=left
```

k9s gets half the width because it is where the navigation happens; stern's 25% is a strip of streaming logs, enough to spot a crash loop; the kubectl shell on the left is for `kubectl exec`, `kubectl describe`, and the one-off commands. Stash the whole cockpit when an incident needs full-width log reading (`tum flip k8s-control`), revive it when you are back to navigating.

## docker-ops — containers, images, and top

lazydocker on the right for container lifecycle (start, stop, logs, exec), dive at the bottom to inspect an image's layers and what each layer added, and ctop on the left for per-container CPU and memory. The host is your shell or editor. Three Docker front-ends, each for a different question: "what is running," "what is in this image," and "what is using the CPU."

```
+-- ctop -+-- host --+ lazydocker+
|         |          |           |
|         |          |           |
+---------+----------+           |
|---- dive (bottom 30%) -------+
```

```
layout_id: docker-ops
focus: host
lazydocker: anchor=host, side=right, size=45%
dive: anchor=host, side=bottom, size=30%
ctop: anchor=host, side=left
```

dive gets 30% (taller than the bottom strip in most other layouts) because reading image layers is a vertical task — each layer is a row. The shape generalizes to any three-tool ops cockpit; the `system-dashboard` layout is the same idea with `btop`, `bandwhich`, and `gping` for a host-health view instead of a container view.

## pg-workbench — a database session

pgcli on the right is the Postgres client with autocomplete and table formatting, lnav at the bottom tails the Postgres logs (so you see the queries you just ran), and rg on the left searches migration files and SQL scripts. The host is your editor on a migration or query file. This is the database workbench: run queries in pgcli, watch them land in the logs, search the schema history with ripgrep.

```
+-- rg ---+-- host --+-- pgcli --+
|         |          |           |
|         |          |           |
+---------+----------+           |
|---- lnav (bottom 25%) -------+
```

```
layout_id: pg-workbench
focus: host
pgcli: anchor=host, side=right, size=45%
lnav: anchor=host, side=bottom, size=25%
rg: anchor=host, side=left
```

The `two-db-compare` and `redis-inspector` layouts are siblings: the first puts `pgcli` and `usql` side by side to compare two databases, the second swaps in `iredis` for Redis. The pattern — a rich client on the right, a log feed at the bottom, a search tool on the left — is the database cockpit shape, and once you internalize it you can build it for any datastore with a CLI.

## The shape behind the gallery

Step back from the ten layouts and one structure repeats: a primary tool on the right at 40–50%, a secondary feed at the bottom at 20–30%, a tertiary tool on the left, and the host in the middle keeping focus. That is not a coincidence or a lack of imagination — it is the shape that leaves the host with the largest usable area while putting the three things you keep glancing at on the three sides you can glance at without losing your place. When you build your own layout (chapter 7), start from this shape and deviate only when a tool demands it: a log feed wants the bottom because logs scroll vertically; a diff viewer wants a wide right because diffs are wide; a model's output wants more height because you read it like prose.

The thirty layouts in `examples/advanced/` are a catalog of proven deviations — the writing layouts put a word counter where the ops layouts put a log feed; the security layouts put `gitleaks` where the database layouts put `rg`. Browse the directory when the ten here do not fit your work, because the odds are good that your kind of session is already drawn there. And because every one of them is a `.layout` file you can read, edit, and version-control, the gallery is not a menu of fixed dishes — it is a set of recipes you adjust to your kitchen.

## Try it now

Pick the layout that closest matches what you are doing right now, install the member stubs once, and borrow it. If none of the ten fits, browse the other twenty in the directory.

```
cp examples/advanced/members/*.util ~/.config/tum/     # one-time
tum borrow git-deep-dive                                # or any slug above
tum flip git-deep-dive                                  # stash the whole group, revive it later
```

After borrowing, run `tum ls` and you will see every member listed with the same layout namespace (`git-deep-dive`), which is why `tum flip git-deep-dive` stashes and revives them as a group. Edit the `.layout` file under `examples/advanced/` to change a side or size, borrow it again, and the layout reflects your edit — that is the loop chapter 7 builds on formally. For now, the gallery has done its job if one of these pictures made you want to borrow it.
