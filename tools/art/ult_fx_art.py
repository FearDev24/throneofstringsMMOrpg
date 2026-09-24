"""Ultimate spell effects: big 32x32, 6-frame bursts for the elemental area spells
(energy strikes from the sky, fire explosions, ice spikes, earth eruptions, pillars of
light). Drawn procedurally with the DawnBringer-32 palette (seeded, reproducible) and
scattered over the area by the client, so an ultimate reads as one big storm instead of
a grid of tiles. Writes art_src/effects/fx_ult_<element>.sprite.json (sprite_forge).

    PYTHONUTF8=1 python tools/art/ult_fx_art.py [--preview out.png]
"""
import json, math, random, sys

N = 32
PAL = {"W": "db_white", "Y": "db_yellow", "O": "db_orange", "R": "db_crimson", "D": "db_umber",
       "S": "db_stone", "s": "db_slate", "P": "db_pink", "V": "db_purple", "v": "db_indigo",
       "C": "db_cyan", "I": "db_ice", "B": "db_sky", "b": "db_blue", "T": "db_tan", "K": "db_brown",
       "G": "db_green", "L": "db_lime", "H": "db_peach"}


def blank():
    return [["."] * N for _ in range(N)]


def put(g, x, y, c):
    x, y = int(round(x)), int(round(y))
    if 0 <= x < N and 0 <= y < N:
        g[y][x] = c


def disc(g, cx, cy, r, c, rough=0.0, rnd=None):
    for y in range(N):
        for x in range(N):
            d = math.hypot(x - cx, y - cy)
            lim = r + (rnd.uniform(-rough, rough) if rnd and rough else 0)
            if d <= lim:
                g[y][x] = c


def ring(g, cx, cy, r, c, w=1.0):
    for y in range(N):
        for x in range(N):
            if abs(math.hypot(x - cx, y - cy) - r) <= w * 0.5:
                g[y][x] = c


def rows(g):
    return ["".join(r) for r in g]


def sparks(g, rnd, n, cx, cy, spread, cols):
    for _ in range(n):
        a = rnd.uniform(0, math.tau)
        d = rnd.uniform(spread * 0.3, spread)
        put(g, cx + math.cos(a) * d, cy + math.sin(a) * d * 0.7, rnd.choice(cols))


# ---------------------------------------------------------------- energy: strike from the sky
def energy():
    rnd = random.Random(7)
    gx, gy = 16, 27
    pts = [(16 + rnd.randint(-3, 3), 0)]
    y = 0
    while y < gy:
        y = min(gy, y + rnd.randint(2, 4))
        pts.append((max(4, min(27, pts[-1][0] + rnd.randint(-2, 2))), y))
    pts[-1] = (gx, gy)
    branch = [(pts[4][0], pts[4][1])]
    for _ in range(4):
        branch.append((branch[-1][0] + rnd.choice([-2, 2]), branch[-1][1] + 3))

    def bolt(g, path, core, glow):
        for (x0, y0), (x1, y1) in zip(path, path[1:]):
            steps = max(abs(x1 - x0), abs(y1 - y0), 1)
            for i in range(steps + 1):
                x = x0 + (x1 - x0) * i / steps
                yy = y0 + (y1 - y0) * i / steps
                put(g, x - 1, yy, glow); put(g, x + 1, yy, glow)
            for i in range(steps + 1):
                put(g, x0 + (x1 - x0) * i / steps, y0 + (y1 - y0) * i / steps, core)

    frames = []
    g = blank(); bolt(g, pts, "W", "P"); frames.append(g)
    g = blank(); bolt(g, pts, "W", "P"); bolt(g, branch, "P", "V"); disc(g, gx, gy, 3, "P"); disc(g, gx, gy, 1.5, "W"); frames.append(g)
    g = blank(); bolt(g, pts, "P", "V"); disc(g, gx, gy, 5, "V"); disc(g, gx, gy, 3.5, "P"); disc(g, gx, gy, 2, "W"); sparks(g, rnd, 14, gx, gy, 10, "WPP"); frames.append(g)
    g = blank(); ring(g, gx, gy, 7, "P", 1.4); ring(g, gx, gy, 5, "V", 1.0); sparks(g, rnd, 16, gx, gy - 3, 12, "PWV"); frames.append(g)
    g = blank(); ring(g, gx, gy, 9, "V", 1.0); sparks(g, rnd, 10, gx, gy - 4, 13, "PV"); frames.append(g)
    g = blank(); sparks(g, rnd, 6, gx, gy - 4, 13, "Vv"); frames.append(g)
    return frames


