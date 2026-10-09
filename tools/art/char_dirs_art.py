"""Four-direction characters (docs/ANIMATION.md, "Directions"):

  art_src/characters/mage.sprite.json        the Mage redrawn in the standard style (the owner
                                             asked, 2026-10-09): side view, 8 frames
                                             [IDLE][WALK_A][WALK_B][BLINK][ATTACK_A][ATTACK_B][CAST_A][CAST_B]
  art_src/characters/<voc>_s.sprite.json     facing the viewer (south), 4 frames [IDLE][WALK_A][WALK_B][BLINK]
  art_src/characters/<voc>_n.sprite.json     seen from behind (north), 4 frames (BLINK = IDLE)

for the Mage and the Warrior. West is the side view flipped, as before. On the walk frames one
foot lifts and the body rises a pixel. The Warrior keeps his own 17 colours; the Mage uses a
small set in the same spirit (red hat and robe, white beard, gold, a wooden staff).

    PYTHONUTF8=1 python tools/art/char_dirs_art.py
    godot --headless --path . --script res://tools/sprite_forge.gd -- art_src/characters/mage.sprite.json   (each file)
"""
import json, os

# -------------------------------------------------------------------------- palettes
WAR = {"b": "#d95763", "c": "#cbdbfc", "d": "#663931", "e": "#9badb7", "f": "#847e87", "g": "#595652",
       "h": "#f4c5b2", "i": "#6d95a9", "j": "#df9f8d", "k": "#b57f83", "l": "#d9a066", "m": "#8f563b",
       "n": "#fcc501", "o": "#8a6f30", "p": "#ac3232", "q": "#45283c"}
MAGE = {"F": "#d95763", "D": "#ac3232", "Y": "#fcc501", "b": "#be8f47", "B": "#8f563b", "m": "#694026",
        "s": "#f4bfad", "t": "#df9f8d", "i": "#6d95a9", "W": "#fefefe", "w": "#c3c4c6", "v": "#989b9a",
        "P": "#ac3232", "Q": "#663931", "U": "#45283c", "o": "#4f291c", "p": "#d77bba"}

# -------------------------------------------------------------------------- the Mage
MAGE_E = [
    "..F..........YY.",
    "..DFF........Yb.",
    "...DFFF.......B.",
    "...DFFFFD.....B.",
    ".DDFFFFFFFFDD.B.",
    "....wssssst...B.",
    "....wsssist...B.",
    "....wwssWWt...B.",
    "....wWWWWWW...B.",
    "...PPwWWWWWWssB.",
    "...PPPWWWWWpQ.B.",
    "...PPPPWWWPQU.B.",
    "...PPPYYYYPQU.B.",
]
MAGE_E_LEGS = {"idle": ["...QPpPpPpPQU.m.", ".....oo.oo......", "................"],
               "a":    ["...QPpPpPpPQU.m.", "...oo......oo...", "................"],
               "b":    ["...QPpPpPpPQU.m.", "......oooo......", "................"]}
MAGE_S = [
    "......F......YY.",
    ".....FFD.....Yb.",
    ".....FFFD.....B.",
    "....FFFFDD....B.",
    "..DFFFFFFFFDD.B.",
    "....sssssst...B.",
    "....sisssit...B.",
    "....WWsttWW...B.",
    "...wWWWWWWWw..B.",
    "..PwWWWWWWWwssB.",
    "..spPWWWWWPpQ.B.",
    "...PPPWWWPPQU.B.",
    "...PPPYYYYPQU.B.",
]
MAGE_S_LEGS = {"idle": ["...QPpPpPpPQU.m.", "....oo...oo.....", "................"],
               "a":    ["...QPpPpPpPQU.m.", "....oo..........", ".........oo....."],
               "b":    ["...QPpPpPpPQU.m.", ".........oo.....", "....oo.........."]}
MAGE_N = [
    ".YY......F......",
    ".bY.....DFF.....",
    ".B.....DFFF.....",
    ".B....DDFFFF....",
    ".B.DDFFFFFFFFD..",
    ".B...DFFFFFFD...",
    ".B..wwwwwwwww...",
    ".B..vwwwwwwwv...",
    ".B.PPPPQPPPPQ...",
    ".BsPPPPQPPPPQs..",
    ".B.PPPPQPPPPQU..",
    ".B.PPPQYYQPPQU..",
    ".m.QPPPQPPPPQU..",
]
MAGE_N_LEGS = {"idle": ["...QQPPQPPPQQ...", "....oo...oo.....", "................"],
               "a":    ["...QQPPQPPPQQ...", "....oo..........", ".........oo....."],
               "b":    ["...QQPPQPPPQQ...", ".........oo.....", "....oo.........."]}

