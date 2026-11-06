"""Ground kit v2 (2026-09, D-039): the source of truth for the core ground and wall tiles
that used to be hand-edited JSON: grass, dark grass, flowers, dirt, sand, town stone,
cave floor/wall, dungeon floor/wall, shallow and deep water, plus the animated water
overlay (effects/water_anim). Writes art_src/tiles/*.sprite.json (hand-editable), export
with tools/sprite_forge.gd.

Rules kept by every generator here (docs/ART_STANDARD.md, docs/TILE_KIT.md):
- 16x16, outline none, DawnBringer-32 names from art_src/palette.json only.
- Light from the top-left: every raised detail (tuft, pebble, cobble, slab) has its lit
  pixel on the top-left and its shade/cast shadow on the bottom-right; grooves (cracks,
  joints) are the opposite (dark top-left wall, lit lower lip).
- Seamless across VARIANTS, not only with itself: the soft tone noise uses lattice points
  whose tile-edge values are shared by the whole family, and details stay 1 px away from
  the edges, so any variant can sit next to any other (the client picks one per cell).
- Clustered tones, no checkerboard dithering; small readable details on a calm base so
  characters stay readable.
- Rare details (flowers, pebbles, cracks, moss...) live in their own variants: the client
  picks base + _v1.._v7 with an even hash, so 1-2 detail variants out of 8 read as rare.

    PYTHONUTF8=1 python tools/art/ground_art.py            # write sources
    PYTHONUTF8=1 python tools/art/tile_sheet.py out.png grass dirt sand ...   # review
"""
import json, math, os, sys

N = 16


def h01(x, y, s=0):
    v = (x * 374761393 + y * 668265263 + s * 2246822519) & 0xFFFFFFFF
    v = ((v ^ (v >> 13)) * 1274126177) & 0xFFFFFFFF
    return ((v ^ (v >> 16)) & 0xFFFF) / 65536.0


def grid(ch):
    return [[ch] * N for _ in range(N)]


def lattice(x, y, seed, eseed, cell):
    """Tileable value noise (period 16). Lattice points on the tile edges use `eseed`
    (shared by the family), so variants join without seams."""
    n = N // cell

    def lv(i, j):
        i %= n; j %= n
        if i == 0 or j == 0:                     # pinned near the middle: no tone blob sits
            return 0.5 + (h01(i, j, eseed) - 0.5) * 0.2   # on a seam, so no 16 px grid shows
        return h01(i, j, seed)
    fx, fy = x / cell, y / cell
    i0, j0 = int(math.floor(fx)), int(math.floor(fy))
    tx, ty = fx - i0, fy - j0
    sx, sy = tx * tx * (3 - 2 * tx), ty * ty * (3 - 2 * ty)
    a, b = lv(i0, j0), lv(i0 + 1, j0)
    c, d = lv(i0, j0 + 1), lv(i0 + 1, j0 + 1)
    return (a + (b - a) * sx) * (1 - sy) + (c + (d - c) * sx) * sy


def fbm(x, y, seed, eseed):
    return 0.75 * lattice(x, y, seed, eseed, 4) + 0.25 * lattice(x, y, seed + 31, eseed + 31, 2)


def stamp(g, x, y, pat, margin=1, over=None):
    """Draw a small pattern ('.' = skip). Returns False (and draws nothing) if it would
    touch the tile margin or cover pixels not in `over`."""
    h, w = len(pat), len(pat[0])
    if x < margin or y < margin or x + w > N - margin or y + h > N - margin:
        return False
    for j in range(h):
        for i in range(w):
            if pat[j][i] != "." and over is not None and g[y + j][x + i] not in over:
                return False
    for j in range(h):
        for i in range(w):
            if pat[j][i] != ".":
                g[y + j][x + i] = pat[j][i]
    return True


def scatter(g, seed, pats, count, over, tries=60, test=None):
    """Place `count` patterns at hashed spots (inside the margin, not overlapping)."""
    placed = 0
    for k in range(tries):
        if placed >= count:
            break
        pat = pats[int(h01(k, 3, seed) * len(pats)) % len(pats)]
        x = 1 + int(h01(k, 1, seed) * (N - 1 - len(pat[0])))
        y = 1 + int(h01(k, 2, seed) * (N - 1 - len(pat)))
        if test is not None and not test(x, y):
            continue
        # keep one free pixel around each detail so they never clump
        ok = True
        for j in range(-1, len(pat) + 1):
            for i in range(-1, len(pat[0]) + 1):
                if 0 <= y + j < N and 0 <= x + i < N and g[y + j][x + i] not in over:
                    ok = False
        if ok and stamp(g, x, y, pat, over=over):
            placed += 1
    return placed


# ------------------------------------------------------------------ grass family
# T tip (lit), B blade, R root/shade, o base, d dark speck, m moss speck
TUFTS = [
    ["T.T", "B.B", ".R."],
    [".T.", "TB.", "BR."],
    ["T..", "BT.", "RBR"],
    [".T..", "TB.T", "BR.B", ".RR."],
    ["T.", "B.", "R."],
]
FLOWER_SETS = {
    "rose": ["P", "y"], "white": ["w", "y"], "yellow": ["y", "o_"], "sky": ["s", "w"], "pink": ["k", "w"],
}


