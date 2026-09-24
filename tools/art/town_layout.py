"""Town layout pass (2026-09): three-tile city ramparts (battlement / walkway / inner wall)
with corner and gate towers reached by stairs, a fountain block, a sewer grate, house roofs,
and the Hollowmere sewers map. Interior coordinates (NPCs, depots, dummies, temple) are
unchanged. Safe to rerun: every step overwrites the same cells.

    PYTHONUTF8=1 python tools/art/town_layout.py
"""
import json

TOWN = "resources/maps/town.json"
SEWERS = "resources/maps/hollowmere_sewers.json"

m = json.load(open(TOWN, encoding="utf-8"))
g = [list(r) for r in m["rows"]]
W, H = m["width"], m["height"]


def put(x, y, ch):
    if 0 <= x < W and 0 <= y < H:
        g[y][x] = ch


def rect(x0, y0, x1, y1, ch):
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            put(x, y, ch)


# ---- ramparts: inner wall (existing '#'), walkway 'k' and battlement 'B' outside it
for x in range(6, 58):
    put(x, 4, "B"); put(x, 5, "k")          # north
    put(x, 38, "k"); put(x, 39, "B")        # south
for y in range(4, 40):
    put(6, y, "B"); put(7, y, "k")          # west
    put(56, y, "k"); put(57, y, "B")        # east
for (x, y) in ((6, 4), (57, 4), (6, 39), (57, 39)):
    put(x, y, "B")

# ---- corner towers: 3x3 platforms bulging outward, ringed by battlements
rect(3, 1, 8, 1, "B"); rect(3, 1, 3, 6, "B")          # NW ring
rect(55, 1, 60, 1, "B"); rect(60, 1, 60, 6, "B")      # NE ring
rect(3, 41, 8, 41, "B"); rect(3, 37, 3, 41, "B")      # SW ring
rect(55, 41, 60, 41, "B"); rect(60, 37, 60, 41, "B")  # SE ring
rect(4, 2, 7, 5, "k"); rect(56, 2, 59, 5, "k"); rect(4, 38, 7, 40, "k"); rect(56, 38, 59, 40, "k")
for (x, y) in ((8, 6), (55, 6), (8, 37), (55, 37)):
    put(x, y, "#")

# ---- east gate (road y 20..22) with gate towers north/south of it
rect(55, 20, 59, 22, ":")
rect(56, 16, 58, 18, "k"); rect(59, 15, 59, 19, "B"); rect(56, 19, 59, 19, "B")
rect(56, 24, 58, 26, "k"); rect(59, 23, 59, 27, "B"); rect(56, 23, 59, 23, "B")
put(55, 18, "H"); put(55, 24, "H")                     # stairs up from inside the town

# ---- south gate (road x 30..32) with gate towers west/east of it
rect(30, 37, 32, 41, ":")
rect(26, 38, 28, 40, "k"); rect(29, 38, 29, 41, "B"); rect(25, 41, 29, 41, "B")
rect(34, 38, 36, 40, "k"); rect(33, 38, 33, 41, "B"); rect(33, 41, 37, 41, "B")
put(27, 37, "H"); put(35, 37, "H")
put(31, 41, ">")                                        # south portal stays on the road

# ---- seal every tower edge that touches open ground (no walking off the walls)
for (x, y) in ((8, 2), (8, 3), (3, 6), (4, 6), (5, 6),            # NW
               (55, 2), (55, 3), (58, 6), (59, 6), (60, 6),       # NE
               (3, 37), (4, 37), (5, 37), (8, 40),                # SW
               (58, 37), (59, 37), (60, 37), (55, 40),            # SE
               (58, 15), (58, 27),                                # east gate towers
               (25, 40), (37, 40)):                               # south gate towers
    put(x, y, "B")

# ---- extra stairs on the west wall, close to the temple
put(8, 19, "H")

# ---- fountain: 5x4 block (collision 'o'), art drawn by the decor layer
rect(29, 24, 31, 25, "_")                               # old water
rect(28, 23, 32, 26, "o")

# ---- sewer grate in the south-west plaza
put(20, 34, "g")

