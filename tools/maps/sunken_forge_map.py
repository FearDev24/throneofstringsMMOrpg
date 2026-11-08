"""The Sunken Forge (the Ashfall Peaks, part 3, D-128; docs/DUNGEONS.md): writes
resources/maps/sunken_forge.json and resources/maps/forgelord_lair.json, and opens the Forge Gate
in the east of the Magma Depths.

    PYTHONUTF8=1 python tools/maps/sunken_forge_map.py
    godot --headless --path . --script res://tools/resave_maps.gd -- sunken_forge forgelord_lair magma_depths

Layout, top to bottom (80 x 56), the Orc Fortress's ring (proven for solo, duo and team routes):

  E  Heart Hall (y 2-8)                   F  Lever room (x 57-75, PZ)  <- Heart Seal (56,5)
  ---- Heart Gate (40,9): needs the Quenching Rite ----
  Upper Gallery (y 10-12): the top of the main loop
  C  West Bellows Gallery (x 4-28)   D  Quench Hall (x 33-47)   C  East Bellows Gallery (x 52-76)
  B  Foundry (y 32-41): two furnace blocks with a solo loop round each, lava under grates between
  A  Entrance hall (y 45-52); side door -> shortcut room -> portal to the lever room

Main loop: Foundry -> West Gallery -> Upper Gallery -> East Gallery -> Foundry (both ways).
Puzzles: the Bellows Song (four bellows in the ledger's order: Foundry, West, East, Quench) and the
Quenching Rite (the altar takes 3 Slag Ingots, 3 Ember Essences and 2 Basalt Cores at once).
"""
import json
import os
from collections import deque

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
MAPS = os.path.join(ROOT, "resources", "maps")
TILES = {t["symbol"]: t for t in json.load(open(os.path.join(ROOT, "resources", "data", "tiles.json"), encoding="utf-8"))["tiles"]}
W, H = 80, 56
WALL, FLOOR, GRATE, DAIS = "Ô", "Õ", "Ö", "Ø"
LAVA, PROP, BRAZIER = "Æ", "'", "4"


class Grid:
    def __init__(self, w, h, fill):
        self.w, self.h = w, h
        self.g = [[fill] * w for _ in range(h)]

    def rect(self, x0, y0, x1, y1, ch):
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                if 0 <= x < self.w and 0 <= y < self.h:
                    self.g[y][x] = ch

    def put(self, x, y, ch):
        self.g[y][x] = ch

    def at(self, x, y):
        return self.g[y][x]

    def rows(self):
        return ["".join(r) for r in self.g]


# anvils at the edges of the halls (on a blocking tile that shows the floor round it), never on a
# passage, a loop, a spawn centre or an object (checked below)
PROPS = [("forge_anvil", 6, 33), ("forge_anvil", 74, 33), ("forge_anvil", 26, 40), ("forge_anvil", 54, 40),
         ("forge_anvil", 5, 27), ("forge_anvil", 75, 27), ("forge_anvil", 27, 16), ("forge_anvil", 53, 16),
         ("forge_anvil", 46, 51), ("forge_anvil", 28, 3)]
# furnaces built into the walls, their mouths on the wall fronts (decor on wall tiles)
FURNACES = [(16, 39), (22, 39), (58, 39), (64, 39), (6, 14), (20, 14), (26, 14), (54, 14), (60, 14), (74, 14),
            (30, 1), (50, 1)]


