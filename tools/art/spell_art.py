"""Spell art generator: 16x16 spell icons (art_src/skills) and element effect sheets
(art_src/effects). Output is the usual hand-editable *.sprite.json grid; export with
tools/sprite_forge.gd. Colours are DawnBringer-32 (the anchor palette), light from the
top-left, dark outline around motifs, like the rest of the Fe4r art.

    PYTHONUTF8=1 python tools/art/spell_art.py          # writes art_src/skills + art_src/effects
    PYTHONUTF8=1 python tools/art/spell_art.py --preview build/art_preview/_spells.png
"""
import json, math, os, sys

N = 16
DB = {
    "black": "#000000", "night": "#222034", "plum": "#45283c", "umber": "#663931", "brown": "#8f563b",
    "orange": "#df7126", "tan": "#d9a066", "peach": "#eec39a", "yellow": "#fbf236", "lime": "#99e550",
    "green": "#6abe30", "teal": "#37946e", "olive": "#4b692f", "darkolive": "#524b24", "charcoal": "#323c39",
    "indigo": "#3f3f74", "navy": "#306082", "blue": "#5b6ee1", "sky": "#639bff", "cyan": "#5fcde4",
    "ice": "#cbdbfc", "white": "#ffffff", "steel": "#9badb7", "mauve": "#847e87", "slate": "#696a6a",
    "stone": "#595652", "purple": "#76428a", "crimson": "#ac3232", "rose": "#d95763", "pink": "#d77bba",
    "moss": "#8f974a", "bronze": "#8a6f30", "outline": "#1d1d1c", "bone": "#c3c4c6",
}
# element ramps: w (brightest) h m l d (darkest)
RAMPS = {
    "fire":     ["yellow", "yellow", "orange", "crimson", "umber"],
    "ice":      ["white", "ice", "cyan", "navy", "indigo"],
    "energy":   ["white", "pink", "purple", "plum", "night"],
    "earth":    ["lime", "green", "olive", "darkolive", "umber"],
    "holy":     ["white", "yellow", "tan", "bronze", "umber"],
    "death":    ["bone", "mauve", "crimson", "plum", "night"],
    "physical": ["white", "ice", "steel", "mauve", "stone"],
    "heal":     ["white", "lime", "green", "teal", "charcoal"],
    "support":  ["white", "sky", "blue", "indigo", "night"],
    "fury":     ["yellow", "orange", "crimson", "umber", "plum"],
    "mana":     ["white", "cyan", "sky", "blue", "indigo"],
}
# fixed keys (never remapped)
FIXED = {
    "k": "outline", "n": "night", "A": "white", "B": "steel", "C": "stone", "c": "mauve",
    "D": "tan", "E": "brown", "F": "umber", "R": "crimson", "Q": "rose", "Y": "yellow", "Z": "bronze",
    "O": "cyan", "M": "sky", "L": "blue", "P": "purple", "U": "pink", "G": "green", "J": "lime",
    "X": "bone", "I": "ice", "T": "teal",
}
RING = {"attack": "plum", "heal": "teal", "support": "indigo"}


class Grid:
    def __init__(self):
        self.g = [["."] * N for _ in range(N)]
    def get(self, x, y):
        return self.g[y][x] if 0 <= x < N and 0 <= y < N else None
    def put(self, x, y, k, clip=(0, N - 1)):
        x, y = int(round(x)), int(round(y))
        if clip[0] <= x <= clip[1] and clip[0] <= y <= clip[1]:
            self.g[y][x] = k
    def rows(self):
        return ["".join(r) for r in self.g]


def h01(x, y, s=0):
    """Deterministic hash noise in [0,1)."""
    v = (x * 374761393 + y * 668265263 + s * 2246822519) & 0xFFFFFFFF
    v = ((v ^ (v >> 13)) * 1274126177) & 0xFFFFFFFF
    return ((v ^ (v >> 16)) & 0xFFFF) / 65536.0


# ------------------------------------------------------------------ drawing helpers
IN = (2, 13)   # motif area inside the icon frame


def outline(g, keys, ok=".nv", col="k", clip=IN):
    """1-px dark outline around pixels whose key is in `keys` (only over background)."""
    pts = []
    for y in range(N):
        for x in range(N):
            if g.get(x, y) in keys:
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    q = g.get(x + dx, y + dy)
                    if q is not None and q in ok and clip[0] <= x + dx <= clip[1] and clip[0] <= y + dy <= clip[1]:
                        pts.append((x + dx, y + dy))
    for p in pts:
        g.put(p[0], p[1], col)


def line(g, x0, y0, x1, y1, k, clip=IN):
    n = max(int(round(max(abs(x1 - x0), abs(y1 - y0)))), 1)
    for i in range(n + 1):
        g.put(x0 + (x1 - x0) * i / n, y0 + (y1 - y0) * i / n, k, clip)


