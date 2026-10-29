"""Monster art, hand-drawn to match the anchor mage: 1-px outline (auto), light from the
top-left (lighter tone on top/left edges, darker tone on bottom/right), a darkest tone for
feet and deep shadow, and a few bright accents (eyes, teeth, metal glints).

Sheet (16x16 frames; bosses 32x32), facing RIGHT:
    [IDLE][WALK_A][WALK_B][IDLE_B][PASS_1][PASS_2][ATTACK]
Frames 0-2 keep the classic 3-frame layout, so anything that only knows [IDLE][WALK_A][WALK_B]
still works. IDLE_B is a 1-px breathing change, PASS_1/PASS_2 are the passing poses between the
two strides (4-frame walk: A, PASS_1, B, PASS_2) and ATTACK is shown during the attack lunge.
Timing lives in resources/data/sprites.json (idle_frames / walk_frames / attack_frames).
Only the legs (and at most one arm/wing) move while walking; head and torso stay put.

Writes art_src/monsters/<id>.sprite.json and art_src/effects/corpse_<id>.sprite.json;
export with tools/sprite_forge.gd.

    PYTHONUTF8=1 python tools/art/monster_art.py [ids...] [--preview out.png]
"""
import json, math, sys

OUT = {}
ORDER = ["idle", "walk_a", "walk_b", "idle_b", "pass_a", "pass_b", "attack"]


def _trim(f, n):
    """Keep the 1-px border free so the auto outline always closes."""
    return ["." * n if y in (0, n - 1) else "." + r[1:n - 1] + "." for y, r in enumerate(f)]


def sprite(sid, pal, frames, notes, size=16, cat="monsters"):
    frames = [_trim(f, size) for f in frames]
    for f in frames:
        assert len(f) == size and all(len(r) == size for r in f), (sid, [len(r) for r in f])
        for r in f:
            for ch in r:
                assert ch == "." or ch in pal, (sid, ch)
    used = set("".join("".join(f) for f in frames)) - {"."}
    OUT[sid] = {"id": sid, "category": cat, "size": size, "outline": "auto", "notes": notes,
                "palette": {".": "transparent", **{k: v for k, v in pal.items() if k in used}},
                "frames": frames}


# ================================================================ grid helpers
class Cv:
    """A small pixel canvas of palette keys ('.' = transparent)."""

    def __init__(s, w, h=None):
        s.w, s.h = w, (h or w)
        s.g = [["."] * s.w for _ in range(s.h)]

    @staticmethod
    def of(rows):
        c = Cv(len(rows[0]), len(rows))
        c.g = [list(r) for r in rows]
        return c

    def copy(s):
        return Cv.of(s.rows())

    def rows(s):
        return ["".join(r) for r in s.g]

    def px(s, x, y, ch):
        if ch not in (".", " ") and 0 <= x < s.w and 0 <= y < s.h:
            s.g[y][x] = ch

    def get(s, x, y):
        return s.g[y][x] if 0 <= x < s.w and 0 <= y < s.h else "."

    def clear(s, x, y):
        if 0 <= x < s.w and 0 <= y < s.h:
            s.g[y][x] = "."

    def stamp(s, x0, y0, rows):
        """Paste a small drawing; '.' and ' ' are transparent."""
        for y, r in enumerate(rows):
            for x, ch in enumerate(r):
                s.px(x0 + x, y0 + y, ch)

    def rect(s, x0, y0, x1, y1, ch):
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                s.px(x, y, ch)

    def line(s, x0, y0, x1, y1, ch):
        dx, dy = abs(x1 - x0), -abs(y1 - y0)
        sx, sy = (1 if x0 < x1 else -1), (1 if y0 < y1 else -1)
        e = dx + dy
        while True:
            s.px(x0, y0, ch)
            if x0 == x1 and y0 == y1:
                break
            e2 = 2 * e
            if e2 >= dy:
                e += dy
                x0 += sx
            if e2 <= dx:
                e += dx
                y0 += sy

    def ell(s, cx, cy, rx, ry, ramp, keep=None):
        """Filled ellipse shaded as a lit volume: light from the top-left and slightly in
        front, so the top-left reads bright and only the bottom-right rim goes dark."""
        lx, ly, lz = -0.55, -0.65, 0.52
        for y in range(s.h):
            for x in range(s.w):
                nx, ny = (x + .5 - cx) / rx, (y + .5 - cy) / ry
                r2 = nx * nx + ny * ny
                if r2 > 1.0 or (keep and not keep(x, y)):
                    continue
                v = nx * lx + ny * ly + math.sqrt(1 - r2) * lz
                i = 0 if v > .80 else 1 if v > .30 else 2 if v > -.28 else 3
                s.px(x, y, ramp[min(i, len(ramp) - 1)])

    def poly(s, pts, ch):
        n = len(pts)
        for y in range(s.h):
            for x in range(s.w):
                px, py = x + .5, y + .5
                inside = False
                j = n - 1
                for i in range(n):
                    xi, yi = pts[i]
                    xj, yj = pts[j]
                    if (yi > py) != (yj > py) and px < (xj - xi) * (py - yi) / (yj - yi) + xi:
                        inside = not inside
                    j = i
                if inside:
                    s.px(x, y, ch)

    def move(s, r0, r1, c0, c1, dx, dy, smear=False):
        """Move the block rows [r0,r1) x cols [c0,c1) by (dx, dy); opaque pixels paint over.
        smear=True leaves the old pixels underneath (a stretch instead of a gap)."""
        blk = [[s.get(x, y) for x in range(c0, c1)] for y in range(r0, r1)]
        for y in range(r0, r1):
            for x in range(c0, c1):
                if not smear:
                    s.clear(x, y)
        for y, r in enumerate(blk):
            for x, ch in enumerate(r):
                s.px(c0 + x + dx, r0 + y + dy, ch)
        return s

    def recolor(s, frm, to, keep=None):
        for y in range(s.h):
            for x in range(s.w):
                if s.g[y][x] == frm and (keep is None or keep(x, y)):
                    s.g[y][x] = to
        return s


def moved(rows, r0, r1, c0, c1, dx, dy):
    return Cv.of(rows).move(r0, r1, c0, c1, dx, dy).rows()


def over(rows, patch):
    """Replace whole rows: patch = {row_index: "row"}."""
    out = list(rows)
    for y, r in patch.items():
        out[y] = r
    return out


def sheet(poses):
    return [poses[p] for p in ORDER]


def classic(body, legs_rows, breath, attack, pass_a=None, pass_b=None):
    """Sheet from a shared body + leg rows (IDLE, WALK_A, WALK_B). breath/attack are
    functions of the idle frame. The passing poses default to the idle legs."""
    idle = body + legs_rows[0]
    wa, wb = body + legs_rows[1], body + legs_rows[2]
    pa = body + pass_a if pass_a else idle
    pb = body + pass_b if pass_b else idle
    return sheet({"idle": idle, "walk_a": wa, "walk_b": wb, "idle_b": breath(idle),
                  "pass_a": pa, "pass_b": pb, "attack": attack(idle)})


# ================================================================ rat (side view)
# warm brown back (art review A14, reviewer): the grey rat vanished on the grey cave and sewer floors
RAT = {"h": "db_tan", "G": "db_brown", "u": "db_umber", "d": "db_plum", "b": "bone_lo",
       "q": "pink_hi", "P": "pink", "p": "skin_lo", "x": "skin", "k": "outline", "w": "white",
       "H": "grey_hi"}
rat_body = [
    "................",
    "................",
    "................",
    "................",
    ".........GG.....",
    "........GqqG....",
    "........Gqqhh...",
    ".....HHhhGhGGh..",
    "...hHhhGGhGGwk..",
    "..hGGGGGGGGGGGP.",
    ".pGGGGGGGGGGbw..",
    "p.uGGGGGGGubb...",
    "p.uuGGGGGuuu....",
]
RAT_LEGS = [
    [".p.duuu.duu.....", "..p.xp...xp.....", "................"],
    [".p.duu...duu....", "..pxp......xp...", "................"],
    [".p..duuuduu.....", ".....xp.xp......", "................"],
]


def _rat_attack(f):
    c = Cv.of(f).move(4, 13, 7, 16, 1, 0, smear=True)   # the head snaps forward
    c.px(15, 9, "P")
    c.px(14, 10, "w")
    c.px(15, 10, "w")                               # teeth bared
    return c.rows()


sprite("rat", RAT, classic(
    rat_body, RAT_LEGS,
    breath=lambda f: over(f, {7: ".....hhhhGhGGh..", 8: "...hHHhGGhGGwk.."}),   # back rises and falls
    attack=_rat_attack,
    pass_a=[".p.duuudduu.....", "..p..xpxp.......", "................"],
    pass_b=[".p..duuduu......", "....xp.xp.......", "................"]),
    "Sewer rat: grey fur lit from the top-left with a pale ridge along the back, pink ear, nose, "
    "feet and curled tail, white glint in the eye and a front tooth. Attack: the head snaps forward.")

# ================================================================ wolf (side view)
WOLF = {"h": "db_steel", "f": "db_mauve", "F": "db_stone", "D": "db_charcoal", "c": "grey_hi",
        "y": "gold_hi", "k": "outline", "r": "red", "W": "db_ice"}
wolf_body = [
    "................",
    "................",
    "................",
    ".........h.h....",
    "........hfhf....",
    ".h......Wfffh...",
    "hf......fyfcc...",
    "hF.hWWhhffccck..",
    ".fFfffffffccr...",
    "..FfffffffFc....",
    "..DFFFFFFFFc....",
]
WOLF_LEGS = [
    ["..FF.....fF.....", "..Ff.....fF.....", "..Ff.....fF.....", "..DD.....DD.....", "................"],
    [".FF.......fF....", ".Ff........fF...", "Ff.........fF...", "DD..........DD..", "................"],
    ["...FF...fF......", "...Ff...fF......", "....Ff.fF.......", "....DD.DD.......", "................"],
]


def _wolf_attack(f):
    c = Cv.of(moved(f, 3, 11, 8, 16, 1, 0))         # lunge: head and chest forward
    c.stamp(9, 7, ["..ccc", "..cr.", "...rk"])      # jaws open
    c.px(13, 7, "c")
    c.px(14, 7, "k")
    return c.rows()


sprite("wolf", WOLF, classic(
    wolf_body, WOLF_LEGS,
    breath=lambda f: over(f, {8: ".fFfffffffccr...", 9: "..FfffffffFcr..."}),     # panting tongue
    attack=_wolf_attack,
    pass_a=["..FF....fF......", "..Ff....fF......", "...Ff...fF......", "...DD...DD......", "................"],
    pass_b=["...FF....fF.....", "...Ff....Ff.....", "..Ff......fF....", "..DD......DD....", "................"]),
    "Grey wolf: ice-lit back and brow, mauve fur, stone and charcoal shade underneath, pale muzzle "
    "and chest, yellow eye, red tongue (pants while idle), raised tail. Attack: jaws open, lunge.")

# ================================================================ goblin (front view)
GOB = {"g": "green_hi", "G": "green", "D": "green_lo", "Z": "moss_lo", "y": "db_yellow", "k": "outline",
       "W": "white", "m": "db_plum", "t": "db_brown", "T": "db_umber", "U": "db_plum", "b": "db_bronze",
       "Y": "gold", "v": "wood", "s": "steel_hi", "S": "steel"}