def forge():
    g = Grid(W, H, WALL)
    # ---- A: entrance hall, the way out, the side door and the shortcut room
    g.rect(33, 45, 47, 52, FLOOR)
    g.rect(39, 53, 41, 54, FLOOR)                       # the way out (teleport at 40,54)
    g.rect(38, 42, 42, 44, FLOOR)                       # corridor up to the Foundry
    g.put(48, 49, FLOOR)                                # the side door stands here
    g.rect(49, 46, 55, 52, DAIS)                        # shortcut room
    for x, y in [(34, 46), (46, 46), (34, 52), (46, 52)]:
        g.put(x, y, BRAZIER)
    # ---- B: the Foundry: two furnace blocks, lava under grates between them
    g.rect(5, 32, 75, 41, FLOOR)
    g.rect(14, 34, 24, 39, WALL)
    g.rect(56, 34, 66, 39, WALL)
    g.rect(27, 36, 53, 37, GRATE)
    g.rect(31, 36, 34, 37, LAVA)
    g.rect(46, 36, 49, 37, LAVA)
    for x in (29, 51):
        g.put(x, 33, BRAZIER)
        g.put(x, 40, BRAZIER)
    # passages north (west gallery, Quench Hall, east gallery)
    g.rect(9, 29, 13, 31, FLOOR)
    g.rect(38, 29, 42, 31, GRATE)
    g.rect(67, 29, 71, 31, FLOOR)
    # ---- C: the bellows galleries, with pillars
    for (hx0, hx1) in [(4, 28), (52, 76)]:
        g.rect(hx0, 15, hx1, 28, FLOOR)
        for px in range(hx0 + 5, hx1 - 2, 7):
            for py in (19, 24):
                g.rect(px, py, px + 1, py + 1, WALL)
    # ---- the upper gallery (the top of the main loop)
    g.rect(4, 10, 76, 12, FLOOR)
    g.rect(9, 13, 13, 14, FLOOR)
    g.rect(67, 13, 71, 14, FLOOR)
    # ---- D: the Quench Hall
    g.rect(33, 16, 47, 28, FLOOR)
    g.rect(38, 13, 42, 15, FLOOR)
    g.rect(38, 17, 42, 19, DAIS)
    g.rect(36, 23, 37, 24, WALL)
    g.rect(43, 23, 44, 24, WALL)
    for x, y in [(34, 17), (46, 17)]:
        g.put(x, y, BRAZIER)
    # ---- E: the Heart Hall behind the Heart Gate (40,9)
    g.rect(26, 2, 54, 8, FLOOR)
    g.rect(37, 2, 43, 4, DAIS)
    g.put(40, 9, FLOOR)
    g.rect(33, 5, 34, 6, WALL)
    g.rect(46, 5, 47, 6, WALL)
    # ---- F: the lever room behind the Heart Seal (56,5)
    g.rect(55, 5, 57, 5, FLOOR)
    g.rect(58, 2, 75, 8, DAIS)
    g.put(58, 2, BRAZIER); g.put(75, 2, BRAZIER); g.put(58, 8, BRAZIER); g.put(75, 8, BRAZIER)
    for (_sid, x, y) in PROPS:
        assert g.at(x, y) in (FLOOR, DAIS), "prop on %s at %d,%d" % (g.at(x, y), x, y)
        g.put(x, y, PROP)
    for (x, y) in FURNACES:
        assert g.at(x, y) == WALL and g.at(x, y + 1) != WALL, "furnace not on a wall front at %d,%d" % (x, y)
    return g


def sign(x, y, sprite, title, text):
    return {"type": "sign", "pos": [x, y], "sprite": sprite, "name": title, "title": title, "text": text}


BELLOWS_TEXTS = {"ok": "", "done_text": "The four bellows breathe together. The forge roars, and far above a seal on the Heart Seal glows.",
                 "solved_text": "The bellows already sang for you.",
                 "wrong_text": "The bellows wheeze and fall still. The Bellows Song must start again from the first verse."}


def bellows(x, y, key, step, ok):
    return {"type": "mechanism", "pos": [x, y], "sprite": "forge_bellows", "name": "%s Bellows" % key.capitalize(), "key": "bellows_" + key,
            "puzzle": "sunken_forge.bellows", "step": step, "steps": 4, "share": 8, "ok_text": ok,
            "done_text": BELLOWS_TEXTS["done_text"], "solved_text": BELLOWS_TEXTS["solved_text"], "wrong_text": BELLOWS_TEXTS["wrong_text"]}


