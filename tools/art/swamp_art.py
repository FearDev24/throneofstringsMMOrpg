"""Corrupted Swamp art (Update 3.0, D-089): the ground, walls, liquids and decor of the swamp
region (Mirefen Verge, Rootwood Hollow, Peat Grottos, Sunken Galleries, Blighted Ruins and the
Matriarch's Sanctum), as art_src/**/*.sprite.json for tools/sprite_forge.gd.

    PYTHONUTF8=1 python tools/art/swamp_art.py
    godot --headless --path . --script res://tools/sprite_forge.gd -- all
    PYTHONUTF8=1 python tools/art/tile_sheet.py out.png marsh_grass peat_floor ...   # review

Same rules as tools/art/ground_art.py and biome_art.py (docs/ART_STANDARD.md, docs/TILE_KIT.md):
16x16 ground tiles with 8 variants that join each other (edge-pinned noise, details 1 px
inside), light from the top-left (raised details lit top-left and shaded bottom-right, hollows
the opposite), clustered tones (no dithering), calm bases so creatures stay readable; walls have
a top and a front (`_face`); decor is 32x32 standing on the bottom-centre of its tile.

Palette idea (so each place reads at a glance): the Verge is sedge green, the Rootwood bark
brown and moss, the Grottos peat umber, the Galleries drowned grey-green stone, the Ruins and
the Sanctum blighted plum with sickly lime and teal light (the Matriarch's pearl).
"""
import json
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from ground_art import scatter, h01, grid, N, fbm, cave_top, cave_face, dungeon_top, dungeon_face, wrap_d  # noqa: E402
from biome_art import blobs, LENSES  # noqa: E402
from fort_ground_art import voronoi, stone_cell  # noqa: E402  (Art Pass 3.1: irregular stones)

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SRC = os.path.join(ROOT, "art_src")
NOTE = " (tools/art/swamp_art.py)"


def tile(sid, g, pal, notes, cat="tiles"):
    rows = ["".join(r) for r in g]
    used = set("".join(rows)) - {"."}
    missing = used - set(pal)
    assert not missing, (sid, missing)
    return {"id": sid, "category": cat, "size": len(rows), "outline": "none", "notes": notes + NOTE,
            "palette": {".": "transparent", **{k: v for k, v in pal.items() if k in used}},
            "frames": [rows]}


def family(tid, gens, pal, notes):
    return [tile(tid if i == 0 else "%s_v%d" % (tid, i), g, pal, notes + (" Variant %d." % i if i else ""))
            for i, g in enumerate(gens)]


# =============================================================================== ground
# ---- marsh grass (Mirefen Verge, Rootwood): sedge tufts on soggy olive ground
SEDGE = [["g..", "Gg.", "dG."], [".g.", "gGg", "dGd"], ["g.g", "GgG", ".d."], ["gg", "Gd"]]


def marsh_grass(seed, detail=None):
    g = grid("m")
    for y in range(N):
        for x in range(N):
            if h01(x, y, seed + 5) > 0.986:
                g[y][x] = "d"
    blobs(g, seed + 1, "w", 1 + int(h01(seed, 5, 1) * 2), "m")          # soggy hollows
    for y in range(1, N - 1):                                         # a wet sheen inside them
        for x in range(1, N - 1):
            # 0.15 (was 0.5): the teal glints read as confetti across the marsh (art review item 12)
            if g[y][x] == "w" and g[y - 1][x] == "w" and g[y + 1][x] != "w" and h01(x, y, seed + 7) < 0.15:
                g[y][x] = "s"
    scatter(g, seed + 3, SEDGE, 1 + int(h01(seed, 4, 2) * 2), over="md")
    if detail == "cotton":                                            # bog cotton: white tufts on stalks
        scatter(g, seed + 41, [["c.", "cc", "G.", "d."], [".c", "cc", ".G"]], 1, over="md")
    elif detail == "cattail":
        scatter(g, seed + 43, [["b.", "b.", "G.", "Gg"], [".b", ".b", "gG"]], 1, over="md")
    elif detail == "spawn":                                           # a clutch of frog spawn in a puddle
        scatter(g, seed + 45, [[".sss.", "skskk", "sksks", ".www."]], 1, over="mdw")
    elif detail == "pebble":
        scatter(g, seed + 47, [["pq", "qd"]], 1, over="md")
    return g


MARSH_PAL = {"m": "db_olive", "d": "db_darkolive", "w": "db_charcoal", "s": "db_teal", "g": "db_moss",
             "G": "db_darkolive", "c": "db_steel", "b": "db_brown", "k": "db_night", "p": "db_mauve", "q": "db_stone"}


# ---- peat floor (Peat Grottos): fibrous umber peat, roots, a damp olive sheen
FIBRES = [["bb..", "..bu"], ["b...", ".bb.", "...u"], [".bbb", "u..."]]