def flower(petal, centre):
    return [".%s." % petal, "%s%s%s" % (petal, centre, petal), ".B."]


def grass(seed, dark=False, flowers=None, detail=None, tufts=(2, 4)):
    E = 101                                                     # family edge seed
    g = grid("o")
    for y in range(N):
        for x in range(N):
            n = fbm(x, y, seed, E)
            r = h01(x, y, seed + 7)
            if n < 0.36 and r < (0.16 if dark else 0.07):
                g[y][x] = "d"                                   # shade in the low areas
            elif n > 0.64 and r < 0.05 and not dark:
                g[y][x] = "m"                                   # light catching the tops
    lo, hi = tufts
    count = lo + int(h01(seed, 9, 3) * (hi - lo + 1))
    if dark:
        count = max(1, count - 1)
    scatter(g, seed + 11, TUFTS, count, over="odm",
            test=lambda x, y: fbm(x + 1, y + 1, seed, E) > (0.3 if not dark else 0.45))
    if flowers:
        pats = [flower(p, c if c != "o_" else "o") for (p, c) in flowers]
        scatter(g, seed + 23, pats, 3, over="odm")
    if detail == "pebble":
        scatter(g, seed + 41, [["hg.", "gGs", ".ss"]], 1, over="odm")
    elif detail == "clover":
        scatter(g, seed + 43, [[".m.", "mTm", ".mR"], ["m.m", "TmR"]], 3, over="odm")
    elif detail == "daisies":
        scatter(g, seed + 47, [flower("w", "y")], 1, over="odm")
    elif detail == "mushroom":
        scatter(g, seed + 49, [["rP.", "Rrs", ".c."]], 1, over="odm")
    return g


GRASS_PAL = {"o": "db_olive", "d": "db_darkolive", "m": "db_moss", "T": "db_green", "B": "db_moss",
             "R": "db_darkolive", "P": "db_rose", "y": "db_yellow", "w": "db_white", "s": "db_sky",
             "k": "db_pink", "h": "db_steel", "g": "db_slate", "G": "db_stone", "r": "db_crimson",
             "c": "db_peach"}
# the pebble shadow and mushroom stem reuse 's'/'c' with their own colour below
PEBBLE_PAL = {"s": "db_darkolive"}


# ------------------------------------------------------------------ dirt
PEBBLES_DIRT = [["t.", "tu"], ["pt", "tu"], [".t", "tu"]]


def dirt(seed, detail=None):
    E = 202
    g = grid("b")
    for y in range(N):
        for x in range(N):
            n = fbm(x, y, seed, E)
            r = h01(x, y, seed + 5)
            if n < 0.26 and r < 0.12:
                g[y][x] = "u"                                          # grit gathers in the hollows
            elif n > 0.72 and r < 0.05:
                g[y][x] = "t"
            elif r > 0.975:
                g[y][x] = "u"                                          # grit
    scatter(g, seed + 3, PEBBLES_DIRT, 1 + int(h01(seed, 1, 9) * 3), over="bru")
    if detail == "stones":
        scatter(g, seed + 41, [["hg.", "gGk", ".kk"], [".hg", "hGk"]], 2, over="bru")
    elif detail == "crack":
        scatter(g, seed + 43, [["uu...", ".tuu.", "...ut", "....t"], ["u..", "tu.", ".tu", "..t"]], 1, over="bru")
    elif detail == "tuft":
        scatter(g, seed + 47, TUFTS[:3], 2, over="bru")
    elif detail == "twig":
        scatter(g, seed + 49, [["w....", ".www.", "...wu"]], 1, over="bru")
    return g


DIRT_PAL = {"b": "db_bronze", "r": "db_brown", "t": "db_tan", "p": "db_peach", "u": "db_darkolive",
            "h": "db_steel", "g": "db_mauve", "G": "db_slate", "k": "db_darkolive",
            "T": "db_green", "B": "db_moss", "R": "db_darkolive", "w": "db_umber"}


# ------------------------------------------------------------------ sand
def sand(seed, detail=None, ripple=True):
    E = 303
    g = grid("t")
    for y in range(N):
        for x in range(N):
            n = fbm(x, y, seed, E)
            r = h01(x, y, seed + 5)
            if r > 0.975:
                g[y][x] = "b"                                           # grains
    # wind ripples: short lit crests with a shaded lee, never touching the edges
    # A23 (critic): a ripple on every tile drew a grid of arcs across the whole desert; now only
    # some variants carry one, and a single one
    for k in range(1 if ripple else 0):
        x0 = 2 + int(h01(k, 5, seed) * 7)
        y0 = 2 + int(h01(k, 6, seed) * 11)
        ln = 5 + int(h01(k, 7, seed) * 4)
        for i in range(ln):
            x = x0 + i
            y = y0 + (0 if 1 <= i < ln - 1 else 1)                      # a low arc
            if 1 <= x < N - 1 and 1 <= y < N - 2:
                g[y][x] = "p"
    if detail == "shell":
        scatter(g, seed + 41, [[".w.", "wkp", ".po"], ["wk", "po"]], 1, over="tpbo")
    elif detail == "pebble":                # one: two in a tile lined up and drew dashes (A23)
        scatter(g, seed + 43, [["hg.", "gGo", ".oo"]], 1, over="tpbo")
    elif detail == "star":
        scatter(g, seed + 47, [[".r.", "rRr", "r.r"]], 1, over="tpbo")
    elif detail == "twig":
        scatter(g, seed + 49, [["u...", ".uu.", "...u"]], 1, over="tpbo")
    return g


