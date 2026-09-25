"""Charm icons: 16x16 bronze medallions (art_src/charms) for the bestiary charms (D-043,
resources/data/charms.json). A charm hangs from a small bail; the rim is lit from the
top-left, the recessed face is dark and its lower-right lip catches the light, and the
motif sits raised on it with a dark outline. Colours are DawnBringer-32 only. Export with
tools/sprite_forge.gd like every other sprite.

    PYTHONUTF8=1 python tools/art/charm_art.py                  # writes art_src/charms/*.sprite.json
    PYTHONUTF8=1 python tools/art/charm_art.py --preview build/art_preview/_charms.png
"""
import json, math, os, sys

sys.path.insert(0, os.path.dirname(__file__))
from spell_art import DB, Grid, N, outline, stamp, write, preview  # noqa: E402

CX, CY, R = 7.5, 9.0, 6.8      # medallion centre and outer radius (rows 2-15; rows 0-1 = bail)
FACE = (2, 13)                 # clip for the motif: inside the face

# ramps for the motif: w (brightest) h m l d (darkest)
RAMPS = {
    "fire":   ["yellow", "yellow", "orange", "crimson", "umber"],
    "ice":    ["white", "ice", "cyan", "navy", "indigo"],
    "energy": ["white", "pink", "purple", "plum", "night"],
    "earth":  ["lime", "green", "olive", "darkolive", "umber"],
    "holy":   ["white", "yellow", "tan", "bronze", "umber"],
    "death":  ["bone", "mauve", "crimson", "plum", "night"],
    "wind":   ["white", "ice", "sky", "blue", "indigo"],
    "steel":  ["white", "ice", "steel", "mauve", "stone"],
    "heart":  ["white", "rose", "crimson", "umber", "plum"],
    "mana":   ["white", "cyan", "sky", "blue", "indigo"],
    "blood":  ["peach", "rose", "crimson", "umber", "plum"],
    "gold":   ["white", "yellow", "tan", "bronze", "umber"],
    "lore":   ["white", "yellow", "tan", "bronze", "umber"],
}
# fixed keys of the medallion and of multi-colour motifs
FIXED = {"k": "outline", "n": "night", "v": "indigo", "Y": "peach", "D": "tan", "Z": "bronze",
         "F": "umber", "E": "brown", "A": "white", "I": "ice", "B": "steel", "R": "crimson"}

# 9x9 motifs, stamped at (3, 5); "." keeps the face
MOTIFS = {
    "cinder_sigil": ("fire", [
        "....h....",
        "...hm....",
        "...hmh...",
        "..hmm.h..",
        "..hmwhm..",
        ".hmwwwml.",
        ".mmwwhml.",
        ".lmhhmll.",
        "..lllll..",
    ]),
    "rime_sigil": ("ice", [
        "....w....",
        ".h..w..h.",
        "..h.h.m..",
        "...hwm...",
        "whhwwwmml",
        "...hmm...",
        "..h.m.m..",
        ".m..m..l.",
        "....l....",
    ]),
    "storm_sigil": ("energy", [
        ".....whh.",
        "....whm..",
        "...whm...",
        "..whhhhh.",
        "..hmmwhm.",
        "....whm..",
        "...whm...",
        "..hm.....",
        ".hl......",
    ]),
    "thorn_sigil": ("earth", [
        "......hh.",
        "....hhwh.",
        "...hwhhm.",
        "..hwhhmm.",
        "..hhhmml.",
        ".hhmmml..",
        ".mmmll...",
        ".l.dd....",
        "ld.......",
    ]),
    "dawn_sigil": ("holy", [
        "....w....",
        "....h....",
        "..h.h.m..",
        "...hwm...",
        "whhwwwmml",
        "...hwm...",
        "..m.m.l..",
        "....m....",
        "....l....",
    ]),
    "grave_sigil": ("death", [
        "..whhhh..",
        ".wwwhhhh.",
        ".whhhhhl.",
        ".hddhddl.",
        ".hdmhdml.",
        "..hhlhl..",
        "..hdhdl..",
        "...hll...",
        ".........",
    ]),
    "fleetfoot": ("wind", [
        ".......ww",
        ".....wwhh",
        "....whhm.",
        "..DEwhm..",
        "..DEhm...",
        "..DEE....",
        "..DEEEE..",
        "..EEEEEF.",
        "..FFFFFF.",
    ]),
    "mirror_ward": ("steel", [
        ".whhhhhm.",
        ".hwmmmml.",
        ".hmwmmml.",
        ".hmmwmml.",
        ".hmmmwml.",
        "..mmmwl..",
        "..lmmll..",
        "...lll...",
        "....l....",
    ]),
    "last_breath": ("heart", [
        ".........",
        ".hh...hm.",
        "hwwh.hhml",
        "hwhhhhmml",
        "hhhhhmmml",
        ".hhhmmml.",
        "..hmmml..",
        "...mml...",
        "....l....",
    ]),
    "wellspring": ("mana", [
        "....w....",
        "....h....",
        "...whm...",
        "...hmm...",
        "..whmml..",
        "..hmmml..",
        "..hmmml..",
        "...mll...",
        ".........",
    ]),
    "bloodthread": ("blood", [
        "...h.....",
        "...hm....",
        "..whm..BB",
        "..hmml.B.",
        "..hmml.B.",
        "...ml.B..",
        "....BB...",
        ".BBB.....",
        ".........",
    ]),
    "magpie": ("gold", [
        ".........",
        "..whhhm..",
        ".whhhhhl.",
        ".lmmmmml.",
        "..whhhm..",
        ".whhhhhl.",
        ".lmmmmml.",
        ".mmmmmmm.",
        "..lllll..",
    ]),
    "scholar": ("lore", [
        "....h....",
        "...hwh...",
        "....m....",
        ".........",
        ".AAA.AAA.",
        "AIIIFIIIA",
        "AIIIFIIIB",
        "RRRRFRRRR",
        ".FFFFFFF.",
    ]),
}


