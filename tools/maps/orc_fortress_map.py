"""Orc Fortress (Update 2.0, D-084, docs/DUNGEONS.md): writes resources/maps/orc_fortress.json
and adds the fortress gatehouse to resources/maps/bramble_hills.json.

    PYTHONUTF8=1 python tools/maps/orc_fortress_map.py

The JSON it writes is the map the game loads (it can be hand-edited afterwards). Layout, top
to bottom (84 x 70):

  E  Guard Hall (y 3-9)            F  Lever room (x 60-74, PZ)  <- Chief's Seal door
  ---- Tribute Gate (needs the war altar) ----
  North Gallery (y 11-13): connects both halls (the main loop)
  C  West Barracks (x 4-30)   D  Ritual Chambers (x 35-49)   C  East Barracks (x 54-80)
  B  War Yard (y 37-51): two short solo loops around barricade blocks
  A  Entrance hall (y 56-66), side door -> shortcut room -> portal to the lever room

Main loop: Yard -> West Barracks -> Gallery -> East Barracks -> Yard (both ways).
"""
import json
import os

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
MAPS = os.path.join(ROOT, "resources", "maps")
W, H = 84, 70
WALL, FLOOR, STONE = "7", "6", "d"
# Art Pass 3.1 (D-090): one floor material per sector (tools/art/fort_ground_art.py)
PLANKS, ASHLAR, RITUAL, DAIS = "{", "}", "|", "`"
PROP = "'"                                       # blocking tile under a map decor prop (shows the floor around it)

# Occupation props (Art Pass 3.1, audit B3): small compositions at the edges of each sector,
# never on a passage, a loop or a spawn centre (tests/unit/test_orc_fortress.gd, BFS).
PROPS = [
    # west barracks: pallets along the north wall, a fire, stores, a captive's cage, the smithy
    ("orc_bedroll", 19, 15), ("orc_bedroll", 21, 15), ("orc_bedroll", 23, 15), ("orc_bedroll", 25, 15),
    ("orc_campfire", 28, 16), ("orc_sacks", 29, 15), ("orc_barrel", 30, 15),
    ("orc_crate", 4, 21), ("orc_cage", 4, 24),
    ("orc_anvil", 24, 32), ("orc_barrel", 25, 32), ("orc_spears", 26, 32),
    # east barracks
    ("orc_bedroll", 56, 15), ("orc_bedroll", 58, 15), ("orc_bedroll", 60, 15), ("orc_bedroll", 62, 15),
    ("orc_barrel", 64, 15), ("orc_campfire", 58, 17), ("orc_shield_pile", 80, 18), ("orc_cage", 80, 24),
    ("orc_anvil", 59, 32), ("orc_crate", 60, 32),
    # ritual chambers: the shamans' cauldron and a trophy pole
    ("orc_cauldron", 48, 27), ("orc_trophy_pole", 36, 27),
    # war yard corners: stores, a cage, piled shields, a rack of spears
    ("orc_crate", 6, 37), ("orc_barrel", 8, 37), ("orc_shield_pile", 6, 48), ("orc_cage", 6, 51),
    ("orc_crate", 78, 37), ("orc_barrel", 76, 37), ("orc_spears", 78, 48), ("orc_trophy_pole", 78, 51),
    # guard hall: spear stacks by the racks, shields in the corners
    ("orc_spears", 33, 3), ("orc_spears", 51, 3), ("orc_shield_pile", 28, 6), ("orc_shield_pile", 56, 4),
    # entrance hall: stores by the way out
    ("orc_barrel", 36, 66), ("orc_crate", 48, 66), ("orc_sacks", 47, 66),
]
BANNER, RACK, BARRICADE, BRAZIER, BONES = "1", "2", "3", "4", "5"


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


