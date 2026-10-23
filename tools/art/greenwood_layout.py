"""Greenwood relayout (art review 2026-10-22, item 11).

The old map was the builder's even scatter: one tree in fourteen everywhere, a straight
one-tile road and dark grass sprinkled like salt. This pass keeps everything that matters to
play (border, river and bridges, portals, the ranger, the signposts and props by the road,
every spawn circle, the two quest spots, the cells tests stand on) and redraws the rest:

  * groves of 6-30 trees with fern and bush edges and leaf litter under them,
  * open clearings with flower meadows,
  * dark grass in soft patches instead of single pixels,
  * a two-tile dirt road that bends between the portals and the bridge,
  * a pond with reeds west of the river and a smaller one in the south-east.

Run from the project root, then resave and import:
  python tools/art/greenwood_layout.py
  godot --headless --path . --script res://tools/resave_maps.gd -- greenwood
"""
import json
import math
import random
from collections import deque

PATH = "resources/maps/greenwood.json"
FREE = set(".,fTE%e")          # cells this pass may redraw
SOLID = set("TE%~VRrUlphJSM")  # what stops a walker here

d = json.load(open(PATH, encoding="utf-8"))
W, H = d["width"], d["height"]
g = [list(r) for r in d["rows"]]
rnd = random.Random(2610)
orig = [r[:] for r in g]

# --- cells that must stay open grass ----------------------------------------------------------
keep = set()

def keep_disc(cx, cy, r):
    for y in range(cy - r, cy + r + 1):
        for x in range(cx - r, cx + r + 1):
            if (x - cx) ** 2 + (y - cy) ** 2 <= r * r + r:
                keep.add((x, y))

for s in d["spawns"]:
    keep_disc(s["center"][0], s["center"][1], int(s["radius"]) + 2)
keep_disc(32, 10, 4)                      # the silent hollow (echoes_of_corruption)
keep_disc(66, 36, 3)                      # the shimmering seam (first_threads)
for n in d["npcs"]:
    keep_disc(n["pos"][0], n["pos"][1], 2)
frozen = set()                            # arrival strip: tests walk, fight and aim past its trees here
for x in range(2, 24):
    for y in range(27, 36):
        keep.add((x, y))
        frozen.add((x, y))
for p in [(10, 10), (10, 12), (11, 12), (30, 30), (51, 34), (60, 10), (61, 9), (61, 10), (62, 9),
          (62, 10), (64, 9), (70, 9), (84, 31), (90, 31), (90, 60)]:
    keep_disc(p[0], p[1], 1)

def free(x, y):
    return 2 <= x < W - 2 and 2 <= y < H - 2 and g[y][x] in FREE

# --- 1. clear the scatter, soft grass patches ----------------------------------------------------
WAVES = [(math.cos(a), math.sin(a), rnd.uniform(2.4, 4.2), rnd.uniform(0, 6.3))
         for a in (rnd.uniform(0, math.pi) for _ in range(6))]

def noise(x, y, seed, scale):
    # sines at six random angles: soft, irregular patches with no grid in them
    return sum(math.sin((x * cx + y * cy) / (s * scale / 3.1) + ph + seed)
               for cx, cy, s, ph in WAVES) / 3.0

for y in range(H):
    for x in range(W):
        if free(x, y):
            n = noise(x, y, 1.7, 3.1) + rnd.uniform(-0.12, 0.12)
            g[y][x] = "," if n > 0.32 else "."

# --- 2. the road: two tiles wide, bending, meeting the bridge and the portals ---------------------
road = set()

def road_y(x):
    if x <= 22:
        return 31.0
    if x < 58:                            # west half: north bend then back to the bridge
        t = (x - 22) / 36.0
        return 31.0 - 2.2 * math.sin(t * math.pi) + 0.6 * math.sin(t * math.pi * 3)
    if x <= 60:
        return 31.0
    t = (x - 60) / 25.0                   # east half: a southern bend to the cave rocks
    return 31.0 + 1.8 * math.sin(min(t, 1.0) * math.pi)