SAND_PAL = {"t": "db_tan", "p": "db_peach", "b": "db_bronze", "o": "db_orange", "w": "db_white",
            "k": "db_pink", "h": "db_ice", "g": "db_steel", "G": "db_mauve", "r": "db_orange", "R": "db_rose",
            "u": "db_brown"}
# 'o' (lee of a ripple) is a warm shade; keep it rare so the sand stays calm


# ------------------------------------------------------------------ town stone (cobbles)
EDGE_SEEDS = [(0, 1.5), (0, 7.5), (0, 12.5), (4.5, 0), (10.5, 0)]


def wrap_d(ax, ay, bx, by):
    dx = (ax - bx + 8) % 16 - 8
    dy = (ay - by + 8) % 16 - 8
    return math.hypot(dx, dy), dx, dy


def cobbles(seed, detail=None):
    pts = list(EDGE_SEEDS)
    for i in range(6):
        pts.append((4 + h01(i, 1, seed) * 8.5, 4 + h01(i, 2, seed) * 8.5))
    g = grid("m")
    owner = [[0] * N for _ in range(N)]
    for y in range(N):
        for x in range(N):
            ds = sorted((wrap_d(x + 0.5, y + 0.5, px, py)[0], i) for i, (px, py) in enumerate(pts))
            d1, i1 = ds[0]
            d2 = ds[1][0]
            owner[y][x] = i1
            if d2 - d1 < 0.9:
                g[y][x] = "k"                                           # mortar
                continue
            _, dx, dy = wrap_d(x + 0.5, y + 0.5, *pts[i1])
            lit = (-dx - dy) / 5.0
            if d2 - d1 < 1.9:                                           # stone rim
                g[y][x] = "h" if lit > 0.45 else ("d" if lit < -0.35 else "m")
    # darker cobbles here and there (interior stones only)
    for i in range(len(EDGE_SEEDS), len(pts)):
        if h01(i, 9, seed) < 0.15:
            for y in range(N):
                for x in range(N):
                    if owner[y][x] == i and g[y][x] == "m":
                        g[y][x] = "d"
    if detail == "moss":
        for y in range(1, N - 1):
            for x in range(1, N - 1):
                if g[y][x] == "k" and fbm(x, y, seed, 404) > 0.62 and 4 <= x <= 11 and 4 <= y <= 11:
                    g[y][x] = "g"
    elif detail == "crack":
        i = len(EDGE_SEEDS) + int(h01(1, 1, seed) * 6)
        cx, cy = int(pts[i][0]) - 2, int(pts[i][1]) - 1
        for k, (dx, dy) in enumerate(((0, 0), (1, 0), (2, 1), (3, 1), (4, 2))):
            if 1 <= cx + dx < N - 1 and 1 <= cy + dy < N - 1:
                g[cy + dy][cx + dx] = "k"
                if cy + dy + 1 < N - 1 and g[cy + dy + 1][cx + dx] in "md":
                    g[cy + dy + 1][cx + dx] = "h"                     # lit lower lip
    elif detail == "gap":
        i = len(EDGE_SEEDS) + int(h01(2, 1, seed) * 6)
        for y in range(1, N - 1):
            for x in range(1, N - 1):
                if owner[y][x] == i and g[y][x] != "k":
                    d, dx, dy = wrap_d(x + 0.5, y + 0.5, *pts[i])
                    g[y][x] = "u" if dy < 0 and d > 1.2 else "e"         # missing cobble: earth
    return g


COBBLE_PAL = {"m": "db_mauve", "h": "db_steel", "d": "db_slate", "k": "db_stone", "s": "db_slate",
              "g": "db_olive", "u": "db_darkolive", "e": "db_bronze"}


