"""The Mire Matriarch's Sanctum (Update 3.0, D-089): the dungeon under the Blighted Abbey, its
three puzzles, its hunts, the lever room and the Matriarch's arena.

    PYTHONUTF8=1 python tools/maps/sanctum_map.py
    godot --headless --path . --script res://tools/resave_maps.gd -- matriarch_sanctum matriarch_lair

Entered from Rootwood Hollow (the Sanctum Gate, after the quest "Open the Waters"). Layout (80 x 66):

            Lever room (PZ, y1-5)  <- Heart Gate (seal)
                    |
  Still-House   Heart Chamber ---- Brood Galleries (team hunt)
      |               (Cradle, three veins)     |  Flooded Stair (gate: the sluices)
  Flooded Garden ---- Nave ---------------- Sluice Hall
  (3 springs,          |                     (3 valves, gauge, plaques)
   wellhead)        Entrance (safe) -- side door -> shortcut room -> portal to the lever room

Puzzles (everything checked by DungeonService, progress saved per character):
  1 Purification: gather shells and moonreed, brew quicklime / sporebane paste / antivenom at the
    Still-House, cure each spring with the right remedy (altars), then the wellhead runs clean
    (flag mire_sanctum.waters). The herbal names remedies by what they do; the springs show what
    is wrong with them: matching the two is the puzzle.
  2 Sluices: three valves (Moon, Sun, Root), the right state with the Root turned last drains the
    Flooded Stair (mire_sanctum.sluice). The gauge shows how close the state is; a wrong state
    costs nothing.
  3 Heart: the Brood Cradle takes an offering (mire_sanctum.brood); the three veins wake in the
    mural's order, each only once its task is done (mire_sanctum.heart_rite); the Heart Gate then
    opens (mire_sanctum.heart) onto the lever room.
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from swamp_kit import Grid, check, write, sp, sign  # noqa: E402
from swamp_maps import portal, room, ABBEY_LANTERN, CHASE_CAVE, SHALLOW  # noqa: E402

W, H = 80, 66
FLOOR = "["
WALL = "]"
SPAWN = (42, 60)
LEVER_ROOM = (30, 1, 46, 5)
EXIT = (35, 3)                       # where the shortcut portal and the arena's way out land
RIVER = (72, 54)                     # Rootwood Hollow, in front of the Sanctum Gate


def sanctum():
    g = Grid(W, H, WALL, seed=89)
    # ---- entrance (safe), side door, shortcut room
    room(g, 34, 54, 50, 62, FLOOR)
    room(g, 41, 63, 43, 63, FLOOR)
    room(g, 52, 55, 57, 61, "$")
    g.put(51, 58, FLOOR, force=True)                       # the side door stands here
    # ---- the Nave (hunt, the main loop's spine) and its door to the entrance
    room(g, 36, 28, 48, 50, FLOOR); room(g, 40, 51, 44, 53, FLOOR)
    for y in (31, 36, 41, 46):
        g.put(38, y, ")", force=True); g.put(46, y, ")", force=True)
    g.blob(42, 39, 2, 3, SHALLOW, 0.2, 3, only={FLOOR})
    # ---- the Flooded Garden (west): marsh round a pond, three springs on its shores
    room(g, 4, 30, 32, 52, "0")
    room(g, 33, 37, 35, 43, FLOOR)
    g.blob(18, 41, 7, 4.5, "w", 0.25, 4, only={"0"})
    g.ring(18, 41, 7, 4.5, 2, SHALLOW, 0.2, 5, only={"0"})
    g.scatter("R", 0.05, region=(4, 30, 32, 52), on={"0"}, seed=6, near={"w", SHALLOW}, near_d=1, spacing=2)
    g.scatter("*", 0.015, region=(4, 30, 32, 52), on={"0"}, seed=7, spacing=5)
    # ---- the Still-House (north of the garden): the brothers' workroom
    room(g, 8, 20, 20, 27, "$"); room(g, 13, 28, 15, 29, "$")
    # ---- the Sluice Hall (east): a channel under the three valves
    room(g, 52, 30, 76, 52, FLOOR)
    room(g, 49, 37, 51, 43, FLOOR)
    g.rect(54, 35, 74, 36, SHALLOW, force=True)
    for x in (58, 66, 72):
        g.put(x, 45, ")", force=True)
    g.blob(64, 48, 4, 2, SHALLOW, 0.25, 8, only={FLOOR})
    room(g, 64, 28, 64, 29, FLOOR)                          # under the Flooded Stair (gate at 64,29)
    # ---- the Brood Galleries (north-east, team): blighted halls, toxic pits, clutches
    room(g, 50, 6, 76, 27, ";")
    for (x0, x1) in ((50, 56), (70, 76)):
        g.rect(x0, 16, x1, 17, WALL, force=True)            # two half-walls: rooms joined round the pit
    g.blob(63, 16, 4, 3, "?", 0.25, 9, only={";"})
    g.blob(56, 9, 2, 1.5, "?", 0.2, 10, only={";"})
    g.blob(72, 23, 2, 1.5, "?", 0.2, 11, only={";"})
    g.scatter("(", 0.02, region=(50, 6, 76, 27), on={";"}, seed=12, spacing=4)
    g.scatter("*", 0.015, region=(50, 6, 76, 27), on={";"}, seed=13, spacing=5)
    # ---- the Heart Chamber (north): roots round the Heart, the Cradle, three veins
    room(g, 30, 8, 46, 22, ";")
    room(g, 47, 12, 49, 16, ";")
    g.rect(37, 13, 39, 14, "^", force=True)                 # the Heart's footprint (decor above it)
    for (x, y) in ((31, 9), (45, 9), (31, 21), (45, 21)):
        g.put(x, y, "^", force=True)
    # ---- the lever room (safe) and the Heart Gate below it
    room(g, *LEVER_ROOM, FLOOR)
    g.put(38, 6, FLOOR, force=True); g.put(38, 7, FLOOR, force=True)
    g.scatter("-", 0.02, region=(36, 28, 76, 52), on={FLOOR}, seed=15, near={WALL}, near_d=1, spacing=6)
    return g


# ---- puzzle 1: purification ------------------------------------------------------------------
HERBAL = ("The brothers' herbal, open on a lectern. Many pages are torn out; three remain:\n\n"
          "\"LIME. Burn three shells of the bog snail in the kiln. Quicklime scalds away whatever is LAID in still water.\"\n\n"
          "\"SPOREBANE. Two spore sacs and a stem of moonreed, ground in the mortar. The paste kills what GROWS in the dark and glows.\"\n\n"
          "\"ANTIVENOM. Two venom glands and moonreed, drawn through the still. It draws the black out of blood, and out of water.\"\n\n"
          "In the margin: \"Each spring sickens its own way. Give each its own cure; the wrong one is simply refused.\"")


def spring(x, y, kind, item, sick, cured):
    return {"type": "altar", "pos": [x, y], "sprite": "spring_" + kind, "name": "Sick Spring", "key": "spring_" + kind,
            "flag": "mire_sanctum.spring_" + kind, "share": 8, "needs": [{"id": item, "count": 1}],
            "need_text": sick + " None of what you carry would cure it.",
            "done_text": cured, "lit_text": "This spring runs clear for you."}


def gather(x, y, sprite, name, item, count, text):
    return {"type": "gather", "pos": [x, y], "sprite": sprite, "name": name, "item": item, "count": count,
            "cooldown_s": 90, "text": text, "empty_text": "You picked this clean. It will grow back in a while."}


def brew(x, y, sprite, name, needs, gives, text, hint):
    return {"type": "brew", "pos": [x, y], "sprite": sprite, "name": name, "needs": needs, "gives": {"id": gives, "count": 1},
            "text": text, "hint_text": hint}


# ---- puzzle 2: sluices -------------------------------------------------------------------------
SLUICE = {"group": "mire_sanctum.sluice", "flag": "mire_sanctum.sluice", "target": {"moon": 1, "sun": 0, "root": 1}, "last": "root",
          "done_text": "Far to the north something gurgles: the black water on the Flooded Stair sinks away.",
          "order_text": "The water drops, shudders, then rushes back. The Root must be the last turned.",
          "solved_text": "The stair is dry. The sluices stay as they are for you.", "share": 8}


def valve(x, y, key, name):
    d = {"type": "valve", "pos": [x, y], "sprite": "sluice_valve_" + key, "name": name, "key": key}
    d.update(SLUICE)
    return d


# ---- puzzle 3: the Heart ----------------------------------------------------------------------
def vein(x, y, kind, step, needs_flag, denied, ok):
    return {"type": "mechanism", "pos": [x, y], "sprite": "heart_vein_" + kind, "name": kind.capitalize() + " Vein", "key": "vein_" + kind,
            "puzzle": "mire_sanctum.heart_rite", "step": step, "steps": 3, "share": 8,
            "requires": ["flag:" + needs_flag], "denied": denied, "ok_text": ok,
            "done_text": "The three veins beat together. Above the chamber the Heart Gate unlocks with a sound like a breath.",
            "solved_text": "The veins already beat for you.",
            "wrong_text": "The veins go dark again. The rite must start from the first vein."}


OBJECTS = [
    # ---- entrance
    sign(38, 56, "mire_stele", "The Brothers' Warning",
         "Cut into the wall in the brothers' hand: \"Here the waters of the Mire were kept clean, and the Mother slept. If you read this, they are foul again.\"\n\n"
         "Under it, in Orla's chalk: \"West: the garden and its springs. East: the sluices. The Heart lies north, past the brood. Turn back if the poison takes you: it never stacks, but it never stops either.\""),
    portal(42, 63, "cave_exit", "Sanctum Gate", "rootwood_hollow", RIVER),
    {"type": "gate", "pos": [51, 58], "sprite": "sanctum_side_door", "name": "Side Door", "a": [50, 58], "b": [52, 58],
     "requires_any": ["flag:matriarch_sanctum.shortcut"],
     "denied": "A door of black oak with a pearl in its lock. It opens only for those who have beaten the Mire Matriarch."},
    portal(56, 58, "mire_portal", "Pearl Pool", "matriarch_sanctum", EXIT,
           requires_any=["flag:matriarch_sanctum.shortcut"], denied="The pearl light stands still and cold for you.", no_battle=True),
    # ---- puzzle 1: the Flooded Garden and the Still-House
    spring(8, 34, "spawn", "quicklime",
           "Pale spawn has been LAID thick in this spring; the water under it is grey and dead.",
           "The quicklime hisses through the spawn and scalds it away. Clear water wells up."),
    spring(28, 34, "fungus", "sporebane_paste",
           "Glowing caps GROW over this spring, rooted in the water itself, and they shine in the dark.",
           "The paste blackens the caps; they shrivel and sink. Clear water wells up."),
    spring(18, 50, "venom", "antivenom_draught",
           "A black slick lies on this spring, like venom drawn from a wound into the water.",
           "The antivenom spreads in rings and the black thins away. Clear water wells up."),
    {"type": "altar", "pos": [18, 32], "sprite": "sanctum_wellhead", "name": "Wellhead", "key": "wellhead",
     "flag": "mire_sanctum.waters", "share": 8, "needs": [],
     "requires": ["flag:mire_sanctum.spring_spawn", "flag:mire_sanctum.spring_fungus", "flag:mire_sanctum.spring_venom"],
     "denied": "The wellhead is dry. The pearl on the toad's crown is dull: three springs still feed it foul water.",
     "done_text": "Three clean springs meet in the wellhead. The pearl lights up teal, and the whole garden smells of rain.",
     "lit_text": "The wellhead runs clean for you."},
    gather(6, 46, "shell_bed", "Shell Bed", "bog_snail_shell", 2, "You pick chalky snail shells out of the silt"),
    gather(30, 47, "shell_bed", "Shell Bed", "bog_snail_shell", 2, "You pick chalky snail shells out of the silt"),
    gather(10, 51, "shell_bed", "Shell Bed", "bog_snail_shell", 2, "You pick chalky snail shells out of the silt"),
    gather(26, 50, "moonreed_clump", "Moonreed", "moonreed", 1, "You cut a stem of silver-tipped moonreed"),
    gather(6, 38, "moonreed_clump", "Moonreed", "moonreed", 1, "You cut a stem of silver-tipped moonreed"),
    gather(30, 41, "moonreed_clump", "Moonreed", "moonreed", 1, "You cut a stem of silver-tipped moonreed"),
    brew(10, 21, "lime_kiln", "Lime Kiln", [{"id": "bog_snail_shell", "count": 3}], "quicklime",
         "The shells crack in the kiln's heat and crumble into white quicklime.", "The kiln is hot, but has nothing to burn."),
    brew(14, 21, "herb_mortar", "Herb Mortar", [{"id": "spore_sac", "count": 2}, {"id": "moonreed", "count": 1}], "sporebane_paste",
         "You grind the sacs and the reed into a bitter grey paste.", "The mortar is empty."),
    brew(18, 21, "abbey_still", "Abbey Still", [{"id": "venom_gland", "count": 2}, {"id": "moonreed", "count": 1}], "antivenom_draught",
         "The still drips a clear, bitter draught into the jar.", "The still is cold and dry."),
    sign(14, 26, "herbal_lectern", "The Brothers' Herbal", HERBAL),
    # ---- puzzle 2: the Sluice Hall
    valve(58, 33, "moon", "Moon Sluice"),
    valve(64, 33, "sun", "Sun Sluice"),
    valve(70, 33, "root", "Root Sluice"),
    sign(56, 33, "plaque_moon", "Moon Plaque", "Under a carved crescent: \"When the Moon rises, the water may leave.\""),
    sign(62, 33, "plaque_sun", "Sun Plaque", "Under a carved sun: \"The Sun calls the flood back. Keep it shut while the stair drains.\""),
    sign(72, 33, "plaque_root", "Root Plaque", "Under carved roots: \"The Root holds the weight of the water. Loose it last, or it all comes back.\""),
    sign(54, 50, "plaque_wave", "The Sluice-Keeper's Rhyme",
         "Half worn away: \"Up with the Moon ... the Sun ... and the Root ...\" The rest is a smear of green slime. Someone scratched under it: \"the gauge never lies\"."),
    {"type": "gauge", "pos": [64, 47], "sprite": "water_gauge", "name": "Water Gauge", "title": "Water Gauge",
     "group": "mire_sanctum.sluice", "flag": "mire_sanctum.sluice", "target": {"moon": 1, "sun": 0, "root": 1},
     "levels": ["The water stands at the top mark: the stair is drowned.",
                "The water stands a hand below the top mark.",
                "The water stands near the lowest mark, trembling.",
                "The gauge is dry. The Flooded Stair is drained."]},
    {"type": "gate", "pos": [64, 29], "sprite": "flooded_stair", "name": "Flooded Stair", "a": [64, 30], "b": [64, 28],
     "requires": ["flag:mire_sanctum.sluice"],
     "denied": "Black water fills the stair to the ceiling. Something in the Sluice Hall must drain it."},
    # ---- puzzle 3: the Heart Chamber
    {"type": "altar", "pos": [34, 10], "sprite": "brood_cradle", "name": "Brood Cradle", "key": "cradle",
     "flag": "mire_sanctum.brood", "share": 8,
     "needs": [{"id": "brood_sac", "count": 1}, {"id": "spawn_jelly", "count": 2}],
     "need_text": "An empty nest of roots, cold. The mural shows a keeper laying her sac in it, and spawn heaped round it.",
     "done_text": "The cradle takes the sac and the spawn. The roots round it tighten and grow warm.",
     "lit_text": "The cradle is warm for you."},
    vein(33, 18, "water", 1, "mire_sanctum.waters",
         "The water vein stays dead: the Sanctum's waters are still foul.", "The water vein fills with teal light."),
    vein(38, 20, "stone", 2, "mire_sanctum.sluice",
         "The stone vein stays dead: the flood still stands in the stone.", "The stone vein grinds and glows grey."),
    vein(43, 18, "brood", 3, "mire_sanctum.brood",
         "The brood vein stays dead: nothing has been laid in the cradle.", "The brood vein pulses a sick green."),
    sign(42, 10, "mire_stele", "The Mural of the Mother",
         "A mural in the root-wall: a great toad sleeping in a pearl. Three veins run to her heart, and the brothers wrote under each:\n\n"
         "\"WATER first, for she was born of it. STONE second, for we walled her in. BROOD last, for she is mother.\"\n\n"
         "\"Wake them out of order and they all fall silent.\""),
    {"type": "seal", "pos": [38, 7], "sprite": "heart_gate", "name": "Heart Gate", "a": [38, 8], "b": [38, 6],
     "flag": "mire_sanctum.heart", "requires": ["flag:mire_sanctum.heart_rite"],
     "labels": {"flag:mire_sanctum.heart_rite": "the three veins, woken in order"},
     "denied": "A gate of basalt and living roots.",
     "done_text": "The roots of the Heart Gate unknot themselves. Beyond, the Matriarch's lever waits."},
    # ---- the lever room (bosses.json names its plates, exit and safe zone)
    {"type": "boss_lever", "pos": [45, 3]},
    portal(31, 3, "mire_portal", "Way Out", "matriarch_sanctum", SPAWN, no_battle=True),
    sign(40, 1, "mire_stele", "The Mother's Bed",
         "Carved over the lever: \"Below sleeps the Mother of the Mire. Stand on the stones, all of you who go, and pull.\" The Matriarch takes one group at a time."),
]

P = "sanctum"
SPAWNS = [
    # the Nave: the spine of every loop (solo / duo)
    sp(P, "nave_s", "drowned_sentry", 42, 47, 3, 2, 95), sp(P, "nave_m", "drowned_chanter", 42, 42, 3, 1, 110),
    sp(P, "nave_n", "drowned_sentry", 42, 31, 3, 2, 95), sp(P, "nave_t", "venomtongue_toad", 39, 36, 2, 2, 85),
    # the Flooded Garden: the springs' creatures (the gland and spore carriers of puzzle 1)
    sp(P, "gar_spawn", "spawnling", 10, 37, 3, 3, 60), sp(P, "gar_fung", "sporecap", 25, 35, 3, 2, 80),
    sp(P, "gar_root", "rootbound_shambler", 22, 47, 3, 2, 90), sp(P, "gar_toad", "venomtongue_toad", 13, 48, 3, 2, 85),
    sp(P, "gar_e", "venomtongue_toad", 28, 44, 2, 1, 85), sp(P, "gar_fung2", "sporecap", 7, 43, 2, 1, 80),
    # the Still-House
    sp(P, "still", "mirelight_wisp", 14, 24, 2, 2, 90),
    # the Sluice Hall
    sp(P, "slu_w", "drowned_sentry", 56, 41, 3, 2, 95), sp(P, "slu_e", "drowned_sentry", 72, 41, 3, 2, 95),
    sp(P, "slu_ch", "drowned_chanter", 64, 42, 3, 2, 110), sp(P, "slu_wisp", "mirelight_wisp", 68, 49, 3, 2, 90),
    # the Brood Galleries (team: boxes of eight round the pit)
    sp(P, "brood_w", "brood_keeper", 54, 12, 3, 2, 120), sp(P, "brood_e", "brood_keeper", 72, 12, 3, 2, 120),
    sp(P, "brood_s", "brood_keeper", 58, 23, 3, 1, 120), sp(P, "brood_t", "venomtongue_toad", 64, 9, 4, 3, 85),
    sp(P, "brood_t2", "venomtongue_toad", 66, 23, 4, 3, 85), sp(P, "brood_cr", "peat_crawler", 74, 20, 2, 2, 85),
    sp(P, "brood_col", "blightroot_colossus", 68, 18, 2, 1, 240),
    # the Heart Chamber (the brood sac and spawn carriers wait here too)
    sp(P, "heart_k", "brood_keeper", 40, 17, 3, 1, 140), sp(P, "heart_sh", "rootbound_shambler", 34, 15, 2, 2, 100),
]


def lair():
    """The Matriarch's bog (30 x 24): open mud for kiting, a ring of shallow water, roots and
    pools to read around; the boss stands in the middle, the group enters from the west."""
    g = Grid(30, 24, "/", seed=90)
    room(g, 2, 2, 27, 21, "8")
    g.blob(15, 12, 9, 7, "8", 0.2, 1)
    g.ring(15, 12, 10, 8, 2, SHALLOW, 0.2, 2, only={"8"})
    for (x, y) in ((8, 5), (22, 5), (8, 18), (22, 18)):
        g.blob(x, y, 1.5, 1, "w", 0.2, x + y, only={"8", SHALLOW})
    for (x, y) in ((11, 8), (19, 8), (11, 16), (19, 16)):
        g.put(x, y, "^", force=True)
    room(g, 2, 9, 5, 11, "8")
    g.put(3, 10, "8", force=True)
    # Art Pass 3.1 (D-090): her bog tells who lives here. Only the inner edge of the tree wall
    # changes (tiles that already block): clutches of her spawn, fungus, the bones of those who
    # came before, a wardens' lamp left behind, roots. The playable floor is the same.
    # Groups, not single tiles: a tree standing on the tile below would hide a lone prop (its
    # 32 px crown is y-sorted over it), so each group fills the edge down to an open tile.
    EDGE = {
        # west edge: spawn clutches and fungus by the way in, bones further south
        (1, 4): "*", (1, 5): "(", (1, 6): "(",
        (1, 13): "-", (1, 14): "(", (1, 15): "*",
        # east edge: her clutches, a dead warden's lamp
        (28, 4): "(", (28, 5): "*", (28, 6): "(",
        (28, 13): "<", (28, 14): "-", (28, 15): "(",
        # north edge (the tile below is mud: single props show)
        (4, 1): "*", (7, 1): "(", (11, 1): "^", (15, 1): "(", (19, 1): "^", (23, 1): "*", (26, 1): "<",
        # south edge: two-row groups down to the map's last row
        (7, 22): "-", (7, 23): "(", (8, 22): "*", (8, 23): "*",
        (20, 22): "(", (20, 23): "-", (21, 22): "*", (21, 23): "(",
    }
    for (x, y), ch in EDGE.items():
        assert g.at(x, y) == "/", (x, y, g.at(x, y))
        g.put(x, y, ch, force=True)
    rows = g.rows()
    data = {"id": "matriarch_lair", "name": "Mire Matriarch's Bog", "area_type": "boss", "width": 30, "height": 24,
            "spawn_point": [5, 10], "npcs": [], "objects": [],
            "teleports": [{"pos": [3, 10], "to_map": "matriarch_sanctum", "to_pos": list(EXIT)}],
            "spawns": [], "torch": ABBEY_LANTERN, "ambient": [0.55, 0.62, 0.58], "rows": rows}
    check("matriarch_lair", rows, (5, 10), {"boss": (15, 12), "exit": (3, 10)})
    write("matriarch_lair", data)


def build():
    g = sanctum()
    rows = g.rows()
    must = {"exit": (42, 63), "side door": (51, 58), "shortcut portal": (56, 58), "lever": (45, 3), "way out": (31, 3)}
    for o in OBJECTS:
        if o["type"] in ("altar", "gather", "brew", "valve", "gauge", "mechanism", "sign"):
            must["%s %s" % (o["type"], o.get("key", o["name"]))] = tuple(o["pos"])
    for s in SPAWNS:
        must[s["id"]] = tuple(s["center"])
    # The gates open per character; the map check walks them as open (objects that block
    # are only those that are not passages).
    blocking = [o for o in OBJECTS if o["type"] not in ("gate", "seal", "portal")]
    check("matriarch_sanctum", rows, SPAWN, must, blocking, SPAWNS)
    write("matriarch_sanctum", {
        "id": "matriarch_sanctum", "name": "Mire Matriarch's Sanctum", "area_type": "dungeon", "width": W, "height": H,
        "spawn_point": list(SPAWN), "ambient": [0.58, 0.64, 0.62],
        "npcs": [], "objects": OBJECTS, "teleports": [], "spawns": SPAWNS,
        "decor": [{"sprite": "mire_heart", "x": 37, "y": 13, "w": 3, "h": 2}],
        "monster_block": [[33, 54, 51, 63], [52, 55, 57, 61], [30, 1, 46, 7]],
        "chase": CHASE_CAVE, "torch": ABBEY_LANTERN, "rows": rows})


if __name__ == "__main__":
    build()
    lair()
    print("sanctum maps written")
