"""Feedback pack inspired by patch-gg/pixelfx (MIT; docs/art_review/2026-11-07_pixelfx.md): its
method, redrawn at Strings' scale (16 px heroes, 32x32 effect frames) in DawnBringer-32. Every
effect runs in phases (the pixelfx authoring guide): a white hero frame on release, a spread,
a hold of glints, a long decay; lines and sparks rather than fills; seeded, so reproducible.

  fx_poof          32x32, 8 frames: a creature falls: a white pop, a ring of dust spreading
                   along the ground, motes rising and fading (spawn & death)
  fx_respawn       32x32, 10 frames: a column of light comes down on the temple floor, a ring
                   spreads at the feet, sparks rise (spawn & death)
  fx_rare_drop     32x32, 9 frames: a four-point glint pops over a corpse with a rare+ item,
                   motes rise; drawn in white and ice so the client tints it by rarity (pickups)
  fx_chest         32x32, 12 frames: the daily chest: it shakes, the lid flies up on a white
                   frame, coins and sparks burst up and rain down (pickups)
  fx_achievement   32x32, 10 frames: a gold star stamps in on a white frame, rays spin out,
                   sparks settle (ui)

  python tools/art/pixelfx_pack.py
  godot --headless --path . --script res://tools/sprite_forge.gd -- art_src/effects/fx_poof.sprite.json ...
"""
import json
import math
import random

N = 32
written = []


def canvas():
    return [["."] * N for _ in range(N)]


def put(g, x, y, c):
    x, y = int(round(x)), int(round(y))
    if 0 <= x < N and 0 <= y < N:
        g[y][x] = c


def ring(g, cx, cy, rx, ry, c, gap=0.0, rng=None):
    steps = int(2 * math.pi * max(rx, ry) * 1.5) + 8
    for i in range(steps):
        a = 2 * math.pi * i / steps
        if gap and rng and rng.random() < gap:
            continue
        put(g, cx + math.cos(a) * rx, cy + math.sin(a) * ry, c)


def disc(g, cx, cy, r, c):
    for y in range(N):
        for x in range(N):
            if (x + 0.5 - cx) ** 2 + (y + 0.5 - cy) ** 2 <= r * r:
                g[y][x] = c


def save(sid, pal, frames, notes):
    d = {"id": sid, "category": "effects", "size": N, "outline": "none",
         "notes": notes + " Inspired by patch-gg/pixelfx (MIT), redrawn at Strings' scale. (tools/art/pixelfx_pack.py)",
         "palette": dict({".": "transparent"}, **pal), "frames": [["".join(r) for r in f] for f in frames]}
    path = "art_src/effects/%s.sprite.json" % sid
    with open(path, "w", encoding="utf-8", newline="\n") as fh:
        json.dump(d, fh, indent=2)
        fh.write("\n")
    written.append(path)


# ---- fx_poof: a creature falls ---------------------------------------------------------------
def poof():
    rng = random.Random(7)
    motes = [(16 + rng.uniform(-6, 6), 22 + rng.uniform(-3, 2), rng.uniform(0.6, 1.3)) for _ in range(10)]
    frames = []
    for f in range(8):
        g = canvas()
        if f == 0:                                     # the hero frame: a white pop
            disc(g, 16, 20, 3.2, "W")
            ring(g, 16, 20, 5, 3, "w")
        else:
            r = 3 + f * 1.9
            ring(g, 16, 24, r, r * 0.42, "s" if f < 4 else "d", gap=0.15 + f * 0.07, rng=random.Random(f))
            if f < 5:
                ring(g, 16, 24, r - 1.5, (r - 1.5) * 0.42, "w" if f < 3 else "s", gap=0.4, rng=random.Random(f + 9))
            for (mx, my, sp) in motes:
                y = my - f * 2.2 * sp
                if f < 7 and rng.random() > f * 0.09:
                    put(g, mx + math.sin(f + mx) * 0.8, y, "W" if f < 3 else ("w" if f < 5 else "s"))
        frames.append(g)
    return frames


