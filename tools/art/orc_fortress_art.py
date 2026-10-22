"""Orc Fortress art (Update 2.0, D-084): tiles, decor, interactive objects, the four new orcs
and the ritual item icons, as art_src/**/*.sprite.json for tools/sprite_forge.gd.

    PYTHONUTF8=1 python tools/art/orc_fortress_art.py
    godot --headless --path . --script res://tools/sprite_forge.gd -- all

Rules (docs/ART_STANDARD.md): objects and decor stand on ONE tile at the bottom-center of a
32x32 canvas and rise above it (depth); creatures are 16x16 with the 7-frame monster sheet;
walls have a front (`_face`). Light comes from the top-left.
"""
import copy
import json
import os

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SRC = os.path.join(ROOT, "art_src")

# one palette for all fortress objects (letters -> art_src/palette.json names)
PAL = {
    "K": "db_night", "k": "db_black", "C": "db_slate", "B": "db_steel", "A": "db_ice", "y": "db_white",
    "W": "db_brown", "w": "db_umber", "t": "db_tan", "u": "db_plum", "R": "db_crimson", "r": "db_rose",
    "Y": "db_yellow", "Z": "db_bronze", "O": "db_orange", "M": "db_olive", "G": "db_moss", "g": "moss_hi",
    "E": "db_stone", "s": "db_charcoal", "f": "db_peach", "P": "db_purple", "p": "db_pink", "L": "db_lime",
    "c": "db_cyan", "i": "db_sky", "h": "bone_hi", "H": "bone", "n": "bone_lo",
}


def blank(w=32, h=32):
    return [["."] * w for _ in range(h)]


def rect(g, x0, y0, x1, y1, k):
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            if 0 <= y < len(g) and 0 <= x < len(g[0]):
                g[y][x] = k


def px(g, pts, k):
    for x, y in pts:
        rect(g, x, y, x, y, k)


def shaded(g, x0, y0, x1, y1, hi, mid, lo):
    rect(g, x0, y0, x1, y1, mid)
    rect(g, x0, y0, x0, y1, hi); rect(g, x0, y0, x1, y0, hi)
    rect(g, x1, y0, x1, y1, lo); rect(g, x0, y1, x1, y1, lo)


def foot(g, x0=10, x1=21):
    rect(g, x0, 31, x1, 31, "K")


def save(cat, sid, frames, notes, size=32, outline="auto"):
    used = set()
    for f in frames:
        for row in f:
            used.update(row)
    pal = {".": "transparent"}
    for ch in sorted(used):
        if ch != ".":
            pal[ch] = PAL[ch]
    d = {"id": sid, "category": cat, "size": size, "outline": outline, "notes": notes + " (tools/art/orc_fortress_art.py)",
         "palette": pal, "frames": [["".join(r) for r in f] for f in frames]}
    os.makedirs(os.path.join(SRC, cat), exist_ok=True)
    with open(os.path.join(SRC, cat, sid + ".sprite.json"), "w", encoding="utf-8", newline="\n") as fh:
        json.dump(d, fh, indent=2)
        fh.write("\n")


# ---------------------------------------------------------------------------- tiles
def recolor(src_id, dst_id, mapping, notes):
    path = os.path.join(SRC, "tiles", src_id + ".sprite.json")
    if not os.path.exists(path):
        return False
    d = json.load(open(path, encoding="utf-8"))
    d["id"] = dst_id
    d["notes"] = notes + " (tools/art/orc_fortress_art.py, from %s)" % src_id
    d["palette"] = {k: mapping.get(v, v) for k, v in d["palette"].items()}
    with open(os.path.join(SRC, "tiles", dst_id + ".sprite.json"), "w", encoding="utf-8", newline="\n") as fh:
        json.dump(d, fh, indent=2)
        fh.write("\n")
    return True


FLOOR_MAP = {"db_mauve": "db_tan", "db_steel": "db_peach", "db_slate": "db_brown", "db_stone": "db_bronze"}   # sandy, lighter than the walls
WALL_MAP = {"db_purple": "db_umber", "db_indigo": "db_plum", "db_plum": "db_night", "db_mauve": "db_brown", "db_night": "db_black"}   # darker than the floor


def tiles():
    """Only the wall FRONTS still come from the dungeon wall here; the floors and the wall tops
    of every sector are drawn by tools/art/fort_ground_art.py (Art Pass 3.1, D-090)."""
    for sfx in ["", "_v1", "_v2"]:
        recolor("dungeon_wall_face" + sfx, "fort_wall_face" + sfx, WALL_MAP, "Orc fortress wall front: mud brick and timber.")


# ---------------------------------------------------------------------------- decor (1-tile, 32x32)
def orc_banner():
    g = blank()
    shaded(g, 15, 3, 16, 30, "t", "W", "w")              # pole
    rect(g, 13, 2, 18, 2, "Z"); rect(g, 15, 1, 16, 1, "Y")  # top cap
    shaded(g, 10, 5, 21, 21, "r", "R", "u")              # red cloth
    for x in range(10, 22, 3):                           # torn hem
        rect(g, x, 22, x + 1, 23, "R")
    rect(g, 13, 9, 18, 14, "K")                          # black skull mark
    rect(g, 14, 10, 17, 12, "y"); px(g, [(14, 11), (17, 11)], "K"); rect(g, 15, 13, 16, 13, "y")
    rect(g, 12, 29, 19, 30, "w"); foot(g, 11, 20)
    return g


def weapon_rack():
    g = blank()
    shaded(g, 7, 12, 24, 13, "t", "W", "w")              # top bar
    shaded(g, 7, 26, 24, 27, "t", "W", "w")              # bottom bar
    for x in (7, 24):
        shaded(g, x, 12, x, 30, "t", "W", "w")
    for i, x in enumerate((10, 14, 18, 22)):             # spears / axes
        rect(g, x, 6, x, 29, "w"); rect(g, x, 6, x, 6, "t")
        if i % 2 == 0:
            shaded(g, x - 1, 4, x + 1, 8, "A", "B", "C")
        else:
            shaded(g, x, 6, x + 2, 10, "A", "B", "C")
    foot(g, 6, 25)
    return g


