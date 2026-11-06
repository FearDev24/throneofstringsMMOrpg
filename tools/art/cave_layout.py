"""Cave maps from a plan of chambers and tunnels (world plan item 2, round A25, 2026-10-25).

The owner asked for bigger caves with room to hunt, rotations for teams and more than one floor.
A plan names its chambers (noisy ovals), the tunnels between them (2-3 tiles wide, winding), an
optional chasm, the stairs to other floors and the spawns. From it this script draws:

  * walls everywhere, chambers and tunnels carved, a 3x3 majority smoothing (no 90-degree steps),
    any floor the entrance cannot reach walled up again;
  * moss (or ice) in soft patches, stalagmites and rocks hugging the walls, never in a tunnel;
  * the floor's stairs as portal objects, its spawns, its entrance teleport if it has one.

It checks that the spawn point reaches every spawn centre, stair and teleport.

Floors (all generated here):
  mossy_cave     B1, redrawn round: the same chambers, spawns and quest spot as before,
                 winding 3-tile tunnels instead of 1-tile corridors, a stair down in the NE hall
  mossy_depths   B2 (96x64): six halls in a ring around a chasm for team rotation (stonejaws,
                 skeletons, ashen ghouls), three solo pockets off the ring, a stair down
  crystal_hollow B3 (64x44): four halls in a ring and a great hall (hollow wraiths, glacier brutes)
  rimefall_grotto, rimefall_deep (A28): under Frostfen - a loop of small ice halls for one or two,
                 then six halls round a black lake for a party, and a wall of ice the Wyrm breathes behind
  goblin_warren, goblin_warren_deep (A29): east of the Bramble Hills - a loop of halls for one or two,
                 then four halls round the goblin warchief's hall
  sand_burrows, frayed_approach (A29): under the Sunscar - sandstone burrows for one or two, then a ring
                 of six halls round a fall where the burrows run into the top of the Frayed Ruins (party)

  python tools/art/cave_layout.py [ids...]
  godot --headless --path . --script res://tools/resave_maps.gd -- mossy_cave mossy_depths crystal_hollow
"""
import json
import math
import sys
from collections import deque

TILES = {t["symbol"]: t for t in json.load(open("resources/data/tiles.json", encoding="utf-8"))["tiles"]}
N4 = ((1, 0), (-1, 0), (0, 1), (0, -1))
WALL, FLOOR, CHASM = "C", "c", "¤"       # the chasm is shaped into ¦ (edge), § (rim), ¤ (deep)


def walkable(ch):
    return bool(TILES.get(ch, {}).get("walkable", False))


def hsh(x, y, s=0):
    return (((x * 73856093) ^ (y * 19349663) ^ (s * 83492791)) % 10007) / 10007.0


def noise(x, y, seed, scale):
    return (math.sin(x / scale + seed) + math.sin(y / (scale * 1.3) - seed * 0.7)
            + math.sin((x + y) / (scale * 0.8) + seed * 1.9)) / 3.0


def stair(pos, down, to_map, to_pos, kind="cave"):
    return {"type": "portal", "pos": list(pos), "sprite": "%s_stair_%s" % (kind, "down" if down else "up"),
            "name": "Stair Down" if down else "Stair Up", "to_map": to_map, "to_pos": list(to_pos),
            "no_battle": False, "denied": ""}


