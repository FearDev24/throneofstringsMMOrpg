"""Nature decor (art_src/objects/*.sprite.json, 32x32, auto outline): big trees that
overhang neighbouring tiles like in classic mobile tile MMOs, bushes, rocks. The trunk
base sits on the bottom-center of the tile the tree stands on.

    PYTHONUTF8=1 python tools/art/nature_art.py [--preview out.png]
"""
import json, math, os, sys

def h01(x, y, s=0):
    v = (x * 374761393 + y * 668265263 + s * 2246822519) & 0xFFFFFFFF
    v = ((v ^ (v >> 13)) * 1274126177) & 0xFFFFFFFF
    return ((v ^ (v >> 16)) & 0xFFFF) / 65536.0


def blank(n):
    return [["."] * n for _ in range(n)]


def canopy(g, blobs, seed, keys="HMLD", hi_at=1.04, mid_at=0.74, lo_at=0.5, speckle=0.05):
    """Union of leaf clusters; each cluster is shaded from the top-left. `hi_at`: how lit a leaf
    must be to take the highlight; `mid_at`/`lo_at` where the mid and shade tones start."""
    hi, mid, lo, dk = keys
    N = len(g)
    for y in range(N):
        for x in range(N):
            best = None
            for (cx, cy, r) in blobs:
                d = math.hypot(x - cx, y - cy)
                if d <= r:
                    s = (-(x - cx) - (y - cy)) / (r * 1.414)
                    v = 1.0 - d / r * 0.5 + s * 0.5
                    if best is None or v > best:
                        best = v
            if best is None:
                continue
            n = h01(x, y, seed)
            v = best + (n - 0.5) * 0.14
            g[y][x] = hi if v > hi_at else mid if v > mid_at else lo if v > lo_at else dk
    # leaf speckles
    for y in range(N):
        for x in range(N):
            if g[y][x] in (mid, lo) and h01(x, y, seed + 7) < speckle:
                g[y][x] = hi if g[y][x] == mid else mid


def trunk(g, x0, y0, y1, w=3):
    for y in range(y0, y1 + 1):
        for x in range(x0, x0 + w):
            g[y][x] = "t" if x == x0 else ("b" if x < x0 + w - 1 else "u")
    g[y1][x0 - 1] = "b"; g[y1][x0 + w] = "u"     # root flare


def oak(seed, blobs):
    g = blank(32)
    trunk(g, 14, 20, 30)
    # art review 2026-10-22, item 6: was ~85 % flat db_green ("candy" trees); now a lime rim on the
    # top-left, green in the middle and more olive shade to the bottom-right: a crown with volume
    # (mid_at 0.9: the green a third of the crown, as much as the olive shade; A16 review: still neon)
    canopy(g, blobs, seed, hi_at=1.03, mid_at=0.9, lo_at=0.62, speckle=0.02)
    return g


def pine(seed):
    g = blank(32)
    trunk(g, 15, 24, 30, 2)
    for tier, (top, bot, half) in enumerate(((1, 10, 5), (6, 17, 8), (12, 25, 11))):
        for y in range(top, bot + 1):
            w = int(half * (y - top + 1) / (bot - top + 1)) + 1
            for x in range(16 - w, 16 + w):
                side = (x - 15.5) / max(1, w)
                n = h01(x, y, seed + tier)
                if y == bot:
                    k = "D"                                   # tier shadow line
                elif side < -0.35:
                    k = "H" if n > 0.25 else "M"
                elif side < 0.3:
                    k = "M" if n > 0.15 else "L"
                else:
                    k = "L" if side < 0.7 else "D"
                g[y][x] = k
    return g


def bush(seed):
    g = blank(32)
    canopy(g, [(12, 24, 6), (19, 23, 6), (16, 20, 6)], seed)
    for (x, y) in ((11, 21), (18, 19), (20, 25)):
        g[y][x] = "R"          # berries
    return g