OBJECTS = [
    # ---- A: entrance
    sign(36, 46, "forge_plaque", "Smith's Warning",
         "Words punched into the iron: \"This is the Forge of the Mountain. The Foundry below, two bellows galleries to the sides, a gallery on top. Our thralls keep the fires; they do not tire.\"\n\n"
         "\"The Quench Hall lies in the middle. Beyond the upper gallery is the Heart Gate, and behind it our lord's hall.\""),
    sign(44, 46, "forge_ledger", "The Smiths' Ledger (torn)",
         "An iron-bound ledger, its last pages torn out. The first half of a page reads: \"To wake the great forge, sing the Bellows Song. First the FOUNDRY's bellows wakes the fire. Then the WEST gallery breathes...\"\n\n"
         "The rest is torn away. Someone scratched in the margin: \"the other half is kept in the Quench Hall, by the altar\"."),
    {"type": "gate", "pos": [48, 49], "sprite": "forge_side_door", "name": "Side Door", "a": [47, 49], "b": [49, 49],
     "requires_any": ["flag:sunken_forge.shortcut"],
     "denied": "A heavy iron door, barred from the other side. Only those who beat the Forgelord know how it opens."},
    {"type": "portal", "pos": [55, 49], "sprite": "forge_portal", "name": "Forge Portal", "to_map": "sunken_forge", "to_pos": [65, 7],
     "requires_any": ["flag:sunken_forge.shortcut"], "denied": "The ring of iron stays cold for you."},
    # ---- B: the Foundry
    bellows(30, 32, "foundry", 1, "The Foundry's bellows heaves, and the grates glow brighter."),
    sign(7, 40, "forge_plaque", "Foundry Rota",
         "Shifts of thralls listed by number. Under them, in a hurried hand: \"The galleries each have their bellows, on their far walls: the west one by the west wall, the east one by the east wall.\""),
    # ---- C: the bellows galleries
    bellows(5, 16, "west", 2, "The west gallery's bellows breathes out a gust of sparks."),
    bellows(75, 16, "east", 3, "The east gallery's bellows answers with a roar."),
    # ---- D: the Quench Hall
    {"type": "altar", "pos": [40, 18], "sprite": "quench_altar", "name": "Quench Altar", "key": "quench_altar",
     "flag": "sunken_forge.quench", "share": 8,
     "needs": [{"id": "slag_ingot", "count": 3}, {"id": "ember_essence", "count": 3}, {"id": "basalt_core", "count": 2}],
     "done_text": "The basin hisses as the rite is done: slag, ember and stone sink into it and the iron sings. Far above, the Heart Gate unbars itself.",
     "lit_text": "The quench altar already steams for you."},
    sign(37, 18, "forge_ledger", "The Quenching Rite",
         "A smith's note pinned to the lectern: \"The Heart Gate opens to those who quench what the forge makes. Three ingots of slag from the thralls, three essences from the wraiths that were our brothers, two cores of the basalt the sentinels are made of. All at once, or the basin spits them back.\""),
    bellows(34, 27, "quench", 4, "The Quench Hall's bellows breathes, and the altar's basin steams."),
    sign(46, 27, "forge_ledger", "The Smiths' Ledger (second half)",
         "The torn half of the page: \"...Then the EAST gallery answers. Last the QUENCH bellows breathes, and the Heart Seal hears the song.\"\n\n"
         "Under it: \"Foundry, west, east, quench. Wake them in that order, or the bellows fall still.\""),
    # ---- the upper gallery / E: the Heart Hall
    {"type": "gate", "pos": [40, 9], "sprite": "forge_iron_gate", "name": "Heart Gate", "a": [40, 10], "b": [40, 8],
     "requires": ["flag:sunken_forge.quench"],
     "denied": "An iron gate with an empty quench bowl in its lock. Words punched above it: \"Quench first.\""},
    {"type": "seal", "pos": [56, 5], "sprite": "heart_seal", "name": "Heart Seal", "a": [55, 5], "b": [57, 5],
     "flag": "sunken_forge.heart", "requires": ["flag:sunken_forge.quench", "flag:sunken_forge.bellows"],
     "labels": {"flag:sunken_forge.quench": "the Quenching Rite", "flag:sunken_forge.bellows": "the Bellows Song"},
     "denied": "Two sockets are punched in the Heart Seal.",
     "done_text": "Rite and song meet in the seal. It glows white, splits down the middle and the door swings open. Behind it, something beats."},
    sign(52, 7, "forge_plaque", "The Smiths' Oath", "\"No one passes the Heart Seal without the Quenching Rite and the Bellows Song. So swore the smiths, and so they are bound.\""),
    # ---- F: the lever room: the Forgelord's lever (bosses.json names its plates, exit and PZ)
    {"type": "boss_lever", "pos": [74, 5]},
    {"type": "portal", "pos": [59, 7], "sprite": "forge_portal", "name": "Way Out", "to_map": "sunken_forge", "to_pos": [40, 51],
     "denied": "", "no_battle": False},
    sign(66, 3, "forge_plaque", "The Lord's Anvil", "A great anvil hammered flat into the wall, a heart punched into it. Pull the lever with your group standing on the plates; the Forgelord takes one group at a time."),
]

CHASE = {"lose_distance": 14, "give_up_ms": 7000, "max_chase": 45, "catch_up": 0.8}


def sp(sid, mon, x, y, r, n, resp):
    return {"id": "sunken_forge_" + sid, "monster": mon, "center": [x, y], "radius": r, "count": n, "respawn_seconds": resp}