def barricade():
    g = blank()
    for i, x in enumerate(range(6, 26, 4)):              # sharpened stakes
        top = 10 + (i % 2) * 3
        shaded(g, x, top, x + 2, 29, "t", "W", "w")
        px(g, [(x + 1, top - 1)], "t")
    shaded(g, 5, 18, 26, 19, "Z", "W", "w")              # cross beams
    shaded(g, 5, 25, 26, 26, "Z", "W", "w")
    rect(g, 4, 30, 27, 30, "w"); foot(g, 4, 27)
    return g


def brazier():
    g = blank()
    shaded(g, 10, 18, 21, 22, "A", "B", "C")             # iron bowl
    rect(g, 9, 17, 22, 17, "B")
    shaded(g, 14, 23, 17, 28, "B", "C", "K")             # stem
    shaded(g, 11, 29, 20, 30, "B", "C", "K")             # foot
    rect(g, 11, 13, 20, 16, "O")                         # flames
    rect(g, 12, 10, 19, 13, "O"); rect(g, 14, 7, 17, 10, "Y"); rect(g, 15, 5, 16, 7, "y")
    px(g, [(11, 12), (20, 11), (13, 8), (18, 8)], "R")
    rect(g, 13, 14, 18, 16, "Y")
    foot(g, 10, 21)
    return g


def bone_pile():
    g = blank()
    rect(g, 7, 24, 24, 30, "n")
    rect(g, 8, 22, 23, 26, "H"); rect(g, 10, 20, 21, 23, "h")
    shaded(g, 12, 15, 19, 21, "h", "H", "n")             # skull on top
    rect(g, 13, 17, 14, 18, "K"); rect(g, 17, 17, 18, 18, "K"); rect(g, 15, 20, 16, 20, "K")
    for (x0, y0, x1, y1) in [(6, 27, 12, 27), (19, 25, 26, 25), (9, 29, 15, 29)]:   # long bones
        rect(g, x0, y0, x1, y1, "h"); px(g, [(x0, y0 - 1), (x1, y1 - 1)], "h")
    foot(g, 6, 25)
    return g


# ---------------------------------------------------------------------------- interactive objects
def orc_tablet():
    g = blank()
    shaded(g, 9, 9, 22, 28, "E", "C", "K")               # standing slab
    rect(g, 10, 8, 21, 8, "E"); rect(g, 11, 7, 20, 7, "E")
    for y in (12, 15, 18, 21, 24):                       # carved lines
        rect(g, 12, y, 19, y, "K")
        px(g, [(12 + (y % 4), y - 1)], "B")
    shaded(g, 7, 29, 24, 30, "C", "s", "K"); foot(g, 7, 24)
    return g


def orc_lectern():
    g = blank()
    shaded(g, 14, 18, 17, 29, "h", "H", "n")             # bone post
    shaded(g, 8, 11, 23, 16, "t", "W", "w")              # book stand
    rect(g, 9, 9, 15, 12, "y"); rect(g, 16, 9, 22, 12, "y")   # open book pages
    rect(g, 15, 9, 16, 12, "R")
    for y in (10, 11):
        rect(g, 10, y, 14, y, "C"); rect(g, 17, y, 21, y, "C")
    shaded(g, 10, 29, 21, 30, "h", "H", "n"); foot(g, 10, 21)
    return g


def orc_banner_sign():
    g = orc_banner()
    rect(g, 12, 16, 19, 19, "y")                         # painted tallies under the skull
    for x in (13, 15, 17):
        rect(g, x, 16, x, 19, "K")
    return g


def orc_side_door(open_=False):
    """Barred oak door in a stone frame, iron bands and studs, a skull plate. Open (the shortcut
    is yours): the door stands ajar on its hinges and the passage behind shows dark."""
    g = blank()
    shaded(g, 5, 4, 26, 30, "E", "C", "K")               # stone frame
    rect(g, 7, 6, 24, 30, "K")                           # the doorway
    if open_:
        shaded(g, 7, 6, 11, 30, "t", "W", "w")           # the door swung in, seen edge-on
        for y in (10, 24):
            rect(g, 7, y, 11, y + 1, "B")
        rect(g, 12, 7, 24, 29, "k")
        rect(g, 13, 26, 23, 29, "w")                     # floor of the passage, lit by the doorway
        px(g, [(16, 27), (20, 28)], "W")
    else:
        shaded(g, 7, 6, 24, 30, "t", "W", "w")           # planks
        for x in (11, 15, 19):
            rect(g, x, 7, x, 29, "w")
        for y in (10, 24):                               # iron bands with studs
            shaded(g, 7, y, 24, y + 1, "A", "B", "C")
            px(g, [(9, y), (13, y), (17, y), (21, y)], "y")
        shaded(g, 13, 14, 18, 19, "h", "H", "n")         # skull plate
        rect(g, 14, 16, 14, 16, "K"); rect(g, 17, 16, 17, 16, "K"); rect(g, 15, 18, 16, 18, "K")
        shaded(g, 6, 16, 9, 18, "A", "B", "C")           # the bar across
        shaded(g, 22, 16, 26, 18, "A", "B", "C")
    rect(g, 4, 3, 27, 4, "E")                            # lintel
    foot(g, 5, 26)
    return g