# ------------------------------------------------------------------ cave floor
def cave_floor(seed, detail=None):
    E = 505
    g = grid("b")
    for y in range(N):
        for x in range(N):
            n = fbm(x, y, seed, E)
            r = h01(x, y, seed + 5)
            if n < 0.27:
                g[y][x] = "d"                                           # hollows
            elif n > 0.74:
                g[y][x] = "h"                                           # rises

    scatter(g, seed + 3, [["l.", "hd"], ["lh", "hd"], [".l", "hd"]], 2 + int(h01(seed, 1, 9) * 3), over="bhdu")
    if detail == "crack":
        scatter(g, seed + 43, [["dd...", ".hdd.", "...dh"], ["d..", "hd.", ".hd", "..h"]], 1, over="bhdu")
    elif detail == "puddle":
        scatter(g, seed + 45, [[".nn.", "nwnn", ".nn."], ["nnn", "wnn"]], 1, over="bhdu")
    elif detail == "moss":
        scatter(g, seed + 47, [[".g.", "gGg", ".g."], ["gg", "Gg"]], 2, over="bhdu")
    elif detail == "bones":
        scatter(g, seed + 49, [["w..w", ".ww.", "w..w"], ["ww.", ".wd"]], 1, over="bhdu")
    elif detail == "rubble":
        scatter(g, seed + 51, [["lh.", "hdd"], [".lh", "lhd", ".dd"]], 2, over="bhdu")
    return g


CAVE_PAL = {"b": "db_stone", "d": "db_charcoal", "h": "db_slate", "l": "db_mauve", "u": "db_umber",
            "n": "db_navy", "w": "db_steel", "g": "db_olive", "G": "db_teal"}


# ------------------------------------------------------------------ mossy cave floor (cave_moss)
def cave_moss(seed, detail=None):
    """The Mossy Cave's damp floor (art review 2026-10-22, item 17: the cave read as one grey):
    a carpet of moss over the cave stone. Clumps lit on their top lip (moss tips), damp dark
    hollows, a few stones showing through. It sits above cave_floor in the border order, so
    the terrain borders give the mats their ragged edge onto the bare stone."""
    E = 707
    g = grid("g")
    for y in range(N):
        for x in range(N):
            n = fbm(x, y, seed, E)
            if n < 0.28:
                g[y][x] = "k"                                           # damp hollows
            elif n < 0.5:
                g[y][x] = "j"                                           # older, darker moss
    # small tufts catching the light (top-left), never big pale shapes
    scatter(g, seed + 11, [["m.", "gm"], [".m", "mg"], ["mm", "g."], ["m.m", "gmg"]], 4 + int(h01(seed, 4, 9) * 3), over="gjk")
    # stones showing through the moss: a lit top-left, a dark lower lip
    scatter(g, seed + 3, [["lh", "hd"], ["l.", "hd"], [".l", "hd"]], 1 + int(h01(seed, 1, 9) * 2), over="gjkm")
    if detail == "puddle":
        scatter(g, seed + 45, [[".nn.", "nwnn", ".nn."], ["nnn", "wnn"]], 1, over="gjkm")
    elif detail == "rubble":
        scatter(g, seed + 51, [["lh.", "hdd"], [".lh", "lhd", ".dd"]], 2, over="gjkm")
    return g


# mottled moss: olive and darkolive in clusters, charcoal hollows, moss tufts (one olive mat
# read as grass under the torches; one darkolive mat read as mud)
MOSS_PAL = {**CAVE_PAL, "g": "db_olive", "j": "db_darkolive", "m": "db_teal", "k": "db_charcoal"}   # cold teal tufts: db_moss ones glowed in the dark (A22 review)
BONE_PAL = {"w": "db_ice"}


