"""Mirefen Verge relayout (art round A22, 2026-10-24; critic's notes on round A21).

The builder's swamp was a grid of mud roads turning at right angles (T and L everywhere) and
rectangular pools. This pass, from the map as the builder left it:

  * removes the mud grid and draws ONE main road, two tiles wide, from the Wardens' village in
    the north to the drowned ruins in the south, bending in ramps (one tile every 3-4 rows), with
    two branches: east past the foot of the boardwalk to the Rootwood exit, west to the old
    portal among the rocks;
  * redraws each pool as an oval of open water in a ring of shallows, with a clump of reeds at
    one corner; bridges, spawn clutches and the spawns' centres are never covered;
  * keeps everything else: village, signs, NPC, exits, ruins, spawn clutches, quest spots.

Every place a player must reach (spawn point, exits, spawn centres, NPC, signs, quest spots)
is checked from the spawn point after the change.

Run from the project root (the source is the builder's map in git, not the current file):
  python tools/art/mirefen_layout.py
  godot --headless --path . --script res://tools/resave_maps.gd -- mirefen_verge
"""
import json
import math
import subprocess
from collections import deque

PATH = "resources/maps/mirefen_verge.json"
SOURCE_REV = "781ce5e2~1"                 # before any polish: the builder's grid
TILES = {t["symbol"]: t for t in json.load(open("resources/data/tiles.json", encoding="utf-8"))["tiles"]}
N4 = ((1, 0), (-1, 0), (0, 1), (0, -1))

src = subprocess.run(["git", "show", "%s:%s" % (SOURCE_REV, PATH)], capture_output=True, check=True).stdout
d = json.loads(src.decode("utf-8"))
current = json.load(open(PATH, encoding="utf-8"))
g = [list(r) for r in d["rows"]]
H, W = len(g), len(g[0])


def walkable(ch):
    return bool(TILES.get(ch, {}).get("walkable", False))


def at(x, y):
    return g[y][x] if 0 <= x < W and 0 <= y < H else None


# ---- what must not move ---------------------------------------------------------------------
keep = set()
def ring(p, r):
    for dy in range(-r, r + 1):
        for dx in range(-r, r + 1):
            keep.add((p[0] + dx, p[1] + dy))
for t in d["teleports"]:
    ring(t["pos"], 1)
for n in d["npcs"]:
    ring(n["pos"], 1)
for o in d["objects"]:
    ring(o["pos"], 1)
for p in [(39, 6), (42, 49)]:             # quest spots (quests.json)
    ring(p, 1)
FIXED = set("=b$()<*JzahrR") - {"R"}      # village, bridges, ruins, clutches, lamps, props, rocks
spawn_centres = [tuple(s["center"]) for s in d["spawns"]]
for c in spawn_centres:
    ring(c, 1)

targets = [tuple(d["spawn_point"])] + [tuple(t["pos"]) for t in d["teleports"]] + spawn_centres
targets += [(39, 6), (42, 49)] + [tuple(o["pos"]) for o in d["objects"]]


def reach():
    sx, sy = d["spawn_point"]
    seen = {(sx, sy)}
    q = deque([(sx, sy)])
    while q:
        x, y = q.popleft()
        for dx, dy in N4:
            c = (x + dx, y + dy)
            if c not in seen and at(*c) is not None and walkable(at(*c)):
                seen.add(c)
                q.append(c)
    return seen


before = reach()

# ---- 1. the mud grid goes ---------------------------------------------------------------------
gate = set()
for t in d["teleports"]:
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            gate.add((t["pos"][0] + dx, t["pos"][1] + dy))
for y in range(H):
    for x in range(W):
        if g[y][x] == "m" and (x, y) not in gate:     # mud -> marsh grass is always safe (both walkable)
            g[y][x] = "0"

# ---- 2. pools: ovals of water in a ring of shallows -------------------------------------------
def components(sym):
    seen, out = set(), []
    for y in range(H):
        for x in range(W):
            if g[y][x] != sym or (x, y) in seen:
                continue
            comp, q = [], deque([(x, y)])
            seen.add((x, y))
            while q:
                cx, cy = q.popleft()
                comp.append((cx, cy))
                for dx in (-2, -1, 0, 1, 2):           # pieces 2 tiles apart are one pool
                    for dy in (-2, -1, 0, 1, 2):
                        c = (cx + dx, cy + dy)
                        if c not in seen and at(*c) == sym:
                            seen.add(c)
                            q.append(c)
            out.append(comp)
    return out