def peat_floor(seed, detail=None):
    g = grid("m")
    for y in range(N):
        for x in range(N):
            if h01(x, y, seed + 5) > 0.984:
                g[y][x] = "h"
    blobs(g, seed + 1, "d", 2 + int(h01(seed, 5, 1) * 2), "m")          # damp hollows
    for y in range(1, N - 1):
        for x in range(1, N - 1):
            if g[y][x] == "d" and g[y - 1][x] == "d" and g[y + 1][x] != "d" and h01(x, y, seed + 7) < 0.4:
                g[y][x] = "o"                                         # wet sheen low in the hollow
    scatter(g, seed + 3, FIBRES, 1 + int(h01(seed, 3, 1) * 2), over="m")
    if detail == "root":
        scatter(g, seed + 41, [["t.....", "bttb..", "..ubbt", "....uu"]], 1, over="mdo")
    elif detail == "glowcap":                                         # a tiny luminous mushroom
        scatter(g, seed + 43, [[".c.", "cCc", ".t."], ["cc", "Ct"]], 1, over="mdo")
    elif detail == "bones":
        scatter(g, seed + 45, [["w..w", ".ww.", "w..w"], ["ww.", ".wn"]], 1, over="mo")
    elif detail == "pebbles":
        scatter(g, seed + 47, [["hn", "nd"], [".hn", "hnd"]], 2, over="m")
    return g


PEAT_PAL = {"m": "db_umber", "d": "db_plum", "o": "db_darkolive", "h": "db_brown", "b": "db_brown",
            "u": "db_plum", "t": "db_tan", "c": "db_cyan", "C": "db_teal", "w": "db_steel", "n": "db_night"}


# ---- fen shallows (walkable ankle-deep water): olive-teal water over silt, reed stubble
def shallows(seed, detail=None):
    g = grid("m")
    blobs(g, seed + 1, "d", 3 + int(h01(seed, 5, 1) * 2), "m")          # darker channels
    blobs(g, seed + 2, "s", 1 + int(h01(seed, 6, 1) * 2), "m")          # silt banks under the surface
    scatter(g, seed + 3, [["hh."], ["hhh"], [".hh"]], 1 + int(h01(seed, 3, 5) * 1.5), over="m")   # lit ripples
    if detail == "stubble":                                           # cut reeds sticking out
        scatter(g, seed + 41, [["g.g", "G.G", "k.k"], [".g.", "gG.", "k.."]], 2, over="msd")
    elif detail == "lily":
        scatter(g, seed + 43, [[".LL.", "LllL", "llld", ".dd."], ["LL.", "Lld", ".d."]], 1, over="msd")
    elif detail == "stone":                                           # a stepping stone breaking the surface
        scatter(g, seed + 45, [[".pp.", "pqqr", ".rr."]], 1, over="msd")
    return g


SHALLOW_PAL = {"m": "db_darkolive", "d": "db_charcoal", "s": "db_olive", "h": "db_teal", "g": "db_moss", "G": "db_bronze",
               "k": "db_darkolive", "L": "db_green", "l": "db_olive", "p": "db_steel", "q": "db_mauve", "r": "db_slate"}


# ---- drowned flagstones (Sunken Galleries, Blighted Ruins): grey-green slabs, moss in joints
RUIN_LAYOUTS = [
    [(0, 0, 8, 8), (8, 0, 8, 8), (0, 8, 8, 8), (8, 8, 8, 8)],
    [(0, 0, 16, 8), (0, 8, 10, 8), (10, 8, 6, 8)],
    [(0, 0, 6, 16), (6, 0, 10, 8), (6, 8, 10, 8)],
    [(0, 0, 10, 8), (10, 0, 6, 8), (0, 8, 6, 8), (6, 8, 10, 8)],
    [(0, 0, 8, 16), (8, 0, 8, 16)],
]


RUIN_EDGE = [(0, 3.5), (0, 11.5), (5.5, 0), (12.5, 0)]