def rock(seed):
    g = blank(32)
    for y in range(32):
        for x in range(32):
            d = math.hypot((x - 16) / 9.5, (y - 23) / 6.5)
            if d <= 1.0:
                s = (-(x - 16) - (y - 23) * 1.6) / 12
                n = h01(x, y, seed)
                v = 1.0 - d * 0.45 + s * 0.45 + (n - 0.5) * 0.2
                g[y][x] = "A" if v > 1.0 else "B" if v > 0.7 else "C" if v > 0.45 else "K"
    return g


def palm(seed):
    g = blank(32)
    for i, y in enumerate(range(12, 31)):                        # curved segmented trunk
        x = 15 + int(round(math.sin(i * 0.18) * 2))
        g[y][x] = "t" if i % 3 else "u"; g[y][x + 1] = "b"

    def leaf(deg, length, droop):
        """Tapered frond from the crown: 3 px wide near the base, lit upper edge."""
        a = math.radians(deg)
        for k in range(length):
            fx = 16 + math.cos(a) * k
            fy = 10 + math.sin(a) * k + droop * (k / length) ** 2 * length
            w = 1 if k > length * 0.7 else 2
            for o in range(-1, w):
                xi, yi = int(round(fx)), int(round(fy)) + o
                if 0 <= xi < 32 and 0 <= yi < 32:
                    g[yi][xi] = "H" if o < 0 else ("M" if o == 0 else "L")
    for deg, ln, dr in ((180, 12, 0.7), (-150, 10, 0.55), (-115, 8, 0.4), (-65, 8, 0.4),
                        (-30, 10, 0.55), (0, 12, 0.7), (160, 9, 0.9), (20, 9, 0.9)):
        leaf(deg, ln, dr)
    for (x, y) in ((15, 12), (17, 12), (16, 13)):               # coconuts
        g[y][x] = "u"
    return g


def dead_tree(seed):
    g = blank(32)
    trunk(g, 14, 12, 30)
    for (x0, y0, dx, dy, n) in ((15, 12, -1, -1, 7), (16, 12, 1, -1, 6), (14, 16, -1, -1, 5), (17, 17, 1, -1, 5), (15, 8, 1, -1, 4)):
        x, y = x0, y0
        for k in range(n):
            if 0 <= x < 32 and 0 <= y < 32:
                g[y][x] = "t" if k % 2 else "b"
            x += dx if k % 3 != 2 else 0
            y += dy
    return g


def snow_pine(seed):
    g = pine(seed)
    for y in range(1, 32):
        for x in range(1, 31):
            if g[y][x] in "HMLD" and (g[y - 1][x] == "." or g[y - 1][x - 1] == "." or g[y - 1][x + 1] == "."):
                g[y][x] = "S"                                   # snow on every tier's top slopes
                if y + 1 < 32 and g[y + 1][x] in "HML" and h01(x, y, seed) < 0.5:
                    g[y + 1][x] = "S"                           # thicker drifts here and there
    return g


def reeds(seed):
    """A clump of reeds (art review 2026-10-22, item 12: six equal upright stems 3 px apart read
    as a barcode). Stems of 1 px fan out from a tight base, lean left or right as they rise,
    stand at different heights, and only two carry a cattail head."""
    g = blank(32)
    stems = [(-5, 14, -3), (-3, 9, -1), (-1, 12, 0), (1, 7, 1), (2, 13, 2), (4, 10, 3), (6, 16, 4)]
    heads = 0
    for i, (dx, top, lean) in enumerate(stems):
        top += int(h01(i, 1, seed) * 3)
        for y in range(top, 31):
            t = (30 - y) / max(1, 30 - top)                       # 0 at the base, 1 at the tip
            x = 15 + dx // 2 + int(round(lean * t))
            g[y][x] = "H" if t > 0.75 else ("M" if t > 0.3 else "L")
            if y > 26:
                g[y][x + 1] = "L"                                 # the base is denser and darker
        if heads < 2 and h01(i, 3, seed) < 0.45:
            heads += 1
            x = 15 + dx // 2 + lean
            for y in range(top - 3, top):
                g[y][x] = "b"; g[y][x + 1] = "u"               # cattail head
    return g