gob_body = [
    "................",
    ".............s..",
    ".............s..",
    ".g..gggG...D.sS.",
    ".gg.gGGGGDGD.v..",
    "..ggGGGGGGD..v..",
    "...GykGGykD..v..",
    "...GGGGGGDD..v..",
    "...GmWmWmD...v..",
    "....DDDDD....v..",
    "...gtttTTUggGv..",
    "...GtTTTTU...v..",
    "....bbYbb....v..",
]
GOB_LEGS = [
    [".....D.D.....v..", "....ZZ.ZZ.......", "................"],
    ["....D...D....v..", "...ZZ...ZZ......", "................"],
    [".....DD......v..", ".....ZZZ........", "................"],
]


def _gob_attack(f):
    c = Cv.of(f)
    for y in range(16):                              # spear thrust: shaft levelled forward
        for x in range(12, 16):
            c.clear(x, y)
    c.stamp(9, 10, ["GGvvvsS"])
    c.move(3, 10, 0, 12, 1, 0)                       # head leans into the throw
    return c.rows()


sprite("goblin", GOB, classic(
    gob_body, GOB_LEGS,
    breath=lambda f: moved(f, 3, 9, 1, 12, 0, 1),     # head dips 1 px into the collar
    attack=_gob_attack,
    pass_a=[".....DD......v..", "....ZZZ.........", "................"],
    pass_b=["....D.D......v..", "....ZZ.ZZ.......", "................"]),
    "Goblin spear thrower: lime-lit green head with big ears, yellow eyes, toothy grin, brown rag tunic "
    "shaded to plum, bronze belt with a gold buckle, wooden spear with a steel tip. Attack: spear thrust.")

# ---------------------------------------------------------------- goblin warchief (A29, the Goblin Warren)
GOBC = dict(GOB, h="bone_hi", H="bone", n="bone_lo", C="db_crimson", c="red_lo", G="moss", g="moss_hi", D="moss_lo")
gobc_body = [
    "................",
    "...h......h.....",
    "...hH.....Hh.sS.",
    ".g..HHHHHHn.sSSs",
    ".gg.hHHHHHnD.sS.",
    "..ggGCGGCGD..v..",
    "...GykGGykD..v..",
    "...GGGGGGDD..v..",
    "...GmWmWmD...v..",
    "....DDDDD....v..",
    "..bCCCCCcUbgGv..",
    "...GCCCCcU...v..",
    "....bbYbb....v..",
]


def _gobc_attack(f):
    c = Cv.of(f)
    for y in range(16):                              # the cleaver comes down in front
        for x in range(12, 16):
            c.clear(x, y)
    c.stamp(10, 9, ["..sS", "GGvsSs", "...sS"])
    c.move(3, 10, 0, 12, 1, 0)
    return c.rows()


sprite("goblin_warchief", GOBC, classic(
    gobc_body, GOB_LEGS,
    breath=lambda f: moved(f, 3, 9, 1, 12, 0, 1),
    attack=_gobc_attack,
    pass_a=[".....DD......v..", "....ZZZ.........", "................"],
    pass_b=["....D.D......v..", "....ZZ.ZZ.......", "................"]),
    "Goblin warchief: a darker goblin under a horned bone helm, red war paint on the cheeks, a crimson "
    "tunic with bronze shoulder studs, a broad steel cleaver on a wooden haft. Attack: the cleaver chops down.")

# ================================================================ orc (front view)
ORC = {"s": "steel_hi", "S": "steel", "n": "steel_lo", "h": "bone_hi", "H": "bone", "g": "moss_hi",
       "G": "moss", "D": "moss_lo", "k": "db_charcoal", "e": "eye_red", "W": "white", "m": "db_plum",
       "A": "db_mauve", "a": "db_slate", "z": "db_stone", "t": "db_umber", "y": "gold", "w": "wood"}
orc_body = [
    "................",
    ".h.........h....",
    ".Hh......hH.sSs.",
    "..hSsssSSnh.sSn.",
    "...sSSSSnn..SSn.",
    "...ggggggD...w..",
    "...gkegkeD...w..",
    "...ggGgGGD...w..",
    "...gWmmmWD...w..",
    "..AAaaaaaz...w..",
    ".gAaaaaaazGGGw..",
    ".GaaaayaazD..w..",
    "..zttttttz...w..",
]
ORC_LEGS = [
    ["....t..t.....w..", "...kk..kk.......", "................"],
    ["...t....t....w..", "..kk....kk......", "................"],
    [".....tt......w..", "....kkkk........", "................"],
]


def _orc_attack(f):
    c = Cv.of(f)
    c.move(1, 14, 11, 16, 0, -1)                      # axe raised for the chop
    c.move(1, 9, 0, 11, 1, 0)                         # helmet and face lean in
    c.px(13, 13, ".")
    return c.rows()


sprite("orc", ORC, classic(
    orc_body, ORC_LEGS,
    breath=lambda f: moved(f, 1, 9, 0, 11, 0, 1),
    attack=_orc_attack,
    pass_a=[".....tt......w..", "....kkkk........", "................"],
    pass_b=["....t.t......w..", "...kk.kk........", "................"]),
    "Orc warrior: lit iron helm with curved bone horns, moss-green face with a dark brow, red eyes and "
    "white tusks, slate plate armour lit from the top-left, gold buckle, iron axe. Attack: axe raised.")

# ================================================================ skeleton (front view)
SKEL = {"W": "bone_hi", "B": "bone", "b": "bone_lo", "x": "grey_lo", "k": "outline", "e": "eye_red",
        "m": "steel_hi", "M": "steel", "r": "db_bronze", "R": "db_umber"}
skel_body = [
    "................",
    ".............m..",
    "....WWWBB....m..",
    "...WWBBBBBb..mM.",
    "...WkkBkkBb..mM.",
    "...BkeBkebb..mM.",
    "...BBBkBBBb..mM.",
    "....bWbWbWx..mM.",
    ".....bbbbx...mM.",
    "......bb.....M..",
    "...bWWWWWbbrrrr.",
    "...BkWkWkb...R..",
    "....BBBBb....R..",
]
SKEL_LEGS = [
    [".....b.b........", "....BB.BB.......", "................"],
    ["....b...b.......", "...BB...BB......", "................"],
    [".....bb.........", ".....BBB........", "................"],
]


def _skel_attack(f):
    c = Cv.of(f)
    for y in range(0, 13):                            # sword swung forward and down
        for x in range(11, 16):
            c.clear(x, y)
    c.stamp(10, 5, ["....m", "...mM", "..mM.", ".mM..", "rr...", "R...."])
    c.move(2, 9, 2, 11, 1, 0)                         # skull leans in, jaw open
    c.px(7, 8, "k")
    return c.rows()


sprite("skeleton", SKEL, classic(
    skel_body, SKEL_LEGS,
    breath=lambda f: over(f, {7: "....bWbWbWx..mM.", 8: "....bbbbbx...mM."}),   # jaw rattles
    attack=_skel_attack,
    pass_a=[".....bb.........", ".....BBB........", "................"],
    pass_b=[".....b.b........", ".....B.BB.......", "................"]),
    "Skeleton: big skull lit from the top-left with dark sockets and red glints, teeth, ribcage, "
    "steel sword with a bronze guard. Idle: the jaw rattles. Attack: sword swung forward.")


# ================================================================ orc chief (boss, 32x32)
# Base grid: tools/art/orc_chief_base.json (the original drawing). The pass below relights it
# like the anchor: the face gets the bright moss tone with the dark tone only on the right
# edge, the plate armour gets a stone shade on its right/bottom, the axe blade a steel glint.
def _chief():
    base = json.load(open("tools/art/orc_chief_base.json", encoding="utf-8"))
    pal = dict(base["palette"])
    pal.pop(".", None)
    pal["z"] = "db_stone"
    pal["s"] = "steel_hi"
    pal["h"] = "db_lime"
    frames = []
    for fr in base["frames"]:
        g = [list(r) for r in fr]
        for y in range(6, 16):                   # face: bright moss, shaded on the right
            for x in range(7, 20):
                if g[y][x] == "G":
                    g[y][x] = "g" if x < 17 else "G"
        for (y, x) in ((6, 8), (6, 9), (7, 8)):   # a lime highlight on the brow (top-left light)
            g[y][x] = "h"
        for y in range(20, 26):                  # armour: stone shade right / bottom
            for x in range(6, 22):
                if g[y][x] == "a" and (x >= 19 or y == 25):
                    g[y][x] = "z"
        for (y, x) in ((4, 28), (5, 23), (6, 24)):   # glint on the axe blade
            if g[y][x] in ("m", "M"):
                g[y][x] = "s"
        frames.append(["".join(r) for r in g])
    idle, wa, wb = frames
    breath = moved(idle, 1, 17, 4, 22, 0, 1)          # crown and head sink into the shoulders
    def chief_legs(x1, x2):
        c = Cv.of(idle)
        for y in range(26, 31):
            for x in range(6, 26):
                c.clear(x, y)
        for x in (x1, x2):
            c.rect(x, 26, x + 2, 28, "k")
            c.rect(x - 1, 29, x + 2, 30, "t")
        return c.rows()

    pa = chief_legs(10, 15)
    pb = chief_legs(8, 17)
    atk = Cv.of(idle)
    atk.move(0, 30, 22, 32, 0, -3)                   # the great axe goes up for the blow
    atk.move(1, 17, 4, 22, 1, 0)                      # head leans in
    for (y, x) in ((12, 11), (12, 12), (12, 13), (12, 14), (12, 15), (12, 16)):
        atk.px(x, y, "k")                            # roaring mouth
    frames = sheet({"idle": idle, "walk_a": wa, "walk_b": wb, "idle_b": breath, "pass_a": pa,
                    "pass_b": pb, "attack": atk.rows()})
    sprite("orc_chief", pal, frames, "Orc Chief (boss, 32x32): gold crown with cyan gems, bright moss face "
           "shaded on the right, red eyes, bone tusks, tan pauldrons, slate plate with stone shade, crimson "
           "cape, great axe. Idle: the head sinks into the shoulders. Attack: axe raised, roaring.", size=32)


_chief()


# ================================================================ NEW CREATURES
# Drawn at native size on the Cv canvas: shaded volumes (Cv.ell) for bodies, then hand-placed
# details (eyes, teeth, horns, claws). One pose function per creature returns each frame.

# ---------------------------------------------------------------- gloomwing (cave bat, harmless)
# Art review 2026-10-22 (rule 1, contrast on cave_floor): steel-grey wings over the purple
BAT = {"f": "db_steel", "F": "db_mauve", "D": "db_purple", "V": "db_plum", "w": "db_purple",
       "W": "db_indigo", "b": "db_mauve", "e": "db_rose", "x": "white", "p": "db_pink", "m": "db_crimson"}
_BAT_WINGS = {
    "mid": [(7, 8.5), (4, 5.8), (0.6, 6.6), (1.2, 11.2), (2.4, 9.8), (3.4, 12), (4.6, 10.4), (6.5, 12.5)],
    "mid2": [(7, 8.8), (4, 6.4), (0.6, 7.4), (1.2, 12), (2.4, 10.6), (3.4, 12.6), (4.6, 11), (6.5, 12.8)],
    "up": [(7, 9), (4.5, 4.5), (1.4, 1.2), (0.6, 5), (2.1, 5.4), (2.4, 8.2), (4, 7.6), (5, 10.6), (6.5, 12)],
    "down": [(7, 8.5), (3.6, 9), (1, 13.8), (2.8, 13), (3.6, 14.6), (4.8, 12.6), (5.6, 14), (6.8, 12.6)],
}