save("fx_poof", {"W": "db_white", "w": "db_ice", "s": "db_steel", "d": "db_slate"}, poof(),
     "A creature falls: a white pop, a ring of dust spreading along the ground, motes rising and fading; 8 frames.")


# ---- fx_respawn: a column of light ------------------------------------------------------------
def respawn():
    rng = random.Random(3)
    frames = []
    for f in range(10):
        g = canvas()
        if f <= 1:                                     # the beam drops from the top
            bottom = 10 + f * 18
            for y in range(0, min(N, bottom)):
                put(g, 16, y, "W")
                put(g, 15, y, "y")
                put(g, 17, y, "y")
        elif f <= 4:                                   # full column, a white hero frame at f=2
            w = 3 if f == 2 else (2 if f == 3 else 1)
            for y in range(0, 29):
                for dx in range(-w, w + 1):
                    put(g, 16 + dx, y, "W" if abs(dx) < w or f == 2 else "y")
                if y % 3 == f % 3:
                    put(g, 16 - w - 1, y, "o")
                    put(g, 16 + w + 1, y, "o")
            ring(g, 16, 28, 3 + f * 1.6, 1.4 + f * 0.5, "y")
        else:                                          # it fades upward; the ring spreads and breaks
            top = (f - 4) * 6
            for y in range(top, 28, 2):
                put(g, 16, y, "y" if f < 7 else "o")
            ring(g, 16, 28, 8 + (f - 4) * 1.8, 3 + (f - 4) * 0.6, "o" if f < 8 else "d", gap=0.2 + (f - 5) * 0.12, rng=random.Random(f))
        if f >= 3:                                     # sparks rise round the feet
            for i in range(7):
                sx = 16 + rng.uniform(-9, 9)
                sy = 28 - (f - 3) * 3 - i * 2.5
                if sy > 2 and rng.random() < 0.8 - (f - 3) * 0.06:
                    put(g, sx, sy, "W" if (i + f) % 3 == 0 else "y")
        frames.append(g)
    return frames


save("fx_respawn", {"W": "db_white", "y": "db_yellow", "o": "db_orange", "d": "db_bronze"}, respawn(),
     "Respawn: a column of light comes down on the temple floor, a white frame, a ring spreading at the feet, sparks rising; 10 frames.")


# ---- fx_rare_drop: a glint over the corpse ---------------------------------------------------
def rare_drop():
    rng = random.Random(11)
    motes = [(16 + rng.uniform(-7, 7), 24 + rng.uniform(-2, 3)) for _ in range(6)]
    frames = []
    for f in range(9):
        g = canvas()
        size = [1, 4, 7, 6, 5, 4, 3, 2, 1][f]
        cx, cy = 16, 16
        for i in range(1, size + 1):                   # the four-point star
            c = "W" if i <= size // 2 + 1 else "w"
            for dx, dy in ((i, 0), (-i, 0), (0, i), (0, -i)):
                put(g, cx + dx, cy + dy, c)
        put(g, cx, cy, "W")
        if 1 <= f <= 4:
            for dx, dy in ((1, 1), (-1, 1), (1, -1), (-1, -1)):
                put(g, cx + dx, cy + dy, "w")
        if f == 2:
            ring(g, cx, cy, 9, 9, "s", gap=0.5, rng=random.Random(5))
        for k, (mx, my) in enumerate(motes):
            y = my - f * 1.6 - k * 0.5
            if f >= 2 and (f + k) % 4 != 0:
                put(g, mx, y, "w" if f < 6 else "s")
        frames.append(g)
    return frames


save("fx_rare_drop", {"W": "db_white", "w": "db_ice", "s": "db_steel"}, rare_drop(),
     "A rare drop: a four-point glint pops over the corpse, motes rise; white and ice, tinted by rarity in the client; 9 frames.")