SPAWNS = [
    # B: the Foundry (solo): a loop round each furnace block, a sentinel pair over the grates
    sp("fd_w", "forge_thrall", 9, 36, 2, 2, 90), sp("fd_w_n", "ember_wraith", 19, 32, 2, 1, 90), sp("fd_w_s", "forge_thrall", 19, 41, 2, 1, 90),
    sp("fd_e", "forge_thrall", 71, 36, 2, 2, 90), sp("fd_e_n", "ember_wraith", 61, 32, 2, 1, 90), sp("fd_e_s", "forge_thrall", 61, 41, 2, 1, 90),
    sp("fd_mid", "obsidian_sentinel", 40, 40, 1, 2, 100), sp("fd_mid_n", "ember_wraith", 40, 33, 2, 1, 90),
    # C: the bellows galleries (team): dense, melee + ranged + salamanders
    sp("gw_n", "forge_thrall", 10, 17, 3, 3, 130), sp("gw_wr", "ember_wraith", 22, 17, 3, 2, 130),
    sp("gw_sal", "magma_salamander", 16, 26, 3, 2, 140), sp("gw_s", "forge_thrall", 24, 26, 2, 2, 130),
    sp("ge_n", "forge_thrall", 70, 17, 3, 3, 130), sp("ge_wr", "ember_wraith", 58, 17, 3, 2, 130),
    sp("ge_sal", "magma_salamander", 64, 26, 3, 2, 140), sp("ge_s", "forge_thrall", 56, 26, 2, 2, 130),
    # the upper gallery
    sp("up_w", "forge_thrall", 22, 11, 3, 1, 120), sp("up_e", "forge_thrall", 58, 11, 3, 1, 120),
    # D: the Quench Hall (the carriers of the rite's ingredients)
    sp("qh_wr", "ember_wraith", 36, 26, 2, 2, 150), sp("qh_thr", "forge_thrall", 44, 26, 2, 1, 150),
    # E: the Heart Hall (needs the rite): the strongest
    sp("hh_w", "forge_thrall", 30, 5, 2, 2, 120), sp("hh_e", "forge_thrall", 50, 5, 2, 2, 120),
    sp("hh_wr", "ember_wraith", 40, 7, 1, 2, 120), sp("hh_sen", "obsidian_sentinel", 43, 7, 1, 1, 130),
]


def walkable(c):
    return TILES[c].get("walkable", False)


def check(g, objects):
    """Every floor tile reachable from the entrance once every gate is open (gates and seals stand
    on floor), nothing on a spawn centre, objects on walkable tiles."""
    start = (40, 51)
    seen = {start}
    q = deque([start])
    while q:
        x, y = q.popleft()
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            n = (x + dx, y + dy)
            if n not in seen and 0 <= n[0] < W and 0 <= n[1] < H and walkable(g.at(*n)):
                seen.add(n)
                q.append(n)
    lost = [(x, y) for y in range(H) for x in range(W) if walkable(g.at(x, y)) and (x, y) not in seen]
    assert not lost, ("unreachable", lost[:10])
    taken = {tuple(o["pos"]) for o in objects}
    for s in SPAWNS:
        c = tuple(s["center"])
        assert walkable(g.at(*c)) and c not in taken, ("spawn centre", s["id"])
    for o in objects:
        assert walkable(g.at(*o["pos"])), ("object on a blocking tile", o["name"] if "name" in o else o["type"], o["pos"])


def build():
    g = forge()
    check(g, OBJECTS)
    data = {
        "id": "sunken_forge", "name": "Sunken Forge", "area_type": "dungeon", "width": W, "height": H,
        "spawn_point": [40, 51], "ambient": [0.62, 0.5, 0.46],
        "npcs": [],
        "objects": OBJECTS,
        "teleports": [{"pos": [40, 54], "to_map": "magma_depths", "to_pos": [77, 30]}],
        "spawns": SPAWNS,
        "monster_block": [[33, 45, 47, 54], [48, 46, 55, 52]],
        "chase": CHASE,
        "torch": {"sprite": "wall_torch", "color": [1.0, 0.62, 0.3]},
        "decor": [{"sprite": sid, "x": x, "y": y, "w": 1, "h": 1} for (sid, x, y) in PROPS]
                 + [{"sprite": "forge_furnace", "x": x, "y": y, "w": 1, "h": 1} for (x, y) in FURNACES],
        "rows": g.rows(),
    }
    with open(os.path.join(MAPS, "sunken_forge.json"), "w", encoding="utf-8", newline="\n") as f:
        json.dump(data, f, indent=2, ensure_ascii=False)
        f.write("\n")


