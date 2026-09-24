"""Town architecture art: wall tops and fronts (2.5D), ramparts, battlements, stairs, roofs,
fountain, sewer tiles. Writes art_src/**/*.sprite.json (hand-editable); export with
tools/sprite_forge.gd. DawnBringer-32, light from the top-left, like the anchor art.

    PYTHONUTF8=1 python tools/art/town_art.py [--preview out.png]
"""
import json, math, os, sys

def h01(x, y, s=0):
    v = (x * 374761393 + y * 668265263 + s * 2246822519) & 0xFFFFFFFF
    v = ((v ^ (v >> 13)) * 1274126177) & 0xFFFFFFFF
    return ((v ^ (v >> 16)) & 0xFFFF) / 65536.0


def grid(w, h, ch="."):
    return [[ch] * w for _ in range(h)]


def rows(g):
    return ["".join(r) for r in g]


OUT = []


def emit(cat, sid, frames, pal, notes, size=16, outline="none"):
    OUT.append({"id": sid, "category": cat, "size": size, "outline": outline, "notes": notes,
                "palette": {".": "transparent", **pal}, "frames": [rows(f) for f in frames]})


# ---------------------------------------------------------------- stone wall (top + front)
def stone_top(seed):
    """Wall seen from above: two rows of capstones with lit top-left edges."""
    g = grid(16, 16, "M")
    for by, (y0, y1) in enumerate(((0, 7), (8, 15))):
        off = 0 if by == 0 else 5
        xs = [(-off) % 16] + [((-off) % 16 + 8 * i) % 16 for i in range(1, 2)]
        for y in range(y0, y1 + 1):
            for x in range(16):
                edge_l = (x - xs[0]) % 8 == 0
                if y == y0:
                    g[y][x] = "H"
                elif y == y1:
                    g[y][x] = "K"
                elif edge_l:
                    g[y][x] = "K"
                elif (x - xs[0]) % 8 == 1:
                    g[y][x] = "H"
                elif h01(x, y, seed) < 0.12:
                    g[y][x] = "D"
    return g


def stone_face(seed):
    """Wall front: lit coping on top, 3 brick courses, shadow at the base."""
    g = grid(16, 16, "M")
    for x in range(16):
        g[0][x] = "W"
        g[1][x] = "H"
        g[2][x] = "K"
    courses = [(3, 6, 0), (7, 10, 4), (11, 14, 1)]
    for (y0, y1, off) in courses:
        for y in range(y0, y1 + 1):
            for x in range(16):
                joint = (x + off + seed) % 8 == 0
                if y == y1:
                    g[y][x] = "K"
                elif joint:
                    g[y][x] = "K"
                elif y == y0:
                    g[y][x] = "H" if (x + off + seed) % 8 != 7 else "M"
                elif (x + off + seed) % 8 == 7:
                    g[y][x] = "D"
                elif h01(x, y, seed + 3) < 0.1:
                    g[y][x] = "D"
    for x in range(16):
        g[15][x] = "S"
    return g


STONE = {"W": "db_steel", "H": "db_mauve", "M": "db_slate", "D": "db_stone", "K": "db_charcoal", "S": "db_night"}
emit("tiles", "stone_wall", [stone_top(1)], STONE, "Stone wall seen from above (capstones). Front: stone_wall_face.")
emit("tiles", "stone_wall_face", [stone_face(0)], STONE, "Stone wall front (south-facing): coping, brick courses, base shadow.")
emit("tiles", "stone_wall_face_v1", [stone_face(3)], STONE, "Stone wall front variant (shifted joints).")