def orc_iron_gate(open_=False):
    """The Tribute Gate: iron bars in a stone arch, an empty fire bowl for a lock. Open (the war
    altar burns for you, Update 3.1.1): the portcullis is hauled up into the arch, only its
    spiked foot shows, the passage behind is dark with a lit floor and the bowl burns."""
    g = blank()
    rect(g, 5, 3, 26, 4, "s"); rect(g, 5, 3, 6, 30, "s"); rect(g, 25, 3, 26, 30, "s")    # stone arch
    if open_:
        rect(g, 7, 5, 24, 30, "k")                       # the open passage
        rect(g, 8, 25, 23, 30, "w")                      # its floor, lit by the doorway
        px(g, [(11, 27), (17, 28), (21, 26)], "W")
        for x in range(8, 25, 3):                        # the raised bars: short stubs under the lintel
            shaded(g, x, 5, x + 1, 8, "A", "B", "C")
            px(g, [(x, 9)], "B")                         # spikes at their foot
        shaded(g, 7, 7, 24, 8, "A", "B", "C")            # the bottom rail, up in the arch
        shaded(g, 12, 13, 19, 17, "Z", "W", "w")         # the fire bowl, now burning
        rect(g, 13, 13, 18, 14, "O")
        px(g, [(14, 12), (16, 11), (17, 12), (15, 11)], "Y")
        px(g, [(16, 10)], "y")
    else:
        for x in range(8, 25, 3):                        # bars
            shaded(g, x, 5, x + 1, 30, "A", "B", "C")
        for y in (9, 20):
            shaded(g, 7, y, 24, y + 1, "A", "B", "C")
        shaded(g, 12, 13, 19, 17, "Z", "W", "w")         # empty fire bowl lock
        rect(g, 13, 14, 18, 15, "K")
    foot(g, 5, 26)
    return g


def chief_seal(lit=False):
    """A monolith door with an arched top: the crowned skull carved in relief, two sockets for the
    altar's flame (left) and the War Chant (right). Lit: both sockets burn and the seam glows."""
    g = blank()
    shaded(g, 5, 7, 26, 30, "E", "C", "K")               # stone body
    rect(g, 7, 5, 24, 6, "E"); rect(g, 9, 3, 22, 4, "E"); rect(g, 12, 2, 19, 2, "E")   # arched top
    rect(g, 10, 3, 21, 3, "y")                           # lit rim of the arch
    rect(g, 15, 5, 16, 29, "Y" if lit else "K")          # the split
    shaded(g, 10, 9, 21, 19, "h", "H", "n")              # skull relief
    rect(g, 12, 12, 14, 14, "K"); rect(g, 17, 12, 19, 14, "K")
    if lit:
        px(g, [(13, 13), (18, 13)], "O")
    rect(g, 13, 17, 18, 18, "n"); px(g, [(14, 18), (16, 18), (17, 17)], "K")
    rect(g, 10, 7, 21, 8, "Z"); px(g, [(10, 6), (13, 5), (15, 4), (18, 5), (21, 6)], "Y")   # bronze crown
    for (x0, flame) in ((8, "O"), (19, "L")):            # the two sockets
        shaded(g, x0, 22, x0 + 4, 27, "C", "s", "K")
        rect(g, x0 + 1, 23, x0 + 3, 26, "k")
        if lit:
            rect(g, x0 + 1, 24, x0 + 3, 26, "R" if flame == "O" else "M")
            rect(g, x0 + 2, 23, x0 + 2, 25, flame); px(g, [(x0 + 2, 22)], "Y" if flame == "O" else "g")
    foot(g, 5, 26)
    return g


def war_altar(lit=False):
    """A two-tier stone altar with a carved skull, an iron fire basin on top flanked by tusks.
    Lit (the tribute was paid): the basin burns."""
    g = blank()
    shaded(g, 4, 24, 27, 30, "E", "C", "K")              # lower tier
    shaded(g, 7, 17, 24, 24, "E", "C", "K")              # upper tier
    rect(g, 7, 17, 24, 17, "y" if lit else "E")
    shaded(g, 13, 19, 18, 23, "h", "H", "n")             # skull carved in front
    px(g, [(14, 20), (17, 20)], "K"); rect(g, 15, 22, 16, 22, "K")
    for x in (6, 10, 21, 25):                            # blood runs down the lower tier
        rect(g, x, 25, x, 26 + (x % 3), "R")
    shaded(g, 9, 12, 22, 16, "A", "B", "C")              # iron basin
    rect(g, 10, 12, 21, 12, "K")
    for (x0, d) in ((7, -1), (24, 1)):                   # curved tusks on the rim
        rect(g, x0, 10, x0, 15, "h"); px(g, [(x0 + d, 9), (x0 + d, 8)], "h"); px(g, [(x0 - d, 15)], "n")
    if lit:
        rect(g, 10, 9, 21, 12, "O"); rect(g, 11, 6, 20, 9, "O"); rect(g, 13, 4, 18, 6, "Y")
        rect(g, 14, 2, 17, 4, "y"); rect(g, 12, 10, 19, 12, "Y")
        px(g, [(10, 8), (21, 7), (12, 5), (19, 4)], "R")
    else:
        rect(g, 11, 13, 20, 13, "u"); px(g, [(13, 12), (17, 12)], "s")   # cold ash and dried blood
    foot(g, 4, 27)
    return g


