"""Mountains: Split Ridge (world plan item 4, round A27), Wyrm's Spine (item 6, round A28) and the
High Mesas (item 8, round A29).

The game had no mountain: every outdoor map is flat. Height here is told the way a top-down map
can tell it: terraces, each one ringed by a cliff (tools/art/cliff_art.py; its face shows to the south),
climbed by a dirt trail that cuts ramps through the cliffs in switchbacks.

  foothills (L0)  grass and trees round the foot; the way in from Bramble Hills (south-west)
  the slopes (L1) rough grass, boulders: small groups of stonejaws and goblins for lone hunters
  the plateau (L2) an orc outpost: six camps in a ring joined by a loop of trail, for parties
  two summits (L3) snow and pines, the ridge split in two; orc brutes for a strong group

The Wyrm's Spine (A28) is the same build in snow: pine forest at the foot, open rocky snow on
the narrow slopes (rimewisps, for one), a glacier plateau (glacier brutes in camps, for a party)
and one long ridge on top, the spine, where a crack in the ice runs down towards the Wyrm.

The High Mesas (A29) are the same build in the desert, but split: a terrace level may be a list of
separate ellipses, so the sand floor holds five mesas of red sandstone, each climbed by its own cut
stair, small plateaus for lone hunters; the largest has a second tier on top.

Everything a player must reach (spawn centres, the exit) is checked from the way in, and no
terrace may be climbed except by the trail's ramps.

  python tools/art/mountain_layout.py [ids...]
  godot --headless --path . --script res://tools/resave_maps.gd -- split_ridge wyrm_spine high_mesas
"""
import json
import math
import sys
from collections import deque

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


def within(x, y, shapes, seed):
    """One ellipse, or (A29) a list of separate ones."""
    if not isinstance(shapes[0], (list, tuple)):
        return inside(x, y, *shapes, seed)
    return any(inside(x, y, *s, seed + 10 * i) for i, s in enumerate(shapes))


def levels(P):
    """Height: nested terraces (0 the foot ... 3 a summit), one number per cell."""
    W, H = P["w"], P["h"]
    L1, L2, SUMMITS = P["L1"], P["L2"], P["summits"]
    lvl = [[0] * W for _ in range(H)]
    for y in range(H):
        for x in range(W):
            k = 0
            if within(x, y, L1, 1):
                k = 1
                if L2 and within(x, y, L2, 2):
                    k = 2
                    if any(inside(x, y, *s, 3 + i) for i, s in enumerate(SUMMITS)):
                        k = 3
            lvl[y][x] = k
    return lvl


def is_drop_rock(c):
    """Cliffs, their fronts, ledges, the mesas' rims, plain rock: what a drop is made of."""
    t = TILES.get(c, {})
    i = t.get("id", "")
    return bool(t.get("autoface")) or i.endswith("_drop") or i.endswith("ledge") or i.startswith("mesa_rim")


def settle_rock(lvl, rows):
    """D-122 review: rock belongs to the terrace it holds up, so a rock cell takes the level of
    the highest open ground next to it (the ellipses' wobble left some cliff and ledge cells one
    level below the ground on top of them, and their shadow and rim came out the wrong way)."""
    H, W = len(lvl), len(lvl[0])
    out = [r[:] for r in lvl]
    changed = True
    while changed:
        changed = False
        for y in range(H):
            for x in range(W):
                if not is_drop_rock(rows[y][x]):
                    continue
                best = out[y][x]
                for dx, dy in N4:
                    nx, ny = x + dx, y + dy
                    if 0 <= nx < W and 0 <= ny < H and walkable(rows[ny][nx]) and not is_drop_rock(rows[ny][nx]):
                        best = max(best, out[ny][nx])
                if best != out[y][x]:
                    out[y][x] = best
                    changed = True
    return out


def heights_rows(lvl, rows=None):
    """D-122: the map's "heights" rows (the client draws the terraces' depth from them)."""
    if rows is not None:
        lvl = settle_rock(lvl, rows)
    return ["".join(str(k) for k in row) for row in lvl]


DROPS = {"£": "Ë", "°": "Ì", "¼": "Í", "Ã": "Î"}         # D-122: each cliff family's upper face tile