def shaded_disk(g, cx, cy, r, clip=IN, dark_rim=True):
    for y in range(N):
        for x in range(N):
            dx, dy = x - cx, y - cy
            d = math.hypot(dx, dy)
            if d <= r:
                s = (-dx - dy) / (r * 1.414)          # +1 toward top-left
                v = 1.0 - (d / r) * 0.55 + s * 0.45
                k = "w" if v > 1.0 else "h" if v > 0.72 else "m" if v > 0.42 else "l"
                if dark_rim and d > r - 0.9 and s < 0.2:
                    k = "l" if k != "l" else "d"
                g.put(x, y, k, clip)


def comet(g, hx, hy, r, tail=7, seed=1):
    # tail first (drawn under the head), toward the bottom-left
    for t in range(1, tail + 1):
        cx, cy = hx - t * 0.78, hy + t * 0.78
        rr = r * (1 - t / (tail + 1.5))
        for y in range(N):
            for x in range(N):
                if math.hypot(x - cx, y - cy) <= rr and g.get(x, y) in (".", "n"):
                    k = "m" if t <= 2 else "l" if t <= 4 else "d"
                    if h01(x, y, seed) < 0.18 * t / tail:
                        continue
                    g.put(x, y, k)
    shaded_disk(g, hx, hy, r)
    for i in range(4):   # sparks
        x = int(hx - 2 - h01(i, 3, seed) * 7)
        y = int(hy + 2 + h01(i, 7, seed) * 6)
        if g.get(x, y) == "n":
            g.put(x, y, "h")


def cross(g, t, L, cx=7.5, cy=7.5, clip=IN):
    pts = set()
    for y in range(N):
        for x in range(N):
            ax, ay = abs(x - cx), abs(y - cy)
            if (ax <= t and ay <= L) or (ay <= t and ax <= L):
                pts.add((x, y))
    for (x, y) in pts:
        top = (x, y - 1) not in pts
        left = (x - 1, y) not in pts
        bot = (x, y + 1) not in pts
        right = (x + 1, y) not in pts
        k = "h" if (top or left) else "l" if (bot or right) else "m"
        g.put(x, y, k, clip)
    g.put(cx - t + 0.5, cy - t + 0.5, "w", clip)
    g.put(cx - t + 0.5, cy - L + 0.5, "w", clip)
    g.put(cx - L + 0.5, cy - t + 0.5, "w", clip)


def ring(g, cx, cy, r, k, a0=0, a1=360, width=0.6, clip=IN):
    for y in range(N):
        for x in range(N):
            d = math.hypot(x - cx, y - cy)
            if abs(d - r) <= width:
                a = math.degrees(math.atan2(y - cy, x - cx)) % 360
                inside = (a0 <= a <= a1) if a0 <= a1 else (a >= a0 or a <= a1)
                if inside:
                    g.put(x, y, k, clip)


def stamp(g, ox, oy, rows, clip=IN):
    for y, r in enumerate(rows):
        for x, ch in enumerate(r):
            if ch != ".":
                g.put(ox + x, oy + y, ch, clip)


# ------------------------------------------------------------------ icon frame
def frame(group, tier):
    g = Grid()
    for y in range(N):
        for x in range(N):
            edge = x in (0, 15) or y in (0, 15)
            corner = (x in (0, 15)) and (y in (0, 15))
            if corner:
                continue
            g.g[y][x] = "k" if edge else "n"
    ringk = "v"
    for i in range(1, 15):
        for (x, y) in ((i, 1), (i, 14), (1, i), (14, i)):
            g.g[y][x] = ringk
    # soft top-left bevel inside
    for i in range(2, 14):
        if h01(i, 1) < 2:
            pass
    return g


def pips(g, tier):
    if tier >= 1:
        stamp(g, 11, 2, ["ZYZ", ".Z."], clip=(0, 15))
    if tier >= 2:
        stamp(g, 2, 2, ["ZYZ", ".Z."], clip=(0, 15))


