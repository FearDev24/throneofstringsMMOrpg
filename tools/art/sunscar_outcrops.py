"""World sweep item 3 (docs/art_review/2026-11-06_varredura.md): the Sunscar's free-standing
outcrops were boxes of grey rock with straight cuts, while the High Mesas next door are rounded
and the Sand Burrows' mound (cave_mouth_art.py) is one drawn heap of sandstone. A first try with
the Mesas' cliff tiles still read as stepped boxes (tiles have square edges), so each outcrop is
now ONE drawn object, like the mound:

  - a heap of rounded sandstone blocks lit from the top-left (back blocks in shadow, a dark seam
    under each front block), a face on its south side, sand on the crown, loose stones at the
    foot, art sized to the outcrop (sand_butte_<n>, 16 px per cell, one cell taller);
  - its footprint an ellipse over the old block (corners freed), blocked by rock_prop cells
    (invisible, the ground drawn under them) so the art and the collision agree.

The Sand Burrows' mound is left alone; the border wall's inner edge loses its one-tile teeth. Nothing walkable is cut off (flood
fill from the spawn); portals, signs and spawn centres stay walkable.

  python tools/art/sunscar_outcrops.py
  godot --headless --path . --script res://tools/sprite_forge.gd -- art_src/objects/sand_butte_*.sprite.json
  godot --headless --path . --script res://tools/resave_maps.gd -- sunscar_wastes
"""
import glob
import json
import math
import os
from collections import deque

TILES = {t["symbol"]: t for t in json.load(open("resources/data/tiles.json", encoding="utf-8"))["tiles"]}
SYM = {t["id"]: t["symbol"] for t in TILES.values()}
PATH = "resources/maps/sunscar_wastes.json"
ROCK, PROP, SAND = "r", SYM["rock_prop"], "s"
# darker than the mound: the heaps stand on pale sand (tan and peach) and must read off it
PAL = {".": "transparent", "K": "outline", "H": "db_tan", "M": "db_orange", "D": "db_brown",
       "F": "db_umber", "S": "db_plum", "g": "db_bronze", "G": "db_peach"}


def hsh(x, y, s=0):
    return (((x * 73856093) ^ (y * 19349663) ^ (s * 83492791)) % 1000) / 1000.0


def walk(c):
    return TILES[c].get("walkable", False)