def cactus(seed):
    g = blank(32)
    for y in range(9, 31):
        for x in range(13, 19):
            g[y][x] = "H" if x == 13 else ("D" if x == 18 else "M")
    for (x0, y0, y1) in ((8, 14, 21), (19, 11, 18)):              # arms
        for y in range(y0, y1):
            for x in range(x0, x0 + 4):
                g[y][x] = "H" if x == x0 else ("D" if x == x0 + 3 else "M")
    for x in range(12, 14): g[20][x] = "M"
    for x in range(19, 21): g[17][x] = "M"
    for y in range(10, 30, 3):                                   # spines
        g[y][15] = "L"
    g[8][15] = "R"; g[8][16] = "R"                               # flower
    return g


def mushrooms(seed):
    g = blank(32)
    for (cx, cy, r) in ((11, 25, 4), (19, 23, 5), (15, 28, 3)):
        for y in range(cy + 1, min(31, cy + 5)):
            g[y][cx] = "t"; g[y][cx + 1] = "b"                   # stems
        for y in range(cy - r, cy + 1):
            for x in range(cx - r, cx + r + 2):
                if ((x - cx - 0.5) / (r + 0.5)) ** 2 + ((y - cy) / r) ** 2 <= 1.0 and 0 <= y < 32:
                    g[y][x] = "R" if y < cy else "D"
        for (dx, dy) in ((-2, -2), (1, -3), (2, -1)):             # white spots
            if 0 <= cy + dy < 32:
                g[cy + dy][cx + dx] = "w"
    return g


# ---- terrain kit v2 decor (D-039): every piece stands on the bottom-center (base on row 30)
def bush_round(seed, flowers=False):
    g = blank(32)
    canopy(g, [(13, 25, 5), (19, 25, 5), (16, 22, 5)], seed)
    for x in range(10, 23):                                      # dark foot where leaves meet the ground
        if g[30][x] == "." and g[29][x] != ".":
            g[30][x] = "D"
    if flowers:
        for i, (x, y) in enumerate(((12, 21), (17, 19), (20, 23), (14, 25), (18, 26))):
            g[y][x] = "F"; g[y + 1][x] = "f"
    return g


def boulder2(seed):
    """Flat mossy slab: lower and wider than the boulder, moss on the lit top."""
    g = blank(32)
    for y in range(32):
        for x in range(32):
            d = math.hypot((x - 16) / 11.0, (y - 25) / 5.5)
            if d <= 1.0 and y <= 30:
                s = (-(x - 16) - (y - 25) * 1.8) / 12
                v = 1.0 - d * 0.45 + s * 0.45 + (h01(x, y, seed) - 0.5) * 0.15
                g[y][x] = "A" if v > 1.0 else "B" if v > 0.7 else "C" if v > 0.45 else "K"
                if y < 23 and g[y][x] in "AB" and h01(x, y, seed + 4) < 0.6:
                    g[y][x] = "m" if g[y][x] == "B" else "M"
    return g


def rock_small(seed):
    """Two small stones side by side (a single tile of rubble)."""
    g = blank(32)
    for (cx, cy, rx, ry) in ((13, 27, 4.5, 3.5), (19.5, 28, 3.0, 2.5)):
        for y in range(32):
            for x in range(32):
                d = math.hypot((x - cx) / rx, (y - cy) / ry)
                if d <= 1.0 and y <= 30:
                    s = (-(x - cx) - (y - cy) * 1.5) / (rx + ry)
                    v = 1.0 - d * 0.45 + s * 0.5
                    g[y][x] = "A" if v > 1.0 else "B" if v > 0.72 else "C" if v > 0.5 else "K"
    return g