# ---- landscaping: a planned, symmetric garden design (not random patches)
#   j = PZ lawn, y = flower bed, t = garden tree, % = hedge bush
keep = {tuple(n["pos"]) for n in m["npcs"]} | {tuple(o["pos"]) for o in m["objects"]} | {(20, 34)}

# stray old trees inside the walls are removed; every tree below is placed on purpose
for y in range(7, 37):
    for x in range(9, 55):
        if g[y][x] == "T":
            g[y][x] = "_"

def lawn(x0, y0, x1, y1, ch="j"):
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            if (g[y][x] == "_" or (ch == "y" and g[y][x] == "j")) and (x, y) not in keep:
                g[y][x] = ch

def plant(cells, ch):
    for (x, y) in cells:
        if g[y][x] in "_jy" and (x, y) not in keep:
            g[y][x] = ch

# 1) central plaza: octagonal lawn around the fountain, cut by a N-S and an E-W stone
#    path (cross), a flower ring hugging the fountain, 4 trees on the diagonals.
CX, CY = 30.0, 24.5
for y in range(18, 32):
    for x in range(22, 39):
        ax, ay = abs(x - CX), abs(y - CY)
        inside = ax <= 7.5 and ay <= 5.5 and ax / 7.5 + ay / 5.5 <= 1.45
        on_path = (29 <= x <= 31) or (24 <= y <= 25)
        if inside and not on_path and g[y][x] == "_" and (x, y) not in keep:
            ring = ax <= 3.5 and ay <= 3.0            # right next to the fountain
            g[y][x] = "y" if ring else "j"
plant([(25, 21), (35, 21), (25, 28), (35, 28)], "t")

# 2) flower beds flanking every door (mirror images)
lawn(13, 17, 15, 18, "y"); lawn(19, 17, 21, 18, "y")          # temple door (17,16)
lawn(27, 16, 28, 16, "y"); lawn(32, 16, 33, 16, "y")          # Brom's shop door (30,15)
lawn(39, 16, 40, 16, "y"); lawn(44, 16, 45, 16, "y")          # Hilda's forge door (42,15)
lawn(39, 32, 40, 32, "y"); lawn(44, 32, 45, 32, "y")          # depot hall door (42,31)

# 3) south avenue: evenly spaced trees on both sides of the gate road
for y in (33, 35):
    plant([(28, y), (34, y)], "t")

# 4) corner gardens: rectangular lawns with symmetric trees, flowers in the middle
lawn(10, 33, 17, 36)                                          # south-west (trainer area)
plant([(11, 34), (16, 34)], "t"); lawn(13, 34, 14, 35, "y")
lawn(49, 8, 53, 14)                                           # north-east (by the forge)
plant([(50, 9), (52, 9), (50, 13), (52, 13)], "t"); lawn(51, 11, 51, 11, "y"); plant([(51, 10), (51, 12)], "y")
lawn(46, 33, 53, 36)                                          # south-east
plant([(47, 34), (52, 34)], "t"); lawn(49, 34, 50, 35, "y")
# the fountain basin is solid; its 4 corners stay walkable (round basin). The pillar and
# jet rise over the path behind it, where characters can walk and be hidden.
# Only the FRONT of the basin is solid (rows 24-26). Row 23 lies under the far rim: it
# is walkable and the fountain (y-sorted by its base) is drawn over whoever stands there.
rect(28, 23, 32, 26, "o")
for (x, y) in ((28, 23), (29, 23), (30, 23), (31, 23), (32, 23), (28, 26), (32, 26)):
    g[y][x] = "y"

m["rows"] = ["".join(r) for r in g]
m["decor"] = [{"sprite": "fountain", "x": 28, "y": 23, "w": 5, "h": 4}]
m["roofs"] = [
    {"x": 12, "y": 9, "w": 11, "h": 7, "style": "slate"},    # temple
    {"x": 26, "y": 9, "w": 9, "h": 6, "style": "red"},       # Brom's shop
    {"x": 38, "y": 9, "w": 9, "h": 6, "style": "red"},       # Hilda's forge
    {"x": 38, "y": 24, "w": 10, "h": 7, "style": "thatch"},  # depot hall
]
tps = [t for t in m["teleports"] if t["to_map"] != "hollowmere_sewers"]
tps.append({"pos": [20, 34], "to_map": "hollowmere_sewers", "to_pos": [5, 4]})
m["teleports"] = tps
# ---- house doors: timber doorway frames in the front walls (temple, shop, forge, depot)
for (dx, dy) in ((17, 16), (30, 15), (42, 15), (42, 31)):
    put(dx, dy, "Q")