def fortress():
    g = Grid(W, H, WALL)
    # ---- A: entrance hall + exit + side door room
    g.rect(33, 56, 51, 66, FLOOR)
    g.rect(41, 67, 43, 67, FLOOR)                 # the way out (teleport at 42,67)
    g.rect(40, 52, 44, 55, FLOOR)                 # corridor up to the yard
    g.rect(54, 57, 58, 63, ASHLAR)                # shortcut room (behind the side door at 52,60)
    g.put(53, 60, ASHLAR); g.put(52, 60, ASHLAR)  # the side door stands at 52,60
    for x, y in [(34, 57), (50, 57), (34, 65), (50, 65)]:
        g.put(x, y, BRAZIER)
    for x in (36, 38, 46, 48):
        g.put(x, 56, BANNER)
    g.put(34, 61, BONES); g.put(50, 62, RACK)
    # ---- B: war yard
    g.rect(6, 37, 78, 51, FLOOR)
    for (bx0, by0, bx1, by1) in [(16, 42, 24, 46), (60, 42, 68, 46)]:   # solo loops: barricade blocks
        g.rect(bx0, by0, bx1, by1, WALL)
        for x in range(bx0, bx1 + 1):
            g.put(x, by0 - 1, BARRICADE) if x % 2 == 0 else None
        g.put(bx0 + 4, by0 - 1, FLOOR)
    for x in range(30, 55, 6):                    # weapon racks and braziers along the yard
        g.put(x, 51, RACK)
        g.put(x + 3, 37, BRAZIER)
    g.put(7, 50, BONES); g.put(77, 50, BONES); g.put(7, 38, BANNER); g.put(77, 38, BANNER)
    # passages from the yard north (west hall, ritual chambers, east hall)
    g.rect(9, 33, 14, 36, FLOOR)
    g.rect(40, 33, 44, 36, RITUAL)
    g.rect(70, 33, 75, 36, FLOOR)
    # ---- C: barracks halls, with pillars
    for (hx0, hx1) in [(4, 30), (54, 80)]:
        g.rect(hx0, 15, hx1, 32, PLANKS)
        for px in range(hx0 + 5, hx1 - 2, 7):
            for py in (19, 26):
                g.rect(px, py, px + 1, py + 1, WALL)
        g.put(hx0 + 2, 31, RACK); g.put(hx1 - 2, 31, RACK)
        g.put(hx0 + 13, 15, BRAZIER); g.put(hx0 + 14, 32, BONES)
    # ---- north gallery (top of the main loop)
    g.rect(4, 11, 80, 13, ASHLAR)
    g.rect(9, 14, 14, 14, ASHLAR)
    g.rect(70, 14, 75, 14, ASHLAR)
    for x in (20, 32, 52, 64):
        g.put(x, 11, BANNER)
    # ---- D: ritual chambers (dark stone)
    g.rect(35, 17, 49, 32, RITUAL)
    g.rect(40, 14, 44, 16, RITUAL)                # from the gallery
    g.rect(41, 18, 43, 20, DAIS)                  # altar dais (3.1.1: its own dressed slabs)
    for x, y in [(37, 18), (47, 18), (37, 31), (47, 31)]:
        g.put(x, y, BRAZIER)
    g.rect(38, 24, 39, 25, WALL); g.rect(45, 24, 46, 25, WALL)    # ritual pillars
    g.put(36, 22, BONES); g.put(48, 22, BONES)
    # ---- E: guard hall + Tribute Gate (42,10)
    g.rect(28, 3, 56, 9, ASHLAR)
    g.put(42, 10, ASHLAR)                         # the gate object stands here
    for x in (30, 54):
        g.put(x, 3, BANNER)
    g.put(36, 3, RACK); g.put(48, 3, RACK); g.put(29, 9, BRAZIER); g.put(55, 9, BRAZIER)
    g.rect(35, 5, 36, 6, WALL); g.rect(48, 5, 49, 6, WALL)
    # ---- F: lever room + Chief's Seal (58,6)
    g.rect(60, 3, 74, 9, ASHLAR)
    g.put(58, 6, ASHLAR); g.put(57, 6, ASHLAR); g.put(59, 6, ASHLAR)
    for (_sid, x, y) in PROPS:
        assert g.at(x, y) in (FLOOR, PLANKS, ASHLAR, RITUAL, DAIS), "prop on %s at %d,%d" % (g.at(x, y), x, y)
        g.put(x, y, PROP)
    g.put(60, 3, BANNER); g.put(74, 3, BANNER); g.put(60, 9, BRAZIER); g.put(74, 9, BRAZIER)
    return g


def sign(x, y, sprite, title, text):
    return {"type": "sign", "pos": [x, y], "sprite": sprite, "name": title, "title": title, "text": text}


