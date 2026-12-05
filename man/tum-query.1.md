---
title: tum-query
section: 1
header: tmux-borrow Manual
---

## NAME

**tum-query** — the read primitive: list managed panes with structured, pipe-friendly output

## SYNOPSIS

**tum query** \[*filters*\] \[**--tsv**|**--json**|**--table**\] \[**--fields** *a,b,...*\]

**tum query** **--print-pane-id** \[*filters*\]

**tum query** **-h** | **--help**

## DESCRIPTION

List managed panes with structured output for pipes. This is the read primitive the inspect commands compose from: `ls` is `query --table`, `status`/`check` compose from its filters, `select` uses it to find a pane, and `save` serializes from it. `query` never mutates state — it is the read half of the read/write split (write = `move`/`create`; read = `query`).

The default output is a human table in a terminal and TSV when piped, so `tum query | grep ...` works with no flags. **--json** emits an array of objects. The pane id is always a column, so a pipeline can capture it. **--print-pane-id** emits just the pane ids (tty-aware: silent in an interactive terminal, printed when piped).

Columns: `pane_id util layout host home type slot geom state session`. **--fields** projects a subset (comma-separated).

## OPTIONS

- **--state** *shown*|*hidden*|*orphan*|*pushed*
    List only panes in this state.
- **--session** *name*
    List only panes in this stash session.
- **--tag** *label*
    List only panes whose definition carries this tag.
- **--layout** *namespace*
    List only members of this layout namespace.
- **--host** *pane*
    List only panes whose host is this pane.
- **--visible-only**
    List only shown panes (host live, not pushed or stashed).
- **--fields** *a,b,...*
    Project these columns only (any of the column names above).
- **--tsv**
    Tab-separated rows (the default when piped).
- **--json**
    A JSON array of objects.
- **--table**
    An aligned human table (the default in a terminal).
- **--print-pane-id**
    Emit just the pane ids, one per line (tty-aware).
- **--quiet**
    Suppress all output.
- **-h**, **--help**
    Print a short synopsis and exit.

## EXAMPLES

```
# Every managed pane, as a table in a terminal / TSV when piped
tum query

# All stashed utilities in 'monitoring', as JSON, pipe to jq
tum query --state hidden --session monitoring --json | jq '.[].pane_id'

# The pane id of the 'logs' utility, for a following move
tum query --tag logs --fields pane_id | cut -f1

# Every orphan (host dead) and purge them by id
tum query --state orphan --print-pane-id | while read id; do tum move --from "$id" --purge; done
```

## SEE ALSO

**tum-ls**(1), **tum-status**(1), **tum-select**(1), **tum-move**(1), **tum**(1), **tmux**(1)
