"""D-122 review: every terrace edge of every mountain map must be one of two things, or the
client draws a wrong edge (light or dark lines with no rock under them):

  a drop   rock (cliff, front, ledge, rim) on the higher side, open ground on the lower side;
  a ramp   open ground on both sides (the trail: the darkness fades, no line is drawn).

It reports cells that break this: rock lying LOWER than the open ground beside it (its shadow
and rim would be drawn the wrong way round), and decor (trees, boulders) standing on a level
change (fine for the client now, but listed). Exits 1 when a real error is found.

  python tools/art/check_mountain_edges.py
"""
import glob
import json
import os
import sys

T = {t["symbol"]: t for t in json.load(open("resources/data/tiles.json", encoding="utf-8"))["tiles"]}


def is_rock(c):
    t = T.get(c, {})
    i = t.get("id", "")
    return bool(t.get("autoface")) or i.endswith("_drop") or i.endswith("ledge") or i.startswith("mesa_rim")


errors = 0
for f in sorted(glob.glob("resources/maps/*.json")):
    d = json.load(open(f, encoding="utf-8"))
    hs = d.get("heights")
    if not hs:
        continue
    R, W, H = d["rows"], d["width"], d["height"]
    bad, ramps, decor = [], 0, 0
    for y in range(H):
        for x in range(W):
            for dx, dy in ((1, 0), (0, 1), (-1, 0), (0, -1)):
                nx, ny = x + dx, y + dy
                if not (0 <= nx < W and 0 <= ny < H) or hs[y][x] == hs[ny][nx]:
                    continue
                a, b = R[y][x], R[ny][nx]
                ra, rb = is_rock(a), is_rock(b)
                if ra and not rb and hs[y][x] < hs[ny][nx] and T.get(b, {}).get("walkable"):
                    bad.append((x, y))                 # rock below the open ground next to it
                elif not ra and not rb:
                    if T.get(a, {}).get("walkable") and T.get(b, {}).get("walkable"):
                        ramps += 1
                    else:
                        decor += 1
    name = os.path.basename(f)
    print("%-20s ramps %3d  decor on a level change %3d  rock lower than its ground %3d %s"
          % (name, ramps // 2, decor // 2, len(bad), bad[:8] if bad else ""))
    errors += len(bad)
print("errors:", errors)
sys.exit(1 if errors else 0)
