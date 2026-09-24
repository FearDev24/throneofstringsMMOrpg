"""Light sources: the wall torch used by the cave/dungeon light pass (3 flame frames).
Writes art_src/objects/wall_torch.sprite.json; export with tools/sprite_forge.gd.
DawnBringer-32; the flame is brightest at its core, like the spell effects.

    PYTHONUTF8=1 python tools/art/light_art.py
"""
import json

PAL = {".": "transparent", "k": "db_black", "g": "db_steel", "s": "db_slate",
       "u": "db_umber", "h": "db_brown", "r": "db_crimson", "o": "db_orange",
       "y": "db_yellow", "p": "db_peach"}

# Flame rows (top -> bottom, 6 rows above the handle); each frame leans a little.
FLAMES = [
    ["......r.........",
     ".....roy........",
     ".....oyyr.......",
     "....royypo......",
     "....oyppyo......",
     ".....oyyo......."],
    [".......r........",
     "......oyr.......",
     ".....ryyo.......",
     ".....oyppo......",
     "....royppyr.....",
     ".....oyyo......."],
    [".....r..........",
     ".....ory........",
     "....royyo.......",
     "....oyppyr......",
     "....oyppyo......",
     ".....oyyo......."],
]
# Handle and wall bracket (same in every frame)
BASE = ["......rhhr......",
        "......huuh......",
        "......huuh......",
        "....sgguugs.....",
        "....kssuusk.....",
        "......huuh......",
        "......kuuk......",
        ".......kk.......",
        "................",
        "................"]


def frame(i):
    rows = FLAMES[i] + BASE
    assert len(rows) == 16 and all(len(r) == 16 for r in rows), i
    return rows


sprite = {"id": "wall_torch", "category": "objects", "size": 16, "outline": "none",
          "notes": "Wall torch (iron bracket, wooden handle, 3 flame frames). Hung on wall fronts in dark areas; carries a PointLight2D (world_view light pass).",
          "palette": PAL, "frames": [frame(i) for i in range(3)]}
json.dump(sprite, open("art_src/objects/wall_torch.sprite.json", "w", encoding="utf-8"), indent=2)
print("wrote wall_torch")