def add_drops(g):
    """D-122: a cliff front two tiles tall. The cliff-top cell right above a front (a cliff cell
    with lower open ground below it) shows the face's upper half; both stay walls, so nothing
    walkable changes. Returns how many cells changed."""
    H, W = len(g), len(g[0])
    n = 0
    for y in range(1, H - 1):
        for x in range(W):
            c = g[y][x]
            if c in DROPS and walkable(g[y + 1][x]) and g[y - 1][x] == c:
                g[y - 1][x] = DROPS[c]
                n += 1
    return n


def inject_drops(MID):
    """D-122: the two-tile cliff fronts, into a map already built."""
    path = "resources/maps/%s.json" % MID
    d = json.load(open(path, encoding="utf-8"))
    g = [list(r) for r in d["rows"]]
    before = [r[:] for r in g]
    n = add_drops(g)
    for y in range(len(g)):
        for x in range(len(g[0])):
            assert walkable(g[y][x]) == walkable(before[y][x]), (MID, "walkability changed", x, y)
    d["rows"] = ["".join(r) for r in g]
    json.dump(d, open(path, "w", encoding="utf-8", newline="\n"), ensure_ascii=False, indent="\t")
    print("%s: %d cliff tops became upper faces" % (MID, n))


def inject_heights(MID, P):
    """D-122: only the heights, into a map already built (its rows untouched)."""
    path = "resources/maps/%s.json" % MID
    d = json.load(open(path, encoding="utf-8"))
    lvl = levels(P)
    assert len(lvl) == d["height"] and len(lvl[0]) == d["width"], MID
    d["heights"] = heights_rows(lvl, d["rows"])
    json.dump(d, open(path, "w", encoding="utf-8", newline="\n"), ensure_ascii=False, indent="\t")
    print("%s: heights written (%d levels)" % (MID, max(max(r) for r in lvl) + 1))