# ------------------------------------------------------------------ motifs
def m_bolt_element(g, el, big):
    if el == "ice":
        # long crystal shard, tip top-right
        L = 10 if big else 8
        for i in range(L):
            x, y = 13 - i, 2 + i
            w = 0 if i < 1 else 1 if i < 3 or i > L - 3 else 2
            for k in range(-w, w + 1):
                g.put(x + k, y + k if False else y, "w" if k == -w and i > 0 else "h" if k <= 0 else "m" if k < w else "l")
                g.put(x + k + 1, y + 1, "l")
        for (x, y) in ((4, 5), (10, 10), (3, 9)):
            g.put(x, y, "w")
        outline(g, "whml")
    elif el == "energy":
        stamp(g, 3, 2, [
            "......whh.",
            ".....whm..",
            "....whm...",
            "...whmmhh.",
            "..whhhwhm.",
            "......whm.",
            ".....whm..",
            "....whm...",
            "...hm.....",
            "..hm......",
            ".m........",
        ])
        outline(g, "whm")
        g.put(11, 10, "h"); g.put(4, 4, "m")
    elif el == "earth":
        # flying boulder with a green trail
        for (x, y, k) in ((5, 10, "h"), (4, 11, "m"), (6, 12, "m"), (3, 13, "l"), (2, 11, "l"), (7, 11, "h")):
            g.put(x, y, k)
        stamp(g, 5, 2, [
            "...FEEF..",
            "..FEDDEF.",
            ".FEDhDEEF",
            "FEDDDDEEF",
            "FEDDEEEFF",
            "FEEEEEEFF",
            ".FFEEEFF.",
            "..FFFFF..",
        ])
        g.put(8, 4, "A") if False else None
        outline(g, "FEDml")
    else:
        comet(g, 9.5, 5.5, 3.6 if big else 2.8, tail=7 if big else 5, seed=len(el))
        if el == "holy":
            for (x, y) in ((9, 3), (9, 4), (9, 7), (9, 8), (7, 5), (8, 5), (11, 5), (12, 5)):
                g.put(x, y, "w")
        if el == "death":
            stamp(g, 8, 5, ["X.X", ".X."])     # skull eyes / nose glow
            g.put(8, 5, "Q"); g.put(10, 5, "Q")
        outline(g, "whmld")


def m_sword(g, thrown=False, glow=None):
    for i in range(7):
        x, y = 12 - i, 3 + i
        g.put(x, y, "A")
        g.put(x, y + 1, "B")
        if i > 0:
            g.put(x + 1, y, "B") if i == 1 else None
    for k in range(-2, 3):
        g.put(5 + k, 10 + k - 0, "Y" if k <= 0 else "Z")
    g.put(4, 11, "E"); g.put(3, 12, "E"); g.put(2, 13, "Y")
    outline(g, "ABYZE")
    if thrown:
        for (x0, y0, n) in ((2, 5, 3), (4, 3, 2), (7, 12, 3)):
            for i in range(n):
                if g.get(x0 + i, y0 - i) == "n":
                    g.put(x0 + i, y0 - i, "c")


def m_axe(g, blood=False):
    line(g, 3, 12, 10, 5, "E")
    line(g, 4, 12, 10, 6, "F")
    for y in range(N):
        for x in range(N):
            d = math.hypot(x - 10.5, y - 4.5)
            if d <= 3.6 and (x - 10.5) - (y - 4.5) > -1.5 and (x + y) < 17:
                k = "A" if d > 2.6 else "B" if (x + y) < 14 else "C"
                g.put(x, y, k)
    if blood:
        for (x, y) in ((12, 7), (12, 8), (13, 8), (7, 3)):
            g.put(x, y, "R")
    outline(g, "ABCEFR")


def m_hammer(g):
    line(g, 3, 12, 8, 7, "E")
    line(g, 4, 12, 8, 8, "F")
    stamp(g, 7, 2, [
        ".BAAB",
        "BAABC",
        "BABCC",
        "CBCC.",
    ])
    for (x, y) in ((12, 7), (13, 9), (11, 9), (13, 6)):
        g.put(x, y, "Y")
    outline(g, "ABCEF")


def m_arrow(g, spirit=False, pierce=False):
    shaft, lo = ("O", "M") if spirit else ("E", "F")
    line(g, 4, 11, 11, 4, shaft)
    line(g, 5, 11, 11, 5, lo)
    stamp(g, 10, 2, ["..A", ".AB", "ABB"][::1])
    g.put(12, 2, "A"); g.put(13, 2, "A")
    g.put(3, 12, "R"); g.put(2, 12, "Q"); g.put(3, 13, "Q"); g.put(2, 11, "R"); g.put(4, 13, "R")
    if spirit:
        for (x, y) in ((6, 7), (8, 5), (7, 10), (9, 8)):
            g.put(x, y, "I")
    if pierce:
        for i in range(3):
            g.put(2 + i, 7 - i, "c"); g.put(8 + i, 13 - i, "c")
    outline(g, "OMEFABRQI")


def m_slash(g):
    for y in range(N):
        for x in range(N):
            d = math.hypot(x - 3.5, y - 7.5)
            if 6.2 <= d <= 9.2 and x >= 5:
                k = "A" if d > 8.2 else "B" if d > 7.1 else "c"
                g.put(x, y, k)
    for y in (4, 7, 10):
        line(g, 2, y, 4, y, "c")
    outline(g, "ABc")


def m_wave(g, seed):
    for y in range(2, 14):
        for x in range(2, 14):
            dx = x - 2
            spread = dx * 0.52 + 0.6
            if abs(y - 7.5) <= spread:
                edge = spread - abs(y - 7.5)
                n = h01(x, y, seed)
                band = dx + n * 2.2
                k = "w" if band < 2.5 else "h" if band < 5.5 else "m" if band < 8.8 else "l"
                if edge < 1.0 and n < 0.45:
                    k = "d" if n < 0.2 else "l"
                if dx > 8 and n < 0.22:
                    continue
                g.put(x, y, k)
    outline(g, "whml")