def medallion():
    g = Grid()
    for y in range(N):
        for x in range(N):
            d = math.hypot(x - CX, y - CY)
            s = (-(x - CX) - (y - CY)) / (R * 1.414)       # +1 toward the top-left
            if d > R:
                continue
            if d > R - 0.95:
                g.g[y][x] = "k"
            elif d > R - 2.2:
                g.g[y][x] = "Y" if s > 0.55 else "D" if s > 0.1 else "Z" if s > -0.45 else "F"
            elif d > R - 3.0:
                g.g[y][x] = "k" if s > -0.2 else "v"          # recess: dark upper wall, lit lower lip
            else:
                g.g[y][x] = "n"
    # bail: a small ring on top of the rim (hole stays transparent)
    stamp(g, 6, 0, ["kkkk", "YkkZ"], clip=(0, N - 1))
    g.g[1][5] = "k"; g.g[1][10] = "k"
    g.g[1][6] = "D"; g.g[1][9] = "Z"; g.g[1][7] = "."; g.g[1][8] = "."
    g.g[0][6] = "k"; g.g[0][9] = "k"; g.g[0][7] = "k"; g.g[0][8] = "k"
    return g


def charm(cid):
    ramp, rows = MOTIFS[cid]
    g = medallion()
    for y, r in enumerate(rows):          # the motif never cuts the outer outline
        for x, ch in enumerate(r):
            if ch != "." and math.hypot(3 + x - CX, 5 + y - CY) <= R - 1.0:
                g.put(3 + x, 5 + y, ch, FACE)
    outline(g, "whmldAIBRFEDB", ok="nv", clip=FACE)
    pal = {".": "transparent"}
    for k, name in zip("whmld", RAMPS[ramp]):
        pal[k] = DB[name]
    for k, name in FIXED.items():
        pal[k] = DB[name]
    used = set("".join(g.rows()))
    pal = {k: v for k, v in pal.items() if k in used or k == "."}
    return {"id": cid, "category": "charms", "size": 16, "outline": "none",
            "notes": "Charm medallion (%s). Generated by tools/art/charm_art.py; hand edits welcome." % ramp,
            "palette": pal, "frames": [g.rows()]}


if __name__ == "__main__":
    charms = json.load(open("resources/data/charms.json", encoding="utf-8"))["charms"]
    sprites = [charm(c["id"]) for c in charms]
    if "--preview" in sys.argv:
        preview(sprites, sys.argv[sys.argv.index("--preview") + 1], scale=8)
    else:
        for d in sprites:
            write(d)
        print("wrote %d charm icons" % len(sprites))
