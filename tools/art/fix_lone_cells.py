"""World sweep item 10 (docs/art_review/2026-11-06_varredura.md): a one-cell patch of ground
whose four neighbours all have a higher border priority is eaten by their borders and shows as a
cross (the lava had it before D-121). Each such cell becomes the ground most of its neighbours
are, only when both are equally walkable (no collision changes); the rest is listed.

  python tools/art/fix_lone_cells.py            # every map, writes the fixed ones
  python tools/art/fix_lone_cells.py --check    # only lists (exit 1 if any)
"""
import glob
import json
import sys
from collections import Counter

TILES = {t["symbol"]: t for t in json.load(open("resources/data/tiles.json", encoding="utf-8"))["tiles"]}
check = "--check" in sys.argv
left = 0
for f in sorted(glob.glob("resources/maps/*.json")):
    d = json.load(open(f, encoding="utf-8"))
    g = [list(r) for r in d["rows"]]
    H, W = len(g), len(g[0])
    fixed, kept = 0, []
    for y in range(1, H - 1):
        for x in range(1, W - 1):
            t = TILES.get(g[y][x])
            if not t or "border" not in t or t.get("decor"):
                continue
            ns = [g[y + dy][x + dx] for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))]
            nts = [TILES.get(c) for c in ns]
            if not all(n and n["id"] != t["id"] and n.get("border", 0) > t["border"] for n in nts):
                continue
            pick = Counter(ns).most_common(1)[0][0]
            if TILES[pick]["walkable"] == t["walkable"] and not check:
                g[y][x] = pick
                fixed += 1
            else:
                kept.append((x, y, t["id"]))
    if fixed:
        d["rows"] = ["".join(r) for r in g]
        json.dump(d, open(f, "w", encoding="utf-8", newline="\n"), ensure_ascii=False, indent="\t")
    if fixed or kept:
        print("%-24s fixed %2d  left %s" % (d["id"], fixed, kept))
    left += len(kept)
print("left:", left)
sys.exit(1 if (check and left) else 0)
