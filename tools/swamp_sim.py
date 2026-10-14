"""Corrupted Swamp hunt model (Update 3.0, D-089). A MATHEMATICAL MODEL, not a measurement in game.

    PYTHONUTF8=1 python tools/swamp_sim.py            # the tables of the report
    PYTHONUTF8=1 python tools/swamp_sim.py --md       # the same, as Markdown

Same method as tools/fortress_sim.py (Update 2.0), generalised to every swamp map: routes are
measured on the real map JSON (8-way shortest walk, diagonal 1.4x, 250 ms a step), kill times and
damage come from tools/xp_sim.py (best gear and regular skills for the level), and for each route and
group it gives the lap time, the share of monsters back when the group comes round again
(respawn_seconds against the lap), XP per hour per player (shared XP with the party bonus), loot
value per hour per player (gold + the NPC value of the drops, rare gear included), the supply cost
and a risk figure.

HYPOTHESES (to be checked against in-game metrics, docs/METRICS.md):
- lure: the spawns within 7 tiles of the route join the pull; a pull closes a box of up to 3 (solo),
  5 (duo) or 8 (three or more) monsters;
- fight: the box's HP over the group's DPS; area spells add 12% per extra monster (max +60%);
  support creatures (heal) lengthen the fight by 15%, summoners by 10%;
- looting 2.5 s per corpse (up to 3 looters at once), 2 s to close each box;
- supplies: damage taken beyond what the tank heals with spells and regeneration is paid in strong
  health potions (125 HP for 90 gold); poisoned creatures add their poison total to the damage;
- HUNT_EFFICIENCY (0.85) of an hour is really hunted.
"""
import heapq
import json
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import xp_sim as s  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TILES = {t["symbol"]: t["walkable"] for t in json.load(open(os.path.join(ROOT, "resources", "data", "tiles.json"), encoding="utf-8"))["tiles"]}
LOOT = {t["id"]: t for t in json.load(open(os.path.join(ROOT, "resources", "data", "loot_tables.json"), encoding="utf-8"))["loot_tables"]}
ITEMS = {i["id"]: i for i in json.load(open(os.path.join(ROOT, "resources", "data", "items.json"), encoding="utf-8"))["items"]}
STEP = 0.25
POTION_HP, POTION_GOLD = 125, 90


def load_map(mid):
    return json.load(open(os.path.join(ROOT, "resources", "maps", mid + ".json"), encoding="utf-8"))


class Walker:
    def __init__(self, m):
        self.rows = m["rows"]
        self.obj = {tuple(o["pos"]) for o in m.get("objects", [])}

    def ok(self, x, y):
        return 0 <= y < len(self.rows) and 0 <= x < len(self.rows[0]) and TILES.get(self.rows[y][x], False) and (x, y) not in self.obj

    def walk(self, a, b):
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
                    if not self.ok(*n) or (dx and dy and not (self.ok(p[0] + dx, p[1]) and self.ok(p[0], p[1] + dy))):
                        continue
                    nd = d + (1.4 if dx and dy else 1.0)
                    if nd < dist.get(n, 1e9):
                        dist[n] = nd
                        prev[n] = p
                        heapq.heappush(q, (nd, n))
        if b not in dist:
            raise SystemExit("unreachable waypoint %s -> %s" % (a, b))
        path = [b]
        while path[-1] in prev:
            path.append(prev[path[-1]])
        return dist[b] * STEP, path


def snap(w, p):
    """The nearest walkable tile to a waypoint (routes are written by hand)."""
    if w.ok(*p):
        return p
    for r in range(1, 6):
        for dx in range(-r, r + 1):
            for dy in range(-r, r + 1):
                if w.ok(p[0] + dx, p[1] + dy):
                    return (p[0] + dx, p[1] + dy)
    return p


