# Chapter 11 — MCP: an AI that arranges your panes (forthcoming)

This chapter is not written yet. The plan below is lifted from
[outline.md](outline.md); when the chapter is written, it replaces this stub.

The capstone: a Model Context Protocol server that turns tum into a set of tools an AI agent can call, so you describe a workflow in plain language and the agent assembles and applies the layout. The chapter documents the capability surface (interface only): `list-sessions`, `list-utilities`, `list-panes`, `describe-layout-language`, `validate-layout`, `apply-layout`, `borrow-to`, `stash`, `restore` — each mapping onto a tum command. The `.layout` DSL is the shared medium: the human describes intent, the AI emits a `.layout`, validates it, applies it, and because the output is a reviewable file instead of a magical mutation, the agent's work is auditable. The chapter is honest about the limits — where the AI must still ask the user (ambiguous host, conflicting sizes) and how `--exact` determinism propagates from the CLI into the MCP surface so the agent rejects ambiguous matches instead of guessing. The book's dual life is the punchline: the same capability list this chapter documents is what an AI reads to drive tum, so the discovery doc and the MCP surface are one document, kept in sync.

---

*Everything else in the book is usable today: start at the
[introduction](README.md), or read the [outline](outline.md) for the shape of
the whole tour.*