def build(MID, P):
    W, H = P["w"], P["h"]
    PATH = P.get("path", ":")
    RIMS = P.get("rims")                                # A29: a rim tile per side the drop faces, not a ledge
    # ---- 1. height: nested terraces -----------------------------------------------------------------
    lvl = levels(P)

    # ---- 2. ground by height ------------------------------------------------------------------------
    g = [["."] * W for _ in range(H)]
    for y in range(H):
        for x in range(W):
            g[y][x] = P["ground"](lvl[y][x], x, y, hsh(x, y))
    # the rim of every terrace, where it meets lower ground: a cliff two tiles deep where the drop
    # faces south (its rock top, then its front), a ledge of outcrops where it faces away
    CLIFF, LEDGE = P.get("cliff", "£"), P.get("ledge", "¥")
    for y in range(1, H - 1):
        for x in range(1, W - 1):
            k = lvl[y][x]
            if k > 0 and any(lvl[y + dy][x + dx] < k for dx, dy in N4):
                if lvl[y + 1][x] < k:
                    g[y][x] = CLIFF
                    if lvl[y - 1][x] == k:
                        g[y - 1][x] = CLIFF
                elif g[y][x] != CLIFF:
                    if RIMS:
                        side = "n" if lvl[y - 1][x] < k else "e" if lvl[y][x + 1] < k else "w"
                        g[y][x] = RIMS[side]
                    else:
                        g[y][x] = LEDGE
    # the lower ground at the foot of a cliff lies in its shadow (the shadow tile is grass)
    shadow, under = P.get("shadow") or (None, "")
    for y in range(1, H - 2 if shadow else 1):
        for x in range(1, W - 1):
            if g[y][x] == CLIFF and lvl[y + 1][x] < lvl[y][x] and g[y + 1][x] in under:
                g[y + 1][x] = shadow
    # the map's frame: forest round the foot, pines along the top
    for y in range(H):
        for x in range(W):
            if x < 2 or x >= W - 2 or y >= H - 2:
                g[y][x] = P["frame"][0]
            elif y < 2:
                g[y][x] = P["frame"][1]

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


    ARRIVE, CAMPS = P["arrive"], P["camps"]
    for points in P["trails"]:
        lay(points)
    for (x, y) in trail:
        if 2 <= x < W - 2 and 2 <= y < H - 2:
            ramp = g[y][x] in (CLIFF, LEDGE) + tuple((RIMS or {}).values())  # cut through the rock
            g[y][x] = P.get("ramp", PATH) if ramp else PATH                     # a ramp where it crosses a cliff

    # ---- 4. the outpost: barricades, banners, braziers round each camp, the middle kept open -------
    PROPS = P.get("props", "")
    for i, (cx, cy) in enumerate(CAMPS if PROPS else []):
        for k in range(9):
            a = k / 9.0 * math.pi * 2 + i
            x, y = int(round(cx + math.cos(a) * 4)), int(round(cy + math.sin(a) * 3))
            if g[y][x] in ",.n:" + ALPINE and (x, y) not in trail and hsh(x, y, i) < 0.75:
                g[y][x] = PROPS[(k + i) % len(PROPS)]
    # ---- 5. dressing: trees round the foot, boulders on the slopes, snow rocks and pines up top ------
    for y in range(2, H - 2):
        for x in range(2, W - 2):
            if g[y][x] not in P.get("dressable", ".,ni¶" + SCREE + ALPINE) or (x, y) in trail:
                continue
            near_trail = any((x + dx, y + dy) in trail for dx in (-1, 0, 1) for dy in (-1, 0, 1))
            if near_trail:
                continue
            c = P["dress"](lvl[y][x], hsh(x, y, 9), x, y)
            if c:
                g[y][x] = c

    SPAWNS = P["spawns"]
    for s in SPAWNS:                                    # each spawn centre stands on open ground
        x, y = s[2]
        if not walkable(g[y][x]):
            g[y][x] = PATH if (x, y) in trail else P["open"]

    for o in P["objects"]:                          # a sign stands on open ground
        x, y = o["pos"]
        if not walkable(g[y][x]):
            g[y][x] = P["open"]
    g[ARRIVE[1]][ARRIVE[0]] = PATH
    TP = P["tp"]
    g[TP[1]][TP[0]] = ">"
    g[TP[1] - 1][TP[0]] = PATH
    add_drops(g)                                        # D-122: cliff fronts two tiles tall
    for d in P.get("decor", []):                        # D-120: a cave mouth: rock under its footprint, the portal at its foot
        for yy in range(d["y"], d["y"] + d["h"]):
            for xx in range(d["x"], d["x"] + d["w"]):
                g[yy][xx] = "r"
    for (ex, ey) in P.get("exits", []):                 # D-119: more portals (a top edge one opens below)
        g[ey][ex] = ">"
        g[ey + 1][ex] = PATH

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
    for e in P.get("exits", []):
        assert tuple(e) in seen, ("exit unreachable", e)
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
    d = {"id": MID, "name": P["name"], "area_type": "hunt", "width": W, "height": H,
         "spawn_point": list(ARRIVE), "npcs": [], "objects": P["objects"], "teleports": P["teleports"],
         "spawns": [{"id": s[0], "monster": s[1], "center": list(s[2]), "radius": s[3], "count": s[4],
                     "respawn_seconds": s[5]} for s in SPAWNS],
         "rows": ["".join(r) for r in g]}
    d["heights"] = heights_rows(lvl, d["rows"])         # D-122: the client shades the terraces from these
    if P.get("decor"):
        d["decor"] = P["decor"]
    json.dump(d, open("resources/maps/%s.json" % MID, "w", encoding="utf-8", newline="\n"), ensure_ascii=False, indent="\t")
    print("%s: %dx%d, %d walkable, %d spawns, %d ramps" % (MID, W, H, len(seen), len(SPAWNS), len(ramps)))


def ridge_ground(k, x, y, r):
    if k == 0:
        return "," if math.sin(x / 3.1) + math.sin(y / 2.7) > 0.8 else "."
    if k == 1:                                          # the slopes: scree (mixed with grass it showed squares)
        return SCREE
    if k == 2:                                          # the plateau: a dry upland meadow
        return ALPINE                                   # sweep 2026-11-06: no lone bare cells (the borders ate them)
    return "n"                                          # the summits: snow all over


