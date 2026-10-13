"""Orc Fortress hunt model (Update 2.0, D-084). A MATHEMATICAL MODEL, not a measurement in game.

    PYTHONUTF8=1 python tools/fortress_sim.py

Routes are measured on the real map (resources/maps/orc_fortress.json, 8-way A*-like BFS with
the 1.4x diagonal step); kill times come from tools/xp_sim.py (the same model as Update 1).
For each route and group: lap time = walking + fighting + looting, how many monsters are back
when the group returns (respawn_seconds against the lap time; a spawn waits while a player
stands within 5 tiles of its centre, which the lap leaves before it returns), XP per hour
per player (shared XP with the party bonus) and a death-risk indicator.

HYPOTHESES (written down so they can be checked later in game):
- lure: monsters of the spawns within 7 tiles of the route join the pull;
- fight: a box fight with N monsters takes the sum of their HP over the group's DPS; area
  spells (mage waves, cleric/warrior circles) add 12% per extra monster, up to +60%;
- looting 2.5 s per corpse, done by up to 3 players at once; 2 s per pull to close the box
  (the pull itself is the walking);
- HUNT_EFFICIENCY (0.85) of an hour is really hunted.
"""
import json
import math
import os
import sys
from collections import deque

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import xp_sim as s  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MAP = json.load(open(os.path.join(ROOT, "resources", "maps", "orc_fortress.json"), encoding="utf-8"))
TILES = {t["symbol"]: t["walkable"] for t in json.load(open(os.path.join(ROOT, "resources", "data", "tiles.json"), encoding="utf-8"))["tiles"]}
OBJ = {tuple(o["pos"]) for o in MAP["objects"]}
ROWS = MAP["rows"]
STEP = 0.25


def walkable(x, y):
    return 0 <= y < len(ROWS) and 0 <= x < len(ROWS[0]) and TILES.get(ROWS[y][x], False) and (x, y) not in OBJ


def walk(a, b):
    """Shortest walking time a -> b in seconds (diagonals 1.4x) and the tiles passed."""
    import heapq
    dist = {a: 0.0}
    prev = {}
    q = [(0.0, a)]
    while q:
        d, p = heapq.heappop(q)
        if p == b:
            break
        if d > dist.get(p, 1e9):
            continue
        for dx in (-1, 0, 1):
            for dy in (-1, 0, 1):
                if dx == 0 and dy == 0:
                    continue
                n = (p[0] + dx, p[1] + dy)
                if not walkable(*n):
                    continue
                if dx and dy and not (walkable(p[0] + dx, p[1]) and walkable(p[0], p[1] + dy)):
                    continue
                nd = d + (1.4 if dx and dy else 1.0)
                if nd < dist.get(n, 1e9):
                    dist[n] = nd
                    prev[n] = p
                    heapq.heappush(q, (nd, n))
    path = [b]
    while path[-1] in prev:
        path.append(prev[path[-1]])
    return dist[b] * STEP, path


ROUTES = {
    # solo: the war yard, round both barricade blocks (west loop, middle, east loop)
    "solo (war yard)": [(42, 49), (9, 48), (9, 40), (27, 40), (42, 40), (58, 40), (76, 40), (76, 48), (42, 49)],
    # main loop: yard -> west barracks -> gallery -> east barracks -> yard
    "main loop (halls + gallery)": [(42, 49), (11, 40), (12, 24), (20, 12), (64, 12), (72, 24), (73, 40), (42, 49)],
    # team route: the two barracks halls in full plus the ritual chambers
    "team route (halls + ritual)": [(42, 49), (11, 40), (8, 30), (26, 18), (20, 12), (42, 16), (42, 30), (42, 16), (64, 12),
                                    (58, 18), (76, 30), (73, 40), (42, 49)],
    # guard hall (after the war altar)
    "guard hall": [(42, 9), (30, 5), (30, 8), (54, 8), (54, 4), (42, 4), (42, 9)],
}

GROUPS = {
    "solo warrior": ["warrior"],
    "solo mage": ["mage"],
    "duo (warrior + cleric)": ["warrior", "cleric"],
    "trio (warrior, mage, cleric)": ["warrior", "mage", "cleric"],
    "five (W, W, A, M, C)": ["warrior", "warrior", "archer", "mage", "cleric"],
}
AOE = {"mage": True, "cleric": True, "warrior": True}