# map -> (level band, recommended level for the model, {route name: waypoints})
HUNTS = {
    "mirefen_verge": ("18-26", 22, {
        "solo loop W (pond W)": [(26, 13), (25, 30), (17, 30), (8, 24), (11, 15), (26, 13)],
        "main ring": [(39, 12), (26, 13), (11, 15), (7, 28), (10, 36), (17, 45), (30, 47), (42, 47), (55, 49), (66, 46), (72, 36),
                      (70, 27), (73, 18), (62, 9), (49, 11), (39, 12)]}),
    "rootwood_hollow": ("24-32", 28, {
        "north loop (Root Island)": [(12, 30), (20, 22), (28, 11), (42, 8), (57, 11), (64, 21), (60, 28), (42, 27), (24, 27), (12, 30)],
        "south loop (Black Pond)": [(24, 27), (20, 38), (26, 53), (42, 55), (60, 54), (67, 42), (60, 28), (42, 27), (24, 27)],
        "both loops + Fungus Ring (team)": [(12, 30), (20, 22), (28, 11), (42, 8), (57, 11), (64, 21), (72, 27), (78, 32), (72, 38),
                                            (67, 42), (60, 54), (42, 55), (26, 53), (20, 38), (12, 30)]}),
    "peat_grottos": ("28-34", 31, {
        "West Gallery loop (solo)": [(8, 24), (20, 12), (34, 24), (20, 36), (8, 24)],
        "big ring + Root Hall (team)": [(8, 24), (20, 12), (31, 5), (50, 11), (58, 24), (50, 37), (36, 42), (20, 36), (34, 24), (8, 24)]}),
    "peat_depths": ("32-38", 35, {
        "ring tunnel": [(8, 22), (16, 8), (30, 6), (44, 10), (48, 22), (44, 35), (30, 38), (16, 36), (8, 22)],
        "ring + Warren (team)": [(8, 22), (16, 8), (28, 22), (44, 35), (30, 38), (16, 36), (8, 22)]}),
    "sunken_galleries": ("36-44", 40, {
        "Cloister ring": [(20, 14), (50, 14), (50, 37), (20, 37), (20, 14)],
        "Cloister + Chapter House (team)": [(20, 14), (35, 6), (50, 14), (50, 37), (35, 44), (20, 37), (20, 14)]}),
    "drowned_crypts": ("40-48", 44, {
        "hall ring (team)": [(6, 21), (20, 10), (43, 10), (44, 21), (43, 34), (20, 34), (20, 21), (6, 21)]}),
    "blighted_ruins": ("45-60", 52, {
        "ring road": [(3, 30), (14, 18), (30, 8), (50, 8), (68, 18), (74, 30), (68, 44), (50, 54), (30, 54), (14, 44), (3, 30)],
        "plaza + west side (team)": [(3, 30), (14, 18), (31, 28), (40, 30), (48, 33), (68, 44), (50, 54), (30, 54), (14, 44), (3, 30)]}),
}

GROUPS = {
    "warrior": ["warrior"], "archer": ["archer"], "mage": ["mage"], "cleric": ["cleric"],
    "duo (W+C)": ["warrior", "cleric"], "trio (W+M+C)": ["warrior", "mage", "cleric"],
    "five (W,W,A,M,C)": ["warrior", "warrior", "archer", "mage", "cleric"],
}


def route_info(w, m, points):
    t = 0.0
    tiles = []
    pts = [snap(w, p) for p in points]
    for a, b in zip(pts, pts[1:]):
        dt, path = w.walk(a, b)
        t += dt
        tiles += path
    spawns = [sp for sp in m["spawns"] if min(max(abs(sp["center"][0] - x), abs(sp["center"][1] - y)) for x, y in tiles) <= 7]
    return t, len(tiles), spawns


def loot_value(mid):
    lt = LOOT[s.MONSTERS[mid]["loot_table"]]
    ev = lt["gold_chance"] * (lt["gold"][0] + lt["gold"][1]) / 2.0
    for e in lt["entries"]:
        ev += e["chance"] * (e["min"] + e["max"]) / 2.0 * ITEMS[e["item"]].get("value", 0)
    return ev


def poison_total(m):
    tot = 0
    for a in m.get("abilities", []):
        if a.get("poison"):
            tot += a["poison"][1] / (a.get("interval_ms", 8000) / 1000.0)
    pa = m.get("poison_attack") or {}
    if pa:
        tot += pa.get("chance", 0) * pa.get("total", 0) / (m["attack_interval_ms"] / 1000.0)
    return tot                                       # extra damage per second from poison


def lap(spawns, walk_s, group, level):
    n = len(group)
    fight = xp = loot = taken = 0.0
    mons = 0
    for sp in spawns:
        m = s.MONSTERS[sp["monster"]]
        slow = 1.0
        for a in m.get("abilities", []):
            slow += 0.15 if a.get("type") == "heal" else (0.10 if a.get("type") == "summon" else 0.0)
        for _ in range(sp["count"]):
            mons += 1
            xp += m["xp"]
            loot += loot_value(sp["monster"])
            dps = sum(s.player_dps(v, level, m) for v in group)
            fight += m["hp"] / max(0.1, dps) * slow
    cap = 8 if n >= 3 else (5 if n == 2 else 3)
    pulls = max(1, math.ceil(mons / cap))
    box = mons / pulls
    if any(v in ("mage", "cleric", "warrior") for v in group):
        fight /= 1.0 + min(0.6, 0.12 * (box - 1))
    tank = "warrior" if "warrior" in group else group[0]
    for sp in spawns:
        m = s.MONSTERS[sp["monster"]]
        per = (s.monster_dps_on(tank, level, m) + poison_total(m)) * sp["count"] * (fight / max(1, mons)) * min(box, 3) / 3
        taken += per
    heal = s.heal_rate(tank, level) * (1 if n == 1 else 1.6 * sum(1 for v in group if v == "cleric") + 1)
    spell_heal = heal - POTION_HP / s.POTION_PERIOD_S * 0.4          # what potions cover is paid below
    potions = max(0.0, taken - max(0.0, spell_heal) * fight) / POTION_HP
    rest = max(0.0, taken - heal * fight) / max(1.0, heal)
    t = walk_s + fight + rest + mons * 2.5 / min(n, 3) + pulls * 2.0
    return {"lap": t, "fight": fight, "rest": rest, "mons": mons, "box": box, "xp": xp, "loot": loot, "potions": potions}