def m_beam(g, thick):
    rows = {7: "w", 8: "w"}
    if thick:
        rows.update({6: "h", 9: "h", 5: "m", 10: "m", 4: "l", 11: "l"})
    else:
        rows.update({6: "h", 9: "m", 5: "l", 10: "l"})
    for y, k in rows.items():
        for x in range(2, 14):
            kk = k
            if k in "ml" and h01(x, y, 5) < 0.3:
                kk = "l" if k == "m" else "d"
            g.put(x, y, kk)
    stamp(g, 2, 5, ["h", "w", "w", "w", "w", "h"])
    for (x, y) in ((12, 3), (13, 12), (6, 3)):
        g.put(x, y, "h")


def m_burst(g, seed, big):
    R = 5.6 if big else 4.6
    for y in range(2, 14):
        for x in range(2, 14):
            d = math.hypot(x - 7.5, y - 7.5)
            a = math.atan2(y - 7.5, x - 7.5)
            spike = 0.9 * max(0, math.cos(a * 4 + seed))
            if d <= R * 0.72 + spike * 1.6:
                n = h01(x, y, seed)
                v = d / R + n * 0.18
                k = "w" if v < 0.28 else "h" if v < 0.5 else "m" if v < 0.72 else "l"
                g.put(x, y, k)
    outline(g, "whml")


def m_cleave(g, fierce, earth=False):
    col = ("D", "E", "F") if earth else ("A", "B", "c")
    ring(g, 7.5, 7.5, 5.0, col[0], 200, 110, 0.7)
    ring(g, 7.5, 7.5, 3.4, col[1], 20, 290, 0.6)
    stamp(g, 12, 6, [col[0], col[0] + col[0]][0:1])
    if earth:
        for (x, y) in ((7, 7), (8, 8), (6, 8), (9, 7), (7, 9)):
            g.put(x, y, "F")
        for (x, y) in ((3, 3), (12, 12), (12, 3)):
            g.put(x, y, "E")
    else:
        m = ["..A", ".AB", "YB."]
        stamp(g, 6, 6, m)
    if fierce:
        for (x, y) in ((3, 8), (12, 7), (7, 3), (8, 12)):
            g.put(x, y, "R")
    outline(g, col + ("A", "B", "Y", "R", "F", "E", "D"))


def m_boot(g, lines, wing=False, trail=None):
    stamp(g, 5, 3, [
        ".EEE...",
        ".EDE...",
        ".EDE...",
        ".EDE...",
        ".EDEE..",
        ".EDDEEE",
        ".EEEEEE",
        ".FFFFFF",
    ])
    for i in range(lines):
        y = 5 + i * 2
        line(g, 2, y, 4 - (i % 2), y, "M" if trail is None else trail)
    if wing:
        stamp(g, 8, 3, ["AAB", "AB.", "B.."])
        g.put(11, 3, "A")
    outline(g, "EDFMABRQY")


def m_shield(g, emblem="Y"):
    stamp(g, 3, 2, [
        "BAAAAAAB..",
        "BAAAAAAC..",
        "BAB" + emblem * 2 + "BBC..",
        "BAB" + emblem * 2 + "BBC..",
        "BABBBBBC..",
        ".BBBBBC...",
        ".CBBBCC...",
        "..CBCC....",
        "...CC.....",
    ])
    for row in range(len(g.g)):
        pass
    outline(g, "ABC" + emblem)


def m_two_shields(g):
    big = ["BAAAB", "BAYAC", "BAYBC", "BBBBC", ".BBC.", "..C.."]
    stamp(g, 2, 5, big)
    stamp(g, 8, 6, big)
    stamp(g, 6, 2, ["..Y..", ".YYY.", "YYYYY"])   # up arrow
    outline(g, "ABCY")


def m_bubble(g):
    ring(g, 7.5, 7.5, 5.0, "M", width=0.65)
    ring(g, 7.5, 7.5, 4.0, "L", 180, 300, 0.5)
    for (x, y) in ((5, 4), (4, 5), (6, 4)):
        g.put(x, y, "A")
    stamp(g, 6, 6, [".O.", "OAO", ".O."])
    outline(g, "MLAO")


def m_fury_sword(g):
    for (x, y) in ((4, 4), (11, 4), (3, 8), (12, 8), (5, 2), (10, 2)):
        g.put(x, y, "R")
    for (x, y) in ((4, 5), (11, 5), (4, 8), (11, 8)):
        g.put(x, y, "Y")
    for y in range(2, 10):
        g.put(7, y, "A"); g.put(8, y, "B")
    g.put(7, 2, "A"); g.put(8, 2, ".")
    line(g, 5, 10, 10, 10, "Y")
    g.put(7, 11, "E"); g.put(8, 11, "F"); g.put(7, 12, "E"); g.put(8, 12, "F")
    g.put(7, 13, "Y"); g.put(8, 13, "Z")
    outline(g, "ABYZEFR")