def lair():
    """The Forgelord's hall: the Orc Chief's arena (same playable floor, so the boss's fairness
    rules and the telegraph marks read the same), in forge stone: calm flagstones in the middle,
    a ring of raised slabs along the walls, furnaces and braziers on the wall fronts, an anvil
    behind the boss where the war altar stood (off its row and column)."""
    src = json.load(open(os.path.join(MAPS, "orc_lair.json"), encoding="utf-8"))
    sub = {"7": WALL, "}": FLOOR, "|": FLOOR, "`": DAIS}          # a calm floor: every mark reads
    rows = ["".join(sub.get(c, c) for c in r) for r in src["rows"]]
    decor = [("brazier", 2, 1), ("forge_furnace", 8, 1), ("brazier", 11, 1), ("forge_furnace", 14, 1), ("brazier", 17, 1),
             ("forge_furnace", 20, 1), ("brazier", 25, 1), ("brazier", 26, 6), ("brazier", 26, 14), ("brazier", 1, 5),
             ("brazier", 1, 15)]
    for (_sid, x, y) in decor:
        assert rows[y][x] == WALL, (x, y)
    decor_out = [{"sprite": sid, "x": x, "y": y, "w": 1, "h": 1} for (sid, x, y) in decor]
    for d in src.get("decor", []):
        if d["sprite"] == "war_altar":
            decor_out.append(dict(d, sprite="forge_anvil"))
    data = {"id": "forgelord_lair", "name": "The Forgelord's Hall", "area_type": "boss", "width": src["width"], "height": src["height"],
            "spawn_point": [5, 10], "npcs": [], "objects": [],
            "teleports": [{"pos": [3, 10], "to_map": "sunken_forge", "to_pos": [65, 7]}], "spawns": [],
            "torch": {"sprite": "wall_torch", "color": [1.0, 0.6, 0.28]}, "ambient": [0.66, 0.5, 0.46],
            "decor": decor_out, "rows": rows}
    with open(os.path.join(MAPS, "forgelord_lair.json"), "w", encoding="utf-8", newline="\n") as f:
        json.dump(data, f, indent=2, ensure_ascii=False)
        f.write("\n")


def gate():
    """The Magma Depths' sealed gate becomes the Forge Gate: a portal into the forge for whoever
    carries Tamsin's forgemark (quest forge_mark), the sign beside it rewritten."""
    path = os.path.join(MAPS, "magma_depths.json")
    d = json.load(open(path, encoding="utf-8"))
    rows = [list(r) for r in d["rows"]]
    rows[30][78] = "Ê"
    d["rows"] = ["".join(r) for r in rows]
    objs = [o for o in d["objects"] if o.get("key") != "forge_gate" and not (o.get("type") == "sign" and o.get("pos") == [75, 31])]
    objs.append({"type": "portal", "pos": [78, 30], "sprite": "forge_gate", "name": "Forge Gate", "key": "forge_gate",
                 "to_map": "sunken_forge", "to_pos": [40, 51], "requires": ["quest:forge_mark"],
                 "denied": "A gate of black iron set into the rock, too hot to touch. A smith's mark is punched into its lock. Ranger Tamsin wants to know about this gate."})
    objs.append(sign(75, 31, "signpost", "The Forge Gate",
                     "A gate of black iron set into the rock. Behind it something beats like a great heart, and with every beat the iron glows. "
                     "A smith's mark is punched into the lock: the same mark as on the sentinels' cores."))
    d["objects"] = objs
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        json.dump(d, f, indent=2, ensure_ascii=False)
        f.write("\n")


def crater_marker():
    """A hunters' marker beside the crater mouth on the Ashfall Peaks (D-130): a player of level
    55 learns there that the forge exists and who knows the way, before walking past its gate."""
    path = os.path.join(MAPS, "ashfall_peaks.json")
    d = json.load(open(path, encoding="utf-8"))
    d["objects"] = [o for o in d["objects"] if o.get("key") != "forge_marker"]
    m = sign(45, 13, "signpost", "Hunters' Marker",
             "Scratched into a charred post by hunters: \"Below: the Magma Caverns, then the Magma Depths. At the bottom of the "
             "depths, an iron gate with a smith's mark, and something beating behind it. Ranger Tamsin knows how it opens. "
             "Level 55 and up, and go in a group.\"")
    m["key"] = "forge_marker"
    d["objects"].append(m)
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        json.dump(d, f, indent=2, ensure_ascii=False)
        f.write("\n")


if __name__ == "__main__":
    build()
    lair()
    gate()
    crater_marker()
    print("sunken_forge.json, forgelord_lair.json and the Magma Depths' Forge Gate written")
