"""Orc Chief skill effects (Update 2.1, D-087): pixel-art animation strips for
art_src/effects/*.sprite.json, rendered by tools/sprite_forge.gd.

    PYTHONUTF8=1 python tools/art/boss_fx_art.py

  fx_axe_slam     32x32 x6  the Executioner's Strike: the axe arc falls, then an impact star
  fx_ground_crack 16x16 x6  Earth Rupture: a crack opens across a tile, dust and stones jump
  fx_charge_dust  16x16 x5  Brutal Charge: a dust puff along the charge line
  fx_war_cry      32x32 x6  Dominating Roar: red and gold sound rings spread out
  fx_summon       16x16 x7  Call of War: a war-horn smoke column, an orc steps out of it
Light from the top-left, the game's palette (art_src/palette.json), no outline (effects).
"""
import json
import math
import os

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "art_src", "effects")

PAL = {"W": "white", "y": "gold_hi", "Y": "gold", "o": "orange_hi", "O": "orange", "r": "red_hi", "R": "red",
       "D": "red_lo", "s": "steel_hi", "S": "steel", "n": "steel_lo", "k": "outline", "t": "tan", "T": "brown",
       "u": "brown_lo", "g": "grey_hi", "G": "grey", "e": "db_umber", "m": "db_plum"}


def canvas(n):
    return [["."] * n for _ in range(n)]


def put(g, x, y, k):
    x, y = int(round(x)), int(round(y))
    if 0 <= y < len(g) and 0 <= x < len(g):
        g[y][x] = k


def disc(g, cx, cy, r, k):
    for y in range(len(g)):
        for x in range(len(g)):
            if (x - cx) ** 2 + (y - cy) ** 2 <= r * r:
                g[y][x] = k


def ring(g, cx, cy, r, k, thick=1.0, sy=1.0, arc=None):
    for y in range(len(g)):
        for x in range(len(g)):
            d = math.hypot(x - cx, (y - cy) / sy)
            if abs(d - r) <= thick / 2:
                if arc:
                    a = math.degrees(math.atan2(y - cy, x - cx)) % 360
                    if not (arc[0] <= a <= arc[1]):
                        continue
                g[y][x] = k


def line(g, x0, y0, x1, y1, k):
    n = int(max(abs(x1 - x0), abs(y1 - y0))) + 1
    for i in range(n):
        t = i / max(1, n - 1)
        put(g, x0 + (x1 - x0) * t, y0 + (y1 - y0) * t, k)


def save(sid, size, frames, notes):
    used = sorted({c for f in frames for r in f for c in r} - {"."})
    d = {"id": sid, "category": "effects", "size": size, "outline": "none",
         "notes": notes + " (tools/art/boss_fx_art.py)",
         "palette": dict([(".", "transparent")] + [(c, PAL[c]) for c in used]),
         "frames": [["".join(r) for r in f] for f in frames]}
    with open(os.path.join(OUT, sid + ".sprite.json"), "w", encoding="utf-8", newline="\n") as fh:
        json.dump(d, fh, indent=2)
        fh.write("\n")


def axe_slam():
    frames = []
    for f in range(6):
        g = canvas(32)
        if f < 3:
            # the blade's arc sweeps down: a bright crescent and a trail
            a0 = 200 + f * 45
            ring(g, 16, 18, 11, "n", 3.0, 1.0, (a0 - 60, a0))
            ring(g, 16, 18, 11, "S", 2.0, 1.0, (a0 - 30, a0))
            ring(g, 16, 18, 11, "W", 1.0, 1.0, (a0 - 10, a0))
        else:
            k = f - 3
            # impact: a white-gold star on the ground, shards flying out, a dust ring
            disc(g, 16, 22, 4 - k, "W" if k == 0 else "y")
            for i in range(8):
                ang = i * math.pi / 4 + 0.3
                r0, r1 = 4 + k * 3, 7 + k * 4
                line(g, 16 + math.cos(ang) * r0, 22 + math.sin(ang) * r0 * 0.6,
                     16 + math.cos(ang) * r1, 22 + math.sin(ang) * r1 * 0.6, "Y" if i % 2 else "O")
            ring(g, 16, 22, 6 + k * 4, "t" if k < 2 else "T", 1.0, 0.5)
            for (dx, dy) in [(-7, -3), (6, -5), (-4, -7), (8, -2)]:
                put(g, 16 + dx * (1 + k * 0.4), 22 + dy * (1 + k * 0.5) + k * 2, "G")
        frames.append(g)
    save("fx_axe_slam", 32, frames, "Executioner's Strike: the axe arc falls, then an impact star and flying shards")