def m_eye(g):
    stamp(g, 2, 4, [
        "....AAAA....",
        "..AA....AA..",
        ".A..LLLL..A.",
        "A..LLkkLL..A",
        "A..LLkkLL..A",
        ".A..LLLL..A.",
        "..AA....AA..",
        "....AAAA....",
    ])
    g.put(6, 7, "A")
    for (x, y) in ((7, 2), (8, 2), (7, 13), (8, 13)):
        g.put(x, y, "R")


def m_banner(g):
    line(g, 4, 2, 4, 13, "E")
    stamp(g, 5, 2, [
        "RRRRRR",
        "RQQQRR",
        "RQYQRR",
        "RQQQR.",
        "RRRRR.",
        "RR.RR.",
        "R...R.",
    ])
    g.put(4, 2, "Y")
    stamp(g, 10, 10, [".Y.", "YYY", ".Y."][:2])
    outline(g, "ERQY")


def m_stars(g):
    for (cx, cy) in ((5, 5), (10, 6), (7, 10)):
        stamp(g, cx - 1, cy - 1, [".U.", "UAU", ".U."])
    for (x, y) in ((3, 10), (12, 11), (11, 3)):
        g.put(x, y, "P")
    outline(g, "UAP")


def m_heart(g, sparkle=True):
    stamp(g, 3, 3, [
        ".RRR..RRR.",
        "RQQRRRRQRR",
        "RQARRRRRRR",
        "RQRRRRRRRR",
        ".RRRRRRRR.",
        "..RRRRRR..",
        "...RRRR...",
        "....RR....",
    ])
    if sparkle:
        for (x, y) in ((2, 12), (12, 12), (13, 3)):
            g.put(x, y, "J")
    outline(g, "RQA")


def m_taunt(g):
    stamp(g, 6, 2, ["QR", "QR", "QR", "QR", "QR", "QR", "RR", "..", "QR", "RR"])
    ring(g, 7.5, 6.5, 5.0, "Q", 150, 210, 0.6)
    ring(g, 7.5, 6.5, 5.0, "Q", 330, 30, 0.6)
    ring(g, 7.5, 6.5, 6.4, "R", 160, 200, 0.6)
    ring(g, 7.5, 6.5, 6.4, "R", 340, 20, 0.6)
    outline(g, "RQ")
    return
    for i in range(8):
        a = i * math.pi / 4 + 0.3
        line(g, 7.5 + math.cos(a) * 3.5, 7.5 + math.sin(a) * 3.5, 7.5 + math.cos(a) * 5.4, 7.5 + math.sin(a) * 5.4, "Q")
    stamp(g, 6, 3, ["RR", "RR", "QR", "QR", "QR", "..", "QR"][:7])
    g.put(6, 9, "."); g.put(7, 9, ".")
    stamp(g, 6, 10, ["QR"])
    outline(g, "RQ")


def m_quiver(g):
    for i, x in enumerate((5, 8, 11)):
        line(g, x - 1, 12, x, 5, "E")
        stamp(g, x - 1, 3, [".A", "AB"])
        g.put(x - 2, 12, "R"); g.put(x - 1, 13, "Q")
    line(g, 3, 9, 12, 9, "Z")
    outline(g, "EABRQZ")


def m_party_crosses(g):
    for (cx, cy) in ((5.5, 5.5), (10.5, 6.5), (7.5, 10.5)):
        cross(g, 0.6, 1.8, cx, cy)
    outline(g, "whml", col="d")


# ------------------------------------------------------------------ recipes
def ramp_for(s):
    el = s.get("element", "physical")
    if s["type"] in ("self_heal", "target_heal", "party_heal", "heal_over_time"):
        return "holy" if s["id"] in ("sacred_light",) else "heal"
    if s["group"] == "support":
        return "support"
    return el


def tier_of(sid):
    if sid.startswith("supreme_") or sid in ("executioner", "piercing_spirit", "supreme_healing"):
        return 2
    if sid.startswith(("greater_", "great_")) or sid in ("second_wind_greater", "fierce_cleave", "surge_of_vigor", "grace"):
        return 1
    return 0


HEAL_SIZE = {"bruise_bane": (0.6, 2.6), "patch_up": (0.6, 2.6), "mend_wounds": (0.6, 3.6), "soothe": (0.6, 3.6),
             "restore": (0.6, 4.6), "sacred_light": (1.6, 4.6), "surge_of_vigor": (1.6, 4.6), "grace": (1.6, 5.6),
             "supreme_healing": (1.6, 5.6)}