PLANS = {
    "mossy_cave": {
        "name": "Mossy Cave", "w": 64, "h": 44, "seed": 3, "spawn_point": (6, 22), "moss": "µ",
        "chambers": {"E": (8, 22, 4, 3.5), "G": (28, 12, 6, 5), "W": (39, 15, 4, 2.5), "NE": (54, 11, 5.5, 5),
                     "SE": (46, 29, 7, 6), "S": (40, 37, 5, 2.5), "R": (22, 34, 6, 4)},
        "tunnels": [("E", "G"), ("G", "W"), ("W", "NE"), ("NE", "SE"), ("SE", "S"), ("S", "R"), ("R", "E")],
        "teleports": [{"pos": [4, 22], "to_map": "greenwood", "to_pos": [86, 32]}],
        "keep_open": [(4, 22), (5, 22), (6, 22)],
        "fixed": {(54, 9): "&"},                          # the Woven Stone; the quest spot (54, 10) stands below it
        "objects": [stair((58, 14), True, "mossy_depths", (8, 31)),
                    {"type": "sign", "pos": [56, 12], "sprite": "signpost", "name": "Carved Warning", "title": "Carved Warning",
                     "text": "Scratched into the rock beside the stair: \"Down: the Mossy Depths. Six halls round a drop with no bottom; hunt them as a party and keep moving round. Lone hunters, try the dead ends off the ring. Deeper still, something cold.\""}],
        "spawns": [("mc_goblins", "goblin", (28, 12), 5, 4, 40), ("mc_skeletons_a", "skeleton", (46, 28), 6, 4, 50),
                   ("mc_skeletons_b", "skeleton", (52, 12), 4, 3, 50), ("mc_rats", "rat", (22, 34), 4, 5, 30),
                   ("mc_gloomwings", "gloomwing", (39, 15), 3, 3, 30), ("mc_stonejaws_a", "stonejaw", (41, 37), 3, 3, 50),
                   ("mc_stonejaws_b", "stonejaw", (55, 8), 3, 2, 50)],
    },
    "mossy_depths": {
        "name": "Mossy Depths", "w": 96, "h": 64, "seed": 7, "spawn_point": (9, 30), "moss": "µ",
        "chambers": {"A": (8, 30, 4.5, 4), "NW": (22, 21, 7, 5.5), "N": (48, 11, 8, 5.5), "NE": (73, 18, 7, 5.5),
                     "SE": (76, 41, 7, 6), "S": (52, 52, 8, 5.5), "SW": (25, 46, 7, 5.5),
                     "P1": (88, 8, 3.5, 3), "P2": (90, 55, 3.5, 3), "P3": (9, 56, 3.5, 3), "D": (63, 60, 3, 2.5),
                     "X": (48, 32, 0.5, 0.5)},                # the abyss's middle: tunnels end on its rim
        "tunnels": [("A", "NW"), ("A", "SW"), ("NW", "N"), ("N", "NE"), ("NE", "SE"), ("SE", "S"), ("S", "SW"),
                    ("SW", "NW"), ("NE", "P1"), ("SE", "P2"), ("SW", "P3"), ("S", "D"),
                    ("NW", "X"), ("NE", "X"), ("S", "X")],          # three ways out onto the rim
        "rim": (48, 32, 17, 12),                          # the open cavern the ring looks into
        "chasm": (48, 32, 12.5, 7.5),
        "teleports": [],
        "keep_open": [],
        "fixed": {},
        "objects": [stair((6, 30), False, "mossy_cave", (57, 14)), stair((64, 61), True, "crystal_hollow", (9, 22))],
        # the ring (6 halls) turns over in about the time a party of four takes to go round
        "spawns": [("md_nw_skeletons", "skeleton", (22, 21), 6, 5, 75), ("md_n_stonejaws", "stonejaw", (48, 11), 6, 5, 75),
                   ("md_ne_ghouls", "ashen_ghoul", (73, 18), 5, 4, 75), ("md_se_skeletons", "skeleton", (76, 41), 5, 5, 75),
                   ("md_s_stonejaws", "stonejaw", (52, 52), 6, 5, 75), ("md_sw_ghouls", "ashen_ghoul", (25, 46), 5, 4, 75),
                   # solo pockets off the ring: few, quick to come back
                   ("md_p1_ghouls", "ashen_ghoul", (88, 8), 2, 2, 45), ("md_p2_stonejaws", "stonejaw", (90, 55), 2, 3, 45),
                   ("md_p3_skeletons", "skeleton", (9, 56), 2, 3, 45)],
    },
    "crystal_hollow": {
        "name": "Crystal Hollow", "w": 64, "h": 44, "seed": 11, "spawn_point": (10, 22), "moss": "i",
        "chambers": {"A": (8, 22, 4, 3.5), "N1": (24, 9, 6, 4.5), "N2": (44, 10, 6, 4.5), "E": (54, 27, 6, 6),
                     "S": (30, 35, 7, 4.5), "H": (32, 21, 8, 5.5)},
        "tunnels": [("A", "N1"), ("N1", "N2"), ("N2", "E"), ("E", "S"), ("S", "A"), ("H", "N1"), ("H", "E"), ("H", "S")],
        "teleports": [],
        "keep_open": [],
        "fixed": {},
        "objects": [stair((6, 22), False, "mossy_depths", (63, 59))],
        "spawns": [("ch_n1_wraiths", "hollow_wraith", (24, 9), 4, 3, 80), ("ch_n2_brutes", "glacier_brute", (44, 10), 4, 2, 80),
                   ("ch_e_wraiths", "hollow_wraith", (54, 27), 5, 3, 80), ("ch_s_brutes", "glacier_brute", (30, 35), 5, 2, 80),
                   ("ch_hall_brutes", "glacier_brute", (30, 20), 5, 3, 90), ("ch_hall_wraiths", "hollow_wraith", (35, 22), 5, 3, 90)],
    },
    # ---- A26: under the town's sewer -------------------------------------------------------------
    "old_galleries": {
        "name": "Old Galleries", "w": 64, "h": 44, "seed": 13, "spawn_point": (56, 22), "moss": "µ",
        "ambient": [0.5, 0.52, 0.47],
        "chambers": {"A": (57, 22, 4.5, 4), "E1": (50, 10, 6, 4.5), "E2": (50, 34, 6, 4.5),
                     "G1": (31, 10, 6, 4), "G2": (31, 22, 7, 4.5), "G3": (31, 34, 6, 4),
                     "C1": (11, 12, 6, 4.5), "C2": (11, 32, 6, 4.5)},
        "tunnels": [("A", "E1"), ("A", "E2"), ("E1", "G1"), ("E2", "G3"), ("G1", "G2"), ("G2", "G3"),
                    ("G1", "C1"), ("G3", "C2"), ("C1", "C2"), ("G2", "A")],
        # the old brick galleries in the middle, the crypt wing in the west, the east fallen into cave
        "zones": [(0, 0, 21, 43, "D", "d", False), (22, 0, 42, 43, "D", "u", False)], "wall_fill": "C", "lining": 1,
        "teleports": [], "keep_open": [], "fixed": {},
        "objects": [stair((61, 22), False, "hollowmere_sewers", (39, 21), "abbey"),
                    stair((7, 35), True, "drowned_cistern", (9, 41), "abbey")],
        "spawns": [("og_e1_goblins", "goblin", (50, 10), 4, 4, 40), ("og_e2_rats", "rat", (50, 34), 4, 5, 30),
                   ("og_g1_rats", "rat", (31, 10), 4, 4, 30), ("og_g2_goblins", "goblin", (31, 22), 5, 4, 40),
                   ("og_g3_gloomwings", "gloomwing", (31, 34), 4, 4, 30),
                   ("og_c1_skeletons", "skeleton", (11, 12), 4, 4, 50), ("og_c2_skeletons", "skeleton", (12, 31), 4, 3, 50)],
    },
    "drowned_cistern": {
        "name": "Drowned Cistern", "w": 72, "h": 50, "seed": 17, "spawn_point": (9, 41), "moss": None,
        "ambient": [0.45, 0.5, 0.44], "wall": "D", "floor": "u", "wall_fill": "C", "lining": 1,
        "chambers": {"A": (8, 42, 4, 3), "W": (12, 25, 6, 5), "N": (36, 7, 7, 4), "NE": (60, 13, 6, 4.5),
                     "SE": (60, 37, 6, 4.5), "S": (36, 44, 7, 3.5), "X": (36, 25, 0.5, 0.5)},
        "tunnels": [("A", "W"), ("A", "S"), ("W", "N"), ("N", "NE"), ("NE", "SE"), ("SE", "S"),
                    ("N", "X"), ("SE", "X"), ("W", "X")],
        "rim": (36, 25, 18, 12),
        "pool": (36, 25, 13, 7.5, "~"),                       # the cistern itself: deep, still water
        "pool_deep": "V",                                     # its middle, darker
        "teleports": [], "keep_open": [], "fixed": {},
        "objects": [stair((6, 42), False, "old_galleries", (8, 35), "abbey")],
        # a ring of five halls round the water, for a party that keeps moving
        "spawns": [("dc_n_skeletons", "skeleton", (36, 7), 5, 5, 70), ("dc_ne_lurkers", "bog_lurker", (60, 13), 5, 4, 70),
                   ("dc_se_ghouls", "ashen_ghoul", (60, 37), 5, 4, 70), ("dc_s_lurkers", "bog_lurker", (36, 44), 5, 4, 70),
                   ("dc_w_ghouls", "ashen_ghoul", (12, 25), 5, 4, 70)],
    },
    # ---- A28: under the snow of Frostfen Reach ---------------------------------------------------
    "rimefall_grotto": {
        "name": "Rimefall Grotto", "w": 64, "h": 44, "seed": 19, "spawn_point": (32, 6), "moss": "i",
        "moss_smooth": True, "wall": "²", "floor": "³", "ambient": [0.6, 0.66, 0.78],
        "chambers": {"A": (32, 6, 4, 3), "W": (14, 14, 6, 4.5), "E": (50, 14, 6, 4.5), "C": (32, 22, 7, 5),
                     "SW": (14, 33, 6, 4.5), "SE": (50, 34, 6, 4.5), "P": (58, 4, 3, 2), "D": (32, 39, 3.5, 2.5)},
        "tunnels": [("A", "W"), ("A", "E"), ("W", "C"), ("E", "C"), ("W", "SW"), ("E", "SE"), ("SW", "D"),
                    ("SE", "D"), ("C", "D"), ("E", "P")],
        "teleports": [{"pos": [32, 3], "to_map": "frostfen_reach", "to_pos": [50, 9]}],
        "keep_open": [(32, 4), (32, 5)],
        "fixed": {},
        "objects": [stair((32, 40), True, "rimefall_deep", (40, 6)),
                    {"type": "sign", "pos": [34, 38], "sprite": "signpost", "name": "Frozen Marker", "title": "Frozen Marker",
                     "text": "A marker half lost in the ice: \"Below: the deep grotto. Halls all the way round a black lake, and the cold comes from the east. Go down as a party.\""}],
        # solo and duo: small groups in a loop, quick to come back
        "spawns": [("rg_w_wisps", "rimewisp", (14, 14), 4, 4, 45), ("rg_e_wisps", "rimewisp", (50, 14), 4, 4, 45),
                   ("rg_c_brutes", "glacier_brute", (32, 22), 5, 3, 60), ("rg_sw_wisps", "rimewisp", (14, 33), 4, 3, 45),
                   ("rg_se_brutes", "glacier_brute", (50, 34), 4, 2, 60), ("rg_p_wisps", "rimewisp", (58, 4), 2, 2, 40)],
    },
    "rimefall_deep": {
        "name": "Rimefall Deep", "w": 80, "h": 56, "seed": 23, "spawn_point": (40, 7), "moss": "i",
        "moss_smooth": True, "wall": "²", "floor": "³", "ambient": [0.55, 0.6, 0.74],
        "chambers": {"A": (40, 6, 4, 3), "NW": (18, 12, 7, 5), "NE": (62, 12, 7, 5), "E": (68, 30, 6, 6),
                     "SE": (60, 47, 7, 4.5), "SW": (20, 47, 7, 4.5), "W": (12, 30, 6, 6), "X": (40, 28, 0.5, 0.5),
                     "SEAL": (76, 30, 2, 2)},
        "tunnels": [("A", "NW"), ("A", "NE"), ("NW", "W"), ("W", "SW"), ("SW", "SE"), ("SE", "E"), ("E", "NE"),
                    ("NW", "X"), ("SE", "X"), ("E", "SEAL")],
        "rim": (40, 28, 20, 13),
        "pool": (40, 28, 14, 8, "~"),                         # a black lake under the ice, never frozen
        "pool_deep": "V",
        "teleports": [], "keep_open": [], "fixed": {},
        "objects": [stair((40, 4), False, "rimefall_grotto", (32, 38)),
                    {"type": "sign", "pos": [75, 31], "sprite": "signpost", "name": "Wall of Blue Ice", "title": "Wall of Blue Ice",
                     "text": "The passage ends in a wall of blue ice, smooth as glass and too thick to see through. Something on the other side breathes, slow and huge, and the ice frosts over with every breath. Nothing gets through here. Not yet."}],
        # a ring of six halls round the lake, for a party that keeps moving (T3)
        "spawns": [("rd_nw_brutes", "glacier_brute", (18, 12), 5, 4, 75), ("rd_ne_wraiths", "hollow_wraith", (62, 12), 5, 4, 75),
                   ("rd_e_brutes", "glacier_brute", (68, 30), 5, 4, 75), ("rd_se_wisps", "rimewisp", (60, 47), 5, 6, 75),
                   ("rd_sw_wraiths", "hollow_wraith", (20, 47), 5, 4, 75), ("rd_w_brutes", "glacier_brute", (12, 30), 5, 4, 75)],
    },
    # ---- A29: the Goblin Warren, east of the Bramble Hills ----------------------------------------
    "goblin_warren": {
        "name": "Goblin Warren", "w": 64, "h": 44, "seed": 29, "spawn_point": (32, 38), "moss": "µ",
        "dress": "4553az3h",                              # braziers, bone piles, stolen crates and barrels, barricades, woodpiles
        "chambers": {"A": (32, 38, 4, 3), "W": (14, 30, 6, 4.5), "E": (50, 30, 6, 4.5), "C": (32, 22, 7, 5),
                     "NW": (14, 12, 6, 4.5), "NE": (50, 12, 6, 4.5), "D": (32, 6, 4, 2.5), "P": (58, 4, 3, 2)},
        "tunnels": [("A", "W"), ("A", "E"), ("W", "C"), ("E", "C"), ("W", "NW"), ("E", "NE"), ("NW", "D"),
                    ("NE", "D"), ("C", "D"), ("NE", "P")],
        "teleports": [{"pos": [32, 41], "to_map": "bramble_hills", "to_pos": [88, 39]}],
        "keep_open": [(32, 39), (32, 40)],
        "fixed": {},
        "objects": [stair((32, 4), True, "goblin_warren_deep", (32, 38)),
                    {"type": "sign", "pos": [34, 6], "sprite": "signpost", "name": "Scratched Warning", "title": "Scratched Warning",
                     "text": "Goblin scratches on the rock, and under them in a hunter's hand: \"Below: more of them, and the big one with the horned helm. It shrieks when it bleeds, and the whole warren comes. Go down in pairs.\""}],
        # solo and duo: small groups in a loop, quick to come back (T1, levels 10-20)
        "spawns": [("gw_w_goblins", "goblin", (14, 30), 4, 4, 40), ("gw_e_beetles", "shellback_beetle", (50, 30), 4, 4, 40),
                   ("gw_c_goblins", "goblin", (32, 22), 5, 5, 40), ("gw_nw_thornlings", "thornling", (14, 12), 4, 4, 40),
                   ("gw_ne_goblins", "goblin", (50, 12), 4, 4, 40), ("gw_p_gloomwings", "gloomwing", (58, 4), 2, 3, 30)],
    },
    "goblin_warren_deep": {
        "name": "Warren Depths", "w": 64, "h": 44, "seed": 31, "spawn_point": (32, 38), "moss": "µ",
        "dress": "4553az3h",
        "chambers": {"A": (32, 38, 4, 3), "SW": (13, 32, 6, 4.5), "SE": (51, 32, 6, 4.5), "W": (11, 16, 5, 4.5),
                     "E": (53, 16, 5, 4.5), "C": (32, 24, 5, 3.5), "T": (32, 8, 8, 4.5)},
        "tunnels": [("A", "SW"), ("A", "SE"), ("SW", "W"), ("SE", "E"), ("W", "T"), ("E", "T"), ("A", "C"), ("C", "T")],
        "teleports": [], "keep_open": [], "fixed": {(27, 6): "1", (37, 6): "1", (29, 5): "4", (35, 5): "4"},   # the warchief's banners and fires
        "objects": [stair((32, 40), False, "goblin_warren", (32, 6))],
        # a loop of four halls round the warchief's hall in the north (T1 -> T2, duo)
        "spawns": [("gd_sw_goblins", "goblin", (13, 32), 4, 6, 40), ("gd_se_goblins", "goblin", (51, 32), 4, 6, 40),
                   ("gd_w_beetles", "shellback_beetle", (11, 16), 4, 4, 40), ("gd_e_goblins", "goblin", (53, 16), 4, 6, 40),
                   ("gd_c_gloomwings", "gloomwing", (32, 24), 3, 3, 30),
                   ("gd_throne_guard", "goblin", (32, 9), 5, 4, 45), ("gd_warchief", "goblin_warchief", (32, 7), 2, 1, 600)],
    },
    # ---- A29: the Sand Burrows, under the Sunscar Wastes, and the way down into the Frayed Ruins ----
    "sand_burrows": {
        "name": "Sand Burrows", "w": 64, "h": 44, "seed": 37, "spawn_point": (32, 6), "moss": None,
        "wall": "¹", "floor": "º", "ambient": [0.72, 0.62, 0.5],
        "chambers": {"A": (32, 6, 4, 3), "W": (13, 15, 6, 4.5), "E": (51, 15, 6, 4.5), "C": (32, 21, 7, 5),
                     "SW": (13, 33, 6, 4.5), "SE": (51, 33, 6, 4.5), "D": (32, 38, 3.5, 2.5)},
        "tunnels": [("A", "W"), ("A", "E"), ("W", "C"), ("E", "C"), ("W", "SW"), ("E", "SE"), ("SW", "D"),
                    ("SE", "D"), ("C", "D")],
        "teleports": [{"pos": [32, 3], "to_map": "sunscar_wastes", "to_pos": [10, 17]}],
        "keep_open": [(32, 4), (32, 5)],
        "fixed": {},
        "objects": [stair((32, 40), True, "frayed_approach", (60, 8)),
                    {"type": "sign", "pos": [34, 38], "sprite": "signpost", "name": "Caravan Stake", "title": "Caravan Stake",
                     "text": "A caravan stake driven into the sand, a rag tied to it: \"Below, the burrows run into old stone: halls that are not ours, threads hanging from the ceilings. That is the top of the Frayed Ruins. Go down as a party.\""}],
        # one hunter, or two: small groups round a loop (T2 -> T3)
        "spawns": [("sb_w_coils", "sandcoil", (13, 15), 4, 4, 45), ("sb_e_coils", "sandcoil", (51, 15), 4, 4, 45),
                   ("sb_c_scorch", "scorchback", (32, 21), 5, 3, 55), ("sb_sw_scorch", "scorchback", (13, 33), 4, 2, 55),
                   ("sb_se_coils", "sandcoil", (51, 33), 4, 4, 45)],
    },
    "frayed_approach": {
        "name": "Frayed Approach", "w": 72, "h": 50, "seed": 41, "spawn_point": (60, 8), "moss": None,
        "wall": "¹", "floor": "º", "ambient": [0.62, 0.56, 0.52],
        "chambers": {"A": (60, 8, 4, 3), "NE": (44, 9, 6, 4.5), "E": (61, 26, 6, 5), "SE": (50, 42, 7, 4),
                     "SW": (22, 42, 7, 4), "W": (10, 26, 6, 5), "NW": (22, 9, 6, 4.5), "D": (10, 8, 3.5, 3),
                     "X": (36, 25, 0.5, 0.5)},
        "tunnels": [("A", "NE"), ("A", "E"), ("NE", "NW"), ("E", "SE"), ("SE", "SW"), ("SW", "W"), ("W", "NW"),
                    ("NW", "D"), ("NE", "X"), ("SW", "X")],
        "rim": (36, 25, 15, 9),
        "chasm": (36, 25, 10, 5.5),                        # the burrows fall in where the ruins' roof gave way
        "chasm_tiles": ("´", "¸", "¤"),                    # its lip in sandstone
        # the burrows (east) run into the top of the Frayed Ruins (west): built walls, no sand
        "zones": [(0, 0, 31, 49, "D", "d", False)], "wall_fill": "¹", "lining": 1,
        "teleports": [], "keep_open": [], "fixed": {},
        "objects": [stair((63, 6), False, "sand_burrows", (32, 39)), stair((8, 7), True, "frayed_ruins", (7, 4), "abbey")],
        # a ring of six halls round the fall, for a party: desert beasts in the burrows, the ruins' own in the halls (T3 -> T4)
        "spawns": [("fa_ne_scorch", "scorchback", (44, 9), 5, 4, 75), ("fa_e_scorch", "scorchback", (61, 26), 5, 4, 75),
                   ("fa_se_coils", "sandcoil", (50, 42), 5, 6, 75), ("fa_sw_hounds", "spindle_hound", (22, 42), 5, 4, 80),
                   ("fa_w_stalkers", "loomstalker", (10, 26), 5, 3, 80), ("fa_nw_revenants", "frayed_revenant", (22, 9), 5, 3, 80)],
    },
    # ---- D-120: the magma caverns under the Ashfall Peaks' crater ----------------------------------
    "magma_caverns": {
        "name": "Magma Caverns", "w": 64, "h": 44, "seed": 43, "spawn_point": (32, 6), "moss": "Ç",
        "moss_smooth": True, "moss_near": ("Æ", 3.2), "wall": "É", "floor": "Ê", "ambient": [0.78, 0.6, 0.52],
        "chambers": {"A": (32, 6, 4, 3), "W": (14, 15, 6, 4.5), "E": (50, 15, 6, 4.5), "C": (32, 22, 7, 5),
                     "SW": (14, 33, 6, 4.5), "SE": (50, 33, 6, 4.5), "D": (32, 39, 3.5, 2.5), "P": (58, 5, 3, 2)},
        "tunnels": [("A", "W"), ("A", "E"), ("W", "C"), ("E", "C"), ("W", "SW"), ("E", "SE"), ("SW", "D"),
                    ("SE", "D"), ("C", "D"), ("E", "P")],
        "pool": (32, 22, 3.5, 2.5, "Æ"),                   # lava welling up in the middle hall
        "teleports": [{"pos": [32, 3], "to_map": "ashfall_peaks", "to_pos": [48, 13]}],
        "keep_open": [(32, 4), (32, 5)],
        "fixed": {},
        "objects": [stair((32, 40), True, "magma_depths", (40, 6)),
                    {"type": "sign", "pos": [34, 38], "sprite": "signpost", "name": "Charred Marker", "title": "Charred Marker",
                     "text": "A marker burned black, the words cut deep enough to last: \"Below: the depths. Halls all the way round a lake of fire, and things of black glass that do not tire. Go down as a party.\""}],
        # one hunter, or two: small groups round a loop (levels 45-50)
        "spawns": [("mc_w_salamanders", "magma_salamander", (14, 15), 4, 3, 55), ("mc_e_imps", "cinder_imp", (50, 15), 4, 4, 50),
                   ("mc_c_salamanders", "magma_salamander", (27, 24), 4, 3, 60), ("mc_sw_golems", "basalt_golem", (14, 33), 4, 2, 60),
                   ("mc_se_salamanders", "magma_salamander", (50, 33), 4, 3, 55), ("mc_p_hounds", "ash_hound", (58, 5), 2, 2, 45)],
    },
    "magma_depths": {
        "name": "Magma Depths", "w": 80, "h": 56, "seed": 47, "spawn_point": (40, 7), "moss": "Ç",
        "moss_smooth": True, "moss_near": ("Æ", 3.2), "wall": "É", "floor": "Ê", "ambient": [0.72, 0.52, 0.46],
        "chambers": {"A": (40, 6, 4, 3), "NW": (18, 12, 7, 5), "NE": (62, 12, 7, 5), "E": (68, 30, 6, 6),
                     "SE": (60, 47, 7, 4.5), "SW": (20, 47, 7, 4.5), "W": (12, 30, 6, 6), "X": (40, 28, 0.5, 0.5),
                     "GATE": (76, 30, 2, 2)},
        "tunnels": [("A", "NW"), ("A", "NE"), ("NW", "W"), ("W", "SW"), ("SW", "SE"), ("SE", "E"), ("E", "NE"),
                    ("NW", "X"), ("SE", "X"), ("E", "GATE")],
        "rim": (40, 28, 20, 13),
        "pool": (40, 28, 14, 8, "Æ"),                     # a lake of fire in the middle of the ring
        "teleports": [], "keep_open": [], "fixed": {},
        "objects": [stair((40, 4), False, "magma_caverns", (32, 38)),
                    {"type": "sign", "pos": [75, 31], "sprite": "signpost", "name": "Sealed Forge Gate", "title": "Sealed Forge Gate",
                     "text": "A gate of black iron set into the rock, too hot to touch, too heavy to move. Behind it something beats like a great heart, and with every beat the iron glows. Whatever is shut in there is the reason the mountain woke. Nothing gets through here. Not yet."}],
        # a ring of six halls round the lake of fire, for a party that keeps moving (levels 50-55)
        "spawns": [("md_nw_sentinels", "obsidian_sentinel", (18, 12), 5, 3, 80), ("md_ne_salamanders", "magma_salamander", (62, 12), 5, 4, 75),
                   ("md_e_sentinels", "obsidian_sentinel", (68, 30), 5, 3, 80), ("md_se_golems", "basalt_golem", (60, 47), 5, 3, 75),
                   ("md_sw_salamanders", "magma_salamander", (20, 47), 5, 4, 75), ("md_w_sentinels", "obsidian_sentinel", (12, 30), 5, 3, 80)],
    },
}


