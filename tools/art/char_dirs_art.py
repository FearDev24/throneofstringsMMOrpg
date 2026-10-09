"""Four-direction characters (docs/ANIMATION.md, "Directions"):

  art_src/characters/mage.sprite.json        the Mage redrawn in the standard style (the owner
                                             asked, 2026-10-09): side view, 8 frames
                                             [IDLE][WALK_A][WALK_B][BLINK][ATTACK_A][ATTACK_B][CAST_A][CAST_B]
  art_src/characters/<voc>_s.sprite.json     facing the viewer (south), the same 8 frames as the side sheet
  art_src/characters/<voc>_n.sprite.json     seen from behind (north), 8 frames (BLINK = IDLE)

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


# -------------------------------------------------------------------------- the Archer
ARCH = {"h": "green_hi", "g": "green", "G": "green_lo", "t": "tan_hi", "s": "skin_hi", "S": "skin", "T": "skin_lo",
        "e": "eye", "b": "wood_hi", "B": "wood", "o": "brown", "y": "gold", "n": "steel", "W": "white", "Y": "gold_hi",
        "r": "red"}
# front: pointed green hood, bow in his right hand (screen left), string toward him
ARCH_S = [
    "................",
    "........h.......",
    ".B.....hgg......",
    "b.n...hgggG.....",
    "B.n..hhgggGG....",
    "B.n.hhgggggGG...",
    "B.n.hGGGGGGGG...",
    "B.n.GtsesseSG...",
    "B.n.GtsssTsTG...",
    "b.n..GTTTTTG....",
    ".Bs.ghhghhgGg.s.",
    "..o.oGGGyGGGo...",
    "....obBBbBBo....",
]
ARCH_S_LEGS = {"idle": [".....Gg..gG.....", ".....oo..oo.....", "................"],
               "a":    [".....Gg..gG.....", ".....oo.........", "..........oo...."],
               "b":    [".....Gg..gG.....", "..........oo....", ".....oo........."]}
# back: the hood's back, a quiver of red-fletched arrows, the bow in his right hand (screen right)
ARCH_N = [
    "................",
    ".......h........",
    "......hgg.....B.",
    ".....hgggG...n.b",
    "....hhgggGG..n.B",
    "...hhgggggGG.n.B",
    "...hgggggggG.n.B",
    "...GgrWrgggG.n.B",
    "...GGoooGGGG.n.B",
    "....GoBoGGG..n.b",
    "..s.goBoghhg.sB.",
    "....oGGGyGGGo...",
    "....obBBbBBo....",
]
ARCH_N_LEGS = ARCH_S_LEGS

# -------------------------------------------------------------------------- the Cleric
CLER = {"w": "white", "c": "bone", "C": "bone_lo", "y": "gold", "Y": "gold_hi", "B": "wood", "S": "skin",
        "s": "skin_hi", "T": "skin_lo", "e": "eye", "m": "mouth", "l": "blue_hi", "L": "blue", "u": "tan_lo",
        "0": "bone_hi", "1": "gold_lo", "2": "blue_lo"}
# front: white mitre with a gold band, blue stole over the white robe, the cross staff in the
# right hand (screen left)
CLER_S = [
    "................",
    ".y......w.......",
    "yYy....wyw......",
    ".y....wwyww.....",
    ".B...wwwywwc....",
    ".B..wwwwywwcC...",
    ".B..yyyy1yyyy...",
    ".B..csessessC...",
    ".B..cssTmTssC...",
    ".B...TsssssT....",
    ".Bs.wwllLllww.s.",
    ".B..wcwl2lwcw...",
    ".B..cyyL2Lyyc...",
]
CLER_S_LEGS = {"idle": [".B...cC..Cc.....", ".....uu..uu.....", "................"],
               "a":    [".B...cC..Cc.....", ".....uu.........", "..........uu...."],
               "b":    [".B...cC..Cc.....", "..........uu....", ".....uu........."]}
# back: the mitre's back, a gold cross on the robe, the staff in the right hand (screen right)
CLER_N = [
    "................",
    ".......w.....y..",
    "......wyw...yYy.",
    ".....wwyww...y..",
    "....wwwywwc..B..",
    "....wwwywwcC.B..",
    "....yyyy1yyy.B..",
    "....cwwwwwwC.B..",
    "....cCwwwwCC.B..",
    ".....TSSSST..B..",
    "..s.wwwywwww.sB.",
    "....wcyyywcw.B..",
    "....cwwywwwC.B..",
]
CLER_N_LEGS = {"idle": [".....cC..Cc..B..", ".....uu..uu.....", "................"],
               "a":    [".....cC..Cc..B..", ".....uu.........", "..........uu...."],
               "b":    [".....cC..Cc..B..", "..........uu....", ".....uu........."]}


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


def shift(rows, x0, x1, chars, dy, extra=()):
    """Moves the weapon's pixels (colours in `chars`, columns x0..x1) up (dy < 0) or down,
    then applies `extra` edits (a glint)."""
    g = [list(r) for r in rows]
    picked = [(x, y, g[y][x]) for y in range(16) for x in range(x0, x1 + 1) if g[y][x] in chars]
    for x, y, _ in picked:
        g[y][x] = "."
    for x, y, ch in picked:
        if 0 <= y + dy < 16:
            g[y + dy][x] = ch
    for x, y, ch in extra:
        g[y][x] = ch
    return ["".join(r) for r in g]


def walk(top, legs, blink=None, weapon=None):
    """[IDLE][WALK_A][WALK_B][BLINK][ATTACK_A][ATTACK_B][CAST_A][CAST_B], like the side sheet,
    so a pose plays in the direction the character faces. weapon = (x0, x1, colours,
    attack glint, cast glint)."""
    idle = pose(top, legs, "idle")
    out = [idle, pose(top, legs, "a"), pose(top, legs, "b")]
    out.append(swap(idle, blink) if blink else idle)
    if weapon:
        x0, x1, chars, glint, sparks = weapon
        out.append(shift(idle, x0, x1, chars, -2))                 # ATTACK_A: the weapon rises
        out.append(shift(idle, x0, x1, chars, 1, glint))           # ATTACK_B: it comes down, a glint
        out.append(shift(idle, x0, x1, chars, -1, sparks[0]))      # CAST: raised, sparks around it
        out.append(shift(idle, x0, x1, chars, -1, sparks[1]))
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
    write("mage_s", walk(MAGE_S, MAGE_S_LEGS, [(5, 6, "t"), (9, 6, "t")],
                         (13, 14, "YbBm", [(13, 2, "W"), (14, 2, "W")], [[(12, 0, "Y"), (15, 2, "Y")], [(15, 0, "Y"), (12, 2, "Y")]])),
          MAGE, "The Mage facing the viewer (south).")
    write("mage_n", walk(MAGE_N, MAGE_N_LEGS, None,
                         (1, 2, "YbBm", [(1, 2, "W"), (2, 2, "W")], [[(0, 0, "Y"), (3, 2, "Y")], [(3, 0, "Y"), (0, 2, "Y")]])),
          MAGE, "The Mage seen from behind (north).")
    write("warrior_s", walk(WAR_S, WAR_S_LEGS, [(7, 8, "h"), (10, 8, "h")],
                            (0, 3, "ceno", [(1, 3, "n")], [[(0, 1, "n"), (3, 3, "n")], [(3, 1, "n"), (0, 3, "n")]])),
          WAR, "The Warrior facing the viewer (south).")
    write("warrior_n", walk(WAR_N, WAR_N_LEGS, None,
                            (13, 15, "ceno", [(14, 3, "n")], [[(12, 1, "n"), (15, 3, "n")], [(15, 1, "n"), (12, 3, "n")]])),
          WAR, "The Warrior seen from behind (north).")
    write("archer_s", walk(ARCH_S, ARCH_S_LEGS, [(7, 7, "s"), (10, 7, "s")],
                           (0, 2, "bBn", [(1, 3, "Y")], [[(0, 1, "Y"), (2, 2, "Y")], [(2, 1, "Y"), (0, 2, "Y")]])),
          ARCH, "The Archer facing the viewer (south).")
    write("archer_n", walk(ARCH_N, ARCH_N_LEGS, None,
                           (13, 15, "bBn", [(14, 3, "Y")], [[(12, 1, "Y"), (15, 2, "Y")], [(15, 1, "Y"), (12, 2, "Y")]])),
          ARCH, "The Archer seen from behind (north).")
    write("cleric_s", walk(CLER_S, CLER_S_LEGS, [(6, 7, "s"), (9, 7, "s")],
                           (0, 2, "yYB", [(1, 1, "w")], [[(0, 0, "Y"), (2, 0, "Y")], [(3, 1, "Y"), (0, 3, "Y")]])),
          CLER, "The Cleric facing the viewer (south).")
    write("cleric_n", walk(CLER_N, CLER_N_LEGS, None,
                           (12, 14, "yYB", [(13, 1, "w")], [[(12, 0, "Y"), (14, 0, "Y")], [(15, 1, "Y"), (12, 3, "Y")]])),
          CLER, "The Cleric seen from behind (north).")