def icon(s):
    sid, typ = s["id"], s["type"]
    g = frame(s["group"], tier_of(sid))
    el = s.get("element", "physical")
    seed = sum(map(ord, sid))
    if typ == "target_damage":
        if sid in ("crushing_blow",): m_hammer(g)
        elif sid == "hurl_blade": m_sword(g, thrown=True)
        elif sid == "executioner": m_axe(g, blood=True)
        elif sid in ("spirit_arrow", "piercing_spirit"): m_arrow(g, spirit=True, pierce=sid == "piercing_spirit")
        else: m_bolt_element(g, el, big=sid != "spark")
    elif typ == "wave": m_wave(g, seed)
    elif typ == "beam": m_beam(g, thick=sid.startswith("great"))
    elif typ == "front": m_slash(g)
    elif typ == "circle":
        if sid in ("cleave", "fierce_cleave"): m_cleave(g, sid == "fierce_cleave")
        elif sid == "earthbreaker": m_cleave(g, False, earth=True)
        else: m_burst(g, seed % 7, big=sid in ("sky_wrath", "molten_core", "natures_wrath", "endless_winter"))
    elif typ in ("self_heal",):
        t, L = HEAL_SIZE.get(sid, (1.6, 3.6))
        cross(g, t, L)
        outline(g, "whml", col="d")
    elif typ == "target_heal":
        cross(g, 0.6, 2.6)
        outline(g, "whml", col="d")
        ring(g, 7.5, 7.5, 5.2, "h", 300, 240, 0.55)
        for (x, y) in ((7, 2), (8, 2), (7, 13), (8, 13), (2, 7), (2, 8), (13, 7), (13, 8)):
            g.put(x, y, "w")
    elif typ == "party_heal": m_party_crosses(g)
    elif typ == "heal_over_time":
        cross(g, 0.6, 2.6)
        outline(g, "whml", col="d")
        ring(g, 7.5, 7.5, 5.2, "m", 200, 150, 0.55)
        stamp(g, 10, 2, ["hh.", ".hh", "h.."])
    elif typ in ("buff", "party_buff"):
        st = s["buff"]["stat"]
        if st == "speed":
            if sid == "rush": m_boot(g, 3, trail="R")
            elif sid == "greater_haste": m_boot(g, 3, wing=True)
            elif sid == "fleet_foot": m_boot(g, 2, wing=True)
            else: m_boot(g, 2)
        elif st == "mana_shield": m_bubble(g)
        elif st == "damage_taken_pct": m_shield(g)
        elif st == "weapon_damage_pct": m_fury_sword(g)
        elif st == "distance_damage_pct": m_eye(g)
        elif st == "melee_skill": m_banner(g)
        elif st == "shielding_skill": m_two_shields(g)
        elif st == "magic_skill": m_stars(g)
        elif st == "hp_regen": m_heart(g)
    elif typ == "taunt": m_taunt(g)
    elif typ == "conjure": m_quiver(g)
    pips(g, tier_of(sid))
    ramp = RAMPS[ramp_for(s)]
    pal = {".": "transparent", "v": DB["gold" if False else RING[s["group"]]] if tier_of(sid) < 2 else DB["bronze"]}
    for k, name in zip("whmld", ramp):
        pal[k] = DB[name]
    for k, name in FIXED.items():
        pal[k] = DB[name]
    used = set("".join(g.rows()))
    pal = {k: v for k, v in pal.items() if k in used or k == "."}
    return {"id": sid, "category": "skills", "size": 16, "outline": "none",
            "notes": "Spell icon (%s, %s). Generated by tools/art/spell_art.py; hand edits welcome." % (typ, el),
            "palette": pal, "frames": [g.rows()]}


# ------------------------------------------------------------------ effect sheets
FX_CLIP = (0, 15)


