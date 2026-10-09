"""Chapter I art (docs/CHAPTER_1.md), original pixel art in the project palette:

  art_src/objects/great_portal.sprite.json   the Great Portal of Hollowmere, 112x112 (7x7 tiles):
                                             a stepped stone dais, two rune pillars and an arch
                                             with a keystone eye. Its middle is left empty: the
                                             client draws the living void there (GreatPortalFlow).
  art_src/npcs/herald.sprite.json            the Herald, 8 frames of 48x48: three pairs of wings,
                                             two crossed wheels studded with eyes around a core
                                             of light with one great eye. It floats (1 px bob),
                                             the wings beat, the wheels turn, the eye blinks.
  art_src/objects/thread_tear.sprite.json    the tear in the Greenwood, 16x32: a thin seam of
                                             light hanging in the air (the client makes it shimmer).

Light from the top-left, auto outline, no ground shadow (ART_STANDARD).

    PYTHONUTF8=1 python tools/art/chapter1_art.py [--preview out.png]
    godot --headless --path . --script res://tools/sprite_forge.gd -- art_src/objects/great_portal.sprite.json
    (and the same for herald and thread_tear)
"""
import json, math, os, sys


def grid(w, h):
    return [["."] * w for _ in range(h)]


def put(g, x, y, c):
    if 0 <= y < len(g) and 0 <= x < len(g[0]):
        g[y][x] = c


def rows(g):
    return ["".join(r) for r in g]


# ------------------------------------------------------------------ the Great Portal
PORTAL_PAL = {"K": "db_charcoal", "D": "db_slate", "S": "db_stone", "L": "db_steel", "W": "db_ice",
              "b": "gold_lo", "g": "gold", "G": "gold_hi", "p": "db_purple", "v": "db_indigo", "c": "db_cyan"}
PW, PH = 112, 112
ACX, ACY = 55.5, 46.0          # arch centre
R_OUT, R_IN = 46.0, 33.0


def stone(x, y, edge_l, edge_r, top):
    """Stone shade by position: lit on the left / top, darker to the right, course lines."""
    k = "S"
    if x - edge_l < 2 or y - top < 2:
        k = "L"
    elif edge_r - x < 3:
        k = "D"
    if (y % 9) == 0 and k != "L":
        k = "D"                                   # mortar course
    return k