def ruin_floor(seed, layout, detail=None):
    """Drowned flagstones (Art Pass 3.1, D-090): big irregular slabs whose edge seeds are shared
    by the family (no 8 px grid any more), joints one step darker with moss creeping out, damp
    green stains and standing water in the low corners. `layout` (kept for the call sites) sets
    how many slabs share the tile."""
    pts, own, gap = voronoi(seed, RUIN_EDGE, 1 + layout % 3, 5.0, 11.0)
    g = grid("m")
    for y in range(N):
        for x in range(N):
            stone_cell(g, pts, own, gap, x, y, ("j", "h", "d", "m"), joint=0.95)
    for y in range(N):
        for x in range(N):
            if g[y][x] == "j" and fbm(x, y, seed, 505) > 0.56:
                g[y][x] = "g"                                         # moss in the joints
            elif g[y][x] in "md" and fbm(x, y, seed, 515) > 0.74:
                g[y][x] = "o"                                         # damp green stain on the slab
    if detail == "puddle":
        scatter(g, seed + 41, [[".www.", "wbwww", ".www."], ["www", "wbw"]], 1, over="mdo")
    elif detail == "crack":
        x, y = 3 + int(h01(1, 2, seed) * 6), 3 + int(h01(2, 2, seed) * 5)
        for k in range(6):
            if 1 <= x < N - 1 and 1 <= y < N - 1 and g[y][x] in "mdo":
                g[y][x] = "k"
                if g[y + 1][x] in "mdo":
                    g[y + 1][x] = "h"
            x += 1
            y += 1 if h01(k, 5, seed) < 0.5 else 0
    elif detail == "shell":
        scatter(g, seed + 45, [["pP", "Pr"], [".p.", "pPr"]], 1, over="mdo")
    return g


RUIN_PAL = {"m": "db_stone", "h": "db_slate", "d": "db_charcoal", "j": "db_charcoal", "g": "db_darkolive",
            "o": "db_darkolive", "w": "db_navy", "b": "db_teal", "k": "db_night", "p": "db_peach", "P": "db_tan", "r": "db_brown"}


def patch(g, seed, k, cx, cy, rx, ry, body, hi=None, lo=None, over=None):
    """An irregular soft patch (3.1.1): an ellipse with a hashed, wobbling edge, kept inside the
    tile margin (no seams). Optional top-left lip `hi` and bottom-right lip `lo` give it depth."""
    for y in range(1, N - 1):
        for x in range(1, N - 1):
            dx, dy = (x + 0.5 - cx) / rx, (y + 0.5 - cy) / ry
            wob = 0.82 + 0.36 * h01(int(math.atan2(dy, dx) * 3) + 7, k, seed)
            d = math.hypot(dx, dy) / wob
            if d > 1.0 or (over is not None and g[y][x] not in over):
                continue
            ch = body
            if d > 0.62 and hi and dx + dy < -0.35:
                ch = hi
            elif d > 0.62 and lo and dx + dy > 0.45:
                ch = lo
            g[y][x] = ch


# ---- blighted ground (Blighted Ruins, the Sanctum's outskirts): plum earth, sickly veins
VEINS = [["v...", ".vv.", "...v"], ["vv..", "..vv"], [".v", "v.", ".v"], ["v..v", ".vv."]]


def blight(seed, detail=None):
    """Update 3.1.1: less purple, less repeat. The dark plum earth stays (it keeps the grey hunt
    paths apart) but loses the purple veins and pink: some tiles carry one soft patch of grey
    decayed earth, umber mud or dark moss (shaded lower-right), others broken stone or dead
    stalks from the ruins; veins are rare and a dull mauve."""
    g = grid("m")
    for y in range(N):
        for x in range(N):
            if h01(x, y, seed + 7) > 0.975:
                g[y][x] = "d"                                         # grit
            elif seed != 3 and h01(x, y, seed + 5) > 0.997:
                g[y][x] = "l"                                         # a sickly speck (rare; never on
                                                                      # the plain tile, it would grid)
    kinds = [("b", None, "d"), ("u", None, "d"), ("o", None, "d")]
    # the plain tile (the one laid most) stays calm; the variants carry the patches
    for k in range(1 if seed != 3 and h01(seed, 11, 2) < 0.5 else 0):
        body, hi, lo = kinds[int(h01(k, 12, seed) * 3) % 3]
        patch(g, seed, k, 4 + h01(k, 13, seed) * 8, 4 + h01(k, 14, seed) * 8,
              3.0 + h01(k, 15, seed) * 3.0, 2.2 + h01(k, 16, seed) * 2.0, body, hi, lo, over="md")
    if h01(seed, 7, 3) < 0.4:
        scatter(g, seed + 3, VEINS[1:3], 1, over="m")
    if detail == "boil":                                              # a blister of corrupted slime
        scatter(g, seed + 41, [[".pp.", "pPPp", "pPPq", ".qq."]], 1, over="mdbuo")
    elif detail == "roots":                                           # dead roots, grey and brittle
        scatter(g, seed + 43, [["s.....", "tsss..", "..ttss", "....tt"]], 1, over="mdbuo")
    elif detail == "spores":
        scatter(g, seed + 45, [["l.l", ".L.", "l.l"], ["L.", ".l"]], 2, over="mdbo")
    elif detail == "rubble":                                          # decayed abbey stone
        scatter(g, seed + 47, [[".st", "stt"], ["st.", ".t."], ["s.", "tt"]], 2, over="mdbu")
    elif detail == "stalks":                                          # corrupted dead reeds
        scatter(g, seed + 49, [["s.s", "t.t", ".t."], ["s.", "t.", "tt"]], 2, over="mdbuo")
    return g


