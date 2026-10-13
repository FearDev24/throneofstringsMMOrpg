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
    for sfx in [""] + ["_v%d" % i for i in range(1, 8)]:
        recolor("dungeon_floor" + sfx, "fort_floor" + sfx, FLOOR_MAP, "Orc fortress floor: trodden red earth between worn flagstones.")
    for sfx in ["", "_v1", "_v2"]:
        recolor("dungeon_wall" + sfx, "fort_wall" + sfx, WALL_MAP, "Orc fortress wall seen from above: dark timber caps.")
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


def orc_side_door():
    g = blank()
    shaded(g, 8, 6, 23, 30, "t", "W", "w")               # planks
    for x in (11, 15, 19):
        rect(g, x, 7, x, 29, "w")
    for y in (10, 25):                                   # iron bands
        shaded(g, 8, y, 23, y + 1, "A", "B", "C")
    rect(g, 18, 16, 20, 18, "Y")                         # ring handle
    rect(g, 6, 5, 25, 5, "K"); rect(g, 6, 5, 7, 30, "s"); rect(g, 24, 5, 25, 30, "s")   # frame
    foot(g, 6, 25)
    return g


def orc_iron_gate():
    g = blank()
    rect(g, 5, 3, 26, 4, "s"); rect(g, 5, 3, 6, 30, "s"); rect(g, 25, 3, 26, 30, "s")    # stone arch
    for x in range(8, 25, 3):                            # bars
        shaded(g, x, 5, x + 1, 30, "A", "B", "C")
    for y in (9, 20):
        shaded(g, 7, y, 24, y + 1, "A", "B", "C")
    shaded(g, 12, 13, 19, 17, "Z", "W", "w")             # empty fire bowl lock
    rect(g, 13, 14, 18, 15, "K")
    foot(g, 5, 26)
    return g


def chief_seal():
    g = blank()
    shaded(g, 6, 4, 25, 30, "E", "C", "K")               # stone door
    rect(g, 15, 5, 16, 29, "K")                          # split line
    shaded(g, 9, 9, 22, 22, "Z", "W", "w")               # bronze seal disc
    rect(g, 11, 11, 20, 20, "Y")
    rect(g, 13, 12, 18, 17, "y"); px(g, [(14, 14), (17, 14)], "K"); rect(g, 15, 16, 16, 16, "K")   # crowned skull
    px(g, [(13, 11), (15, 10), (18, 11)], "Y")
    rect(g, 10, 24, 13, 27, "K"); rect(g, 18, 24, 21, 27, "K")   # the two sockets
    px(g, [(11, 25), (19, 25)], "R")
    foot(g, 6, 25)
    return g


def war_altar():
    g = blank()
    shaded(g, 6, 18, 25, 29, "E", "C", "K")              # stone block
    rect(g, 6, 18, 25, 19, "E")
    for x in (9, 14, 19):                                # carved tusks
        rect(g, x, 22, x + 1, 26, "h"); px(g, [(x + 2, 22)], "h")
    shaded(g, 10, 13, 21, 17, "R", "u", "K")             # blood bowl
    rect(g, 11, 13, 20, 14, "R")
    shaded(g, 4, 6, 6, 29, "h", "H", "n"); shaded(g, 25, 6, 27, 29, "h", "H", "n")    # tusk posts
    px(g, [(5, 5), (26, 5)], "h")
    foot(g, 4, 27)
    return g


def totem(top):
    g = blank()
    shaded(g, 12, 12, 19, 29, "t", "W", "w")             # carved post
    for y in (16, 21, 26):
        rect(g, 12, y, 19, y, "w")
    px(g, [(14, 18), (17, 18), (14, 23), (17, 23)], "R")  # painted eyes
    top(g)
    shaded(g, 10, 29, 21, 30, "t", "W", "w"); foot(g, 9, 22)
    return g


def top_horn(g):
    rect(g, 10, 7, 21, 11, "h"); rect(g, 8, 5, 10, 8, "h"); rect(g, 7, 3, 8, 5, "H")   # curved horn
    rect(g, 19, 6, 23, 11, "H"); rect(g, 22, 4, 24, 6, "n")
    rect(g, 10, 10, 21, 11, "n")


def top_axe(g):
    rect(g, 15, 2, 16, 12, "w")
    shaded(g, 17, 3, 23, 10, "A", "B", "C"); shaded(g, 8, 3, 14, 10, "A", "B", "C")
    px(g, [(23, 2), (8, 2), (23, 11), (8, 11)], "B")


def top_skull(g):
    shaded(g, 10, 3, 21, 11, "h", "H", "n")
    rect(g, 12, 6, 14, 8, "K"); rect(g, 17, 6, 19, 8, "K"); px(g, [(13, 7), (18, 7)], "L")
    rect(g, 13, 10, 18, 11, "n"); px(g, [(14, 10), (16, 10)], "K")


def top_banner(g):
    rect(g, 15, 1, 16, 12, "w")
    shaded(g, 17, 2, 25, 10, "r", "R", "u")
    rect(g, 19, 4, 22, 7, "K"); px(g, [(20, 5), (21, 5)], "y")


def orc_portal():
    g = blank()
    shaded(g, 6, 6, 9, 30, "E", "C", "K"); shaded(g, 22, 6, 25, 30, "E", "C", "K")   # stone posts
    shaded(g, 6, 3, 25, 6, "E", "C", "K")
    rect(g, 10, 7, 21, 29, "u")                          # red war haze
    rect(g, 11, 9, 20, 27, "R"); rect(g, 13, 12, 18, 24, "r"); rect(g, 15, 15, 16, 21, "y")
    px(g, [(12, 10), (19, 26), (11, 20), (20, 14)], "O")
    rect(g, 13, 4, 18, 5, "h")                           # tusks over the arch
    foot(g, 6, 25)
    return g