def totem(top, lit=False):
    """A carved war post: brow, eyes and tusks cut into the wood (the tusks break the outline),
    rope lashings, a cairn at the foot, the verse's emblem on top. Lit (its verse was sung):
    the eyes burn and embers glow in the cairn."""
    g = blank()
    shaded(g, 12, 12, 19, 28, "t", "W", "w")             # post
    for x in (14, 17):
        rect(g, x, 20, x, 27, "w")                       # grain
    rect(g, 12, 15, 19, 15, "w"); rect(g, 12, 16, 19, 16, "t")   # brow ridge
    rect(g, 13, 17, 14, 18, "K"); rect(g, 17, 17, 18, 18, "K")   # eye holes
    px(g, [(13, 17), (18, 17)], "O" if lit else "R")
    if lit:
        px(g, [(14, 18), (17, 18)], "Y")
    rect(g, 13, 20, 18, 20, "K")                         # mouth
    for (x0, d) in ((11, -1), (20, 1)):                  # tusks out of the post
        rect(g, x0, 19, x0, 21, "h"); px(g, [(x0 + d, 18)], "h")
    rect(g, 12, 24, 19, 24, "Z"); rect(g, 12, 25, 19, 25, "t")   # rope lashing
    shaded(g, 8, 27, 23, 30, "E", "C", "K")              # cairn
    px(g, [(10, 27), (14, 26), (20, 27)], "E")
    if lit:
        px(g, [(11, 28), (16, 29), (21, 28)], "O"); px(g, [(13, 29), (19, 29)], "Y")
    top(g)
    foot(g, 8, 23)
    return g


def top_horn(g):
    """A great curled horn across the top: the widest emblem."""
    rect(g, 8, 8, 23, 11, "H"); rect(g, 8, 8, 23, 8, "h")
    rect(g, 5, 5, 8, 9, "h"); rect(g, 4, 2, 6, 5, "H"); px(g, [(4, 1)], "n")
    rect(g, 23, 5, 26, 10, "H"); rect(g, 26, 3, 27, 5, "n")
    for x in (11, 15, 19):
        rect(g, x, 8, x, 11, "n")                        # rings of the horn
    rect(g, 8, 11, 23, 11, "n")


def top_axe(g):
    """A double-bladed war axe, heads taller than the post is wide."""
    rect(g, 15, 1, 16, 12, "w")
    shaded(g, 17, 2, 24, 11, "A", "B", "C"); shaded(g, 7, 2, 14, 11, "A", "B", "C")
    rect(g, 24, 3, 25, 10, "B"); rect(g, 6, 3, 6, 10, "A")     # bevelled edges
    px(g, [(25, 2), (6, 2), (25, 11), (6, 11)], "C")
    rect(g, 15, 5, 16, 7, "R")                           # red binding


def top_skull(g):
    """A big skull with its jaw, green light in the sockets."""
    shaded(g, 9, 2, 22, 10, "h", "H", "n")
    rect(g, 11, 5, 14, 8, "K"); rect(g, 17, 5, 20, 8, "K"); px(g, [(12, 6), (18, 6)], "L")
    rect(g, 15, 8, 16, 9, "K")
    shaded(g, 11, 11, 20, 12, "h", "H", "n")             # jaw
    px(g, [(12, 11), (14, 11), (16, 11), (18, 11)], "K")


def top_banner(g):
    """A tall standard: the clan flag, a skull mark, a forked hem."""
    rect(g, 15, 0, 16, 12, "w"); px(g, [(15, 0)], "Z")
    shaded(g, 17, 1, 27, 10, "r", "R", "u")
    rect(g, 25, 9, 27, 11, "R"); px(g, [(26, 11)], ".")
    rect(g, 20, 3, 23, 6, "K"); px(g, [(21, 4), (22, 4)], "y")


def orc_portal(lit=False, phase=0):
    """A stone arch hung with tusks and a skull; inside, the war haze. Lit (it will take you):
    a turning vortex with a bright eye. Unlit: a dull, still red smoke."""
    g = blank()
    shaded(g, 4, 6, 8, 30, "E", "C", "K"); shaded(g, 23, 6, 27, 30, "E", "C", "K")   # pillars
    shaded(g, 4, 2, 27, 6, "E", "C", "K")                # lintel
    shaded(g, 13, 1, 18, 5, "h", "H", "n")               # skull keystone
    px(g, [(14, 3), (17, 3)], "K")
    for (x0, d) in ((9, 1), (22, -1)):                   # tusks hanging from the lintel
        rect(g, x0, 7, x0, 10, "h"); px(g, [(x0 + d, 11)], "h")
    rect(g, 9, 7, 22, 30, "K")
    if lit:
        rect(g, 10, 8, 21, 29, "u")
        spots = ((11, 10), (20, 12), (19, 25), (12, 27), (10, 18), (21, 20))
        for k, (x, y) in enumerate(spots[phase:] + spots[:phase]):
            if k % 2 == 0:
                rect(g, x, y, x + 1, y + 1, "R")
        for y in range(10, 28):                          # a spiral of rose light
            x = 15 + int(4 * __import__("math").sin(y * 0.6 + phase * 1.5708))   # the spiral turns a quarter per frame
            rect(g, x, y, x + 1, y, "r")
        rect(g, 13, 15, 18, 22, "R"); rect(g, 14, 16, 17, 21, "O"); rect(g, 15, 17, 16, 20, "Y")
        px(g, [(15, 18 + (phase % 2))], "y")                     # the bright eye shimmers
    else:
        rect(g, 10, 12, 21, 29, "u"); rect(g, 12, 16, 19, 28, "s")   # still smoke
        px(g, [(13, 20), (18, 24)], "u")
    foot(g, 4, 27)
    return g


def orc_fortress_gate():
    g = orc_iron_gate()
    rect(g, 13, 22, 18, 25, "h"); rect(g, 12, 23, 12, 24, "n")    # horn-shaped lock
    rect(g, 14, 23, 17, 24, "K")
    return g


# ---------------------------------------------------------------------------- occupation props (Art Pass 3.1, B3)
# Placed by the map's "decor" list on blocking tiles at the edges of the halls, in small
# compositions per sector (tools/maps/orc_fortress_map.py). One tile footprint each.
def orc_barrel():
    g = blank()
    shaded(g, 10, 15, 21, 30, "t", "W", "w")             # staves
    for y in (17, 23, 28):                               # iron hoops
        shaded(g, 10, y, 21, y, "A", "B", "C")
    rect(g, 11, 14, 20, 15, "w"); rect(g, 12, 14, 19, 14, "K")   # open top, dark inside
    px(g, [(13, 20), (18, 25)], "w")
    foot(g, 10, 21)
    return g