# ---- fx_chest: the daily chest opens --------------------------------------------------------
def chest_body(g, lid_up, shake):
    x0, y0 = 10 + shake, 20
    for y in range(y0, y0 + 8):                        # the box: wood lit top-left, iron bands
        for x in range(x0, x0 + 12):
            c = "b" if x < x0 + 6 else "u"
            if y == y0 + 7:
                c = "k"
            if x in (x0 + 2, x0 + 9):
                c = "i"
            g[y][x] = c
    g[y0 + 2][x0 + 5] = g[y0 + 2][x0 + 6] = "y"        # the lock
    if lid_up == 0:
        for x in range(x0, x0 + 12):
            g[y0 - 3][x] = "t"
            g[y0 - 2][x] = "b" if x < x0 + 6 else "u"
            g[y0 - 1][x] = "i" if x in (x0 + 2, x0 + 9) else "u"
    else:                                              # open: the lid stands up behind, gold inside
        for x in range(x0, x0 + 12):
            g[y0 - 1][x] = "k" if x in (x0, x0 + 11) else ("y" if (x + lid_up) % 3 else "Y")
            for y in range(y0 - 5, y0 - 1):
                g[y][x] = "t" if y == y0 - 5 else ("u" if x >= x0 + 6 else "b")
            if x in (x0 + 2, x0 + 9):
                g[y0 - 3][x] = "i"


def chest():
    rng = random.Random(21)
    coins = [(rng.uniform(-40, 40), rng.uniform(-110, -80), rng.choice("yYo")) for _ in range(10)]
    frames = []
    for f in range(12):
        g = canvas()
        shake = [0, 1, -1, 1, 0, 0, 0, 0, 0, 0, 0, 0][f]
        lid = 0 if f < 4 else min(6, (f - 3) * 3)
        if f == 4:                                     # the white hero frame on release
            disc(g, 16, 16, 7, "W")
        chest_body(g, lid, shake)
        if f >= 4:
            t = (f - 4) * 0.12
            for (vx, vy, c) in coins:
                x = 16 + vx * t
                y = 15 + vy * t + 300 * t * t
                if y < 30 and f < 11:
                    for dx, dy in ((0, 0), (1, 0), (0, 1), (1, 1)):        # 2x2 coins with a lit corner
                        put(g, x + dx, y + dy, "Y" if (dx, dy) == (0, 0) else ("o" if (dx, dy) == (1, 1) else c if c != "Y" else "y"))
            if f < 8:
                ring(g, 16, 17, 4 + (f - 4) * 2.5, 2 + (f - 4) * 1.2, "y", gap=0.35, rng=random.Random(f))
        if f >= 6:
            for i in range(4):                         # glints settle on the coins in the chest
                if (f + i) % 3 == 0:
                    put(g, 12 + i * 3, 19, "W")
        frames.append(g)
    return frames


save("fx_chest", {"W": "db_white", "Y": "db_white", "y": "db_yellow", "o": "db_orange", "b": "db_brown", "u": "db_umber",
                  "t": "db_tan", "i": "db_steel", "k": "db_black"}, chest(),
     "The daily chest: it shakes, the lid flies up on a white frame, coins and sparks burst out and rain down, glints settle; 12 frames.")


# ---- fx_achievement: a gold star stamps in -----------------------------------------------------
def star(g, cx, cy, r, c, inner=0.45):
    pts = []
    for i in range(10):
        a = -math.pi / 2 + i * math.pi / 5
        rr = r if i % 2 == 0 else r * inner
        pts.append((cx + math.cos(a) * rr, cy + math.sin(a) * rr))
    for y in range(N):
        for x in range(N):
            px, py = x + 0.5, y + 0.5
            inside = False
            j = len(pts) - 1
            for i in range(len(pts)):
                xi, yi = pts[i]
                xj, yj = pts[j]
                if (yi > py) != (yj > py) and px < (xj - xi) * (py - yi) / (yj - yi) + xi:
                    inside = not inside
                j = i
            if inside:
                g[y][x] = c