def stump(seed):
    """Cut stump: pale rings on the top face, bark sides lit left, roots spread at the base."""
    g = blank(32)
    for y in range(22, 31):
        for x in range(11, 21):
            g[y][x] = "t" if x == 11 else ("b" if x < 19 else "u")
    for (x, y) in ((9, 30), (10, 30), (10, 29), (21, 30), (22, 30), (21, 29), (15, 30)):
        g[y][x] = "b" if x < 16 else "u"                            # roots
    for y in range(19, 24):                                         # top face (ellipse)
        for x in range(11, 21):
            d = math.hypot((x - 15.5) / 5.0, (y - 21.5) / 2.5)
            if d <= 1.0:
                g[y][x] = "r" if d > 0.72 else ("R" if d > 0.4 else "c")
    g[21][15] = "u"                                                 # heart
    return g


def log(seed):
    """Fallen log lying east-west: lit cut end on the left, bark on top, shade below."""
    g = blank(32)
    for y in range(24, 31):
        for x in range(8, 26):
            g[y][x] = "t" if y == 24 else ("u" if y >= 29 else ("b" if h01(x, y, seed) > 0.15 else "u"))
    for y in range(24, 31):                                         # cut end (ellipse)
        for x in range(5, 11):
            d = math.hypot((x - 8) / 3.0, (y - 27) / 3.5)
            if d <= 1.0:
                g[y][x] = "r" if d > 0.7 else ("R" if d > 0.35 else "c")
    for (x, y) in ((16, 23), (17, 22), (18, 23)):                    # a small sprout
        g[y][x] = "M" if y == 22 else "L"
    return g


# ---- terrain kit v3 decor (D-040): same rules, base on row 30, lit from the top-left
def snow_rock(seed):
    """Boulder for snowfields: the stone body of `boulder` under a snow cap that is thick on
    the lit top-left and thins toward the shaded right."""
    g = rock(seed)
    for x in range(32):
        top = next((y for y in range(32) if g[y][x] != "."), None)
        if top is None:
            continue
        depth = 4 if x < 14 else (3 if x < 19 else (2 if x < 22 else 1))
        for y in range(top, min(32, top + depth)):
            if g[y][x] != ".":
                g[y][x] = "S" if (y == top and x < 20) or x < 13 else "I"
        if top + depth < 32 and g[top + depth][x] != "." and x < 21 and h01(x, 1, seed) < 0.3:
            g[top + depth][x] = "I"                                  # a drip of snow on the face
    return g


def fern(seed):
    """Forest fern: arched fronds from one crown (they rise, then droop), leaflets along each
    rib; left fronds lit, right fronds and the undersides in shade."""
    g = blank(32)
    for (deg, ln) in ((-62, 9), (-36, 11), (-12, 12), (14, 12), (38, 11), (64, 9)):
        a = math.radians(deg)
        base = "H" if deg < -20 else "M"
        under = "M" if deg < -20 else ("L" if deg < 25 else "D")
        prev = None
        for k in range(ln * 4 + 1):
            t = k / (ln * 4.0)
            x = 16 + ln * t * math.sin(a) * 1.1
            y = 30 - ln * t * math.cos(a) + 0.55 * ln * t * t * abs(math.sin(a))
            xi, yi = int(round(x)), int(round(y))
            if not (0 <= xi < 32 and 0 <= yi <= 30) or (xi, yi) == prev:
                continue
            prev = (xi, yi)
            g[yi][xi] = base
            if yi + 1 <= 30 and g[yi + 1][xi] == ".":
                g[yi + 1][xi] = under                               # the frond's shaded underside
            if 0.2 < t < 0.9 and k % 4 == 0:                        # leaflets: lit above, shade below
                for (lx, ly, ch) in ((xi - 1, yi - 1, "H" if deg < 25 else "M"), (xi + 1, yi + 1, "D")):
                    if 0 <= lx < 32 and 0 <= ly <= 30 and g[ly][lx] == ".":
                        g[ly][lx] = ch
    for x in range(15, 18):
        g[30][x] = "D"                                               # crown in shade
    return g


