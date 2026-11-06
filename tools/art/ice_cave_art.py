"""The Rimefall's cold cave (art round A28, 2026-10-28; critic: the grotto used the Mossy Cave's
brown rock). The cave wall and floor recoloured cold - the same drawing, so the two read as one
family - and icicles hanging off the wall's front.

  ice_cave_wall (+ _face)  navy and indigo rock, the front lit steel, icicles of db_ice
  ice_cave_floor           cold grey stone, indigo cracks

and the same for the sand caves under the Sunscar (A29, the Sand Burrows):
  sand_cave_wall (+ _face) dark sandstone, plum in the cracks, the front lit brown
  sand_cave_floor          packed umber earth, plum cracks (sand drifts lie on it)

  python tools/art/ice_cave_art.py
  godot --headless --path . --script res://tools/sprite_forge.gd -- art_src/tiles/ice_cave_*.sprite.json art_src/tiles/sand_cave_*.sprite.json
"""
import glob
import json
import os

COLD = {"db_stone": "db_navy", "db_charcoal": "db_indigo", "db_night": "db_night", "db_slate": "db_steel",
        "db_plum": "db_indigo", "db_mauve": "db_steel"}
FLOOR = {"db_stone": "db_slate", "db_charcoal": "db_indigo", "db_slate": "db_mauve", "db_mauve": "db_steel"}
# A29 (contrast rule 1): the floor kept dark, so the pale sandcoils and the dark scorchbacks both stand out
# sweep 2026-11-06: the walls were the floor's red and the burrows read as one red stain; now cold
# plum and night rock over the warm sand floor (darker too: about 35 L against the floor's 71)
SAND = {"db_stone": "db_plum", "db_charcoal": "db_night", "db_night": "db_night", "db_slate": "db_charcoal",
        "db_mauve": "db_umber"}
SAND_FLOOR = {"db_stone": "db_umber", "db_charcoal": "db_plum", "db_slate": "db_brown", "db_mauve": "db_bronze"}


def hsh(x, y, s=0):
    return (((x * 73856093) ^ (y * 19349663) ^ (s * 83492791)) % 1000) / 1000.0


def recolour(src, dst, table, icicles=False, what="Cold cave (A28)"):
    d = json.load(open(src, encoding="utf-8"))
    d["id"] = os.path.basename(dst).replace(".sprite.json", "")
    d["palette"] = {k: table.get(v, v) for k, v in d["palette"].items()}
    d["notes"] = what + ": %s recoloured by tools/art/ice_cave_art.py." % os.path.basename(src).replace(".sprite.json", "")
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
for f in sorted(glob.glob("art_src/tiles/cave_wall*.sprite.json")):
    recolour(f, f.replace("cave_wall", "sand_cave_wall"), SAND, what="Sand cave (A29)")
for f in sorted(glob.glob("art_src/tiles/cave_floor*.sprite.json")):
    recolour(f, f.replace("cave_floor", "sand_cave_floor"), SAND_FLOOR, what="Sand cave (A29)")
print("ice and sand cave tiles written")
