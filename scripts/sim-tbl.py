#!/usr/bin/env python3
# scripts/sim-tbl.py — faithfully simulate nroff tbl column wrapping for the
# tum-config table, at a given 4th-column width (nroff wraps a lw(Nn) column at
# ~N chars; the user's paste confirms 17.5n -> ~17-char wrap). Prints before/after.
import textwrap

rows = [
    ("popup",            "on",            "honored", "Whether the command / bindings menus open as a tmux popup."),
    ("popup-size",       "80x60",         "honored", "Popup geometry WxH. Override per call via --popup-size, the TUM_POPUP_SIZE env var, or this config key."),
    ("picker",           "tpick on PATH", "honored", "The picker binary used for choosers. Defaults to tpick; tum auto-defaults to tpick on PATH when unset, so installing tpick gives popups with zero config."),
    ("default-position", "right",         "no-op",   "Documented (would set the default create side); not yet read by the runtime."),
    ("hidden-session",   "tum-hidden",    "honored", "The stash session name. Read by tum_hidden_session; change it to keep parked utilities in a differently-named lot."),
]
W = [17.5, 13.0, 8.1, 32.6]  # the FIXED spec

def render(col4w):
    c1,c2,c3 = 17,15,9
    out = []
    for k,d,s,desc in rows:
        wrapped = textwrap.wrap(desc, int(col4w)) or [""]
        first = wrapped[0]
        out.append(f"{k:<{c1}} {d:<{c2}} {s:<{c3}} {first}")
        for extra in wrapped[1:]:
            out.append(" "*c1 + " "*c2 + " "*c3 + " " + extra)
    return "\n".join(out)

print("="*90)
print("BEFORE (old spec: lw(17.5n) for ALL columns — what you pasted):")
print("="*90)
print(render(17))
print()
print("="*90)
print("AFTER (fixed spec: lw(16.3n) lw(13.0n) lw(8.1n) lw(32.6n)):")
print("="*90)
print(render(32))
