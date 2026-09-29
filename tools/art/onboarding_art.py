"""Onboarding art (D-047, docs/ONBOARDING.md): Guide Wren (NPC), the Straw Dummy of the
Hollowmere practice yard (7-frame creature sheet + corpse) and the Recruit Cap icon.
Hand-drawn 16x16 grids in the style of the town NPCs (chibi, 3/4 view turned right,
signature item vertical on the right, light from the top-left), DawnBringer-32 names only,
1-px auto outline. No bob and no ground shadow: the motion lives in the pixels.

    PYTHONUTF8=1 python tools/art/onboarding_art.py
    godot --headless --path . --script res://tools/sprite_forge.gd -- all
"""
import json

# ---- Guide Wren: green travelling hood, auburn fringe, cream tunic, a waymarker pole
# with a yellow pennant (what a guide carries so newcomers can find her)
WREN_PAL = {
    ".": "transparent",
    "g": "db_lime", "G": "db_green", "O": "db_olive",          # hood, lit -> shade
    "r": "db_brown",                                            # auburn fringe
    "s": "skin_hi", "S": "skin", "T": "skin_lo", "e": "eye",
    "y": "db_yellow", "R": "db_crimson",                        # pennant, clasp
    "t": "db_peach", "n": "db_tan",                             # tunic
    "k": "db_umber",                                            # belt, boots
    "w": "db_brown",                                            # pole
}
WREN_HEAD = [
    "................",
    ".....gG.....wyy.",
    "....gGGG....wRR.",
    "...gGGGGO...wR..",
    "..gOOOOOOO..w...",
    "..GrrrrrrO..w...",
    "..GrsesseO..w...",
    "..GrSssTsO..w...",
    "..OrrSTTrO..w...",
    "...GGyyGO..Sw...",
    "..gGtttnGO.Sw...",
    "..gGtkkkGO..w...",
    "..GOttnnOO..w...",
    "...OnnnnO...w...",
]
WREN_FEET = ["...kk..kk.......", "..kk....kk......", "....kk.kk......."]


def wren():
    frames = [WREN_HEAD + [f, "." * 16] for f in WREN_FEET]
    return {"id": "guide", "category": "npcs", "size": 16, "outline": "auto",
            "notes": "Guide Wren (tools/art/onboarding_art.py): green hood, auburn fringe, cream tunic, waymarker pole with a yellow and crimson pennant.",
            "palette": WREN_PAL, "frames": frames}


# ---- Straw Dummy: burlap head with stitched eyes, straw tufts, a crossbar for arms,
# a painted target on the chest, rope ties and a post in a wooden foot.
DUMMY_PAL = {
    ".": "transparent",
    "a": "db_peach", "A": "db_tan", "q": "db_bronze",           # burlap head, lit -> shade
    "y": "db_yellow", "Y": "db_tan", "z": "db_bronze",          # straw, lit -> shade
    "W": "db_brown", "u": "db_umber",                           # wood, rope
    "k": "db_plum",                                             # stitched eyes
    "R": "db_crimson", "p": "db_rose",                          # painted target
}
DUMMY_IDLE = [
    "................",
    "......y.yy......",
    ".....aaAyAq.....",
    "....aAAAAAAq....",
    "....aAAkAAkq....",
    "....aAAAAAAq....",
    ".....qAAAAq.....",
    "......uWuu......",
    ".yzWWyYyYyzWWzy.",
    "..y..yRRRYz..y..",
    ".....yRpRYz.....",
    ".....yRRRYz.....",
    "......uuuu......",
    "......yWuz......",
    ".....uWWWuu.....",
    "................",
]


def _swap(rows, y, new):
    out = list(rows)
    out[y] = new
    return out


