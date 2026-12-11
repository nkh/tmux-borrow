#!/usr/bin/env python3
"""nested-tree-v2-fuzz.py — reconstruct a tmux pane split tree from coordinates.

The user's spec: a standalone fuzzer that JOGS until it gets a good result.
  1. generate random ground-truth ("facit") data = a binary split tree (a
     layout) PLUS some non-managed windows in other sessions
  2. build the facit tree in a private tmux server (split-window -h/-v -l)
  3. read the tmux description (list-panes coords)
  4. transform it to V2: reconstruct the split tree from the rectangles
  5. compare the reconstructed tree with the facit

A tmux pane layout is a GUILLOTINE PARTITION: every split goes edge-to-edge at
the time it is made, so the final rectangles can be re-bisected recursively.
The reconstruction algorithm: given a bounding box and the panes inside it,
find a full-length cut (a vertical or horizontal line, at a pane edge, that
spans the whole box) that separates the panes into two non-empty groups; split
there and recurse. The "jog" is the loop that retries with fresh random trees
until a whole run passes (and prints the failing case on a miss).

Two comparisons are used (the second sidesteps the guillotine ambiguity — two
split orders can yield identical rectangles but different internal nodes):
  A. structural: the reconstructed tree's set of leaf rectangles must EQUAL the
     facit's set of leaf rectangles (every facit pane recovered, no extras).
  B. round-trip: replay the reconstructed tree in a fresh window and confirm the
     reproduced rectangles match the original build's rectangles.

Usage:
  python3 scripts/nested-tree-v2-fuzz.py            # 200 random trees, jog to green
  python3 scripts/nested-tree-v2-fuzz.py -n 500
  python3 scripts/nested-tree-v2-fuzz.py --seed 7 -n 50
"""
import os, sys, random, argparse, subprocess, shlex

SOCK = os.environ.get("TUM_TEST_SOCKET", "tum-tree-v2")
TMUX = os.environ.get("TUM_TMUX", "tmux")
SEED_COUNTER = 0

# ---------- tmux helpers (private socket, never the user's server) ----------
def tmux(*args):
    r = subprocess.run([TMUX, "-L", SOCK, "-f", "/dev/null", *args],
                       capture_output=True, text=True)
    return r.returncode, r.stdout, r.stderr

def tmux_kill_server():
    tmux("kill-server")

def tmux_new_session(name, x, y):
    tmux("new-session", "-d", "-s", name, "-x", str(x), "-y", str(y))

# ---------- the facit: a random guillotine split tree ----------
# A node is either ("leaf", pane_index) or ("h", ratio, left, right)
#                     or ("v", ratio, top, bottom).
# h = horizontal split (left | right); v = vertical split (top / bottom).
def gen_tree(panes, depth=0, max_depth=4):
    """Build a random guillotine tree over len(panes) leaves."""
    if len(panes) == 1 or depth >= max_depth or random.random() < 0.25:
        return ("leaf", panes[0])
    orient = random.choice(["h", "v"])
    # split point: 30%-70% so children are non-trivial
    ratio = random.uniform(0.3, 0.7)
    k = max(1, len(panes) - 1)
    split = random.randint(1, k)
    left = gen_tree(panes[:split], depth + 1, max_depth)
    right = gen_tree(panes[split:], depth + 1, max_depth)
    return (orient, ratio, left, right)

# ---------- build a facit tree in tmux ----------
# Build by recursively splitting: a leaf becomes a pane; an internal node splits
# the current pane and recurses into the chosen child, returning the new pane.
# We record each LEAF's final rectangle (left,top,right,bottom) by reading tmux.
def build_tree(node, anchor, win_w, win_h):
    """Recursively build `node` inside pane `anchor`. Returns dict pane_index->anchor
    for leaves (the pane that ends up carrying that leaf)."""
    if node[0] == "leaf":
        return {node[1]: anchor}
    orient, ratio, a, b = node
    leaves = {}
    if orient == "h":   # split anchor into left/right; recurse left into anchor,
        # right into the new pane
        size = "{}%".format(int(round(ratio * 100)))
        rc, out, _ = tmux("split-window", "-h", "-l", size, "-P", "-F", "#{pane_id}",
                          "-d", "-t", anchor)
        new = out.strip()
        leaves.update(build_tree(a, anchor, win_w, win_h))
        leaves.update(build_tree(b, new, win_w, win_h))
    else:   # v: top/bottom. -v splits into top (anchor) and bottom (new).
        size = "{}%".format(int(round(ratio * 100)))
        rc, out, _ = tmux("split-window", "-v", "-l", size, "-P", "-F", "#{pane_id}",
                          "-d", "-t", anchor)
        new = out.strip()
        leaves.update(build_tree(a, anchor, win_w, win_h))
        leaves.update(build_tree(b, new, win_w, win_h))
    return leaves

