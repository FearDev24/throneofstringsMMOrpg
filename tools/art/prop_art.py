"""Town and camp props (D-036): crate, barrel, fence, lamppost, signpost, well.
32x32 art (auto outline) standing on the bottom-center of a 1-tile footprint, base on
row 30 (DEPTH rule, docs/ART_STANDARD.md): the art rises above the tile so characters
walking behind are hidden. DawnBringer-32, light from the top-left.

    PYTHONUTF8=1 python tools/art/prop_art.py
"""
import json, math, sys


def blank():
    return [["."] * 32 for _ in range(32)]


def box(g, x0, y0, x1, y1, k):
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            g[y][x] = k


def crate():
    """Wooden crate seen 3/4: lit top face, front planks, dark cross brace."""
    g = blank()
    box(g, 10, 17, 21, 20, "T")                    # top face
    for x in range(10, 22):
        g[17][x] = "t"
    box(g, 10, 21, 21, 30, "b")                    # front
    for y in range(21, 31):
        g[y][10] = "t"; g[y][21] = "u"             # lit left edge, shaded right edge
    for x in range(10, 22):
        g[21][x] = "t"; g[30][x] = "u"
        g[25][x] = "u" if x not in (10, 21) else g[25][x]
    for i in range(9):                             # diagonal brace
        g[22 + i // 3 * 1 + (i % 3 == 2)][11 + i] = "u"
    for y in range(18, 21):                        # plank seams on the top
        g[y][14] = "b"; g[y][18] = "b"
    return g


def barrel():
    g = blank()
    for y in range(17, 31):
        w = 6 if 19 <= y <= 28 else 5
        for x in range(16 - w, 16 + w):
            side = (x - (16 - w)) / (2 * w)
            g[y][x] = "t" if side < 0.2 else ("b" if side < 0.75 else "u")
    for x in range(11, 21):                        # lid
        g[17][x] = "T"; g[18][x] = "T" if 12 <= x <= 19 else g[18][x]
    for y in (20, 27):                             # iron hoops
        for x in range(10, 22):
            if g[y][x] != ".":
                g[y][x] = "S" if x < 14 else ("s" if x < 19 else "k")
    return g


def fence():
    """One fence segment spanning the whole tile width, so a row of them joins up."""
    g = blank()
    for x in range(0, 32):
        if 8 <= x <= 23:
            for y in (22, 26):
                g[y][x] = "t"; g[y + 1][x] = "u"   # two rails, lit top, shaded bottom
    for px in (9, 16, 22):                         # posts
        for y in range(19, 31):
            g[y][px] = "t"; g[y][px + 1] = "b" if px != 22 else "u"
        g[18][px] = "T"
    for x in range(8, 24):                         # rails keep a dark underside against the grass
        if g[30][x] == ".":
            pass
    return g


def lamppost():
    g = blank()
    for y in range(9, 31):                         # iron pole
        g[y][15] = "S"; g[y][16] = "k"
    box(g, 13, 29, 18, 30, "k"); g[29][13] = "S"; g[29][14] = "S"
    box(g, 13, 3, 18, 8, "L")                      # lantern glass (lit)
    for y in range(3, 9):
        g[y][13] = "k"; g[y][18] = "k"
    for x in range(12, 20):
        g[2][x] = "S" if x < 16 else "k"           # cap
        g[9][x] = "k" if 13 <= x <= 18 else g[9][x]
    g[1][15] = "S"; g[1][16] = "k"
    g[4][14] = "W"; g[5][14] = "W"; g[4][15] = "W"  # hot core, top-left
    box(g, 16, 6, 17, 7, "O")
    return g


def signpost():
    g = blank()
    for y in range(14, 31):
        g[y][15] = "t"; g[y][16] = "u"
    box(g, 9, 13, 23, 19, "b")                     # board
    for x in range(9, 24):
        g[13][x] = "T"; g[19][x] = "u"
    for y in range(13, 20):
        g[y][9] = "T"
    g[16][24] = "b"; g[15][24] = "u"; g[17][24] = "u"   # arrow tip
    for x in (11, 12, 14, 15, 17, 19, 20):             # carved letters
        g[15 + (x % 2)][x] = "u"
    return g


def well():
    """Stone well: round lip lit top-left, dark water inside, wooden roof on two posts."""
    g = blank()
    for y in range(20, 31):
        for x in range(7, 25):
            d = math.hypot((x - 15.5) / 8.5, (y - 22.5) / 3.0)
            if y <= 23 and d <= 1.0:
                g[y][x] = "n" if d < 0.6 else ("H" if x < 14 else "M")
            elif 23 <= y and 7 <= x <= 24:
                k = (x + (y // 3) * 3) % 6
                g[y][x] = "K" if (y % 3 == 2 or k == 0) else ("H" if x < 12 else ("M" if x < 21 else "D"))
    g[21][13] = "w"                                    # glint on the water
    for y in range(6, 21):                             # posts
        g[y][8] = "t"; g[y][9] = "u"
        g[y][22] = "t"; g[y][23] = "u"
    for y in range(3, 8):                              # little roof
        for x in range(5 + (7 - y), 27 - (7 - y)):
            g[y][x] = "r" if x < 16 else "R"
    for x in range(5, 27):
        g[8][x] = "u"
    for x in range(10, 22):                            # crank beam and rope
        g[10][x] = "b"
    for y in range(11, 18):
        g[y][16] = "c"
    box(g, 15, 18, 17, 19, "b")                        # bucket
    return g


WOOD = {"T": "db_peach", "t": "db_tan", "b": "db_brown", "u": "db_umber"}
IRON = {"S": "db_steel", "s": "db_mauve", "k": "db_charcoal"}
LAMP = {**IRON, "L": "db_yellow", "O": "db_orange", "W": "db_white"}
WELL = {"H": "db_steel", "M": "db_slate", "D": "db_stone", "K": "db_charcoal", "n": "db_navy", "w": "db_cyan",
        "t": "db_tan", "u": "db_umber", "b": "db_brown", "r": "db_crimson", "R": "db_umber", "c": "db_peach"}

SPRITES = {
    "crate": (crate(), WOOD),
    "barrel": (barrel(), {**WOOD, **IRON}),
    "fence": (fence(), WOOD),
    "lamppost": (lamppost(), LAMP),
    "signpost": (signpost(), WOOD),
    "well": (well(), WELL),
}

if __name__ == "__main__":
    for sid, (g, pal) in SPRITES.items():
        rows = ["".join(r) for r in g]
        used = set("".join(rows)) - {"."}
        missing = used - set(pal)
        assert not missing, (sid, missing)
        d = {"id": sid, "category": "objects", "size": 32, "outline": "auto",
             "notes": "Prop, 32x32 on a 1-tile footprint; base on the bottom-center (tools/art/prop_art.py).",
             "palette": {".": "transparent", **{k: v for k, v in pal.items() if k in used}}, "frames": [rows]}
        json.dump(d, open("art_src/objects/%s.sprite.json" % sid, "w", encoding="utf-8"), indent=2)
    print("wrote %d props" % len(SPRITES))
