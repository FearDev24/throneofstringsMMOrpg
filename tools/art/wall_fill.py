"""World sweep item 8 (docs/art_review/2026-11-06_varredura.md): a built wall is a lining, not a
mass. In the Ashen Dungeon and the Hollowmere Sewers every wall cell was purple brick, and the
brick's top became the colour of the whole map. Like the Old Galleries (A26), brick stays only
where it touches the floor (the lining, `depth` cells); deeper in, the rock it was cut from.
Both are walls, so nothing walkable changes.

  python tools/art/wall_fill.py
"""
import json

TILES = {t["symbol"]: t for t in json.load(open("resources/data/tiles.json", encoding="utf-8"))["tiles"]}
SYM = {t["id"]: t["symbol"] for t in TILES.values()}
# map -> (brick wall, the rock behind it, lining depth)
PLANS = {"ashen_dungeon": ("dungeon_wall", "cave_wall", 1), "hollowmere_sewers": ("dungeon_wall", "cave_wall", 1)}

for mid, (brick, rock, depth) in PLANS.items():
    path = "resources/maps/%s.json" % mid
    d = json.load(open(path, encoding="utf-8"))
    g = [list(r) for r in d["rows"]]
    H, W = len(g), len(g[0])
    b, r = SYM[brick], SYM[rock]
    out = [row[:] for row in g]
    n = 0
    for y in range(H):
        for x in range(W):
            if g[y][x] != b:
                continue
            near = any(0 <= x + dx < W and 0 <= y + dy < H and TILES.get(g[y + dy][x + dx], {}).get("walkable")
                       for dx in range(-depth, depth + 1) for dy in range(-depth, depth + 1))
            if not near:
                out[y][x] = r
                n += 1
    d["rows"] = ["".join(row) for row in out]
    json.dump(d, open(path, "w", encoding="utf-8", newline="\n"), ensure_ascii=False, indent="\t")
    print("%s: %d brick cells behind the lining became rock" % (mid, n))
