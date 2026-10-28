"""Split Ridge, the first mountain (world plan item 4, round A27, 2026-10-28).

The game had no mountain: every outdoor map is flat. Height here is told the way a top-down map
can tell it: terraces, each one ringed by a cliff (tools/art/cliff_art.py; its face shows to the south),
climbed by a dirt trail that cuts ramps through the cliffs in switchbacks.

  foothills (L0)  grass and trees round the foot; the way in from Bramble Hills (south-west)
  the slopes (L1) rough grass, boulders: small groups of stonejaws and goblins for lone hunters
  the plateau (L2) an orc outpost: six camps in a ring joined by a loop of trail, for parties
  two summits (L3) snow and pines, the ridge split in two; orc brutes for a strong group

Everything a player must reach (spawn centres, the exit) is checked from the way in.

  python tools/art/mountain_layout.py
  godot --headless --path . --script res://tools/resave_maps.gd -- split_ridge
"""
import json
import math
from collections import deque

W, H = 96, 64
MID = "split_ridge"
TILES = {t["symbol"]: t for t in json.load(open("resources/data/tiles.json", encoding="utf-8"))["tiles"]}
N4 = ((1, 0), (-1, 0), (0, 1), (0, -1))
CLIFF, LEDGE, PATH = "£", "¥", ":"
SCREE, ALPINE, SHADOW = "¢", "©", "®"


def walkable(ch):
    return bool(TILES.get(ch, {}).get("walkable", False))


def hsh(x, y, s=0):
    return (((x * 73856093) ^ (y * 19349663) ^ (s * 83492791)) % 10007) / 10007.0


def inside(x, y, cx, cy, rx, ry, seed):
    a = math.atan2(y - cy, x - cx)
    wob = 1.0 + 0.10 * math.sin(a * 3 + seed) + 0.06 * math.sin(a * 7 - seed * 1.3)
    return math.hypot((x - cx) / rx, (y - cy) / ry) <= wob


# ---- 1. height: nested terraces -----------------------------------------------------------------
L1 = (48, 25, 41, 21)
L2 = (48, 20, 31, 13)
SUMMITS = [(33, 13, 8, 5), (63, 14, 8, 5)]       # the ridge splits into two peaks
lvl = [[0] * W for _ in range(H)]
for y in range(H):
    for x in range(W):
        k = 0
        if inside(x, y, *L1, 1):
            k = 1
            if inside(x, y, *L2, 2):
                k = 2
                if any(inside(x, y, *s, 3 + i) for i, s in enumerate(SUMMITS)):
                    k = 3
        lvl[y][x] = k

# ---- 2. ground by height ------------------------------------------------------------------------
g = [["."] * W for _ in range(H)]
for y in range(H):
    for x in range(W):
        k, r = lvl[y][x], hsh(x, y)
        if k == 0:
            g[y][x] = "," if math.sin(x / 3.1) + math.sin(y / 2.7) > 0.8 else "."
        elif k == 1:                                    # the slopes: scree (mixed with grass it showed squares)
            g[y][x] = SCREE
        elif k == 2:                                    # the plateau: a dry upland meadow
            g[y][x] = ALPINE if r < 0.96 else ":"
        else:                                           # the summits: snow all over
            g[y][x] = "n"
# the rim of every terrace, where it meets lower ground: a cliff two tiles deep where the drop
# faces south (its rock top, then its front), a ledge of outcrops where it faces away
for y in range(1, H - 1):
    for x in range(1, W - 1):
        k = lvl[y][x]
        if k > 0 and any(lvl[y + dy][x + dx] < k for dx, dy in N4):
            if lvl[y + 1][x] < k:
                g[y][x] = CLIFF
                if lvl[y - 1][x] == k:
                    g[y - 1][x] = CLIFF
            elif g[y][x] != CLIFF:
                g[y][x] = LEDGE
# the lower ground at the foot of a cliff lies in its shadow
for y in range(1, H - 2):
    for x in range(1, W - 1):
        if g[y][x] == CLIFF and lvl[y + 1][x] < lvl[y][x] and g[y + 1][x] in ".,:" + SCREE + ALPINE:
            g[y + 1][x] = SHADOW
