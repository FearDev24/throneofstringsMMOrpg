"""Spell icons for the rune spells and the conjure spells (polish backlog #13).

- rune_<x> (throwing a rune): the icon is the rune tablet itself (art_src/items/rune_<x>).
- conjure_<x> (making the rune): the same tablet with a small gold four-point sparkle on the
  upper-right corner, ringed in a dark tone where it crosses the tablet so it stays readable.
Reads the item sprites, writes art_src/skills/<spell>.sprite.json; export with
tools/sprite_forge.gd.
    PYTHONUTF8=1 python tools/art/rune_skill_art.py
"""
import json
import os

SPELLS = json.load(open("resources/data/spells.json", encoding="utf-8"))["spells"]
ITEMS = {i["id"]: i for i in json.load(open("resources/data/items.json", encoding="utf-8"))["items"]}
RUNE_OF = {i["rune"]: iid for iid, i in ITEMS.items() if i.get("rune")}

# sparkle centred on (13, 2): a plus of 5 px with a white heart
SPARK = {(13, 0): "*", (13, 1): "*", (11, 2): "*", (12, 2): "*", (13, 2): "o", (14, 2): "*", (15, 2): "*",
         (13, 3): "*", (13, 4): "*"}


def sparkle(rows):
    g = [list(r) for r in rows]
    for (x, y), k in SPARK.items():
        g[y][x] = k
    # dark ring where the sparkle meets the tablet (depth: it sits on top)
    for (x, y) in SPARK:
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (-1, 1), (1, -1), (-1, -1)):
            nx, ny = x + dx, y + dy
            if 0 <= nx < 16 and 0 <= ny < 16 and (nx, ny) not in SPARK and g[ny][nx] != ".":
                g[ny][nx] = "K"
    return ["".join(r) for r in g]


def main():
    n = 0
    for s in SPELLS:
        sid = s["id"]
        if os.path.exists("assets/skills/%s.png" % sid):
            continue
        conj = (s.get("conjure") or {}).get("item")
        src = RUNE_OF.get(sid) or conj
        if not src:
            continue
        item = json.load(open("art_src/items/%s.sprite.json" % src, encoding="utf-8"))
        rows = item["frames"][0]
        pal = dict(item["palette"])
        note = "Throw the %s (icon = the rune)." % ITEMS[src]["name"]
        if conj:
            rows = sparkle(rows)
            pal.update({"*": "db_yellow", "o": "db_white", "K": "db_night"})
            note = "Conjure a %s: the rune with a gold sparkle." % ITEMS[src]["name"]
        used = set("".join(rows)) - {"."}
        json.dump({"id": sid, "category": "skills", "size": 16, "outline": "auto",
                   "notes": note + " (tools/art/rune_skill_art.py)",
                   "palette": {".": "transparent", **{k: v for k, v in pal.items() if k in used}},
                   "frames": [rows]}, open("art_src/skills/%s.sprite.json" % sid, "w", encoding="utf-8"), indent=2)
        n += 1
    print("wrote %d spell icons" % n)


if __name__ == "__main__":
    main()