OBJECTS = [
    # ---- A: entrance
    sign(39, 58, "orc_tablet", "Scout's Warning",
         "Carved under the orc marks, in a Hollowmere hand: \"The Hold is a ring. The yard below, two barracks to the sides, a gallery on top. Pull them round the ring and they follow; the archers keep their distance.\"\n\n"
         "\"Their shamans and brutes guard a dark chamber in the middle. Beyond the gallery there is an iron gate no blade opens.\""),
    sign(36, 64, "orc_tablet", "The War Chant (broken)",
         "A stone tablet, cracked in two. The upper half reads: \"The HORN wakes the sleeping clans. Then the AXE is raised...\"\n\n"
         "The rest lies broken off. Someone scratched under it: \"the other half went to the shamans' chamber\"."),
    {"type": "gate", "pos": [52, 60], "sprite": "orc_side_door", "name": "Side Door", "a": [51, 60], "b": [53, 60],
     "requires_any": ["flag:orc_fortress.shortcut"],
     "denied": "A heavy side door, barred from the other side. Only those who beat the Orc Chief know how it opens."},
    {"type": "portal", "pos": [57, 60], "sprite": "orc_portal", "name": "War Portal", "to_map": "orc_fortress", "to_pos": [65, 8],
     "requires_any": ["flag:orc_fortress.shortcut"], "denied": "The portal stays dark for you."},
    # ---- B: war yard
    {"type": "mechanism", "pos": [42, 39], "sprite": "orc_totem_banner", "name": "Banner Totem", "key": "banner",
     "puzzle": "orc_fortress.chant", "step": 4, "steps": 4, "share": 8,
     "ok_text": "The banner totem cracks like cloth in the wind.", "done_text": "The four totems sing the War Chant together. A seal on the Chief's door glows.",
     "solved_text": "The totems already sang for you.", "wrong_text": "The totems fall silent. The War Chant must start again from the first verse."},
    sign(8, 48, "orc_banner_sign", "Torn Banner", "Orc letters painted in blood: \"Strong ones stand in the yard. Strongest guard the Chief.\" A Hollowmere scout added: \"Fight them where the walls cover your back.\""),
    # ---- C: barracks
    {"type": "mechanism", "pos": [5, 16], "sprite": "orc_totem_horn", "name": "Horn Totem", "key": "horn",
     "puzzle": "orc_fortress.chant", "step": 1, "steps": 4, "share": 8,
     "ok_text": "A low horn note rolls through the barracks.", "done_text": "The four totems sing the War Chant together. A seal on the Chief's door glows.",
     "solved_text": "The totems already sang for you.", "wrong_text": "The totems fall silent. The War Chant must start again from the first verse."},
    {"type": "mechanism", "pos": [79, 16], "sprite": "orc_totem_axe", "name": "Axe Totem", "key": "axe",
     "puzzle": "orc_fortress.chant", "step": 2, "steps": 4, "share": 8,
     "ok_text": "Iron rings as the carved axe trembles.", "done_text": "The four totems sing the War Chant together. A seal on the Chief's door glows.",
     "solved_text": "The totems already sang for you.", "wrong_text": "The totems fall silent. The War Chant must start again from the first verse."},
    sign(8, 31, "orc_tablet", "Barracks Roster", "Scratched tallies and orc names. At the bottom, a crude drawing: a horn on the west wall of the west barracks, an axe on the east wall of the east barracks."),
    # ---- D: ritual chambers
    {"type": "altar", "pos": [42, 19], "sprite": "war_altar", "name": "War Altar", "key": "war_altar",
     "flag": "orc_fortress.altar", "share": 8,
     "needs": [{"id": "orc_tusk", "count": 5}, {"id": "shaman_fetish", "count": 1}, {"id": "brute_collar", "count": 1}],
     "done_text": "The war altar drinks the tribute and bursts into red flame. Far above, the Tribute Gate unbars itself.",
     "lit_text": "The war altar already burns for you."},
    sign(39, 19, "orc_lectern", "Tribute of War",
         "A shaman's book lies open on a bone lectern: \"Feed the war altar as the old chiefs did: five tusks from our warriors, the fetish of a shaman, the iron collar of a brute. Then the gate of the Guard opens to the worthy.\"\n\n"
         "\"Shamans keep their fetish close; brutes wear their collar until they die.\""),
    {"type": "mechanism", "pos": [36, 30], "sprite": "orc_totem_skull", "name": "Skull Totem", "key": "skull",
     "puzzle": "orc_fortress.chant", "step": 3, "steps": 4, "share": 8,
     "ok_text": "The skull totem's eyes flicker with green fire.", "done_text": "The four totems sing the War Chant together. A seal on the Chief's door glows.",
     "solved_text": "The totems already sang for you.", "wrong_text": "The totems fall silent. The War Chant must start again from the first verse."},
    sign(48, 29, "orc_tablet", "The War Chant (lower half)",
         "The other half of the broken tablet: \"...Then the SKULL of the foe is laid down. Last, the BANNER rises over the Hold, and the Chief's door hears the chant.\"\n\n"
         "Under it: \"Horn, axe, skull, banner. Sound them in that order, or the totems fall silent.\""),
    # ---- gallery / E: guard hall
    {"type": "gate", "pos": [42, 10], "sprite": "orc_iron_gate", "name": "Tribute Gate", "a": [42, 11], "b": [42, 9],
     "requires": ["flag:orc_fortress.altar"],
     "denied": "An iron gate with an empty fire bowl in its lock. Words burnt above it: \"Tribute first.\""},
    {"type": "seal", "pos": [58, 6], "sprite": "chief_seal", "name": "Chief's Seal", "a": [57, 6], "b": [59, 6],
     "flag": "orc_fortress.seal", "requires": ["flag:orc_fortress.altar", "flag:orc_fortress.chant"],
     "labels": {"flag:orc_fortress.altar": "the war altar's flame", "flag:orc_fortress.chant": "the War Chant"},
     "denied": "Two sockets are carved in the Chief's Seal.",
     "done_text": "Flame and chant meet in the seal. It splits down the middle and the door swings open."},
    sign(50, 8, "orc_tablet", "Guard's Oath", "\"No one passes the Chief's Seal without the altar's flame and the War Chant. So swore the Guard.\""),
    # ---- F: lever room: the Orc Chief's lever (bosses.json names its plates, exit and PZ)
    {"type": "boss_lever", "pos": [73, 6]},
    {"type": "portal", "pos": [61, 8], "sprite": "orc_portal", "name": "Way Out", "to_map": "orc_fortress", "to_pos": [42, 64],
     "denied": "", "no_battle": False},
    sign(66, 3, "orc_banner_sign", "The Chief's Banner", "The crowned skull of the Orc Chief, painted over a hundred tallies. Pull the lever with your group standing on the plates; the Chief takes one group at a time."),
]

