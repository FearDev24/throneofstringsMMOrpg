"""Orc Fortress grounds and wall tops, Art Pass 3.1 (D-090): one material per sector instead
of the single bright brick floor of Update 2.0 (audit A3/A4).

    PYTHONUTF8=1 python tools/art/fort_ground_art.py
    PYTHONUTF8=1 python tools/art/tile_sheet.py out.png fort_floor fort_planks fort_stone fort_ritual fort_wall
    godot --headless --path . --script res://tools/sprite_forge.gd -- all

Families (8 variants each, picked by the client's cell hash; the wall top has 3):
  fort_floor  (6)  war yard, entrance and corridors: trodden red-brown earth, a few big worn
                   flagstones sunk in it (in some variants only, so they fall irregularly)
  fort_planks ({)  barracks: dark boards, staggered end joints, straw and spilt earth
  fort_stone  (})  gallery, guard hall, shortcut room: worked stone in staggered courses
  fort_ritual (|)  ritual chambers: rough dark stone, a dim blood rune, stains
  fort_wall   (7)  wall top: irregular capstones, darker than every floor

Rules (STRINGS_ART_DIRECTION_GUIDE.md, docs/TILE_KIT.md):
- DawnBringer-32 only, 16x16, no outline, light from the top-left (lit top/left lips, dark
  bottom/right), clustered tones, no dithering, 4-7 colours per tile.
- No visible 16 px grid: earth is the edge-pinned noise of ground_art.py (seamless between
  variants); boards and stone courses run across the tile edges (end joints only inside a
  tile); rough stones are Voronoi cells whose edge seeds are shared by the family. Joints are
  ONE value step darker than the stone (low contrast).
- Value per layer: floors are mid-dark (L 56-100) so the moss-green, steel and bone of the orcs
  read on them; wall tops are darker still (L 34-69).
"""
import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from ground_art import N, h01, grid, fbm, lattice, scatter, wrap_d, family  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
TILES = os.path.join(ROOT, "art_src", "tiles")


# ------------------------------------------------------------------ helpers
def earth(seed, E, base="e", hollow="u", clod="c", grit="u"):
    """Packed earth: calm base, darker hollows as clustered blobs, a few lit clods; seamless."""
    g = grid(base)
    for y in range(N):
        for x in range(N):
            n = lattice(x, y, seed, E, 4)                      # one smooth octave: round patches
            r = h01(x, y, seed + 5)
            if n < 0.2:
                g[y][x] = hollow                                # damp, darker earth (low contrast)
            elif n > 0.78:
                g[y][x] = clod                                  # dry, lighter trodden patch
            elif r > 0.985:
                g[y][x] = grit
    return g


def voronoi(seed, edge, interior, lo=4.5, hi=11.5):
    """Cell owners on a 16x16 torus. Edge seeds are shared by the family (stones that cross the
    tile edge line up between variants); interior seeds stay away from the edges."""
    pts = list(edge)
    for i in range(interior):
        pts.append((lo + h01(i, 1, seed) * (hi - lo), lo + h01(i, 2, seed) * (hi - lo)))
    own = [[0] * N for _ in range(N)]
    gap = [[9.0] * N for _ in range(N)]
    for y in range(N):
        for x in range(N):
            ds = sorted((wrap_d(x + 0.5, y + 0.5, px, py)[0], i) for i, (px, py) in enumerate(pts))
            own[y][x] = ds[0][1]
            gap[y][x] = ds[1][0] - ds[0][0]
    return pts, own, gap


def stone_cell(g, pts, own, gap, x, y, letters, joint=0.85):
    """One stone pixel: joint, lit top-left lip, shaded bottom-right lip or body."""
    j, hi, lo, body = letters
    if gap[y][x] < joint:
        g[y][x] = j
        return
    _, dx, dy = wrap_d(x + 0.5, y + 0.5, *pts[own[y][x]])
    lit = (-dx - dy) / 5.0
    if gap[y][x] < 1.8:
        g[y][x] = hi if lit > 0.4 else (lo if lit < -0.3 else body)
    else:
        g[y][x] = body


