"""Backpack icons (D-074): the Leather Backpack sold by Brom (15 slots) and the Woven Pack of
the Hunters' Lodge (30 slots, bought with lodge points).

Drawn with depth: the flap and the top are lit from the top-left, the body darkens towards
the bottom-right, a strap and a buckle stand out of the front, and the bottom edge is the
darkest band (the pack sits on its base). The Woven Pack is cloth in the lodge's green with
gold thread stitched across it and a pale thread knot as its clasp.

    PYTHONUTF8=1 python tools/art/backpack_art.py
Writes art_src/items/<id>.sprite.json; export with tools/sprite_forge.gd.
"""
import json

LEATHER = [
    "................",
    "......HHHH......",
    ".....H....H.....",
    "....LLLLLLLL....",
    "...LTTTTTTTTM...",
    "...LTTTTTTTTM...",
    "...MMMMBBMMMM...",
    "...LTTTbBTTTM...",
    "..LLTTTTTTTTMM..",
    "..LTTTTSSTTTTM..",
    "..LTTTTSSTTTTM..",
    "..LTTTTSSTTTMM..",
    "..MTTTTSSTTMMM..",
    "..MMMMMSSMMMMD..",
    "...DDDDDDDDDD...",
    "................",
]
LEATHER_PAL = {".": "transparent", "H": "brown_lo", "L": "wood_hi", "T": "wood", "M": "wood_lo",
               "D": "brown_lo", "B": "gold", "b": "gold_lo", "S": "brown"}

WOVEN = [
    "................",
    "......HHHH......",
    ".....H....H.....",
    "....LLLLLLLL....",
    "...LTyTTyTTyM...",
    "...LTTTTTTTTM...",
    "...MMMMKKMMMM...",
    "...LTTTkKTTTM...",
    "..LLTyTTTTyTMM..",
    "..LTTTTTTTTTTM..",
    "..LyyyyyyyyyyM..",
    "..LTTTTTTTTTMM..",
    "..MTyTTTTTyMMM..",
    "..MMMMMMMMMMMD..",
    "...DDDDDDDDDD...",
    "................",
]
WOVEN_PAL = {".": "transparent", "H": "moss_lo", "L": "moss_hi", "T": "moss", "M": "moss_lo",
             "D": "db_darkolive", "y": "gold_hi", "K": "bone_hi", "k": "bone"}


def write(id_, rows, pal, note):
    assert len(rows) == 16 and all(len(r) == 16 for r in rows), id_
    d = {"id": id_, "category": "items", "size": 16, "outline": "auto", "notes": note,
         "palette": pal, "frames": [rows]}
    json.dump(d, open("art_src/items/%s.sprite.json" % id_, "w", encoding="utf-8"), indent=2)


write("leather_backpack", LEATHER, LEATHER_PAL, "Leather Backpack (tools/art/backpack_art.py).")
write("woven_backpack", WOVEN, WOVEN_PAL, "Woven Pack of the Hunters' Lodge (tools/art/backpack_art.py).")
print("ok")