def gloomwing(pose):
    c = Cv(16)
    wing = {"idle": "mid", "idle_b": "mid2", "walk_a": "up", "walk_b": "down", "pass_a": "mid",
            "pass_b": "mid2", "attack": "up"}[pose]
    left = _BAT_WINGS[wing]
    for pts, side in ((left, "l"), ([(17 - x, y) for (x, y) in left], "r")):
        c.poly(pts, "w")
        # leading edge (the arm bone) and the lower membrane in shadow
        sx, sy = pts[0]
        px_, py_ = pts[1]
        tx, ty = pts[2]
        c.line(int(sx), int(sy), int(px_), int(py_), "b")
        c.line(int(px_), int(py_), int(tx), int(ty), "b")
        for y in range(16):
            for x in range(16):
                if c.get(x, y) == "w" and c.get(x, y + 1) == "." and y > py_:
                    c.px(x, y, "W")
    c.ell(8.5, 10.4, 2.5, 2.9, "fFDV")                 # body
    c.ell(8.5, 6.9, 2.9, 2.5, "fFDV")                  # head
    c.stamp(6, 3, ["f...F", "fp.fp"])                   # ears with pink insides
    c.px(10, 4, "F")
    c.px(7, 7, "e")
    c.px(9, 7, "e")                                     # glowing eyes
    c.px(8, 8, "D")
    c.px(7, 9, "x")
    c.px(10, 9, "x")                                    # tiny fangs
    c.stamp(7, 13, ["D.D", "D.D"])                       # hind claws resting on the ground
    if pose == "idle_b":
        c.px(8, 12, "D")
    if pose == "attack":
        c.stamp(7, 8, ["xmmx", ".mm."])                  # mouth wide open
        c.px(6, 7, "e")
    return c.rows()


sprite("gloomwing", BAT, sheet({p: gloomwing(p) for p in ORDER}),
       "Gloomwing (harmless cave bat): mauve fur lit from the top-left, indigo wing membranes with purple "
       "arm bones and night-dark trailing edges, rose eyes, tiny fangs, claws resting on the ground. "
       "Walk: wing flap up/down; attack: mouth wide open.")

# ---------------------------------------------------------------- mire toad (swamp, harmless)
# Art review 2026-10-22 (rule 1, contrast on marsh_grass): a warm ochre back, one value step up
TOAD = {"g": "db_tan", "G": "db_moss", "D": "db_olive", "K": "db_charcoal", "y": "db_peach",
        "Y": "db_tan", "Z": "db_bronze", "e": "gold_hi", "k": "outline", "m": "db_plum", "l": "db_lime", "r": "db_rose"}


def mire_toad(pose):
    c = Cv(16)
    c.ell(7.0, 11.0, 5.4, 3.4, "gGDK")                  # squat body
    c.ell(11.4, 10.2, 3.3, 2.7, "gGDK")                 # head
    c.ell(11.8, 13.0, 2.4, 1.1, "YZ")                   # throat, in shade under the jaw
    c.ell(11.2, 7.4, 1.8, 1.7, "gGD")                   # eye bump
    c.stamp(10, 7, ["ee", "ek"])                          # gold eye, dark pupil
    c.stamp(12, 11, ["mmm"])                            # wide mouth line
    c.px(11, 11, "m")
    for (x, y) in ((4, 9), (6, 8), (8, 9), (3, 11)):
        c.px(x, y, "l")                                  # lime warts on the back
    c.ell(4.0, 12.0, 2.5, 2.1, "gGDK")                  # big back thigh
    c.px(3, 11, "g")
    c.stamp(12, 12, ["DD"])                              # front leg
    c.px(13, 13, "D")
    legs = {
        "idle": ["..KDDDD...DDK...", "................"],
        "idle_b": ["..KDDDD...DDK...", "................"],
        "walk_a": [".KDDD......DDK..", "................"],
        "walk_b": ["...KDDDD.DDK....", "................"],
        "pass_a": ["..KDDD....DDK...", "................"],
        "pass_b": ["...KDDD...DDK...", "................"],
        "attack": ["..KDDDD....DDK..", "................"],
    }[pose]
    c.stamp(0, 14, legs)
    if pose == "idle_b":                                 # throat sac puffs out
        c.ell(12.2, 12.8, 2.6, 1.4, "yY")
        c.stamp(12, 11, ["mmm"])
    if pose == "attack":                                 # sticky tongue lashes out
        c.move(6, 14, 8, 16, 1, 0, smear=True)
        c.stamp(12, 11, ["mrrr"])
        c.px(15, 10, "r")
    return c.rows()


sprite("mire_toad", TOAD, sheet({p: mire_toad(p) for p in ORDER}),
       "Mire Toad (harmless swamp toad): squat moss-green body lit from the top-left, lime warts, "
       "peach throat and belly, gold eye on a raised bump, wide plum mouth. Idle: throat sac puffs. "
       "Walk: hind leg pushes; attack: rose tongue lashes out.")

# ---------------------------------------------------------------- thornling (forest, easy)
THORN = {"l": "db_lime", "g": "db_green", "G": "db_olive", "D": "db_darkolive", "K": "db_charcoal",
         "t": "db_tan", "T": "db_brown", "U": "db_umber", "y": "db_yellow", "k": "outline", "r": "db_crimson",
         "R": "db_rose"}


def thornling(pose):
    c = Cv(16)
    # twig legs first (behind the bush)
    legs = {
        "idle": ["....T...T.......", "...UU...UU......"],
        "idle_b": ["....T...T.......", "...UU...UU......"],
        "walk_a": ["...T.....T......", "..UU.....UU....."],
        "walk_b": [".....T.T........", ".....UUUU......."],
        "pass_a": [".....T..T.......", "....UU..UU......"],
        "pass_b": ["....T..T........", "...UU..UU......."],
        "attack": ["....T....T......", "...UU....UU....."],
    }[pose]
    c.stamp(0, 13, legs)
    c.ell(7.6, 7.8, 5.4, 5.0, "lgGD")                  # round thorny bush body
    c.ell(5.2, 4.8, 2.2, 1.9, "lgG")                    # leafy lobes on top (silhouette)
    c.ell(9.8, 4.2, 2.3, 1.9, "lgG")
    for (x, y) in ((2, 5), (1, 8), (3, 11), (7, 1), (12, 2), (13, 6), (13, 10)):
        c.px(x, y, "t")                                  # pale thorn tips poking out
    for (x, y) in ((3, 6), (2, 9), (12, 3), (12, 7)):
        c.px(x, y, "T")
    c.stamp(8, 7, ["KyKy", "KKKK"])                     # glowing eyes deep in the leaves
    c.stamp(9, 10, ["KK"])
    c.px(4, 8, "r")
    c.px(6, 11, "r")
    c.px(4, 7, "R")                                      # berries
    arm = ["TT", "..T", "..t"] if pose != "attack" else ["TTTt", "...."]
    c.stamp(12, 9, arm)                                  # twig arm with a thorn claw
    if pose == "idle_b":
        c.move(0, 7, 2, 14, 0, 1)                        # the crown of leaves settles 1 px
        c.stamp(8, 7, ["KyKy"])
    if pose == "attack":
        c.stamp(8, 7, ["KrKr"])                          # eyes flare red
        c.px(15, 8, "t")
        c.px(14, 8, "T")
    return c.rows()


sprite("thornling", THORN, sheet({p: thornling(p) for p in ORDER}),
       "Thornling (forest, easy): a walking bramble bush, lime-lit leaves shaded to olive, pale thorn tips "
       "poking out of the silhouette, crimson berries, two yellow eyes glowing in a dark hollow, twig legs "
       "and a twig arm with a thorn claw. Attack: the arm stabs forward, eyes flare red.")

# ---------------------------------------------------------------- shellback beetle (hills, easy)
BEETLE = {"c": "db_cyan", "t": "db_teal", "n": "db_navy", "N": "db_night", "w": "db_white",
          "h": "db_steel", "s": "db_slate", "S": "db_stone", "K": "db_charcoal", "e": "db_orange",
          "b": "db_peach", "B": "db_tan", "k": "outline"}


def shellback(pose):
    c = Cv(16)
    legs = {
        "idle": ["...s...s...s....", "..S....S....S..."],
        "idle_b": ["...s...s...s....", "..S....S....S..."],
        "walk_a": ["..s....s....s...", ".S.....S.....S.."],
        "walk_b": ["....s...s..s....", "...S...S...S...."],
        "pass_a": ["...s....s..s....", "...S....S..S...."],
        "pass_b": ["...s..s.....s...", "..S...S.....S..."],
        "attack": ["..s....s...s....", ".S.....S....S..."],
    }[pose]
    c.stamp(0, 13, legs)
    c.ell(12.3, 10.6, 2.3, 2.0, "hsSK")                # head
    c.ell(7.0, 9.2, 5.8, 4.1, "ctnN")                  # domed shell
    c.line(3, 7, 10, 6, "n")                            # wing-case seam
    c.px(4, 6, "w")
    c.px(5, 6, "c")
    c.px(3, 7, "c")                                      # glint from the top-left
    c.stamp(2, 12, ["SSSSSSSS"])                         # underside plate
    c.px(13, 10, "e")                                    # ember eye
    horn = ["...BB", "..bB.", ".bB.."] if pose != "attack" else ["....B", "...bB", "bbbB."]
    c.stamp(11, 7 if pose != "attack" else 8, horn)
    if pose == "idle_b":
        c.move(0, 12, 0, 12, 0, 1)                       # shell settles as it breathes
    if pose == "attack":
        c.move(0, 13, 10, 16, 1, 0, smear=True)          # head rams forward
    return c.rows()


sprite("shellback_beetle", BEETLE, sheet({p: shellback(p) for p in ORDER}),
       "Shellback Beetle (hills, easy): domed teal shell with a cyan-and-white glint top-left, navy seam "
       "and night shadow, stone head with an ember eye and a peach horn, six thin charcoal legs. "
       "Attack: horn lowered, head rams forward.")

# ---------------------------------------------------------------- rimewisp (snow, easy, ranged ice)
WISP = {"w": "db_white", "i": "db_ice", "c": "db_cyan", "s": "db_sky", "b": "db_blue", "n": "db_navy",
        "k": "outline"}


def rimewisp(pose):
    c = Cv(16)
    sway = {"idle": 0, "idle_b": 0, "walk_a": -1, "walk_b": 1, "pass_a": 0, "pass_b": 0, "attack": 0}[pose]
    # the tail of mist and ice that the spirit stands on (no floating: it touches the ground)
    c.poly([(5, 9), (11, 9), (9.6 + sway, 12), (8.6 + sway, 14.9), (7.4 + sway, 14.9), (6.4, 12)], "s")
    c.poly([(6, 9), (9, 9), (8.3 + sway, 12.5), (7.7 + sway, 14.4), (7.2, 12)], "c")
    c.ell(8.0, 6.6, 4.3, 4.0, "wics")                  # icy head/body
    for (x, y, ch) in ((3, 2, "i"), (4, 1, "w"), (8, 0, "w"), (8, 1, "i"), (12, 1, "w"), (11, 2, "i"),
                       (13, 4, "i"), (2, 5, "i")):
        c.px(x, y, ch)                                   # crystal shards crowning it
    c.stamp(6, 6, ["nb.nb"])                             # hollow eyes
    c.stamp(7, 8, ["bnb"])                               # little mouth
    if pose == "idle_b":
        c.px(8, 0, ".")
        c.px(12, 1, ".")
        c.px(11, 1, "w")                                 # shards shimmer
        c.px(9, 0, "w")
    if pose in ("walk_a", "pass_a"):
        c.px(2, 5, ".")
        c.px(2, 6, "i")
    if pose == "attack":
        c.stamp(7, 8, ["nnn"])
        c.stamp(12, 5, ["..w", ".wi", "wis", ".i."])   # shards thrown forward
        c.px(1, 4, "i")
    return c.rows()