def fx_frames(kind):
    frames = []
    for f in range(4):
        g = Grid()
        s = f * 17 + 3
        if kind == "fire":
            # flames rising from the tile, then embers
            for x in range(1, 15):
                hgt = [3, 7, 10, 6][f] * (0.55 + 0.45 * h01(x, 1, s)) * (1 - abs(x - 7.5) / 9)
                for y in range(15, 15 - int(hgt) - 1, -1):
                    t = (15 - y) / max(hgt, 1)
                    k = "w" if t < 0.2 and f < 3 else "h" if t < 0.45 else "m" if t < 0.75 else "l"
                    if f == 3 and h01(x, y, s) < 0.55:
                        continue
                    g.put(x, y, k, FX_CLIP)
            for i in range(3 + f):
                g.put(2 + h01(i, 2, s) * 12, 2 + h01(i, 5, s) * (10 - f * 2), "h", FX_CLIP)
        elif kind == "ice":
            spikes = [(4, 12, 5), (8, 13, 8), (12, 12, 6), (6, 14, 4), (10, 14, 5)]
            grow = [0.35, 0.8, 1.0, 1.0][f]
            for (x, yb, hgt) in spikes:
                hh = int(hgt * grow)
                for i in range(hh):
                    g.put(x, yb - i, "w" if i == hh - 1 else "h", FX_CLIP)
                    g.put(x + 1, yb - i, "m" if i < hh - 1 else "h", FX_CLIP)
            if f == 3:
                for y in range(N):
                    for x in range(N):
                        if g.get(x, y) != "." and h01(x, y, 9) < 0.45:
                            g.put(x, y, ".", FX_CLIP)
                for i in range(6):
                    g.put(1 + h01(i, 3, 4) * 14, 1 + h01(i, 8, 4) * 13, "w", FX_CLIP)
        elif kind == "energy":
            for b in range(2 + (f % 2)):
                x, y = 2 + h01(b, f, 11) * 11, 1
                while y < 15:
                    nx = min(14, max(1, x + (h01(int(y), b + f, 7) - 0.5) * 5))
                    line(g, x, y, nx, y + 2, "h" if f < 3 else "m", FX_CLIP)
                    x, y = nx, y + 2
            for y in range(N):
                for x in range(N):
                    if g.get(x, y) == "h" and h01(x, y, f) < 0.3:
                        g.put(x, y, "w", FX_CLIP)
            if f == 1:
                shaded_disk(g, 7.5, 8.5, 2.2, FX_CLIP, dark_rim=False)
        elif kind == "earth":
            for i in range(5):
                bx = 2 + h01(i, 1, 21) * 11
                by = 12 - [0, 4, 7, 5][f] * (0.6 + 0.4 * h01(i, 2, 21))
                if f == 3 and i % 2:
                    continue
                stamp(g, int(bx), int(by), [".DE", "DEE", "EEF"] if i % 2 else ["hm.", "mmE", ".EF"], FX_CLIP)
            for x in range(1, 15):   # dust / cracked ground
                if h01(x, f, 4) < [0.5, 0.8, 0.6, 0.35][f]:
                    g.put(x, 14, "E" if f < 2 else "F", FX_CLIP)
                    if h01(x, f, 5) < 0.5:
                        g.put(x, 13, "D" if f < 3 else "E", FX_CLIP)
        elif kind == "holy":
            r = [1.5, 3.5, 5.5, 6.5][f]
            for a in range(8):
                ang = a * math.pi / 4
                ln = r if a % 2 == 0 else r * 0.6
                line(g, 7.5 + math.cos(ang) * (r * 0.3), 7.5 + math.sin(ang) * (r * 0.3),
                     7.5 + math.cos(ang) * ln, 7.5 + math.sin(ang) * ln, "h" if f < 3 else "m", FX_CLIP)
            if f < 3:
                g.put(7, 7, "w", FX_CLIP); g.put(8, 8, "w", FX_CLIP); g.put(7, 8, "w", FX_CLIP); g.put(8, 7, "w", FX_CLIP)
        elif kind == "death":
            r = [2.5, 4.0, 5.5, 6.0][f]
            for y in range(N):
                for x in range(N):
                    d = math.hypot(x - 7.5, (y - 8.5) * 1.1)
                    n = h01(x, y, f + 30)
                    if d < r and n < (0.85 if f < 3 else 0.35):
                        v = d / r + n * 0.3
                        g.put(x, y, "h" if v < 0.4 else "m" if v < 0.75 else "l", FX_CLIP)
            if f in (1, 2):
                stamp(g, 5, 5, ["wwwww", "wQwQw", "wwwww", ".w.w."], FX_CLIP)
        elif kind == "physical":
            # impact star + short slash
            r = [2, 4, 5, 3][f]
            for a in range(4):
                ang = a * math.pi / 2 + math.pi / 4
                line(g, 7.5, 7.5, 7.5 + math.cos(ang) * r, 7.5 + math.sin(ang) * r, "w" if f < 2 else "m", FX_CLIP)
            if f < 3:
                line(g, 7.5 - r, 7.5, 7.5 + r, 7.5, "h", FX_CLIP)
        elif kind in ("heal", "buff", "mana"):
            key = "w"
            for i in range(5):
                x = 2 + h01(i, 1, 40) * 11
                y = 13 - f * 3 - h01(i, 2, 40) * 3
                if kind == "heal":
                    stamp(g, int(x), int(y), [".h.", "hwh", ".h."], FX_CLIP)
                elif kind == "buff":
                    stamp(g, int(x), int(y), [".h.", "hmh"], FX_CLIP)
                else:
                    g.put(x, y, "h", FX_CLIP); g.put(x + 1, y, "w", FX_CLIP)
            if kind == "mana":
                ring(g, 7.5, 8.0, [4.5, 6.0, 6.8, 7.2][f], "m" if f < 2 else "l", width=0.55, clip=FX_CLIP)
        frames.append(g.rows())
    return frames


FX_RAMPS = {"fire": "fire", "ice": "ice", "energy": "energy", "earth": "earth", "holy": "holy",
            "death": "death", "physical": "physical", "heal": "heal", "buff": "support", "mana": "mana"}


