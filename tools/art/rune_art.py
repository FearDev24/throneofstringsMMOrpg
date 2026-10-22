"""Rune art (docs/RUNES.md): 16x16 item icons (a stone tablet with a glyph in the element
colour), animated rune fields (fire, energy, venom; 3 frames, floor level) and the two
barriers (arcane barrier, bramble growth; 16x24, standing with depth).
Writes art_src/**/<id>.sprite.json; export with tools/sprite_forge.gd.

    PYTHONUTF8=1 python tools/art/rune_art.py [--preview out.png]
"""
import json, random, sys

OUT = []


def grid(w, h, ch="."):
    return [[ch] * w for _ in range(h)]


def rows(g):
    return ["".join(r) for r in g]


def emit(cat, sid, frames, pal, notes, w=16, h=16, outline="auto"):
    d = {"id": sid, "category": cat, "size": 16, "outline": outline, "notes": notes,
         "palette": {".": "transparent", **pal}, "frames": [rows(f) for f in frames]}
    if w != 16 or h != 16:
        d["size"] = 16
        d["width"], d["height"] = w, h
    OUT.append(d)


# ---------------------------------------------------------------- icons
TABLET = ["....hhhhhhhh....",
          "...hmmmmmmmmd...",
          "..hmmmmmmmmmmd..",
          "..hmmmmmmmmmmd..",
          "..hmmmmmmmmmmd..",
          "..hmmmmmmmmmmd..",
          "..hmmmmmmmmmmd..",
          "..hmmmmmmmmmmd..",
          "..hmmmmmmmmmmd..",
          "..hmmmmmmmmmmd..",
          "..hmmmmmmmmmmd..",
          "..hmmmmmmmmmmd..",
          "..hmmmmmmmmmmd..",
          "...dmmmmmmmmd...",
          "....dddddddd....",
          "................"]
GLYPHS = {
    "burst": ["...a....", ".a.a.a..", "..aAa...", "aaAWAaa.", "..aAa...", ".a.a.a..", "...a....", "........"],
    "cross": ["...aa...", "...AA...", "...AA...", "aAAWWAAa", "aAAWWAAa", "...AA...", "...AA...", "...aa..."],
    "bomb":  ["........", ".aa.....", "aAAa.aa.", "aAAaaAAa", ".aa.aAAa", "..aa.aa.", ".aAAa...", "..aa...."],
    "wall":  [".a.a.a..", ".A.A.A..", ".A.A.A..", ".A.A.A..", ".A.A.A..", ".A.A.A..", ".a.a.a..", "........"],
    "chain": ["..aaa...", ".a...a..", ".a.aAAa.", "..aA..a.", "...a..a.", "...aAAa.", "........", "........"],
    "crystal": ["...A....", "..aAa...", ".aAWAa..", "aAWWWAa.", ".aAWAa..", "..aAa...", "...A....", "........"],
    "leaf":  [".....aA.", "...aaAA.", "..aAAA..", ".aAAa...", ".aAa....", "a.a.....", "........", "........"],
}
ELCOL = {"fire": ("db_orange", "db_yellow"), "ice": ("db_sky", "db_ice"), "energy": ("db_purple", "db_pink"),
         "earth": ("db_green", "db_lime"), "physical": ("db_steel", "db_white"), "arcane": ("db_blue", "db_cyan")}
ICON_PAL = {"h": "db_steel", "m": "db_mauve", "d": "db_stone", "W": "db_white"}
# Art review 2026-10-22, item 9: every rune was the same grey tablet, so Ember, Frost, Storm and
# Rock Burst looked alike in the shop and on the bar. The stone now takes the element's colour
# (lit lip, body, shade), and the glyph is the brightest pair so it still reads on it. The Blank
# Rune and the physical runes stay grey.
TABLET_COL = {"fire": ("db_brown", "db_umber", "db_plum"), "ice": ("db_blue", "db_navy", "db_indigo"),
              "energy": ("db_purple", "db_plum", "db_night"), "earth": ("db_moss", "db_olive", "db_darkolive"),
              "arcane": ("db_blue", "db_indigo", "db_night"), "shock": ("db_navy", "db_indigo", "db_night")}
GLYPH_ON_TINT = {"energy": ("db_pink", "db_white"), "earth": ("db_lime", "db_peach"), "arcane": ("db_cyan", "db_ice"), "shock": ("db_yellow", "db_white")}


def icon(sid, glyph, el, name):
    g = [list(r) for r in TABLET]
    if glyph:
        for y, r in enumerate(GLYPHS[glyph]):
            for x, ch in enumerate(r):
                if ch != ".":
                    g[4 + y][4 + x] = ch
    a, A = GLYPH_ON_TINT.get(el, ELCOL.get(el, ELCOL["physical"]))
    pal = dict(ICON_PAL)
    if el in TABLET_COL:
        pal["h"], pal["m"], pal["d"] = TABLET_COL[el]
    emit("items", sid, [g], {**pal, "a": a, "A": A}, "%s: rune tablet in the %s colour, %s glyph." % (name, el, glyph or "no"))


icon("blank_rune", None, "physical", "Blank rune")
for rid, glyph, el in [("ember_burst", "burst", "fire"), ("frost_burst", "burst", "ice"),
                       ("storm_burst", "burst", "energy"), ("rock_burst", "burst", "earth"),
                       ("shock_burst", "cross", "shock"), ("cinder_bomb", "bomb", "fire"),
                       ("spark_bomb", "bomb", "energy"), ("venom_bomb", "bomb", "earth"),
                       ("cinder_wall", "wall", "fire"), ("spark_wall", "wall", "energy"),
                       ("venom_wall", "wall", "earth"), ("binding_rune", "chain", "ice"),
                       ("arcane_barrier", "crystal", "arcane"), ("bramble_growth", "leaf", "earth")]:
    icon("rune_" + rid, glyph, el, rid.replace("_", " ").title())