BLIGHT_PAL = {"m": "db_plum", "d": "db_night", "v": "db_mauve", "l": "db_lime", "L": "db_green",
              "p": "db_pink", "P": "db_purple", "q": "db_indigo", "s": "db_mauve", "t": "db_stone",
              "b": "db_charcoal", "u": "db_umber", "o": "db_darkolive"}


# ---- sanctum flagstones (the Matriarch's Sanctum): black-green slabs, glowing root veins
def sanctum_floor(seed, layout, detail=None):
    g = ruin_floor(seed, layout)
    for y in range(N):
        for x in range(N):
            if g[y][x] == "g":                                        # pearl-lit roots in a few joints
                r = h01(x, y, seed + 3)                                # (Art Pass 3.1: an accent, not a texture)
                g[y][x] = "v" if r < 0.16 else ("c" if r < 0.19 else "j")     # 3.1.1: calmer
            elif g[y][x] == "o":
                g[y][x] = "m"
    if detail == "pearl":                                             # a fallen pearl-glass shard
        scatter(g, seed + 41, [[".c.", "cwC", ".C."]], 1, over="md")
    elif detail == "spawn":
        scatter(g, seed + 43, [[".ss.", "sksk", "sksk", ".ss."]], 1, over="md")
    elif detail == "crack":
        x, y = 3 + int(h01(1, 2, seed) * 6), 3 + int(h01(2, 2, seed) * 5)
        for k in range(6):
            if 1 <= x < N - 1 and 1 <= y < N - 1 and g[y][x] in "md":
                g[y][x] = "j"
                if g[y + 1][x] in "md":
                    g[y + 1][x] = "c"                                 # light leaking from below
            x += 1
            y += 1 if h01(k, 5, seed) < 0.5 else 0
    return g


SANCTUM_PAL = {"m": "db_charcoal", "h": "db_stone", "d": "db_night", "j": "db_night", "v": "db_teal", "c": "db_cyan",
               "w": "db_white", "C": "db_teal", "s": "db_steel", "k": "db_night"}


# ---- toxic pool (unwalkable): oily green murk with scum and pale bubbles
def toxic(seed, detail=None):
    g = grid("m")
    blobs(g, seed + 1, "d", 2 + int(h01(seed, 5, 1) * 2), "m", LENSES)
    scatter(g, seed + 3, [["hh."], ["hhh"], [".hh"]], 1 + int(h01(seed, 3, 5) * 2), over="m")
    if detail == "scum":
        scatter(g, seed + 41, [[".ll..", "lllll", "..ll."], ["ll.", "lll"]], 2, over="md")
    elif detail == "bones":
        scatter(g, seed + 43, [["w..", ".ww", "..k"]], 1, over="md")
    return g


TOXIC_PAL = {"m": "db_darkolive", "d": "db_charcoal", "h": "db_lime", "l": "db_green", "w": "db_steel", "k": "db_night"}


# =============================================================================== walls
def recol(g, mapping):
    return [[mapping.get(c, c) for c in r] for r in g]


def roots_over(g, seed, ch="r", lit="R", count=2, top=3, bottom=14):
    """Roots hanging down a wall front (thin, lit on the left)."""
    for i in range(count):
        x = 2 + int(h01(i, 3, seed) * 12)
        y0 = top + int(h01(i, 4, seed) * 3)
        y1 = min(bottom, y0 + 4 + int(h01(i, 5, seed) * 6))
        for y in range(y0, y1):
            if 0 <= x < N:
                g[y][x] = lit if y < y0 + 2 else ch
            if h01(y, i, seed) < 0.25:
                x += 1 if h01(y, i + 3, seed) < 0.5 else -1
                x = min(N - 2, max(1, x))
    return g


# the rock mass reads darker than the floor beside it, so walls never blur into the ground
PEATTOP_PAL = {"h": "db_umber", "m": "db_plum", "d": "db_night", "k": "db_night", "r": "db_umber", "R": "db_brown"}
PEATFACE_PAL = {"h": "db_umber", "m": "db_plum", "d": "db_night", "k": "db_black", "n": "db_black",
                "g": "db_darkolive", "G": "db_olive", "r": "db_bronze", "R": "db_tan"}
RUINTOP_PAL = {"b": "db_charcoal", "h": "db_stone", "p": "db_night", "n": "db_night", "g": "db_darkolive", "k": "db_black"}
RUINFACE_PAL = {"l": "db_mauve", "h": "db_stone", "b": "db_charcoal", "p": "db_night", "n": "db_night",
                "g": "db_olive", "k": "db_night", "G": "db_moss", "r": "db_darkolive", "R": "db_olive"}