def stalagmite(seed):
    """Cave stalagmite: a tall cone and a short one, lit on the left, wet highlight, dark base."""
    g = blank(32)
    for (cx, top, half) in ((15, 11, 4.5), (21, 21, 2.5)):
        for y in range(top, 31):
            w = half * (y - top + 1) / (31 - top)
            for x in range(32):
                side = (x + 0.5 - cx) / max(0.6, w)
                if abs(side) <= 1.0:
                    k = "A" if side < -0.45 else ("B" if side < 0.1 else ("C" if side < 0.6 else "K"))
                    if y >= 29:
                        k = "C" if side < 0 else "K"
                    g[y][x] = k
        for y in range(top + 2, top + 6):                            # wet glint on the lit side
            x = int(round(cx - half * (y - top + 1) / (31 - top) * 0.5))
            if g[y][x] in "AB":
                g[y][x] = "W"
    for (x, y) in ((11, 29), (12, 30), (18, 30), (24, 30)):          # rubble at the foot
        g[y][x] = "B" if x < 16 else "K"
    return g


def woodpile(seed):
    """Stacked firewood: three logs below, two above, cut ends (rings) facing the viewer."""
    g = blank(32)
    for (cx, cy) in ((10.5, 27.5), (16, 27.5), (21.5, 27.5), (13.25, 23), (18.75, 23)):
        for y in range(32):
            for x in range(32):
                d = math.hypot(x + 0.5 - cx, y + 0.5 - cy)
                if d <= 2.9 and y <= 30:
                    s = (-(x + 0.5 - cx) - (y + 0.5 - cy)) / 2.9
                    if d > 2.1:
                        g[y][x] = "t" if s > 0.3 else ("b" if s > -0.4 else "u")     # bark rim
                    else:
                        g[y][x] = "c" if d < 0.8 else ("R" if s > -0.2 else "r")     # rings
    return g


LEAF = {"H": "db_lime", "M": "db_green", "L": "db_olive", "D": "db_darkolive",
        "t": "db_tan", "b": "db_brown", "u": "db_umber", "R": "db_crimson"}
AUTUMN = {"H": "db_yellow", "M": "db_orange", "L": "db_brown", "D": "db_umber",
          "t": "db_tan", "b": "db_brown", "u": "db_umber", "R": "db_crimson"}
PINE = {"H": "db_green", "M": "db_olive", "L": "db_darkolive", "D": "db_charcoal",
        "t": "db_tan", "b": "db_brown", "u": "db_umber"}
STONE = {"A": "db_ice", "B": "db_steel", "C": "db_slate", "K": "db_stone"}
PALM = {"H": "db_lime", "M": "db_green", "L": "db_olive", "t": "db_tan", "b": "db_brown", "u": "db_umber"}
DEAD = {"t": "db_mauve", "b": "db_slate", "u": "db_stone"}
SNOWPINE = {"S": "db_white", "H": "db_green", "M": "db_olive", "L": "db_darkolive", "D": "db_charcoal",
            "t": "db_tan", "b": "db_brown", "u": "db_umber"}
REED = {"H": "db_moss", "M": "db_olive", "L": "db_darkolive", "b": "db_brown", "u": "db_umber"}
CACTUS = {"H": "db_lime", "M": "db_green", "D": "db_olive", "L": "db_teal", "R": "db_rose"}
FLOWERBUSH = {"H": "db_lime", "M": "db_green", "L": "db_olive", "D": "db_darkolive", "F": "db_pink", "f": "db_rose"}
MOSSY = {"A": "db_ice", "B": "db_steel", "C": "db_slate", "K": "db_stone", "M": "db_lime", "m": "db_moss"}
WOODCUT = {"t": "db_tan", "b": "db_brown", "u": "db_umber", "r": "db_brown", "R": "db_tan", "c": "db_peach",
           "M": "db_green", "L": "db_olive"}
