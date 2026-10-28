"""Chasm tiles (art round A25, 2026-10-28; critic: the void tile read as a black hole or a
rendering error). Three tiles a cave plan uses for a drop (tools/art/cave_layout.py):

  chasm_face  the far side of the floor's edge: a lit stone lip, then a rock face falling away
              into the dark (it sits on a chasm cell whose north neighbour is floor)
  chasm_near  the first tile of the drop elsewhere on its rim: charcoal fading to night
  chasm       the depth: night to black; its rare variant shows two or three crystals far below

  python tools/art/chasm_art.py
  godot --headless --path . --script res://tools/sprite_forge.gd -- art_src/tiles/chasm*.sprite.json
"""
import json

N = 16
PAL = {"S": "db_steel", "T": "db_stone", "C": "db_charcoal", "N": "db_night", "B": "db_black",
       "I": "db_indigo", "Y": "db_cyan", "D": "db_slate"}


def hsh(x, y, s=0):
    return (((x * 73856093) ^ (y * 19349663) ^ (s * 83492791)) % 1000) / 1000.0


def face(seed):
    g = [["B"] * N for _ in range(N)]
    for y in range(N):
        for x in range(N):
            if y == 0:
                c = "S"                                     # the lit lip of the floor above
            elif y <= 2:
                c = "T"
            elif y <= 9:                                    # the rock face, strata, darkening
                c = "C" if (y + (x // 4 + seed) % 2) % 3 else "D"
                if y >= 7:
                    c = "C" if hsh(x, y, seed) < 0.6 else "N"
                if hsh(x, y, seed + 3) < 0.08:
                    c = "N"
            elif y <= 12:
                c = "N" if hsh(x, y, seed + 5) < 0.75 else "C"
            else:
                c = "B" if hsh(x, y, seed + 7) < 0.7 else "N"
            g[y][x] = c
    return g


def near(seed):
    g = [["N"] * N for _ in range(N)]
    for y in range(N):
        for x in range(N):
            r = hsh(x, y, seed)
            g[y][x] = "C" if r < 0.12 else "N" if r < 0.7 else "B"
    return g


def deep(seed, crystals=0):
    g = [["B"] * N for _ in range(N)]
    for y in range(N):
        for x in range(N):
            if hsh(x, y, seed) < 0.18:
                g[y][x] = "N"
    for k in range(crystals):                               # far below: a cold glint or two
        x, y = 3 + int(hsh(k, 1, seed) * 10), 3 + int(hsh(k, 2, seed) * 10)
        g[y][x] = "Y"
        g[y + 1][x] = "I"
        if x + 1 < N:
            g[y + 1][x + 1] = "I"
    return g


def write(name, frame, notes):
    d = {"id": name, "category": "tiles", "size": 16, "outline": "none", "notes": notes, "palette": PAL,
         "frames": [["".join(r) for r in frame]]}
    json.dump(d, open("art_src/tiles/%s.sprite.json" % name, "w", encoding="utf-8", newline="\n"), indent=2)


write("chasm_face", face(1), "Chasm edge (A25): lit stone lip, rock face falling into the dark.")
write("chasm_face_v1", face(4), "Chasm edge variant.")
write("chasm_near", near(2), "First tile of a drop on its rim: charcoal fading to night (A25).")
write("chasm", deep(3), "The depth of a chasm: night to black (A25).")
write("chasm_v1", deep(9), "Chasm depth variant.")
write("chasm_v2", deep(5, crystals=2), "Chasm depth, rare: crystals glinting far below (A25).")
print("chasm tiles written")
