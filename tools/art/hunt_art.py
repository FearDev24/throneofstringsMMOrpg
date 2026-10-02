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


## The banker (D-060): grey hair, white collar, a blue coat with gold buttons, and a sack of
## coins held on the right (gold coins peeking out, a gold mark sewn on it).
BANKER = ("Banker Odile: grey hair, white collar, deep blue coat with gold buttons, a coin sack "
          "with a gold mark held on the right, coins peeking out of it.", "d", {
    "h": "db_stone", "s": "skin_hi", "S": "skin", "T": "skin_lo", "e": "eye", "d": "db_navy",
    "B": "db_blue", "w": "db_white", "Y": "db_yellow", "c": "db_tan", "C": "db_brown"}, [
    "................",
    ".....hhhh.......",
    "....hhhhhh......",
    "...hhssssh......",
    "...hsesseS......",
    "...hssTsSs......",
    "...dsTTSsd..YY..",
    "...dwwwwwd..cc..",
    "..dBBwYwBBdScccc",
    "..dBBBYBBBdTcYYC",
    "..dBBBBBBBd.cYYC",
    "..dBBBYBBBd.cccC",
    "..dBBBBBBBd..CC.",
    "...dddddd.......",
])

NPCS = {"huntmaster": HUNTMASTER, "banker": BANKER}


def build(sid="huntmaster"):
    notes, foot, pal, rows = NPCS[sid]
    frames = npc(rows, foot)
    used = set("".join("".join(f) for f in frames)) - {"."}
    return {"id": sid, "category": "npcs", "size": 16, "outline": "auto", "notes": notes,
            "palette": {".": "transparent", **{k: v for k, v in pal.items() if k in used}}, "frames": frames}


if __name__ == "__main__":
    for sid in NPCS:
        json.dump(build(sid), open("art_src/npcs/%s.sprite.json" % sid, "w", encoding="utf-8"), indent=2)
        print("wrote", sid)