def ground_crack():
    frames = []
    pts = [(1, 9), (4, 8), (6, 10), (9, 7), (11, 9), (14, 6)]
    for f in range(6):
        g = canvas(16)
        n = min(len(pts), 2 + f)
        for i in range(n - 1):
            line(g, pts[i][0], pts[i][1] + 1, pts[i + 1][0], pts[i + 1][1] + 1, "u")    # the gap's dark lip
            line(g, pts[i][0], pts[i][1], pts[i + 1][0], pts[i + 1][1], "k")
        if f >= 2:
            line(g, 6, 10, 5, 13, "k"); line(g, 9, 7, 10, 4, "k")                      # side cracks
        if f >= 3:
            for (x, y) in [(3, 6), (8, 4), (12, 3), (13, 11), (5, 12)]:                 # stones jump
                put(g, x, y - (f - 3) * 2, "G" if (x + f) % 2 else "g")
            ring(g, 8, 9, 3 + (f - 3) * 2, "t", 1.0, 0.6)
        if f >= 5:
            for (x, y) in [(2, 5), (14, 12), (7, 2)]:
                put(g, x, y, "T")
        frames.append(g)
    save("fx_ground_crack", 16, frames, "Earth Rupture: a crack runs across the tile, dust and stones jump")


def charge_dust():
    frames = []
    for f in range(5):
        g = canvas(16)
        for (x, y, r) in [(5, 11, 2.5), (10, 12, 2.0), (8, 9, 1.8)]:
            rr = r + f * 0.9
            disc(g, x - f * 0.5, y - f * 0.6, rr, "t" if f < 3 else "T")
            disc(g, x - f * 0.5 - 0.6, y - f * 0.6 - 0.6, max(0.0, rr - 1.4), "g" if f < 2 else "t")
        if f >= 3:
            for y in range(16):
                for x in range(16):
                    if (x + y + f) % 3 == 0:
                        g[y][x] = "." if g[y][x] != "." else "."
        frames.append(g)
    save("fx_charge_dust", 16, frames, "Brutal Charge: a dust puff kicked up along the charge line")


def war_cry():
    frames = []
    for f in range(6):
        g = canvas(32)
        for i, col in enumerate(["R", "Y", "r"]):
            r = 4 + f * 2.6 - i * 3
            if r > 1:
                ring(g, 16, 18, r, col, 1.6 if i == 0 else 1.0, 0.75)
        if f < 3:
            disc(g, 16, 14, 2.5 - f * 0.6, "y")                                         # the roar's flash at the mouth
        for i in range(6):                                                              # sound strokes
            ang = i * math.pi / 3 + f * 0.2
            r0 = 6 + f * 2.4
            line(g, 16 + math.cos(ang) * r0, 18 + math.sin(ang) * r0 * 0.75,
                 16 + math.cos(ang) * (r0 + 2), 18 + math.sin(ang) * (r0 + 2) * 0.75, "D")
        frames.append(g)
    save("fx_war_cry", 32, frames, "Dominating Roar: red and gold sound rings spread from the boss")


def summon():
    frames = []
    for f in range(7):
        g = canvas(16)
        h = min(13, 3 + f * 2)
        for y in range(16 - h, 16):                                                     # a smoke column rising
            w = 2.5 + (16 - y) * 0.12 + math.sin(y * 0.9 + f) * 0.8
            for x in range(16):
                if abs(x - 8 + math.sin(y * 0.5 + f) * 0.6) <= w:
                    g[y][x] = "m" if (x + y + f) % 4 else "e"
        ring(g, 8, 14, 3 + f * 0.6, "R", 1.0, 0.45)                                     # the summoning ring
        if f >= 4:
            for (x, y) in [(7, 8), (9, 8)]:                                             # red eyes in the smoke
                put(g, x, y, "r")
        if f >= 5:
            for y in range(0, 16 - h + 4):
                for x in range(16):
                    if g[y][x] in "me" and (x * 7 + y * 3 + f) % 3 == 0:
                        g[y][x] = "."
        frames.append(g)
    save("fx_summon", 16, frames, "Call of War: a smoke column with a red ring, an orc's eyes appear inside")


if __name__ == "__main__":
    axe_slam(); ground_crack(); charge_dust(); war_cry(); summon()
    print("boss fx written")