PROPS = set("hUlp")
for x in range(3, 86):
    yc = road_y(x)
    rows = {int(math.floor(yc)), int(math.floor(yc)) + 1}
    for nx in (x - 1, x + 1):             # where the road steps, this column spans both: a bevel, not a stair
        ny = int(math.floor(road_y(nx)))
        rows |= {ny, ny + 1} if abs(ny - int(math.floor(yc))) == 1 else set()
    for y in sorted(rows):
        if g[y][x] in PROPS and x not in (57, 61):     # a stump or log in the way: to the verge
            yr = int(math.floor(yc))
            for ny in (yr - 1, yr + 2, yr - 2, yr + 3):
                if free(x, ny) and g[ny][x] in ".,":
                    g[ny][x] = g[y][x]
                    g[y][x] = "."
                    break
        if g[y][x] in FREE or g[y][x] == ":":
            g[y][x] = ":"
            road.add((x, y))
# the old straight line becomes grass where the new road left it
for x in range(3, 86):
    if g[31][x] == ":" and (x, 31) not in road:
        g[31][x] = "."
# the portals sit on the road
for x in (2, 86):
    road.add((x, 31))
for (x, y) in road:
    for dy in (-1, 0, 1, 2):
        keep.add((x, y + dy))

# --- 3. ponds ----------------------------------------------------------------------------------
def pond(cx, cy, rx, ry, seed):
    cells = []
    for y in range(cy - ry - 2, cy + ry + 3):
        for x in range(cx - rx - 2, cx + rx + 3):
            a = math.atan2(y - cy, x - cx)
            wob = 1.0 + 0.18 * math.sin(a * 3 + seed) + 0.1 * math.sin(a * 5 - seed)
            r = math.hypot((x - cx) / rx, (y - cy) / ry)
            if r <= wob and free(x, y) and (x, y) not in keep:
                cells.append((x, y, r / wob))
    water = {(x, y) for x, y, k in cells}
    for _ in range(3):                    # smooth the shore: no one-tile spikes, no one-tile bays
        n4 = lambda c: sum((c[0] + dx, c[1] + dy) in water for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)))
        water = {c for c in water if n4(c) >= 2}
        water |= {(x, y) for x, y, k in cells if (x, y) not in water and n4((x, y)) >= 4}
    corner = lambda c: ((c[0] - 1, c[1]) not in water or (c[0] + 1, c[1]) not in water) and         ((c[0], c[1] - 1) not in water or (c[0], c[1] + 1) not in water)
    water -= {c for c in water if corner(c)}    # round the corners off: a pond, not a pool
    for _ in range(3):
        water = {c for c in water if n4(c) >= 2}
    cells = [(x, y, k) for x, y, k in cells if (x, y) in water]
    for x, y, k in cells:
        g[y][x] = "~"                     # shallow pond: the river's deep tile reads as a purple block here
    for x, y, k in cells:                  # reeds on a few shore cells
        if 0.82 < k <= 1.0 and rnd.random() < 0.35:
            g[y][x] = "R"

pond(29, 41, 4, 3, 0.8)
pond(87, 55, 3, 2, 2.3)