def achievement():
    frames = []
    for f in range(10):
        g = canvas()
        r = [11, 9, 8, 8, 8, 8, 8, 8, 7, 6][f]
        if f == 0:
            disc(g, 16, 16, 12, "W")
        if 1 <= f <= 6:                                # rays spin out behind it
            for k in range(8):
                a = k * math.pi / 4 + f * 0.18
                for d in range(10, 15 + f):
                    if (d + k) % 2 == 0:
                        put(g, 16 + math.cos(a) * d, 16 + math.sin(a) * d, "y" if f < 4 else "o")
        star(g, 16, 16, r, "o")
        star(g, 15.5, 15.5, r - 1.5, "y")
        star(g, 15, 15, r - 4, "Y" if f < 3 else "y")
        put(g, 13, 12, "W")
        if f >= 5:
            rng = random.Random(f)
            for i in range(5):
                if rng.random() < 0.7 - (f - 5) * 0.1:
                    put(g, rng.uniform(4, 28), rng.uniform(4, 28), "W")
        frames.append(g)
    return frames


save("fx_achievement", {"W": "db_white", "Y": "db_white", "y": "db_yellow", "o": "db_orange"}, achievement(),
     "An achievement: a gold star stamps in on a white frame, rays spin out behind it, sparks settle; 10 frames.")

print(" ".join(written))


# ---- conditions on the body (D-131): loops drawn round a 16 px character ----------------------
def cond_poison():
    """Poisoned: green bubbles rise round the body and pop, a drip falls; 8 frames, looping."""
    bubbles = [(10, 0, 1.0), (20, 3, 1.4), (14, 5, 1.1), (23, 1, 0.9)]     # x, phase, size
    frames = []
    for f in range(8):
        g = canvas()
        for (bx, ph, sz) in bubbles:
            t = (f + ph) % 8
            y = 27 - t * 2.6
            x = bx + math.sin((f + ph) * 0.9) * 0.8
            if t < 6:
                r = sz + t * 0.12
                ring(g, x, y, r, r, "g")
                put(g, x - 0.5, y - r * 0.6, "l")              # the bubble's lit edge
            elif t == 6:
                for dx, dy in ((-1, -1), (1, -1), (-1, 1), (1, 1)):
                    put(g, x + dx * 1.5, y + dy * 1.5, "l")    # it pops
        dy = (f * 2) % 8
        put(g, 17, 18 + dy, "o")
        frames.append(g)
    return frames


save("fx_cond_poison", {"l": "db_lime", "g": "db_green", "o": "db_olive"}, cond_poison(),
     "Poisoned (a condition on the body): green bubbles rise round the character and pop, a drip falls; 8 frames, a loop.")


def cond_slow():
    """Slowed: roots coil round the feet and tighten, a leaf on them; 8 frames, looping."""
    frames = []
    for f in range(8):
        g = canvas()
        squeeze = [0, 0.3, 0.6, 0.8, 0.8, 0.6, 0.3, 0][f]
        rx = 7 - squeeze * 1.5
        for k in range(26):
            a = 2 * math.pi * k / 26 + f * 0.25
            x = 16 + math.cos(a) * rx
            y = 29 + math.sin(a) * rx * 0.35
            put(g, x, y, "b" if math.sin(a) > 0 else "u")      # the near side lit, the far side dark
        for k in range(3):                                    # tendrils climbing the legs
            a = k * 2.1 + f * 0.25
            x0 = 16 + math.cos(a) * rx
            for i in range(3 + (f + k) % 2):
                put(g, x0 + math.sin(i + k) * 0.6, 28 - i, "u" if i % 2 else "b")
        put(g, 16 + math.cos(f * 0.25) * rx, 28, "l")          # a leaf riding the coil
        for y in range(N - 1, 0, -1):                          # a dark rim under the coil: it reads on dirt too
            for x in range(N):
                if g[y][x] == "." and g[y - 1][x] in "bul":
                    g[y][x] = "k"
        frames.append(g)
    return frames


save("fx_cond_slow", {"b": "db_tan", "u": "db_brown", "l": "db_lime", "k": "db_night"}, cond_slow(),
     "Slowed or rooted (a condition on the body): roots coil round the feet and tighten, a leaf on them; 8 frames, a loop.")