def stone_face_moss(seed):
    """Weathered front (D-036): moss creeping up the joints of the lowest course and a
    cracked brick (dark groove with a lit lower lip)."""
    g = stone_face(seed)
    for y in range(9, 15):
        for x in range(16):
            if g[y][x] == "K" and h01(x, y, seed + 21) < (0.75 if y >= 13 else 0.35):
                g[y][x] = "G"
            elif g[y][x] in "MD" and y >= 13 and h01(x, y, seed + 22) < 0.3:
                g[y][x] = "g"
    for (x, y) in ((5, 8), (6, 8), (6, 9), (7, 9)):
        g[y][x] = "K"
        if g[y + 1][x] in "MD":
            g[y + 1][x] = "H"
    return g


emit("tiles", "stone_wall_face_v2", [stone_face_moss(5)], {**STONE, "G": "db_olive", "g": "db_moss"},
     "Stone wall front variant: moss in the lower joints, one cracked brick.")

# ---------------------------------------------------------------- wood wall (top + front)
def wood_top():
    g = grid(16, 16, "w")
    for y in range(16):
        for x in range(16):
            if y in (0, 8):
                g[y][x] = "h"
            elif y in (7, 15):
                g[y][x] = "u"
            elif h01(x, y, 7) < 0.18:
                g[y][x] = "d"
            if x in (5, 12) and y % 8 not in (0, 7):
                g[y][x] = "u"
    return g


def wood_face(seed):
    g = grid(16, 16, "w")
    for x in range(16):
        g[0][x] = "t"; g[1][x] = "h"; g[2][x] = "u"          # top beam
        g[13][x] = "h"; g[14][x] = "u"; g[15][x] = "d"       # sill beam + shadow
    for y in range(3, 13):
        for x in range(16):
            p = (x + seed) % 4
            g[y][x] = "h" if p == 0 else "u" if p == 3 else ("d" if h01(x, y, seed) < 0.08 else "w")
    for (x, y) in ((1 + seed % 3, 5), (9, 9), (13, 4)):
        g[y][x] = "u"                                         # knots
    return g


WOOD = {"t": "db_tan", "h": "db_brown", "w": "db_umber", "u": "db_plum", "d": "db_night"}
emit("tiles", "wood_wall", [wood_top()], WOOD, "Timber wall seen from above (beams). Front: wood_wall_face.")
emit("tiles", "wood_wall_face", [wood_face(0)], WOOD, "Timber wall front: vertical planks between top and sill beams.")
emit("tiles", "wood_wall_face_v1", [wood_face(2)], WOOD, "Timber wall front variant.")


def wood_face_braced(seed):
    """Front variant (D-036): a darker mid rail held by two iron nails."""
    g = wood_face(seed)
    for x in range(16):
        g[7][x] = "h"; g[8][x] = "u"
    for x in (3, 11):
        g[7][x] = "s"                                          # lit nail head
    return g


emit("tiles", "wood_wall_face_v2", [wood_face_braced(1)], {**WOOD, "s": "db_steel"},
     "Timber wall front variant: mid rail with iron nails.")


# ---------------------------------------------------------------- house door (frame + sill)
def door_frame():
    """16x24 doorway for timber walls: lintel on top (level with the wall's top beam), two
    posts, a dark opening above head height and the open door leaf against the left post.
    The middle of the tile stays transparent, so a player in the doorway is drawn over the
    sill and behind the posts and leaf (depth)."""
    g = grid(16, 24)
    for x in range(16):
        g[0][x] = "t"; g[1][x] = "h"; g[2][x] = "u"           # lintel, like the wall top beam
    g[1][3] = "g"; g[1][12] = "g"                              # iron pegs
    for y in range(3, 8):                                      # dark opening above the head
        for x in range(2, 14):
            g[y][x] = "k" if y < 5 else ("d" if (x + y) % 5 else "u")
    for y in range(3, 24):                                     # posts (lit left, shaded right)
        g[y][0] = "h"; g[y][1] = "w"; g[y][14] = "u"; g[y][15] = "d"
    for y in range(3, 22):                                     # open leaf against the left post
        g[y][2] = "t" if y > 3 else "h"; g[y][3] = "w"; g[y][4] = "u"
    for y in (6, 17):
        g[y][3] = "g"; g[y][4] = "g"                           # hinges
    g[12][4] = "y"                                             # ring handle
    for x in (0, 1, 14, 15):
        g[23][x] = "d"                                         # post feet in shadow
    return g