def back(spawns, lap_s):
    tot = cnt = 0.0
    for sp in spawns:
        tot += sp["count"] * min(1.0, lap_s / sp["respawn_seconds"])
        cnt += sp["count"]
    return tot / max(1.0, cnt)


def bonus(group):
    if len(group) < 2:
        return 1.0
    return s.PARTY["shared_bonus_%s" % {1: "1_vocation", 2: "2_vocations", 3: "3_vocations"}.get(len(set(group)), "4_plus_vocations")]


def rows():
    out = []
    for mid, (band, level, routes) in HUNTS.items():
        m = load_map(mid)
        w = Walker(m)
        for rname, pts in routes.items():
            walk_s, ntiles, sps = route_info(w, m, pts)
            for gname, group in GROUPS.items():
                r = lap(sps, walk_s, group, level)
                av = back(sps, r["lap"])
                per_player_xp = r["xp"] * av * bonus(group) / len(group)
                xph = per_player_xp / r["lap"] * 3600 * s.HUNT_EFFICIENCY
                lph = r["loot"] * av / len(group) / r["lap"] * 3600 * s.HUNT_EFFICIENCY
                cost = r["potions"] * POTION_GOLD * av / len(group) / r["lap"] * 3600 * s.HUNT_EFFICIENCY
                tank = "warrior" if "warrior" in group else group[0]
                worst = min(s.danger(tank, level, s.MONSTERS[x["monster"]]) for x in sps)
                out.append({"map": mid, "band": band, "level": level, "route": rname, "group": gname, "lap": r["lap"],
                            "mons": r["mons"], "box": r["box"], "back": av, "xph": xph, "target": s.target_xp_per_hour(level),
                            "loot_h": lph, "cost_h": cost, "net_h": lph - cost, "survive_s": worst})
    return out


def reference(level):
    """The best single-monster hunt OUTSIDE the swamp at this level (same model)."""
    saved = dict(s.INTENDED_LEVEL)
    for k in ("spawnling", "fen_spitter", "sporecap", "rootbound_shambler", "peat_crawler", "mirelight_wisp", "venomtongue_toad",
              "brood_keeper", "drowned_sentry", "drowned_chanter", "blightroot_colossus"):
        s.INTENDED_LEVEL.pop(k, None)
    res = {v: s.best_hunt(v, level) for v in ("warrior", "mage")}
    s.INTENDED_LEVEL.clear()
    s.INTENDED_LEVEL.update(saved)
    return res


def main():
    md = "--md" in sys.argv
    data = rows()
    if md:
        print("| Map (levels) | Route | Group | Lap | Monsters/lap | Back | XP/h/player | x target | Loot/h | Supplies/h | Net/h | Tank survives |")
        print("|---|---|---|---|---|---|---|---|---|---|---|---|")
    for r in data:
        if md:
            print("| %s (%s, L%d) | %s | %s | %.0f s | %d | %.0f%% | %.0f | %.2f | %.0f | %.0f | %.0f | %.0f s |" % (
                r["map"], r["band"], r["level"], r["route"], r["group"], r["lap"], r["mons"], r["back"] * 100, r["xph"],
                r["xph"] / r["target"], r["loot_h"], r["cost_h"], r["net_h"], r["survive_s"]))
        else:
            print("%-17s L%-2d %-34s %-17s lap %4.0f s  %3d mons  back %3.0f%%  XP/h %7.0f (%.2fx)  loot/h %6.0f  supplies/h %5.0f  net %6.0f  survives %4.0f s" % (
                r["map"], r["level"], r["route"], r["group"], r["lap"], r["mons"], r["back"] * 100, r["xph"], r["xph"] / r["target"],
                r["loot_h"], r["cost_h"], r["net_h"], r["survive_s"]))
    print()
    print("Reference: best single-monster hunt OUTSIDE the swamp (xp_sim, same model):")
    for level in (22, 28, 31, 35, 40, 44, 52):
        ref = reference(level)
        print("  L%d: %s" % (level, ", ".join("%s %s %.0f XP/h" % (v, ref[v][1], ref[v][0]) for v in ref)) + "  (target %.0f)" % s.target_xp_per_hour(level))


if __name__ == "__main__":
    main()
