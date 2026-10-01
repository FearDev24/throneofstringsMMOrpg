"""Hunters' Lodge art (D-058): the Huntmaster NPC.

Same sheet rules as the other NPCs (tools/art/quest_art.py): 16x16 facing right, chibi head,
signature item upright on the right, 3 frames [IDLE][WALK_A][WALK_B] where only the feet
move, DawnBringer-32 colours, auto outline. Lit from the top-left: light left edge of the
hood and coat, dark right edge.
    PYTHONUTF8=1 python tools/art/hunt_art.py
"""
import json, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from quest_art import npc  # noqa: E402

HUNTMASTER = ("Huntmaster Corra: a grey wolf-pelt hood with ears, short dark beard, tan leather "
              "coat with a dark belt, a hunting spear with a bone tip held upright on the right.", "u", {
    "f": "db_steel", "F": "db_slate", "d": "db_charcoal", "s": "skin_hi", "S": "skin", "T": "skin_lo",
    "e": "eye", "h": "db_umber", "c": "db_tan", "C": "db_brown", "b": "db_night", "A": "db_white",
    "B": "db_peach", "k": "db_brown", "u": "db_umber"}, [
    "................",
    "...fF...fF...A..",
    "...fFFFFFF..ABA.",
    "..fFFFFFFFd..B..",
    "..fFdddddFd..k..",
    "..fdsesseSd..k..",
    "..fdsssTsSd..k..",
    "..dhhhTThhd..k..",
    "..dchhhhhCd.Sk..",
    "...cCbbbC...Tk..",
    "..cCcCCcCC...k..",
    "..cCcCcCCC...k..",
    "..CcccccCC...k..",
    "...CCCCCC....k..",
])


def build():
    notes, foot, pal, rows = HUNTMASTER
    frames = npc(rows, foot)
    used = set("".join("".join(f) for f in frames)) - {"."}
    return {"id": "huntmaster", "category": "npcs", "size": 16, "outline": "auto", "notes": notes,
            "palette": {".": "transparent", **{k: v for k, v in pal.items() if k in used}}, "frames": frames}


if __name__ == "__main__":
    d = build()
    json.dump(d, open("art_src/npcs/huntmaster.sprite.json", "w", encoding="utf-8"), indent=2)
    print("wrote huntmaster")