def door_sill():
    """Ground under the doorway: the dark inside of the house fading onto floor planks and
    a stone step (the frame decor stands on this tile)."""
    g = grid(16, 16, "k")
    for y in range(16):
        for x in range(16):
            if y < 4:
                g[y][x] = "k"
            elif y < 7:
                g[y][x] = "d" if (x + y) % 3 else "k"
            elif y < 12:
                g[y][x] = "u" if y in (8, 11) else ("w" if h01(x, y, 3) < 0.7 else "d")
            elif y == 12:
                g[y][x] = "l"
            elif y < 15:
                g[y][x] = "s" if h01(x, y, 5) < 0.85 else "l"
            else:
                g[y][x] = "g"
    return g


DOOR = dict(WOOD, k="db_black", g="db_steel", y="db_yellow", s="db_stone", l="db_ice")
OUT.append({"id": "door_frame_wood", "category": "objects", "size": 0, "outline": "none",
            "notes": "Timber doorway (16x24): lintel, posts, open leaf; stands on door_sill (depth decor).",
            "palette": {".": "transparent", **DOOR}, "frames": [rows(door_frame())]})
emit("tiles", "door_sill", [door_sill()], DOOR, "Doorway floor: dark interior, planks, stone step.")

# ---------------------------------------------------------------- ramparts
def rampart(seed):
    """Walkway on top of the city wall: large lighter flagstones."""
    g = grid(16, 16, "m")
    for y in range(16):
        for x in range(16):
            bx, by = x % 8, y % 8
            if by == 7 or bx == 7:
                g[y][x] = "k"
            elif by == 0 or bx == 0:
                g[y][x] = "h"
            elif h01(x, y, seed) < 0.1:
                g[y][x] = "s"
    return g


RAMP = {"h": "db_steel", "m": "db_mauve", "s": "db_slate", "k": "db_stone"}
emit("tiles", "rampart", [rampart(2)], RAMP, "Rampart walkway (top of the city wall): pale flagstones.")
emit("tiles", "rampart_v1", [rampart(9)], RAMP, "Rampart walkway variant.")


def battlement():
    """Crenellations: two merlons (lit top face, front face) with an embrasure between,
    standing on a short brick parapet."""
    g = grid(16, 16, "M")
    for y in range(16):
        for x in range(16):
            merlon = x <= 5 or x >= 10
            if y <= 8 and not merlon:
                g[y][x] = "S" if y < 7 else ("K" if y == 7 else "D")   # embrasure (sky/void)
            elif y <= 2:
                g[y][x] = "W" if y == 0 else "H"                          # merlon top
            elif y <= 8:
                g[y][x] = "M" if x not in (0, 5, 10, 15) else "K"        # merlon front
                if y == 8: g[y][x] = "K"
            elif y == 9:
                g[y][x] = "H"
            elif y <= 14:
                g[y][x] = "K" if (y == 12 or (x + (4 if y > 12 else 0)) % 8 == 0) else "M"
            else:
                g[y][x] = "S"
    return g


emit("tiles", "battlement", [battlement()], STONE, "Battlement (crenellations) on the outer edge of the ramparts.")


def battlement_vert():
    """North-south run of crenellations seen from above: merlons stacked along y with a
    lit top, a short front face and dark embrasures between them."""
    g = grid(16, 16, "S")
    for y in range(16):
        for x in range(2, 14):
            ly = y % 8
            if ly <= 3:
                g[y][x] = "W" if ly == 0 else "H"          # merlon top
            elif ly <= 5:
                g[y][x] = "M"                              # merlon front
            elif ly == 6:
                g[y][x] = "K"
            else:
                g[y][x] = "D" if 4 <= x <= 11 else "K"    # embrasure floor
            if x in (2, 13):
                g[y][x] = "K"
    return g