pools = components("w")
for comp in pools:
    xs = [c[0] for c in comp]
    ys = [c[1] for c in comp]
    cx, cy = (min(xs) + max(xs)) / 2.0, (min(ys) + max(ys)) / 2.0
    rx, ry = max(1.5, (max(xs) - min(xs)) / 2.0 + 0.5), max(1.5, (max(ys) - min(ys)) / 2.0 + 0.5)
    # clear the old water and shallows around it
    for y in range(min(ys) - 2, max(ys) + 3):
        for x in range(min(xs) - 2, max(xs) + 3):
            if at(x, y) in ("w", "!") and (x, y) not in keep:
                g[y][x] = "0"
    shallow = []
    for y in range(int(cy - ry) - 2, int(cy + ry) + 3):
        for x in range(int(cx - rx) - 2, int(cx + rx) + 3):
            if at(x, y) is None or (x, y) in keep or g[y][x] in FIXED:
                continue
            r = math.hypot((x - cx) / rx, (y - cy) / ry)
            if r <= 1.0:
                g[y][x] = "w"
            elif r <= 1.0 + 1.3 / min(rx, ry) and g[y][x] in "0e/XEUMl":
                g[y][x] = "!"
                shallow.append((x, y, math.atan2(y - cy, x - cx)))
    # reeds: three shallows cells at the pool's north-west shoulder
    shallow.sort(key=lambda s: abs(s[2] - (-2.4)))
    for x, y, _ in shallow[:3]:
        g[y][x] = "R"

# ---- 3. the roads -----------------------------------------------------------------------------
PAINT = set("0e/XEUMl!")                  # what a road may be drawn over (all become walkable mud)
road = set()

def lay(points):
    """Two tiles wide everywhere: where the road shifts a column (or a row), that line also
    keeps the tiles of the old one, so a ramp is a soft overlapping step, never a 1-tile stair
    (critic, A22)."""
    for (x0, y0), (x1, y1) in zip(points, points[1:]):
        steps = max(abs(x1 - x0), abs(y1 - y0))
        vertical = abs(y1 - y0) >= abs(x1 - x0)
        prev = None
        for i in range(steps + 1):
            t = i / float(steps)
            x, y = int(math.floor(x0 + (x1 - x0) * t)), int(math.floor(y0 + (y1 - y0) * t))
            if vertical:
                cols = {x, x + 1}
                if prev is not None and prev[0] != x:
                    cols |= {prev[0], prev[0] + 1}
                for cx in cols:
                    road.add((cx, y))
            else:
                rows = {y, y + 1}
                if prev is not None and prev[1] != y:
                    rows |= {prev[1], prev[1] + 1}
                for cy in rows:
                    road.add((x, cy))
            prev = (x, y)

# the north gate's mud runs on into the village
lay([(38, 1), (38, 3)])
# main: the village gate south to the ruins, bending west of the toad pond and back
lay([(38, 9), (35, 14), (35, 19), (38, 25), (39, 31), (39, 40), (41, 48)])
# east: from the main road past the boardwalk's foot to the Rootwood exit
lay([(40, 30), (47, 33), (55, 34), (63, 33), (70, 30), (78, 28)])
# west: from the main road to the old portal among the rocks
lay([(35, 14), (27, 15), (18, 16), (10, 17), (7, 23), (6, 30), (8, 35), (13, 38), (13, 45)])
exact = {tuple(t["pos"]) for t in d["teleports"]} | {tuple(n["pos"]) for n in d["npcs"]} | {tuple(o["pos"]) for o in d["objects"]}
for (x, y) in road:                       # mud beside a sign or the NPC is fine; on top of them it is not
    if at(x, y) is not None and (x, y) not in exact and g[y][x] in PAINT:
        g[y][x] = "m"

# ---- 4. checks ----------------------------------------------------------------------------------
after = reach()
bad = [t for t in targets if t in before and t not in after and walkable(at(*t) or "#")]
solid_targets = [t for t in targets if not walkable(at(*t) or "#")]
for t in solid_targets:                    # a sign or a portal object: a neighbour must be reachable
    if t in before or any((t[0] + dx, t[1] + dy) in before for dx, dy in N4):
        assert any((t[0] + dx, t[1] + dy) in after for dx, dy in N4), ("cannot stand next to", t)
assert not bad, ("unreachable", bad)
for c in spawn_centres:
    assert walkable(at(*c)), ("spawn centre covered", c)

d["rows"] = ["".join(r) for r in g]
current["rows"] = d["rows"]
json.dump(current, open(PATH, "w", encoding="utf-8", newline="\n"), ensure_ascii=False, indent="\t")
print("mirefen_verge: %d pools redrawn, %d road cells, reachable %d (was %d)" % (len(pools), len(road), len(after), len(before)))