# ---- street props (terrain kit v2, D-038), placed in mirrored pairs on paved cells only:
#   I = lamppost, z = barrel, a = crate, G = well, h = woodpile
PROPS = [((27, 18), "I"), ((33, 18), "I"), ((27, 31), "I"), ((33, 31), "I"),   # plaza corners
         ((53, 19), "I"), ((53, 23), "I"),                                      # east gate
         ((29, 36), "I"), ((33, 36), "I"),                                      # south gate
         ((26, 16), "z"), ((34, 16), "z"),                                      # Brom's shop
         ((38, 16), "a"), ((46, 16), "a"),                                      # Hilda's forge
         ((37, 16), "h"), ((47, 16), "h"),                                      # firewood for the forge (D-039)
         ((17, 23), "G")]                                                       # well on the temple axis
for (x, y), ch in PROPS:
    if g[y][x] == "_" and (x, y) not in keep:
        g[y][x] = ch

m["rows"] = ["".join(r) for r in g]
json.dump(m, open(TOWN, "w", encoding="utf-8"), indent=2)

# ------------------------------------------------------------------ sewers
SW, SH = 44, 26
s = [["D"] * SW for _ in range(SH)]


def srect(x0, y0, x1, y1, ch):
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            if 0 <= x < SW and 0 <= y < SH:
                s[y][x] = ch


# main tunnels: walkways on both sides of a water channel
srect(2, 2, 41, 6, "u"); srect(2, 4, 41, 4, "v")          # north tunnel (channel in the middle)
srect(2, 18, 41, 22, "u"); srect(2, 20, 41, 20, "v")      # south tunnel
srect(2, 2, 6, 22, "u"); srect(4, 7, 4, 17, "v")          # west tunnel
srect(37, 2, 41, 22, "u"); srect(39, 7, 39, 17, "v")      # east tunnel
srect(18, 7, 24, 17, "u"); srect(21, 7, 21, 17, "v")      # middle tunnel
srect(10, 10, 32, 13, "u")                                 # cross gallery
# stepping stones / bridges over the channels
for (x, y) in ((8, 4), (20, 4), (30, 4), (12, 20), (26, 20), (36, 20)):
    s[y][x] = "b"
for (x, y) in ((4, 12), (39, 12), (21, 12)):
    s[y][x] = "b"
s[3][3] = "L"                                              # ladder back up (teleport)
json.dump({
    "id": "hollowmere_sewers", "name": "Hollowmere Sewers", "area_type": "cave",
    "width": SW, "height": SH, "spawn_point": [5, 4], "ambient": [0.5, 0.52, 0.47],
    "npcs": [], "objects": [],
    "teleports": [{"pos": [3, 3], "to_map": "town", "to_pos": [21, 34]}],
    "spawns": [
        {"id": "sw_rats_a", "monster": "rat", "center": [20, 3], "radius": 5, "count": 5, "respawn_seconds": 25},
        {"id": "sw_rats_b", "monster": "rat", "center": [21, 12], "radius": 4, "count": 4, "respawn_seconds": 25},
        {"id": "sw_rats_c", "monster": "rat", "center": [30, 21], "radius": 5, "count": 5, "respawn_seconds": 25},
        {"id": "sw_rats_d", "monster": "rat", "center": [39, 12], "radius": 4, "count": 3, "respawn_seconds": 25},
    ],
    "rows": ["".join(r) for r in s],
}, open(SEWERS, "w", encoding="utf-8"), indent=2)
print("town + sewers written")
for i, r in enumerate(m["rows"]):
    print("%2d %s" % (i, r))
