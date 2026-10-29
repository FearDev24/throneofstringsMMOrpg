"""Cave mouth decor (art round A24, 2026-10-25; critic: a mouth must be one drawn object, not
rock tiles in steps). 80x64 art on a 5x3 footprint: a rounded rock mound lit from the top-left,
a cliff face only on its south side, a dark arch with a lit stone lip in the middle of the face
(over the portal tile, footprint column 2, bottom row), moss on the crown and loose stones at
the foot. Drawn pixel by pixel from shapes and a fixed hash; no filters.
sand_mouth (A29): the same mound in red sandstone, sand on the crown, for the Sunscar Wastes.

  python tools/art/cave_mouth_art.py
  godot --headless --path . --script res://tools/sprite_forge.gd -- art_src/objects/cave_mouth.sprite.json art_src/objects/sand_mouth.sprite.json
"""
import json
import math

W, H = 80, 64
PAL = {".": "transparent", "K": "outline", "H": "db_steel", "M": "db_mauve", "D": "db_slate",
       "F": "db_stone", "S": "db_charcoal", "N": "db_night", "B": "db_black", "L": "db_ice",
       "G": "db_olive", "g": "db_moss", "c": "db_cyan", "P": "db_purple", "Q": "db_pink", "I": "db_indigo"}


def hsh(x, y, s=0):
    return (((x * 73856093) ^ (y * 19349663) ^ (s * 83492791)) % 1000) / 1000.0


g = [["." for _ in range(W)] for _ in range(H)]
cid = [[-1 for _ in range(W)] for _ in range(H)]
# rock blocks, back to front: (centre x, centre y, radius x, radius y). The front pair leaves the
# middle of the bottom open for the mouth.
BLOCKS = [(40, 36, 39, 27),               # 0: the mass behind, in shadow: gaps read as crevices
          (22, 19, 16, 12), (45, 13, 17, 12), (63, 21, 14, 11),
          (13, 35, 12, 12), (37, 31, 17, 13), (65, 37, 13, 12),
          (15, 52, 13, 11), (65, 53, 13, 10)]
for k, (bx, by, rx, ry) in enumerate(BLOCKS):
    for y in range(max(0, by - ry - 1), min(H, by + ry + 2)):
        for x in range(max(0, bx - rx - 1), min(W, bx + rx + 2)):
            nx, ny = (x + 0.5 - bx) / rx, (y + 0.5 - by) / ry
            wob = 1.0 + 0.07 * math.sin(x * 0.9 + k) + 0.05 * math.sin(y * 1.3 - k)
            if nx * nx + ny * ny > wob:
                continue
            light = -0.6 * nx - 0.8 * ny
            if k == 0:
                c = "S" if hsh(x, y, 11) < 0.6 else "D"
            elif ny > 0.5:                                      # the block's south side: its face
                c = "F" if ny < 0.8 else "S"
            elif light > 0.45:
                c = "H"
            elif light > -0.25:
                c = "M"
            else:
                c = "D"
            if hsh(x, y, k) < 0.05:
                c = "D" if c in "HM" else "S"
            g[y][x] = c
            cid[y][x] = k
# where a front block lies over a back one: a dark seam under it, a lit edge on top-left
seam = [row[:] for row in g]
for y in range(H):
    for x in range(W):
        k = cid[y][x]
        if k < 0:
            continue
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            nx2, ny2 = x + dx, y + dy
            if 0 <= nx2 < W and 0 <= ny2 < H and 0 <= cid[ny2][nx2] < k:
                seam[y][x] = "H" if (dx < 0 or dy < 0) else "S"
                break
g = seam
# the mouth: a dark opening carved into the middle block, between the front pair
AX, ATOP, AR = 39.5, 42, 8.5
for y in range(ATOP - 2, H):
    for x in range(int(AX - AR) - 2, int(AX + AR) + 3):
        dx = x + 0.5 - AX
        top = ATOP + AR - math.sqrt(max(0.0, AR * AR - dx * dx)) if abs(dx) <= AR else 999
        lip = ATOP + AR + 2 - math.sqrt(max(0.0, (AR + 2) ** 2 - dx * dx)) if abs(dx) <= AR + 2 else 999
        if y >= top:
            # the passage glows like the portals (critic: a black arch hid the way out): cyan rim,
            # indigo and violet inside, a pink core with a few sparks
            depth = math.hypot(dx / AR, (y - (ATOP + AR + 6)) / 11.0)
            if y <= top + 0.9 or abs(dx) >= AR - 1:
                c = "c"
            elif depth > 0.8:
                c = "I"
            elif depth > 0.45:
                c = "P"
            else:
                c = "Q"
            if c in "PQ" and hsh(x, y, 13) < 0.06:
                c = "c"
            g[y][x] = c
            cid[y][x] = 99
        elif y >= lip and g[y][x] != ".":
            g[y][x] = "L" if dx < 0 else "M"
# the ground line under the mouth: the face meets the ground across the whole bottom
for x in range(int(AX - AR), int(AX + AR) + 1):
    g[H - 1][x] = "I"
# moss on the tops of the back blocks
for x in range(W):
    for y in range(H):
        if g[y][x] in "HMD" and y < 30 and (y == 0 or g[y - 1][x] == ".") and hsh(x, y, 7) < 0.55:
            g[y][x] = "g"
            if y + 1 < H and g[y + 1][x] in "HMD" and hsh(x, y, 9) < 0.5:
                g[y + 1][x] = "G"
# loose stones at the foot, left and right of the face
for bx, by, br in [(3, 60, 3), (76, 61, 3), (29, 62, 2)]:
    for y in range(by - br, min(H, by + br + 1)):
        for x in range(bx - br, bx + br + 1):
            if 0 <= x < W and (x - bx) ** 2 + ((y - by) * 1.4) ** 2 <= br * br:
                g[y][x] = "H" if (x - bx) + (y - by) < -1 else "M" if (x - bx) + (y - by) < 2 else "D"
# outline: near-black around every opaque pixel that touches transparency
out = [row[:] for row in g]
for y in range(H):
    for x in range(W):
        if g[y][x] == ".":
            continue
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            nx, ny = x + dx, y + dy
            if not (0 <= nx < W and 0 <= ny < H) or g[ny][nx] == ".":
                out[y][x] = "K"
                break
g = out
rows = ["".join(r) for r in g]
d = {"id": "cave_mouth", "category": "objects", "size": 16, "outline": "none", "width": W, "height": H,
     "notes": "Cave mouth decor, 80x64 on a 5x3 footprint (A24): rounded rock mound, south cliff face, dark arch over the portal tile (footprint column 2, bottom row), moss on the crown, loose stones at the foot. Generated by tools/art/cave_mouth_art.py.",
     "palette": PAL, "frames": [rows]}
json.dump(d, open("art_src/objects/cave_mouth.sprite.json", "w", encoding="utf-8", newline="\n"), indent=1)
SAND = dict(PAL, H="db_peach", M="db_tan", D="db_orange", F="db_brown", S="db_umber", N="db_plum",
            L="db_peach", G="db_tan", g="db_bronze")
json.dump(dict(d, id="sand_mouth", palette=SAND,
               notes="Sand cave mouth decor (A29): cave_mouth recoloured as red sandstone with sand on the crown. Generated by tools/art/cave_mouth_art.py."),
          open("art_src/objects/sand_mouth.sprite.json", "w", encoding="utf-8", newline="\n"), indent=1)
print("cave_mouth: %dx%d, %d opaque pixels" % (W, H, sum(r.count(".") == 0 for r in rows)))