def save_family(tid, gens, pal, notes):
    for d in family(tid, gens, pal, notes):
        d["notes"] = d["notes"].replace("(tools/art/ground_art.py)", "(tools/art/fort_ground_art.py)")
        with open(os.path.join(TILES, d["id"] + ".sprite.json"), "w", encoding="utf-8", newline="\n") as fh:
            json.dump(d, fh, indent=2)
            fh.write("\n")


# ------------------------------------------------------------------ war yard: trodden earth, a few big worn flagstones
def slab_mask(w, h, seed):
    """An irregular flagstone outline: a rectangle with rounded corners and chipped edges."""
    m = [[True] * w for _ in range(h)]
    for (cx, cy) in ((0, 0), (w - 1, 0), (0, h - 1), (w - 1, h - 1)):
        m[cy][cx] = False
    for k in range(3):
        side = int(h01(k, 1, seed) * 4)
        t = h01(k, 2, seed)
        if side == 0:
            m[0][1 + int(t * (w - 2))] = False
        elif side == 1:
            m[h - 1][1 + int(t * (w - 2))] = False
        elif side == 2:
            m[1 + int(t * (h - 2))][0] = False
        else:
            m[1 + int(t * (h - 2))][w - 1] = False
    return m


def flagstone(g, x0, y0, w, h, seed):
    """A big worn slab sunk into the earth: lit top/left lip, dark bottom/right lip, a dark
    joint where it meets the earth below, a smoother worn patch in the middle."""
    m = slab_mask(w, h, seed)
    for y in range(h):
        for x in range(w):
            if not m[y][x]:
                continue
            up = y == 0 or not m[y - 1][x]
            left = x == 0 or not m[y][x - 1]
            down = y == h - 1 or not m[y + 1][x]
            right = x == w - 1 or not m[y][x + 1]
            ch = "d" if (down or right) else ("h" if (up or left) else "s")
            g[y0 + y][x0 + x] = ch
            if down and y0 + y + 1 < N - 1 and g[y0 + y + 1][x0 + x] in "euc":
                g[y0 + y + 1][x0 + x] = "j"
    for y in range(2, h - 2):
        for x in range(2, w - 2):
            if m[y][x] and fbm(x0 + x, y0 + y, seed, 615) > 0.5:
                g[y0 + y][x0 + x] = "w"


def yard(seed, stones=0, detail=None):
    """Trodden red-brown earth. Some variants carry one or two big worn flagstones of
    different sizes, so stones show up irregularly across the yard, not one per tile."""
    g = earth(seed, 611)
    placed = []
    for k in range(60):
        if len(placed) >= stones:
            break
        w = 8 + int(h01(k, 1, seed) * 5)
        h = 5 + int(h01(k, 4, seed) * 4)
        x0 = 1 + int(h01(k, 2, seed) * (N - 2 - w))
        y0 = 1 + int(h01(k, 3, seed) * (N - 2 - h))
        if any(not (x0 + w + 1 < a or a + bw + 1 < x0 or y0 + h + 1 < c or c + bh + 1 < y0) for a, c, bw, bh in placed):
            continue
        placed.append((x0, y0, w, h))
        flagstone(g, x0, y0, w, h, seed + k)
    if detail == "ruts":                 # a boot-worn rut
        y = 5 + int(h01(1, 1, seed) * 6)
        for x in range(1, N - 1):
            if g[y][x] in "euc":
                g[y][x] = "u"
                if g[y + 1][x] in "euc" and h01(x, 2, seed) < 0.6:
                    g[y + 1][x] = "c"
    elif detail == "prints":             # orc boot prints
        scatter(g, seed + 41, [["u.", ".u"], [".u", "u."]], 3, over="euc")
    elif detail == "pebbles":
        scatter(g, seed + 43, [["h", "d"], ["hd"]], 2, over="euc")
    elif detail == "stain":              # dried blood soaked into the earth
        scatter(g, seed + 49, [[".r.", "rrr"], ["rr", ".r"]], 1, over="euc")
    return g