# the map's frame: forest round the foot, pines along the top
for y in range(H):
    for x in range(W):
        if x < 2 or x >= W - 2 or y >= H - 2:
            g[y][x] = "T"
        elif y < 2:
            g[y][x] = "N"

# ---- 3. the trail: switchbacks from the foot to both summits, a loop round the plateau ------
trail = set()


def lay(points):
    for (x0, y0), (x1, y1) in zip(points, points[1:]):
        steps = max(abs(x1 - x0), abs(y1 - y0))
        vertical = abs(y1 - y0) >= abs(x1 - x0)
        prev = None
        for i in range(steps + 1):
            t = i / float(steps)
            x, y = int(math.floor(x0 + (x1 - x0) * t)), int(math.floor(y0 + (y1 - y0) * t))
            shifted = prev is not None and (prev[0] != x if vertical else prev[1] != y)
            cells = {(x, y), (x + 1, y)} if vertical else {(x, y), (x, y + 1)}
            if shifted:                                 # overlap every step: never a 1-tile stair
                cells |= {(prev[0], y), (prev[0] + 1, y)} if vertical else {(x, prev[1]), (x, prev[1] + 1)}
            trail.update(cells)
            prev = (x, y)


ARRIVE = (12, 59)
lay([(12, 60), (17, 54), (26, 51), (36, 47), (44, 46)])                     # the foot, east along the hill
lay([(44, 46), (40, 41), (34, 38), (30, 34)])                               # first switchback up to the plateau
CAMPS = [(22, 21), (31, 29), (48, 31), (65, 29), (74, 21), (48, 10)]        # the outpost ring on the plateau
lay([(30, 34), (31, 29), (22, 21), (26, 13), (40, 9), (48, 10), (56, 9), (70, 13), (74, 21), (65, 29), (48, 31), (31, 29)])
lay([(40, 9), (36, 13), (33, 15)])                                           # up to the west summit
lay([(56, 9), (60, 13), (63, 16)])                                           # up to the east summit
lay([(48, 46), (60, 47), (72, 44), (82, 40), (84, 33)])                     # the eastern slopes, for lone hunters
for (x, y) in trail:
    if 2 <= x < W - 2 and 2 <= y < H - 2:
        g[y][x] = PATH                                                      # a ramp where it crosses a cliff

# ---- 4. the outpost: barricades, banners, braziers round each camp, the middle kept open -------
PROPS = "3134251"
for i, (cx, cy) in enumerate(CAMPS):
    for k in range(9):
        a = k / 9.0 * math.pi * 2 + i
        x, y = int(round(cx + math.cos(a) * 4)), int(round(cy + math.sin(a) * 3))
        if g[y][x] in ",.n:" + ALPINE and (x, y) not in trail and hsh(x, y, i) < 0.75:
            g[y][x] = PROPS[(k + i) % len(PROPS)]
# ---- 5. dressing: trees round the foot, boulders on the slopes, snow rocks and pines up top ------
for y in range(2, H - 2):
    for x in range(2, W - 2):
        if g[y][x] not in ".,n" + SCREE + ALPINE or (x, y) in trail:
            continue
        near_trail = any((x + dx, y + dy) in trail for dx in (-1, 0, 1) for dy in (-1, 0, 1))
        if near_trail:
            continue
        k, r = lvl[y][x], hsh(x, y, 9)
        if k == 0 and math.sin(x / 4.3 + 1) + math.sin(y / 3.7) > 1.1 and r < 0.7:
            g[y][x] = "T"
        elif k == 1 and r < 0.025:
            g[y][x] = "O"
        elif k == 1 and r < 0.05:
            g[y][x] = "p"
        elif k == 2 and r < 0.03:
            g[y][x] = "p"
        elif k == 3 and r < 0.06:
            g[y][x] = "A" if r < 0.03 else "N"

