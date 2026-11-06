"""Contrast fixes from the world sweep (docs/art_review/2026-11-06_varredura.md, item 1): the
creatures and the NPC that melted into the floor they really stand on (the 15 L rule). Each fix
sets palette letters of the sprite's source (art_src) to the tone that stands off every floor of
its habitat; the drawing is untouched. Idempotent.

  Split Ridge     the orcs' camp sat on the dirt trail and the straw meadow, both right in the
                  orcs' brightness: the meadow becomes a darker dry heath, and the mountain has
                  its own darker trail (ridge_path), so the orcs keep their look everywhere else
  fenwarden       his olive coat was the tone of the boardwalk: a brighter moss coat
  rootbound       its brown bark was the mud's tone: pale dead bark (it walks on five floors)
  loomstalker     the grey spider was the ruins' floor: pale silk-grey and pink
  scorchback      between the desert dirt and the burrows' dark floor: a darker hide
  hollow_wraith   its floors run from 86 to 125 L: a shroud of shadow below them all, the eyes glowing

  python tools/art/contrast_fixes.py
  godot --headless --path . --script res://tools/sprite_forge.gd -- <the files it lists>
"""
import json

FIXES = {
    "tiles/alpine": {"Y": "db_olive", "o": "db_darkolive", "n": "db_bronze"},
    "tiles/alpine_v1": {"Y": "db_olive", "o": "db_darkolive", "n": "db_bronze"},
    "tiles/alpine_v2": {"Y": "db_olive", "o": "db_darkolive", "n": "db_bronze"},
    "npcs/fenwarden": {"G": "db_moss", "D": "db_olive"},
    "monsters/rootbound_shambler": {"b": "db_bronze", "u": "db_brown", "t": "db_tan", "g": "db_moss"},   # pale dead bark: off mud, marsh, shallows, leaves, blight
    "monsters/loomstalker": {"a": "db_slate", "h": "db_pink"},
    "monsters/scorchback": {"T": "db_umber", "B": "db_brown", "Y": "db_bronze"},
    "monsters/hollow_wraith": {"p": "db_plum", "P": "db_night", "N": "db_black"},   # a shroud of shadow, its eyes glowing: below every floor it haunts (86-125)
}

written = []
for key, pal in FIXES.items():
    path = "art_src/%s.sprite.json" % key
    d = json.load(open(path, encoding="utf-8"))
    for k, v in pal.items():
        assert k in d["palette"], (key, k)
        d["palette"][k] = v
    with open(path, "w", encoding="utf-8", newline="\n") as fh:
        json.dump(d, fh, indent=2)
        fh.write("\n")
    written.append(path)

# the mountain's own trail: the dirt path's drawing in darker earth (Split Ridge)
d = json.load(open("art_src/tiles/dirt.sprite.json", encoding="utf-8"))
d["id"] = "ridge_path"
d["palette"] = dict(d["palette"], b="db_umber", t="db_brown", u="db_charcoal")
d["notes"] = "Ridge path (sweep 2026-11-06): the dirt trail in darker earth, so the orcs on it stand out. (tools/art/contrast_fixes.py)"
with open("art_src/tiles/ridge_path.sprite.json", "w", encoding="utf-8", newline="\n") as fh:
    json.dump(d, fh, indent=2)
    fh.write("\n")
written.append("art_src/tiles/ridge_path.sprite.json")
print(" ".join(written))
