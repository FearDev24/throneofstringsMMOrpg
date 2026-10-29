"""Desert pieces for the High Mesas and the Sand Burrows (art round A29, 2026-10-28; critic).

  mesa_rim_n, _e, _w  the rim of a mesa where the drop faces away (north, east, west): the mesa's
                      stony top, then at the edge a pale 1-px lip, a narrow dark band of rock face
                      and its outline, so the block rises on every side (the ledge of round outcrops
                      read as a pebble fence round a pen)
  mesa_path           the mesas' trail: warm sandstone grit, browner than the sand (the Sunscar's
                      olive dirt read as the grass patches)
  mesa_steps          where the trail cuts through a cliff: steps cut in the sandstone
  sand_chasm_face, sand_chasm_near   the Frayed Approach's fall in sandstone, fading to the dark
                      (the cave chasm's grey lip sat on red rock)

  python tools/art/desert_art.py
  godot --headless --path . --script res://tools/sprite_forge.gd -- art_src/tiles/mesa_rim*.sprite.json
      art_src/tiles/mesa_path*.sprite.json art_src/tiles/mesa_steps.sprite.json art_src/tiles/sand_chasm*.sprite.json
"""
import json

N = 16
PAL = {"o": "db_tan", "r": "db_bronze", "g": "db_peach", "M": "db_orange", "D": "db_brown", "T": "db_umber",
       "C": "db_plum", "K": "db_night", "B": "db_black"}


def hsh(x, y, s=0):
    return (((x * 73856093) ^ (y * 19349663) ^ (s * 83492791)) % 1000) / 1000.0


def top(seed):
    """The mesa's stony top (as mesa_scree): sand with rust gravel."""
    g = [["o" if hsh(x, y, seed) >= 0.2 else "r" for x in range(N)] for y in range(N)]
    for k in range(4):
        x, y = int(hsh(k, 1, seed + 4) * 14), int(hsh(k, 2, seed + 4) * 14)
        g[y][x], g[y][x + 1], g[y + 1][x], g[y + 1][x + 1] = "M", "D", "D", "T"
    return g


def rim(seed, side):
    """The edge on `side` ('n', 'e' or 'w'): from the edge in, outline, rock band 4-5 px, pale lip."""
    g = top(seed)
    for i in range(N):
        band = 4 + (1 if hsh(i, 3, seed) < 0.4 else 0)
        for d in range(band + 2):                       # d = distance from the edge
            c = "K" if d == 0 else "T" if d < band - 1 else "D" if d < band else "g"
            if d < band and c in "TD" and hsh(i, d, seed + 7) < 0.15:
                c = "C"                                 # cracks in the face
            if d == band + 1:
                c = "r"                                 # the top's grit right behind the lip
            x, y = {"n": (i, d), "e": (N - 1 - d, i), "w": (d, i)}[side]
            g[y][x] = c
    return g


def path(seed):
    g = [["D" if hsh(x, y, seed) < 0.55 else "o" if hsh(x, y, seed + 1) < 0.6 else "r" for x in range(N)] for y in range(N)]
    for k in range(5):
        x, y = int(hsh(k, 1, seed) * 15), int(hsh(k, 2, seed) * 15)
        g[y][x] = "T"
    return g


def steps():
    g = [["D"] * N for _ in range(N)]
    for y in range(N):
        for x in range(N):
            r = y % 4
            g[y][x] = "g" if r == 0 else "o" if r == 1 else "D" if r == 2 else "T"   # tread lit, riser in shadow
            if x in (0, N - 1):
                g[y][x] = "C"                                                     # cut walls either side
    return g


def chasm_face(seed):
    """Below the floor's edge: the sandstone lip, then the rock face falling into the dark."""
    g = [["B"] * N for _ in range(N)]
    for x in range(N):
        lip = 2 + (1 if hsh(x, 0, seed) < 0.3 else 0)
        for y in range(N):
            if y < lip:
                g[y][x] = "g" if y == 0 else "D"
            elif y < 7:
                g[y][x] = "T" if (x + y // 2) % 3 else "D"
            elif y < 11:
                g[y][x] = "C" if hsh(x, y, seed) < 0.75 else "T"
            elif y < 14:
                g[y][x] = "K" if hsh(x, y, seed) < 0.7 else "C"
    return g


def chasm_near(seed):
    g = [["K" if hsh(x, y, seed) < 0.6 else "C" if hsh(x, y, seed) < 0.85 else "B" for x in range(N)] for y in range(N)]
    return g


def write(name, frame, notes):
    used = set("".join("".join(r) for r in frame))
    d = {"id": name, "category": "tiles", "size": 16, "outline": "none", "notes": notes,
         "palette": {k: v for k, v in PAL.items() if k in used}, "frames": [["".join(r) for r in frame]]}
    json.dump(d, open("art_src/tiles/%s.sprite.json" % name, "w", encoding="utf-8", newline="\n"), indent=2)


for side in "new":
    write("mesa_rim_%s" % side, rim(3, side), "Mesa rim facing %s (A29): stony top, pale lip, a band of rock face at the edge. (tools/art/desert_art.py)" % side)
    write("mesa_rim_%s_v1" % side, rim(9, side), "Mesa rim variant.")
write("mesa_path", path(2), "Mesa trail (A29): warm sandstone grit. (tools/art/desert_art.py)")
write("mesa_path_v1", path(7), "Mesa trail variant.")
write("mesa_steps", steps(), "Steps cut in the sandstone where a mesa trail climbs a cliff (A29).")
write("sand_chasm_face", chasm_face(4), "The Frayed Approach's fall (A29): sandstone lip, face into the dark.")
write("sand_chasm_face_v1", chasm_face(11), "Sand chasm face variant.")
write("sand_chasm_near", chasm_near(5), "The edge of the sand chasm's dark (A29).")
print("desert tiles written")