# ---------------------------------------------------------------- fire: ground explosion
def fire():
    rnd = random.Random(11)
    cx, cy = 16, 20
    frames = []
    g = blank(); disc(g, cx, cy + 3, 3, "Y"); disc(g, cx, cy + 3, 1.5, "W"); frames.append(g)
    g = blank(); disc(g, cx, cy, 7, "R", 1.0, rnd); disc(g, cx, cy, 5, "O", 1.0, rnd); disc(g, cx, cy, 3, "Y"); disc(g, cx, cy, 1.5, "W"); frames.append(g)
    g = blank(); disc(g, cx, cy - 1, 10, "D", 1.5, rnd); disc(g, cx, cy - 1, 8.5, "R", 1.5, rnd); disc(g, cx, cy - 1, 6.5, "O", 1.2, rnd); disc(g, cx, cy, 4, "Y", 1.0, rnd); sparks(g, rnd, 10, cx, cy, 14, "YO"); frames.append(g)
    g = blank(); disc(g, cx, cy - 3, 11, "S", 2.0, rnd); disc(g, cx, cy - 2, 9, "R", 2.0, rnd); disc(g, cx, cy - 1, 6, "O", 1.5, rnd)
    for _ in range(40): put(g, cx + rnd.uniform(-9, 9), cy + rnd.uniform(-9, 6), ".")
    sparks(g, rnd, 14, cx, cy, 15, "YOO"); frames.append(g)
    g = blank()
    for _ in range(26): put(g, cx + rnd.uniform(-11, 11), cy - 6 + rnd.uniform(-8, 6), rnd.choice("SSs"))
    sparks(g, rnd, 12, cx, cy, 14, "OR"); frames.append(g)
    g = blank()
    for _ in range(10): put(g, cx + rnd.uniform(-12, 12), cy - 8 + rnd.uniform(-8, 6), "s")
    sparks(g, rnd, 5, cx, cy, 14, "R"); frames.append(g)
    return frames


# ---------------------------------------------------------------- ice: spikes erupt and shatter
def ice():
    rnd = random.Random(5)
    base = 28
    spikes = [(9, 9, 3), (14, 16, 4), (19, 12, 3), (24, 8, 2), (5, 6, 2)]   # x, height, half width

    def spike(g, x, h, w):
        for yy in range(h):
            half = w * (1 - yy / max(1, h))
            for dx in range(-int(half), int(half) + 1):
                c = "I" if dx < 0 else ("C" if dx == 0 else "B")
                put(g, x + dx, base - yy, c)
        put(g, x, base - h, "W")

    frames = []
    for k, scale in enumerate([0.3, 0.7, 1.0]):
        g = blank()
        for (x, h, w) in spikes:
            spike(g, x, max(1, int(h * scale)), w)
        if k == 2:
            sparks(g, rnd, 8, 16, 18, 12, "WI")
        frames.append(g)
    g = blank()
    for (x, h, w) in spikes:
        spike(g, x, int(h * 0.6), w)
    sparks(g, rnd, 20, 16, 20, 13, "ICW"); frames.append(g)
    g = blank(); sparks(g, rnd, 22, 16, 22, 14, "ICB"); frames.append(g)
    g = blank(); sparks(g, rnd, 8, 16, 24, 14, "IW"); frames.append(g)
    return frames