def butte(wc, hc, seed):
    """A sandstone heap for a footprint of wc x hc cells: art (wc*16) x (hc*16 + 16)."""
    W, H = wc * 16, hc * 16 + 16
    cx, cy, rx, ry = W / 2.0, H / 2.0 + 4, W / 2.0 - 4, H / 2.0 - 6
    blocks = [(cx, cy, rx, ry)]                                    # the mass behind, in shadow
    rows = max(2, round(H / 22.0))
    for r in range(rows):
        by = 6 + (H - 14) * (r + 0.5) / rows
        span = math.sqrt(max(0.0, 1 - ((by - cy) / ry) ** 2)) * rx
        n = max(1, round(2 * span / 24.0))
        for i in range(n):
            bx = cx - span + (2 * span) * (i + 0.5) / n + (hsh(i, r, seed) - 0.5) * 5
            rad = 11 + hsh(r, i, seed + 1) * 4
            blocks.append((bx, by + (hsh(i, r, seed + 2) - 0.5) * 3, rad + 1.5, rad))
    g = [["." for _ in range(W)] for _ in range(H)]
    cid = [[-1] * W for _ in range(H)]
    for k, (bx, by, bxr, byr) in enumerate(blocks):
        for y in range(H):
            for x in range(W):
                nx, ny = (x + 0.5 - bx) / bxr, (y + 0.5 - by) / byr
                wob = 1.0 + 0.07 * math.sin(x * 0.9 + k + seed) + 0.05 * math.sin(y * 1.3 - k)
                if nx * nx + ny * ny > wob:
                    continue
                # inside the heap's outline only (the whole thing stays one rounded mass)
                ex, ey = (x + 0.5 - cx) / (rx + 0.5), (y + 0.5 - cy) / (ry + 0.5)
                if ex * ex + ey * ey > (1.0 if k == 0 else 1.3):   # blocks bulge out of the outline
                    continue
                light = -0.6 * nx - 0.8 * ny
                if k == 0:
                    c = "S" if hsh(x, y, 11) < 0.6 else "D"
                elif ny > 0.5:
                    c = "F" if ny < 0.8 else "S"
                elif light > 0.62:
                    c = "H"
                elif light > -0.05 + 0.3 * (hsh(k, 0, seed) - 0.5):
                    c = "M"
                else:
                    c = "D"
                if hsh(x, y, k + seed) < 0.05:
                    c = "D" if c in "HM" else "S"
                g[y][x] = c
                cid[y][x] = k
    for x in range(W):                                             # the south face: a cliff band
        col = [y for y in range(H) if g[y][x] != "."]
        if not col:
            continue
        bot = max(col)
        for y in range(max(col[0], bot - 10), bot + 1):
            c = "F" if y < bot - 2 else "S"
            if hsh(x // 3, 0, seed + 5) < 0.25 and y > bot - 9:
                c = "S"                                               # vertical cracks in the face
            elif y == bot - 10:
                c = "D"
            g[y][x] = c
            cid[y][x] = 999
    seam = [row[:] for row in g]
    for y in range(H):
        for x in range(W):
            k = cid[y][x]
            if k <= 0 or k == 999:
                continue
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                x2, y2 = x + dx, y + dy
                if 0 <= x2 < W and 0 <= y2 < H and 0 <= cid[y2][x2] < k:
                    seam[y][x] = "H" if (dx < 0 or dy < 0) else "S"
                    break
    g = seam
    for x in range(W):                                             # sand on the crown
        for y in range(H):
            if g[y][x] in "HMD" and (y == 0 or g[y - 1][x] == ".") and hsh(x, y, seed + 7) < 0.55:
                g[y][x] = "G"
                if y + 1 < H and g[y + 1][x] in "HMD" and hsh(x, y, seed + 9) < 0.5:
                    g[y + 1][x] = "g"
                break
    for i in range(2 + wc // 3):                                   # loose stones at the foot
        bx = 3 + hsh(i, 1, seed) * (W - 6)
        by = H - 2 - hsh(i, 2, seed) * 2
        br = 1.6 + hsh(i, 3, seed) * 1.2
        for y in range(int(by - br), min(H, int(by + br) + 1)):
            for x in range(int(bx - br), int(bx + br) + 1):
                if 0 <= x < W and g[y][x] == "." and (x - bx) ** 2 + ((y - by) * 1.4) ** 2 <= br * br:
                    g[y][x] = "H" if (x - bx) + (y - by) < -1 else "M" if (x - bx) + (y - by) < 1.5 else "D"
    out = [row[:] for row in g]
    for y in range(H):
        for x in range(W):
            if g[y][x] == ".":
                continue
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                x2, y2 = x + dx, y + dy
                if not (0 <= x2 < W and 0 <= y2 < H) or g[y2][x2] == ".":
                    out[y][x] = "K"
                    break
    return W, H, ["".join(r) for r in out]


d = json.load(open(PATH, encoding="utf-8"))
g = [list(r) for r in d["rows"]]
GH, GW = len(g), len(g[0])
fixed = {tuple(t["pos"]) for t in d["teleports"]} | {tuple(o["pos"]) for o in d["objects"]} \
    | {tuple(s["center"]) for s in d["spawns"]} | {tuple(d["spawn_point"])}
mound = set()
for dec in d.get("decor", []):
    if dec["sprite"] == "sand_mouth":
        for y in range(dec["y"] - 1, dec["y"] + dec["h"] + 1):
            for x in range(dec["x"] - 1, dec["x"] + dec["w"] + 1):
                mound.add((x, y))


def reach(grid, start):
    seen = {start}
    q = deque([start])
    while q:
        x, y = q.popleft()
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            n = (x + dx, y + dy)
            if n not in seen and 0 <= n[0] < GW and 0 <= n[1] < GH and walk(grid[n[1]][n[0]]):
                seen.add(n)
                q.append(n)
    return seen


before = reach(g, tuple(d["spawn_point"]))
seen, comps = set(), []
for y in range(GH):
    for x in range(GW):
        if g[y][x] == ROCK and (x, y) not in seen:
            st, c = [(x, y)], []
            seen.add((x, y))
            while st:
                a, b = st.pop()
                c.append((a, b))
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    n = (a + dx, b + dy)
                    if 0 <= n[0] < GW and 0 <= n[1] < GH and n not in seen and g[n[1]][n[0]] == ROCK:
                        seen.add(n)
                        st.append(n)
            comps.append(c)

for f in glob.glob("art_src/objects/sand_butte_*.sprite.json"):
    os.remove(f)
decor = [o for o in d.get("decor", []) if not str(o["sprite"]).startswith("sand_butte_")]
made = 0
for c in sorted(comps, key=lambda c: (min(p[1] for p in c), min(p[0] for p in c))):
    if any(x < 2 or y < 2 or x >= GW - 2 or y >= GH - 2 for x, y in c) or any(p in mound for p in c):
        continue
    xs, ys = [p[0] for p in c], [p[1] for p in c]
    x0, y0, wc, hc = min(xs), min(ys), max(xs) - min(xs) + 1, max(ys) - min(ys) + 1
    for p in c:
        g[p[1]][p[0]] = SAND
    for y in range(y0, y0 + hc):                     # the heap's footprint: an ellipse in the box
        for x in range(x0, x0 + wc):
            ex, ey = (x + 0.5 - x0 - wc / 2.0) / (wc / 2.0), (y + 0.5 - y0 - hc / 2.0) / (hc / 2.0)
            if ex * ex + ey * ey <= 1.05 and (x, y) not in fixed:
                g[y][x] = PROP
    W, H, rows = butte(wc, hc, made * 7 + 3)
    sid = "sand_butte_%d" % made
    json.dump({"id": sid, "category": "objects", "size": 16, "outline": "none", "width": W, "height": H,
               "notes": "Sandstone butte in the Sunscar Wastes (sweep 2026-11-06), %dx%d cells: a heap of rounded "
                        "blocks lit top-left, a south face, sand on the crown, loose stones at the foot. "
                        "(tools/art/sunscar_outcrops.py)" % (wc, hc),
               "palette": PAL, "frames": [rows]},
              open("art_src/objects/%s.sprite.json" % sid, "w", encoding="utf-8", newline="\n"), indent=1)
    decor.append({"sprite": sid, "x": x0, "y": y0, "w": wc, "h": hc})
    made += 1
# the border wall's inner edge was a row of one-tile teeth (crenellations): it now juts in and
# out in runs of a few tiles (smooth noise), only between rock and sand, never on a portal
def edge_noise(i, s):
    f = i / 4.0
    i0 = int(f)
    t = f - i0
    t = t * t * (3 - 2 * t)
    return hsh(i0, 0, s) * (1 - t) + hsh(i0 + 1, 0, s) * t


for line, cells in ((0, [(x, 2) for x in range(2, GW - 2)]), (1, [(x, GH - 3) for x in range(2, GW - 2)]),
                    (2, [(2, y) for y in range(3, GH - 3)]), (3, [(GW - 3, y) for y in range(3, GH - 3)])):
    for i, (x, y) in enumerate(cells):
        if g[y][x] not in (ROCK, SAND) or (x, y) in fixed:
            continue
        g[y][x] = ROCK if edge_noise(i, 40 + line) > 0.5 else SAND
after = reach(g, tuple(d["spawn_point"]))
lost = [p for p in before if walk(g[p[1]][p[0]]) and p not in after]
assert not lost, ("cut off", lost)
for p in fixed:
    assert walk(g[p[1]][p[0]]), ("fixed cell blocked", p)
d["rows"] = ["".join(r) for r in g]
d["decor"] = decor
json.dump(d, open(PATH, "w", encoding="utf-8", newline="\n"), ensure_ascii=False, indent="\t")
print("sunscar_wastes: %d outcrops became sandstone buttes; walkable %d -> %d" % (made, len(before), len(after)))