YARD_PAL = {"e": "db_brown", "u": "db_umber", "c": "db_bronze", "h": "db_slate", "s": "db_stone",
            "d": "db_charcoal", "w": "db_slate", "j": "db_charcoal", "r": "db_crimson"}


# ------------------------------------------------------------------ barracks: boards and straw
BOARD_ROWS = [(0, 4), (5, 9), (10, 15)]      # 5-6 px boards, horizontal, across every tile


def planks(seed, detail=None):
    g = grid("m")
    for bi, (y0, y1) in enumerate(BOARD_ROWS):
        # an end joint inside the tile, never at x = 0: boards run on into the next tile
        cuts = [3 + int(h01(bi, 1, seed) * 10)] if h01(bi, 4, seed) < 0.7 else []
        for x in range(N):
            for y in range(y0, y1 + 1):
                if x in cuts or y == y1:
                    ch = "j"                                    # end joint / gap under the board
                elif y == y0:
                    ch = "h" if fbm(x, y + bi * 5, seed + 2, 719) > 0.55 else "m"   # lit edge, worn in places
                else:
                    ch = "g" if h01(x // 4, y + bi * 9, seed + 3) < 0.08 else "m"   # sparse grain
                g[y][x] = ch
    if detail == "straw":
        scatter(g, seed + 51, [["ttt."], [".tt", "t.."], ["tt.t"]], 3, over="mhg")
    elif detail == "earth":              # trodden earth spilt over the boards
        for y in range(N):
            for x in range(N):
                if 3 <= x <= 12 and 3 <= y <= 12 and fbm(x, y, seed, 717) > 0.56:
                    g[y][x] = "e" if g[y][x] != "j" else "u"
    elif detail == "knot":
        scatter(g, seed + 53, [["gj", "jg"]], 2, over="m")
    elif detail == "nail":
        scatter(g, seed + 55, [["s"]], 3, over="m")
    return g


PLANK_PAL = {"m": "db_brown", "h": "db_bronze", "g": "db_umber", "j": "db_umber",
             "t": "db_tan", "e": "db_umber", "u": "db_plum", "s": "db_slate"}


# ------------------------------------------------------------------ gallery / guard hall: ashlar
ASHLAR_ROWS = [(0, 5), (6, 10), (11, 15)]


def ashlar(seed, detail=None):
    """Worked stone laid in courses: blocks of uneven length, staggered end joints (never on the
    tile edge, so a block runs on into the next tile), lit top-left lips, joints one step darker."""
    g = grid("m")
    for ri, (y0, y1) in enumerate(ASHLAR_ROWS):
        cuts = sorted({2 + int(h01(ri, 1, seed) * 6)} | ({9 + int(h01(ri, 2, seed) * 5)} if h01(ri, 3, seed) < 0.6 else set()))
        for x in range(N):
            for y in range(y0, y1 + 1):
                if x in cuts or y == y1:
                    ch = "j"
                elif y == y0 or (x - 1) in cuts:
                    ch = "h" if h01(x, y, seed + 2) < 0.85 else "m"
                elif y == y1 - 1 or (x + 1) in cuts:
                    ch = "d"
                else:
                    ch = "m"
                g[y][x] = ch
        if len(cuts) == 2 and h01(ri, 5, seed) < 0.45:     # one block of the course a shade darker
            for x in range(cuts[0] + 2, cuts[1] - 1):
                for y in range(y0 + 1, y1 - 1):
                    if g[y][x] == "m":
                        g[y][x] = "s"
    if detail == "dirt":
        for y in range(1, N - 1):
            for x in range(1, N - 1):
                if g[y][x] == "j" and fbm(x, y, seed, 727) > 0.55:
                    g[y][x] = "e"
    elif detail == "crack":
        x, y = 3 + int(h01(1, 2, seed) * 6), 2 + int(h01(2, 2, seed) * 5)
        for k in range(7):
            if 1 <= x < N - 1 and 1 <= y < N - 2 and g[y][x] in "msd":
                g[y][x] = "k"
                if g[y + 1][x] in "ms":
                    g[y + 1][x] = "h"
            x += 1
            y += 1 if h01(k, 5, seed) < 0.5 else 0
    elif detail == "rubble":
        scatter(g, seed + 61, [["hd"], ["h", "d"]], 2, over="ms")
    return g


STONE_PAL = {"m": "db_stone", "s": "db_charcoal", "h": "db_slate", "d": "db_charcoal", "j": "db_charcoal",
             "k": "db_night", "e": "db_darkolive"}


# ------------------------------------------------------------------ ritual chambers: rough dark stone
STONE_EDGE = [(0, 2.5), (0, 8.5), (0, 13.5), (5.5, 0), (11.5, 0)]


def rough_stone(seed, interior=3, detail=None):
    pts, own, gap = voronoi(seed, STONE_EDGE, interior)
    g = grid("m")
    for y in range(N):
        for x in range(N):
            stone_cell(g, pts, own, gap, x, y, ("j", "h", "d", "m"))
    for i in range(len(STONE_EDGE), len(pts)):
        if h01(i, 9, seed) < 0.2:
            for y in range(N):
                for x in range(N):
                    if own[y][x] == i and g[y][x] == "m":
                        g[y][x] = "s"
    if detail == "crack":
        x, y = 3 + int(h01(1, 2, seed) * 6), 3 + int(h01(2, 2, seed) * 5)
        for k in range(6):
            if 1 <= x < N - 1 and 1 <= y < N - 2 and g[y][x] in "ms":
                g[y][x] = "k"
                if g[y + 1][x] in "ms":
                    g[y + 1][x] = "h"
            x += 1
            y += 1 if h01(k, 5, seed) < 0.5 else 0
    elif detail == "rune":               # a blood rune cut into one stone (legible, 5x5)
        carve_rune(g, 4 + int(h01(1, 7, seed) * 4), 4 + int(h01(2, 7, seed) * 4), RUNES[seed % len(RUNES)])
    elif detail == "stain":
        scatter(g, seed + 65, [[".e.", "eee"], ["ee", ".e"]], 1, over="ms")
    return g


# 3.1.1: dark plum stone with grey lit lips (was green-grey charcoal, the orcs' own tone) so the
# green orcs, the altar and the totems stand off it by hue, while the room stays as dark as
# before. A rune is a crimson glyph with a black cut round it.
RITUAL_PAL = {"m": "db_plum", "s": "db_umber", "h": "db_stone", "d": "db_night", "j": "db_night",
              "k": "db_black", "e": "db_umber", "r": "db_crimson"}

RUNES = [["..r..", ".r.r.", "r...r", ".r.r.", "..r.."],
         ["r...r", ".r.r.", "..r..", "..r..", "..r.."],
         ["rrr..", "r..r.", "rrr..", "r.r..", "r..r."]]


def carve_rune(g, cx, cy, glyph):
    """A crimson glyph cut into the stone: each stroke pixel with a black cut below-right."""
    for dy, row in enumerate(glyph):
        for dx, c in enumerate(row):
            if c == "r":
                x, y = cx + dx, cy + dy
                if 1 <= x < N - 1 and 1 <= y < N - 1:
                    g[y][x] = "r"
                    if g[y + 1][x + 1] not in "r" and y + 1 < N - 1 and x + 1 < N - 1:
                        g[y + 1][x + 1] = "k"
    for dy, row in enumerate(glyph):          # strokes win over their neighbours' cuts
        for dx, c in enumerate(row):
            if c == "r" and 1 <= cx + dx < N - 1 and 1 <= cy + dy < N - 1:
                g[cy + dy][cx + dx] = "r"


# ------------------------------------------------------------------ altar dais: one dressed slab per tile
def dais(seed):
    """The war altar's dais: one dressed slab per tile (its joint runs on the tile edge, so the
    dais reads as a laid platform, unlike the rough floor round it) with a rune cut in the middle."""
    g = grid("m")
    for y in range(N):
        for x in range(N):
            if x == N - 1 or y == N - 1:
                g[y][x] = "j"
            elif x == 0 or y == 0:
                g[y][x] = "h"
            elif x == N - 2 or y == N - 2:
                g[y][x] = "d"
            elif fbm(x, y, seed, 211) > 0.62:
                g[y][x] = "s"
    if seed == 2:                        # one slab in three carries a rune: a focus, not a pattern
        carve_rune(g, 5, 5, RUNES[0])
    return g


DAIS_PAL = {"m": "db_stone", "s": "db_charcoal", "h": "db_slate", "d": "db_plum", "j": "db_night",
            "k": "db_black", "r": "db_crimson"}


# ------------------------------------------------------------------ wall top: irregular capstones
TOP_EDGE = [(0, 3.5), (0, 10.5), (6.5, 0), (12.5, 0)]


def wall_top(seed):
    pts, own, gap = voronoi(seed, TOP_EDGE, 2, 5.0, 11.0)
    g = grid("b")
    for y in range(N):
        for x in range(N):
            stone_cell(g, pts, own, gap, x, y, ("n", "h", "p", "b"), joint=1.0)
    return g


WALLTOP_PAL = {"b": "db_plum", "h": "db_umber", "p": "db_night", "n": "db_night"}


def build():
    save_family("fort_floor", [yard(3), yard(17, 1), yard(29), yard(41, 0, "prints"), yard(53),
                               yard(67, 0, "ruts"), yard(79), yard(83, 0, "stain")], YARD_PAL,
                "Orc fortress war yard: trodden red-brown earth, a few big worn flagstones sunk in it (Art Pass 3.1).")
    save_family("fort_planks", [planks(3), planks(17), planks(29), planks(41, "knot"), planks(53, "nail"),
                                planks(67, "straw"), planks(79, "earth"), planks(83, "straw")], PLANK_PAL,
                "Orc barracks floor: dark boards with staggered end joints, straw and spilt earth (Art Pass 3.1).")
    save_family("fort_stone", [ashlar(3), ashlar(17), ashlar(29), ashlar(41), ashlar(53),
                               ashlar(67, "crack"), ashlar(79, "rubble"), ashlar(83)], STONE_PAL,
                "Orc fortress gallery and guard hall: worked grey stone in staggered courses (Art Pass 3.1).")
    save_family("fort_ritual", [rough_stone(5, 2), rough_stone(19, 2), rough_stone(31, 2), rough_stone(43, 2),
                                rough_stone(55, 2), rough_stone(69, 2, "stain"), rough_stone(81, 2, "crack"),
                                rough_stone(87, 2)], RITUAL_PAL,
                "Orc ritual chambers: dark plum stone with grey lit lips (3.1.1: the orcs, altar and totems "
                "stand off it by hue), stains and a crack as rare details; the runes are on the dais (Art Pass 3.1).")
    save_family("fort_dais", [dais(0), dais(1), dais(2)], DAIS_PAL,
                "Orc war altar dais: one dressed slab per tile with a blood rune, lighter than the "
                "ritual floor so the altar stands on its own platform (Update 3.1.1).")
    for i, s in enumerate((3, 17, 29)):
        sid = "fort_wall" if i == 0 else "fort_wall_v%d" % i
        rows = ["".join(r) for r in wall_top(s)]
        used = set("".join(rows))
        d = {"id": sid, "category": "tiles", "size": 16, "outline": "none",
             "notes": "Orc fortress wall seen from above: irregular dark capstones, darker than every floor (Art Pass 3.1)."
                      + (" Variant %d." % i if i else "") + " (tools/art/fort_ground_art.py)",
             "palette": {".": "transparent", **{k: v for k, v in WALLTOP_PAL.items() if k in used}},
             "frames": [rows]}
        with open(os.path.join(TILES, sid + ".sprite.json"), "w", encoding="utf-8", newline="\n") as fh:
            json.dump(d, fh, indent=2)
            fh.write("\n")


if __name__ == "__main__":
    build()
    print("fortress grounds written")