# ---------------------------------------------------------------- earth: the ground bursts
def earth():
    rnd = random.Random(3)
    cx, base = 16, 27
    frames = []
    g = blank()
    x = 4
    while x < 28:
        put(g, x, base + rnd.choice([0, 0, 1]), "D"); x += 1
    frames.append(g)

    def rocks(g, lift, spread, n=7):
        for i in range(n):
            x = cx + (i - n // 2) * spread / n * 2 + rnd.uniform(-1, 1)
            y = base - lift * (1 - abs(i - n // 2) / (n // 2 + 1)) - rnd.uniform(0, 2)
            disc(g, x, y, 1.6, "K"); put(g, x - 1, y - 1, "T"); put(g, x + 1, y + 1, "D")

    g = blank(); disc(g, cx, base, 6, "T", 1.0, rnd); rocks(g, 6, 8); frames.append(g)
    g = blank(); disc(g, cx, base - 2, 9, "T", 1.5, rnd); disc(g, cx, base - 1, 5, "H", 1.0, rnd); rocks(g, 12, 11); sparks(g, rnd, 6, cx, base - 8, 10, "GL"); frames.append(g)
    g = blank(); disc(g, cx, base - 3, 11, "T", 2.0, rnd)
    for _ in range(35): put(g, cx + rnd.uniform(-10, 10), base - 3 + rnd.uniform(-10, 8), ".")
    rocks(g, 9, 13); sparks(g, rnd, 8, cx, base - 10, 12, "GL"); frames.append(g)
    g = blank()
    for _ in range(24): put(g, cx + rnd.uniform(-12, 12), base - 2 + rnd.uniform(-6, 3), rnd.choice("TTH"))
    rocks(g, 3, 14, 5); frames.append(g)
    g = blank()
    for _ in range(9): put(g, cx + rnd.uniform(-12, 12), base + rnd.uniform(-2, 2), rnd.choice("TK"))
    frames.append(g)
    return frames


# ---------------------------------------------------------------- holy: pillar of light
def holy():
    rnd = random.Random(9)
    cx, base = 16, 28
    frames = []

    def beam(g, w, core="W", glow="Y"):
        for y in range(0, base + 1):
            for dx in range(-w, w + 1):
                put(g, cx + dx, y, core if abs(dx) < max(1, w - 1) else glow)

    g = blank(); beam(g, 1); frames.append(g)
    g = blank(); beam(g, 3); disc(g, cx, base, 3, "Y"); frames.append(g)
    g = blank(); beam(g, 3); disc(g, cx, base, 5, "Y"); disc(g, cx, base, 3, "W")
    for d in range(3, 10):
        put(g, cx - d, base - d * 0.4, "Y"); put(g, cx + d, base - d * 0.4, "Y")
    sparks(g, rnd, 10, cx, base - 6, 12, "WY"); frames.append(g)
    g = blank(); beam(g, 2, "Y", "O"); ring(g, cx, base - 1, 7, "Y", 1.2); sparks(g, rnd, 14, cx, base - 8, 13, "WYY"); frames.append(g)
    g = blank(); ring(g, cx, base - 2, 9, "O", 1.0); sparks(g, rnd, 12, cx, base - 9, 14, "YH"); frames.append(g)
    g = blank(); sparks(g, rnd, 6, cx, base - 10, 14, "YH"); frames.append(g)
    return frames


OUT = {}
for el, fn in (("energy", energy), ("fire", fire), ("ice", ice), ("earth", earth), ("holy", holy)):
    frames = [rows(f) for f in fn()]
    assert len(frames) == 6
    used = {c for f in frames for r in f for c in r} - {"."}
    OUT[el] = {"id": "fx_ult_" + el, "category": "effects", "size": N, "outline": "none",
               "notes": "Ultimate %s burst (32x32, 6 frames), scattered over the area by the client." % el,
               "palette": {".": "transparent", **{k: v for k, v in PAL.items() if k in used}},
               "frames": frames}


if __name__ == "__main__":
    if "--preview" in sys.argv:
        from PIL import Image
        pal = json.load(open("art_src/palette.json", encoding="utf-8"))["colors"]
        sc = 5
        img = Image.new("RGBA", (6 * (N * sc + 6), len(OUT) * (N * sc + 6)), (60, 90, 55, 255))
        for r, d in enumerate(OUT.values()):
            for fi, fr in enumerate(d["frames"]):
                for y, row in enumerate(fr):
                    for x, ch in enumerate(row):
                        if ch == ".":
                            continue
                        v = pal[d["palette"][ch]]
                        c = tuple(int(v[j:j + 2], 16) for j in (1, 3, 5)) + (255,)
                        for a in range(sc):
                            for b in range(sc):
                                img.putpixel((fi * (N * sc + 6) + x * sc + a, r * (N * sc + 6) + y * sc + b), c)
        img.save(sys.argv[sys.argv.index("--preview") + 1])
        print("preview written")
    else:
        for el, d in OUT.items():
            json.dump(d, open("art_src/effects/fx_ult_%s.sprite.json" % el, "w", encoding="utf-8"), indent=2)
            print("wrote fx_ult_" + el)
