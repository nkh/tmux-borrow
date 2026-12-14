# Chapter 7 — Dynamic layouts, your tmux as code (forthcoming)

This chapter is not written yet. The plan below is lifted from
[outline.md](outline.md); when the chapter is written, it replaces this stub.

The `.layout` DSL: a declarative file that borrows several utilities at once, each anchored on the host (or on another member, for nested trees), with a declared side and size. The chapter grounds itself in the shipped `dev.layout` (a five-pane workbench with nested `anchor=<member>` trees, `reuse=yes` members, and `${EDITOR:-vi}` env expansion), `multi-utility.layout`, and `adhoc-layout.layout` (members with inline `command=` instead of `.util` files). It covers `focus:` to pick which pane gets focus on borrow, `anchor=host` versus `anchor=<member>` for nesting, `size` as a percentage of the anchor, and `reuse=yes` for idempotent re-borrows. The chapter closes with layouts as version-controllable, shareable environments — a `.layout` in a repo is a reproducible workstation anyone on the team can borrow.

---

*Everything else in the book is usable today: start at the
[introduction](README.md), or read the [outline](outline.md) for the shape of
the whole tour.*
