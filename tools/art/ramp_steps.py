"""Mountain ramps read as ramps (owner's screenshot, 2026-11-06: the Ashfall's crater trail ran
flat through the basalt cliff, the fronts on either side cut off square at different heights, so
the climb looked like a gap in a wall). The High Mesas already cut steps where their trail climbs
a cliff (mesa_steps, A29); the other three mountains get the same:

  cinder_steps  Ashfall Peaks   steps cut in the cinders and basalt
  ridge_steps   Split Ridge     steps cut in the dark earth of the ridge path
  frost_steps   Wyrm Spine      steps worn into the dirt trail
  mesa_steps    High Mesas      redrawn the same way (full-width stripes read as a wall)

Where the trail passes between rock (a cliff, its front, a ledge on its left or right) within 3
rows of a change of terrace height, that row's whole run of trail becomes steps, spread up and
down through the cut while rock still flanks it. Steps are walkable like the trail: no collision
changes.

  python tools/art/ramp_steps.py
  godot --headless --path . --script res://tools/sprite_forge.gd -- art_src/tiles/cinder_steps.sprite.json art_src/tiles/ridge_steps.sprite.json art_src/tiles/frost_steps.sprite.json art_src/tiles/mesa_steps.sprite.json
  godot --headless --path . --script res://tools/resave_maps.gd -- ashfall_peaks split_ridge wyrm_spine
"""
import json

N = 16
TILES = {t["symbol"]: t for t in json.load(open("resources/data/tiles.json", encoding="utf-8"))["tiles"]}
SYM = {t["id"]: t["symbol"] for t in TILES.values()}
# map -> (trail, steps tile, the trail's sprite, lit lip, shadow under it)
PLANS = {
    "ashfall_peaks": ("cinder_path", "cinder_steps", "cinder_path", "db_brown", "db_night"),
    "split_ridge": ("ridge_path", "ridge_steps", "ridge_path", "db_brown", "db_charcoal"),
    "wyrm_spine": ("dirt", "frost_steps", "dirt", "db_peach", "db_umber"),
}
# the Mesas' own steps (A29) get the same drawing: their full-width stripes read as a wall too
EXTRA = [("mesa_steps", "mesa_path", "db_peach", "db_brown")]


def hsh(x, y, s=0):
    return (((x * 73856093) ^ (y * 19349663) ^ (s * 83492791)) % 1000) / 1000.0


def steps_art(sid, trail, lit, dark):
    """The trail's own ground with worn step edges on it (owner, 2026-11-06: full-width stripes
    of tread and riser read as a wall or a fence, not as ground you walk up): twice a tile a
    broken lit lip with a thin shadow under it, a shade apart from the trail, so it stays a path."""
    src = json.load(open("art_src/tiles/%s.sprite.json" % trail, encoding="utf-8"))
    g = [list(r) for r in src["frames"][0]]
    seed = len(sid)
    for y0 in (4, 11):
        for x in range(N):
            if hsh(x // 2, y0, seed) < 0.42:
                continue                                               # the edge is worn away here
            g[y0][x] = "L"
            if y0 + 1 < N and hsh(x, y0 + 1, seed) < 0.75:
                g[y0 + 1][x] = "S"
    pal = dict(src["palette"], L=lit, S=dark)
    pal.pop(".", None)
    with open("art_src/tiles/%s.sprite.json" % sid, "w", encoding="utf-8", newline="\n") as fh:
        json.dump({"id": sid, "category": "tiles", "size": 16, "outline": "none",
                   "notes": "Steps worn into the %s where the trail climbs a cliff: the trail's ground with broken "
                            "step edges (sweep 2026-11-06). (tools/art/ramp_steps.py)" % trail,
                   "palette": pal, "frames": [["".join(r) for r in g]]}, fh, indent=2)
        fh.write("\n")


for sid, trail, lit, dark in EXTRA:
    steps_art(sid, trail, lit, dark)


def rockish(t):
    return bool(t.get("autoface")) or t["id"].endswith("_drop") or t["id"].endswith("ledge") \
        or t["id"].startswith("mesa_rim")


for mid, (trail, sid, art, lit, dark) in PLANS.items():
    steps_art(sid, art, lit, dark)
    path = "resources/maps/%s.json" % mid
    d = json.load(open(path, encoding="utf-8"))
    g = [list(r) for r in d["rows"]]
    hs = d["heights"]
    H, W = len(g), len(g[0])
    P, S = SYM[trail], SYM[sid]

    def is_trail(x, y):
        return 0 <= x < W and 0 <= y < H and g[y][x] in (P, S)

    def run(x, y):
        a = b = x
        while is_trail(a - 1, y):
            a -= 1
        while is_trail(b + 1, y):
            b += 1
        return a, b

    def flanked(a, b, y):
        return rockish(TILES[g[y][a - 1]]) or rockish(TILES[g[y][b + 1]])

    seeds = []
    for y in range(2, H - 2):
        for x in range(1, W - 1):
            if g[y][x] != P or not (rockish(TILES[g[y][x - 1]]) or rockish(TILES[g[y][x + 1]])):
                continue
            levels = {hs[yy][x] for yy in range(max(1, y - 3), min(H - 1, y + 4)) if TILES[g[yy][x]]["walkable"]}
            if len(levels) > 1:
                seeds.append((x, y))
    cut = set()
    for x, y in seeds:
        for dy in (1, -1):
            yy = y if dy == 1 else y - 1
            for k in range(4):
                if not is_trail(x, yy):
                    break
                a, b = run(x, yy)
                if b - a > 4 or not flanked(a, b, yy):
                    break                                              # out of the cut (or a wide trail)
                cut |= {(xx, yy) for xx in range(a, b + 1)}
                yy += dy
    for x, y in cut:
        g[y][x] = S
    d["rows"] = ["".join(r) for r in g]
    json.dump(d, open(path, "w", encoding="utf-8", newline="\n"), ensure_ascii=False, indent="\t")
    print("%s: %d trail cells became %s" % (mid, len(cut), sid))