sprite("rimewisp", WISP, sheet({p: rimewisp(p) for p in ORDER}),
       "Rimewisp (snow, easy, casts ice from range): a round spirit of frost, white and ice lit from the "
       "top-left shading to cyan and sky, a crown of ice shards, hollow navy eyes and mouth, standing on a "
       "tail of mist that touches the ground. Walk: the tail sways; attack: shards flung forward.")

# ---------------------------------------------------------------- bog lurker (swamp, medium)
# Art review 2026-10-22 (rule 1): one value step up off the marsh grass
LURK = {"g": "db_tan", "G": "db_moss", "D": "db_bronze", "K": "db_umber", "y": "db_yellow",
        "k": "outline", "t": "db_tan", "T": "db_brown", "l": "db_lime", "L": "db_green", "m": "db_charcoal",
        "h": "db_tan"}


def bog_lurker(pose):
    c = Cv(16)
    legs = {
        "idle": ["....DD..DD......", "...KKK..KKK....."],
        "idle_b": ["....DD..DD......", "...KKK..KKK....."],
        "walk_a": ["...DD....DD.....", "..KKK....KKK...."],
        "walk_b": [".....DDDD.......", ".....KKKKK......"],
        "pass_a": [".....DD.DD......", "....KKK.KKK....."],
        "pass_b": ["....DD.DD.......", "...KKK.KKK......"],
        "attack": ["...DD...DD......", "..KKK...KKK....."],
    }[pose]
    c.stamp(0, 13, legs)
    for (x, top) in ((3, 1), (5, 0), (8, 1)):
        c.rect(x, top + 2, x, 5, "t")                    # reeds growing from its back
        c.rect(x, top, x, top + 1, "T")                  # cattail heads
    c.ell(7.4, 8.4, 5.2, 5.0, "gGDK")                  # hunched mound of mud
    c.ell(10.2, 7.0, 2.8, 2.4, "gGDK")                 # head pushing out of the mound
    c.stamp(9, 6, ["yKy"])                               # yellow eyes
    c.stamp(9, 8, ["mmmm"])                              # dark maw
    c.px(10, 9, "l")
    c.px(10, 10, "L")                                    # slime drip
    c.px(3, 7, "l")
    c.px(5, 5, "L")                                      # algae on the lit side
    arm = ["...GG", "..GD.", ".GD..", "Dk..."] if pose != "attack" else ["GGGDD", "...Dk", ".....", "....."]
    c.stamp(10, 10 if pose != "attack" else 9, [r[::-1] for r in arm] if pose != "attack" else arm)
    if pose == "idle_b":
        c.move(0, 9, 3, 14, 0, 1)                        # the mound sags as it breathes
    if pose == "attack":
        c.stamp(9, 8, ["mKKm"])
    return c.rows()


sprite("bog_lurker", LURK, sheet({p: bog_lurker(p) for p in ORDER}),
       "Bog Lurker (swamp, medium): a hunched mound of living mud lit moss-green from the top-left and "
       "sinking to umber and plum, tan reeds growing from its back, yellow eyes above a dark maw dripping "
       "lime slime, a long clawed arm. Idle: the mound sags; attack: the claw swipes forward.")

# ---------------------------------------------------------------- stonejaw (cave, medium)
STONE = {"H": "grey_hi", "h": "db_slate", "s": "db_stone", "K": "db_charcoal", "e": "eye_red",
         "E": "db_orange", "b": "db_peach", "B": "db_tan", "k": "outline", "m": "db_moss"}


def stonejaw(pose):
    c = Cv(16)
    feet = {
        "idle": "..K..K..K..K....",
        "idle_b": "..K..K..K..K....",
        "walk_a": ".K..K..K..K.....",
        "walk_b": "...K..K..K..K...",
        "pass_a": ".K...K.K...K....",
        "pass_b": "...K.K...K.K....",
        "attack": ".K..K..K...K....",
    }[pose]
    c.stamp(0, 14, [feet.replace("K", "s")])
    c.stamp(0, 13, ["..s..s..s..s...."])
    for i, (cx, cy, rx, ry) in enumerate(((2.4, 11.4, 1.9, 1.9), (5.4, 10.8, 2.2, 2.5), (8.7, 10.2, 2.4, 2.9))):
        c.ell(cx, cy, rx, ry, "HhsK")                   # rock-plated segments
        c.line(int(cx + rx) - 1, int(cy) - 1, int(cx + rx) - 1, int(cy + ry) - 1, "K")   # seam
    c.ell(12.2, 8.8, 2.9, 2.8, "HhsK")                 # big armoured head
    c.px(5, 9, "m")
    c.px(8, 8, "m")                                      # moss on the plates
    c.px(3, 10, "m")
    c.stamp(12, 8, ["eE"])                               # glowing eye
    jaws = ["..BB", "..bB", "..B.", ".bB."] if pose != "attack" else ["...BB", "....B", ".....", "...bB"]
    c.stamp(11, 9, jaws)
    if pose == "idle_b":
        c.px(13, 8, "e")
        c.px(12, 8, "K")                                 # the eye flickers
    if pose == "attack":
        c.move(6, 13, 9, 16, 1, 0, smear=True)
    return c.rows()


sprite("stonejaw", STONE, sheet({p: stonejaw(p) for p in ORDER}),
       "Stonejaw (cave, medium): a crawler of rock-plated segments lit grey from the top-left, charcoal "
       "undersides, moss on its plates, a heavy head with a red-orange eye and peach mandibles, many "
       "short legs rippling while it walks. Attack: mandibles gape and snap forward.")

# ---------------------------------------------------------------- ashen ghoul (dungeon, medium)
GHOUL = {"W": "db_ice", "w": "db_steel", "a": "db_mauve", "A": "db_slate",   # Art Pass 3.1: paler ash, off the dungeon slabs (A6)
          "K": "db_charcoal",
         "e": "db_cyan", "k": "outline", "t": "db_umber", "T": "db_plum", "b": "bone_hi", "B": "bone",
         "m": "db_night"}
def ashen_ghoul(pose):
    c = Cv(16)
    legs = {
        "idle": ["....aA..aA......", "...AAK.AAK......"],
        "idle_b": ["....aA..aA......", "...AAK.AAK......"],
        "walk_a": ["...aA....aA.....", "..AAK...AAK....."],
        "walk_b": [".....aAaA.......", ".....AAAAK......"],
        "pass_a": [".....aAaA.......", "....AAK.AAK....."],
        "pass_b": ["....aA.aA.......", "...AAK.AAK......"],
        "attack": ["...aA....aA.....", "..AAK...AAK....."],
    }[pose]
    c.stamp(0, 13, legs)
    c.ell(7.4, 10.0, 4.4, 3.2, "WwaA")                 # hunched torso
    c.stamp(5, 11, ["tTtTt", ".tTt."])                  # torn loincloth
    c.ell(9.0, 5.0, 3.4, 3.2, "WwaA")                  # bald skull-like head, pushed forward
    c.stamp(7, 4, ["KK.KK"])                              # sunken sockets
    c.stamp(7, 5, ["Ke.Ke"])                              # cyan death-glow eyes
    c.stamp(8, 7, ["bmbmb"])                              # bared teeth
    c.stamp(1, 8, [".ww", "wa.", "aA.", "BB.", "B.B"])   # long left arm, bone claws
    if pose != "attack":
        c.stamp(12, 8, ["ww.", ".aw", ".Aa", ".BB", "B.B"])
    if pose == "idle_b":
        c.move(1, 8, 5, 13, 0, 1)                         # the head sags on its neck
    if pose == "attack":
        c.stamp(11, 7, ["wwaa.", "..AaB", "...BB", "....B"])   # arm lunges forward, claws out
        c.stamp(8, 7, ["bmmmb"])
    return c.rows()


sprite("ashen_ghoul", GHOUL, sheet({p: ashen_ghoul(p) for p in ORDER}),
    "Ashen Ghoul (dungeon, medium undead): hunched ash-grey body lit steel from the top-left and "
    "shading to stone, a bald skull-like head with cyan death-glow eyes in dark sockets, bared bone "
    "teeth, long arms ending in bone claws, torn umber loincloth. Attack: lunges with its claws.")

# ---------------------------------------------------------------- glacier brute (snow, hard)
BRUTE = {"w": "db_white", "i": "db_ice", "s": "db_steel", "S": "db_mauve", "n": "db_indigo",
         "c": "db_cyan", "C": "db_sky", "B": "db_blue", "y": "db_yellow", "k": "outline", "t": "db_white",
         "m": "db_night"}


def glacier_brute(pose):
    c = Cv(16)
    legs = {
        "idle": ["...sSn..sSn.....", "..nnn...nnn....."],
        "idle_b": ["...sSn..sSn.....", "..nnn...nnn....."],
        "walk_a": ["..sSn....sSn....", ".nnn.....nnn...."],
        "walk_b": ["....sSnsSn......", "....nnnnnn......"],
        "pass_a": ["....sSn.sSn.....", "...nnn..nnn....."],
        "pass_b": ["...sSn.sSn......", "..nnn..nnn......"],
        "attack": ["..sSn....sSn....", ".nnn.....nnn...."],
    }[pose]
    c.stamp(0, 13, legs)
    c.ell(7.6, 8.6, 6.2, 4.8, "wisS")                  # massive shaggy torso
    c.ell(8.6, 5.4, 3.0, 2.6, "wisS")                  # small head sunk between the shoulders
    c.ell(9.4, 6.2, 2.4, 1.9, "sSn")                    # dark face under the fur
    c.stamp(1, 2, ["..c", ".cC", "cCB"])                 # ice crystals on the left shoulder
    c.stamp(11, 1, ["c..", "Cc.", "BCc"])                # and on the right
    c.stamp(8, 5, ["iiii"])                              # heavy fur brow
    c.stamp(8, 6, ["nyny"])                              # yellow eyes under it
    c.px(8, 7, "t")
    c.px(11, 7, "t")                                     # tusks
    c.stamp(9, 7, ["mm"])
    c.stamp(0, 9, ["..ii", ".isS", "isSn", ".nn."])   # heavy fists hanging low
    c.stamp(12, 9, ["ii..", "isS.", "sSSn", ".nn."])
    if pose == "idle_b":
        c.move(0, 5, 1, 15, 0, 1)                         # shoulders heave
    if pose == "attack":
        for y in range(9, 13):
            for x in range(12, 16):
                c.clear(x, y)
        c.stamp(11, 2, ["..ii", ".isS", "isSn", "Snn."])   # right fist raised to slam
        c.stamp(9, 7, ["mm"])
        c.stamp(8, 6, ["nyny"])
    return c.rows()


sprite("glacier_brute", BRUTE, sheet({p: glacier_brute(p) for p in ORDER}),
       "Glacier Brute (snow, hard): a hulking shaggy giant, white fur lit from the top-left shading to "
       "steel and mauve, ice crystals growing on both shoulders, a small head sunk low with yellow eyes "
       "under an indigo brow and white tusks, fists hanging to the knees. Attack: fist raised to slam.")