CHASE = {"lose_distance": 14, "give_up_ms": 7000, "max_chase": 45, "catch_up": 0.8}


def sp(sid, mon, x, y, r, n, resp):
    return {"id": "orc_fortress_" + sid, "monster": mon, "center": [x, y], "radius": r, "count": n, "respawn_seconds": resp}


SPAWNS = [
    # B: war yard (solo): a few warriors per loop, one archer, guards in the middle
    sp("yard_w", "orc", 11, 44, 3, 3, 90), sp("yard_w_arch", "orc_archer", 20, 49, 2, 1, 90),
    sp("yard_e", "orc", 73, 44, 3, 3, 90), sp("yard_e_arch", "orc_archer", 64, 49, 2, 1, 90),
    sp("yard_mid", "orc_guard", 42, 45, 3, 2, 100), sp("yard_gate", "orc", 42, 49, 2, 2, 90),
    # C: barracks (team): dense, melee + ranged + a shaman
    sp("west_n", "orc", 10, 22, 3, 3, 130), sp("west_guard", "orc_guard", 22, 22, 3, 2, 140),
    sp("west_arch", "orc_archer", 16, 29, 3, 2, 130), sp("west_sham", "orc_shaman", 26, 29, 2, 1, 150),
    sp("west_s", "orc", 8, 29, 2, 2, 130),
    sp("east_n", "orc", 74, 22, 3, 3, 130), sp("east_guard", "orc_guard", 62, 22, 3, 2, 140),
    sp("east_arch", "orc_archer", 68, 29, 3, 2, 130), sp("east_sham", "orc_shaman", 58, 29, 2, 1, 150),
    sp("east_s", "orc", 76, 29, 2, 2, 130),
    # gallery
    sp("gal_w", "orc", 22, 12, 3, 1, 120), sp("gal_e", "orc", 62, 12, 3, 1, 120),
    # D: ritual chambers (carriers of the ritual items)
    sp("rit_sham", "orc_shaman", 40, 27, 3, 2, 150), sp("rit_brute", "orc_brute", 45, 28, 2, 1, 160),
    # E: guard hall (needs the altar): the strongest
    sp("guard_w", "orc_brute", 32, 6, 2, 2, 120), sp("guard_mid", "orc_guard", 42, 5, 3, 3, 110),
    sp("guard_e", "orc_brute", 52, 6, 2, 1, 120), sp("guard_arch", "orc_archer", 44, 8, 2, 1, 110),
]