def dummy():
    idle = DUMMY_IDLE
    # IDLE_B: the straw tufts on its head stir (1 px)
    idle_b = _swap(idle, 1, ".....y..yy......")
    # it never walks (stationary): the walk/pass poses only tilt the crossbar a little
    tilt_a = _swap(_swap(idle, 8, "..zWWyYyYyzWWzy."), 9, ".yy..yRRRYz.....")
    tilt_b = _swap(_swap(idle, 8, ".yzWWyYyYyzWW..."), 9, ".....yRRRYz..zy.")
    # ATTACK: the right arm swings down and forward, the head turns into the swing
    attack = list(idle)
    attack[2] = "......aaAyAq...."
    attack[3] = ".....aAAAAAAq..."
    attack[4] = ".....aAAkAAkq..."
    attack[5] = ".....aAAAAAAq..."
    attack[6] = "......qAAAAq...."
    attack[8] = ".yzWWyYyYyzW...."
    attack[9] = "..y..yRRRYzWW..."
    attack[10] = ".....yRpRYz.WWz."
    attack[11] = ".....yRRRYz...y."
    frames = [idle, tilt_a, tilt_b, idle_b, tilt_a, tilt_b, attack]
    return {"id": "straw_dummy", "category": "monsters", "size": 16, "outline": "auto",
            "notes": "Straw Dummy (tools/art/onboarding_art.py): [IDLE][WALK_A][WALK_B][IDLE_B][PASS_1][PASS_2][ATTACK]. Stationary: walk poses only tilt the crossbar.",
            "palette": DUMMY_PAL, "frames": frames}


def dummy_corpse():
    rows = [
        "................",
        "................",
        "................",
        "................",
        "................",
        "................",
        "................",
        "................",
        "................",
        "..........y.....",
        "..y.aAq..yYzy...",
        ".aAAAAAqyRRRzuu.",
        ".aAkAkAqyRpRWWW.",
        "..qAAAq.zYYzuu..",
        "...y.y...y.y....",
        "................",
    ]
    return {"id": "corpse_straw_dummy", "category": "effects", "size": 16, "outline": "auto",
            "notes": "Remains of a Straw Dummy (tools/art/onboarding_art.py): the head rolled off, the post on its side, straw scattered.",
            "palette": {k: v for k, v in DUMMY_PAL.items() if k in set("".join(rows)) | {"."}},
            "frames": [rows]}


def recruit_cap():
    rows = [
        "................",
        "................",
        "................",
        "................",
        ".......kk.......",
        ".....gggGGG.....",
        "....gGGOGGOGO...",
        "...gGGGOGGOGGO..",
        "...gGGGOGGOGGO..",
        "...GGGGOGGOGOO..",
        "..ttttttttttnn..",
        "...nnnnnnnnkkkk.",
        "................",
        "................",
        "................",
        "................",
    ]
    pal = {".": "transparent", "g": "db_lime", "G": "db_green", "O": "db_olive",
           "t": "db_peach", "n": "db_tan", "k": "db_brown"}
    return {"id": "recruit_cap", "category": "items", "size": 16, "outline": "auto",
            "notes": "Recruit Cap (tools/art/onboarding_art.py): quilted green cloth cap (dark seams, a top button) with a cream band and a short brim.",
            "palette": pal, "frames": [rows]}


OUT = {
    "art_src/npcs/guide.sprite.json": wren,
    "art_src/monsters/straw_dummy.sprite.json": dummy,
    "art_src/effects/corpse_straw_dummy.sprite.json": dummy_corpse,
    "art_src/items/recruit_cap.sprite.json": recruit_cap,
}

if __name__ == "__main__":
    for path, fn in OUT.items():
        d = fn()
        for f in d["frames"]:
            assert len(f) == d["size"] and all(len(r) == d["size"] for r in f), (path, [len(r) for r in f])
            assert set("".join(f)) <= set(d["palette"]), (path, set("".join(f)) - set(d["palette"]))
        json.dump(d, open(path, "w", encoding="utf-8"), indent=2)
    print("wrote %d onboarding sprites" % len(OUT))