SNOWROCK = {"A": "db_steel", "B": "db_slate", "C": "db_stone", "K": "db_charcoal", "S": "db_white", "I": "db_ice"}
FERN = {"H": "db_lime", "M": "db_green", "L": "db_olive", "D": "db_darkolive"}
CAVEROCK = {"A": "db_mauve", "B": "db_slate", "C": "db_stone", "K": "db_charcoal", "W": "db_steel"}
SHROOM = {"R": "db_crimson", "D": "db_umber", "w": "db_white", "t": "db_peach", "b": "db_tan"}

SPRITES = {
    "tree_oak_1": (oak(3, [(16, 10, 9), (9, 15, 7), (23, 15, 7), (16, 17, 7)]), LEAF),
    "tree_oak_2": (oak(8, [(15, 9, 8), (21, 12, 8), (10, 15, 7), (18, 18, 6)]), LEAF),
    "tree_oak_3": (oak(12, [(17, 11, 10), (10, 17, 6), (24, 17, 6)]), LEAF),
    "tree_autumn": (oak(5, [(16, 10, 9), (9, 15, 7), (23, 15, 7), (16, 17, 7)]), AUTUMN),
    "tree_pine": (pine(4), PINE),
    "bush": (bush(9), LEAF),
    "boulder": (rock(2), STONE),
    "palm": (palm(1), PALM),
    "dead_tree": (dead_tree(2), DEAD),
    "snow_pine": (snow_pine(4), SNOWPINE),
    "reeds": (reeds(6), REED),
    "cactus": (cactus(3), CACTUS),
    "mushrooms": (mushrooms(5), SHROOM),
    "bush_2": (bush_round(13), LEAF),
    "bush_flower": (bush_round(21, flowers=True), FLOWERBUSH),
    "boulder_2": (boulder2(6), MOSSY),
    "rock_small": (rock_small(3), STONE),
    "stump": (stump(1), WOODCUT),
    "log": (log(2), WOODCUT),
    "snow_rock": (snow_rock(2), SNOWROCK),
    "fern": (fern(3), FERN),
    "stalagmite": (stalagmite(4), CAVEROCK),
    "woodpile": (woodpile(5), WOODCUT),
}


def build():
    out = []
    for sid, (g, pal) in SPRITES.items():
        rows = ["".join(r) for r in g]
        used = set("".join(rows)) - {"."}
        out.append({"id": sid, "category": "objects", "size": 32, "outline": "auto",
                    "notes": "Nature decor, 32x32; the base sits on the bottom-center of its tile (tools/art/nature_art.py).",
                    "palette": {".": "transparent", **{k: v for k, v in pal.items() if k in used}},
                    "frames": [rows]})
    return out


if __name__ == "__main__":
    items = build()
    if "--preview" in sys.argv:
        from PIL import Image
        cols = json.load(open("art_src/palette.json", encoding="utf-8"))["colors"]
        sc = 4
        img = Image.new("RGB", (len(items) * (32 * sc + 8), 32 * sc + 8), (62, 110, 56))
        for i, d in enumerate(items):
            for y, r in enumerate(d["frames"][0]):
                for x, ch in enumerate(r):
                    if ch == ".": continue
                    v = cols[d["palette"][ch]]
                    c = tuple(int(v[j:j + 2], 16) for j in (1, 3, 5))
                    for a in range(sc):
                        for b in range(sc):
                            img.putpixel((i * (32 * sc + 8) + x * sc + a, 4 + y * sc + b), c)
        img.save(sys.argv[sys.argv.index("--preview") + 1])
        print("preview written")
    else:
        for d in items:
            json.dump(d, open("art_src/objects/%s.sprite.json" % d["id"], "w", encoding="utf-8"), indent=2)
        print("wrote %d decor sprites" % len(items))
