"""World sweep item 4 (docs/art_review/2026-11-06_varredura.md): the boss arenas were huge bare
floors, so the most important fight of each region happened in its poorest scene. Each arena is
dressed without taking fighting space:

  - nothing new inside the fight circle round the boss (FIGHT tiles) except walkable floor marks;
  - props that block only near the walls, never on the boss's row or column (the Orc Chief's
    charge runs straight to the wall: test_orc_chief_mechanics) nor on the entry;
  - a focal point behind the boss (opposite the entry): an altar, a tear in the weave, a nest;
  - every walkable cell still reachable from the entry (checked, the script fails otherwise).

The Matriarch's lair is already dressed (trees, pools, clutches, fungi) and is left alone.

  python tools/art/arena_dress.py
  godot --headless --path . --script res://tools/resave_maps.gd -- orc_lair unspooler_lair wyrm_lair
"""
import json
import math
from collections import deque

TILES = {t["symbol"]: t for t in json.load(open("resources/data/tiles.json", encoding="utf-8"))["tiles"]}
SYM = {t["id"]: t["symbol"] for t in TILES.values()}
BOSSES = {b["room_map"]: b for b in json.load(open("resources/data/bosses.json", encoding="utf-8"))["bosses"]}
FIGHT = 6.0


def h01(x, y, s):
    v = (x * 374761393 + y * 668265263 + s * 2246822519) & 0xFFFFFFFF
    v = ((v ^ (v >> 13)) * 1274126177) & 0xFFFFFFFF
    return ((v ^ (v >> 16)) & 0xFFFF) / 65536.0


def walk(c):
    return TILES[c].get("walkable", False)


def reach(g, start):
    seen = {start}
    q = deque([start])
    while q:
        x, y = q.popleft()
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            n = (x + dx, y + dy)
            if n not in seen and 0 <= n[1] < len(g) and 0 <= n[0] < len(g[0]) and walk(g[n[1]][n[0]]):
                seen.add(n)
                q.append(n)
    return seen


# per arena: floor marks (walkable, anywhere), edge props (block, near the walls), the focal point
PLANS = {
    "orc_lair": {
        # a war circle of ritual stone round the chief, a raised dais with the war altar behind him
        "ring": ("fort_ritual", 3.3, 4.7),
        "patches": [],
        "props": [(")", (6, 5)), (")", (6, 15)), (")", (11, 3)), (")", (17, 3)), (")", (11, 17)), (")", (17, 17)),
                  ("5", (4, 4)), ("5", (23, 17)), ("5", (4, 17))],
        "dais": ("fort_dais", (21, 8, 24, 12)),
        "focal": [("fort_prop", (23, 9), {"sprite": "war_altar", "x": 23, "y": 9, "w": 1, "h": 1})],
    },
    "unspooler_lair": {
        # broken pillars, rubble and bones at the edges and, behind the Unspooler, the tear it
        # pulls the threads from, flanked by woven stones (a ring of bare flagstones read as a grid
        # of grey squares: review 2026-11-06)
        "ring": None,
        "patches": [],
        "props": [(")", (5, 3)), (")", (20, 3)), (")", (5, 16)), (")", (20, 16)),
                  ("p", (3, 4)), ("p", (22, 16)), ("5", (3, 15)), ("5", (22, 3))],
        "dais": None,
        "focal": [("&", (22, 7), None), ("&", (22, 12), None),
                  ("fort_prop", (23, 9), {"sprite": "thread_tear", "x": 23, "y": 9, "w": 1, "h": 1})],
    },
    "wyrm_lair": {
        # a frozen pool under the wyrm, rocks along the pines and, behind it, its nest: bones of
        # what it caught round a rock (scree drifts read as boxes: review 2026-11-06)
        "ring": None,
        "patches": [("ice", 2.2, 0.0, 0.35)],
        "props": [("A", (4, 4)), ("A", (21, 4)), ("A", (4, 16)), ("A", (21, 16)), ("p", (11, 3)), ("p", (17, 17)),
                  ("p", (3, 13))],
        "dais": None,
        "focal": [("A", (23, 9), None), ("5", (23, 7), None), ("5", (23, 12), None), ("5", (22, 15), None)],
    },
}

for mid, plan in PLANS.items():
    path = "resources/maps/%s.json" % mid
    d = json.load(open(path, encoding="utf-8"))
    g = [list(r) for r in d["rows"]]
    H, W = len(g), len(g[0])
    boss = BOSSES[mid]
    bx, by = boss["boss_pos"]
    ex, ey = boss["entry"]
    before = reach(g, (ex, ey))
    keep = {(ex, ey)} | {(x, by) for x in range(W)} | {(bx, y) for y in range(H)}   # charges run straight
    floor_sym = g[by][bx]
    if plan["ring"]:
        tid, r0, r1 = plan["ring"]
        for y in range(H):
            for x in range(W):
                dd = math.hypot(x - bx, y - by)
                if r0 < dd < r1 and g[y][x] == floor_sym:
                    g[y][x] = SYM[tid]
    for tid, rad, noise, centre in plan["patches"]:
        for y in range(H):
            for x in range(W):
                if g[y][x] != floor_sym:
                    continue
                dd = math.hypot(x - bx, y - by)
                if centre and dd < rad + (h01(x, y, 7) - 0.5) * 1.6:       # the pool under the boss
                    g[y][x] = SYM[tid]
                elif noise and dd > FIGHT and h01(x // 2, y // 2, 11) > noise:
                    g[y][x] = SYM[tid]                                   # drifts at the edges
    if plan["dais"]:
        tid, (x0, y0, x1, y1) = plan["dais"]
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                if walk(g[y][x]):
                    g[y][x] = SYM[tid]
    decor = list(d.get("decor", []))
    for sym, (x, y) in plan["props"]:
        assert math.hypot(x - bx, y - by) > FIGHT and (x, y) not in keep, (mid, x, y)
        g[y][x] = sym
    for what, (x, y), dec in plan["focal"]:
        assert math.hypot(x - bx, y - by) > FIGHT - 0.5 and (x, y) not in keep, (mid, x, y)
        g[y][x] = SYM.get(what, what)
        if dec and dec not in decor:
            decor.append(dict(dec))
    after = reach(g, (ex, ey))
    lost = [c for c in before if walk(g[c[1]][c[0]]) and c not in after]
    assert not lost, (mid, "cut off", lost)
    assert (bx, by) in after, mid
    d["rows"] = ["".join(r) for r in g]
    d["decor"] = decor
    json.dump(d, open(path, "w", encoding="utf-8", newline="\n"), ensure_ascii=False, indent="\t")
    print("%s: %d walkable before, %d after" % (mid, len(before), len(after)))
