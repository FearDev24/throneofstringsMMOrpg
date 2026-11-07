"""The Ashfall Peaks, part 3 (D-128): the Sunken Forge under the volcano and its lord.

Tiles (lit top-left, the built place's brick courses, like the Orc Fortress it is drawn from):
  forge_wall / _face   basalt brick, warm umber mortar, a hot seam at the foot of the front
  forge_floor          worn basalt flagstones, iron-grey with dark joints
  forge_grate          an iron grate over the fire below (walkable): bars lit top-left, orange
                       and yellow glowing between them
  forge_dais           the raised slabs of the Quench Hall and the Heart Hall
Objects (32x32, recoloured from the fortress so the family reads the same: iron for bone, embers
for the cold glints): forge_gate (the Magma Depths' sealed gate), forge_iron_gate(_lit) (the
Heart Gate), heart_seal(_lit), quench_altar(_lit), forge_side_door(_lit), forge_portal(_lit),
forge_plaque, forge_ledger, forge_anvil; and drawn new: forge_bellows(_lit) (the four bellows of
the Bellows Song) and forge_furnace (decor: a furnace mouth with fire in it).
Monsters (16x16, 7 frames: 0 idle, 1-2-4-5 walk, 3 idle 2, 6 attack, auto outline):
  forge_thrall   new: a squat iron automaton, a visor slit and a furnace grille glowing in its
                 chest, a forge hammer on its right; the furnace flares at idle; attack: hammer up
  ember_wraith   the hollow wraith's cloak in smouldering crimson, a void face with molten eyes
                 and a lantern of fire
Boss (32x32, 7 frames): forgelord, the smith-lord of the mountain: a towering figure of black iron
and basalt, a horned helm with molten eyes, a furnace for a heart behind a grille (it beats: the
reason the mountain woke), chains on its wrists, a leather apron of iron plates, the great hammer
vertical on its right; idle 2: the heart flares; attack: the hammer raised over its head.
Corpses for the three. Item icons for the new items.

  python tools/art/forge_art.py
  godot --headless --path . --script res://tools/sprite_forge.gd -- <the files it prints>
"""
import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
written = []


def dump(d, path):
    with open(path, "w", encoding="utf-8", newline="\n") as fh:
        json.dump(d, fh, indent=2)
        fh.write("\n")
    written.append(path)


def hsh(x, y, s=0):
    return (((x * 73856093) ^ (y * 19349663) ^ (s * 83492791)) % 1000) / 1000.0


def recolour(src, dst, table, notes):
    d = json.load(open(src, encoding="utf-8"))
    d["id"] = os.path.basename(dst).replace(".sprite.json", "")
    d["palette"] = {k: table.get(v, v) for k, v in d["palette"].items()}
    d["notes"] = notes + " (recoloured from %s by tools/art/forge_art.py)" % os.path.basename(src).replace(".sprite.json", "")
    dump(d, dst)


# ---- tiles ----------------------------------------------------------------------------------
WALL_TOP = {"db_stone": "db_slate", "db_night": "db_umber", "db_charcoal": "db_charcoal", "db_black": "db_black"}
WALL_FACE = {"db_brown": "db_slate", "db_umber": "db_stone", "db_plum": "db_charcoal", "db_night": "db_crimson",
             "db_black": "db_black"}
FLOOR = {"db_stone": "db_charcoal", "db_slate": "db_stone", "db_charcoal": "db_night"}      # dark: thralls and wraiths stand off it
DAIS = {"db_stone": "db_stone", "db_slate": "db_slate", "db_charcoal": "db_charcoal"}
for suf in ("", "_v1", "_v2"):
    recolour("art_src/tiles/fort_wall%s.sprite.json" % suf, "art_src/tiles/forge_wall%s.sprite.json" % suf, WALL_TOP,
             "Forge wall top (D-128): basalt brick, warm mortar.")
    recolour("art_src/tiles/fort_wall_face%s.sprite.json" % suf, "art_src/tiles/forge_wall_face%s.sprite.json" % suf,
             WALL_FACE, "Forge wall front (D-128): basalt brick courses lit top-left, a hot seam at the foot.")
    # the fort dais's variants carry carved marks that read as a grid of boxes: the forge's raised
    # slabs are the floor's flagstones, a step paler
    recolour("art_src/tiles/fort_stone%s.sprite.json" % suf, "art_src/tiles/forge_dais%s.sprite.json" % suf, DAIS,
             "Forge dais (D-128): raised basalt flagstones, a step paler than the floor.")