def build():
    g = fortress()
    data = {
        "id": "orc_fortress", "name": "Orc Fortress", "area_type": "dungeon", "width": W, "height": H,
        "spawn_point": [42, 64],
        "npcs": [],
        "objects": OBJECTS,
        "teleports": [{"pos": [42, 67], "to_map": "bramble_hills", "to_pos": [9, 50]}],
        "spawns": SPAWNS,
        "monster_block": [[33, 56, 51, 66], [53, 57, 58, 63], [41, 67, 43, 67]],
        "chase": CHASE,
        "decor": [{"sprite": sid, "x": x, "y": y, "w": 1, "h": 1} for (sid, x, y) in PROPS],
        "rows": g.rows(),
    }
    with open(os.path.join(MAPS, "orc_fortress.json"), "w", encoding="utf-8", newline="\n") as f:
        json.dump(data, f, indent=2, ensure_ascii=False)
        f.write("\n")


def gatehouse():
    """The fortress gate in the south-west of Bramble Hills (Art Pass 3.1, D-090: audit B4).

    The Fortress Gate (9,45), the quest's reach point (9,47), the fortress exit (9,50) and the
    scout's marker (7,50) keep their places. Around them:
      - the fortress itself NORTH of the gate, set against a cliff: a back wall whose front shows
        over an inner bailey (banners, a brazier), then the front wall with the gate, so the
        player approaching from the south faces the wall fronts (depth: two wall faces);
      - two towers stepping forward on each side of the gate;
      - a forecourt of trodden earth closed by a palisade of stakes, open to the south, with
        braziers and war banners framing the gate and trophies along the palisade;
      - the trail leaves the road east of the fortress and comes round to the forecourt from
        the south, between braziers and bone trophies, so the gate is seen front-on.
    Everything added is decor or wall (no new interaction)."""
    path = os.path.join(MAPS, "bramble_hills.json")
    d = json.load(open(path, encoding="utf-8"))
    rows = [list(r) for r in d["rows"]]

    def put(x, y, ch):
        rows[y][x] = ch

    def rect(x0, y0, x1, y1, ch):
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                rows[y][x] = ch
    # clear the old gatehouse and its trail (older versions of this generator)
    for y in range(31, 58):
        for x in range(3, 18):
            if rows[y][x] in "7613452:":
                rows[y][x] = "."
    # the cliff the fortress is set against (masses of rock, never single tiles)
    rect(3, 35, 15, 36, "r")
    put(2, 35, "T"); put(16, 35, "T"); put(16, 36, "r")
    # back wall, inner bailey, front wall with the gate
    rect(3, 37, 15, 40, WALL)
    rect(4, 41, 14, 44, FLOOR)                     # inner bailey (seen over the front wall)
    put(5, 42, BANNER); put(13, 42, BANNER); put(9, 42, BRAZIER); put(4, 44, RACK); put(14, 44, BONES)
    rect(3, 41, 3, 45, WALL); rect(15, 41, 15, 45, WALL)
    rect(3, 45, 15, 45, WALL)                      # the front wall: one course, the gate in it
    put(9, 45, FLOOR)                              # the gate object stands here
    # two towers stepping forward beside the gate
    rect(5, 46, 6, 47, WALL); rect(12, 46, 13, 47, WALL)
    # forecourt: trodden earth inside a palisade of stakes, open to the south
    rect(4, 48, 14, 53, FLOOR); rect(7, 46, 11, 47, FLOOR)
    put(4, 46, FLOOR); put(4, 47, FLOOR); put(14, 46, FLOOR); put(14, 47, FLOOR)
    for y in range(46, 55):
        put(3, y, BARRICADE); put(15, y, BARRICADE)
    for x in range(3, 16):
        if x not in (8, 9, 10):
            put(x, 54, BARRICADE)
    rect(8, 54, 10, 54, FLOOR)
    put(7, 46, BANNER); put(11, 46, BANNER)        # war banners flanking the gate
    put(4, 48, BRAZIER); put(14, 48, BRAZIER)      # braziers before the towers
    put(4, 53, BONES); put(14, 51, RACK)           # trophies against the palisade
    # the trail: off the road east of the fortress, round to the forecourt from the south
    for y in range(31, 57):
        put(18, y, ":")
    for x in range(9, 19):
        put(x, 56, ":")
    put(9, 55, ":")
    put(8, 55, BRAZIER); put(10, 55, BRAZIER)      # fires at the opening
    put(13, 55, BONES); put(17, 50, BANNER); put(17, 42, BANNER)   # warning trophies along the trail
    d["rows"] = ["".join(r) for r in rows]
    objs = [o for o in d.get("objects", []) if o.get("key") not in ("fortress_gate", "fortress_marker")
            and not (o.get("type") == "sign" and o.get("pos") == [7, 50])]   # an older keyless copy of the marker
    objs.append({"type": "portal", "pos": [9, 45], "sprite": "orc_fortress_gate", "name": "Fortress Gate", "key": "fortress_gate",
                 "to_map": "orc_fortress", "to_pos": [42, 64], "requires": ["quest:fortress_open"],
                 "denied": "A huge iron gate set in the cliff, its lock shaped like an orc horn. Captain Brannoc in Hollowmere wants to know about this place."})
    objs.append({"type": "sign", "pos": [7, 50], "sprite": "orc_tablet", "name": "Scout's Marker", "key": "fortress_marker", "title": "Scout's Marker",
                 "text": "A Hollowmere scout's marker: \"Orc fortress beyond this gate. The orcs open it with a horn call. Report to Captain Brannoc.\""})
    d["objects"] = objs
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        json.dump(d, f, indent=2, ensure_ascii=False)
        f.write("\n")