def ridge_dress(k, r, x, y):
    if k == 0 and math.sin(x / 4.3 + 1) + math.sin(y / 3.7) > 1.1 and r < 0.7:
        return "T"
    if k == 1 and r < 0.05:
        return "O" if r < 0.025 else "p"
    if k == 2 and r < 0.03:
        return "p"
    if k == 3 and r < 0.06:
        return "A" if r < 0.03 else "N"
    return None


def spine_ground(k, x, y, r):
    if k == 1:
        return "¶"                                      # the slopes: gravel through the snow
    return "i" if k == 2 else "n"                       # the glacier all ice (drifts on it showed squares); deep snow on top


def spine_dress(k, r, x, y):
    if k == 0 and math.sin(x / 3.9) + math.sin(y / 3.3 + 1) > 0.1 and r < 0.85:
        return "N"                                      # pine forest round the foot
    if k == 1 and r < 0.06:
        return "A" if r < 0.035 else "p"                # rocks breaking the snow on the slopes
    if k == 3 and r < 0.04:
        return "A"
    return None


def mesa_ground(k, x, y, r):
    if k == 0:                                          # the desert floor: sand (hardpan would read as the trail)
        return "s"
    return "¾"                                          # stony sand on the mesas and their high tier (olive read as pasture)


def mesa_dress(k, r, x, y):
    if k == 0 and r < 0.035:
        return "Z" if r < 0.025 else "X"                # cactus and dead trees on the sand
    if k >= 1 and r < 0.02:
        return "p"                                      # loose rocks on the tops
    return None


def ash_ground(k, x, y, r):
    return "ÀÁÂÇ"[k]                                    # ash, lava crust, obsidian, the crater's hot rock


def ash_dress(k, r, x, y):
    if k == 0 and r < 0.035:
        return "X" if r < 0.02 else "p"                 # charred trees and cinders on the ash
    if k == 1 and r < 0.04:
        return "Æ" if r < 0.018 else "p"                # small lava pools breaking the crust
    if k == 2 and r < 0.025:
        return "p"
    if k == 3 and r < 0.11:
        return "Æ" if r < 0.08 else "p"                 # the crater: lava welling up
    return None