# --- 4. groves ---------------------------------------------------------------------------------
groves = [  # centre, radius x, radius y
    (8, 6, 4, 2), (24, 6, 3, 2), (48, 5, 4, 2), (52, 16, 3, 3), (25, 15, 3, 2),
    (7, 23, 3, 3), (44, 24, 3, 3), (6, 40, 2, 3), (36, 44, 3, 2), (8, 56, 4, 3),
    (30, 57, 5, 2), (50, 41, 3, 3), (51, 58, 3, 2), (70, 4, 4, 2), (88, 8, 3, 4),
    (84, 22, 3, 3), (66, 26, 3, 2), (88, 41, 3, 3), (66, 56, 4, 3), (80, 58, 3, 2),
    (64, 47, 2, 2), (40, 36, 2, 2), (73, 36, 2, 2),
]
for gi, (cx, cy, rx, ry) in enumerate(groves):
    for y in range(cy - ry - 2, cy + ry + 3):
        for x in range(cx - rx - 2, cx + rx + 3):
            if not free(x, y) or (x, y) in keep:
                continue
            a = math.atan2(y - cy, x - cx)
            wob = 1.0 + 0.22 * math.sin(a * 3 + gi) + 0.12 * math.sin(a * 7 - gi * 1.3)
            r = math.hypot((x - cx) / (rx + 0.5), (y - cy) / (ry + 0.5)) / wob
            if r <= 1.0:
                g[y][x] = "T"
            elif r <= 1.35:
                roll = rnd.random()
                g[y][x] = "E" if roll < 0.10 else "%" if roll < 0.16 else "e" if roll < 0.62 else g[y][x]
# a few lone trees in the open, away from the hunting circles
for _ in range(40):
    x, y = rnd.randrange(3, W - 3), rnd.randrange(3, H - 3)
    if free(x, y) and (x, y) not in keep and g[y][x] in ".,":
        g[y][x] = "T" if rnd.random() < 0.7 else "%"

# --- 5. flower meadows in the clearings ------------------------------------------------------------
meadows = [(16, 12, 3), (38, 18, 3), (12, 38, 2), (24, 50, 3), (46, 56, 2), (72, 10, 3),
           (80, 28, 2), (70, 50, 3), (86, 48, 2), (56, 24, 2), (34, 34, 2)]
for cx, cy, r in meadows:
    for y in range(cy - r, cy + r + 1):
        for x in range(cx - r, cx + r + 1):
            if free(x, y) and g[y][x] in ".," and (x - cx) ** 2 + (y - cy) ** 2 <= r * r:
                if rnd.random() < 0.55:
                    g[y][x] = "f"
# wild flowers, sparse
for y in range(H):
    for x in range(W):
        if free(x, y) and g[y][x] in ".," and rnd.random() < 0.012:
            g[y][x] = "f"

# the arrival strip as it was, plus the road's second lane
for (x, y) in frozen:
    if (x, y) not in road:
        g[y][x] = orig[y][x]

# --- 6. checks: every place still reachable ------------------------------------------------------
def walk_from(grid, sx, sy):
    seen = {(sx, sy)}
    q = deque([(sx, sy)])
    while q:
        x, y = q.popleft()
        for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
            if 0 <= nx < W and 0 <= ny < H and (nx, ny) not in seen and grid[ny][nx] not in SOLID:
                seen.add((nx, ny))
                q.append((nx, ny))
    return seen

before = walk_from(orig, *d["spawn_point"])
reach = walk_from(g, *d["spawn_point"])
targets = [tuple(s["center"]) for s in d["spawns"]] + [tuple(t["pos"]) for t in d["teleports"]]
targets += [(32, 10), (66, 36)] + [tuple(n["pos"]) for n in d["npcs"]]
bad = [t for t in targets if t not in reach and g[t[1]][t[0]] not in SOLID]
blocked = [t for t in targets if g[t[1]][t[0]] in SOLID and t not in [tuple(n["pos"]) for n in d["npcs"]]]
assert not bad and not blocked, ("unreachable", bad, blocked)
for s in d["spawns"]:
    cx, cy, r = s["center"][0], s["center"][1], int(s["radius"])
    box = [(x, y) for y in range(cy - r, cy + r + 1) for x in range(cx - r, cx + r + 1)]
    now, was = sum(1 for c in box if c in reach), sum(1 for c in box if c in before)
    assert now >= was * 0.95, (s["id"], now, was)     # hunting room kept

d["rows"] = ["".join(r) for r in g]
trees = sum(r.count("T") for r in d["rows"])
json.dump(d, open(PATH, "w", encoding="utf-8", newline="\n"), ensure_ascii=False, indent="\t")
print("greenwood: %d trees, %d road cells, reachable %d" % (trees, len(road), len(reach)))
