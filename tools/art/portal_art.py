"""Animated void portal (art_src/effects/portal_anim.sprite.json): 8 frames of 24x24, no
background — only the swirling circle over the real ground. Floor-level and walkable, so it
is drawn under creatures (the depth rule for tall objects does not apply).

    PYTHONUTF8=1 python tools/art/portal_art.py [--preview out.png]
"""
import json, math, sys

N, FRAMES = 24, 8
C = (N - 1) / 2.0
R = 10.6


def frame(f):
    g = [["."] * N for _ in range(N)]
    phase = f * (2 * math.pi / FRAMES)
    for y in range(N):
        for x in range(N):
            dx, dy = x - C, (y - C) * 1.08          # a touch flattened (seen from above-front)
            r = math.hypot(dx, dy)
            if r > R:
                continue
            a = math.atan2(dy, dx)
            s = math.sin(3 * a + r * 0.75 - phase * 1.0)
            if r < 2.2:
                pulse = (f % 4) in (0, 1)
                g[y][x] = "w" if (r < 1.0 and pulse) else ("k" if r < 1.6 else "v")    # void core
            elif r > R - 1.1:
                g[y][x] = "c" if math.sin(a * 6 + phase * 2) > 0.2 else "p"          # glowing rim
            elif s > 0.62:
                g[y][x] = "w" if r < 5 else "P"
            elif s > 0.15:
                g[y][x] = "p"
            elif s > -0.45:
                g[y][x] = "i"
            else:
                g[y][x] = "v"
    # sparkles orbiting just outside the rim
    for k in range(3):
        a = phase * 1.5 + k * 2.094
        sx, sy = int(round(C + math.cos(a) * (R + 0.5))), int(round(C + math.sin(a) * (R + 0.5) / 1.08))
        if 0 <= sx < N and 0 <= sy < N:
            g[sy][sx] = "c"
    return ["".join(r) for r in g]


PAL = {".": "transparent", "k": "db_black", "v": "db_night", "i": "db_indigo", "p": "db_purple",
       "P": "db_pink", "w": "db_white", "c": "db_cyan"}

if __name__ == "__main__":
    frames = [frame(f) for f in range(FRAMES)]
    d = {"id": "portal_anim", "category": "effects", "size": N, "outline": "none",
         "notes": "Animated void portal, 8 frames 24x24, transparent background (tools/art/portal_art.py).",
         "palette": PAL, "frames": frames}
    if "--preview" in sys.argv:
        from PIL import Image
        cols = json.load(open("art_src/palette.json", encoding="utf-8"))["colors"]
        sc = 6
        img = Image.new("RGB", (FRAMES * (N * sc + 6), N * sc + 6), (106, 90, 60))
        for i, fr in enumerate(frames):
            for y, row in enumerate(fr):
                for x, ch in enumerate(row):
                    if ch == ".": continue
                    v = cols[PAL[ch]]
                    c = tuple(int(v[j:j + 2], 16) for j in (1, 3, 5))
                    for a in range(sc):
                        for b in range(sc):
                            img.putpixel((i * (N * sc + 6) + x * sc + a, 3 + y * sc + b), c)
        img.save(sys.argv[sys.argv.index("--preview") + 1])
        print("preview written")
    else:
        json.dump(d, open("art_src/effects/portal_anim.sprite.json", "w", encoding="utf-8"), indent=2)
        print("wrote portal_anim")
