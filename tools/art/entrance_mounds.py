"""Cave and dungeon mouths as one drawn object (art round A24, 2026-10-25; critic: not rock
tiles in steps). Each mouth gets the `cave_mouth` decor (tools/art/cave_mouth_art.py, 80x64 on a
5x3 footprint) with the portal in its arch: footprint column 2, bottom row. Under the art a
tile is solid rock only where the drawing covers almost all of it; the old square block of rock
around the portal goes back to grass, and the cell in front of the arch is open ground.

The map's spawn point must still reach every exit afterwards.

  python tools/art/entrance_mounds.py      (after tools/art/bramble_roads.py for Bramble)
  godot --headless --path . --script res://tools/resave_maps.gd -- greenwood bramble_hills frostfen_reach sunscar_wastes
"""
import json
from collections import deque
from PIL import Image

TILES = {t["symbol"]: t for t in json.load(open("resources/data/tiles.json", encoding="utf-8"))["tiles"]}
N4 = ((1, 0), (-1, 0), (0, 1), (0, -1))
ART = Image.open("assets/objects/cave_mouth.png").convert("RGBA")      # 80x64: 16 px rise + 5x3 tiles
# map, portal, ground, cells that become road up to the front of the arch
MOUTHS = [("greenwood", (86, 31), ".", [(84, 32), (85, 32), (86, 32)]),
          ("bramble_hills", (80, 54), ".", [(79, 55), (80, 55)]),
          ("frostfen_reach", (50, 8), "n", []),                               # A28: the Rimefall Grotto
          ("bramble_hills", (88, 38), ".", []),                               # A29: the Goblin Warren
          ("sunscar_wastes", (10, 16), "s", [], "sand_mouth")]                # A29: the Sand Burrows, sandstone


def walkable(ch):
    return bool(TILES.get(ch, {}).get("walkable", False))


def reach(g, start):
    h, w = len(g), len(g[0])
    seen = {start}
    q = deque([start])
    while q:
        x, y = q.popleft()
        for dx, dy in N4:
            c = (x + dx, y + dy)
            if 0 <= c[0] < w and 0 <= c[1] < h and c not in seen and walkable(g[c[1]][c[0]]):
                seen.add(c)
                q.append(c)
    return seen


def coverage(col, row):
    """Share of opaque pixels of footprint tile (col, row) in the art (art row 16 = footprint top)."""
    n = 0
    for y in range(16 + row * 16, 32 + row * 16):
        for x in range(col * 16, col * 16 + 16):
            n += ART.getpixel((x, y))[3] > 0
    return n / 256.0


for mid, (px, py), ground, front, *art in MOUTHS:
    sprite = art[0] if art else "cave_mouth"                       # the sand mouth has the same shape
    path = "resources/maps/%s.json" % mid
    d = json.load(open(path, encoding="utf-8"))
    g = [list(r) for r in d["rows"]]
    before = reach(g, tuple(d["spawn_point"]))
    x0, y0 = px - 2, py - 2
    # the old square block of rock around the portal
    for y in range(py - 4, py + 6):
        for x in range(px - 5, px + 6):
            if 0 <= y < len(g) and 0 <= x < len(g[0]) and g[y][x] in "rOp":
                g[y][x] = ground
    for y in range(y0 - 2, y0 + 4):                # no tree or bush crossing the drawing
        for x in range(x0 - 1, x0 + 6):
            if g[y][x] in "TYN%E":
                g[y][x] = ground
    for row in range(3):
        for col in range(5):
            x, y = x0 + col, y0 + row
            if (x, y) == (px, py):
                continue
            g[y][x] = "r" if coverage(col, row) > 0.85 else ground
    for c in [(px, py + 1)]:                      # in front of the arch: open ground
        if not walkable(g[c[1]][c[0]]):
            g[c[1]][c[0]] = ground
    for x, y in front:                             # the road runs on up to the arch
        if g[y][x] in ".,:fs":
            g[y][x] = ":"
    d["decor"] = [e for e in d.get("decor", []) if not (e.get("sprite") == sprite and abs(e["x"] - x0) < 6 and abs(e["y"] - y0) < 6)]
    d["decor"].append({"sprite": sprite, "x": x0, "y": y0, "w": 5, "h": 3})
    after = reach(g, tuple(d["spawn_point"]))
    exits = [tuple(t["pos"]) for t in d["teleports"]]
    lost = [e for e in exits if e in before and e not in after]
    assert not lost, (mid, "exit cut off", lost)
    d["rows"] = ["".join(r) for r in g]
    json.dump(d, open(path, "w", encoding="utf-8", newline="\n"), ensure_ascii=False, indent="\t")
    print("%s: cave mouth at %s" % (mid, (px, py)))
    for y in range(y0 - 2, y0 + 6):
        print("   ", d["rows"][y][x0 - 4:x0 + 9])