SR_CAMPS = [(22, 21), (31, 29), (48, 31), (65, 29), (74, 21), (48, 10)]   # the outpost ring on the plateau
AP_CAMPS = [(30, 25), (40, 32), (56, 32), (66, 25)]                        # the obsidian plateau's four camps
PLANS = {
    "split_ridge": {
        "name": "Split Ridge", "w": 96, "h": 64,
        "L1": (48, 25, 41, 21), "L2": (48, 20, 31, 13),
        "summits": [(33, 13, 8, 5), (63, 14, 8, 5)],    # the ridge splits into two peaks
        "ground": ridge_ground, "dress": ridge_dress, "shadow": (SHADOW, ".,:Ï" + SCREE + ALPINE), "frame": ("T", "N"), "open": ",",
        "path": "Ï",                                    # sweep 2026-11-06: its own darker trail (the orcs stood on the dirt's tone)
        "arrive": (12, 59), "tp": (12, 61), "camps": SR_CAMPS, "props": "3134251",
        "trails": [[(12, 60), (17, 54), (26, 51), (36, 47), (44, 46)],               # the foot, east along the hill
                   [(44, 46), (40, 41), (34, 38), (30, 34)],                         # first switchback up to the plateau
                   [(30, 34), (31, 29), (22, 21), (26, 13), (40, 9), (48, 10), (56, 9), (70, 13), (74, 21), (65, 29), (48, 31), (31, 29)],
                   [(40, 9), (36, 13), (33, 15)],                                     # up to the west summit
                   [(56, 9), (60, 13), (63, 16)],                                     # up to the east summit
                   [(48, 46), (60, 47), (72, 44), (82, 40), (84, 33)]],              # the eastern slopes, for lone hunters
        "objects": [{"type": "sign", "pos": [14, 58], "sprite": "signpost", "name": "Trail Marker", "title": "Trail Marker",
                     "text": "A trail marker, notched by many knives: \"The slopes are quiet enough for one. The plateau belongs to the orcs - six camps in a ring; go up as a party and keep moving round. The two peaks above: brutes. Do not go alone.\""}],
        "teleports": [{"pos": [12, 61], "to_map": "bramble_hills", "to_pos": [8, 3]}],
        "spawns": [
            # the slopes: small groups, quick to come back, for lone hunters (T2 low)
            ("sr_slope_sw_stonejaws", "stonejaw", (20, 43), 4, 3, 45), ("sr_slope_s_goblins", "goblin", (36, 49), 4, 4, 45),
            ("sr_slope_se_goblins", "goblin", (70, 45), 4, 4, 45), ("sr_slope_e_stonejaws", "stonejaw", (84, 36), 3, 3, 45),
            # the outpost ring: one camp each, a party goes round (T2 -> T3)
            ("sr_camp_w_orcs", "orc", SR_CAMPS[0], 3, 4, 70), ("sr_camp_sw_archers", "orc_archer", SR_CAMPS[1], 3, 3, 70),
            ("sr_camp_s_guards", "orc_guard", SR_CAMPS[2], 3, 3, 70), ("sr_camp_se_orcs", "orc", SR_CAMPS[3], 3, 4, 70),
            ("sr_camp_e_shamans", "orc_shaman", SR_CAMPS[4], 3, 2, 70), ("sr_camp_n_guards", "orc_guard", SR_CAMPS[5], 3, 3, 70),
            # the summits: brutes, for a strong group
            ("sr_summit_w_brutes", "orc_brute", (33, 14), 3, 2, 90), ("sr_summit_e_brutes", "orc_brute", (63, 15), 3, 2, 90)],
    },
    "wyrm_spine": {
        "name": "Wyrm's Spine", "w": 80, "h": 56,
        "L1": (44, 26, 32, 19), "L2": (46, 20, 22, 11),
        "summits": [(48, 12, 13, 4)],                   # one long ridge: the spine
        "ground": spine_ground, "dress": spine_dress, "shadow": ("·", "n¶:"), "cliff": "°", "ledge": "±", "frame": ("N", "N"), "open": "n",
        "arrive": (8, 51), "tp": (8, 53), "camps": [],
        "trails": [[(8, 52), (14, 48), (24, 47), (34, 48), (42, 47)],                # through the pines, east
                   [(42, 47), (46, 42), (40, 37), (44, 31)],                         # switchbacks up the slope
                   [(44, 31), (34, 26), (28, 20), (36, 18), (46, 19), (58, 19), (65, 23), (58, 28), (44, 31)],  # round the glacier
                   [(46, 19), (47, 15), (50, 12), (58, 11)],                         # up onto the spine
                   [(34, 26), (24, 28), (18, 32)],                                   # the west ledges, for one
                   [(65, 23), (70, 29), (72, 35)]],                                  # the east ledges, for one
        "objects": [{"type": "sign", "pos": [10, 50], "sprite": "signpost", "name": "Hunter's Cairn", "title": "Hunter's Cairn",
                     "text": "Stones piled by hunters, a horn on top: \"Wisps on the ledges; one hunter can handle them. Brutes on the glacier; go up as a party. On the spine itself the ice is cracked right through, and it breathes.\""},
                    {"type": "sign", "pos": [57, 11], "sprite": "signpost", "name": "Breathing Crack", "title": "Breathing Crack",
                     "text": "A crack runs down through the ice of the spine, too narrow to climb. Warm, stale air comes up it in slow breaths, and with every breath the rim frosts over. Far below, something huge is sleeping. The way down is choked with ice. Not yet."}],
        "teleports": [{"pos": [8, 53], "to_map": "frostfen_reach", "to_pos": [68, 15]}],
        "spawns": [
            # the ledges: wisps, few, quick to come back, for one (T2 -> T3)
            ("ws_ledge_w_wisps", "rimewisp", (19, 31), 3, 3, 45), ("ws_ledge_e_wisps", "rimewisp", (71, 33), 3, 3, 45),
            ("ws_slope_s_wisps", "rimewisp", (36, 40), 3, 3, 45),
            # the glacier: brutes in four camps round the loop, for a party (T3)
            ("ws_glacier_w_brutes", "glacier_brute", (31, 22), 3, 3, 75), ("ws_glacier_s_brutes", "glacier_brute", (46, 27), 3, 3, 75),
            ("ws_glacier_e_brutes", "glacier_brute", (61, 24), 3, 3, 75), ("ws_glacier_n_wraiths", "hollow_wraith", (40, 19), 3, 3, 75),
            # the spine: a mix, for a strong group
            ("ws_spine_brutes", "glacier_brute", (50, 12), 3, 3, 90), ("ws_spine_wisps", "rimewisp", (56, 12), 3, 4, 90)],
    },
    "high_mesas": {
        "name": "High Mesas", "w": 80, "h": 56,
        # five mesas apart on the sand; the middle one is the biggest and has a second tier
        "L1": [(16, 15, 9, 6), (62, 14, 10, 6), (40, 27, 12, 7), (17, 40, 9, 5.5), (63, 40, 10, 5.5)],
        "L2": [(40, 26, 6, 3.5)], "summits": [],
        "ground": mesa_ground, "dress": mesa_dress, "dressable": "s:¾",
        "shadow": ("»", "s:«"), "cliff": "¼", "frame": ("r", "r"), "open": "«",
        "rims": {"n": "¡", "e": "¨", "w": "ª"}, "path": "«", "ramp": "¯",
        "arrive": (40, 51), "tp": (40, 53), "camps": [],
        "trails": [[(40, 52), (36, 47), (40, 41), (40, 37)],                         # north from the way in, up the big mesa
                   [(40, 37), (40, 33), (36, 30), (40, 27)],                         # its second tier
                   [(36, 47), (28, 46), (22, 46), (17, 44)],                         # the south-west mesa
                   [(40, 41), (50, 45), (58, 46), (62, 44)],                         # the south-east mesa
                   [(28, 46), (28, 34), (24, 24), (18, 20), (16, 16)],               # round the west, up the north-west mesa
                   [(50, 45), (54, 34), (58, 24), (62, 19), (63, 15)]],              # round the east, up the north-east mesa
        "objects": [{"type": "sign", "pos": [42, 50], "sprite": "signpost", "name": "Caravan Marker", "title": "Caravan Marker",
                     "text": "A cairn the caravans used to steer by: \"Five mesas, each with a stair cut in its side. The tops are small and the beasts few: one hunter at a time. The big one in the middle has a second tier, and the scorchbacks there are old and slow to die.\""},
                    {"type": "sign", "pos": [42, 3], "sprite": "signpost", "name": "Scorched Signpost", "title": "Scorched Signpost",
                     "text": "A signpost, its arm charred black, pointing north through the rock: \"Ashfall Peaks. Level 35 and up.\" Someone has scratched under it: \"Hounds of ash. Do not go alone at night.\""}],
        "exits": [(40, 1)],                              # D-119: north, up to the Ashfall Peaks
        "teleports": [{"pos": [40, 53], "to_map": "sunscar_wastes", "to_pos": [53, 4]},
                      {"pos": [40, 1], "to_map": "ashfall_peaks", "to_pos": [48, 59]}],
        "spawns": [
            # a mesa each, few, quick to come back, for one hunter (T3 low)
            ("hm_nw_coils", "sandcoil", (15, 14), 3, 3, 45), ("hm_ne_scorch", "scorchback", (63, 13), 3, 2, 50),
            ("hm_sw_scorch", "scorchback", (16, 39), 3, 2, 50), ("hm_se_coils", "sandcoil", (64, 39), 3, 3, 45),
            ("hm_mid_coils", "sandcoil", (33, 30), 3, 3, 45), ("hm_top_scorch", "scorchback", (42, 25), 2, 3, 60),
            # on the sand between: a few coils
            ("hm_sand_coils", "sandcoil", (50, 50), 4, 2, 45)],
    },
    # D-119: the volcano north of the High Mesas, for levels 35-45 (its caverns and its lord: later)
    "ashfall_peaks": {
        "name": "Ashfall Peaks", "w": 96, "h": 64,
        "L1": (48, 30, 42, 23), "L2": (48, 24, 30, 13),
        "summits": [(48, 14, 11, 5)],                   # the crater
        "ground": ash_ground, "dress": ash_dress, "dressable": "ÀÁÂÇ",
        "shadow": ("Å", "ÀÈ"), "cliff": "Ã", "ledge": "Ä", "frame": ("r", "r"), "open": "À", "path": "È",
        "arrive": (48, 59), "tp": (48, 61), "camps": [],
        "trails": [[(48, 60), (44, 55), (36, 53), (26, 50), (20, 46)],               # west across the ash
                   [(48, 55), (58, 53), (70, 50), (76, 46)],                         # east across the ash
                   [(36, 53), (34, 46), (28, 41), (24, 36)],                         # up the west slope
                   [(58, 53), (62, 46), (68, 41), (72, 36)],                         # up the east slope
                   [(24, 36), (22, 30), (30, 25), (40, 32), (56, 32), (66, 25), (74, 30), (72, 36)],   # round the plateau's camps
                   [(40, 32), (44, 25), (46, 19), (48, 15), (48, 13)]],              # up into the crater, to the way down
        "objects": [{"type": "sign", "pos": [50, 58], "sprite": "signpost", "name": "Scorched Cairn", "title": "Scorched Cairn",
                     "text": "Stones blackened by heat, a warning cut deep: \"Hounds on the ash, alone they can be fought. Imps on the crust throw fire from afar; close in fast. On the black glass above, camps of both: go as a party. The crater belongs to the golems.\""},
                    {"type": "sign", "pos": [52, 14], "sprite": "signpost", "name": "Crater's Edge", "title": "Crater's Edge",
                     "text": "The ground is too hot to stand on for long. In the crater's wall a passage glows, going down into the mountain, where the heat beats like a heart. The caverns below are for the strong: salamanders of magma, and deeper, things of black glass."}],
        "exits": [(48, 12)],                             # D-120: the basalt mouth, down to the Magma Caverns
        "decor": [{"sprite": "basalt_mouth", "x": 46, "y": 10, "w": 5, "h": 3}],
        "teleports": [{"pos": [48, 61], "to_map": "high_mesas", "to_pos": [40, 2]},
                      {"pos": [48, 12], "to_map": "magma_caverns", "to_pos": [32, 5]}],
        "spawns": [
            # the ash: hounds, small packs, quick to come back, for one hunter (levels 35-40)
            ("ap_ash_w_hounds", "ash_hound", (22, 47), 4, 3, 50), ("ap_ash_e_hounds", "ash_hound", (74, 47), 4, 3, 50),
            ("ap_ash_s_hounds", "ash_hound", (38, 56), 3, 2, 50),
            # the crust: imps keeping their distance, for one or two (levels 38-42)
            ("ap_crust_w_imps", "cinder_imp", (26, 39), 4, 3, 55), ("ap_crust_e_imps", "cinder_imp", (70, 39), 4, 3, 55),
            ("ap_crust_s_hounds", "ash_hound", (48, 45), 4, 3, 55),
            # the obsidian plateau: four camps round the loop, for a party (levels 40-45)
            ("ap_camp_w", "cinder_imp", AP_CAMPS[0], 3, 3, 70), ("ap_camp_sw", "ash_hound", AP_CAMPS[1], 3, 4, 70),
            ("ap_camp_se", "cinder_imp", AP_CAMPS[2], 3, 3, 70), ("ap_camp_e", "ash_hound", AP_CAMPS[3], 3, 4, 70),
            # the crater: golems, for a strong group (level 45)
            ("ap_crater_golems", "basalt_golem", (46, 15), 3, 2, 90), ("ap_crater_imps", "cinder_imp", (52, 16), 2, 2, 90)],
    },
}

if __name__ == "__main__":
    args = sys.argv[1:]
    if args and args[0] == "--drops":                   # D-122: python tools/art/mountain_layout.py --drops split_ridge ...
        for mid in (args[1:] or list(PLANS)):
            inject_drops(mid)
    elif args and args[0] == "--heights":                 # D-122: python tools/art/mountain_layout.py --heights split_ridge ...
        for mid in (args[1:] or list(PLANS)):
            inject_heights(mid, PLANS[mid])
    else:
        for mid in (args or list(PLANS)):
            build(mid, PLANS[mid])
