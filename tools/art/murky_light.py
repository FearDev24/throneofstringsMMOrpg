"""World sweep item 11 (docs/art_review/2026-11-06_varredura.md): the Sunken Galleries and the
Drowned Crypts were so dark the floor, the water and the monsters blurred together. The ambient is
raised (still a dungeon, still murky green) and the swamp lanterns hang closer and shine further.

  python tools/art/murky_light.py
  godot --headless --path . --script res://tools/resave_maps.gd -- sunken_galleries drowned_crypts
"""
import json

PLANS = {
    "sunken_galleries": [0.72, 0.78, 0.76],
    "drowned_crypts": [0.66, 0.72, 0.72],
}
for mid, amb in PLANS.items():
    path = "resources/maps/%s.json" % mid
    d = json.load(open(path, encoding="utf-8"))
    d["ambient"] = amb
    d["torch"] = {"sprite": "swamp_lantern", "color": [0.5, 0.95, 0.88], "energy": 0.8, "radius": 3.8, "spacing": 5}
    json.dump(d, open(path, "w", encoding="utf-8", newline="\n"), ensure_ascii=False, indent="\t")
    print(mid, amb)