def lair():
    """The Orc Chief's arena (Art Pass 3.1, audit B5): fortress walls, worked stone in the middle
    (calm, so every telegraph mark reads), a ring of dark ritual stone along the walls. The
    PLAYABLE FLOOR IS UNCHANGED (same walkable tiles, so the boss's fairness rules and its tests
    see the same room): braziers, banners and trophies stand on the wall tiles and lean on the
    wall fronts (map decor on tiles that already block). The way in, the teleport and the spawn
    point are those of resources/maps/orc_lair.json."""
    path = os.path.join(MAPS, "orc_lair.json")
    d = json.load(open(path, encoding="utf-8"))
    w, h = d["width"], d["height"]
    rows = [list(r) for r in d["rows"]]
    for y in range(h):
        for x in range(w):
            c = rows[y][x]
            if c == "D":
                rows[y][x] = WALL
            elif c in ("x", ASHLAR, RITUAL, PROP, BRAZIER, BANNER, BONES):
                ring = x in (2, w - 3) or y in (2, h - 3)
                rows[y][x] = RITUAL if ring else ASHLAR
    # decor on the walls (row 1 = the north wall's front, columns 1 / w-2 = the side walls)
    decor = [("brazier", 2, 1), ("orc_banner", 8, 1), ("orc_trophy_pole", 11, 1), ("orc_banner", 14, 1),
             ("orc_trophy_pole", 17, 1), ("orc_banner", 20, 1), ("brazier", w - 3, 1),
             ("orc_trophy_pole", w - 2, 6), ("orc_shield_pile", w - 2, 10), ("orc_trophy_pole", w - 2, 14),
             ("orc_spears", 1, 15), ("bone_pile", 1, 5)]
    for (_sid, x, y) in decor:
        assert rows[y][x] == WALL, (x, y)
    d["rows"] = ["".join(r) for r in rows]
    d["decor"] = [{"sprite": sid, "x": x, "y": y, "w": 1, "h": 1} for (sid, x, y) in decor]
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        json.dump(d, f, indent=2, ensure_ascii=False)
        f.write("\n")


# After running: re-save through the map editor's writer so the files are byte-identical to
# what the editor writes (tests/unit/test_map_editor.gd):
#   godot --headless --path . --script res://tools/resave_maps.gd -- orc_fortress bramble_hills
if __name__ == "__main__":
    build()
    gatehouse()
    lair()
    print("orc_fortress.json and the bramble_hills gatehouse written")
