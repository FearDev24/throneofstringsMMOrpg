"""Builds resources/maps/kit_showcase.json: a reference map that shows every biome of the
reusable tile kit side by side (reach it with the admin command `/tp kit_showcase`).
Forest NW, swamp NE, beach/desert SW, snow SE, plains in the middle, dirt roads joining them.

    PYTHONUTF8=1 python tools/art/kit_showcase.py
"""
import json, math

W, H = 56, 40
g = [["." for _ in range(W)] for _ in range(H)]


def h01(x, y, s=0):
    v = (x * 374761393 + y * 668265263 + s * 2246822519) & 0xFFFFFFFF
    v = ((v ^ (v >> 13)) * 1274126177) & 0xFFFFFFFF
    return ((v ^ (v >> 16)) & 0xFFFF) / 65536.0


def blob(cx, cy, rx, ry, ch, seed, only=None):
    for y in range(H):
        for x in range(W):
            a = math.atan2(y - cy, x - cx)
            wob = 1.0 + 0.16 * math.sin(a * 3 + seed) + 0.08 * math.sin(a * 5 + seed * 2)
            if math.hypot((x - cx) / rx, (y - cy) / ry) <= wob and (only is None or g[y][x] in only):
                g[y][x] = ch


def scatter(ch, on, density, seed, avoid_road=True):
    for y in range(1, H - 1):
        for x in range(1, W - 1):
            if g[y][x] in on and h01(x, y, seed) < density:
                g[y][x] = ch


# biome grounds
blob(13, 10, 12, 9, "e", 1)                          # forest floor (NW)
blob(43, 10, 12, 9, "m", 2)                          # swamp mud (NE)
blob(43, 10, 6, 4, "w", 3, only="m")                 # swamp pond
blob(13, 30, 12, 9, "s", 4)                          # sand (SW)
blob(6, 34, 7, 5, "~", 5, only="s.")                 # sea corner (beach shore)
blob(43, 30, 12, 9, "n", 6)                          # snow (SE)
blob(45, 31, 5, 3, "i", 7, only="n")                 # frozen lake
blob(28, 20, 6, 4, "f", 8, only=".")                 # flower meadow (centre)

# decor, placed on purpose per biome
scatter("T", "e", 0.10, 11)                          # forest trees
scatter("M", "e", 0.03, 12)                          # mushrooms
scatter("R", "m", 0.07, 13)                          # reeds around the swamp
scatter("X", "m", 0.03, 14)                          # dead trees
scatter("P", "s", 0.05, 15)                          # palms on the beach
scatter("Z", "s", 0.025, 16)                         # cacti
scatter("N", "n", 0.08, 17)                          # snowy pines
scatter("O", "n.", 0.012, 18)                        # boulders
scatter("%", ".", 0.02, 19)                          # bushes on the plains

# dirt roads: a cross through the centre (placed last so they stay clear)
for x in range(2, W - 2):
    for y in (19, 20):
        g[y][x] = ":"
for y in range(2, H - 2):
    for x in (27, 28):
        g[y][x] = ":"

# terrain kit v2 (D-038): deep water inside the sea, wood and stone in the forest and
# on the plains, and a small planned camp in the NE plains quadrant (well in the middle,
# crates and barrels mirrored around it, a fence line, lampposts and signposts at the
# road crossing).
blob(4, 36, 4, 3, "V", 21, only="~")
for (x, y) in ((3, 37), (4, 37), (5, 37), (2, 36), (3, 36), (4, 36), (5, 36), (6, 36), (3, 35), (4, 35), (5, 35)):
    if g[y][x] in "~V":
        g[y][x] = "V"
scatter("U", "e", 0.02, 22)                          # stumps in the forest
scatter("l", "e", 0.012, 23)                         # fallen logs
scatter("p", ".n", 0.012, 24)                        # small rocks on the plains and snow
for (x, y, ch) in ((26, 18, "J"), (29, 21, "J"),     # signposts on opposite corners
                   (26, 21, "I"), (29, 18, "I")):    # lampposts on the other two
    g[y][x] = ch
CX, CY = 38, 23                                      # camp centre (east plains)
for dx in range(-4, 5):
    for dy in range(-2, 3):
        g[CY + dy][CX + dx] = "."
g[CY][CX] = "G"
for dx in (-2, 2):
    g[CY - 1][CX + dx] = "a"
    g[CY + 1][CX + dx] = "z"
for dx in range(-4, 5):
    g[CY + 3][CX + dx] = "F"
g[CY - 2][CX - 4] = "I"; g[CY - 2][CX + 4] = "I"

# terrain kit v3 (D-039): snow-capped rocks instead of grass boulders on the snowfield, ferns
# on the forest floor, and firewood mirrored on both sides of the camp well.
for y in range(H):
    for x in range(W):
        if g[y][x] == "O" and sum(g[y + dy][x + dx] in "nNiA" for dx in (-1, 0, 1) for dy in (-1, 0, 1)) >= 4:
            g[y][x] = "A"
scatter("A", "n", 0.01, 26)                          # a few more on the snow
scatter("E", "e", 0.03, 25)                          # ferns in the forest
g[CY][CX - 4] = "h"; g[CY][CX + 4] = "h"

# map border: trees
for x in range(W):
    g[0][x] = g[H - 1][x] = "T"
for y in range(H):
    g[y][0] = g[y][W - 1] = "T"

json.dump({"id": "kit_showcase", "name": "Tile Kit Showcase", "area_type": "hunt", "width": W, "height": H,
           "spawn_point": [28, 21], "npcs": [], "objects": [], "teleports": [], "spawns": [],
           "rows": ["".join(r) for r in g]},
          open("resources/maps/kit_showcase.json", "w", encoding="utf-8"), indent=2)
print("kit_showcase written")
for r in g:
    print("".join(r))
