"""World sweep item 5 (docs/art_review/2026-11-06_varredura.md): Frostfen Reach's snow, grass and
mud still met in long straight lines (the mud's top edge ran the whole width on one row). The
borders between them now follow 2D noise: they wander 2-3 tiles, snow lingers in patches on the
grass, the grass runs in tongues into the mud, and mud puddles sit in the low grass.

Only snow, grass, mud and road cells are rewritten (all walkable, so no collision changes); the road
wanders a tile up and down but stays one connected strip; trees, reeds, ice, water and rocks stay where they are; the snow never comes down to the
road and the mud never comes up to it. Lone cells are folded into their neighbours.

  python tools/art/frostfen_edges.py
  godot --headless --path . --script res://tools/resave_maps.gd -- frostfen_reach
"""
import json
import math
from collections import Counter

PATH = "resources/maps/frostfen_reach.json"
SOFT = set("n,.m")
Y0, Y1 = 16, 29


def h01(x, y, s):
    v = (x * 374761393 + y * 668265263 + s * 2246822519) & 0xFFFFFFFF
    v = ((v ^ (v >> 13)) * 1274126177) & 0xFFFFFFFF
    return ((v ^ (v >> 16)) & 0xFFFF) / 65536.0


def noise(x, y, s, cell):
    fx, fy = x / cell, y / cell
    i, j = int(math.floor(fx)), int(math.floor(fy))
    tx, ty = fx - i, fy - j
    tx, ty = tx * tx * (3 - 2 * tx), ty * ty * (3 - 2 * ty)
    a, b, c, d = h01(i, j, s), h01(i + 1, j, s), h01(i, j + 1, s), h01(i + 1, j + 1, s)
    return (a + (b - a) * tx) * (1 - ty) + (c + (d - c) * tx) * ty


m = json.load(open(PATH, encoding="utf-8"))
g = [list(r) for r in m["rows"]]
H, W = len(g), len(g[0])
walk_before = sum(1 for r in g for c in r if c in SOFT | {":"})
# the road wanders a tile up or down (smoothly, one row at a time, so it stays one connected
# strip); its ends at the portals stay put
offs = {}
prev = 0
for x in range(2, W - 2):
    want = round(1.4 * (noise(x, 0, 23, 5) - 0.5) * 2)
    if x <= 6 or x >= W - 8:
        want = 0
    prev = max(prev - 1, min(prev + 1, want))
    offs[x] = prev
for x in range(2, W - 2):
    road = [y for y in range(20, 28) if g[y][x] == ":"]
    if not road or offs[x] == 0:
        continue
    for y in road:
        g[y][x] = ","
    for y in road:
        ny = y + offs[x]
        if g[ny][x] in SOFT:
            g[ny][x] = ":"
for x in range(2, W - 2):
    road = [y for y in range(20, 28) if g[y][x] == ":"]
    road_top = min(road) if road else 23
    road_bot = max(road) if road else 24
    snow_end = 20 + 2.2 * (noise(x, 0, 3, 6) - 0.5) * 2 + 1.1 * (noise(x, 0, 5, 2) - 0.5) * 2
    mud_top = 27 + 1.9 * (noise(x, 0, 7, 5) - 0.5) * 2 + 1.1 * (noise(x, 0, 9, 2) - 0.5) * 2
    snow_end = min(snow_end, road_top - 1.0)
    mud_top = max(mud_top, road_bot + 2.0)
    for y in range(Y0, Y1 + 1):
        if g[y][x] not in SOFT:
            continue
        yy = y + (noise(x, y, 11, 2.5) - 0.5) * 3.0                  # the border wanders in 2D
        if yy < snow_end:
            ch = "n"
        elif yy >= mud_top:
            ch = "m"
        else:
            ch = "." if noise(x, y, 13, 4) > 0.68 else ","
            if y < road_top and yy < snow_end + 2.2 and noise(x, y, 17, 2.5) > 0.66:
                ch = "n"                                                # snow lingering on the grass
            if y > road_bot and yy > mud_top - 2.2 and noise(x, y, 19, 2.5) > 0.64:
                ch = "m"                                                # puddles in the low grass
        if y >= road_top and y <= road_bot and ch == "n":
            ch = ","
        g[y][x] = ch
# fold lone cells (and two-cell slivers) into what surrounds them
for _ in range(2):
    for y in range(Y0, Y1 + 1):
        for x in range(2, W - 2):
            c = g[y][x]
            if c not in SOFT:
                continue
            ns = [g[y + dy][x + dx] for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))]
            same = sum(1 for n in ns if n == c or (c in ",." and n in ",."))
            if same <= 1:
                soft = [n for n in ns if n in SOFT]
                if soft:
                    g[y][x] = Counter(soft).most_common(1)[0][0]
assert sum(1 for r in g for c in r if c in SOFT | {":"}) == walk_before
m["rows"] = ["".join(r) for r in g]
json.dump(m, open(PATH, "w", encoding="utf-8", newline="\n"), ensure_ascii=False, indent="\t")
print("frostfen_reach: rows %d-%d rewritten" % (Y0, Y1))
