"""The Rimefall's cold cave (art round A28, 2026-10-28; critic: the grotto used the Mossy Cave's
brown rock). The cave wall and floor recoloured cold - the same drawing, so the two read as one
family - and icicles hanging off the wall's front.

  ice_cave_wall (+ _face)  navy and indigo rock, the front lit steel, icicles of db_ice
  ice_cave_floor           cold grey stone, indigo cracks

  python tools/art/ice_cave_art.py
  godot --headless --path . --script res://tools/sprite_forge.gd -- art_src/tiles/ice_cave_*.sprite.json
"""
import glob
import json
import os

COLD = {"db_stone": "db_navy", "db_charcoal": "db_indigo", "db_night": "db_night", "db_slate": "db_steel",
        "db_plum": "db_indigo", "db_mauve": "db_steel"}
FLOOR = {"db_stone": "db_slate", "db_charcoal": "db_indigo", "db_slate": "db_mauve", "db_mauve": "db_steel"}


def hsh(x, y, s=0):
    return (((x * 73856093) ^ (y * 19349663) ^ (s * 83492791)) % 1000) / 1000.0


def recolour(src, dst, table, icicles=False):
    d = json.load(open(src, encoding="utf-8"))
    d["id"] = os.path.basename(dst).replace(".sprite.json", "")
    d["palette"] = {k: table.get(v, v) for k, v in d["palette"].items()}
    d["notes"] = "Cold cave (A28): %s recoloured by tools/art/ice_cave_art.py." % os.path.basename(src).replace(".sprite.json", "")
    if icicles:                                         # hanging from the top of the wall's front
        d["palette"]["I"] = "db_ice"
        d["palette"]["W"] = "db_white"
        seed = len(d["id"])
        frame = [list(r) for r in d["frames"][0]]
        for x in range(1, 15):
            if hsh(x, 0, seed) < 0.35:
                n = 2 + int(hsh(x, 1, seed) * 4)
                for y in range(n):
                    frame[y][x] = "W" if y == 0 else "I"
        d["frames"][0] = ["".join(r) for r in frame]
    json.dump(d, open(dst, "w", encoding="utf-8", newline="\n"), indent=2)


for f in sorted(glob.glob("art_src/tiles/cave_wall*.sprite.json")):
    recolour(f, f.replace("cave_wall", "ice_cave_wall"), COLD, icicles="_face" in f)
for f in sorted(glob.glob("art_src/tiles/cave_floor*.sprite.json")):
    recolour(f, f.replace("cave_floor", "ice_cave_floor"), FLOOR)
print("ice cave tiles written")