def orc_crate():
    g = blank()
    shaded(g, 7, 17, 24, 30, "t", "W", "w")              # front
    rect(g, 7, 15, 24, 16, "t"); rect(g, 8, 14, 23, 14, "t")     # lid seen from above
    for (x0, y0, x1, y1) in ((8, 18, 23, 29), (8, 29, 23, 18)):  # cross braces
        for k in range(16):
            x = x0 + (x1 - x0) * k // 15
            y = y0 + (y1 - y0) * k // 15
            rect(g, x, y, x, y, "w")
    rect(g, 11, 20, 14, 22, "R")                         # a painted clan mark
    foot(g, 7, 24)
    return g


def orc_sacks():
    g = blank()
    for (x0, y0, x1, y1) in ((5, 20, 15, 30), (16, 21, 26, 30), (10, 14, 21, 23)):
        shaded(g, x0, y0, x1, y1, "f", "t", "W")
        rect(g, (x0 + x1) // 2 - 1, y0 - 1, (x0 + x1) // 2 + 1, y0, "W")   # tied neck
    px(g, [(8, 25), (20, 26), (14, 18)], "W")
    px(g, [(24, 29), (25, 30)], "Y")                     # spilt grain
    foot(g, 5, 26)
    return g


def orc_cage():
    """A wooden cage with an old prisoner's bones: the orcs keep captives."""
    g = blank()
    shaded(g, 6, 8, 25, 10, "t", "W", "w")               # top beam
    shaded(g, 6, 28, 25, 30, "t", "W", "w")              # floor beam
    for x in range(7, 25, 4):
        shaded(g, x, 11, x + 1, 27, "t", "W", "w")
    rect(g, 10, 24, 17, 27, "H"); shaded(g, 12, 20, 16, 24, "h", "H", "n")   # bones and a skull
    px(g, [(13, 22), (15, 22)], "K")
    rect(g, 15, 3, 16, 7, "C")                           # chain
    foot(g, 6, 25)
    return g


def orc_bedroll():
    """A straw pallet with a furs blanket, low on the floor."""
    g = blank()
    shaded(g, 5, 22, 26, 29, "Y", "t", "W")              # straw
    shaded(g, 10, 21, 26, 28, "W", "w", "u")             # fur blanket
    for x in (13, 17, 21):
        rect(g, x, 22, x, 27, "u")
    shaded(g, 5, 21, 10, 25, "f", "t", "W")              # rolled head end
    rect(g, 4, 9, 4, 25, "w"); rect(g, 11, 9, 11, 21, "w")    # a hide stretched on a frame at the head
    shaded(g, 5, 10, 10, 18, "f", "t", "W"); rect(g, 4, 9, 11, 9, "W")
    px(g, [(7, 13), (8, 15)], "W")
    foot(g, 4, 26)
    return g


def orc_campfire():
    """A ring of stones, crossed logs and a low fire."""
    g = blank()
    for (x, y) in ((7, 27), (11, 29), (16, 30), (21, 29), (25, 27), (9, 24), (23, 24)):
        shaded(g, x - 1, y - 1, x + 1, y, "E", "C", "K")
    shaded(g, 10, 24, 21, 26, "t", "W", "w")             # logs
    shaded(g, 13, 22, 18, 27, "t", "W", "w")
    for y in range(10, 24):                              # a tapering flame, hot core
        half = max(1, (y - 9) // 3)
        rect(g, 16 - half, y, 15 + half, y, "O")
        if y > 14:
            rect(g, 16 - half + 1, y, 15 + half - 1, y, "Y")
    rect(g, 15, 9, 16, 11, "y"); px(g, [(12, 19), (19, 18), (14, 13), (18, 14)], "R")
    foot(g, 6, 26)
    return g


def orc_anvil():
    """The barracks smithy: an anvil on a stump, a hammer leaning on it."""
    g = blank()
    shaded(g, 11, 22, 20, 30, "t", "W", "w")             # stump
    shaded(g, 8, 16, 23, 20, "B", "C", "K")              # anvil body
    rect(g, 4, 16, 8, 17, "C"); rect(g, 8, 15, 22, 15, "A")      # horn and lit face
    rect(g, 12, 20, 19, 21, "K")
    rect(g, 22, 10, 23, 21, "w"); shaded(g, 20, 8, 25, 11, "A", "B", "C")   # hammer
    px(g, [(12, 14), (16, 13)], "O")                     # a spark
    foot(g, 10, 21)
    return g


def orc_cauldron():
    """The shamans' cauldron on three legs, something green simmering."""
    g = blank()
    for y in range(14, 28):                              # a round iron pot, lit top-left
        half = int(8.5 * (1 - ((y - 21) / 8.0) ** 2) ** 0.5) + (1 if y < 18 else 0)
        for x in range(16 - half, 16 + half):
            lit = (x - 16) + (y - 20) * 1.2
            g[y][x] = "A" if lit < -9 else ("B" if lit < -3 else ("C" if lit < 6 else "K"))
    rect(g, 8, 13, 23, 14, "C"); rect(g, 9, 13, 22, 13, "G"); rect(g, 10, 12, 21, 12, "G")   # rim and brew
    px(g, [(12, 11), (18, 10), (15, 9)], "g")            # bubbles
    for x in (9, 15, 22):
        rect(g, x, 27, x, 30, "K")
    foot(g, 8, 23)
    return g


def orc_trophy_pole():
    """A stake with skulls and a strip of red cloth: a warning, or a boast."""
    g = blank()
    shaded(g, 15, 4, 16, 30, "t", "W", "w")
    for (y, side) in ((6, 0), (13, 1), (20, 0)):
        shaded(g, 12 + side * 5, y, 17 + side * 3, y + 4, "h", "H", "n")
        px(g, [(13 + side * 5, y + 2), (15 + side * 5, y + 2)], "K")
    shaded(g, 17, 24, 21, 28, "r", "R", "u")
    shaded(g, 12, 29, 19, 30, "E", "C", "K")
    foot(g, 11, 20)
    return g


def orc_shield_pile():
    g = blank()
    for (cx, cy, c) in ((11, 24, ("r", "R", "u")), (20, 23, ("A", "B", "C")), (15, 19, ("t", "W", "w"))):
        shaded(g, cx - 5, cy - 5, cx + 5, cy + 6, *c)
        rect(g, cx - 1, cy - 1, cx + 1, cy + 1, "Z")     # bosses
    foot(g, 5, 26)
    return g


def orc_spears():
    """A stack of spears leaned together, points up."""
    g = blank()
    for (x0, x1) in ((9, 15), (22, 16), (13, 16), (19, 15)):
        for k in range(24):
            x = x0 + (x1 - x0) * k // 23
            rect(g, x, 30 - k, x, 30 - k, "w")
        shaded(g, x1 - 1, 3, x1 + 1, 7, "A", "B", "C")
    rect(g, 13, 17, 19, 18, "Z")                         # the lashing
    foot(g, 8, 23)
    return g


PROPS = [
    ("orc_barrel", orc_barrel, "Barrel with iron hoops, open."),
    ("orc_crate", orc_crate, "Braced crate with a painted clan mark."),
    ("orc_sacks", orc_sacks, "Grain sacks, one split."),
    ("orc_cage", orc_cage, "Wooden cage with a captive's bones."),
    ("orc_bedroll", orc_bedroll, "Straw pallet with a fur blanket."),
    ("orc_campfire", orc_campfire, "Campfire: stone ring, crossed logs, low fire."),
    ("orc_anvil", orc_anvil, "Smithy anvil on a stump, a hammer leaning on it."),
    ("orc_cauldron", orc_cauldron, "Shamans' cauldron, a green brew simmering."),
    ("orc_trophy_pole", orc_trophy_pole, "Stake with skulls and a red strip."),
    ("orc_shield_pile", orc_shield_pile, "Pile of round shields."),
    ("orc_spears", orc_spears, "Spears leaned together, points up."),
]


# ---------------------------------------------------------------------------- monsters (16x16, 7 frames)
def orc_frames():
    d = json.load(open(os.path.join(SRC, "monsters", "orc.sprite.json"), encoding="utf-8"))
    return d, [[list(r) for r in f] for f in d["frames"]]


def clear_weapon(f, x0=11):
    for y in range(16):
        for x in range(x0, 16):
            if f[y][x] in "sSnw":
                f[y][x] = "."


def monster(sid, notes, palette, edit):
    base, frames = orc_frames()
    out = []
    for i, f in enumerate(frames):
        f = copy.deepcopy(f)
        edit(f, i)
        out.append(["".join(r) for r in f])
    d = {"id": sid, "category": "monsters", "size": 16, "outline": "auto", "notes": notes + " (tools/art/orc_fortress_art.py, from orc)",
         "palette": dict(base["palette"], **palette), "frames": out}
    with open(os.path.join(SRC, "monsters", sid + ".sprite.json"), "w", encoding="utf-8", newline="\n") as fh:
        json.dump(d, fh, indent=2)
        fh.write("\n")


def put(f, pts, k):
    for x, y in pts:
        if 0 <= x < 16 and 0 <= y < 16:
            f[y][x] = k


def drop_horns(f):
    """The common orc's bone horns are its mark; the other ranks lose them."""
    for y in range(5):
        for x in range(16):
            if f[y][x] in "hH" and (x < 3 or x > 8):
                f[y][x] = "."


def body_span(f, y, chars="aAzGgDtmW"):
    xs = [x for x in range(11) if f[y][x] in chars]
    return (min(xs), max(xs)) if xs else None


def archer_edit(f, i):
    """Lean and hooded (Art Pass 3.1): no horns, a pointed moss hood, a bow taller than he is."""
    clear_weapon(f)
    drop_horns(f)
    for y in range(16):                                  # leather instead of plate, hood instead of helm
        for x in range(16):
            if f[y][x] in "aA": f[y][x] = "t"
            elif f[y][x] == "z": f[y][x] = "w"
            elif f[y][x] in "sSn" and y < 6: f[y][x] = "G"
    top = min((y for y in range(6) for x in range(11) if f[y][x] == "G"), default=3)
    put(f, [(6, top - 1), (7, top - 1), (7, top - 2)], "G")       # the hood's point
    put(f, [(8, top - 1)], "D")
    bx = 12 if i != 6 else 13                            # long bone bow on the right, string, arrow
    put(f, [(bx + 1, 1), (bx + 2, 2)] + [(bx + 2, y) for y in range(3, 12)] + [(bx + 1, 12), (bx + 1, 13)], "h")
    put(f, [(bx, y) for y in range(2, 13)], "q")
    if i == 6:
        put(f, [(bx - 3, 7), (bx - 2, 7), (bx - 1, 7)], "v")


def guard_edit(f, i):
    """Walled in steel (Art Pass 3.1): a closed great helm with a visor slit (no green face shows),
    a tower shield from shoulder to shin that juts past the body, a spear."""
    clear_weapon(f)
    drop_horns(f)
    for y in range(16):
        for x in range(11):
            if y <= 4 and f[y][x] in "sSnhH": f[y][x] = "s" if x < 6 else "S"
            elif 5 <= y <= 7 and f[y][x] in "gGDkeW": f[y][x] = "S" if x < 7 else "n"   # the visor plate
    sp = body_span(f, 6, "sSn")
    if sp:
        put(f, [(x, 6) for x in range(sp[0] + 1, sp[1])], "k")                  # eye slit
        put(f, [(x, 1) for x in range(sp[0] + 1, sp[1])], "s")                  # flat crown of the helm
    put(f, [(x, y) for x in range(0, 4) for y in range(6, 14)], "y")            # tower shield (left), gold rim
    put(f, [(x, y) for x in range(1, 3) for y in range(7, 13)], "a")
    put(f, [(1, 9), (2, 9)], "y")                                               # boss band
    put(f, [(12, y) for y in range(2, 13)], "w")                                # spear
    put(f, [(12, 0), (12, 1), (11, 1), (13, 1)], "s")


def shaman_edit(f, i):
    """Robed and crowned (Art Pass 3.1): a tall crown of red and white feathers, a plum robe that
    falls to the ground (a triangle, no legs), a bone staff with a skull above his head."""
    clear_weapon(f)
    drop_horns(f)
    for y in range(16):
        for x in range(16):
            if f[y][x] in "sSn" and y < 6: f[y][x] = "R"
            elif f[y][x] in "aA": f[y][x] = "m"
            elif f[y][x] == "z": f[y][x] = "A"
            elif f[y][x] == "t": f[y][x] = "m"
    top = min((y for y in range(6) for x in range(11) if f[y][x] == "R"), default=3)
    for k, x in enumerate((3, 5, 7, 9)):                 # feathers standing up from the crown
        put(f, [(x, top - 1), (x, top - 2)], "R" if k % 2 == 0 else "W")
        put(f, [(x, top - 3)], "W" if k % 2 == 0 else "R")
    sp = body_span(f, 11, "mA")
    if sp:
        for y in range(12, 15):                          # the robe falls to the ground, flaring
            w = y - 11
            put(f, [(x, y) for x in range(max(0, sp[0] - w + 1), min(11, sp[1] + w))], "m")
        put(f, [(x, 14) for x in range(max(0, sp[0] - 2), min(11, sp[1] + 3))], "A")   # hem
    put(f, [(13, y) for y in range(3, 15)], "w")          # bone staff with a skull
    put(f, [(12, 0), (13, 0), (14, 0), (12, 1), (14, 1), (12, 2), (13, 2), (14, 2)], "h")
    put(f, [(13, 1)], "e")
    put(f, [(5, 10), (6, 10)], "e")                       # fetish glow on the chest


def brute_edit(f, i):
    """A wall of muscle (Art Pass 3.1): no helm, shoulders and arms broader than any other orc
    (the silhouette fills the frame), an iron collar, a spiked club."""
    clear_weapon(f)
    drop_horns(f)
    for y in range(16):
        for x in range(16):
            if f[y][x] in "aA": f[y][x] = "G"
            elif f[y][x] in "sS" and y < 6: f[y][x] = "D"
    for y in range(8, 12):                               # broad shoulders and thick arms
        sp = body_span(f, y, "GgDz")
        if sp:
            put(f, [(max(0, sp[0] - 1), y)], "g" if y < 10 else "G")
            put(f, [(min(10, sp[1] + 1), y)], "D")
    put(f, [(x, 9) for x in range(1, 10)], "s")           # iron collar
    put(f, [(x, 8) for x in range(2, 9)], "S")
    put(f, [(12, y) for y in range(4, 13)], "w")          # big spiked club
    put(f, [(11, 1), (12, 1), (13, 1), (11, 2), (12, 2), (13, 2), (11, 3), (12, 3), (13, 3)], "t")
    put(f, [(10, 2), (14, 2), (12, 0), (10, 1), (14, 3)], "h")


# ---------------------------------------------------------------------------- item icons (16x16)
def icon(sid, rows, notes):
    g = [list(r) for r in rows]
    save("items", sid, [g], notes, size=16)


def items():
    icon("shaman_fetish", [
        "................", "......hh........", ".....hHHh.......", ".....hKKh.......", "......HH........",
        "......RR........", ".....RrrR.......", "....R.RR.R......", "...t..RR..t.....", "..tt..WW..tt....",
        "......WW........", "......WW........", ".....pRRp.......", "......RR........", "................", "................"],
        "Shaman's fetish: a little skull on a stick, red thread and feathers.")
    icon("brute_collar", [
        "................", "................", "....BBBBBBB.....", "...BAAAAAAAB....", "..BA.......CB...",
        "..B.........C...", "..B.........C...", "..B.........C...", "..CB.......CC...", "...CBBBCCCCC....",
        ".....CYYC.......", "......YY........", "................", "................", "................", "................"],
        "Brute's iron collar: dented iron ring with a bronze buckle.")
    icon("orc_war_orders", [
        "................", "...WWWWWWWW.....", "..WttttttttW....", "..WtKtKKtKtW....", "..WttttttttW....",
        "..WtKKtKtKtW....", "..WttttttttW....", "..WtKtKKKttW....", "..WttttttttW....", "..WtRRttttW.....",
        "..WtRRttttW.....", "...WWWWWWW......", "................", "................", "................", "................"],
        "Orc war orders: marks scratched on greasy leather, a blood seal.")
    icon("orc_warhorn", [
        "................", "................", ".............n..", "...........nHh..", ".........nHHh...",
        ".......nHHhh....", "......HHhh......", ".....HHh........", "....ZHh.........", "...ZZh..........",
        "..ZYZ...........", "..ZZ............", "................", "................", "................", "................"],
        "Orc warhorn forged by Hilda from orc tusks, bronze mouthpiece.")


def corpses():
    """Each new orc leaves its own body (test_monsters): the orc corpse, recoloured."""
    base = json.load(open(os.path.join(SRC, "effects", "corpse_orc.sprite.json"), encoding="utf-8"))
    for sid, pal, notes in [
            ("orc_archer", {"a": "db_umber", "A": "db_brown", "s": "moss_hi", "S": "moss", "n": "moss_lo"}, "Dead orc archer in leather, hood fallen off."),
            ("orc_guard", {"a": "db_slate", "A": "db_steel", "s": "steel_hi", "S": "steel_hi", "n": "steel"}, "Dead orc guard in heavy plate, steel helm beside it."),
            ("orc_shaman", {"a": "db_purple", "A": "db_pink", "s": "red_hi", "S": "red", "n": "red_lo"}, "Dead orc shaman in a purple robe, feather crown fallen."),
            ("orc_brute", {"a": "moss", "A": "moss_hi", "s": "steel_hi", "S": "steel", "n": "steel_lo"}, "Dead orc brute, bare green back, iron collar fallen.")]:
        d = copy.deepcopy(base)
        d["id"] = "corpse_" + sid
        d["notes"] = notes + " (tools/art/orc_fortress_art.py, from corpse_orc)"
        d["palette"].update(pal)
        with open(os.path.join(SRC, "effects", d["id"] + ".sprite.json"), "w", encoding="utf-8", newline="\n") as fh:
            json.dump(d, fh, indent=2)
            fh.write("\n")


def main():
    corpses()
    tiles()
    for sid, fn, notes in [
            ("orc_banner", orc_banner, "War banner: red cloth with a black skull on a wooden pole."),
            ("weapon_rack", weapon_rack, "Weapon rack: spears and axes on a timber frame."),
            ("barricade", barricade, "Barricade: sharpened stakes lashed to cross beams."),
            ("brazier", brazier, "Brazier: iron bowl of fire on a stem."),
            ("bone_pile", bone_pile, "Bone pile topped by a skull.")]:
        save("objects", sid, [fn()], notes)
    for sid, fn, notes in [
            ("orc_tablet", orc_tablet, "Carved stone tablet (readable)."),
            ("orc_lectern", orc_lectern, "Shaman's book on a bone lectern (readable)."),
            ("orc_banner_sign", orc_banner_sign, "Banner with painted tallies (readable)."),
            ("orc_side_door", orc_side_door, "Barred side door of the fortress (opens after beating the Chief)."),
            ("orc_side_door_lit", lambda: orc_side_door(True), "The side door open for you (Art Pass 3.1)."),
            ("orc_iron_gate", orc_iron_gate, "Tribute Gate: iron bars with an empty fire-bowl lock."),
            ("orc_iron_gate_lit", lambda: orc_iron_gate(True), "The Tribute Gate open for you: portcullis hauled up, the bowl burns (Update 3.1.1)."),
            ("chief_seal", chief_seal, "The Chief's Seal: a monolith door, crowned skull, two dark sockets."),
            ("chief_seal_lit", lambda: chief_seal(True), "The Chief's Seal broken open: both sockets burn (Art Pass 3.1)."),
            ("war_altar", war_altar, "War altar: two stone tiers, a carved skull, a cold iron basin between tusks."),
            ("war_altar_lit", lambda: war_altar(True), "War altar lit: the basin burns (Art Pass 3.1)."),
            ("orc_portal", orc_portal, "War portal: tusked stone arch, still red smoke."),
            ("orc_portal_lit", None, "War portal open for you: a turning vortex, 4 frames (Art Pass 3.1)."),
            ("orc_fortress_gate", orc_fortress_gate, "Fortress Gate: iron bars with a horn-shaped lock."),
            ("orc_totem_horn", lambda: totem(top_horn), "Horn totem (War Chant, verse 1)."),
            ("orc_totem_horn_lit", lambda: totem(top_horn, True), "Horn totem awake: eyes and cairn burn (Art Pass 3.1)."),
            ("orc_totem_axe", lambda: totem(top_axe), "Axe totem (War Chant, verse 2)."),
            ("orc_totem_axe_lit", lambda: totem(top_axe, True), "Axe totem awake: eyes and cairn burn (Art Pass 3.1)."),
            ("orc_totem_skull", lambda: totem(top_skull), "Skull totem (War Chant, verse 3)."),
            ("orc_totem_skull_lit", lambda: totem(top_skull, True), "Skull totem awake: eyes and cairn burn (Art Pass 3.1)."),
            ("orc_totem_banner", lambda: totem(top_banner), "Banner totem (War Chant, verse 4)."),
            ("orc_totem_banner_lit", lambda: totem(top_banner, True), "Banner totem awake: eyes and cairn burn (Art Pass 3.1).")]:
        if sid == "orc_portal_lit":
            save("objects", sid, [orc_portal(True, ph) for ph in range(4)], notes)
            continue
        save("objects", sid, [fn()], notes)
    for sid, fn, notes in PROPS:
        save("objects", sid, [fn()], notes + " (Art Pass 3.1)")
    monster("orc_archer", "Orc archer: hood and leather, bone bow; steps back and shoots.", {"G": "moss", "t": "db_umber", "q": "db_tan", "v": "db_white", "h": "bone_hi"}, archer_edit)
    monster("orc_guard", "Orc guard: full steel helm, tower shield, spear.", {"y": "gold", "a": "db_slate"}, guard_edit)
    monster("orc_shaman", "Orc shaman: red feather crown, plum robe, bone staff with a skull.", {"R": "db_crimson", "m": "db_purple", "A": "db_pink", "h": "bone_hi"}, shaman_edit)   # robe a step lighter (art review 2026-10-22, rule 1)
    monster("orc_brute", "Orc brute: shaved head, bare chest, iron collar, spiked club.", {"G": "moss", "D": "moss_lo", "s": "steel_hi", "S": "steel", "t": "db_umber", "h": "bone_hi"}, brute_edit)
    items()
    print("orc fortress art written")


if __name__ == "__main__":
    main()