# ------------------------------------------------------------------ cave wall (top + face)
def cave_top(seed):
    """Rock mass seen from above: clumped facets lit top-left on dark cracks (same idea as
    the rock cliff, cave colours)."""
    pts = [(0.5, 0.5), (8.5, 0.5), (0.5, 8.5)]
    for i in range(2):
        pts.append((3 + h01(i, 1, seed) * 10, 3 + h01(i, 2, seed) * 10))
    g = grid("m")
    for y in range(N):
        for x in range(N):
            ds = sorted((wrap_d(x + 0.5, y + 0.5, px, py)[0], i) for i, (px, py) in enumerate(pts))
            d1, i1 = ds[0]
            d2 = ds[1][0]
            if d2 - d1 < 1.0:
                g[y][x] = "k"
                continue
            _, dx, dy = wrap_d(x + 0.5, y + 0.5, *pts[i1])
            v = (-dx - dy) / 6.0 + (h01(x // 2, y // 2, seed + 9) - 0.5) * 0.12
            g[y][x] = "h" if v > 0.5 else "m"
            if d2 - d1 < 1.6 and g[y][x] == "m" and (dx > 0 or dy > 0):
                g[y][x] = "d"                                           # shaded bottom-right rim only
    return g


def cave_face(seed):
    """Cave wall front, natural rock (world sweep 2026-11-06, item 2: the old front had straight
    strata every 4 rows and read as brick courses, so every cave looked like masonry). Now a
    jagged lit lip, then a few boulders of different sizes (jittered points, wrapped across the
    tile's width) split by dark irregular cracks, each lit top-left and shaded bottom-right,
    pitted, darker towards the base."""
    g = grid("m")
    pts = []
    for r, yc in enumerate((4.0, 9.5)):
        n = 1 + int(h01(r, 5, seed) * 2)                               # 1 or 2 boulders a row
        off = h01(r, 6, seed) * N
        for i in range(n):
            px = (off + i * N / n + (h01(r, i, seed + 3) - 0.5) * 4.0) % N
            py = yc + (h01(i, r, seed + 4) - 0.5) * 3.0
            pts.append((px, py, 1.4 + h01(i, r, seed + 5) * 0.8))   # last: how wide it is
    for y in range(2, 14):
        for x in range(N):
            ds = []
            for i, (px, py, w) in enumerate(pts):
                dx = (x + 0.5 - px + N / 2) % N - N / 2
                dy = y + 0.5 - py
                ds.append((math.hypot(dx / (1.4 * w), dy), i, dx, dy, w))
            ds.sort()
            d1, i1, dx, dy, w = ds[0]
            if ds[1][0] - d1 < 0.45 + 0.3 * h01(x // 2, y, seed + 7):
                g[y][x] = "k"                                           # the crack between boulders
                continue
            v = (-dx * 0.3 - dy) / (2.2 * w) + (h01(x // 2, y, seed + 8) - 0.5) * 0.2
            g[y][x] = "h" if v > 0.5 else ("d" if v < -0.85 else "m")
            if g[y][x] == "m" and h01(x, y, seed + 9) < 0.03:
                g[y][x] = "d"                                           # pits
            if y >= 11 and g[y][x] == "m" and h01(x, y, seed + 10) < 0.12 + 0.12 * (y - 11):
                g[y][x] = "d"                                           # base in shadow
    for x in range(N):                                                  # jagged lit lip
        dip = h01(x // 2, 0, seed + 11) < 0.3
        g[0][x] = "m" if dip else "h"
        g[1][x] = "h" if (not dip and h01(x, 1, seed) < 0.6) else "m"
        if g[2][x] == "h":
            g[2][x] = "m"
    for x in range(N):
        g[14][x] = "k" if h01(x, 14, seed) < 0.8 else "d"
        g[15][x] = "n"
    return g


CAVEWALL_PAL = {"h": "db_slate", "m": "db_stone", "d": "db_plum", "k": "db_charcoal", "n": "db_night",
                "g": "db_olive", "G": "db_teal"}


# the rock mass reads darker than the stone floor, so walls and floor never blur together
CAVETOP_PAL = {"h": "db_stone", "m": "db_charcoal", "d": "db_night", "k": "db_night"}


def cave_face_moss(seed):
    g = cave_face(seed)
    for y in range(3, 14):
        for x in range(N):
            if g[y][x] in "hm" and fbm(x, y, seed, 606) > 0.68 and y >= 7:
                g[y][x] = "g" if h01(x, y, seed) < 0.6 else "G"
    return g


# ------------------------------------------------------------------ dungeon floor (flagstones)
SLAB_LAYOUTS = [
    [(0, 0, 8, 8), (8, 0, 8, 8), (0, 8, 8, 8), (8, 8, 8, 8)],
    [(0, 0, 16, 8), (0, 8, 8, 8), (8, 8, 8, 8)],
    [(0, 0, 8, 16), (8, 0, 8, 8), (8, 8, 8, 8)],
    [(0, 0, 10, 8), (10, 0, 6, 8), (0, 8, 6, 8), (6, 8, 10, 8)],
    [(0, 0, 16, 16)],
    [(0, 0, 8, 8), (8, 0, 8, 16), (0, 8, 8, 8)],
]


def dungeon_floor(seed, layout, detail=None):
    g = grid("m")
    for (x0, y0, w, h) in SLAB_LAYOUTS[layout]:
        for y in range(y0, y0 + h):
            for x in range(x0, x0 + w):
                if x == x0 + w - 1 or y == y0 + h - 1:
                    g[y][x] = "j"                                         # joint (right/bottom)
                elif y == y0 and x < x0 + w - 2:
                    g[y][x] = "h" if h01(x, y, seed) < 0.75 else "m"    # lit top edge
                elif y == y0 + h - 2:
                    g[y][x] = "d"                                         # shaded bottom edge
                else:
                    g[y][x] = "s" if h01(x, y, seed + 2) < 0.05 else "m"  # scuffs
    if detail == "crack":
        x, y = 3 + int(h01(1, 2, seed) * 6), 3 + int(h01(2, 2, seed) * 5)
        for k in range(6):
            if 1 <= x < N - 1 and 1 <= y < N - 1 and g[y][x] in "msd":
                g[y][x] = "k"
                if g[y + 1][x] in "msd":
                    g[y + 1][x] = "h"
            x += 1
            y += 1 if h01(k, 5, seed) < 0.5 else 0
    elif detail == "moss":
        for y in range(N):
            for x in range(N):
                if g[y][x] == "j" and fbm(x, y, seed, 707) > 0.6:
                    g[y][x] = "g"
    elif detail == "chip":
        for (x, y) in ((6, 6), (6, 7), (7, 6), (5, 7), (7, 5)):
            g[y][x] = "j"
    elif detail == "bones":
        scatter(g, seed + 49, [["w..w", ".ww.", "w..w"], ["ww.", ".wd"]], 1, over="ms")
    elif detail == "stain":
        scatter(g, seed + 51, [[".uu.", "uuuu", ".uu."], ["uu.", "uuu"]], 1, over="ms")
    elif detail == "ember":                               # a glowing fissure: dark wall, hot core
        x, y = 3 + int(h01(1, 3, seed) * 6), 3 + int(h01(2, 3, seed) * 5)
        for k in range(7):
            if 1 <= x < N - 1 and 1 <= y < N - 2 and g[y][x] in "msd":
                g[y][x] = "k"
                if g[y + 1][x] in "msd":
                    g[y + 1][x] = "r"
            x += 1
            y += 1 if h01(k, 6, seed) < 0.45 else 0
    return g


BOSS_PAL = {"m": "db_umber", "h": "db_brown", "d": "db_plum", "j": "db_night", "s": "db_umber",
            "k": "db_night", "g": "db_darkolive", "w": "db_steel", "u": "db_plum", "r": "db_crimson"}
SEWER_PAL = {"m": "db_stone", "h": "db_mauve", "d": "db_charcoal", "j": "db_night", "s": "db_slate",
             "k": "db_night", "g": "db_olive", "w": "db_steel", "u": "db_darkolive"}
# one value step down (art review 2026-10-22, item 17): the floor measured L 119, above the
# floors' L 56-100, and the orcs of the Ashen Dungeon read at +9 L on it (rule 1 wants 15)
DUNGEON_PAL = {"m": "db_slate", "h": "db_mauve", "d": "db_stone", "j": "db_charcoal", "s": "db_stone",
               "k": "db_charcoal", "g": "db_olive", "w": "db_ice", "u": "db_plum"}


# ------------------------------------------------------------------ dungeon wall (top + face)
def dungeon_top(seed, detail=None):
    """Wall seen from above: dark capstones with a lit top-left edge, a shaded bottom-right
    rim (no speckle: the stone reads calm next to the flagstone floor)."""
    g = grid("b")
    for by, (y0, y1) in enumerate(((0, 7), (8, 15))):
        off = 0 if by == 0 else 4
        for y in range(y0, y1 + 1):
            for x in range(N):
                lx = (x + off) % 8
                if y == y1 or lx == 7:
                    g[y][x] = "n"
                elif y == y0 or lx == 0:
                    g[y][x] = "h"
                elif y == y1 - 1 or lx == 6:
                    g[y][x] = "p"
    if detail == "moss":
        for y in range(N):
            for x in range(N):
                if g[y][x] == "n" and fbm(x, y, seed, 909) > 0.58:
                    g[y][x] = "g"
    elif detail == "crack":
        x, y = 3 + int(h01(1, 4, seed) * 3), 2
        for k in range(5):
            if g[y][x] in "bp":
                g[y][x] = "n"
                if g[y + 1][x] in "bp":
                    g[y + 1][x] = "h"
            x += 1
            y += 1 if h01(k, 7, seed) < 0.6 else 0
    return g


def dungeon_face(seed, detail=None):
    """Wall front: lit coping, brick courses (lit top edge, dark bottom), base shadow."""
    g = grid("b")
    for x in range(N):
        g[0][x] = "l"
        g[1][x] = "h"
        g[2][x] = "n"
    course = 0
    y = 3
    while y < 14:
        off = (course * 4 + int(h01(course, 1, seed) * 2) * 2) % 8
        for x in range(N):
            lx = (x + off) % 8
            for dy in range(3):
                if y + dy >= 14:
                    continue
                if lx == 7:
                    ch = "n"
                elif dy == 0:
                    ch = "h" if lx < 5 else "b"
                elif dy == 2:
                    ch = "n"
                else:
                    ch = "p" if lx == 6 else ("b" if h01(x, y + dy, seed) > 0.12 else "p")
                g[y + dy][x] = ch
        y += 3
        course += 1
    for x in range(N):
        g[14][x] = "p"
        g[15][x] = "n"
    if detail == "moss":
        for yy in range(3, 14):
            for x in range(N):
                if g[yy][x] == "n" and fbm(x, yy, seed, 808) > 0.55:
                    g[yy][x] = "g"
    elif detail == "crack":
        x = 4 + int(h01(3, 3, seed) * 8)
        for yy in range(3, 13):
            g[yy][x] = "k"
            if x + 1 < N and g[yy][x + 1] in "bp":
                g[yy][x + 1] = "h"
            x += 1 if h01(yy, 4, seed) < 0.3 else (-1 if h01(yy, 4, seed) > 0.8 else 0)
            x = min(N - 2, max(1, x))
    return g


DWALL_PAL = {"l": "db_mauve", "h": "db_purple", "b": "db_indigo", "p": "db_plum", "n": "db_night",
             "g": "db_olive", "k": "db_night"}


# ------------------------------------------------------------------ water (shallow / deep)
CRESTS = [["cbb"], ["cbbb"], ["cb"]]


def water(seed, deep=False, crests=1):
    """Calm surface: horizontal troughs (darker) and a lit crest or two."""
    base, low = ("n", "i") if not deep else ("i", "k")
    g = grid(base)
    troughs = [[low * 3], [low * 4], [low * 5], ["." + low * 3, low * 2 + ".."]]
    scatter(g, seed + 3, troughs, 3 + int(h01(seed, 4, 1) * 2), over=base)
    pats = CRESTS if not deep else [["nn"], ["nnn"]]
    scatter(g, seed + 5, pats, crests, over=base)
    return g


WATER_PAL = {"n": "db_navy", "i": "db_indigo", "k": "db_night", "m": "db_blue", "b": "db_sky", "c": "db_cyan"}


def water_anim():
    """Transparent overlay (24 frames at the client's 9 fps floor animation rate): small
    crests rise, drift right and fade. The client offsets each cell's phase, so the
    water never shows the same crest in every tile at once."""
    frames = []
    events = [(3, 4, 0), (8, 10, 8), (2, 12, 16), (10, 5, 12)]
    for f in range(24):
        g = [["."] * N for _ in range(N)]
        for (x0, y0, t0) in events:
            t = (f - t0) % 24
            if t >= 12:
                continue
            x = x0 + t // 4
            if t < 3:
                pat = ["b"]
            elif t < 9:
                pat = ["cbb"] if t < 6 else ["cbbb"]
            else:
                pat = ["bb"]
            for j, r in enumerate(pat):
                for i, ch in enumerate(r):
                    if 1 <= x + i < N - 1 and 1 <= y0 + j < N - 1 and ch != ".":
                        g[y0 + j][x + i] = ch
        frames.append(["".join(r) for r in g])
    return frames


# ------------------------------------------------------------------ build
def tile(sid, g, pal, notes):
    rows = ["".join(r) for r in g]
    used = set("".join(rows))
    return {"id": sid, "category": "tiles", "size": 16, "outline": "none", "notes": notes,
            "palette": {".": "transparent", **{k: v for k, v in pal.items() if k in used}},
            "frames": [rows]}


def family(tid, gens, pal, notes):
    out = []
    for i, g in enumerate(gens):
        sid = tid if i == 0 else "%s_v%d" % (tid, i)
        out.append(tile(sid, g, pal, notes + (" Variant %d." % i if i else "") + " (tools/art/ground_art.py)"))
    return out


def build():
    GP = {**GRASS_PAL}
    out = []
    grass_pal = {**GP, "s": "db_darkolive"}
    out += family("grass", [grass(3), grass(17), grass(29), grass(41), grass(53), grass(67),
                            grass(79, detail="clover"), grass(83, detail="pebble")],     # no white daisy in 1 cell of 8 (art review item 6)
                  {**grass_pal, "c": "db_peach"},
                  "Grass: olive field, tufts lit on the left (green tips, moss blades, dark roots).")
    out += family("grass_dark", [grass(5, dark=True), grass(19, dark=True), grass(31, dark=True),
                                 grass(43, dark=True, detail="clover"), grass(57, dark=True), grass(71, dark=True),
                                 grass(87, dark=True, detail="mushroom"), grass(91, dark=True)], {**grass_pal, "c": "db_peach"},
                  "Dark grass: same field, denser shade, fewer tufts.")
    out += family("flowers", [grass(7, flowers=[("P", "y")], tufts=(2, 4)),
                              grass(21, flowers=[("w", "y")], tufts=(2, 4)),
                              grass(33, flowers=[("P", "y"), ("k", "w")], tufts=(2, 4)),
                              grass(45, flowers=[("y", "o_"), ("P", "y")], tufts=(2, 4)),
                              grass(59, flowers=[("s", "w"), ("w", "y")], tufts=(2, 4)),
                              grass(73, flowers=[("w", "y"), ("k", "w")], tufts=(2, 4)),
                              grass(89, flowers=[("P", "y"), ("y", "o_")], tufts=(2, 4)),
                              grass(95, flowers=[("k", "w"), ("s", "w")], tufts=(2, 4))], grass_pal,
                  "Flower meadow: grass with small lit flowers (rose, white, pink, yellow).")
    out += family("dirt", [dirt(3), dirt(17), dirt(29), dirt(41), dirt(53),
                           dirt(67, detail="stones"), dirt(79, detail="crack"), dirt(83, detail="tuft")], DIRT_PAL,
                  "Dirt road: bronze earth, damp brown patches, lit clods (tan) with dark grit.")
    out += family("sand", [sand(3, ripple=False), sand(17, ripple=False), sand(29), sand(41, ripple=False),
                           sand(53, ripple=False), sand(67, ripple=False), sand(79), sand(83, detail="pebble", ripple=False)], SAND_PAL,
                  "Sand: tan with bleached drifts and short wind ripples (lit crest, warm lee).")
    out += family("town_stone", [cobbles(3), cobbles(17), cobbles(29), cobbles(41), cobbles(53),
                                 cobbles(67, detail="moss"), cobbles(79, detail="crack"), cobbles(83, detail="gap")],
                  COBBLE_PAL, "Cobblestone street (PZ): rounded mauve cobbles lit top-left, stone mortar.")
    out += family("cave_floor", [cave_floor(3), cave_floor(17), cave_floor(29), cave_floor(41),
                                 cave_floor(53, detail="rubble"), cave_floor(67, detail="crack"),
                                 cave_floor(79, detail="puddle"), cave_floor(83, detail="moss")],
                  {**CAVE_PAL}, "Cave floor: packed stone earth, charcoal hollows, slate rises, lit pebbles.")
    out[-1]["notes"] = out[-1]["notes"]
    out += family("cave_moss", [cave_moss(5), cave_moss(19), cave_moss(31), cave_moss(43), cave_moss(57),
                                cave_moss(71, detail="rubble"), cave_moss(85, detail="puddle"), cave_moss(97)],
                  MOSS_PAL, "Mossy cave floor: the cave floor with solid moss mats in its low ground, lit tips, dark lower lip.")
    out += family("dungeon_floor", [dungeon_floor(3, 0), dungeon_floor(17, 1), dungeon_floor(29, 2),
                                    dungeon_floor(41, 3), dungeon_floor(53, 5), dungeon_floor(67, 0, "crack"),
                                    dungeon_floor(79, 3, "moss"), dungeon_floor(83, 0, "chip")], DUNGEON_PAL,
                  "Dungeon flagstones: mauve slabs with lit top-left rims, shaded bottom-right, stone joints.")
    out += family("boss_floor", [dungeon_floor(5, 0), dungeon_floor(19, 3), dungeon_floor(31, 1),
                                 dungeon_floor(43, 5), dungeon_floor(57, 0, "ember"), dungeon_floor(71, 3),
                                 dungeon_floor(85, 2, "ember"), dungeon_floor(97, 0, "chip")], BOSS_PAL,
                  "Boss lair flagstones: umber slabs, brown lit rims, plum shade, night joints; rare glowing fissures and bones.")
    out += family("sewer_floor", [dungeon_floor(7, 3), dungeon_floor(21, 0), dungeon_floor(35, 1, "moss"),
                                  dungeon_floor(47, 3, "stain"), dungeon_floor(61, 0), dungeon_floor(75, 3, "moss")],
                  SEWER_PAL, "Sewer walkway: damp stone slabs, mauve lit rims, charcoal shade, moss in the joints.")
    out += family("water", [water(3), water(17), water(29, crests=2), water(41, crests=0)], WATER_PAL,
                  "Shallow water: navy with indigo depths, blue shallows, a lit crest (moving crests: effects/water_anim).")
    out += family("water_deep", [water(5, deep=True), water(19, deep=True), water(31, deep=True, crests=0)],
                  WATER_PAL, "Deep water: indigo with night depths and faint navy swells.")
    for sid, sd in (("cave_wall", 7), ("cave_wall_v1", 15), ("cave_wall_v2", 27)):
        out.append(tile(sid, cave_top(sd), CAVETOP_PAL,
                        "Cave wall seen from above: clumped rock facets lit top-left. Front: cave_wall_face. (tools/art/ground_art.py)"))
    for i, (sid, g) in enumerate((("cave_wall_face", cave_face(2)), ("cave_wall_face_v1", cave_face(9)),
                                  ("cave_wall_face_v2", cave_face_moss(13)))):
        out.append(tile(sid, g, CAVEWALL_PAL, "Cave wall front: lit rocky lip, strata, fissures, shaded base. (tools/art/ground_art.py)"))
    for sid, g in (("dungeon_wall", dungeon_top(4)), ("dungeon_wall_v1", dungeon_top(9, "moss")),
                   ("dungeon_wall_v2", dungeon_top(13, "crack"))):
        out.append(tile(sid, g, DWALL_PAL,
                        "Dungeon wall seen from above: dark capstones, lit top-left edges. Front: dungeon_wall_face. (tools/art/ground_art.py)"))
    for sid, g in (("dungeon_wall_face", dungeon_face(1)), ("dungeon_wall_face_v1", dungeon_face(6, "crack")),
                   ("dungeon_wall_face_v2", dungeon_face(11, "moss"))):
        out.append(tile(sid, g, DWALL_PAL, "Dungeon wall front: purple coping, indigo brick courses, night mortar. (tools/art/ground_art.py)"))
    anim = water_anim()
    out.append({"id": "water_anim", "category": "effects", "size": 16, "outline": "none",
                "notes": "Moving water crests over water tiles (floor_anim, 24 frames, phase per cell). (tools/art/ground_art.py)",
                "palette": {".": "transparent", "b": "db_sky", "c": "db_cyan"}, "frames": anim})
    return out


if __name__ == "__main__":
    items = build()
    for d in items:
        path = "art_src/%s/%s.sprite.json" % (d["category"], d["id"])
        json.dump(d, open(path, "w", encoding="utf-8"), indent=2)
    print("wrote %d ground sprites" % len(items))