def orc_fortress_gate():
    g = orc_iron_gate()
    rect(g, 13, 22, 18, 25, "h"); rect(g, 12, 23, 12, 24, "n")    # horn-shaped lock
    rect(g, 14, 23, 17, 24, "K")
    return g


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


def archer_edit(f, i):
    clear_weapon(f)
    for y in range(16):                                  # leather instead of plate, hood instead of helm
        for x in range(16):
            if f[y][x] in "aA": f[y][x] = "t"
            elif f[y][x] == "z": f[y][x] = "w"
            elif f[y][x] in "sSn" and y < 6: f[y][x] = "G"
    bx = 12 if i != 6 else 13                            # bone bow on the right, string, arrow
    put(f, [(bx + 1, 3), (bx + 2, 4), (bx + 2, 5), (bx + 2, 6), (bx + 2, 7), (bx + 2, 8), (bx + 2, 9), (bx + 2, 10), (bx + 1, 11)], "h")
    put(f, [(bx, 4), (bx, 5), (bx, 6), (bx, 7), (bx, 8), (bx, 9), (bx, 10)], "q")
    if i == 6:
        put(f, [(bx - 2, 7), (bx - 1, 7)], "v")


def guard_edit(f, i):
    clear_weapon(f)
    for y in range(16):
        for x in range(16):
            if f[y][x] == "h": f[y][x] = "s"             # steel horns: a full helm
            elif f[y][x] == "H": f[y][x] = "S"
    put(f, [(x, y) for x in range(1, 4) for y in range(8, 13)], "y")      # tower shield (left), gold rim
    put(f, [(x, y) for x in range(1, 3) for y in range(9, 12)], "a")
    put(f, [(12, 2), (12, 3), (12, 4), (12, 5), (12, 6), (12, 7), (12, 8), (12, 9), (12, 10), (12, 11)], "w")   # spear
    put(f, [(12, 0), (12, 1), (11, 1), (13, 1)], "s")


def shaman_edit(f, i):
    clear_weapon(f)
    for y in range(16):
        for x in range(16):
            if f[y][x] in "sSn" and y < 6: f[y][x] = "R"    # red feather crown
            elif f[y][x] in "aA": f[y][x] = "m"            # plum robe
            elif f[y][x] == "z": f[y][x] = "A"
            elif f[y][x] == "t": f[y][x] = "m"
    put(f, [(13, y) for y in range(3, 14)], "w")          # bone staff with a skull
    put(f, [(12, 1), (13, 1), (14, 1), (12, 2), (14, 2)], "h")
    put(f, [(13, 2)], "e")
    put(f, [(5, 10), (6, 10)], "e")                       # fetish glow on the chest


def brute_edit(f, i):
    clear_weapon(f)
    for y in range(16):
        for x in range(16):
            if f[y][x] in "aA": f[y][x] = "G"             # bare green chest
            elif f[y][x] in "sS" and y < 6: f[y][x] = "D"    # no helm: shaved head
    put(f, [(x, 9) for x in range(2, 10)], "s")           # iron collar
    put(f, [(x, 8) for x in range(3, 9)], "S")
    put(f, [(12, y) for y in range(4, 13)], "w")          # big spiked club
    put(f, [(11, 1), (12, 1), (13, 1), (11, 2), (12, 2), (13, 2), (11, 3), (12, 3), (13, 3)], "t")
    put(f, [(10, 2), (14, 2), (12, 0)], "h")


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
            ("orc_shaman", {"a": "db_plum", "A": "db_mauve", "s": "red_hi", "S": "red", "n": "red_lo"}, "Dead orc shaman in a plum robe, feather crown fallen."),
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
            ("orc_iron_gate", orc_iron_gate, "Tribute Gate: iron bars with an empty fire-bowl lock."),
            ("chief_seal", chief_seal, "The Chief's Seal: stone door, bronze crowned-skull seal, two sockets."),
            ("war_altar", war_altar, "War altar: stone block with tusks and a blood bowl."),
            ("orc_portal", orc_portal, "War portal: stone arch filled with red haze."),
            ("orc_fortress_gate", orc_fortress_gate, "Fortress Gate: iron bars with a horn-shaped lock."),
            ("orc_totem_horn", lambda: totem(top_horn), "Horn totem (War Chant, verse 1)."),
            ("orc_totem_axe", lambda: totem(top_axe), "Axe totem (War Chant, verse 2)."),
            ("orc_totem_skull", lambda: totem(top_skull), "Skull totem (War Chant, verse 3)."),
            ("orc_totem_banner", lambda: totem(top_banner), "Banner totem (War Chant, verse 4).")]:
        save("objects", sid, [fn()], notes)
    monster("orc_archer", "Orc archer: hood and leather, bone bow; steps back and shoots.", {"G": "moss", "t": "db_umber", "q": "db_tan", "v": "db_white", "h": "bone_hi"}, archer_edit)
    monster("orc_guard", "Orc guard: full steel helm, tower shield, spear.", {"y": "gold", "a": "db_slate"}, guard_edit)
    monster("orc_shaman", "Orc shaman: red feather crown, plum robe, bone staff with a skull.", {"R": "db_crimson", "m": "db_plum", "A": "db_mauve", "h": "bone_hi"}, shaman_edit)
    monster("orc_brute", "Orc brute: shaved head, bare chest, iron collar, spiked club.", {"G": "moss", "D": "moss_lo", "s": "steel_hi", "S": "steel", "t": "db_umber", "h": "bone_hi"}, brute_edit)
    items()
    print("orc fortress art written")


if __name__ == "__main__":
    main()