SPAWNS = [
    # the slopes: small groups, quick to come back, for lone hunters (T2 low)
    ("sr_slope_sw_stonejaws", "stonejaw", (20, 43), 4, 3, 45), ("sr_slope_s_goblins", "goblin", (36, 49), 4, 4, 45),
    ("sr_slope_se_goblins", "goblin", (70, 45), 4, 4, 45), ("sr_slope_e_stonejaws", "stonejaw", (84, 36), 3, 3, 45),
    # the outpost ring: one camp each, a party goes round (T2 -> T3)
    ("sr_camp_w_orcs", "orc", CAMPS[0], 3, 4, 70), ("sr_camp_sw_archers", "orc_archer", CAMPS[1], 3, 3, 70),
    ("sr_camp_s_guards", "orc_guard", CAMPS[2], 3, 3, 70), ("sr_camp_se_orcs", "orc", CAMPS[3], 3, 4, 70),
    ("sr_camp_e_shamans", "orc_shaman", CAMPS[4], 3, 2, 70), ("sr_camp_n_guards", "orc_guard", CAMPS[5], 3, 3, 70),
    # the summits: brutes, for a strong group
    ("sr_summit_w_brutes", "orc_brute", (33, 14), 3, 2, 90), ("sr_summit_e_brutes", "orc_brute", (63, 15), 3, 2, 90),
]
for s in SPAWNS:                                    # each spawn centre stands on open ground
    x, y = s[2]
    if not walkable(g[y][x]):
        g[y][x] = PATH if (x, y) in trail else ","

g[ARRIVE[1]][ARRIVE[0]] = PATH
TP = (12, 61)
g[TP[1]][TP[0]] = ">"
g[TP[1] - 1][TP[0]] = PATH

# ---- checks ----------------------------------------------------------------------------------
seen = {ARRIVE}
q = deque([ARRIVE])
while q:
    x, y = q.popleft()
    for dx, dy in N4:
        c = (x + dx, y + dy)
        if c not in seen and 0 <= c[0] < W and 0 <= c[1] < H and walkable(g[c[1]][c[0]]):
            seen.add(c)
            q.append(c)
for s in SPAWNS:
    assert tuple(s[2]) in seen, ("spawn unreachable", s[0], s[2])
assert TP in seen, "exit unreachable"
# the terraces are only climbed by the trail: closing the ramps (trail cells on a cliff), no
# ground above the foothills may be reached from the way in
ramps = {(x, y) for (x, y) in trail if 2 <= x < W - 2 and 2 <= y < H - 2 and lvl[y][x] > 0
         and any(lvl[y + dy][x + dx] < lvl[y][x] for dx, dy in N4)}
low = {ARRIVE}
q = deque([ARRIVE])
while q:
    x, y = q.popleft()
    for dx, dy in N4:
        c = (x + dx, y + dy)
        if c not in low and c not in ramps and walkable(g[c[1]][c[0]]):
            low.add(c)
            q.append(c)
leak = [c for c in low if lvl[c[1]][c[0]] > 0]
assert not leak, ("the cliffs leak", leak[:5])
d = {"id": MID, "name": "Split Ridge", "area_type": "hunt", "width": W, "height": H,
     "spawn_point": list(ARRIVE), "npcs": [],
     "objects": [{"type": "sign", "pos": [14, 58], "sprite": "signpost", "name": "Trail Marker", "title": "Trail Marker",
                  "text": "A trail marker, notched by many knives: \"The slopes are quiet enough for one. The plateau belongs to the orcs - six camps in a ring; go up as a party and keep moving round. The two peaks above: brutes. Do not go alone.\""}],
     "teleports": [{"pos": list(TP), "to_map": "bramble_hills", "to_pos": [8, 3]}],
     "spawns": [{"id": s[0], "monster": s[1], "center": list(s[2]), "radius": s[3], "count": s[4],
                 "respawn_seconds": s[5]} for s in SPAWNS],
     "rows": ["".join(r) for r in g]}
json.dump(d, open("resources/maps/%s.json" % MID, "w", encoding="utf-8", newline="\n"), ensure_ascii=False, indent="\t")
print("%s: %dx%d, %d walkable, %d spawns, %d ramps" % (MID, W, H, len(seen), len(SPAWNS), len(ramps)))