# -------------------------------------------------------------------------- the Warrior (front and back)
WAR_S = [
    "................",
    "........bd......",
    ".c.....bbdd.....",
    ".ce..cccceef....",
    ".ce.cccceeeff...",
    ".ce.cceeeeeff...",
    ".ce.ceeeeeeffg..",
    ".ce.gfffffffgg..",
    ".ce.fhhihhihhf..",
    ".ce.fhjhhhhjhf..",
    "nnoo.kjhkkhjk...",
    ".mml.bbpbbpbbl..",
    ".m.llbdnnndbll..",
]
WAR_S_LEGS = {"idle": [".....pdd.ddp....", ".....qq...qq....", "................"],
              "a":    [".....pdd.ddp....", ".....qq.........", "..........qq...."],
              "b":    [".....pdd.ddp....", "..........qq....", ".....qq........."]}
WAR_N = [
    "................",
    "......bd........",
    ".....bbdd.....c.",
    "....cccceef...ce",
    "...cccceeeff..ce",
    "...cceeeeeeff.ce",
    "...ceeeeeeeff.ce",
    "...ceeeeeeeff.ce",
    "...gfffffffgg.ce",
    "....kjhhhhjk..ce",
    "..lbbbpbbbpbbnno",
    "..lpbbpbbbpbplmm",
    "...pbbpdbbpdb.m.",
]
WAR_N_LEGS = {"idle": ["...ppdpppdppd...", ".....qq...qq....", "................"],
              "a":    ["...ppdpppdppd...", ".....qq.........", "..........qq...."],
              "b":    ["...ppdpppdppd...", "..........qq....", ".....qq........."]}


def pose(top, legs, key):
    body = list(top)
    if key != "idle":
        body = body[1:12] + [body[11], body[12]]      # a foot is up: the body rises a pixel
    rows = body + legs[key]
    assert len(rows) == 16 and all(len(r) == 16 for r in rows), (key, [len(r) for r in rows])
    return rows


def swap(rows, edits):
    """Pixel edits: [(x, y, ch)]."""
    g = [list(r) for r in rows]
    for x, y, ch in edits:
        g[y][x] = ch
    return ["".join(r) for r in g]


def walk(top, legs, blink=None):
    idle = pose(top, legs, "idle")
    out = [idle, pose(top, legs, "a"), pose(top, legs, "b")]
    out.append(swap(idle, blink) if blink else idle)
    return out


def mage_side():
    idle = pose(MAGE_E, MAGE_E_LEGS, "idle")
    f = [idle, pose(MAGE_E, MAGE_E_LEGS, "a"), pose(MAGE_E, MAGE_E_LEGS, "b")]
    f.append(swap(idle, [(9, 6, "t")]))                                    # BLINK: the eye closes
    # ATTACK: the staff swings forward, the gem flares white then gold
    f.append(swap(idle, [(13, 0, "W"), (14, 0, "W"), (13, 1, "W"), (14, 1, "Y"), (15, 1, "Y")]))
    f.append(swap(idle, [(15, 0, "Y"), (13, 0, "Y"), (14, 0, "W"), (14, 1, "W"), (12, 0, "Y")]))
    # CAST: the hand rises to the staff and sparks circle the gem
    f.append(swap(idle, [(12, 0, "Y"), (15, 2, "Y"), (12, 8, "s"), (13, 8, "s"), (12, 9, "P"), (13, 9, "P")]))
    f.append(swap(idle, [(15, 0, "Y"), (12, 2, "Y"), (12, 8, "s"), (13, 8, "s"), (12, 9, "P"), (13, 9, "P")]))
    return f


def write(sid, frames, pal, note):
    os.makedirs("art_src/characters", exist_ok=True)
    json.dump({"id": sid, "category": "characters", "size": 16, "outline": "auto", "notes": note,
               "palette": {".": "transparent", **pal}, "frames": frames},
              open("art_src/characters/%s.sprite.json" % sid, "w", encoding="utf-8"), indent=1)
    print("wrote", sid, len(frames), "frames")


if __name__ == "__main__":
    write("mage", mage_side(), MAGE, "The Mage, side view, redrawn in the standard style (tools/art/char_dirs_art.py).")
    write("mage_s", walk(MAGE_S, MAGE_S_LEGS, [(5, 6, "t"), (9, 6, "t")]), MAGE, "The Mage facing the viewer (south).")
    write("mage_n", walk(MAGE_N, MAGE_N_LEGS), MAGE, "The Mage seen from behind (north).")
    write("warrior_s", walk(WAR_S, WAR_S_LEGS, [(7, 8, "h"), (10, 8, "h")]), WAR, "The Warrior facing the viewer (south).")
    write("warrior_n", walk(WAR_N, WAR_N_LEGS), WAR, "The Warrior seen from behind (north).")