# ---------------------------------------------------------------- hollow wraith (dungeon, hard, ranged death)
WRAITH = {"p": "db_purple", "P": "db_plum", "N": "db_night", "V": "db_black", "h": "db_mauve",
          "e": "db_cyan", "o": "db_pink", "O": "db_rose", "b": "bone", "k": "outline", "w": "db_white"}


def hollow_wraith(pose):
    c = Cv(16)
    hem = {
        "idle": ["..PN.PN.PN.PN...", "...N..N..N..N..."],
        "idle_b": ["..PN.PN.PN.PN...", "...N..N..N..N..."],
        "walk_a": [".PN.PN.PN.PN....", "..N..N..N..N...."],
        "walk_b": ["...PN.PN.PN.PN..", "....N..N..N..N.."],
        "pass_a": ["..PNPN..PNPN....", "...N.N...N.N...."],
        "pass_b": ["...PN.PNPN.PN...", "....N..NN..N...."],
        "attack": ["..PN.PN.PN.PN...", "...N..N..N..N..."],
    }[pose]
    c.stamp(0, 13, hem)                                  # tattered hem brushing the ground
    c.poly([(2.5, 13), (4, 6), (11.5, 6), (13.5, 13)], "P")
    c.ell(8.0, 9.6, 5.0, 4.4, "ppPN")                  # the cloak's body
    c.ell(7.6, 4.8, 3.6, 3.8, "ppPN")                  # hood
    for (x, y) in ((5, 2), (4, 3), (6, 1)):
        c.px(x, y, "h")                                  # rim light on the hood
    c.ell(8.6, 5.6, 2.1, 2.0, "V")                      # the empty face
    c.stamp(7, 5, ["e.e"])                               # cyan eyes in the void
    c.stamp(11, 8, ["bb", ".b"])                         # skeletal hand
    c.stamp(12, 10, ["oO", "OP"])                        # soul lantern held low
    c.px(12, 10, "w")
    if pose == "idle_b":
        c.stamp(12, 10, ["Oo", "OP"])                     # the lantern pulses
        c.px(7, 5, "V")
        c.px(7, 6, "e")
    if pose == "attack":
        c.stamp(11, 7, ["bbb", "..b"])
        c.stamp(13, 5, ["wo", "oO"])                      # lantern raised, the curse flies
        for (x, y) in ((12, 10), (13, 10), (12, 11), (13, 11)):
            c.px(x, y, "P")
    return c.rows()


sprite("hollow_wraith", WRAITH, sheet({p: hollow_wraith(p) for p in ORDER}),
       "Hollow Wraith (dungeon, hard, casts death from range): a tall hooded cloak with nothing inside, "
       "mauve-lit folds sinking to plum and night, a black void face with two cyan eyes, a bony hand "
       "holding a pink soul lantern, a tattered hem brushing the ground. Attack: the lantern is raised.")

# ---------------------------------------------------------------- mire matriarch (swamp boss, 32x32)
MATRI = {"g": "db_moss", "G": "db_olive", "D": "db_darkolive", "K": "db_charcoal", "y": "db_peach",
         "Y": "db_tan", "Z": "db_bronze", "e": "gold_hi", "k": "outline", "m": "db_plum", "l": "db_lime",
         "r": "db_crimson", "R": "db_rose", "s": "db_peach", "w": "db_white", "q": "db_ice", "c": "db_cyan",
         "t": "db_rose"}


def mire_matriarch(pose):
    c = Cv(32)
    feet = {
        "idle": ([(4, 27, 9)], [(19, 27, 22)]),
        "idle_b": ([(4, 27, 9)], [(19, 27, 22)]),
        "walk_a": ([(1, 27, 6)], [(20, 27, 24)]),
        "walk_b": ([(7, 27, 12)], [(17, 27, 20)]),
        "pass_a": ([(5, 27, 10)], [(18, 27, 21)]),
        "pass_b": ([(3, 27, 8)], [(19, 27, 23)]),
        "attack": ([(4, 27, 9)], [(21, 27, 25)]),
    }[pose]
    for group in feet:
        for (x0, y, x1) in group:
            c.rect(x0, y, x1, y + 1, "D")
            c.rect(x0, y + 2, x1, y + 2, "K")
            for x in range(x0, x1 + 1, 2):
                c.px(x, y + 2, "K")
    c.ell(14.0, 19.0, 12.6, 9.0, "gGDK")               # enormous body
    c.ell(22.0, 17.4, 7.6, 5.8, "gGDK")                # broad head
    c.ell(22.0, 24.6, 6.4, 2.6, "yYZ")                 # pale throat and belly, in shade
    c.ell(7.6, 23.2, 5.4, 4.4, "gGDK")                 # back thigh
    c.ell(23.4, 11.6, 3.4, 3.1, "gGD")                 # eye mound
    c.stamp(22, 10, [".ee", "eeK", "eKK"])               # big gold eye, dark pupil
    c.stamp(19, 19, ["..mmmmmmmmmm", "mm"])              # wide mouth across the head
    for (x, y) in ((6, 14), (10, 12), (14, 11), (8, 17), (4, 19), (16, 14), (12, 16)):
        c.px(x, y, "l")                                  # lime warts across the back
    # a crown of bog fungus on her back
    for (x, cap) in ((7, 9), (11, 7), (15, 8)):
        c.rect(x, cap + 2, x + 1, cap + 3, "s")
        c.stamp(x - 1, cap, [".RR.", "rrrr"])
        c.px(x - 1, cap + 1, "R")
    c.stamp(18, 13, [".wq", "wqc", "qc."])               # the mire pearl set in her brow
    c.px(24, 21, "Y")
    if pose == "idle_b":
        c.ell(23.0, 24.2, 6.8, 3.2, "yYZ")             # throat sac swells
        c.stamp(19, 19, ["..mmmmmmmmmm", "mm"])
    if pose == "attack":
        c.stamp(21, 19, ["mmmmmmmmmm", "mmttttttRR", ".mmmmmmmm."])   # maw gapes, tongue out
        c.stamp(22, 10, [".ee", "KKK", "eKK"])
    return c.rows()


sprite("mire_matriarch", MATRI, sheet({p: mire_matriarch(p) for p in ORDER}),
       "Mire Matriarch (swamp boss, 32x32): a colossal bog toad, moss-green hide lit from the top-left "
       "and sinking to dark olive and charcoal, lime warts, a crown of crimson bog fungus on her back, "
       "a glowing mire pearl set in her brow, 2x2 gold eye, peach throat. Idle: throat sac swells; "
       "attack: the maw gapes with the tongue out.", size=32)

# ---------------------------------------------------------------- hoarfrost wyrm (snow boss, 32x32)
WYRM = {"w": "db_white", "i": "db_ice", "s": "db_steel", "S": "db_mauve", "n": "db_indigo",
        "c": "db_cyan", "C": "db_sky", "B": "db_blue", "N": "db_navy", "y": "gold_hi", "k": "outline",
        "t": "bone_hi", "m": "db_night", "p": "db_ice"}


def hoarfrost_wyrm(pose):
    c = Cv(32)
    legs = {  # (x, top) of each leg: back pair then front pair
        "idle": (6, 11, 19, 23), "idle_b": (6, 11, 19, 23), "walk_a": (4, 13, 17, 25),
        "walk_b": (8, 9, 21, 21), "pass_a": (7, 10, 20, 22), "pass_b": (5, 12, 18, 24),
        "attack": (5, 11, 21, 25),
    }[pose]
    for i, x in enumerate(legs):
        far = i in (1, 3)
        top, mid, low = ("S", "n", "m") if far else ("s", "S", "n")
        c.rect(x, 23, x + 2, 27, mid)
        c.rect(x, 23, x, 26, top)
        c.rect(x + 2, 25, x + 2, 27, low)
        c.stamp(x - 1, 28, ["tnnn"] if not far else ["nnnn"])   # claws
    # tail sweeping back and down
    c.poly([(9, 17), (4, 18), (1.2, 22), (2.4, 25.6), (4.2, 22.4), (8, 22)], "s")
    c.line(2, 22, 5, 18, "i")
    # folded wings rising behind the back
    c.poly([(10, 15), (12, 5), (15, 2.5), (16.5, 8), (19.5, 5), (20, 14)], "n")
    c.poly([(11.4, 14), (13, 6.4), (15, 4), (15.8, 9.6), (18.6, 7), (18.6, 13.6)], "B")
    c.line(15, 3, 11, 15, "C")
    c.line(19, 6, 16, 14, "C")
    c.ell(15.0, 19.6, 9.4, 6.0, "wisS")                # long body
    c.ell(14.8, 22.8, 7.2, 2.4, "ipC")                  # pale belly scales
    c.ell(23.0, 14.6, 3.0, 5.0, "wisS")                # neck rising
    c.ell(25.4, 9.6, 3.8, 3.0, "wisS")                 # skull
    c.ell(28.6, 11.0, 2.8, 1.8, "wisS")                # long reptile snout
    c.poly([(9, 18), (4, 19.5), (0.6, 23.5), (1.4, 25.4), (4.6, 22.6), (9, 23)], "s")   # tail over the flank
    c.line(1, 23, 6, 20, "i")
    c.stamp(3, 20, ["c", "w"])
    c.stamp(6, 19, ["c"])
    c.stamp(20, 5, ["cc..", ".cCC", "...C"])            # swept-back ice horns
    c.stamp(23, 4, ["c..", ".cC", "..C"])
    c.stamp(25, 8, ["yy", "ny"])                        # 2x2 gold eye
    c.stamp(27, 12, ["nnnn", ".t.t"])                   # jaw line and fangs
    for (x, y) in ((9, 14), (12, 13), (16, 13), (19, 14), (21, 12)):
        c.px(x, y, "c")                                  # frost spines along the back
        c.px(x, y - 1, "w")
    if pose == "idle_b":
        c.stamp(29, 10, ["i", "w"])                      # a puff of frost at the nostrils
    if pose == "attack":
        c.move(3, 14, 21, 32, 1, -1)                     # head rears forward
        c.stamp(27, 11, ["mmmm", "tmmt"])                 # jaws open
        c.stamp(29, 13, ["iw", "wi"])
    return c.rows()


sprite("hoarfrost_wyrm", WYRM, sheet({p: hoarfrost_wyrm(p) for p in ORDER}),
       "Hoarfrost Wyrm (snow boss, 32x32): a long four-legged ice drake, white hide lit from the "
       "top-left sinking to steel and mauve, pale ice belly scales, indigo-and-blue folded wings with "
       "cyan ribs, frost spines, swept-back ice horns, 2x2 gold eye, bone fang. Idle: frost puffs from "
       "the nostrils; attack: the head rears with jaws open.", size=32)


# ---------------------------------------------------------------- sandcoil (desert, medium)
COIL = {"p": "db_peach", "t": "db_tan", "T": "db_brown", "U": "db_umber", "P": "db_plum",
        "y": "db_yellow", "r": "db_rose", "K": "db_charcoal", "k": "outline", "b": "db_bronze"}