def build(mid, plan):
    W, H, seed = plan["w"], plan["h"], plan["seed"]
    g = [[WALL] * W for _ in range(H)]

    def carve_disc(cx, cy, r, ch=FLOOR):
        for y in range(int(cy - r) - 1, int(cy + r) + 2):
            for x in range(int(cx - r) - 1, int(cx + r) + 2):
                if 2 <= x < W - 2 and 2 <= y < H - 2 and (x - cx) ** 2 + (y - cy) ** 2 <= r * r:
                    g[y][x] = ch

    ch = plan["chambers"]
    for k, (cx, cy, rx, ry) in ch.items():
        for y in range(int(cy - ry) - 2, int(cy + ry) + 3):
            for x in range(int(cx - rx) - 2, int(cx + rx) + 3):
                if not (2 <= x < W - 2 and 2 <= y < H - 2):
                    continue
                a = math.atan2(y - cy, x - cx)
                wob = 1.0 + 0.16 * math.sin(a * 3 + seed + cx) + 0.09 * math.sin(a * 5 - cy)
                if math.hypot((x - cx) / rx, (y - cy) / ry) <= wob:
                    g[y][x] = FLOOR
    if "rim" in plan:                                         # an open cavern, its middle falls away below
        cx, cy, rx, ry = plan["rim"]
        for y in range(H):
            for x in range(W):
                a = math.atan2(y - cy, x - cx)
                if math.hypot((x - cx) / rx, (y - cy) / ry) <= 1.0 + 0.08 * math.sin(a * 4 + seed) and 2 <= x < W - 2 and 2 <= y < H - 2:
                    g[y][x] = FLOOR
    for i, (a, b) in enumerate(plan["tunnels"]):
        ax, ay = ch[a][0], ch[a][1]
        bx, by = ch[b][0], ch[b][1]
        L = math.hypot(bx - ax, by - ay)
        nx, ny = -(by - ay) / L, (bx - ax) / L               # perpendicular, for the winding
        steps = int(L * 2)
        for s in range(steps + 1):
            t = s / float(steps)
            off = 2.6 * math.sin(t * math.pi * 2 + i * 1.7 + seed) * math.sin(t * math.pi)
            carve_disc(ax + (bx - ax) * t + nx * off, ay + (by - ay) * t + ny * off, 1.45)
    # 3x3 majority: rounded corners, no stair-steps, no lone pillars or pits
    for _ in range(2):
        out = []
        for y in range(2, H - 2):
            for x in range(2, W - 2):
                n = sum(g[y + dy][x + dx] == WALL for dx in (-1, 0, 1) for dy in (-1, 0, 1))
                if g[y][x] == WALL and n <= 3:
                    out.append((x, y, FLOOR))
                elif g[y][x] == FLOOR and n >= 7:
                    out.append((x, y, WALL))
        for x, y, c in out:
            g[y][x] = c
    if "chasm" in plan:                                       # the drop in the middle of the ring
        cx, cy, rx, ry = plan["chasm"]
        for y in range(H):
            for x in range(W):
                r = math.hypot((x - cx) / rx, (y - cy) / ry) + (hsh(x, y, 5) - 0.5) * 0.15
                if r <= 1.0 and g[y][x] == FLOOR:
                    g[y][x] = CHASM
        for _ in range(2):                                    # a round rim, no 16 px steps
            out = []
            for y in range(2, H - 2):
                for x in range(2, W - 2):
                    if g[y][x] not in (CHASM, FLOOR):
                        continue
                    n = sum(g[y + dy][x + dx] == CHASM for dx in (-1, 0, 1) for dy in (-1, 0, 1))
                    if g[y][x] == FLOOR and n >= 6:
                        out.append((x, y, CHASM))
                    elif g[y][x] == CHASM and n <= 3:
                        out.append((x, y, FLOOR))
            for x, y, c in out:
                g[y][x] = c
        # A25 (critic): an edge you can read. The tile below the floor's edge shows the lip and
        # the rock face falling away; the rest of the rim fades from charcoal; the middle is deep.
        shaped = [row[:] for row in g]
        for y in range(1, H - 1):
            for x in range(1, W - 1):
                if g[y][x] != CHASM:
                    continue
                edge, near, deep = plan.get("chasm_tiles", ("¦", "§", "¤"))
                if walkable(g[y - 1][x]) or g[y - 1][x] == WALL:
                    shaped[y][x] = edge
                elif any(g[y + dy][x + dx] not in (CHASM,) for dx in (-1, 0, 1) for dy in (-1, 0, 1)):
                    shaped[y][x] = near
                else:
                    shaped[y][x] = deep
        g = shaped
    if "pool" in plan:                                        # A26: still water in the middle of a hall
        cx, cy, rx, ry, tile = plan["pool"]
        for y in range(H):
            for x in range(W):
                r = math.hypot((x - cx) / rx, (y - cy) / ry) + (hsh(x, y, 6) - 0.5) * 0.18
                if r <= 1.0 and g[y][x] == FLOOR:
                    g[y][x] = tile
        for _ in range(2):
            out = []
            for y in range(2, H - 2):
                for x in range(2, W - 2):
                    if g[y][x] not in (tile, FLOOR):
                        continue
                    n = sum(g[y + dy][x + dx] == tile for dx in (-1, 0, 1) for dy in (-1, 0, 1))
                    if g[y][x] == FLOOR and n >= 6:
                        out.append((x, y, tile))
                    elif g[y][x] == tile and n <= 3:
                        out.append((x, y, FLOOR))
            for x, y, c in out:
                g[y][x] = c
        if plan.get("pool_deep"):                            # deep water away from the edge
            deep = [(x, y) for y in range(1, H - 1) for x in range(1, W - 1) if g[y][x] == tile and
                    all(g[y + dy][x + dx] == tile for dx in (-2, -1, 0, 1, 2) for dy in (-2, -1, 0, 1, 2)
                        if 0 <= y + dy < H and 0 <= x + dx < W)]
            for x, y in deep:
                g[y][x] = plan["pool_deep"]
    for (x, y) in plan["keep_open"]:
        g[y][x] = FLOOR
    for t in plan["teleports"]:
        g[t["pos"][1]][t["pos"][0]] = ">"
    # floor the spawn point cannot reach goes back to rock
    sx, sy = plan["spawn_point"]
    seen = {(sx, sy)}
    q = deque([(sx, sy)])
    while q:
        x, y = q.popleft()
        for dx, dy in N4:
            c = (x + dx, y + dy)
            if c not in seen and 0 <= c[0] < W and 0 <= c[1] < H and walkable(g[c[1]][c[0]]):
                seen.add(c)
                q.append(c)
    for y in range(H):
        for x in range(W):
            if g[y][x] == FLOOR and (x, y) not in seen:
                g[y][x] = WALL
    # ground cover: moss (or ice) in soft patches
    for y in range(H):
        for x in range(W):
            if plan["moss"] and g[y][x] == FLOOR and noise(x, y, seed, 3.3) > 0.35:
                g[y][x] = plan["moss"]
    for _ in range(2 if plan.get("moss_smooth") else 0):     # A28 (critic): round patches, no stepped blocks
        out = []
        for y in range(1, H - 1):
            for x in range(1, W - 1):
                if g[y][x] not in (FLOOR, plan["moss"]):
                    continue
                n = sum(g[y + dy][x + dx] == plan["moss"] for dx in (-1, 0, 1) for dy in (-1, 0, 1))
                f = sum(g[y + dy][x + dx] in (FLOOR, plan["moss"]) for dx in (-1, 0, 1) for dy in (-1, 0, 1))
                out.append((x, y, plan["moss"] if n * 2 > f else FLOOR))
        for x, y, c in out:
            g[y][x] = c
    # sweep 2026-11-06: ground cover only round a source (the magma caves' hot rock round the lava):
    # elsewhere its noise patches read as stepped rectangles across the whole floor
    if plan.get("moss_near"):
        src, rad = plan["moss_near"]
        hot = [(x, y) for y in range(H) for x in range(W) if g[y][x] == src]
        for y in range(H):
            for x in range(W):
                if g[y][x] == plan["moss"] and not any((x - hx) ** 2 + (y - hy) ** 2 <= rad * rad for hx, hy in hot):
                    g[y][x] = FLOOR
        for y in range(H):                                  # and the floor right next to it is always hot
            for x in range(W):
                if g[y][x] == FLOOR and any((x - hx) ** 2 + (y - hy) ** 2 <= 2 for hx, hy in hot):
                    g[y][x] = plan["moss"]
    # props hugging the walls, never where they could pinch a tunnel
    protect = set()
    for o in plan["objects"]:
        for dy in (-1, 0, 1):
            for dx in (-1, 0, 1):
                protect.add((o["pos"][0] + dx, o["pos"][1] + dy))
    for s in plan["spawns"]:
        protect.add(tuple(s[2]))
    for y in range(3, H - 3):
        for x in range(3, W - 3):
            if g[y][x] not in (FLOOR, plan["moss"]) or (x, y) in protect or (x, y) in plan["fixed"]:
                continue
            walls4 = sum(g[y + dy][x + dx] == WALL for dx, dy in N4)
            floors8 = sum(walkable(g[y + dy][x + dx]) for dx in (-1, 0, 1) for dy in (-1, 0, 1) if dx or dy)
            if walls4 == 1 and floors8 >= 5:
                r = hsh(x, y, seed)
                if r < 0.05:
                    g[y][x] = "K"
                elif r < 0.07:
                    g[y][x] = "r"
                elif plan.get("dress") and r < 0.16:          # A29: the camp of whoever lives here
                    g[y][x] = plan["dress"][int(hsh(x, y, seed + 3) * len(plan["dress"]))]
    for (x, y), c in plan["fixed"].items():
        g[y][x] = c
    for o in plan["objects"]:
        g[o["pos"][1]][o["pos"][0]] = FLOOR
    # A26: materials by zone - (x0, y0, x1, y1, wall, floor, moss allowed). The first zone that
    # holds a cell decides; outside every zone the plan's own wall and floor (cave by default).
    zones = plan.get("zones", [])
    base = (plan.get("wall", WALL), plan.get("floor", FLOOR), True)
    for y in range(H):
        for x in range(W):
            z = next(((zw, zf, zm) for (x0, y0, x1, y1, zw, zf, zm) in zones if x0 <= x <= x1 and y0 <= y <= y1), base)
            c = g[y][x]
            if c == WALL:
                g[y][x] = z[0]
            elif c == FLOOR or (c == plan["moss"] and not z[2]):
                g[y][x] = z[1]
            elif c == "K" and z[0] not in (WALL, "²", "¹"):
                g[y][x] = "r"                                 # built halls: rubble, not stalagmites
    # A26: a built wall is a lining (`lining` tiles, critic: 1) thick; deeper in, the rock it was cut from (a whole
    # mass of brick wall-tops read as a purple flood across the screen)
    fill = plan.get("wall_fill")
    depth = plan.get("lining", 2)
    if fill:
        lined = [row[:] for row in g]
        for y in range(H):
            for x in range(W):
                if g[y][x] == fill or walkable(g[y][x]):
                    continue
                if g[y][x] in [z[4] for z in zones] + [plan.get("wall", WALL)] and not any(
                        0 <= x + dx < W and 0 <= y + dy < H and walkable(g[y + dy][x + dx])
                        for dx in range(-depth, depth + 1) for dy in range(-depth, depth + 1)):
                    lined[y][x] = fill
        g = lined
    # checks
    seen = {(sx, sy)}
    q = deque([(sx, sy)])
    while q:
        x, y = q.popleft()
        for dx, dy in N4:
            c = (x + dx, y + dy)
            if c not in seen and 0 <= c[0] < W and 0 <= c[1] < H and walkable(g[c[1]][c[0]]):
                seen.add(c)
                q.append(c)
    for s in plan["spawns"]:
        assert tuple(s[2]) in seen, (mid, "spawn centre unreachable", s[0], s[2])
    for o in plan["objects"]:
        assert any((o["pos"][0] + dx, o["pos"][1] + dy) in seen for dx, dy in N4), (mid, "stair unreachable", o["pos"])
    for t in plan["teleports"]:
        assert tuple(t["pos"]) in seen, (mid, "teleport unreachable", t["pos"])
    for (x, y) in plan["fixed"]:
        assert any((x + dx, y + dy) in seen for dx, dy in N4), (mid, "fixed spot unreachable", (x, y))
    d = {"id": mid, "name": plan["name"], "area_type": "cave", "width": W, "height": H,
         "spawn_point": list(plan["spawn_point"]), **({"ambient": plan["ambient"]} if "ambient" in plan else {}),
         "npcs": [], "objects": plan["objects"],
         "teleports": plan["teleports"],
         "spawns": [{"id": s[0], "monster": s[1], "center": list(s[2]), "radius": s[3], "count": s[4],
                     "respawn_seconds": s[5]} for s in plan["spawns"]],
         "rows": ["".join(r) for r in g]}
    json.dump(d, open("resources/maps/%s.json" % mid, "w", encoding="utf-8", newline="\n"), ensure_ascii=False, indent="\t")
    print("%s: %dx%d, %d walkable, %d spawns, %d stairs" % (mid, W, H, len(seen), len(plan["spawns"]), len(plan["objects"])))


if __name__ == "__main__":
    for mid in (sys.argv[1:] or list(PLANS)):
        build(mid, PLANS[mid])