SANCTOP_PAL = {"h": "db_charcoal", "m": "db_night", "d": "db_night", "k": "db_black", "v": "db_teal", "c": "db_cyan"}   # sweep 2026-11-06: night basalt with lit lips (pure black read as a hole)
SANCFACE_PAL = {"h": "db_stone", "m": "db_charcoal", "d": "db_night", "k": "db_black", "n": "db_black",
                "g": "db_darkolive", "G": "db_teal", "v": "db_teal", "c": "db_cyan", "r": "db_darkolive", "R": "db_olive"}


PEAT_TOP_EDGE = [(0, 4.5), (0, 11.5), (4.5, 0), (11.5, 0)]


def peat_top(seed):
    """Peat, roots and packed soil seen from above (Update 3.1.1): no stones and no joint lines.
    Fibrous plum peat with clods of every size (lit on the top-left, sunk on the bottom-right,
    one tile's never like another's), damp hollows and roots crossing over the mass."""
    g = grid("d")
    for y in range(N):
        for x in range(N):
            if h01(x, y, seed + 9) < 0.15:
                g[y][x] = "m"                                         # dark fibrous soil
    n = 3 + int(h01(seed, 21, 4) * 2)
    for k in range(n):
        patch(g, seed, k, 3 + h01(k, 22, seed) * 10, 3 + h01(k, 23, seed) * 10,
              2.4 + h01(k, 24, seed) * 3.0, 1.8 + h01(k, 25, seed) * 2.2, "m", "h", "k", over="mdh")
    for k in range(int(h01(seed, 26, 1) * 2)):
        patch(g, seed + 99, k, 3 + h01(k, 27, seed) * 10, 3 + h01(k, 28, seed) * 10, 1.4, 1.0, "k", over="md")
    scatter(g, seed + 11, [["R...", ".rr.", "...r"], [".Rr", "r..", ".r."], ["Rr..", "..rr"]], 2, over="hmdk")
    return g


def peat_face(seed, roots=2):
    g = cave_face(seed)
    for y in range(3, 14):                                            # moss on the lower strata
        for x in range(N):
            if g[y][x] in "hm" and fbm(x, y, seed, 616) > 0.7 and y >= 8:
                g[y][x] = "g" if h01(x, y, seed) < 0.6 else "G"
    return roots_over(g, seed, count=roots)


RUIN_TOP_EDGE = [(0, 3.5), (0, 10.5), (6.5, 0), (12.5, 0)]


def ruin_top(seed, moss=False):
    """Abbey wall seen from above (Art Pass 3.1): irregular capstones two values darker than the
    flagstones, so wall and floor read apart at a glance (audit A4/A9)."""
    pts, own, gap = voronoi(seed, RUIN_TOP_EDGE, 2, 5.0, 11.0)
    g = grid("b")
    for y in range(N):
        for x in range(N):
            stone_cell(g, pts, own, gap, x, y, ("n", "h", "p", "b"), joint=1.0)
    if moss:
        for y in range(N):
            for x in range(N):
                if g[y][x] == "n" and fbm(x, y, seed, 909) > 0.62:
                    g[y][x] = "g"
    return g


def ruin_face(seed, detail=None):
    g = dungeon_face(seed, "moss")
    if detail == "drip":                                              # a green streak where water runs
        x = 3 + int(h01(5, 5, seed) * 10)
        for y in range(3, 14):
            if g[y][x] != "n":
                g[y][x] = "G" if y < 6 else "g"
    elif detail == "roots":
        roots_over(g, seed, count=2)
    return g


def sanctum_top(seed):
    """Update 3.1.1: the rock mass reads as solid and darker than the floor (black with night
    lips); the pearl light stays on the wall fronts and the floor, not on top of the rock."""
    return cave_top(seed)


def sanctum_face(seed, glow=True):
    g = cave_face(seed)
    if glow:
        x = 3 + int(h01(7, 7, seed) * 10)
        for y in range(3, 14):                                        # a glowing vein down the rock
            g[y][x] = "c" if y % 4 == 1 else "v"
            if h01(y, 7, seed) < 0.3:
                x = min(N - 2, max(1, x + (1 if h01(y, 8, seed) < 0.5 else -1)))
    return roots_over(g, seed + 3, count=1)


# =============================================================================== decor (32x32)
def blank(n=32):
    return [["."] * n for _ in range(n)]


