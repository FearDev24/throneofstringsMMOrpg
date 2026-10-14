"""Corrupted Swamp region (Update 3.0, D-089): writes the public hunting maps of the swamp and
opens the way south from Frostfen Reach.

    PYTHONUTF8=1 python tools/maps/swamp_maps.py
    godot --headless --path . --script res://tools/resave_maps.gd -- <the map ids>

Region (recommended levels are guidance only: nothing here is locked by level or quest):

  Frostfen Reach (south fen) --> A Mirefen Verge (18-26)  --> B Rootwood Hollow (24-32) --> E Blighted Ruins (45-60)
                                   |  cave mouth (south-west)        |  abbey stair (north-east)   (Sanctum gate: dungeon F,
                                   v                                 v                              tools/maps/sanctum_map.py)
                                 C1 Peat Grottos (28-34)           D1 Sunken Galleries (36-44)
                                   v  stair down                     v  stair down
                                 C2 Peat Depths (32-38)            D2 Drowned Crypts (40-48)

Every hunt has a short solo loop, a main loop that runs both ways (clockwise and
counter-clockwise), and rooms wide enough for boxes of eight; spawns sit along the loops so a
lap brings them back (respawn_seconds against the lap time: tools/swamp_sim.py).
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from swamp_kit import Grid, check, write, sp, sign, MAPS, TILES  # noqa: E402
import json  # noqa: E402

# chase profiles: long lures on the open maps, a little shorter in the caves
CHASE_OPEN = {"lose_distance": 14, "give_up_ms": 7000, "max_chase": 40, "catch_up": 0.8}
CHASE_CAVE = {"lose_distance": 12, "give_up_ms": 6500, "max_chase": 34, "catch_up": 0.8}
# wall lights of the region (client-only): the wardens' green lanterns, the abbey's teal ones
LANTERN = {"sprite": "swamp_lantern", "color": [0.62, 1.0, 0.52]}
ABBEY_LANTERN = {"sprite": "swamp_lantern", "color": [0.45, 0.9, 0.85]}

GROUND = "0"      # marsh grass
MUD = "m"
WATER = "w"
SHALLOW = "!"
TREE = "/"


def portal(x, y, sprite, name, to_map, to_pos, **kw):
    d = {"type": "portal", "pos": [x, y], "sprite": sprite, "name": name, "to_map": to_map, "to_pos": list(to_pos),
         "no_battle": False, "denied": ""}
    d.update(kw)
    return d


def pond(g, cx, cy, rx, ry, seed, shore=2, deep=None):
    g.blob(cx, cy, rx, ry, WATER, 0.25, seed)
    g.ring(cx, cy, rx, ry, shore, SHALLOW, 0.2, seed + 1, only={GROUND, MUD, "e", ";"})
    # (deep is kept for the call sites; swamp ponds stay murky to the middle)


def edge_forest(g, seed, gaps, depth=3):
    """Thick swamp forest along the map edges with a reed fringe on its inner side."""
    g.border(TREE, depth, 1.6, seed, gaps=gaps)
    g.scatter("R", 0.35, on={GROUND, MUD, "e"}, seed=seed + 2, near={TREE}, near_d=1)


def groves(g, seed, spots, ch=TREE):
    """Clumps of trees (a forest reads as groves, not as single trees)."""
    for i, (cx, cy, rx, ry) in enumerate(spots):
        g.blob(cx, cy, rx, ry, ch, 0.4, seed + i, only={GROUND, "e", ";"})
        g.scatter("E", 0.25, (cx - rx - 2, cy - ry - 2, cx + rx + 2, cy + ry + 2), on={GROUND, "e"}, seed=seed + 50 + i,
                  near={ch}, near_d=1)


def swamp_decor(g, seed, tree_d=0.035, region=None):
    g.scatter("R", 0.30, region, on={GROUND, MUD}, seed=seed + 1, near={WATER, SHALLOW}, near_d=1)
    g.scatter(TREE, tree_d, region, on={GROUND, MUD, "e"}, seed=seed + 2, spacing=3)
    g.scatter("X", 0.008, region, on={GROUND, MUD}, seed=seed + 3, spacing=4)
    g.scatter("(", 0.035, region, on={GROUND, MUD, SHALLOW}, seed=seed + 4, near={WATER}, near_d=1, spacing=4)
    g.scatter("*", 0.006, region, on={GROUND, "e"}, seed=seed + 5, spacing=5)
    g.scatter("U", 0.004, region, on={GROUND, MUD}, seed=seed + 6, spacing=6)
    g.scatter("l", 0.003, region, on={GROUND, MUD}, seed=seed + 7, spacing=6)
    g.scatter("M", 0.004, region, on={GROUND, "e"}, seed=seed + 8, spacing=6)


# =========================================================================================
# A  MIREFEN VERGE (80 x 56): the edge of the swamp. Open marsh, ponds with shallow shores,
# the wardens' camp, discreet ruins, the cave mouth of the Peat Grottos. Solo country.
# =========================================================================================
def verge():
    W, H = 80, 56
    g = Grid(W, H, GROUND, seed=31)
    for i, (cx, cy, rx, ry) in enumerate([(39, 6, 6, 4), (40, 28, 5, 3), (66, 40, 4, 3), (28, 47, 4, 2)]):
        g.blob(cx, cy, rx, ry, MUD, 0.4, i)
    g.blob(70, 10, 6, 4, "e", 0.3, 20)                         # leaf litter under the north-east grove
    # ponds: shallow shores the players can wade
    for i, (cx, cy, rx, ry) in enumerate([(17, 22, 6, 4), (61, 25, 7, 4), (31, 39, 5, 3), (53, 43, 6, 3),
                                          (68, 13, 4, 3), (9, 41, 3, 2), (44, 18, 3, 2)]):
        pond(g, cx, cy, rx, ry, 40 + i * 3, deep=(rx >= 6))
    # the roads first (kept clear of decor): entry road, the main ring, the east road
    g.path([(39, 0), (39, 12)], 3, MUD, 0.6, 1, force=True)
    ring = [(39, 12), (26, 13), (11, 15), (7, 28), (10, 36), (17, 45), (30, 47), (42, 47), (55, 49), (66, 46),
            (72, 36), (70, 27), (73, 18), (62, 9), (49, 11), (39, 12)]
    g.path(ring, 2.6, MUD, 0.8, 2, force=True)
    g.path([(70, 28), (79, 28)], 3, MUD, 0.5, 3, force=True)
    # inner cross trails (shortcuts and the two solo loops round the big ponds)
    g.path([(26, 13), (25, 30), (17, 30), (8, 24)], 2.0, MUD, 0.6, 4, force=True)          # west solo loop: pond W
    g.path([(49, 11), (52, 24), (63, 32), (70, 27)], 2.0, MUD, 0.6, 5, force=True)        # east solo loop: pond E
    g.path([(25, 30), (40, 34), (52, 24)], 2.0, MUD, 0.6, 6, force=True)                  # the middle link
    g.path([(40, 34), (42, 47)], 2.0, MUD, 0.6, 7, force=True)
    # boardwalks across the shallows of the two big ponds
    g.path([(17, 26), (17, 30)], 1, "b", 0, 8, force=True)
    g.path([(61, 29), (63, 32)], 1, "b", 0, 9, force=True)
    # the wardens' camp: a raised plank floor (safe), lamps, crates, a signpost
    g.rect(34, 3, 44, 8, "=", force=True)
    for (x, y) in ((34, 3), (44, 3), (34, 8), (44, 8)):
        g.put(x, y, "<", force=True)
    g.put(43, 4, "a", force=True); g.put(43, 5, "z", force=True); g.put(35, 4, "h", force=True)
    for y in range(3, 9):
        g.keep.add((39, y))
    # discreet ruins in the south: a drowned shrine
    g.blob(42, 51, 5, 2.5, "$", 0.3, 50)
    for (x, y) in ((38, 50), (46, 50), (39, 53), (45, 53)):
        g.put(x, y, ")", force=True)
    g.put(42, 49, "$", force=True)
    # the peat cliff in the south-west and the cave mouth at its foot
    g.blob(10, 50, 9, 5, "r", 0.25, 60)
    g.rect(9, 51, 13, 55, "r", force=True)
    g.put(11, 47, MUD, force=True); g.put(11, 48, MUD, force=True)
    g.path([(17, 45), (11, 47)], 2, MUD, 0.3, 61, force=True)
    # edges: thick swamp forest, open at the north road and the east road; groves inside
    edge_forest(g, 70, [(36, 0, 42, 4), (75, 25, 79, 31)])
    groves(g, 75, [(30, 22, 3, 2), (48, 38, 3, 2), (70, 47, 3, 2), (8, 8, 2, 2), (55, 31, 2, 1.5), (24, 52, 3, 1.5)])
    swamp_decor(g, 80, tree_d=0.025)
    g.put(39, 0, MUD, force=True)
    g.put(79, 28, MUD, force=True)
    g.put(40, 10, "J", force=True)                              # signpost by the camp
    rows = g.rows()
    objects = [
        sign(37, 9, "warden_board", "Wardens' Notice Board",
             "Pinned notes, dry under a little roof: \"The Verge is quiet enough for a lone hunter. Spawnlings in the reeds, spitters by the ponds: they spit from afar, so close in fast.\"\n\n"
             "\"Past the east road the Rootwood begins. Further still, the Blighted Ruins: do not go there alone unless you are very strong.\"\n\n"
             "\"The Peat Grottos open under the cliff in the south-west. Two floors; the deeper one belongs to the venom toads.\""),
        sign(42, 49, "mire_stele", "Drowned Stele",
             "An old stone half sunk in the mud, carved with a crowned toad holding a pearl. Under it, worn letters: \"...the Mother of the Mire sleeps under the abbey. Let no one wake her with blood...\"\n\n"
             "Someone has scratched fresh marks across it: three wavy lines and a broken circle."),
        portal(11, 47, "peat_cave_mouth", "Peat Grottos", "peat_grottos", (6, 24)),
    ]
    npcs = [{"def": "fenwarden", "pos": [39, 5]}]
    P = "verge"
    spawns = [
        # north-west: spawnling packs in the reeds by pond W
        sp(P, "nw_spawn", "spawnling", 22, 16, 3, 3, 60), sp(P, "w_spawn", "spawnling", 11, 24, 3, 3, 60),
        sp(P, "w_spit", "fen_spitter", 24, 26, 2, 1, 70), sp(P, "sw_lurk", "bog_lurker", 12, 36, 3, 2, 80),
        # south: toads and spawnlings round the small ponds, lurkers at the shrine
        sp(P, "s_spawn", "spawnling", 27, 44, 3, 3, 60), sp(P, "s_spit", "fen_spitter", 35, 43, 2, 1, 70),
        sp(P, "shrine", "bog_lurker", 48, 47, 3, 2, 80), sp(P, "se_spawn", "spawnling", 60, 47, 3, 3, 60),
        # east: spitters and lurkers round pond E
        sp(P, "e_spit", "fen_spitter", 56, 20, 3, 2, 70), sp(P, "e_spawn", "spawnling", 66, 31, 3, 3, 60),
        sp(P, "e_lurk", "bog_lurker", 68, 20, 3, 2, 80), sp(P, "ne_spawn", "spawnling", 57, 8, 3, 2, 60),
        # the middle: a few toads (harmless, they belong to the fen)
        sp(P, "mid_toads", "mire_toad", 40, 26, 4, 3, 40), sp(P, "mid_spit", "fen_spitter", 46, 31, 2, 1, 70),
    ]
    teleports = [{"pos": [39, 0], "to_map": "frostfen_reach", "to_pos": [37, 44]},
                 {"pos": [79, 28], "to_map": "rootwood_hollow", "to_pos": [2, 30]}]
    must = {"camp": (39, 5), "east road": (78, 28), "cave mouth": (11, 47), "shrine": (42, 49), "north": (39, 1)}
    for s in spawns:
        must[s["id"]] = tuple(s["center"])
    check("mirefen_verge", rows, (39, 2), must, objects, spawns)
    write("mirefen_verge", {
        "id": "mirefen_verge", "name": "Mirefen Verge", "area_type": "hunt", "width": W, "height": H,
        "spawn_point": [39, 6], "ambient": [0.86, 0.92, 0.82],
        "npcs": npcs, "objects": objects, "teleports": teleports, "spawns": spawns,
        "monster_block": [[33, 2, 45, 9]], "chase": CHASE_OPEN, "rows": rows})


# =========================================================================================
# B  ROOTWOOD HOLLOW (84 x 60): twisted trees and giant roots. A north loop round the Root
# Island, a south loop round the Black Pond (a boardwalk crosses it), the Fungus Ring in the
# east. Exits: the abbey stair (Sunken Galleries), the east road (Blighted Ruins) and the
# sealed Sanctum gate (the Matriarch's dungeon).
# =========================================================================================
def rootwood():
    W, H = 84, 60
    g = Grid(W, H, "e", seed=47)
    for i, (cx, cy, rx, ry) in enumerate([(14, 30, 6, 4), (70, 32, 7, 6), (42, 34, 6, 3)]):
        g.blob(cx, cy, rx, ry, GROUND, 0.35, i)                    # a few clearings in the leaf litter
    # the Black Pond (south loop) and small pools
    pond(g, 42, 45, 12, 6, 10, shore=2, deep=True)
    for i, (cx, cy, rx, ry) in enumerate([(12, 46, 3, 2), (74, 46, 3, 3), (30, 6, 3, 2)]):
        pond(g, cx, cy, rx, ry, 20 + i * 3)
    # the Root Island (north loop goes round it): a mass of giant roots and twisted trees
    g.blob(42, 18, 11, 5, "^", 0.3, 30)
    g.blob(42, 18, 7, 3, TREE, 0.3, 31, only={"^"})
    # roads: west entry, the north loop, the south loop, the links
    g.path([(0, 30), (12, 30)], 3, MUD, 0.5, 1, force=True)
    north = [(12, 30), (20, 22), (28, 11), (42, 8), (57, 11), (64, 21), (60, 28), (42, 27), (24, 27), (12, 30)]
    g.path(north, 2.6, MUD, 0.8, 2, force=True)
    south = [(24, 27), (20, 38), (26, 53), (42, 55), (60, 54), (67, 42), (60, 28)]
    g.path(south, 2.6, MUD, 0.8, 3, force=True)
    g.path([(42, 27), (42, 38)], 2.0, MUD, 0.5, 4, force=True)
    g.path([(42, 39), (42, 51)], 1, "b", 0, 5, force=True)                               # boardwalk over the pond
    g.path([(64, 21), (76, 22), (83, 30)], 2.6, MUD, 0.7, 6, force=True)                  # east road
    g.path([(67, 42), (75, 50), (72, 55)], 2.2, MUD, 0.6, 7, force=True)                  # to the Sanctum gate
    g.path([(57, 11), (68, 7)], 2.2, MUD, 0.6, 8, force=True)                             # to the abbey stair
    # the Fungus Ring (east): a clearing ringed by bog fungus
    g.blob(72, 32, 6, 5, GROUND, 0.2, 40)
    g.ring(72, 32, 6, 5, 1, "*", 0.1, 41, only={GROUND, "e", MUD})
    for (x, y) in ((72, 26), (72, 38), (66, 32)):
        g.put(x, y, GROUND, force=True); g.keep.add((x, y))
    g.path([(64, 30), (78, 32)], 2.0, GROUND, 0.3, 42, force=True)
    # the abbey ruin in the north-east (stair down to the Sunken Galleries)
    g.blob(70, 6, 6, 3, "$", 0.25, 50)
    for (x, y) in ((65, 4), (75, 4), (64, 8), (76, 8)):
        g.put(x, y, ")", force=True)
    g.rect(68, 2, 72, 3, "@", force=True)
    # the Sanctum gate (south-east): a black wall with the sealed door
    g.rect(66, 56, 78, 59, "]", force=True)
    g.blob(72, 55, 5, 2, "[", 0.2, 55)
    g.put(72, 55, "[", force=True)
    g.put(69, 55, "<", force=True); g.put(75, 55, "<", force=True)
    # edges
    edge_forest(g, 70, [(0, 27, 3, 33), (80, 27, 83, 33), (66, 54, 78, 59)], depth=4)
    groves(g, 75, [(8, 14, 4, 4), (10, 44, 4, 3), (30, 37, 4, 3), (56, 38, 4, 3), (78, 12, 3, 4), (52, 22, 3, 2),
                   (32, 20, 3, 2), (16, 52, 3, 2), (62, 46, 2, 2), (50, 2, 4, 2), (24, 4, 3, 2)])
    groves(g, 85, [(6, 22, 2, 2), (36, 31, 2, 1), (60, 33, 2, 2), (22, 40, 2, 2), (46, 30, 2, 1)], ch="^")
    swamp_decor(g, 90, tree_d=0.06)
    g.scatter("^", 0.02, on={"e", GROUND}, seed=95, spacing=5)
    g.scatter("E", 0.02, on={"e"}, seed=96, spacing=3)
    g.put(0, 30, MUD, force=True); g.put(83, 30, MUD, force=True)
    rows = g.rows()
    objects = [
        sign(16, 31, "warden_board", "Rootwood Marker",
             "A warden's marker nailed to a root: \"North path: round the Root Island. South path: round the Black Pond, the boardwalk cuts across. Shamblers are slow but hard as oak: fire burns them.\"\n\n"
             "\"Sporecaps heal the others. Kill them first.\""),
        portal(70, 4, "abbey_stair", "Abbey Stair", "sunken_galleries", (8, 25)),
        {"type": "portal", "pos": [72, 56], "sprite": "sanctum_gate", "name": "Sanctum Gate", "to_map": "matriarch_sanctum",
         "to_pos": [42, 60], "requires": ["quest:mire_waters_open"], "no_battle": True,
         "denied": "A black gate grown over with roots, a toad crowned with a pearl carved on it. It does not move. The wardens at the Mirefen camp may know more."},
        sign(74, 53, "mire_stele", "Pearl-Crowned Gate",
             "Words cut deep in the black stone: \"Here sleeps the Mother. Who would enter must first know her waters.\""),
    ]
    P = "rootwood"
    spawns = [
        # north loop (solo / duo): shamblers and spawnlings, a sporecap
        sp(P, "nw_sham", "rootbound_shambler", 24, 16, 3, 2, 90), sp(P, "n_spawn", "spawnling", 34, 10, 3, 3, 60),
        sp(P, "n_spit", "fen_spitter", 50, 9, 3, 2, 75), sp(P, "ne_sham", "rootbound_shambler", 60, 16, 3, 2, 90),
        sp(P, "n_cap", "sporecap", 42, 25, 3, 1, 90), sp(P, "w_spawn", "spawnling", 18, 24, 3, 3, 60),
        # south loop (duo / small team): lurkers and shamblers round the pond
        sp(P, "sw_lurk", "bog_lurker", 22, 44, 3, 2, 80), sp(P, "s_sham", "rootbound_shambler", 32, 54, 3, 2, 90),
        sp(P, "s_cap", "sporecap", 50, 54, 3, 1, 90), sp(P, "se_spit", "fen_spitter", 62, 48, 3, 2, 75),
        sp(P, "se_sham", "rootbound_shambler", 64, 38, 3, 2, 90),
        # the Fungus Ring: sporecaps among shamblers (a team pull)
        sp(P, "ring_cap", "sporecap", 72, 32, 3, 2, 100), sp(P, "ring_sham", "rootbound_shambler", 70, 30, 3, 2, 100),
    ]
    teleports = [{"pos": [0, 30], "to_map": "mirefen_verge", "to_pos": [77, 28]},
                 {"pos": [83, 30], "to_map": "blighted_ruins", "to_pos": [3, 30]}]
    must = {"west": (1, 30), "east": (82, 30), "abbey stair": (70, 4), "sanctum gate": (72, 56), "marker": (16, 31)}
    for s in spawns:
        must[s["id"]] = tuple(s["center"])
    check("rootwood_hollow", rows, (2, 30), must, objects, spawns)
    write("rootwood_hollow", {
        "id": "rootwood_hollow", "name": "Rootwood Hollow", "area_type": "hunt", "width": W, "height": H,
        "spawn_point": [3, 30], "ambient": [0.74, 0.82, 0.72],
        "npcs": [], "objects": objects, "teleports": teleports, "spawns": spawns,
        "monster_block": [[66, 53, 78, 59]], "chase": CHASE_OPEN, "rows": rows})


# =========================================================================================
# Caves: carved from solid rock with noisy chambers and tunnels.
# =========================================================================================
def cave_decor(g, seed, floor, wall):
    g.scatter("K", 0.05, on={floor}, seed=seed + 1, near={wall}, near_d=1, spacing=3)
    g.scatter("*", 0.012, on={floor}, seed=seed + 2, near={wall}, near_d=2, spacing=5)
    g.scatter("p", 0.01, on={floor}, seed=seed + 3, spacing=6)
    g.scatter("(", 0.008, on={floor}, seed=seed + 4, near={WATER}, near_d=2, spacing=6)


# C1  PEAT GROTTOS (64 x 48): the entry chamber (no monsters), the West Gallery loop (solo),
# the Root Hall (team boxes) and the East Warren, then the stair down. Circular: the gallery
# loop and the big ring (entry -> north gallery -> root hall -> south tunnel -> entry).
def grottos():
    W, H = 64, 48
    g = Grid(W, H, "9", seed=59)
    F = "8"
    chambers = [(8, 24, 4, 3), (19, 12, 6, 4), (19, 36, 6, 4), (34, 24, 8, 6), (50, 11, 6, 4), (50, 37, 7, 4), (58, 24, 3, 3),
                (31, 5, 4, 2.5), (36, 42, 4, 2.5)]
    for i, (cx, cy, rx, ry) in enumerate(chambers):
        g.blob(cx, cy, rx, ry, F, 0.22, i, force=True)
    tunnels = [[(8, 24), (20, 12), (34, 24), (20, 36), (8, 24)],        # the West Gallery loop
               [(20, 12), (30, 6), (50, 12), (58, 24), (50, 36), (36, 42), (20, 36)],   # the big ring
               [(34, 24), (50, 12)], [(34, 24), (50, 36)], [(34, 24), (58, 24)]]
    for i, t in enumerate(tunnels):
        g.path(t, 2.4, F, 0.5, 10 + i, force=True)
    g.blob(34, 24, 3.5, 2.5, WATER, 0.2, 30)                               # a peat pool in the Root Hall
    g.blob(52, 38, 2.5, 2, WATER, 0.2, 31)
    g.rect(4, 22, 6, 26, F, force=True)
    cave_decor(g, 40, F, "9")
    rows = g.rows()
    objects = [
        portal(5, 24, "cave_exit", "Way Out", "mirefen_verge", (11, 48)),
        portal(60, 24, "peat_stair_down", "Stair Down", "peat_depths", (6, 22)),
        sign(9, 21, "warden_board", "Scratched Warning",
             "Scratched into the peat: \"Left: the gallery, a short ring. Right: the Root Hall, wide enough for a whole party. The wisps light up the dark; they hit from afar.\"\n\n"
             "\"Further east, a stair down. Down there the toads are venomous.\""),
    ]
    P = "grottos"
    spawns = [
        sp(P, "gal_n", "peat_crawler", 20, 12, 4, 3, 70), sp(P, "gal_s", "peat_crawler", 20, 36, 4, 3, 70),
        sp(P, "gal_wisp", "mirelight_wisp", 14, 30, 2, 1, 80),
        sp(P, "hall_a", "peat_crawler", 32, 21, 4, 4, 65), sp(P, "hall_b", "peat_crawler", 37, 27, 4, 4, 65),
        sp(P, "hall_wisp", "mirelight_wisp", 34, 24, 5, 2, 70), sp(P, "hall_cap", "sporecap", 30, 27, 2, 1, 75),
        sp(P, "ne", "peat_crawler", 50, 12, 4, 3, 80), sp(P, "ne_wisp", "mirelight_wisp", 46, 10, 2, 1, 80),
        sp(P, "se", "peat_crawler", 50, 36, 4, 3, 80), sp(P, "se_cap", "sporecap", 54, 34, 2, 1, 100),
        sp(P, "s", "peat_crawler", 36, 42, 3, 2, 80), sp(P, "n", "mirelight_wisp", 30, 6, 2, 1, 80),
    ]
    must = {"exit": (5, 24), "stair": (60, 24)}
    for s in spawns:
        must[s["id"]] = tuple(s["center"])
    check("peat_grottos", rows, (6, 24), must, objects, spawns)
    write("peat_grottos", {
        "id": "peat_grottos", "name": "Peat Grottos", "area_type": "cave", "width": W, "height": H,
        "spawn_point": [6, 24], "ambient": [0.62, 0.55, 0.5],
        "npcs": [], "objects": objects, "teleports": [], "spawns": spawns,
        "monster_block": [[3, 21, 7, 27]], "chase": CHASE_CAVE, "torch": LANTERN, "rows": rows})


# C2  PEAT DEPTHS (56 x 44): a ring tunnel round the flooded Toad Warren, three side warrens
# (dead ends are short and hold a pull each), the Venom Pools in the south-east.
def depths():
    W, H = 56, 44
    g = Grid(W, H, "9", seed=67)
    F = "8"
    ring = [(8, 22), (16, 8), (30, 6), (44, 10), (48, 22), (44, 35), (30, 38), (16, 36), (8, 22)]
    g.path(ring, 2.6, F, 0.6, 1, force=True)
    for i, (cx, cy, rx, ry) in enumerate([(28, 22, 9, 6), (6, 22, 4, 4), (16, 8, 5, 4), (44, 10, 5, 4), (48, 22, 5, 5),
                                          (44, 35, 6, 4), (16, 36, 6, 4), (30, 38, 5, 3)]):
        g.blob(cx, cy, rx, ry, F, 0.22, 10 + i, force=True)
    g.path([(16, 8), (28, 22)], 2.6, F, 0.6, 20, force=True)
    g.path([(44, 35), (28, 22)], 2.6, F, 0.6, 21, force=True)
    g.blob(28, 22, 4, 2.5, WATER, 0.25, 30)                                # the warren's pool
    g.blob(46, 36, 2.5, 1.5, "?", 0.2, 31)                                 # the Venom Pools
    g.blob(41, 34, 1.5, 1.2, "?", 0.2, 32)
    cave_decor(g, 50, F, "9")
    g.scatter("(", 0.05, on={F}, seed=60, near={WATER, "?"}, near_d=2, spacing=3)
    rows = g.rows()
    objects = [
        portal(4, 22, "peat_stair_up", "Stair Up", "peat_grottos", (58, 24)),
        sign(9, 19, "warden_board", "Last Words",
             "A warden's slate, the chalk smeared: \"The toads down here spit venom that keeps burning. Antidote helps; so does not standing in their way.\""),
    ]
    P = "depths"
    spawns = [
        sp(P, "nw", "venomtongue_toad", 16, 8, 3, 2, 90), sp(P, "nw_crawl", "peat_crawler", 22, 7, 3, 2, 80),
        sp(P, "n", "venomtongue_toad", 32, 6, 3, 2, 90), sp(P, "ne", "venomtongue_toad", 44, 10, 3, 2, 90),
        sp(P, "e_wisp", "mirelight_wisp", 48, 22, 3, 2, 90), sp(P, "e_crawl", "peat_crawler", 48, 18, 3, 2, 80),
        sp(P, "se", "venomtongue_toad", 44, 34, 3, 3, 100), sp(P, "s", "peat_crawler", 30, 38, 3, 3, 80),
        sp(P, "sw", "venomtongue_toad", 16, 36, 3, 2, 90), sp(P, "warren", "venomtongue_toad", 28, 19, 4, 4, 75),
        sp(P, "warren_wisp", "mirelight_wisp", 24, 25, 3, 2, 75),
        sp(P, "warren_keeper", "brood_keeper", 32, 25, 2, 1, 160),             # the warren's matron (a team pull)
    ]
    must = {"stair up": (4, 22)}
    for s in spawns:
        must[s["id"]] = tuple(s["center"])
    check("peat_depths", rows, (6, 22), must, objects, spawns)
    write("peat_depths", {
        "id": "peat_depths", "name": "Peat Depths", "area_type": "cave", "width": W, "height": H,
        "spawn_point": [6, 22], "ambient": [0.52, 0.5, 0.5],
        "npcs": [], "objects": objects, "teleports": [], "spawns": spawns,
        "monster_block": [[3, 20, 6, 24]], "chase": CHASE_CAVE, "torch": LANTERN, "rows": rows})


# =========================================================================================
# Drowned abbey ruins (Sunken Galleries, Drowned Crypts): masonry halls, flooded floors.
# =========================================================================================
def room(g, x0, y0, x1, y1, floor="$"):
    g.rect(x0, y0, x1, y1, floor, force=True)


def flood(g, x0, y0, x1, y1, seed):
    """Shallow water over part of a hall, with a deeper pool or two."""
    for i in range(3):
        cx = x0 + 2 + int((x1 - x0 - 4) * ((i * 37 + seed) % 100) / 100.0)
        cy = y0 + 2 + int((y1 - y0 - 4) * ((i * 61 + seed * 7) % 100) / 100.0)
        g.blob(cx, cy, 3, 2, SHALLOW, 0.3, seed + i, only={"$"})


# D1  SUNKEN GALLERIES (70 x 50): the Cloister (a square ring round a flooded courtyard: the
# main loop, both ways), the Chapter House (team hall) in the north, chapels west and south,
# the stair down in the east.
def galleries():
    W, H = 70, 50
    g = Grid(W, H, "@", seed=73)
    room(g, 4, 21, 12, 29)                                    # the stair landing (no monsters)
    room(g, 12, 23, 18, 27)
    # the Cloister: a corridor ring (5 wide) round the courtyard
    room(g, 18, 12, 52, 16); room(g, 18, 35, 52, 39); room(g, 18, 12, 22, 39); room(g, 48, 12, 52, 39)
    # the courtyard behind an arcade (a wall with an opening every 5 tiles)
    room(g, 24, 18, 46, 33)
    for x in range(23, 48):
        g.put(x, 17, "@", force=True); g.put(x, 34, "@", force=True)
    for y in range(17, 35):
        g.put(23, y, "@", force=True); g.put(47, y, "@", force=True)
    for x in range(26, 45, 5):
        g.rect(x, 17, x + 1, 17, "$", force=True); g.rect(x, 34, x + 1, 34, "$", force=True)
    for y in range(20, 32, 5):
        g.rect(23, y, 23, y + 1, "$", force=True); g.rect(47, y, 47, y + 1, "$", force=True)
    g.blob(35, 25, 7, 4, SHALLOW, 0.25, 1, only={"$"})
    g.blob(35, 25, 3, 2, "w", 0.2, 2, only={"$", SHALLOW})
    for (x, y) in ((27, 21), (43, 21), (27, 30), (43, 30)):
        g.put(x, y, ")", force=True)
    # the Chapter House (north, team): a wide hall with pillars, one wide door
    room(g, 24, 2, 46, 10); room(g, 33, 11, 37, 11)
    for x in (29, 35, 41):
        for y in (4, 8):
            g.put(x, y, ")", force=True)
    flood(g, 24, 2, 46, 10, 5)
    # chapels: west (solo) and south (duo)
    room(g, 4, 33, 15, 44); room(g, 16, 37, 17, 40)
    flood(g, 4, 33, 15, 44, 9)
    room(g, 24, 41, 46, 47); room(g, 33, 40, 37, 40)
    g.blob(35, 44, 4, 2, "?", 0.2, 12, only={"$"})
    # the east wing and the stair down
    room(g, 54, 22, 65, 30); room(g, 53, 24, 53, 28)
    g.blob(60, 26, 2, 1.5, SHALLOW, 0.2, 14, only={"$"})
    g.scatter("-", 0.02, on={"$"}, seed=15, near={"@"}, near_d=1, spacing=5)
    rows = g.rows()
    rows = [r for r in rows]
    objects = [
        portal(5, 25, "abbey_stair_up", "Abbey Stair", "rootwood_hollow", (70, 6)),
        portal(64, 26, "abbey_stair_down", "Crypt Stair", "drowned_crypts", (6, 21)),
        sign(9, 22, "warden_board", "Drowned Prayer",
             "Carved over the door: \"Brothers of the Mire, keep the waters clean and the Mother sleeps.\" Below, in fresh chalk: \"The sentries still guard the cloister. Their armour turns blades; the chanters behind them mend them and spit poison.\""),
    ]
    P = "galleries"
    spawns = [
        sp(P, "cl_w", "drowned_sentry", 20, 25, 3, 2, 100), sp(P, "cl_n", "drowned_sentry", 35, 13, 4, 2, 100),
        sp(P, "cl_e", "drowned_sentry", 50, 25, 3, 2, 100), sp(P, "cl_s", "venomtongue_toad", 35, 37, 4, 2, 90),
        sp(P, "court", "venomtongue_toad", 29, 21, 3, 2, 90), sp(P, "court_ch", "drowned_chanter", 41, 30, 3, 1, 110),
        sp(P, "chap", "drowned_sentry", 35, 6, 6, 4, 80), sp(P, "chap_ch", "drowned_chanter", 31, 9, 2, 2, 85),
        sp(P, "chap_t", "venomtongue_toad", 42, 4, 3, 3, 80),
        sp(P, "west", "venomtongue_toad", 9, 38, 3, 2, 90), sp(P, "west_s", "drowned_sentry", 12, 42, 2, 1, 100),
        sp(P, "south", "drowned_sentry", 30, 44, 4, 2, 100), sp(P, "south_ch", "drowned_chanter", 42, 45, 2, 1, 110),
        sp(P, "east", "peat_crawler", 58, 24, 3, 3, 80),
    ]
    must = {"stair up": (5, 25), "stair down": (64, 26)}
    for s in spawns:
        must[s["id"]] = tuple(s["center"])
    check("sunken_galleries", rows, (7, 25), must, objects, spawns)
    write("sunken_galleries", {
        "id": "sunken_galleries", "name": "Sunken Galleries", "area_type": "dungeon", "width": W, "height": H,
        "spawn_point": [7, 25], "ambient": [0.6, 0.66, 0.64],
        "npcs": [], "objects": objects, "teleports": [], "spawns": spawns,
        "monster_block": [[4, 21, 11, 29]], "chase": CHASE_CAVE, "torch": ABBEY_LANTERN, "rows": rows})


# D2  DROWNED CRYPTS (60 x 44): three great crypt halls joined by a ring of passages (team
# hunt: boxes of eight in every hall), ossuary niches along the ring.
def crypts():
    W, H = 60, 44
    g = Grid(W, H, "@", seed=79)
    room(g, 3, 18, 9, 24)                                     # stair landing
    halls = [(12, 4, 28, 16), (32, 4, 54, 16), (12, 28, 28, 40), (32, 28, 54, 40)]
    for (x0, y0, x1, y1) in halls:
        room(g, x0, y0, x1, y1)
        for x in range(x0 + 4, x1 - 2, 6):
            for y in (y0 + 3, y1 - 3):
                g.put(x, y, ")", force=True)
    room(g, 9, 19, 56, 23)                                    # the central gallery (west-east)
    room(g, 18, 16, 22, 28); room(g, 42, 16, 46, 28)          # the cross passages (the ring)
    room(g, 29, 8, 32, 12); room(g, 29, 32, 32, 36)
    for i, (x0, y0, x1, y1) in enumerate(halls):
        flood(g, x0, y0, x1, y1, 20 + i)
    g.blob(43, 34, 3, 2, "?", 0.2, 40, only={"$", SHALLOW})
    g.blob(20, 10, 2, 1.5, "w", 0.2, 41, only={"$", SHALLOW})
    for x in range(14, 55, 10):                               # ossuary niches along the gallery
        g.put(x, 18, "-", force=True); g.put(x + 2, 24, "-", force=True)
    rows = g.rows()
    objects = [
        portal(4, 21, "abbey_stair_up", "Crypt Stair", "sunken_galleries", (63, 26)),
        sign(7, 18, "warden_board", "Crypt Door",
             "\"Here the brothers lie, and those who drowned with them stand watch.\" The door is scarred by many blades."),
    ]
    P = "crypts"
    spawns = [
        sp(P, "nw", "drowned_sentry", 20, 10, 5, 4, 105), sp(P, "nw_ch", "drowned_chanter", 16, 6, 2, 1, 115),
        sp(P, "nw_t", "venomtongue_toad", 25, 13, 3, 2, 100),
        sp(P, "ne", "drowned_sentry", 43, 10, 6, 4, 105), sp(P, "ne_ch", "drowned_chanter", 50, 7, 3, 2, 115),
        sp(P, "sw", "venomtongue_toad", 20, 34, 5, 3, 100), sp(P, "sw_s", "drowned_sentry", 15, 37, 3, 3, 105),
        sp(P, "se", "drowned_sentry", 43, 34, 6, 4, 105), sp(P, "se_ch", "drowned_chanter", 50, 37, 3, 2, 115),
        sp(P, "gal", "venomtongue_toad", 36, 21, 5, 2, 100),
    ]
    must = {"stair": (4, 21)}
    for s in spawns:
        must[s["id"]] = tuple(s["center"])
    check("drowned_crypts", rows, (6, 21), must, objects, spawns)
    write("drowned_crypts", {
        "id": "drowned_crypts", "name": "Drowned Crypts", "area_type": "dungeon", "width": W, "height": H,
        "spawn_point": [6, 21], "ambient": [0.52, 0.58, 0.58],
        "npcs": [], "objects": objects, "teleports": [], "spawns": spawns,
        "monster_block": [[3, 18, 8, 24]], "chase": CHASE_CAVE, "torch": ABBEY_LANTERN, "rows": rows})


# =========================================================================================
# E  BLIGHTED RUINS (80 x 60): the abbey town the Matriarch's blight swallowed. A great ring
# road round the Blighted Plaza, two side loops through broken cloisters, toxic pools,
# fungus everywhere. For strong characters (and strong groups).
# =========================================================================================
def ruins():
    W, H = 80, 60
    g = Grid(W, H, ";", seed=83)
    for i, (cx, cy, rx, ry) in enumerate([(64, 12, 5, 3), (12, 46, 4, 3)]):
        g.blob(cx, cy, rx, ry, "e", 0.35, i)                      # a little dead leaf litter
    # toxic pools
    for i, (cx, cy, rx, ry) in enumerate([(26, 12, 4, 2), (56, 30, 3, 4), (24, 46, 4, 3), (52, 52, 3, 2), (40, 40, 3, 2)]):
        g.blob(cx, cy, rx, ry, "?", 0.25, 10 + i)
    # the great ring road and the plaza
    ring = [(3, 30), (14, 18), (30, 8), (50, 8), (68, 18), (74, 30), (68, 44), (50, 54), (30, 54), (14, 44), (3, 30)]
    g.path(ring, 3.0, "$", 0.9, 1, force=True)
    g.blob(40, 30, 9, 7, "$", 0.2, 2, force=True)
    for (x, y) in ((33, 25), (47, 25), (33, 35), (47, 35)):
        g.put(x, y, ")", force=True)
    g.path([(14, 18), (31, 28)], 2.4, "$", 0.6, 3, force=True)
    g.path([(68, 44), (48, 33)], 2.4, "$", 0.6, 4, force=True)
    g.path([(50, 8), (44, 22)], 2.4, "$", 0.6, 5, force=True)
    g.path([(30, 54), (37, 37)], 2.4, "$", 0.6, 6, force=True)
    # broken cloisters (side loops): wall rings with gaps
    for (x0, y0, x1, y1) in ((6, 4, 18, 12), (60, 49, 73, 56)):
        g.rect(x0, y0, x1, y0, "@", True); g.rect(x0, y1, x1, y1, "@", True); g.rect(x0, y0, x0, y1, "@", True); g.rect(x1, y0, x1, y1, "@", True)
        g.rect(x0 + 1, y0 + 1, x1 - 1, y1 - 1, "$", force=True)
        cx, cy = (x0 + x1) // 2, (y0 + y1) // 2
        g.rect(cx - 2, y0, cx + 2, y0, "$", force=True); g.rect(cx - 2, y1, cx + 2, y1, "$", force=True)
        g.rect(x0, cy - 1, x0, cy + 1, "$", force=True); g.rect(x1, cy - 1, x1, cy + 1, "$", force=True)
        g.rect(cx - 1, cy - 1, cx + 1, cy + 1, "*", force=True)
    # broken wall stubs and rubble across the town
    g.scatter("@", 0.012, on={";", MUD}, seed=50, spacing=4)
    g.scatter(")", 0.012, on={";", MUD, "$"}, seed=51, spacing=5)
    g.scatter("*", 0.02, on={";", MUD}, seed=52, spacing=3)
    g.scatter("X", 0.012, on={";", MUD}, seed=53, spacing=4)
    g.scatter("^", 0.008, on={";"}, seed=54, spacing=6)
    g.scatter("(", 0.03, on={";", MUD}, seed=55, near={"?"}, near_d=1, spacing=3)
    edge_forest(g, 70, [(0, 26, 4, 34)], depth=3)
    g.put(0, 30, "$", force=True); g.rect(0, 29, 4, 31, "$", force=True)
    rows = g.rows()
    objects = [
        sign(6, 27, "mire_stele", "Abbey Milestone",
             "\"Abbey of the Still Water, one league.\" The rest is eaten away by a purple crust that glows faintly at night."),
    ]
    P = "ruins"
    spawns = [
        sp(P, "w", "drowned_sentry", 14, 22, 4, 3, 110), sp(P, "w_ch", "drowned_chanter", 18, 28, 3, 1, 120),
        sp(P, "nw", "venomtongue_toad", 9, 7, 2, 3, 100), sp(P, "n", "drowned_sentry", 40, 9, 5, 3, 110),
        sp(P, "n_ch", "drowned_chanter", 46, 14, 3, 2, 120), sp(P, "ne", "blightroot_colossus", 64, 14, 3, 1, 180),
        sp(P, "ne_t", "venomtongue_toad", 70, 20, 3, 3, 100), sp(P, "e", "drowned_sentry", 70, 32, 4, 3, 110),
        sp(P, "plaza", "blightroot_colossus", 40, 30, 4, 1, 180), sp(P, "plaza_ch", "drowned_chanter", 40, 27, 5, 2, 95),
        sp(P, "plaza_s", "drowned_sentry", 40, 34, 5, 4, 90),
        sp(P, "sw", "blightroot_colossus", 14, 46, 3, 1, 180), sp(P, "sw_t", "venomtongue_toad", 20, 52, 3, 3, 100),
        sp(P, "s", "drowned_sentry", 40, 53, 5, 3, 110), sp(P, "se", "venomtongue_toad", 64, 52, 2, 3, 100),
        sp(P, "se_ch", "drowned_chanter", 62, 44, 3, 2, 120),
    ]
    teleports = [{"pos": [0, 30], "to_map": "rootwood_hollow", "to_pos": [81, 30]}]
    must = {"west": (1, 30)}
    for s in spawns:
        must[s["id"]] = tuple(s["center"])
    check("blighted_ruins", rows, (2, 30), must, objects, spawns)
    write("blighted_ruins", {
        "id": "blighted_ruins", "name": "Blighted Ruins", "area_type": "hunt", "width": W, "height": H,
        "spawn_point": [3, 30], "ambient": [0.72, 0.66, 0.78],
        "npcs": [], "objects": objects, "teleports": teleports, "spawns": spawns,
        "chase": CHASE_OPEN, "rows": rows})


# =========================================================================================
# Frostfen Reach: a trail through the south tree line down to the Verge.
# =========================================================================================
def frostfen_link():
    path = os.path.join(MAPS, "frostfen_reach.json")
    d = json.load(open(path, encoding="utf-8"))
    rows = [list(r) for r in d["rows"]]
    for y in range(40, 48):
        for x in range(36, 39):
            rows[y][x] = "m"
    rows[41][35] = "J"                                       # a signpost at the trail head
    d["rows"] = ["".join(r) for r in rows]
    tps = [t for t in d["teleports"] if t.get("to_map") != "mirefen_verge"]
    tps.append({"pos": [37, 47], "to_map": "mirefen_verge", "to_pos": [39, 2]})
    d["teleports"] = tps
    objs = [o for o in d.get("objects", []) if o.get("key") != "verge_marker"]
    objs.append(sign(35, 43, "warden_board", "Wardens' Trail", "A plank nailed to a stake: \"South: the Mirefen Verge and the wardens' camp. Mind the spawnlings.\"",
                     key="verge_marker"))
    d["objects"] = objs
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        json.dump(d, f, indent=2, ensure_ascii=False)
        f.write("\n")


if __name__ == "__main__":
    verge()
    rootwood()
    grottos()
    depths()
    galleries()
    crypts()
    ruins()
    frostfen_link()
    print("swamp maps written")
