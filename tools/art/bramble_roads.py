"""Bramble Hills roads (art round A24, 2026-10-25).

The builder's trails were one tile wide with a notch every few tiles. They are redrawn as
two-tile dirt roads that bend in overlapping ramps (as in the Greenwood and the Mirefen), on the
same routes: the town portal south to the crossroads, the east-west road, the west branch to
the Orc Fortress gate, the east branch to the Ashen Dungeon mouth, and now on to the west exit
(Frostfen). Exits, the fortress and its signs are never painted over; reach is checked.

  python tools/art/bramble_roads.py
  godot --headless --path . --script res://tools/resave_maps.gd -- bramble_hills
"""
import json
import math
from collections import deque

PATH = "resources/maps/bramble_hills.json"
TILES = {t["symbol"]: t for t in json.load(open("resources/data/tiles.json", encoding="utf-8"))["tiles"]}
N4 = ((1, 0), (-1, 0), (0, 1), (0, -1))
PAINT = set(".,sfe%:OprT")                # grounds and loose props a road may cover

d = json.load(open(PATH, encoding="utf-8"))
g = [list(r) for r in d["rows"]]
H, W = len(g), len(g[0])


def walkable(ch):
    return bool(TILES.get(ch, {}).get("walkable", False))


def reach():
    sx, sy = d["spawn_point"]
    seen = {(sx, sy)}
    q = deque([(sx, sy)])
    while q:
        x, y = q.popleft()
        for dx, dy in N4:
            c = (x + dx, y + dy)
            if 0 <= c[0] < W and 0 <= c[1] < H and c not in seen and walkable(g[c[1]][c[0]]):
                seen.add(c)
                q.append(c)
    return seen


exact = {tuple(t["pos"]) for t in d["teleports"]} | {tuple(o["pos"]) for o in d["objects"]}
before = reach()

# the old one-tile trails go back to grass
for y in range(H):
    for x in range(W):
        if g[y][x] == ":":
            g[y][x] = "."

road = set()


def lay(points):
    """Two tiles wide. On a gentle bend two neighbouring 2-tile lines already share a tile, so
    nothing is added (extra tiles there stuck out as stubs, critic A24); only where the road
    shifts again within 2 steps (a steep stretch) does the line keep the old tiles too."""
    for (x0, y0), (x1, y1) in zip(points, points[1:]):
        steps = max(abs(x1 - x0), abs(y1 - y0))
        vertical = abs(y1 - y0) >= abs(x1 - x0)
        prev, since = None, 99
        for i in range(steps + 1):
            t = i / float(steps)
            x, y = int(math.floor(x0 + (x1 - x0) * t)), int(math.floor(y0 + (y1 - y0) * t))
            shifted = prev is not None and (prev[0] != x if vertical else prev[1] != y)
            if vertical:
                cells = {(x, y), (x + 1, y)}
                if shifted and since < 3:
                    cells |= {(prev[0], y), (prev[0] + 1, y)}
            else:
                cells = {(x, y), (x, y + 1)}
                if shifted and since < 3:
                    cells |= {(x, prev[1]), (x, prev[1] + 1)}
            since = 0 if shifted else since + 1
            road.update(cells)
            prev = (x, y)


# the town portal south, swinging past the north-east clearing's west side
lay([(48, 3), (51, 9), (57, 14), (60, 20), (55, 25), (50, 28), (48, 30)])
# the long road, west exit to the east branch: up past the north-west clearing's foot, down past
# the middle clearing's top
lay([(3, 30), (12, 31), (20, 28), (31, 26), (42, 28), (49, 30), (55, 34), (60, 38), (68, 35), (80, 31)])
# to the fortress gate, along the south-west clearing's west side
lay([(19, 30), (21, 37), (19, 44), (17, 50), (14, 54), (10, 55)])
# around to the Ashen Dungeon mouth, which faces south
lay([(80, 31), (82, 38), (79, 45), (75, 49), (75, 56), (79, 56)])

for (x, y) in road:
    if 0 <= x < W and 0 <= y < H and (x, y) not in exact and g[y][x] in PAINT:
        g[y][x] = ":"

after = reach()
targets = [tuple(t["pos"]) for t in d["teleports"]] + [tuple(s["center"]) for s in d["spawns"]]
lost = [t for t in targets if t in before and t not in after]
assert not lost, ("unreachable", lost)
d["rows"] = ["".join(r) for r in g]
json.dump(d, open(PATH, "w", encoding="utf-8", newline="\n"), ensure_ascii=False, indent="\t")
print("bramble_hills: %d road cells, reachable %d (was %d)" % (len(road), len(after), len(before)))