def great_portal():
    g = grid(PW, PH)
    # the dais: three stepped ellipses at the bottom (rows 84..111)
    for step, (cy, rx, ry, top_k, face_k) in enumerate([(100, 55, 9, "L", "D"), (93, 47, 7, "W", "S"), (87, 40, 5, "L", "S")]):
        for y in range(PH):
            for x in range(PW):
                dx, dy = (x - 55.5) / rx, (y - cy) / ry
                if dx * dx + dy * dy <= 1.0:
                    g[y][x] = top_k if dy < -0.35 else ("S" if dy < 0.45 else face_k)
        # the front face of the step, 4 px tall
        for x in range(PW):
            dx = (x - 55.5) / rx
            if abs(dx) <= 1.0:
                yy = cy + ry * math.sqrt(max(0.0, 1 - dx * dx))
                for k in range(1, 5):
                    put(g, x, int(yy) + k, "D" if k < 4 else "K")
    # a gold thread round the top step
    for x in range(PW):
        dx = (x - 55.5) / 40
        if abs(dx) <= 1.0:
            yy = 87 + 5 * math.sqrt(max(0.0, 1 - dx * dx))
            if x % 4 != 3:
                put(g, x, int(yy) + 1, "g")
    # pillars (x 12..27 and 84..99), standing on the dais, up to the arch
    for (x0, x1) in [(12, 27), (84, 99)]:
        for y in range(40, 90):
            for x in range(x0, x1 + 1):
                g[y][x] = stone(x, y, x0, x1, 40)
        # capital and base bands
        for x in range(x0 - 2, x1 + 3):
            for y in (40, 41, 42):
                put(g, x, y, "L" if y == 40 else ("S" if y == 41 else "D"))
            for y in (84, 85, 86):
                put(g, x, y, "L" if y == 84 else ("S" if y == 85 else "D"))
        # rune channel: a gold thread spiralling down the pillar
        mid = (x0 + x1) / 2
        for y in range(46, 82):
            x = int(round(mid + 4.5 * math.sin(y * 0.42 + (0 if x0 < 50 else math.pi))))
            put(g, x, y, "G" if y % 6 == 0 else "g")
            put(g, x + 1, y, "b")
        # three carved glyphs (they glow in game)
        for gy in (52, 64, 76):
            for (dx, dy) in [(0, 0), (-1, 1), (1, 1), (0, 2), (0, -1)]:
                put(g, int(mid) + dx, gy + dy, "c")
    # the arch: a thick ring between the pillars' tops
    for y in range(0, 50):
        for x in range(PW):
            d = math.hypot(x - ACX, (y - ACY) * 1.0)
            if R_IN <= d <= R_OUT and y <= ACY + 2:
                a = math.atan2(y - ACY, x - ACX)            # -pi..0 over the top
                k = "S"
                if d > R_OUT - 2.2:
                    k = "L" if x < ACX + 10 else "S"
                elif d < R_IN + 2.0:
                    k = "D"
                # voussoirs: radial joints every 15 degrees
                if abs(((math.degrees(a) + 360) % 15) - 7.5) > 6.8 and R_IN + 2 < d < R_OUT - 2:
                    k = "D"
                g[y][x] = k
    # a gold thread inlaid along the arch's middle
    for t in range(0, 181):
        a = math.radians(180 + t)
        r = (R_OUT + R_IN) / 2
        x, y = int(round(ACX + r * math.cos(a))), int(round(ACY + r * math.sin(a)))
        if t % 5 != 4 and y < ACY + 1:
            put(g, x, y, "g")
            put(g, x, y + 1, "b")
    # keystone with an open eye
    for y in range(0, 15):
        for x in range(48, 64):
            w = 8 - (y // 3) * 0.6
            if abs(x - 55.5) <= w:
                g[y][x] = "L" if x < 52 else ("S" if x < 60 else "D")
    for (x, y, c) in [(53, 6, "G"), (54, 5, "G"), (55, 5, "G"), (56, 5, "G"), (57, 5, "G"), (58, 6, "G"),
                      (53, 7, "g"), (54, 8, "g"), (55, 8, "g"), (56, 8, "g"), (57, 8, "g"), (58, 7, "g"),
                      (54, 6, "W"), (55, 6, "c"), (56, 6, "c"), (57, 6, "W"), (55, 7, "v"), (56, 7, "v"), (54, 7, "W"), (57, 7, "W")]:
        put(g, x, y, c)
    return rows(g)


# ------------------------------------------------------------------ the Herald
HERALD_PAL = {"w": "db_white", "i": "db_ice", "s": "db_sky", "u": "db_blue", "n": "db_navy",
              "g": "gold", "G": "gold_hi", "b": "gold_lo", "k": "db_charcoal", "m": "db_mauve", "c": "db_cyan"}
HS, HF = 48, 8


def line(g, x0, y0, x1, y1, c, width=1):
    n = int(max(abs(x1 - x0), abs(y1 - y0))) + 1
    for i in range(n + 1):
        t = i / max(1, n)
        x, y = x0 + (x1 - x0) * t, y0 + (y1 - y0) * t
        for wx in range(width):
            for wy in range(width):
                put(g, int(round(x)) + wx, int(round(y)) + wy, c)


def wing(g, ox, oy, ang, length, side, flap):
    """A wing: five feathers fanning from the shoulder. Each feather is a dark blue quill
    under a sky vane, ice toward the tip and a white tip, so the fan reads as layered."""
    for k in range(5):
        a = math.radians(ang + side * (k * 10 - 20) + flap)
        ln = length * (1.0 - abs(k - 2) * 0.13)
        x1, y1 = ox + math.cos(a) * ln, oy + math.sin(a) * ln
        line(g, ox, oy, x1, y1, "u", 3)
    for k in range(5):
        a = math.radians(ang + side * (k * 10 - 20) + flap)
        ln = length * (1.0 - abs(k - 2) * 0.13)
        x1, y1 = ox + math.cos(a) * ln, oy + math.sin(a) * ln
        line(g, ox, oy, x1, y1, "s", 2)
        line(g, ox + math.cos(a) * ln * 0.5, oy + math.sin(a) * ln * 0.5, x1, y1, "i", 2)
        put(g, int(round(x1)), int(round(y1)), "w")
        put(g, int(round(x1)) + 1, int(round(y1)), "w")
    # the covert: a lit band near the shoulder
    a = math.radians(ang + flap)
    line(g, ox, oy, ox + math.cos(a) * length * 0.3, oy + math.sin(a) * length * 0.3, "w", 2)


def eye(g, x, y, small=True, closed=False):
    x, y = int(round(x)), int(round(y))
    if closed:
        line(g, x - 1, y, x + 1, y, "k")
        return
    for (dx, dy) in [(-2, 0), (2, 0), (-1, -1), (0, -2), (1, -1), (-1, 1), (0, 2), (1, 1)]:
        put(g, x + dx, y + dy, "k")
    for dx in (-1, 0, 1):
        put(g, x + dx, y, "w")
    put(g, x, y - 1, "w")
    put(g, x, y + 1, "w")
    put(g, x, y, "n" if small else "u")


def herald_frame(f):
    g = grid(HS, HS)
    ph = f / HF * 2 * math.pi
    bob = round(math.sin(ph))                # floating: one pixel up and down
    cx, cy = 23.5, 22 + bob
    flap = math.sin(ph) * 9
    # wings, back to front: upper pair (raised), middle pair (spread), lower pair (folded down)
    for side in (-1, 1):
        sx = cx + side * 3
        wing(g, sx, cy - 5, -90 + side * 40, 19, side, -flap * side)
        wing(g, sx, cy - 1, 90 - side * 90 - side * 4, 21, side, flap * 0.7 * side)
        wing(g, sx, cy + 4, 90 - side * 42, 15, side, flap * 0.5 * side)
    # the wheels: two crossed rings (a flat one and an upright one), behind half first
    rot = ph
    rings = [(13.0, 5.0), (5.0, 14.0)]
    front = []
    for (rx, ry) in rings:
        for t in range(0, 360, 4):
            a = math.radians(t)
            x, y = cx + rx * math.cos(a), cy + ry * math.sin(a)
            behind = math.sin(a + (0 if rx > ry else math.pi / 2)) < 0
            if behind:
                put(g, int(round(x)), int(round(y)), "b")
                put(g, int(round(x)), int(round(y)) + 1, "b")
            else:
                front.append((x, y))
    # the core: an upright almond of light
    for y in range(-10, 11):
        half = 6.0 * math.sqrt(max(0.0, 1 - (y / 10.5) ** 2))
        for x in range(-7, 8):
            if abs(x) <= half:
                k = "w" if (x < -half * 0.2 and y < 3) else ("i" if abs(x) < half * 0.75 else "s")
                if abs(x) > half - 1.0 or abs(y) >= 10:
                    k = "g" if y < 0 else "b"
                put(g, int(cx + x), int(cy + y), k)
    # the great eye in the core (it blinks on frame 5)
    if f == 5:
        line(g, cx - 3, cy, cx + 3, cy, "k")
    else:
        for (dx, dy, c) in [(-3, 0, "k"), (3, 0, "k"), (-2, -1, "k"), (-1, -2, "k"), (0, -2, "k"), (1, -2, "k"), (2, -1, "k"),
                            (-2, 1, "k"), (-1, 2, "k"), (0, 2, "k"), (1, 2, "k"), (2, 1, "k"),
                            (-2, 0, "w"), (2, 0, "w"), (-1, -1, "c"), (0, -1, "c"), (1, -1, "c"), (-1, 1, "u"), (0, 1, "u"), (1, 1, "u"),
                            (-1, 0, "u"), (0, 0, "n"), (1, 0, "c")]:
            put(g, int(cx + dx), int(cy + dy), c)
    # the wheels' front half, in gold, and the eyes riding on them (they travel as it turns)
    for (x, y) in front:
        put(g, int(round(x)), int(round(y)), "G" if y < cy else "g")
        put(g, int(round(x)), int(round(y)) + 1, "b")
    for (rx, ry), off in zip(rings, (0.0, math.pi / 3)):
        for k in range(4):
            a = rot * (1 if rx > ry else -1) + off + k * (2 * math.pi / 4)
            depth = math.sin(a + (0 if rx > ry else math.pi / 2))
            if depth < -0.2:
                continue                                    # on the far side: hidden by the core
            eye(g, cx + rx * math.cos(a), cy + ry * math.sin(a), True, closed=(f == (k + 2) % HF))
    # a small crown of light above
    for (dx, dy) in [(0, -14), (-2, -13), (2, -13), (0, -16)]:
        put(g, int(cx + dx), int(cy + dy), "G")
    return rows(g)


# ------------------------------------------------------------------ the tear
TEAR_PAL = {"G": "gold_hi", "g": "gold", "w": "db_white", "i": "db_ice", "c": "db_cyan"}


def thread_tear():
    g = grid(16, 32)
    for y in range(3, 29):
        x = 7.5 + 1.6 * math.sin(y * 0.55)
        w = 1 if y < 7 or y > 25 else 2
        for k in range(w):
            put(g, int(round(x)) + k, y, "w" if (y % 5) else "G")
        put(g, int(round(x)) - 1, y, "i" if y % 3 else "c")
        put(g, int(round(x)) + w, y, "g")
    # a single gold filament runs down to the ground, so the seam stands on its tile
    for y in range(29, 32):
        put(g, 7 + (y % 2), y, "g")
    return rows(g)


def write(path, d):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    json.dump(d, open(path, "w", encoding="utf-8"), indent=1)


if __name__ == "__main__":
    write("art_src/objects/great_portal.sprite.json", {
        "id": "great_portal", "category": "objects", "size": 16, "outline": "auto", "width": PW, "height": PH,
        "notes": "The Great Portal of Hollowmere (docs/CHAPTER_1.md), 112x112 on a 7x3 'o' footprint; the void is drawn by GreatPortalFlow.",
        "palette": {".": "transparent", **PORTAL_PAL}, "frames": [great_portal()]})
    write("art_src/npcs/herald.sprite.json", {
        "id": "herald", "category": "npcs", "size": HS, "outline": "auto",
        "notes": "The Herald (docs/CHAPTER_1.md): 8 frames of 48x48, floating, wings beating, wheels of eyes turning.",
        "palette": {".": "transparent", **HERALD_PAL}, "frames": [herald_frame(f) for f in range(HF)]})
    write("art_src/objects/thread_tear.sprite.json", {
        "id": "thread_tear", "category": "objects", "size": 16, "outline": "auto", "width": 16, "height": 32,
        "notes": "A seam of light hanging in the air (Chapter I, quest The First Threads); shimmered by TearFlow.",
        "palette": {".": "transparent", **TEAR_PAL}, "frames": [thread_tear()]})
    print("wrote great_portal, herald (8 frames), thread_tear")