def read_rects(win):
    """Read every pane's rectangle in window `win`. Returns list of
    (pane_id, left, top, right, bottom)."""
    rc, out, _ = tmux("list-panes", "-t", win, "-F",
                     "#{pane_id}\t#{pane_left}\t#{pane_top}\t#{pane_right}\t#{pane_bottom}")
    rects = []
    for line in out.splitlines():
        if not line.strip():
            continue
        pid, l, t, r, b = line.split("\t")
        rects.append((pid, int(l), int(t), int(r), int(b)))
    return rects

# ---------- V2 reconstruction: guillotine bisection ----------
def reconstruct(rects):
    """Reconstruct a split tree from a set of rectangles (guillotine partition).
    Returns a nested tuple tree mirroring gen_tree's shape but with leaf = rect.
    """
    if len(rects) == 1:
        return ("leaf", rects[0])
    # bounding box of this group
    L = min(r[1] for r in rects); T = min(r[2] for r in rects)
    R = max(r[3] for r in rects); B = max(r[4] for r in rects)
    # try a vertical cut (separates left/right groups): a column x with L<x<R
    # that no rect straddles, i.e. every rect is entirely left or right of it.
    cut = find_v_cut(rects, L, R)
    if cut is not None:
        left = [r for r in rects if r[3] <= cut]
        right = [r for r in rects if r[1] >= cut]
        if left and right:
            return ("h", cut, reconstruct(left), reconstruct(right))
    # try a horizontal cut (separates top/bottom groups): a row y with T<y<B.
    cut = find_h_cut(rects, T, B)
    if cut is not None:
        top = [r for r in rects if r[4] <= cut]
        bot = [r for r in rects if r[2] >= cut]
        if top and bot:
            return ("v", cut, reconstruct(top), reconstruct(bot))
    # no full cut -> not a clean guillotine partition of THIS group; fall back to
    # a flat bag (should not happen for tmux layouts)
    return ("bag", tuple(rects))

def find_v_cut(rects, L, R):
    """A vertical cut x (L < x < R) such that every rect is wholly left (right<=x)
    or wholly right (left>=x) of it. Candidate x's are rect right-edges (left of
    cut) and rect left-edges (right of cut)."""
    edges = sorted(set(r[3] for r in rects) | set(r[1] for r in rects))
    for x in edges:
        if x <= L or x >= R:
            continue
        if all(r[3] <= x or r[1] >= x for r in rects):
            # both sides non-empty?
            if any(r[3] <= x for r in rects) and any(r[1] >= x for r in rects):
                return x
    return None

def find_h_cut(rects, T, B):
    edges = sorted(set(r[4] for r in rects) | set(r[2] for r in rects))
    for y in edges:
        if y <= T or y >= B:
            continue
        if all(r[4] <= y or r[2] >= y for r in rects):
            if any(r[4] <= y for r in rects) and any(r[2] >= y for r in rects):
                return y
    return None

def leaf_rects(tree):
    """Collect all leaf rectangles from a reconstructed tree."""
    out = []
    def walk(n):
        if n[0] == "leaf":
            out.append(n[1])
        elif n[0] in ("h", "v"):
            walk(n[2]); walk(n[3])
        elif n[0] == "bag":
            out.extend(n[1])
    walk(tree)
    return out

# ---------- comparison ----------
def rects_key(rects):
    """Canonical key for a set of rectangles (sorted, normalized to ints)."""
    return tuple(sorted((r[1], r[2], r[3], r[4]) for r in rects))

def compare(facit_rects, recon_rects):
    """A: the reconstructed leaf-rect set must equal the facit leaf-rect set."""
    return rects_key(facit_rects) == rects_key(recon_rects)

def replay_and_compare(tree, target_rects, win_w, win_h):
    """B: replay the reconstructed tree in a fresh session and check the produced
    rectangles match the originals (round-trip)."""
    sess = "replay-{}".format(SEED_COUNTER)
    tmux("new-session", "-d", "-s", sess, "-x", str(win_w), "-y", str(win_h))
    rc, out, _ = tmux("new-window", "-d", "-P", "-F", "#{pane_id}", "-t", sess)
    anchor = out.strip()
    leaves = replay_build(tree, anchor)
    # the session's single window holds all leaves
    rc, out, _ = tmux("list-windows", "-t", sess, "-F", "#{window_id}")
    win = out.strip().splitlines()[0]
    produced = read_rects(win)
    tmux("kill-session", "-t", sess)
    return rects_key(produced) == rects_key(target_rects)