# ---------------------------------------------------------------- fields (floor, 3 frames)
def field(sid, pal, draw, notes):
    rnd = random.Random(sid)
    frames = []
    for f in range(3):
        g = grid(16, 16)
        draw(g, f, rnd)
        frames.append(g)
    emit("effects", sid, frames, pal, notes, outline="none")


def fire(g, f, rnd):
    for x in range(1, 15):
        h = rnd.randint(3, 9) if (x + f) % 3 else rnd.randint(6, 11)
        for k in range(h):
            y = 14 - k
            g[y][x] = "Y" if k > h - 3 else ("O" if k > 1 else "R")
    for _ in range(4):
        g[rnd.randint(1, 5)][rnd.randint(2, 13)] = "Y"


def energy(g, f, rnd):
    for _ in range(3):
        x = rnd.randint(2, 13)
        for y in range(2, 15):
            x = max(1, min(14, x + rnd.choice([-1, 0, 1])))
            g[y][x] = "W" if rnd.random() < 0.3 else "P"
            if rnd.random() < 0.3:
                g[y][min(14, x + 1)] = "V"
    for x in range(1, 15):
        if rnd.random() < 0.5:
            g[14][x] = "V"


def venom(g, f, rnd):
    for y in range(9, 15):
        for x in range(1, 15):
            if (x - 7.5) ** 2 / 49 + (y - 12) ** 2 / 9 <= 1:
                g[y][x] = "G" if rnd.random() < 0.8 else "L"
    for (bx, by) in [(4 + f, 10), (10 - f, 11), (7, 9 - f)]:
        g[by][bx] = "L"
        if by - 1 >= 0:
            g[by - 1][bx] = "W" if f == 2 else "L"


field("field_fire", {"R": "db_crimson", "O": "db_orange", "Y": "db_yellow"}, fire, "Fire field: flickering flames (3 frames).")
field("field_energy", {"P": "db_pink", "V": "db_purple", "W": "db_white"}, energy, "Energy field: crackling arcs (3 frames).")
field("field_venom", {"G": "db_green", "L": "db_lime", "W": "db_white"}, venom, "Venom field: bubbling green pool (3 frames).")


# ---------------------------------------------------------------- barriers (16x24, standing)
def arcane():
    g = grid(16, 24)
    for y in range(2, 24):
        for x in range(3, 13):
            edge = x in (3, 12)
            g[y][x] = "b" if edge else ("C" if (x + y // 3) % 4 else "I")
    for y in range(3, 22, 5):
        for x in range(5, 11):
            if (x + y) % 3 == 0:
                g[y][x] = "W"
    for x in range(4, 12):
        g[2][x] = "I"
    g[1][7] = g[1][8] = "W"
    return g


def bramble():
    rnd = random.Random(4)
    g = grid(16, 24)
    for y in range(4, 24):
        for x in range(1, 15):
            if (x - 7.5) ** 2 / 45 + (y - 14) ** 2 / 110 <= 1:
                g[y][x] = "G" if rnd.random() < 0.6 else "D"
    for _ in range(18):
        x, y = rnd.randint(2, 13), rnd.randint(6, 22)
        if g[y][x] != ".":
            g[y][x] = rnd.choice("KKL")
    for y in range(16, 24):
        g[y][7] = "K"
    return g


emit("objects", "arcane_barrier", [arcane()], {"b": "db_blue", "C": "db_cyan", "I": "db_ice", "W": "db_white"},
     "Arcane barrier (16x24): a slab of blue crystal that blocks walking and missiles.", 16, 24)
emit("objects", "bramble_growth", [bramble()], {"G": "db_green", "D": "db_olive", "L": "db_lime", "K": "db_brown"},
     "Bramble growth (16x24): a thick thorny bush that blocks walking.", 16, 24)


if __name__ == "__main__":
    if "--preview" in sys.argv:
        from PIL import Image
        pal = json.load(open("art_src/palette.json", encoding="utf-8"))["colors"]
        sc = 5
        img = Image.new("RGBA", (1200, 700), (60, 90, 55, 255))
        x0, y0, rowh = 4, 4, 0
        for d in OUT:
            for fr in d["frames"]:
                w, h = len(fr[0]), len(fr)
                if x0 + w * sc > 1196:
                    x0, y0, rowh = 4, y0 + rowh + 6, 0
                for y, r in enumerate(fr):
                    for x, ch in enumerate(r):
                        if ch == ".":
                            continue
                        v = pal[d["palette"][ch]]
                        c = tuple(int(v[j:j + 2], 16) for j in (1, 3, 5)) + (255,)
                        for a in range(sc):
                            for b in range(sc):
                                img.putpixel((x0 + x * sc + a, y0 + y * sc + b), c)
                x0 += w * sc + 6
                rowh = max(rowh, h * sc)
        img.save(sys.argv[sys.argv.index("--preview") + 1])
        print("preview written")
    else:
        for d in OUT:
            json.dump(d, open("art_src/%s/%s.sprite.json" % (d["category"], d["id"]), "w", encoding="utf-8"), indent=2)
        print("wrote %d sprites" % len(OUT))