for suf in ("", "_v1", "_v2", "_v3"):
    recolour("art_src/tiles/fort_stone%s.sprite.json" % suf, "art_src/tiles/forge_floor%s.sprite.json" % suf, FLOOR,
             "Forge floor (D-128): worn basalt flagstones, dark charcoal, lit edges, night joints.")


def grate(seed):
    """Iron bars every 4 px both ways (lit top-left: a light upper/left edge, a dark lower one),
    the fire glowing between them, hotter in the middle of each opening."""
    g = []
    for y in range(16):
        row = []
        for x in range(16):
            bx, by = x % 4, y % 4
            if bx == 0 or by == 0:
                row.append("s" if (by == 0 and bx != 0) or (bx == 0 and by != 0 and y % 8 < 4) else "S")
            elif bx == 3 or by == 3:
                row.append("K")                                         # the shadow under each bar
            else:
                hot = hsh(x // 4, y // 4, seed)
                row.append("y" if hot > 0.75 and bx == 1 and by == 1 else ("o" if hot > 0.35 else "c"))
        g.append("".join(row))
    return g


for i, sd in enumerate((3, 8)):
    dump({"id": "forge_grate" + ("" if i == 0 else "_v1"), "category": "tiles", "size": 16, "outline": "none",
          "notes": "Forge grate (D-128): an iron grate over the fire, walkable; bars lit top-left, the fire glowing "
                   "between them. (tools/art/forge_art.py)",
          "palette": {"s": "db_steel", "S": "db_slate", "K": "db_black", "o": "db_orange", "c": "db_crimson", "y": "db_yellow"},
          "frames": [grate(sd)]}, "art_src/tiles/forge_grate%s.sprite.json" % ("" if i == 0 else "_v1"))

# ---- objects --------------------------------------------------------------------------------
IRON = {"bone_hi": "db_steel", "bone": "db_slate", "bone_lo": "db_charcoal", "db_ice": "db_orange", "db_steel": "db_slate",
        "db_plum": "db_crimson", "db_brown": "db_charcoal", "db_umber": "db_black", "db_tan": "db_stone",
        "db_bronze": "db_bronze"}
for src, dst, what in (("orc_fortress_gate", "forge_gate", "The Forge Gate (D-128): black iron in the Magma Depths' rock, the lock glowing"),
                       ("orc_iron_gate", "forge_iron_gate", "The Heart Gate (D-128): an iron gate with an empty quench bowl in its lock"),
                       ("orc_iron_gate_lit", "forge_iron_gate_lit", "The Heart Gate, open for you"),
                       ("chief_seal", "heart_seal", "The Heart Seal (D-128): iron sealed over the forge-lord's hall"),
                       ("chief_seal_lit", "heart_seal_lit", "The Heart Seal, lit"),
                       ("war_altar", "quench_altar", "The Quench Altar (D-128): an iron basin on basalt, an iron mask in front"),
                       ("war_altar_lit", "quench_altar_lit", "The Quench Altar, steaming with the rite done"),
                       ("orc_side_door", "forge_side_door", "The forge's side door (D-128)"),
                       ("orc_side_door_lit", "forge_side_door_lit", "The forge's side door, open for you"),
                       ("orc_portal", "forge_portal", "The forge portal (D-128): a ring of iron"),
                       ("orc_portal_lit", "forge_portal_lit", "The forge portal, burning"),
                       ("orc_tablet", "forge_plaque", "An iron plaque riveted to basalt (D-128)"),
                       ("orc_lectern", "forge_ledger", "The smiths' ledger on an iron lectern (D-128)"),
                       ("orc_anvil", "forge_anvil", "A forge anvil (D-128)")):
    recolour("art_src/objects/%s.sprite.json" % src, "art_src/objects/%s.sprite.json" % dst, IRON, what)

E32 = "." * 32


def canvas(w=32, h=32):
    return [["."] * w for _ in range(h)]


def rect(g, x0, y0, x1, y1, c):
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            if 0 <= y < len(g) and 0 <= x < len(g[0]):
                g[y][x] = c


def ellipse(g, cx, cy, rx, ry, c, only=None):
    for y in range(len(g)):
        for x in range(len(g[0])):
            if ((x + 0.5 - cx) / rx) ** 2 + ((y + 0.5 - cy) / ry) ** 2 <= 1.0 and (only is None or g[y][x] in only):
                g[y][x] = c


def rows(g):
    return ["".join(r) for r in g]


def bellows(lit_frame=-1):
    """A pair of forge bellows on a basalt plinth: two boards (lit top-left) round a pleated
    leather bag, a long iron nozzle pointing down-right into a fire bowl, handles up-left. Lit:
    the bag full, the nozzle hot and a puff of sparks over the bowl (three frames)."""
    g = canvas()
    rect(g, 6, 27, 25, 29, "E")                                     # plinth
    rect(g, 6, 30, 25, 31, "K")
    rect(g, 7, 27, 24, 27, "C")
    full = lit_frame >= 0
    # the boards and the bag (a wedge narrowing to the right)
    for x in range(5, 21):
        half = int(5 - (x - 5) * 0.25) + (1 if full else 0)
        top, bot = 17 - half, 17 + half
        for y in range(top, bot + 1):
            if y == top:
                g[y][x] = "W" if x < 19 else "w"                     # upper board, lit
            elif y == bot:
                g[y][x] = "w"                                        # lower board in shade
            else:
                g[y][x] = "L" if (x % 3 == 0) else ("M" if y < 17 else "N")   # leather pleats
    for x in range(20, 27):                                          # the nozzle
        g[17][x] = "s" if not full else ("y" if x > 23 else "o")
        g[18][x] = "S" if not full else "c"
    rect(g, 1, 10, 4, 11, "W"); rect(g, 1, 22, 4, 23, "w")           # handles
    rect(g, 4, 11, 5, 13, "W"); rect(g, 4, 21, 5, 23, "w")
    rect(g, 22, 22, 28, 26, "C"); rect(g, 23, 22, 27, 22, "E")       # the fire bowl it feeds
    rect(g, 23, 23, 27, 23, "c" if not full else "o")
    rect(g, 24, 24, 26, 24, "K")
    if full:
        for i, (x, y) in enumerate(((25, 20), (26, 18), (24, 17), (27, 15), (25, 14), (26, 12))):
            if (i + lit_frame) % 3 != 0:
                g[y][x] = "y" if i % 2 else "o"
        g[22][25] = "Y"
    return rows(g)


BPAL = {".": "transparent", "E": "db_stone", "C": "db_slate", "K": "db_night", "W": "db_brown", "w": "db_umber",
        "L": "db_tan", "M": "db_brown", "N": "db_umber", "s": "db_steel", "S": "db_slate", "c": "db_crimson",
        "o": "db_orange", "y": "db_yellow", "Y": "db_white"}
dump({"id": "forge_bellows", "category": "objects", "size": 32, "outline": "auto",
      "notes": "Forge bellows (D-128): two boards round a pleated leather bag, an iron nozzle into a cold fire bowl, on a "
               "basalt plinth; lit top-left. (tools/art/forge_art.py)", "palette": BPAL, "frames": [bellows()]},
     "art_src/objects/forge_bellows.sprite.json")
dump({"id": "forge_bellows_lit", "category": "objects", "size": 32, "outline": "auto",
      "notes": "Forge bellows, breathing (D-128): the bag full, the nozzle hot, sparks over the bowl. (tools/art/forge_art.py)",
      "palette": BPAL, "frames": [bellows(f) for f in range(3)]}, "art_src/objects/forge_bellows_lit.sprite.json")


def furnace(frame):
    """A furnace against the wall: a basalt dome, an arched mouth with fire in it, a chimney lip."""
    g = canvas()
    ellipse(g, 16, 18, 13, 13, "C")
    ellipse(g, 13, 14, 9, 8, "E", only="C")                          # lit upper-left
    rect(g, 3, 28, 28, 31, "K")
    for y in range(4, 30):                                           # brick courses
        if y % 4 == 0:
            for x in range(32):
                if g[y][x] in "CE":
                    g[y][x] = "K" if x > 16 else "S"
    ellipse(g, 16, 24, 6, 6, "K")                                    # the mouth
    for y in range(19, 30):
        for x in range(10, 23):
            if g[y][x] == "K" and y > 20:
                v = hsh(x, y + frame * 7, 3)
                g[y][x] = "Y" if (v > 0.85 and y > 24) else ("y" if v > 0.6 else ("o" if v > 0.25 else "c"))
    rect(g, 13, 2, 19, 5, "C"); rect(g, 13, 2, 19, 2, "E")
    return rows(g)


dump({"id": "forge_furnace", "category": "objects", "size": 32, "outline": "auto",
      "notes": "Forge furnace (D-128, decor): a basalt dome of brick courses lit top-left, fire moving in its arched "
               "mouth. (tools/art/forge_art.py)",
      "palette": {".": "transparent", "C": "db_slate", "E": "db_stone", "S": "db_charcoal", "K": "db_black",
                  "c": "db_crimson", "o": "db_orange", "y": "db_yellow", "Y": "db_white"},
      "frames": [furnace(f) for f in range(4)]}, "art_src/objects/forge_furnace.sprite.json")


# ---- monsters -------------------------------------------------------------------------------
def save_monster(name, palette, frames, notes, size=16):
    d = {"id": name, "category": "monsters", "size": size, "outline": "auto", "notes": notes + " (tools/art/forge_art.py)",
         "palette": dict({".": "transparent"}, **palette), "frames": frames}
    for f in frames:
        assert len(f) == size and all(len(r) == size for r in f), name
    dump(d, "art_src/monsters/%s.sprite.json" % name)


THRALL_BODY = [
    "................",
    "................",
    ".....ssSSn......",
    "....sSSSSSn.....",
    "....SyyyyyN.....",
    "....nNNNNNN.....",
    "...ssSSSSSnn..W.",
    "..sSSnoOOonSn.W.",
    "..sSnnOyyOnnN.W.",
    "..SSnnoOOonnN.W.",
    "..nN.nnnnnn.NHHH",
    ".....SSnnnn..HsH",
    "................",
    "................",
    "................",
    "................",
]
LEGS = {
    0: ["....SSn..Sn.....", "....SSn..Sn.....", "...nNNN.nNN....."],
    1: ["....SSn...Sn....", "...SSn....Sn....", "..nNNN...nNN....."[:16]],
    2: ["....SSn.Sn......", "....SSnSn.......", "...nNNNNN......."],
}


def thrall(legs=0, flare=False, attack=False):
    body = [list(r) for r in THRALL_BODY]
    for i, r in enumerate(LEGS[legs]):
        body[12 + i] = list(r)
    if flare:
        for y in range(16):
            for x in range(16):
                if body[y][x] == "O":
                    body[y][x] = "y"
                elif body[y][x] == "o":
                    body[y][x] = "O"
    if attack:                                                       # the hammer goes up over the head
        for y in range(16):
            for x in range(13, 16):
                if body[y][x] in "WHs":
                    body[y][x] = "."
        for y in range(1, 9):
            body[y][13] = "W"
        for (x, y, c) in ((12, 0, "H"), (13, 0, "H"), (14, 0, "H"), (12, 1, "H"), (13, 1, "s"), (14, 1, "H")):
            body[y][x] = c
        body[7][12] = "S"
    return ["".join(r) for r in body]


save_monster("forge_thrall", {"s": "db_steel", "S": "db_slate", "n": "db_charcoal", "N": "db_night", "y": "db_yellow",
                              "o": "db_orange", "O": "db_crimson", "W": "db_brown", "H": "db_stone"},
             [thrall(0), thrall(1), thrall(2), thrall(0, flare=True), thrall(1), thrall(2), thrall(0, attack=True)],
             "Forge Thrall (Sunken Forge, hard, armoured): a squat iron automaton lit steel on the top-left sinking to "
             "charcoal and night, a visor slit glowing yellow, a furnace grille in its chest that flares at idle, a forge "
             "hammer on its right. Attack: the hammer raised over its head.")

wraith = json.load(open("art_src/monsters/hollow_wraith.sprite.json", encoding="utf-8"))
save_monster("ember_wraith", {"p": "db_crimson", "P": "db_plum", "N": "db_black", "V": "db_black", "h": "db_orange",
                              "e": "db_yellow", "o": "db_yellow", "O": "db_orange", "b": "db_stone", "w": "db_white"},
             wraith["frames"],
             "Ember Wraith (Sunken Forge, hard, casts fire from range): a tall hooded cloak of smouldering cloth, orange-lit "
             "folds sinking to crimson and plum, a void face with two molten eyes, an ashen hand holding a lantern of fire. "
             "Attack: the lantern is raised.")


# ---- the boss -------------------------------------------------------------------------------
def forgelord(legs=0, flare=False, attack=False):
    g = canvas()
    # legs and feet (frames 1-2 step)
    lx = {0: (9, 18), 1: (8, 19), 2: (10, 17)}[legs]
    for i, x0 in enumerate(lx):
        lift = 1 if (legs == 1 and i == 0) or (legs == 2 and i == 1) else 0
        rect(g, x0, 25 - lift, x0 + 4, 29 - lift, "n")
        rect(g, x0, 25 - lift, x0 + 1, 29 - lift, "S")
        rect(g, x0 - 1, 29 - lift, x0 + 5, 30 - lift, "K")
        rect(g, x0 - 1, 29 - lift, x0 + 1, 29 - lift, "s")
    # apron of iron plates over leather
    rect(g, 9, 20, 22, 26, "u")
    for x in range(9, 23, 3):
        rect(g, x, 21, x + 1, 25, "S")
        g[21][x] = "s"
    rect(g, 9, 20, 22, 20, "z")
    # torso: a broad iron chest, lit top-left
    rect(g, 6, 11, 25, 20, "n")
    rect(g, 6, 11, 15, 15, "S")
    rect(g, 6, 11, 25, 11, "s")
    rect(g, 6, 11, 6, 19, "s")
    rect(g, 24, 12, 25, 20, "K")
    # the furnace heart behind a grille
    ellipse(g, 15.5, 16, 4.5, 3.5, "c")
    ellipse(g, 15.5, 16, 3, 2.3, "o")
    ellipse(g, 15.5, 16, 1.6, 1.2, "Y" if flare else "y")
    for x in (13, 16, 19):
        for y in range(13, 20):
            if g[y][x] in "coyY":
                g[y][x] = "K"
    for (x, y) in ((11, 12), (20, 12), (11, 19), (20, 19)):
        g[y][x] = "z"                                                # rivets
    # shoulders: great pauldrons with lava seams
    for cx in (6, 25):
        ellipse(g, cx, 11, 4.5, 3, "S")
        ellipse(g, cx - 1, 10, 3, 1.6, "s", only="S")
        g[12][cx] = "c"
    # arms: left hangs with a chain; right holds the hammer
    rect(g, 2, 13, 5, 21, "n"); rect(g, 2, 13, 3, 21, "S")
    rect(g, 2, 22, 5, 24, "K")                                       # fist
    for y in range(17, 22):
        g[y][1] = "z" if y % 2 else "b"                              # chain on the wrist
    rect(g, 26, 13, 29, 19, "n"); rect(g, 26, 13, 27, 19, "S")
    rect(g, 26, 19, 29, 21, "K")
    # head: a horned helm, molten eyes, a beard of slag
    rect(g, 11, 3, 20, 10, "n")
    rect(g, 11, 3, 16, 6, "S")
    rect(g, 11, 3, 20, 3, "s")
    rect(g, 12, 7, 19, 7, "K")
    g[7][13] = g[7][14] = "y"
    g[7][17] = g[7][18] = "y"
    rect(g, 13, 9, 18, 10, "c")
    g[10][15] = g[10][16] = "o"
    for (x, y) in ((10, 3), (9, 2), (8, 1), (21, 3), (22, 2), (23, 1)):
        g[y][x] = "b"                                                # horns
    g[1][8] = g[1][23] = "s"
    # the hammer: vertical on the right, or raised over the head
    if not attack:
        rect(g, 28, 6, 28, 30, "w")
        rect(g, 29, 6, 29, 30, "u")
        rect(g, 26, 2, 31, 6, "n"); rect(g, 26, 2, 31, 2, "s"); rect(g, 26, 2, 26, 6, "S")
        rect(g, 27, 4, 30, 4, "c")
    else:
        rect(g, 26, 13, 29, 19, ".")                                 # the right arm goes up
        rect(g, 21, 2, 24, 11, "n"); rect(g, 21, 2, 22, 11, "S")
        rect(g, 22, 0, 23, 2, "w")
        for x in range(10, 24):
            g[0][x] = "w" if x < 22 else g[0][x]
        rect(g, 4, 0, 11, 3, "n"); rect(g, 4, 0, 11, 0, "s"); rect(g, 4, 0, 4, 3, "S")
        rect(g, 5, 2, 10, 2, "o")
        g[7][13] = g[7][14] = g[7][17] = g[7][18] = "Y"
    return rows(g)


save_monster("forgelord", {"K": "db_black", "n": "db_charcoal", "S": "db_slate", "s": "db_steel", "y": "db_yellow",
                           "Y": "db_white", "o": "db_orange", "c": "db_crimson", "u": "db_umber", "b": "db_brown",
                           "z": "db_bronze", "w": "db_brown"},
             [forgelord(0), forgelord(1), forgelord(2), forgelord(0, flare=True), forgelord(1), forgelord(2),
              forgelord(0, attack=True)],
             "The Forgelord (boss, 32x32): the smith-lord of the mountain, a towering figure of black iron lit steel on the "
             "top-left, a horned helm with molten eyes, a furnace heart glowing behind a grille in its chest (it flares at "
             "idle: the heartbeat that woke the mountain), lava seams in its pauldrons, a chain on the left wrist, an apron "
             "of iron plates over leather, the great hammer vertical on its right. Attack: the hammer raised over its head.",
             size=32)


# ---- corpses --------------------------------------------------------------------------------
def corpse(sid, pal, rws, notes, size=16):
    grid_ = ["." * size] * (size - len(rws)) + rws
    assert all(len(r) == size for r in grid_), sid
    dump({"id": "corpse_" + sid, "category": "effects", "size": size, "outline": "auto", "notes": notes + " (tools/art/forge_art.py)",
          "palette": dict({".": "transparent"}, **pal), "frames": [grid_]}, "art_src/effects/corpse_%s.sprite.json" % sid)


corpse("forge_thrall", {"s": "db_steel", "S": "db_slate", "n": "db_charcoal", "N": "db_night", "o": "db_crimson", "W": "db_brown",
                        "H": "db_stone"}, [
    "................",
    "...sSn..........",
    "..SSSnnn.WWWWHH.",
    ".sSnoonnN....HH.",
    ".nNNNNnNN.......",
    "..NN.SnnN.......",
    "................",
], "A fallen forge thrall: its iron shell split, the furnace in its chest gone to a last crimson glow, its hammer beside it.")
corpse("ember_wraith", {"p": "db_crimson", "P": "db_plum", "N": "db_black", "o": "db_orange", "b": "db_stone", "a": "db_slate"}, [
    "................",
    "....pp..........",
    "..ppPPpp..b.....",
    ".pPPNNPPpbo.....",
    "..aPaPaPaa......",
    "................",
], "An empty smouldering cloak on a spill of ash, its lantern guttering out.")
corpse("forgelord", {"K": "db_black", "n": "db_charcoal", "S": "db_slate", "s": "db_steel", "c": "db_crimson", "o": "db_orange",
                     "u": "db_umber", "w": "db_brown", "b": "db_brown", "a": "db_stone"}, [
    E32,
    "......sSSn......................",
    ".....sSnnnnb....................",
    "....sSSnnnnn.SSSSSnnnnn.........",
    "...SSnnnKcoK.SnnnnnnnnnKK.......",
    "..SnnnnnKooKnnnnnnnnnnnnnK..wwww",
    "..nnnnnnnKKnnnnnnuuuuuunnK..nnnn",
    "...KKnnnnnnnnnnnuuSuuSuuK...nnnn",
    "....KKKKaKaKaKaKaKaKaKaKK.......",
    "......aaaaaaaaaaaaaaaaaa........",
    E32,
], "The Forgelord fallen on its back: a mound of black iron, its furnace heart cooling to a crimson glow, the hammer "
   "dropped beside it.", size=32)


# ---- item icons -------------------------------------------------------------------------------
import item_art as IA  # noqa: E402

IA.T["ingot"] = [
    "................",
    "................",
    "................",
    "................",
    "................",
    "......AAAAAA....",
    ".....ABBBBBBC...",
    "....ABBBBBBCC...",
    "...ABBGBBBCCK...",
    "...BBBBBBCCK....",
    "...CCCCCCCK.....",
    "...KKKKKKK......",
    "................",
    "................",
    "................",
    "................"]
FORGE_ITEMS = {
    "slag_ingot": ("ingot", IA.P({"A": "db_stone", "B": "db_slate", "C": "db_charcoal", "K": "db_black", "G": "db_orange"})),
    "ember_essence": ("essence", IA.P({"G": "db_yellow", "H": "db_orange", "K": "db_crimson", "S": "db_white"})),
    "forge_heartstone": ("pearl", IA.P(IA.GOLD, {"G": "db_yellow", "H": "db_orange", "S": "db_white"})),
    "forgelord_hammer": ("hammer_sun_fine", IA.P({"A": "db_steel", "B": "db_slate", "C": "db_charcoal"}, {"Y": "db_orange", "Z": "db_crimson"},
                                                 IA.DARKWOOD, {"G": "db_yellow"}, IA.SHINE)),
    "heartfire_staff": ("staff_legend", IA.P({"A": "db_white", "G": "db_yellow", "H": "db_orange", "K": "db_crimson"},
                                            {"W": "db_slate", "E": "db_charcoal", "F": "db_black"}, IA.GOLD, IA.SHINE)),
    "forgeheart_amulet": ("amulet_fine", IA.P(IA.GOLD, {"G": "db_yellow", "H": "db_orange", "L": "db_steel", "M": "db_slate", "N": "db_charcoal"},
                                              IA.SHINE)),
}
saved = dict(IA.ITEMS)
IA.ITEMS.clear()
IA.ITEMS.update(FORGE_ITEMS)
for d in IA.build():
    dump(d, "art_src/items/%s.sprite.json" % d["id"])
IA.ITEMS.clear()
IA.ITEMS.update(saved)

print(" ".join(written))