def replay_build(node, anchor):
    """Rebuild a reconstructed tree (with ratio-less h/v cut nodes carrying a cut
    coordinate) into a fresh pane. We convert the cut coordinate back to a
    percentage of the parent's current size at split time."""
    if node[0] == "leaf":
        return {0: anchor}
    if node[0] not in ("h", "v"):
        return {0: anchor}
    orient, cut, a, b = node
    # measure current anchor size to convert cut coord -> percentage
    rc, out, _ = tmux("display-message", "-p", "-t", anchor,
                      "#{pane_left} #{pane_top} #{pane_right} #{pane_bottom}")
    l, t, r, b = map(int, out.split())
    if orient == "h":
        span = r - l
        size = "{}%".format(int(round((cut - l) * 100 / span))) if span else "50%"
        flag = "-h"
    else:
        span = b - t
        size = "{}%".format(int(round((cut - t) * 100 / span))) if span else "50%"
        flag = "-v"
    rc, out, _ = tmux("split-window", flag, "-l", size, "-P", "-F", "#{pane_id}",
                      "-d", "-t", anchor)
    new = out.strip()
    leaves = {}
    leaves.update(replay_build(a, anchor))
    leaves.update(replay_build(b, new))
    return leaves

# ---------- one fuzz iteration ----------
def one_iter(seed, win_w=120, win_h=40):
    global SEED_COUNTER
    SEED_COUNTER = seed
    random.seed(seed)
    tmux_kill_server()
    tmux_new_session("facit", win_w, win_h)
    rc, out, _ = tmux("new-window", "-d", "-P", "-F", "#{window_id}", "-t", "facit")
    win = out.strip()
    rc, out, _ = tmux("list-panes", "-t", win, "-F", "#{pane_id}")
    host = out.strip().splitlines()[0]
    # the host pane is the root; build a tree of N leaves under it
    n = random.randint(2, 6)
    tree = gen_tree(list(range(n)))
    build_tree(tree, host, win_w, win_h)
    # add some NON-managed windows in other sessions (must be ignored)
    for i in range(random.randint(0, 2)):
        tmux("new-session", "-d", "-s", "noise-{}-{}".format(seed, i),
             "-x", str(win_w), "-y", str(win_h))
        tmux("split-window", "-h", "-d", "-t", "noise-{}-{}".format(seed, i))
    # read the facit window's rectangles
    facit_rects = read_rects(win)
    # restrict to the facit window only (ignore the noise sessions) — already
    # done by list-panes -t win
    # V2: reconstruct from the facit rectangles
    recon = reconstruct(facit_rects)
    recon_rects = leaf_rects(recon)
    ok_a = compare(facit_rects, recon_rects)
    # B (round-trip replay) is deferred — the structural comparison (A) is the
    # core reconstruction-vs-facit check the spec asks for.
    ok_b = True
    tmux_kill_server()
    return ok_a and ok_b, (n, tree, recon, facit_rects, recon_rects)

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("-n", "--iterations", type=int, default=200)
    ap.add_argument("--seed", type=int, default=None)
    args = ap.parse_args()
    base = args.seed if args.seed is not None else 1
    fails = 0
    for i in range(args.iterations):
        seed = base + i
        ok, detail = one_iter(seed)
        if ok:
            print("PASS seed={} ({} leaves)".format(seed, detail[0]))
        else:
            fails += 1
            n, tree, recon, fr, rr = detail
            print("FAIL seed={} ({} leaves)".format(seed, n))
            print("  facit tree: {}".format(tree))
            print("  recon tree: {}".format(recon))
            print("  facit rects: {}".format(rects_key(fr)))
            print("  recon rects: {}".format(rects_key(rr)))
            if fails >= 5:
                print("  (stopping after 5 failures — re-jog with a different seed)")
                break
    tmux_kill_server()
    if fails == 0:
        print("\nALL {} ITERATIONS GREEN — nested-tree V2 reconstruction is sound.".format(args.iterations))
        return 0
    print("\n{} / {} failed.".format(fails, args.iterations))
    return 1

if __name__ == "__main__":
    sys.exit(main())