def canopy(g, blobs_, seed, keys="HMLD", droop=0):
    hi, mid, lo, dk = keys
    n = len(g)
    for y in range(n):
        for x in range(n):
            best = None
            for (cx, cy, r) in blobs_:
                d = math.hypot(x - cx, (y - cy) * 1.15)
                if d <= r:
                    s = (-(x - cx) - (y - cy)) / (r * 1.414)
                    v = 1.0 - d / r * 0.5 + s * 0.5
                    if best is None or v > best:
                        best = v
            if best is None:
                continue
            v = best + (h01(x, y, seed) - 0.5) * 0.14
            g[y][x] = hi if v > 1.04 else mid if v > 0.74 else lo if v > 0.5 else dk
    if droop:                                                         # strands of hanging moss
        for i in range(droop):
            x = 6 + int(h01(i, 9, seed) * 20)
            ys = [y for y in range(n) if g[y][x] != "."]
            if not ys:
                continue
            y0 = max(ys)
            for y in range(y0 + 1, min(n - 3, y0 + 3 + int(h01(i, 10, seed) * 4))):
                g[y][x] = "S" if y < y0 + 3 else "s"


def twisted_tree(seed):
    """A mangrove of the fen: a crooked trunk on arching prop roots, a low dark canopy with
    hanging moss. Its roots stand on the tile; the crown overhangs the neighbours."""
    g = blank()
    for (x0, x1) in ((9, 14), (22, 17), (12, 15), (20, 17)):          # prop roots, arching into the mud
        steps = abs(x1 - x0)
        for k in range(steps + 1):
            x = x0 + (k if x1 > x0 else -k)
            y = 30 - int(round(math.sin(k / max(1, steps) * math.pi) * 3)) - (k * 4 // max(1, steps))
            for yy in range(y, 31):
                if yy == y:
                    g[yy][x] = "t" if x < 16 else "b"
                elif yy == y + 1:
                    g[yy][x] = "b" if x < 16 else "u"
    for i, y in enumerate(range(13, 27)):                              # the crooked trunk
        x = 15 + int(round(math.sin(i * 0.45) * 1.5))
        g[y][x] = "t"; g[y][x + 1] = "b"; g[y][x + 2] = "u"
    for (x0, y0, dx, n) in ((15, 15, -1, 6), (18, 14, 1, 6), (16, 12, -1, 4)):
        x, y = x0, y0
        for k in range(n):
            g[y][x] = "b" if k % 2 else "t"
            x += dx
            y -= 1 if k % 2 == 0 else 0
    canopy(g, [(9, 9, 6), (16, 6, 7), (23, 9, 6), (13, 12, 5), (20, 12, 5)], seed, droop=5)
    return g


TREE_PAL = {"H": "db_moss", "M": "db_olive", "L": "db_darkolive", "D": "db_charcoal", "S": "db_moss", "s": "db_olive",
            "t": "db_brown", "b": "db_umber", "u": "db_plum"}


def giant_root(seed):
    """A root as thick as a man arching out of the ground and back in: blocks the tile."""
    g = blank()
    for x in range(3, 29):
        t = (x - 3) / 25.0
        cy = 29 - math.sin(t * math.pi) * 12
        th = 3.2 + math.sin(t * math.pi) * 1.8
        for y in range(32):
            d = (y - cy) / th
            if -1.0 <= d <= 1.0:
                v = -d * 0.8 + (h01(x, y, seed) - 0.5) * 0.3
                g[y][x] = "H" if v > 0.45 else "M" if v > -0.2 else "L" if v > -0.7 else "D"
    for i in range(5):                                                # bark grooves along the arch
        x = 6 + i * 5
        for y in range(32):
            if g[y][x] in "MH" and h01(x, y, seed + i) < 0.6:
                g[y][x] = "L"
    for (x, y) in ((11, 19), (19, 18), (24, 22)):                     # moss pads on top
        for dx in range(-1, 2):
            if g[y][x + dx] != ".":
                g[y][x + dx] = "g"
        if g[y - 1][x] != ".":
            g[y - 1][x] = "G"
    return g


ROOT_PAL = {"H": "db_tan", "M": "db_brown", "L": "db_umber", "D": "db_plum", "g": "db_olive", "G": "db_moss"}


def fungus_cluster(seed):
    """Bog fungus the Matriarch spreads: glowing caps on pale stalks."""
    g = blank()
    for (cx, cy, r, glow) in ((11, 24, 4, False), (19, 21, 5, True), (15, 27, 3, True), (23, 26, 3, False)):
        for y in range(cy + 1, min(31, cy + 6)):
            g[y][cx] = "w"; g[y][cx + 1] = "s"
        for y in range(cy - r, cy + 1):
            for x in range(cx - r, cx + r + 2):
                if ((x - cx - 0.5) / (r + 0.5)) ** 2 + ((y - cy) / r) ** 2 <= 1.0 and 0 <= y < 32 and 0 <= x < 32:
                    edge = ((x - cx - 0.5) / (r + 0.5)) ** 2 + ((y - cy) / r) ** 2 > 0.55
                    g[y][x] = ("C" if glow else "P") if y < cy - r // 2 and x < cx else (("c" if glow else "p") if not edge else ("v" if glow else "q"))
        g[cy][cx - r + 1] = "q"
        for (dx, dy) in ((-1, -2), (2, -1)):
            if 0 <= cy + dy < 32:
                g[cy + dy][cx + dx] = "L" if glow else "w"
    return g


FUNGUS_PAL = {"w": "db_peach", "s": "db_tan", "C": "db_cyan", "c": "db_teal", "v": "db_charcoal",
              "P": "db_pink", "p": "db_purple", "q": "db_plum", "L": "db_lime"}


def spawn_clutch(seed):
    """A clutch of the Matriarch's spawn: dark eggs in pale jelly, on the ground."""
    g = blank()
    for y in range(32):
        for x in range(32):
            d = math.hypot((x - 16) / 9.0, (y - 26) / 4.6)
            if d <= 1.0:
                g[y][x] = "j" if d < 0.75 else "J"
    for i in range(16):
        x = 9 + int(h01(i, 1, seed) * 14)
        y = 23 + int(h01(i, 2, seed) * 6)
        if g[y][x] != "." and g[y][x + 1] != ".":
            g[y][x] = "e"; g[y][x + 1] = "E"
            if g[y - 1][x] != ".":
                g[y - 1][x] = "w"                                     # a lit point on each egg
    return g


SPAWN_PAL = {"j": "db_steel", "J": "db_mauve", "e": "db_charcoal", "E": "db_night", "w": "db_ice"}


def broken_pillar(seed):
    """What is left of a column of the drowned abbey: a mossy stump with a fallen drum."""
    g = blank()
    for y in range(14, 31):
        for x in range(12, 21):
            g[y][x] = "H" if x == 12 else "D" if x == 20 else ("M" if x < 17 else "L")
    for x in range(11, 22):                                           # the broken top, jagged
        top = 13 + int(h01(x, 1, seed) * 3)
        for y in range(top, 15):
            g[y][x] = "H" if y == top else "M"
    for x in range(10, 23):                                           # base plinth
        g[30][x] = "D"; g[29][x] = "L" if x > 11 else "H"
    for y in range(14, 30):                                           # flutes
        g[y][14] = "L"; g[y][18] = "D"
    for y in range(18, 30):                                           # moss climbing the shaded side
        if fbm(17, y, seed, 3) > 0.45:
            g[y][19] = "g"; g[y][20] = "G"
    for (x, y) in ((23, 27), (24, 27), (25, 28), (23, 28), (24, 28), (26, 28), (24, 29), (25, 29)):
        g[y][x] = "M" if y == 27 else "L"                             # the fallen drum beside it
    return g


PILLAR_PAL = {"H": "db_steel", "M": "db_mauve", "L": "db_stone", "D": "db_charcoal", "g": "db_olive", "G": "db_moss"}


def stilt_lamp(seed):
    """A swamp warden's stilt lantern: a pole on the boardwalk with a hanging green lamp."""
    g = blank()
    for y in range(8, 31):
        g[y][15] = "t"; g[y][16] = "b"
    for x in range(15, 21):
        g[8][x] = "t"; g[9][x] = "u"
    g[10][20] = "u"; g[11][20] = "u"
    for y in range(12, 17):
        for x in range(18, 23):
            g[y][x] = "G" if (x in (18, 22) or y in (12, 16)) else ("l" if x < 21 and y < 15 else "L")
    g[30][14] = "b"; g[30][17] = "u"
    return g


LAMP_PAL = {"t": "db_brown", "b": "db_umber", "u": "db_plum", "G": "db_charcoal", "l": "db_lime", "L": "db_green"}


DECOR = [
    ("twisted_tree", TREE_PAL, twisted_tree, "Twisted mangrove of the fen: crooked trunk on arching prop roots, low dark crown with hanging moss."),
    ("twisted_tree_2", TREE_PAL, lambda s: twisted_tree(s + 101), "Twisted mangrove (second shape)."),
    ("giant_root", ROOT_PAL, giant_root, "A giant root arching out of the ground: bark lit top-left, moss pads on top."),
    ("fungus_cluster", FUNGUS_PAL, fungus_cluster, "Bog fungus cluster: glowing teal caps and plum caps on pale stalks (the Matriarch's crown fungus)."),
    ("spawn_clutch", SPAWN_PAL, spawn_clutch, "A clutch of the Matriarch's spawn: dark eggs in pale jelly."),
    ("broken_pillar", PILLAR_PAL, broken_pillar, "Broken column of the drowned abbey, moss on its shaded side, a fallen drum beside it."),
    ("stilt_lamp", LAMP_PAL, stilt_lamp, "Swamp warden's stilt lantern: wooden pole with a hanging green lamp."),
]


# =============================================================================== build
def build():
    out = []
    out += family("marsh_grass", [marsh_grass(3), marsh_grass(17), marsh_grass(29), marsh_grass(41), marsh_grass(53),
                                  marsh_grass(67, "cotton"), marsh_grass(79, "cattail"), marsh_grass(83, "spawn")],
                  MARSH_PAL, "Marsh grass: soggy olive ground with sedge tufts lit top-left, wet hollows with a teal sheen.")
    out += family("peat_floor", [peat_floor(3), peat_floor(17), peat_floor(29), peat_floor(41), peat_floor(53, "pebbles"),
                                 peat_floor(67, "root"), peat_floor(79, "glowcap"), peat_floor(83, "bones")],
                  PEAT_PAL, "Peat floor: fibrous umber peat, plum hollows with a damp olive sheen, bronze root fibres.")
    out += family("shallows", [shallows(3), shallows(17), shallows(29), shallows(41), shallows(53, "stubble"),
                               shallows(67), shallows(79, "lily"), shallows(83, "stone")],
                  SHALLOW_PAL, "Fen shallows (walkable): teal water over olive channels and moss silt, cyan ripples lit top-left.")
    out += family("ruin_floor", [ruin_floor(3, 0), ruin_floor(17, 1), ruin_floor(29, 2), ruin_floor(41, 3), ruin_floor(53, 4),
                                 ruin_floor(67, 0, "puddle"), ruin_floor(79, 3, "crack"), ruin_floor(83, 1, "shell")],
                  RUIN_PAL, "Drowned flagstones: grey slabs lit top-left, moss creeping out of the joints, damp green stains.")
    out += family("blight_ground", [blight(3), blight(17, "rubble"), blight(29), blight(41, "stalks"), blight(53),
                                    blight(67, "boil"), blight(79, "roots"), blight(83, "spores")],
                  BLIGHT_PAL, "Blighted ground (3.1.1): dark plum earth with soft patches of grey decayed earth, umber "
                  "mud and dark moss, rare dull veins, broken stone, dead stalks and sickly lime specks.")
    out += family("sanctum_floor", [sanctum_floor(3, 0), sanctum_floor(17, 1), sanctum_floor(29, 2), sanctum_floor(41, 3),
                                    sanctum_floor(53, 4), sanctum_floor(67, 0, "pearl"), sanctum_floor(79, 3, "crack"),
                                    sanctum_floor(83, 1, "spawn")],
                  SANCTUM_PAL, "Sanctum flagstones: black-green slabs, teal pearl light in a few joints (3.1.1: calmer).")
    out += family("toxic_pool", [toxic(3), toxic(17), toxic(29, "scum"), toxic(41), toxic(53), toxic(67, "scum"),
                                 toxic(79), toxic(83, "bones")],
                  TOXIC_PAL, "Toxic pool: oily dark-olive murk, charcoal depths, lime glints and green scum (bubbles: murk_anim).")
    # walls: top + face, three variants each
    out += family("peat_wall", [recol(peat_top(s), {}) for s in (3, 17, 29)], PEATTOP_PAL,
                  "Peat wall seen from above (3.1.1): soft peat hummocks, damp hollows and roots, no stones.")
    out += family("peat_wall_face", [peat_face(3, 0), peat_face(17, 0), peat_face(29, 0)], PEATFACE_PAL,
                  "Peat wall front: lit peat lip, fibrous strata, moss low down, bronze roots hanging.")
    out += family("ruin_wall", [ruin_top(3), ruin_top(17), ruin_top(29)], RUINTOP_PAL,
                  "Drowned abbey wall from above: irregular capstones darker than the floor, moss in the joints.")
    out += family("ruin_wall_face", [ruin_face(3), ruin_face(17, "drip"), ruin_face(29, "roots")], RUINFACE_PAL,
                  "Drowned abbey wall front: mossy brick courses, a green drip streak, roots.")
    out += family("sanctum_wall", [sanctum_top(3), sanctum_top(17), sanctum_top(29)], SANCTOP_PAL,
                  "Sanctum basalt from above: solid black rock with night lips, darker than the floor (3.1.1).")
    out += family("sanctum_wall_face", [sanctum_face(3), sanctum_face(17), sanctum_face(29, False)], SANCFACE_PAL,
                  "Sanctum basalt front: wet black strata with a glowing teal vein and a hanging root.")
    for sid, pal, fn, notes in DECOR:
        d = tile(sid, fn(7), pal, notes, cat="objects")
        d["outline"] = "auto"
        out.append(d)
    return out


def main():
    items = build()
    for d in items:
        path = os.path.join(SRC, d["category"], d["id"] + ".sprite.json")
        with open(path, "w", encoding="utf-8", newline="\n") as fh:
            json.dump(d, fh, indent=2)
            fh.write("\n")
    print("wrote %d swamp sprites" % len(items))


if __name__ == "__main__":
    main()