def route_info(points):
    t = 0.0
    tiles = []
    for a, b in zip(points, points[1:]):
        dt, path = walk(a, b)
        t += dt
        tiles += path
    spawns = []
    for sp in MAP["spawns"]:
        c = tuple(sp["center"])
        if min(max(abs(c[0] - x), abs(c[1] - y)) for x, y in tiles) <= 7:
            spawns.append(sp)
    return t, len(tiles), spawns


def group_dps(group, level, m):
    return sum(s.player_dps(v, level, m) for v in group)


def lap(points, group, level):
    walk_s, n_tiles, spawns = route_info(points)
    n = len(group)
    fight = 0.0
    xp = 0.0
    hp_total = 0
    mons = 0
    for sp in spawns:
        m = s.MONSTERS[sp["monster"]]
        for _ in range(sp["count"]):
            mons += 1
            hp_total += m["hp"]
            xp += m["xp"]
            fight += m["hp"] / max(0.1, group_dps(group, level, m))
    pulls = max(1, math.ceil(mons / (8 if n >= 3 else (5 if n == 2 else 3))))
    box = mons / pulls
    aoe = 1.0 + min(0.6, 0.12 * (box - 1)) if any(AOE.get(v) for v in group) else 1.0
    fight /= aoe
    # rest: damage taken beyond healing during the fights (xp_sim's own rule)
    tank = "warrior" if "warrior" in group else group[0]
    heal = s.heal_rate(tank, level) * (1 if n == 1 else 1.6 * sum(1 for v in group if v == "cleric") + 1)
    taken = 0.0
    for sp in spawns:
        m = s.MONSTERS[sp["monster"]]
        taken += s.monster_dps_on(tank, level, m) * sp["count"] * (fight / max(1, mons)) * min(box, 3) / 3
    rest = max(0.0, taken - heal * fight) / max(1.0, heal)
    t = walk_s + fight + rest + mons * 2.5 / min(n, 3) + pulls * 2.0
    return {"walk": walk_s, "tiles": n_tiles, "spawns": spawns, "mons": mons, "fight": fight, "rest": rest,
            "lap": t, "xp": xp, "box": box}


def availability(spawns, lap_s):
    """Share of each spawn back when the group comes round again."""
    tot = 0.0
    cnt = 0
    for sp in spawns:
        tot += sp["count"] * min(1.0, lap_s / sp["respawn_seconds"])
        cnt += sp["count"]
    return tot / max(1, cnt)


def bonus(group):
    if len(group) < 2:
        return 1.0
    v = len(set(group))
    return s.PARTY["shared_bonus_%s" % {1: "1_vocation", 2: "2_vocations", 3: "3_vocations"}.get(v, "4_plus_vocations")]


def main():
    print("Orc Fortress hunt model (tools/fortress_sim.py) - a MODEL, see the hypotheses above.\n")
    for rname, pts in ROUTES.items():
        w, n, sps = route_info(pts)
        print("== %s: %d tiles, %.0f s of walking, %d spawns (%d monsters) on the way" % (rname, n, w, len(sps), sum(x["count"] for x in sps)))
        for gname, group in GROUPS.items():
            for level in (25, 30):
                r = lap(pts, group, level)
                av = availability(r["spawns"], r["lap"])
                per_player = r["xp"] * av * bonus(group) / len(group)
                xph = per_player / r["lap"] * 3600 * s.HUNT_EFFICIENCY
                target = s.target_xp_per_hour(level)
                tank = "warrior" if "warrior" in group else group[0]
                worst = min(s.danger(tank, level, s.MONSTERS[x["monster"]]) for x in r["spawns"])
                print("  %-30s L%d  lap %4.0f s (walk %3.0f, fight %4.0f, rest %3.0f)  box ~%.1f  back %3.0f%%  "
                      "XP/h/player %6.0f  (%.1fx the level-%d target)  tank survives %3.0f s unhealed"
                      % (gname, level, r["lap"], r["walk"], r["fight"], r["rest"], r["box"], av * 100, xph, xph / target, level, worst))
        print()
    print("Comparison: best single-monster hunt OUTSIDE the fortress (xp_sim, same model):")
    for k in ("orc_archer", "orc_guard", "orc_shaman", "orc_brute"):
        s.INTENDED_LEVEL.pop(k, None)
    for level in (25, 30):
        for v in ("warrior", "mage"):
            x, mid = s.best_hunt(v, level)
            print("  %s L%d: %s %.0f XP/h  (target %.0f)" % (v, level, mid, x, s.target_xp_per_hour(level)))


if __name__ == "__main__":
    main()