def sandcoil(pose):
    base = [
        "................",
        "................",
        "..........ttt...",
        ".........ptttTT.",
        ".........pttyKTT",
        "..........TUUUU.",
        ".........ptT....",
        "........ptT.....",
        "........ptU.....",
        "...pptttttTU....",
        "..pttUtttUtTU...",
        "..UUUUUUUUUUUU..",
        ".pptttUttttUtTU.",
        ".ttUttttUttttTU.",
        "..TTTTTTTTTTTU..",
        "................",
    ]
    c = Cv.of(base)
    c.stamp(10, 2, ["bb"])                               # bronze brow scales
    # slither: the coils slide under the still head (rows 9-14)
    sh = {"idle": 0, "idle_b": 0, "walk_a": -1, "walk_b": 1, "pass_a": 0, "pass_b": 0, "attack": 0}[pose]
    if sh:
        c.move(12, 15, 0, 16, sh, 0)
        c.move(9, 11, 0, 16, -sh, 0)
        c.stamp(8, 8, ["ptU"])                           # keep the neck joined to the coil
    if pose in ("pass_a", "pass_b"):
        c.recolor("U", "t", keep=lambda x, y: y in (10, 12, 13))
        c.recolor("t", "U", keep=lambda x, y: (y in (12, 13) and x % 4 == (1 if pose == "pass_a" else 3))
                  or (y == 10 and x % 4 == 2))           # the bands ripple along the coil
    if pose == "idle_b":
        c.stamp(14, 5, ["r", ".r"])                      # the tongue flicks
    if pose == "attack":
        c.move(2, 9, 8, 16, 1, 1)                        # head strikes forward and down
        c.stamp(8, 8, ["ptT"])
        c.stamp(9, 7, ["pt"])
        c.stamp(12, 6, ["KKK", ".r."])                   # jaws open
    return c.rows()


sprite("sandcoil", COIL, sheet({p: sandcoil(p) for p in ORDER}),
       "Sandcoil (desert, medium): a coiled sand serpent, peach and tan lit from the top-left sinking to "
       "brown and umber, dark umber bands, a raised neck with a pale throat, a wedge head with bronze brow "
       "scales and a yellow slit eye. Walk: the coils slide; idle: the tongue flicks; attack: the head "
       "strikes forward with jaws open.")

# ---------------------------------------------------------------- scorchback (desert, hard)
SCORCH = {"o": "db_orange", "t": "db_tan", "T": "db_brown", "U": "db_umber", "P": "db_plum",
          "y": "db_yellow", "Y": "db_tan", "c": "db_crimson", "K": "db_charcoal", "k": "outline",
          "w": "db_white", "B": "db_bronze"}


def scorchback(pose):
    c = Cv(16)
    legs = {
        "idle": ["...TU....TU.....", "..UUK...UUK....."],
        "idle_b": ["...TU....TU.....", "..UUK...UUK....."],
        "walk_a": ["..TU......TU....", ".UUK......UUK..."],
        "walk_b": ["....TU..TU......", "...UUK.UUK......"],
        "pass_a": ["...TU...TU......", "..UUK..UUK......"],
        "pass_b": ["....TU...TU.....", "...UUK..UUK....."],
        "attack": ["..TU.....TU.....", ".UUK.....UUK...."],
    }[pose]
    c.stamp(0, 13, legs)
    c.poly([(0.6, 12.4), (3.5, 9.8), (4.2, 12.2)], "T")   # tail dragging behind
    c.line(1, 12, 3, 11, "U")
    c.ell(6.8, 10.2, 4.8, 2.9, "BTUP")                 # heavy low body
    c.stamp(4, 12, ["YYYYYY"])                           # pale belly
    c.ell(12.9, 8.9, 2.7, 2.0, "tBTU")                 # blunt head, turned to the light
    c.line(10, 8, 10, 11, "U")                           # neck fold between head and body
    c.stamp(12, 10, ["UUUP"])                            # jaw line
    c.px(13, 8, "y")
    c.px(14, 8, "K")                                     # ember eye
    c.px(15, 9, "U")                                     # nostril at the snout tip
    ridge = [(4, 7), (6, 6), (8, 6), (10, 7)]
    for i, (x, y) in enumerate(ridge):                   # glowing spine plates
        c.px(x, y, "y" if i % 2 == 0 else "o")
        c.px(x, y + 1, "o")
        c.px(x + 1, y + 1, "c")
    if pose == "idle_b":
        for i, (x, y) in enumerate(ridge):               # the plates pulse with heat
            c.px(x, y, "o" if i % 2 == 0 else "y")
    if pose == "attack":
        c.move(6, 13, 10, 16, 1, 0, smear=True)          # head snaps forward
        c.stamp(13, 10, ["cc", ".y"])                    # a lick of flame in the open maw
        c.px(15, 9, "y")
    return c.rows()


sprite("scorchback", SCORCH, sheet({p: scorchback(p) for p in ORDER}),
       "Scorchback (desert, hard): a heavy low lizard, orange and tan lit from the top-left sinking to "
       "brown and umber, a pale peach belly, a row of glowing yellow-orange spine plates with crimson "
       "roots, a blunt head with an ember eye, a dragging tail. Idle: the plates pulse; attack: the head "
       "snaps forward with a lick of flame.")


# ================================================================ corpses (one per monster)
# Each monster leaves its own body (you can tell what died), lying on the ground in its
# palette over a small dark pool. Category "effects": corpse_<monster>.
BLOOD = {"r": "red_lo", "R": "red"}
ICHOR = {"r": "db_darkolive", "R": "db_olive"}          # swamp things bleed bog water
FROST = {"r": "db_navy", "R": "db_sky"}                  # ice creatures leave meltwater
DUST = {"r": "db_stone", "R": "db_slate"}                # undead crumble to ash


def corpse(sid, pal, rows, notes, pool=BLOOD, size=16):
    grid = ["." * size] * (size - len(rows)) + rows
    p = {**pal, **pool}
    sprite("corpse_" + sid, p, [grid], notes, size=size, cat="effects")


corpse("rat", RAT, [
    "......p..p......",
    "....hGGGGGhq....",
    "..pGGGGGGGGGGk..",
    ".p..uuGGGGuubb..",
    "..rRRuuuuuuRRr..",
    "...rRRRRRRRRr...",
    "................",
], "Dead rat on its back, feet up, pink tail, small pool.")

corpse("wolf", WOLF, [
    "........F.F.....",
    "...hhhhhfffhh...",
    ".hfffffffffcck..",
    "..FFFFFFFFFFcr..",
    ".DD.D.rRRD..DD..",
    "...rRRRRRRRRr...",
    "................",
], "Dead wolf lying on its side, legs out, tongue out, pool under it.")

corpse("goblin", GOB, [
    "..........s.....",
    ".....gGGD..v....",
    "..tTttgkkD..v...",
    ".GtTTTTDDD...v..",
    "..rRRRRrZZ......",
    "...rRRRRRr......",
    "................",
], "Dead goblin face down in its rag tunic, dropped spear beside it.")

corpse("goblin_warchief", GOBC, [
    "..h.......s.....",
    "..hHHHgGD.sS....",
    "..CCcCgkkD.v....",
    ".GCCCCCDDD..v...",
    "..rRRRRrZZ......",
    "...rRRRRRr......",
    "................",
], "Dead goblin warchief face down in its crimson tunic, the horned helm rolled aside, cleaver beside it.")

corpse("orc", ORC, [
    ".........sSn....",
    "...gggGD..nn....",
    ".AAgkkGD........",
    ".aaaaaaaazGG....",
    "..zttttttzrRr...",
    "...rRRRRRRRRr...",
    "................",
], "Dead orc in slate armour, horned helm fallen off, pool under it.")

corpse("skeleton", SKEL, [
    "......WWB.......",
    "....WkkBkb......",
    "..bWWBBBbbW.....",
    ".B.bWbWbWb.BB.m.",
    "..BB.bb..bB..mM.",
    "................",
    "................",
], "Collapsed skeleton: skull on top of a pile of bones, sword on the ground.")

corpse("gloomwing", BAT, [
    "................",
    ".....fp..fp.....",
    "..bwwFffffFwwb..",
    ".bwWwFeDeFDwWwb.",
    "..W.WDDDDDW.W...",
    "...rRRRRRRr.....",
    "................",
], "Dead gloomwing lying with its wings spread flat, eyes dull.")

corpse("mire_toad", TOAD, [
    "................",
    "......gggg......",
    "...ggGGGGGGgk...",
    "..DyyYYyyYYGDD..",
    ".K.DD.rRR..DD.K.",
    "...rRRRRRRRr....",
    "................",
], "Dead mire toad belly-up, legs splayed, in a puddle of bog water.", pool=ICHOR)

corpse("thornling", THORN, [
    "....t....t......",
    "..lggGgglgt.....",
    ".tgGGrGGGGGt....",
    "..GDKKKDDGDTT...",
    "..rRRDDRRRUUt...",
    "...rRRRRRr......",
    "................",
], "Dead thornling: a flattened heap of bramble with dim eyes, twig arm snapped off.", pool=ICHOR)

corpse("shellback_beetle", BEETLE, [
    "................",
    "....K..K..K.....",
    "...SSSSSSSSs....",
    "..SctttttnnSsK..",
    "..nttnnnnNNSeB..",
    "...rRRRRRRRr....",
    "................",
], "Dead shellback beetle on its back, legs curled in the air.")

corpse("rimewisp", WISP, [
    "................",
    "....w.....i.....",
    "...icci.wic.....",
    "..sCcsbnbcs.i...",
    ".rRcsscsccRr....",
    "..rRRRRRRRr.....",
    "................",
], "Dead rimewisp: a heap of broken ice shards melting into a pool.", pool={"r": "db_navy", "R": "db_sky", "C": "db_sky"})

corpse("bog_lurker", LURK, [
    "...T....T.......",
    "....t..t..t.....",
    "..ggGGGGGGgG....",
    ".gGGDmmmmDDGD...",
    "..rRDDKKDDRRr...",
    "...rRRRRRRRr....",
    "................",
], "Dead bog lurker collapsed into a flat pile of mud, reeds still standing.", pool=ICHOR)

corpse("stonejaw", STONE, [
    "................",
    "..........BB....",
    "..HhHhHHhhHhB...",
    ".hssshsssshhKk..",
    "..K.K.K.K.K.Kr..",
    "...rRRRRRRRRr...",
    "................",
], "Dead stonejaw: a row of cracked rock plates, mandibles open.")

corpse("sandcoil", COIL, [
    "................",
    "..........ttT...",
    "...pptttttUyKT..",
    "..pttUtttUtTTUK.",
    ".ttUttttUttTU.r.",
    "..TTTTrRRRTTU...",
    "...rRRRRRRRr....",
    "................",
], "Dead sandcoil: the serpent stretched out limp, head on the sand, tongue hanging out.")

corpse("scorchback", SCORCH, [
    "................",
    "...U..U.........",
    "..UUK.UUK.......",
    "..YYYYYYYYtTT...",
    ".TBBTTTTTTTyKU..",
    "UTTUUcUcUcUUUP..",
    "...rRRRRRRRRr...",
    "................",
], "Dead scorchback on its back, legs up, its spine plates gone dark.")

corpse("ashen_ghoul", GHOUL, [
    "................",
    "......WWw.......",
    "..BwwwwKewtT....",
    ".BBaawwKKaaTt...",
    "..AArRAAAAaRr...",
    "...rRRRRRRRr....",
    "................",
], "Dead ashen ghoul crumbling into grey ash.", pool=DUST)