emit("tiles", "battlement_vert", [battlement_vert()], STONE, "Battlement running north-south (west/east walls).")


def stairs():
    g = grid(16, 16, "M")
    for s in range(4):
        y0 = s * 4
        for x in range(16):
            g[y0][x] = "W" if s < 2 else "H"
            g[y0 + 1][x] = "H"
            g[y0 + 3][x] = "K"
        g[y0 + 2] = ["D" if h01(x, y0, 5) < 0.15 else "M" for x in range(16)]
    for y in range(16):
        g[y][0] = "K"; g[y][15] = "K"
    return g


emit("tiles", "stairs", [stairs()], STONE, "Stone stairs going up (north) onto the ramparts.")

# ---------------------------------------------------------------- roofs
def roof(style, part):
    g = grid(16, 16, "m")
    if style == "red":        # terracotta tiles: rows of scallops
        for y in range(16):
            for x in range(16):
                row = y // 4
                off = 2 if row % 2 else 0
                lx, ly = (x + off) % 4, y % 4
                g[y][x] = "l" if ly == 3 else ("h" if ly == 0 and lx in (1, 2) else ("d" if lx == 0 else "m"))
    elif style == "slate":    # overlapping slate plates
        for y in range(16):
            for x in range(16):
                row = y // 3
                off = 3 if row % 2 else 0
                lx, ly = (x + off) % 6, y % 3
                g[y][x] = "d" if ly == 2 else ("l" if lx == 0 else ("h" if ly == 0 and lx < 3 else "m"))
    else:                     # thatch: straw strands, bundled rows
        for y in range(16):
            for x in range(16):
                ly = y % 5
                strand = h01(x, y // 5, 13) < 0.35
                g[y][x] = "d" if ly == 4 else ("h" if strand and ly < 2 else ("l" if h01(x, y, 17) < 0.2 else "m"))
    if part == "ridge":
        for y in range(4):
            for x in range(16):
                g[y][x] = "w" if y == 0 else ("h" if y == 1 else ("m" if y == 2 else "d"))
    if part == "eave":
        for x in range(16):
            g[13][x] = "l"; g[14][x] = "d"; g[15][x] = "k"
    return g


ROOFS = {
    "red": {"w": "db_tan", "h": "db_orange", "m": "db_brown", "l": "db_umber", "d": "db_plum", "k": "db_night"},
    "slate": {"w": "db_ice", "h": "db_steel", "m": "db_navy", "l": "db_indigo", "d": "db_night", "k": "db_black"},
    "thatch": {"w": "db_peach", "h": "db_tan", "m": "db_bronze", "l": "db_brown", "d": "db_umber", "k": "db_plum"},
}
for st, pal in ROOFS.items():
    emit("tiles", "roof_%s" % st, [roof(st, "")], pal, "House roof body (%s)." % st)
    emit("tiles", "roof_%s_ridge" % st, [roof(st, "ridge")], pal, "House roof ridge row (%s)." % st)
    emit("tiles", "roof_%s_eave" % st, [roof(st, "eave")], pal, "House roof eave row (%s)." % st)

# ---------------------------------------------------------------- fountain (80x64, 5x4 tiles)
def fountain():
    """80x96: the round basin fills the bottom 5x4 tiles (its collision footprint); the
    pillar, bowl and water jet rise 2 tiles above it, over walkable ground, so characters
    can walk behind the fountain and be hidden by it."""
    W, H = 80, 96
    g = grid(W, H)
    # Far rim top at y=43: a character standing on the row behind the basin has its feet
    # at y=48 in this sprite, so the 4-px far rim hides only the feet and the body stays
    # above the rim, never over the water.
    cx, cy = 39.5, 66.0
    rx, ry = 38.0, 23.0
    for y in range(H):
        for x in range(W):
            dx, dy = (x - cx) / rx, (y - cy) / ry
            d = math.hypot(dx, dy)
            if d <= 1.0:
                if d > 1.0 - (4.5 if dy < 0 else 3.0) / ry:  # stone rim (thicker on the far side)
                    top = dy < 0
                    g[y][x] = "W" if (top and d < 0.93) else ("H" if top else ("M" if d < 0.95 else "K"))
                else:                                      # water with ripples around the pillar
                    r = h01(x // 2, y, 21)
                    g[y][x] = "c" if r < 0.06 else ("b" if r < 0.28 else "n")
                    rr = math.hypot(x - cx, (y - cy) * 1.5)
                    if abs(rr - 13) < 0.7 or abs(rr - 24) < 0.7:
                        g[y][x] = "b"
    for x in range(W):                                     # basin front wall (depth)
        dx = (x - cx) / rx
        if abs(dx) < 1.0:
            ybot = cy + ry * math.sqrt(max(0.0, 1 - dx * dx))
            for y in range(int(ybot) + 1, min(H, int(ybot) + 7)):
                g[y][x] = "K" if y >= int(ybot) + 6 else ("M" if (x // 5 + y // 3) % 2 else "D")
    for y in range(24, 68):                                # pillar (lit left side)
        for x in range(36, 44):
            g[y][x] = "H" if x < 38 else ("M" if x < 42 else "D")
    for y in range(64, 68):                                # pillar foot in the water
        for x in range(34, 46):
            g[y][x] = "M" if y < 64 else "D"
    for y in range(20, 27):                                # bowl
        for x in range(26, 54):
            if abs(x - 39.5) <= 13 - (y - 20) * 1.2:
                g[y][x] = "W" if y == 20 else ("H" if y < 23 else ("M" if y < 25 else "D"))
    for y in range(0, 21):                                 # water jet
        for x in range(37, 43):
            g[y][x] = "w" if 38 <= x <= 41 else "c"
    for i in range(13):                                    # arcs falling from the bowl into the basin
        for side in (-1, 1):
            x = int(39.5 + side * (13 + i * 0.9))
            y = int(22 + i * i * 0.22)
            for k in range(2):
                if 0 <= y + k < H and 0 <= x < W:
                    g[y + k][x] = "c" if k else "w"
    return [g]


emit("objects", "fountain", fountain(),
     {"W": "db_ice", "H": "db_steel", "M": "db_mauve", "D": "db_slate", "K": "db_charcoal",
      "n": "db_navy", "b": "db_blue", "c": "db_cyan", "w": "db_white"},
     "Town fountain, 80x64 (5x4 tiles), drawn by the map decor layer over 'o' collision tiles.", size=0)

# ---------------------------------------------------------------- sewers
def sewer_floor(seed):
    g = grid(16, 16, "m")
    for y in range(16):
        for x in range(16):
            bx, by = (x + (4 if (y // 5) % 2 else 0)) % 8, y % 5
            if by == 4 or bx == 7:
                g[y][x] = "k"
            elif by == 0:
                g[y][x] = "h"
            elif h01(x, y, seed) < 0.14:
                g[y][x] = "g"                      # moss
            elif h01(x, y, seed + 1) < 0.08:
                g[y][x] = "d"
    return g


SEW = {"h": "db_mauve", "m": "db_stone", "d": "db_charcoal", "k": "db_night", "g": "db_olive"}
emit("tiles", "sewer_floor", [sewer_floor(4)], SEW, "Sewer walkway: damp slabs with moss.")
emit("tiles", "sewer_floor_v1", [sewer_floor(11)], SEW, "Sewer walkway variant.")


def sewer_water(seed):
    g = grid(16, 16, "m")
    for y in range(16):
        for x in range(16):
            r = h01(x, y, seed)
            g[y][x] = "h" if r < 0.06 else ("l" if r < 0.3 else "m")
            if (y + seed) % 6 == 0 and 3 <= (x + y) % 10 <= 6:
                g[y][x] = "h"
    return g


WAT = {"h": "db_teal", "m": "db_charcoal", "l": "db_night"}
emit("tiles", "sewer_water", [sewer_water(1)], WAT, "Murky sewer channel water.")
emit("tiles", "sewer_water_v1", [sewer_water(3)], WAT, "Sewer water variant.")


def grate():
    g = [list(r) for r in rows(stone_top(0))]
    g = grid(16, 16, "m")
    for y in range(16):
        for x in range(16):
            g[y][x] = "m" if h01(x, y, 2) > 0.12 else "s"
    for y in range(2, 14):
        for x in range(2, 14):
            g[y][x] = "k"
    for x in range(2, 14):
        g[2][x] = "h"; g[13][x] = "d"
    for y in range(2, 14):
        g[y][2] = "h"; g[y][13] = "d"
    for x in (4, 7, 10):
        for y in range(3, 13):
            g[y][x] = "i"; g[y][x + 1] = "d"
    for y in (5, 10):
        for x in range(3, 13):
            g[y][x] = "i"
    return g


emit("tiles", "sewer_grate", [grate()],
     {"m": "db_stone", "s": "db_slate", "k": "db_black", "h": "db_steel", "d": "db_charcoal", "i": "db_mauve"},
     "Iron sewer grate set in the street (leads down to the sewers).")


def ladder():
    g = grid(16, 16, "k")
    for y in range(16):
        for x in range(16):
            if h01(x, y, 6) < 0.1:
                g[y][x] = "d"
    for y in range(16):
        g[y][3] = "h"; g[y][4] = "w"; g[y][11] = "h"; g[y][12] = "w"
    for y in (2, 6, 10, 14):
        for x in range(5, 11):
            g[y][x] = "t"; g[y + 1][x] = "w"
    return g


emit("tiles", "ladder", [ladder()], {"k": "db_night", "d": "db_charcoal", "h": "db_tan", "w": "db_brown", "t": "db_peach"},
     "Wooden ladder leading up (sewers exit).")

# fountain collision tile under the decor: plain town stone
ts = json.load(open("art_src/tiles/town_stone.sprite.json", encoding="utf-8"))
ts["id"] = "fountain_base"
ts["notes"] = "Collision tile under the fountain decor (looks like town stone)."
OUT.append(ts)


def write_all():
    for d in OUT:
        if d["size"] == 0:           # non-square sheet: store width/height instead
            d["size"] = 16
            d["width"] = len(d["frames"][0][0]); d["height"] = len(d["frames"][0])
        path = "art_src/%s/%s.sprite.json" % (d["category"], d["id"])
        os.makedirs(os.path.dirname(path), exist_ok=True)
        json.dump(d, open(path, "w", encoding="utf-8"), indent=2)
    print("wrote %d sprites" % len(OUT))


def preview(out):
    from PIL import Image
    pal = json.load(open("art_src/palette.json", encoding="utf-8"))["colors"]
    def col(v):
        v = pal.get(v, v)
        return None if v == "transparent" else tuple(int(v[i:i + 2], 16) for i in (1, 3, 5))
    sc = 4
    items = [d for d in OUT]
    x, y, rowh = 4, 4, 0
    img = Image.new("RGB", (1400, 900), (58, 63, 74))
    for d in items:
        fr = d["frames"][0]
        w, h = len(fr[0]), len(fr)
        if x + w * sc > 1396:
            x, y = 4, y + rowh + 6
            rowh = 0
        for yy, r in enumerate(fr):
            for xx, ch in enumerate(r):
                c = col(d["palette"].get(ch, "transparent"))
                if c:
                    for a in range(sc):
                        for b in range(sc):
                            img.putpixel((x + xx * sc + a, y + yy * sc + b), c)
        x += w * sc + 6
        rowh = max(rowh, h * sc)
    img.save(out)
    print("preview ->", out)


if __name__ == "__main__":
    if "--preview" in sys.argv:
        preview(sys.argv[sys.argv.index("--preview") + 1])
    else:
        write_all()