def fx_sheet(kind):
    frames = fx_frames(kind)
    pal = {".": "transparent"}
    for k, name in zip("whmld", RAMPS[FX_RAMPS[kind]]):
        pal[k] = DB[name]
    for k, name in FIXED.items():
        pal[k] = DB[name]
    used = set("".join("".join(f) for f in frames))
    pal = {k: v for k, v in pal.items() if k in used or k == "."}
    return {"id": "fx_" + kind, "category": "effects", "size": 16, "outline": "none",
            "notes": "4-frame spell effect (%s). Generated by tools/art/spell_art.py." % kind,
            "palette": pal, "frames": frames}


def bolt_frames(kind, f):
    """One projectile frame; frames differ in the trail sparks and the core's pulse."""
    g = Grid()
    if kind == "physical":            # arrow (steady)
        line(g, 2, 8, 12, 8, "E", FX_CLIP)
        stamp(g, 12, 6, ["A..", "AA.", "AAA", "AA.", "A.."][::1], FX_CLIP)
        stamp(g, 1, 7, ["RR", "..", "RR"], FX_CLIP)
        outline(g, "EAR", ok=".", clip=FX_CLIP)
        return g.rows()
    for t in range(1, 8):
        cx = 10 - t * 1.1
        r = 2.6 * (1 - t / 9) * (1.0 if (t + f) % 2 else 0.85)
        for y in range(N):
            for x in range(N):
                if math.hypot(x - cx, y - 7.5) <= r and g.get(x, y) == ".":
                    g.put(x, y, "m" if t < 3 else "l" if t < 5 else "d", FX_CLIP)
    shaded_disk(g, 10.5, 7.5, 2.6 if f % 2 == 0 else 2.3, FX_CLIP)
    outline(g, "whmld", ok=".", clip=FX_CLIP)
    for i in range(3):                # sparks shed along the trail
        x = 2 + int(h01(i, f, 61) * 6)
        y = 4 + int(h01(i, f, 62) * 8)
        if g.get(x, y) == ".":
            g.put(x, y, "h" if i else "w", FX_CLIP)
    return g.rows()


def bolt_sheet(kind):
    """Projectile pointing RIGHT (the client rotates it toward the target). 4 frames
    (a flickering core and trail sparks); the arrow repeats one frame."""
    frames = [bolt_frames(kind, f) for f in range(4)]
    pal = {".": "transparent"}
    for k, name in zip("whmld", RAMPS[kind]):
        pal[k] = DB[name]
    for k, name in FIXED.items():
        pal[k] = DB[name]
    used = set("".join("".join(fr) for fr in frames))
    pal = {k: v for k, v in pal.items() if k in used or k == "."}
    return {"id": "bolt_" + kind, "category": "effects", "size": 16, "outline": "none",
            "notes": "Projectile (%s), points right, 4 frames. Generated by tools/art/spell_art.py." % kind,
            "palette": pal, "frames": frames}


def write(d):
    path = "art_src/%s/%s.sprite.json" % (d["category"], d["id"])
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        json.dump(d, f, indent=2)
    return path


def preview(sprites, out, scale=5):
    from PIL import Image
    cols = 8
    cell = 16 * scale + 6
    maxf = max(len(s["frames"]) for s in sprites)
    rows = (len(sprites) + cols - 1) // cols
    img = Image.new("RGB", (cols * cell * maxf if maxf > 1 else cols * cell, rows * cell), (58, 63, 74))
    for i, s in enumerate(sprites):
        pal = {k: (None if v == "transparent" else tuple(int(v[j:j + 2], 16) for j in (1, 3, 5))) for k, v in s["palette"].items()}
        bx = (i % cols) * cell * (maxf if maxf > 1 else 1) + 3
        by = (i // cols) * cell + 3
        for fi, fr in enumerate(s["frames"]):
            for y, row in enumerate(fr):
                for x, ch in enumerate(row):
                    c = pal.get(ch)
                    if c is None:
                        c = (40, 44, 52) if (x + y) % 2 else (48, 52, 60)
                    for yy in range(scale):
                        for xx in range(scale):
                            img.putpixel((bx + fi * cell + x * scale + xx, by + y * scale + yy), c)
    os.makedirs(os.path.dirname(out), exist_ok=True)
    img.save(out)
    print("preview ->", out)


if __name__ == "__main__":
    spells = json.load(open("resources/data/spells.json", encoding="utf-8"))["spells"]
    # --fx-only: effect sheets only (rune/conjure icons come from tools/art/rune_art.py)
    icons = [] if "--fx-only" in sys.argv else [icon(s) for s in spells]
    fx = [fx_sheet(k) for k in FX_RAMPS] + [bolt_sheet(k) for k in ("fire", "ice", "energy", "earth", "holy", "death", "physical")]
    if "--preview" in sys.argv:
        out = sys.argv[sys.argv.index("--preview") + 1]
        preview(icons, out)
        preview(fx, out.replace(".png", "_fx.png"), scale=5)
    else:
        for d in icons + fx:
            write(d)
        print("wrote %d icons, %d effect sheets" % (len(icons), len(fx)))