corpse("glacier_brute", BRUTE, [
    "......c...C.....",
    "..iwwwwwiiiC....",
    ".wwiiisSnyiiS...",
    "sSiiisSSSSSnSS..",
    ".nrRiSSSSSSRRn..",
    "..rRRRRRRRRRr...",
    "................",
], "Dead glacier brute face down, shoulder crystals cracked, meltwater pool.", pool=FROST)

corpse("hollow_wraith", WRAITH, [
    "................",
    ".......h........",
    ".....hpppP......",
    "...PpPVVpPPN.oO.",
    "..NPPPPPPPPNN.P.",
    "..rRRRRRRRRRr...",
    "................",
], "Dead hollow wraith: an empty cloak lying flat, its soul lantern gone dark beside it.", pool=DUST)

corpse("orc_chief", {k: v for k, v in json.load(open("tools/art/orc_chief_base.json", encoding="utf-8"))["palette"].items() if k != "."}, [
    "................................",
    "..................yyYYy.........",
    "..................yryry.........",
    ".......gggggggGGD..tttt.........",
    ".....cgggeGGGeGGDD.......MMmm...",
    "....ccgggGWGGGWGGDD..wtwtwMMmM..",
    "...cccffffGkkkkGGffff.....MMM...",
    "..ccccfAAAAAAAAAAAAAff..........",
    "..ccccAaaaaaayyaaaaaA.tttt......",
    "...xxXAaaaaaayyaaaaaAXXtttx.....",
    "....xXXttttttttttttXXXXXXx......",
    ".....xxXXXXXXXXXXXXXXXXxx.......",
    "................................",
], "Dead Orc Chief (32x32): the boss lying on his back, crown fallen off beside his head, great axe dropped.",
    pool={"x": "red_lo", "X": "red"}, size=32)

corpse("mire_matriarch", MATRI, [
    "................................",
    ".........R.r......R.r...........",
    "........rrrr.....rrrr...........",
    "..........ss......ss............",
    ".......ggggggggggggggggggg......",
    ".....ggGGlGGGGGGGGlGGGGGGGGgg...",
    "....gGGGGGGGGGGGGGGGGGGGGekGGD..",
    "...gGGGGyyyyyyyyyyyYYYYGGGGGDD..",
    "..DDGGGyyyyyyyYYYYYYYYZGmmmmD...",
    ".DD..DDrRRRRRRRRRRRRRRRDD...DD..",
    "....rrRRRRRRRRRRRRRRRRRRRrr.....",
    "......rrrrrrrrrrrrrrrrrr........",
    "................................",
], "Dead Mire Matriarch (32x32): the giant toad sprawled flat, fungus crown wilted, in a wide bog pool.",
    pool=ICHOR, size=32)

corpse("hoarfrost_wyrm", WYRM, [
    "................................",
    "..................c.............",
    "......nBBn.......cC..c..........",
    ".....nBCBBn....iiwwwiiiC........",
    "....iwwiiwiiiiiwwwyniiiisk......",
    "..ssiiiiiiiiiiiisssSSnnt........",
    ".sS.ssppppppppppppSS............",
    "..rR.tnnn..tnnn.rRRRr...........",
    "...rRRRRRRRRRRRRRRRRRRr.........",
    ".....rrrrrrrrrrrrrrrr...........",
    "................................",
], "Dead Hoarfrost Wyrm (32x32): the ice drake lying on its side, wings folded, in a meltwater pool.",
    pool=FROST, size=32)


# ================================================================ Frayed Ruins (D-068, levels 60-100)
# The Weaver's old loom-halls, where the world's threads come loose. Everything here is
# bound, spun or torn from soul thread: pink and purple strands on dark stone and dusk.

# ---------------------------------------------------------------- spindle hound (hard, fast)
HOUND = {"h": "db_steel", "H": "db_mauve", "P": "db_plum", "N": "db_night", "p": "db_pink",
         "q": "db_purple", "e": "db_cyan", "w": "db_white", "K": "db_charcoal"}


def spindle_hound(pose):
    c = Cv(16)
    legs = {
        "idle": ["..HP......HP....", "..HP......HP....", "..NN......NN...."],
        "idle_b": ["..HP......HP....", "..HP......HP....", "..NN......NN...."],
        "walk_a": [".HP........HP...", "HP..........HP..", "NN..........NN.."],
        "walk_b": ["...HP....HP.....", "....HP..HP......", "....NN..NN......"],
        "pass_a": ["..HP.....HP.....", "..HP.....HP.....", "..NN.....NN....."],
        "pass_b": ["...HP.....HP....", "...HP.....HP....", "...NN.....NN...."],
        "attack": [".HP........HP...", "HP..........HP..", "NN..........NN.."],
    }[pose]
    c.stamp(0, 11, legs)
    c.line(3, 7, 1, 3, "p")                              # a loose thread for a tail
    c.px(2, 4, "q")
    c.ell(7.6, 8.6, 5.4, 2.8, "hHPN")                  # lean body wound from dark thread
    c.ell(12.6, 6.0, 2.5, 2.1, "hHPN")                 # narrow head held high
    c.stamp(13, 6, ["HHH", "PPP"])                       # long muzzle
    c.stamp(11, 2, ["h.", "HP"])                         # pricked ear
    for x in (4, 7, 10):                                 # pink windings round the ribs
        c.line(x, 6, x - 1, 10, "p")
    c.px(5, 7, "w")
    c.px(13, 5, "e")                                     # cyan eye
    c.px(15, 7, "K")
    if pose == "idle_b":
        c.line(3, 7, 2, 3, "q")                          # the thread-tail sways
        c.px(1, 4, "p")
    if pose == "attack":
        c.move(2, 9, 10, 16, 1, 1)                       # lunges, jaws open
        c.stamp(13, 8, ["NNN", ".w.w"])
    return c.rows()


sprite("spindle_hound", HOUND, sheet({p: spindle_hound(p) for p in ORDER}),
       "Spindle Hound (Frayed Ruins, hard, fast): a lean hound wound from dark thread, steel-lit back "
       "sinking to mauve, plum and night, pink thread windings round its ribs, a loose pink thread for a "
       "tail, a narrow head with a pricked ear and a cyan eye. Attack: lunges with the jaws open.")

# ---------------------------------------------------------------- loomstalker (hard, spider)
STALK = {"A": "db_slate", "a": "db_stone", "K": "db_charcoal", "N": "db_night", "p": "db_pink",
         "q": "db_purple", "r": "db_rose", "w": "db_white", "h": "db_mauve", "s": "db_steel"}


def loomstalker(pose):
    c = Cv(16)
    c.ell(5.0, 8.4, 4.0, 3.4, "aKNN")                  # great round abdomen, held high
    c.ell(10.4, 10.2, 2.4, 2.0, "aKNN")                # head and thorax, low in front
    c.stamp(3, 6, [".pp.", "p..q", "p.qq", ".qq."])     # a woven spiral on the abdomen
    c.px(3, 6, "w")
    # four legs arch high over the body and come down to the ground (knee, foot per leg)
    sw = {"idle": 0, "idle_b": 0, "walk_a": 1, "walk_b": -1, "pass_a": 0, "pass_b": 0, "attack": 0}[pose]
    lift = {"pass_a": (0, 1), "pass_b": (1, 0)}.get(pose, (0, 0))
    legs = [((8, 3), (5, 14), "a"), ((10, 4), (8, 14), "h"), ((12, 3), (12, 14), "a"), ((14, 5), (15, 14), "h")]
    for i, ((kx, ky), (fx, fy), ch) in enumerate(legs):
        d = sw if i % 2 == 0 else -sw
        ky += lift[i % 2]
        c.line(10, 9, kx + d, ky, ch)
        c.line(kx + d, ky, fx + d, fy, ch)
        c.px(kx + d, ky, "s")                            # each knee catches the light
    c.stamp(12, 10, ["rr"])                              # rose eyes
    c.px(13, 12, "w")                                    # fang
    c.line(1, 8, 1, 13, "p")                             # a thread from the spinneret
    if pose == "idle_b":
        c.line(1, 8, 2, 13, "q")
        c.px(1, 13, ".")
    if pose == "attack":
        c.move(8, 13, 9, 15, 1, -1)                      # rears and strikes with the fangs
        c.stamp(13, 11, ["w", "w"])
    return c.rows()


sprite("loomstalker", STALK, sheet({p: loomstalker(p) for p in ORDER}),
       "Loomstalker (Frayed Ruins, hard): a great spider, a dark abdomen lit from the top-left (stone "
       "to charcoal and night), a pink and purple spiral woven on its back, rose eyes, white fangs, "
       "long stone and mauve legs arching over the body with steel-lit knees, a thread trailing from its spinneret. Attack: rears and bites.")

# ---------------------------------------------------------------- threadbound sentinel (hard, armoured)
SENT = {"i": "db_ice", "s": "db_steel", "S": "db_mauve", "a": "db_slate", "K": "db_charcoal",
        "p": "db_pink", "q": "db_purple", "e": "db_cyan", "W": "db_brown", "E": "db_umber", "w": "db_white"}


def threadbound_sentinel(pose):
    c = Cv(16)
    legs = {
        "idle": ["....sSa.sSa.....", "...aKK..aKK....."],
        "idle_b": ["....sSa.sSa.....", "...aKK..aKK....."],
        "walk_a": ["...sSa....sSa...", "..aKK.....aKK..."],
        "walk_b": [".....sSasSa.....", "....aKKaKK......"],
        "pass_a": ["....sSa..sSa....", "...aKK...aKK...."],
        "pass_b": ["....sSasSa......", "...aKKaKK......."],
        "attack": ["...sSa....sSa...", "..aKK.....aKK..."],
    }[pose]
    c.stamp(0, 13, legs)
    c.ell(7.4, 8.6, 4.8, 4.6, "isSa")                  # stone torso, slab on slab
    c.stamp(2, 4, ["iss", "sSa", "SaK"])                 # left shoulder slab
    c.stamp(10, 4, ["iss", "sSa", "SaK"])                # right shoulder slab
    c.rect(6, 1, 9, 4, "S")                              # block head
    c.stamp(6, 1, ["iiis", "is"])
    c.stamp(6, 3, ["eeee"])                              # glowing eye slit
    c.line(3, 7, 11, 11, "p")                            # soul thread binding the slabs
    c.line(3, 11, 11, 7, "q")
    c.px(7, 9, "w")                                      # the knot where they cross
    if pose == "attack":
        c.line(12, 1, 12, 8, "E")                        # maul raised over the head
        c.stamp(10, 0, [".....", "sssS.", "iSSaK", ".aKK."])
    else:
        c.line(13, 6, 13, 12, "W")                       # stone maul held at the side
        c.stamp(12, 11, ["sS", "SK", "aK"])
        c.px(13, 5, "E")
    if pose == "idle_b":
        c.stamp(6, 3, ["eSSe"])                          # the eye slit flickers
        c.px(7, 9, "p")
    return c.rows()


sprite("threadbound_sentinel", SENT, sheet({p: threadbound_sentinel(p) for p in ORDER}),
       "Threadbound Sentinel (Frayed Ruins, hard, armoured): a guardian of stacked stone slabs lit from "
       "the top-left (ice to steel, mauve, slate), held together by crossing pink and purple soul thread "
       "with a white knot, a block head with a glowing cyan eye slit and a stone maul. Attack: the maul "
       "is raised over its head.")

# ---------------------------------------------------------------- frayed revenant (hard, ranged energy)
REV = {"w": "db_white", "i": "db_ice", "C": "db_sky", "B": "db_blue", "n": "db_indigo",
       "p": "db_pink", "q": "db_purple", "P": "db_plum", "e": "db_cyan", "y": "db_yellow", "N": "db_night"}


def frayed_revenant(pose):
    c = Cv(16)
    sway = {"idle": 0, "idle_b": 1, "walk_a": -1, "walk_b": 1, "pass_a": 0, "pass_b": 0, "attack": 0}[pose]
    for i, x in enumerate((5, 7, 9, 11)):                # the body unravels into loose threads
        ch = "p" if i % 2 == 0 else "q"
        end = 14 - (i % 2) - (1 if pose in ("pass_a", "pass_b") and i % 2 == (pose == "pass_a") else 0)
        c.line(x, 10, x + sway, end, ch)
        c.px(x + sway, end, "P")
    c.ell(8.0, 8.8, 3.4, 2.9, "wiCB")                  # pale torso, fraying at the waist
    c.stamp(6, 6, ["nnnn"])                              # a dark collar of thread under the jaw
    c.ell(8.0, 3.4, 2.6, 2.6, "wiCB")                  # skull-like head
    c.stamp(6, 3, ["NN.N"])                              # hollow eye sockets
    c.stamp(6, 3, [".e.e"]) if pose != "idle_b" else None
    c.px(8, 5, "n")
    c.stamp(2, 7, ["iC..", ".iC.", "..C."])                # thin arms hanging out
    c.stamp(11, 7, ["..Ci", ".Ci.", ".C.."])
    c.px(5, 9, "n")
    c.px(10, 10, "n")
    if pose == "idle_b":
        c.stamp(6, 3, ["NN.N"])                          # eyes dim as it breathes
    if pose == "attack":
        for y in range(7, 10):
            for x in range(11, 16):
                c.clear(x, y)
        c.stamp(11, 2, ["..Ci", ".Ci.", "Ci.."])          # arm thrown up, a spark leaps
        c.stamp(14, 0, ["y", ""])
        c.px(14, 1, "y")
        c.px(13, 1, "e")
    return c.rows()


sprite("frayed_revenant", REV, sheet({p: frayed_revenant(p) for p in ORDER}),
       "Frayed Revenant (Frayed Ruins, hard, casts energy from range): a pale floating figure lit from "
       "the top-left (white to ice, sky, blue), a skull-like head with cyan eyes in dark sockets over a "
       "collar of dark thread, thin arms, its lower body coming apart "
       "into loose pink and purple threads that sway as it drifts. Attack: an arm thrown up with a "
       "yellow spark.")

# ---------------------------------------------------------------- the unspooler (boss, 32x32)
SPOOL = {"p": "db_pink", "q": "db_purple", "P": "db_plum", "N": "db_night", "h": "db_mauve",
         "b": "bone_hi", "B": "bone", "o": "bone_lo", "e": "db_cyan", "W": "db_tan", "E": "db_brown",
         "F": "db_umber", "y": "gold_hi", "Z": "db_bronze", "K": "db_charcoal", "r": "db_rose"}


def unspooler(pose):
    c = Cv(32)
    sway = {"idle": 0, "idle_b": 0, "walk_a": -1, "walk_b": 1, "pass_a": 0, "pass_b": 0, "attack": 0}[pose]
    # the robe's hem is a fringe of loose threads brushing the ground
    for i, x in enumerate(range(6, 25, 2)):
        ch = "q" if i % 2 == 0 else "P"
        end = 29 - (i % 3 == 1) + (1 if pose in ("pass_a",) and i % 2 else 0)
        c.line(x, 24, x + sway, min(end, 30), ch)
    c.poly([(5, 26), (8, 11), (22, 11), (26, 26)], "P")       # long robe of woven dusk
    c.ell(15.4, 18.0, 9.6, 8.6, "hqPN")                # hunched body under the robe
    c.ell(15.6, 9.6, 7.2, 4.6, "hqPN")                 # heavy cowled shoulders
    for y in (16, 23):                                   # pink thread wound round the robe
        c.line(7, y, 24, y - 3, "p")
    c.ell(16.0, 4.6, 5.6, 4.2, "hqPN")                 # deep cowl
    c.ell(16.4, 7.4, 3.4, 3.4, "bBo")                  # pale bone mask in its shadow
    c.stamp(14, 6, ["N..N", "e..e"])                     # two cold cyan eyes in dark sockets
    c.stamp(16, 9, ["oo"])
    # long thin arms holding the spindle in front
    c.line(9, 11, 6, 18, "B")
    c.line(23, 11, 26, 17, "B")
    c.line(6, 18, 8, 20, "o")
    c.line(26, 17, 24, 20, "o")
    spx = 16 if pose != "attack" else 18
    spy = 18 if pose != "attack" else 12
    c.line(spx, spy - 5, spx, spy + 9, "E")              # the great spindle's shaft
    c.line(spx + 1, spy - 4, spx + 1, spy + 8, "F")
    c.ell(spx + 1, spy + 2.5, 4.2, 3.6, "N")            # thread wound fat on it, dark rim
    c.ell(spx + 1, spy + 2.5, 3.4, 2.9, "rpq")
    c.line(spx - 2, spy + 1, spx + 3, spy + 3, "p")
    c.stamp(spx - 1, spy - 6, ["yZ", "Zy"])               # gold finial
    c.line(spx + 3, spy + 4, 29, 27, "p")                # a thread running off to the floor
    if pose == "idle_b":
        c.stamp(14, 7, ["p..p"])                         # the eyes flare pink
        c.line(spx + 3, spy + 4, 28, 29, "q")
    if pose == "attack":
        c.line(9, 11, 12, 5, "B")                        # both arms raise the spindle high
        c.line(23, 11, 21, 6, "B")
        for (x, y) in ((24, 6), (27, 9), (25, 3), (29, 5)):
            c.px(x, y, "y")                              # loose threads snap like sparks
    return c.rows()


sprite("unspooler", SPOOL, sheet({p: unspooler(p) for p in ORDER}),
       "The Unspooler (Frayed Ruins boss, 32x32): a hunched giant in a robe of woven dusk, mauve-lit "
       "folds sinking to purple, plum and night, pink thread wound round it, a fringe of loose threads "
       "for a hem, a pale bone mask with cold cyan eyes under a deep cowl, long thin arms holding a great "
       "spindle fat with pink thread and a gold finial. Idle: the eyes flare pink; attack: the spindle is "
       "raised high and loose threads snap like sparks.", size=32)

THREAD = {"r": "db_plum", "R": "db_purple"}              # frayed things leave a tangle of dusk thread

corpse("spindle_hound", HOUND, [
    "................",
    "....p...........",
    "...hHHHHHHHhhH..",
    "..hHpHHpHHpHPeHK",
    ".NPPPPPPPPPPPPP.",
    "..P.N.rRRN.N....",
    "...rRRRRRRRr....",
    "................",
], "Dead spindle hound on its side, its windings slack, legs out, on a tangle of dusk thread.", pool=THREAD)

corpse("loomstalker", STALK, [
    "................",
    "..K..K..K..K....",
    "...K.K.hK.K.....",
    "...AAAAAaaa.....",
    "..AppqAaaaarrK..",
    ".KaqqaaKKKKaKw..",
    "..rRRRRRRRRRr...",
    "................",
], "Dead loomstalker on its back, legs curled up, its spiral gone dull.", pool=THREAD)

corpse("threadbound_sentinel", SENT, [
    "................",
    "........iss.....",
    "..iss..sSa.eeee.",
    ".sSaSssSSSSSSa..",
    ".SaKSaaapqSaaK..",
    "..WWWWWWEsSK....",
    "..rRRRRRRRRRr...",
    "................",
], "Fallen threadbound sentinel: its slabs tumbled apart, the binding thread cut, the eye slit dark.", pool=DUST)

corpse("frayed_revenant", REV, [
    "................",
    "................",
    ".....wiiC.......",
    "...iCwiCCBpqpq..",
    "..CiNBBBBBqpqp..",
    "..rRRRRRRRRRr...",
    "................",
], "Dead frayed revenant: a pale husk lying in a heap of its own loose threads.", pool=THREAD)

corpse("unspooler", SPOOL, [
    "................................",
    "...................y............",
    "..................Zpp...........",
    ".................ppqqP..........",
    "..........hhhhhhqqqqPPhh........",
    "....bbB.hhqqqqqqpqqqqqqPPN......",
    "...bBeBoqqqpqqqqqqqpqqqqPPN.....",
    "...BoooPPPPPPPPPPPPPPPPPPPPNN...",
    "..oo.qPqPqPqPqPqPqPqPqPqPN.EE...",
    "....rRRRRRRRRRRRRRRRRRRRRRRr....",
    ".....rrrrrrrrrrrrrrrrrrrrrr.....",
    "................................",
], "Dead Unspooler (32x32): the giant fallen forward, its mask in the dust, the spindle unwound beside it.",
    pool={"r": "db_plum", "R": "db_purple"}, size=32)


# ================================================================ output
def write(ids):
    for sid in ids:
        d = OUT[sid]
        json.dump(d, open("art_src/%s/%s.sprite.json" % (d["category"], sid), "w", encoding="utf-8", newline="\n"), indent=2)
        print("wrote", sid)


def _outlined(d, fi):
    """Frame as a dict {(x,y): rgb} with the 1-px auto outline, like sprite_forge.gd."""
    pal = json.load(open("art_src/palette.json", encoding="utf-8"))["colors"]
    n = d["size"]
    px = {}
    for y, r in enumerate(d["frames"][fi]):
        for x, ch in enumerate(r):
            v = d["palette"].get(ch, "transparent")
            v = pal.get(v, v)
            if v != "transparent":
                px[(x, y)] = tuple(int(v[j:j + 2], 16) for j in (1, 3, 5))
    ol = tuple(int(pal["outline"][j:j + 2], 16) for j in (1, 3, 5))
    out = dict(px)
    for y in range(n):
        for x in range(n):
            if (x, y) not in px and any((x + a, y + b) in px for a, b in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                out[(x, y)] = ol
    return out


def preview(ids, out, sc=4):
    """Contact sheet: every frame of every sprite at `sc`x on grass, outline included."""
    from PIL import Image
    rows = []
    for sid in ids:
        d = OUT[sid]
        n = d["size"]
        s = sc if n <= 16 else max(2, sc // 2) * 2 // 2 * 1
        s = sc
        img = Image.new("RGBA", (len(d["frames"]) * (n * s + 6) + 6, n * s + 6), (74, 112, 60, 255))
        for fi in range(len(d["frames"])):
            for (x, y), c in _outlined(d, fi).items():
                for a in range(s):
                    for b in range(s):
                        img.putpixel((6 + fi * (n * s + 6) + x * s + a, 3 + y * s + b), c + (255,))
        rows.append(img)
    W = max(i.width for i in rows)
    H = sum(i.height + 4 for i in rows)
    out_img = Image.new("RGBA", (W, H), (40, 40, 40, 255))
    y = 0
    for i in rows:
        out_img.alpha_composite(i, (0, y))
        y += i.height + 4
    out_img.save(out)
    print("preview ->", out)


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if not a.startswith("--") and not a.endswith(".png")]
    ids = args or list(OUT)
    if "--preview" in sys.argv:
        preview(ids, sys.argv[sys.argv.index("--preview") + 1], int(dict(a.split("=") for a in sys.argv if a.startswith("--scale=")).get("--scale", 4)))
    else:
        write(ids)
