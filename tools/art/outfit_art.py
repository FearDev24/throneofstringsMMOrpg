"""Outfits (docs/OUTFITS.md, D-071): character looks earned by quests, worn by any vocation.

Every outfit is drawn once (frame 0, the classic chibi 3/4 view turned right, like the vocation
sprites) plus its leg rows for the two walk frames. The poses are built the same way for all:

    [0 IDLE][1 WALK_A][2 WALK_B][3 BLINK][4 ATTACK_A][5 ATTACK_B][6 CAST_A][7 CAST_B]

- BLINK: the eyes close (skin over the two eye pixels);
- ATTACK_A: the held tool is raised one pixel; ATTACK_B: it thrusts forward and down;
- CAST_A / CAST_B: a glint runs up the tool's tip.

Each outfit has two addons (Tibia-style): small pieces drawn over the outfit. Every
combination is baked into its own sheet before the outline is added, so an addon gets the same
clean outline as the rest:

    outfit_<id>.png  outfit_<id>_a1.png  outfit_<id>_a2.png  outfit_<id>_a3.png   (a3 = both)

    PYTHONUTF8=1 python tools/art/outfit_art.py [--preview out.png]
"""
import json, sys

SKIN = {"s": "skin_hi", "S": "skin", "T": "skin_lo", "e": "eye"}
EYES = [(5, 7), (8, 7)]

OUTFITS = {}

# ------------------------------------------------------------------ huntsman (Hunters' Lodge)
OUTFITS["huntsman"] = {
    "notes": "Huntsman: a forest-green hood trimmed with tan fur, leather vest with a gold buckle, "
             "a hunting spear held upright on the right.",
    "pal": {**SKIN, "h": "green_hi", "g": "green", "G": "green_lo", "F": "brown_lo", "f": "tan_hi",
            "l": "tan", "L": "brown", "y": "gold", "w": "white", "W": "steel", "b": "wood_hi", "B": "wood", "0": "wood_lo"},
    "rows": [
        "................",
        "....hhh.....w...",
        "...hhggg....Ww..",
        "..hhgggGG...b...",
        "..hgggGGGG..b...",
        "..ggGGGGGF..b...",
        "..GffffffF..b...",
        "..fssesseF..b...",
        "..fsSsTSsT..b...",
        "...TlLLlT..sbs..",
        ".lLlggGgglLsbB..",
        ".lLgGGyGGlL.b...",
        ".LlLlLLlLL..b...",
        "..LgGGGgG...b...",
        "...LL..LL...0...",
        "................",
    ],
    "legs": {"walk_a": ["..LgG..GgG..b...", "..LL....LL..0..."],
             "walk_b": ["...gGGGg....b...", "....LLLL....0..."]},
    "tool": [(12, 1), (12, 2), (13, 2), (12, 3), (12, 4), (12, 5), (12, 6), (12, 7), (12, 8)],
    "tip": (12, 1),
    "dye": {"primary": ["green_hi", "green", "green_lo"], "secondary": ["tan", "brown"]},
    "addons": [
        {"name": "Feathered Hood", "pixels": [(2, 1, "r"), (1, 2, "R"), (2, 2, "r"), (1, 3, "W")], "pal": {"r": "red_hi", "R": "red"}},
        {"name": "Fur Mantle", "pixels": [(1, 9, "u"), (2, 9, "u"), (1, 10, "U"), (2, 10, "u"), (9, 9, "u"), (10, 9, "u"), (10, 10, "U")], "pal": {"u": "bone", "U": "bone_lo"}},
    ],
}

# ------------------------------------------------------------------ thread weaver (the Woven Stones)
OUTFITS["thread_weaver"] = {
    "notes": "Thread Weaver: a deep purple hooded robe stitched with pink soul thread, a white collar, "
             "a wooden spindle-staff with a gold whorl.",
    "pal": {**SKIN, "p": "purple_hi", "P": "purple", "Q": "purple_lo", "q": "db_plum", "r": "db_pink",
            "w": "white", "y": "gold", "Y": "gold_hi", "B": "wood", "0": "wood_lo"},
    "rows": [
        "................",
        "....pPP.....Y...",
        "...pPPPP...yYy..",
        "..pPPPPPP...B...",
        "..PPPPPPQ...B...",
        "..PPQQQQQ...B...",
        "..QqqqqqQ...B...",
        "..qssesseq..B...",
        "..qsSsTSsq..B...",
        "...TwrrwT..sBs..",
        ".PpPrPPrPpPsB...",
        ".pPrPPPPrPp.B...",
        ".PpPrPrPPPQ.B...",
        "..PPrPPrPQ..B...",
        "...QQ..QQ...0...",
        "................",
    ],
    "legs": {"walk_a": ["..PPrP.PrPQ.B...", "..QQ....QQ..0..."],
             "walk_b": ["...PrPPrPQ..B...", "....QQQQ....0..."]},
    "tool": [(12, 1), (11, 2), (12, 2), (13, 2), (12, 3), (12, 4), (12, 5), (12, 6), (12, 7), (12, 8)],
    "tip": (12, 1),
    "dye": {"primary": ["purple_hi", "purple", "purple_lo"], "secondary": ["db_pink"]},
    "addons": [
        {"name": "Loom Circlet", "pixels": [(3, 5, "y"), (5, 5, "Y"), (7, 5, "y"), (4, 5, "y"), (6, 5, "y")], "pal": {}},
        {"name": "Thread Shawl", "pixels": [(2, 10, "r"), (3, 10, "w"), (8, 10, "w"), (9, 10, "r"), (2, 11, "r"), (9, 11, "r")], "pal": {}},
    ],
}

# ------------------------------------------------------------------ ranger (the forest edge)
OUTFITS["ranger"] = {
    "notes": "Ranger: a wide-brimmed brown hat, a leaf-green cloak with a gold clasp, brown boots, "
             "a walking staff with a sprig of leaves on top.",
    "pal": {**SKIN, "b": "wood_hi", "B": "wood", "o": "brown_lo", "g": "db_moss", "G": "db_olive",
            "y": "gold", "l": "db_lime", "L": "db_green", "0": "wood_lo"},
    "rows": [
        "................",
        ".....bBB....l...",
        "....bBBBB..lLl..",
        "....BBBBB...B...",
        "...bBBBBBB..B...",
        ".oooooooooo.B...",
        "..TTTTTTTT..B...",
        "..TssesseT..B...",
        "..TsSsTSsT..B...",
        "...TgGGgT..sBs..",
        ".gGgGGGgGgGsB...",
        ".GgGyGGGgG..B...",
        ".gGgGgGgGG..B...",
        "..BBoBBoB...B...",
        "...oo..oo...0...",
        "................",
    ],
    "legs": {"walk_a": ["..BBo..oBB..B...", "..oo....oo..0..."],
             "walk_b": ["...BoBBoB...B...", "....oooo....0..."]},
    "tool": [(12, 1), (11, 2), (12, 2), (13, 2), (12, 3), (12, 4), (12, 5), (12, 6), (12, 7), (12, 8)],
    "tip": (12, 1),
    "dye": {"primary": ["db_moss", "db_olive"], "secondary": ["wood_hi", "wood"]},
    "addons": [
        {"name": "Leaf Band", "pixels": [(4, 4, "l"), (6, 4, "L"), (8, 4, "l"), (5, 4, "L")], "pal": {}},
        {"name": "Quiver", "pixels": [(1, 7, "W"), (1, 8, "B"), (1, 9, "B"), (0, 9, "."), (1, 10, "o"), (2, 7, "R")], "pal": {"W": "white", "R": "red"}},
    ],
}

# ------------------------------------------------------------------ warden (Hollowmere's watch)
OUTFITS["warden"] = {
    "notes": "Warden: a steel kettle helm, steel shoulders over a blue tabard with a white crest, "
             "a halberd held upright on the right.",
    "pal": {**SKIN, "M": "steel_hi", "m": "steel", "n": "steel_lo", "N": "grey_dk", "L": "blue", "l": "blue_hi",
            "D": "blue_lo", "w": "white", "W": "white", "b": "wood_hi", "0": "wood_lo"},
    "rows": [
        "................",
        ".....MMM....W...",
        "....MmmmM..WMm..",
        "..MMMMMMMMM.b...",
        "..NnnnnnnnN.b...",
        "..nmmmmmmmn.b...",
        "..nNNNNNNNn.b...",
        "..nssesseSn.b...",
        "..nsSsTSsTn.b...",
        "...TLllLT..sbs..",
        ".mMLlwlwLMmsb...",
        ".mnLlLlLLnm.b...",
        ".NnLwLLwLnN.b...",
        "..nlLLlLn...b...",
        "...NN..NN...0...",
        "................",
    ],
    "legs": {"walk_a": ["..nlL..lLn..b...", "..NN....NN..0..."],
             "walk_b": ["...lLLlLn...b...", "....NNNN....0..."]},
    "tool": [(12, 1), (11, 2), (12, 2), (13, 2), (12, 3), (12, 4), (12, 5), (12, 6), (12, 7), (12, 8)],
    "tip": (12, 1),
    "dye": {"primary": ["blue_hi", "blue", "blue_lo"], "secondary": []},
    "addons": [
        {"name": "Crest Plume", "pixels": [(5, 0, "."), (4, 1, "r"), (3, 1, "R"), (3, 2, "r")], "pal": {"r": "red_hi", "R": "red"}},
        {"name": "Watch Cape", "pixels": [(1, 13, "D"), (2, 13, "L"), (1, 12, "L"), (0, 12, "."), (1, 14, "D")], "pal": {}},
    ],
}


# ------------------------------------------------------------------ herald (Chapter I, the Herald's own look)
OUTFITS["herald"] = {
    "notes": "Herald: a white hooded vestment with a gold circlet, eyes woven into the cloth, a pair of "
             "pale wings behind the shoulders and a gold staff crowned by an open eye. In game a soft "
             "light surrounds whoever wears it (EntityView).",
    "pal": {**SKIN, "w": "white", "i": "db_ice", "I": "db_sky", "u": "db_blue", "W": "white", "n": "db_navy",
            "y": "gold", "Y": "gold_hi", "o": "gold_lo"},
    "rows": [
        "................",
        ".....wwwy...Y...",
        "..I.wiwwwi.YnY..",
        ".IWwwwwwwwi.y...",
        ".IWwwwwwiiu.y...",
        ".IWwwiiiiuu.y...",
        ".IWuyyYyyyo.y...",
        ".IIusesseSu.y...",
        ".IuusSsTsSu.y...",
        "..u.TTyyTT.sys..",
        "..uwwiInIiwsy...",
        "..uwiiwyywiiy...",
        "...wInIwwiwiy...",
        "...wiiwiiwi.y...",
        "...oo..oo...o...",
        "................",
    ],
    "legs": {"walk_a": ["..wii.wiiw..y...", "..oo....oo..o..."],
             "walk_b": ["...wiiwiiw..y...", "....oooo....o..."]},
    "tool": [(12, 1), (11, 2), (12, 2), (13, 2), (12, 3), (12, 4), (12, 5), (12, 6), (12, 7), (12, 8)],
    "tip": (12, 1),
    "dye": {"primary": ["db_sky", "db_blue"], "secondary": ["gold", "gold_lo"]},
    "addons": [
        {"name": "Second Wings", "pixels": [(1, 1, "W"), (2, 1, "I"), (1, 2, "I")], "pal": {}},
        {"name": "Crown of Eyes", "pixels": [(4, 1, "y"), (5, 1, "n"), (6, 1, "y"), (7, 1, "Y"), (8, 1, "y"), (9, 1, "n"), (10, 1, "y")], "pal": {}},
    ],
    "views": {
        "s": {"rows": [
            "................",
            "...Y....ww......",
            "..YnY..wwww.....",
            ".I.y..wwwwwi..I.",
            ".WIy.wwwwwwiiIW.",
            ".WIywwiiiiiiiIW.",
            ".WIyuyyYyyyyuIW.",
            ".IIyussessesuII.",
            ".IuyusSsTsSsuuI.",
            "..uy.TTyyyTT.u..",
            "..uswiwInIwiwsu.",
            "...ywiiwyywiiw..",
            "...ywInIwwInIw..",
            "...o.wii.iiw....",
            ".....oo...oo....",
            "................"],
            "legs": {"walk_a": ["...o.wii.iiw....", ".....oo........."],
                     "walk_b": ["...o.wii.iiw....", "..........oo...."]},
            "tool": [(3, 1), (2, 2), (3, 2), (4, 2)] + [(3, y) for y in range(3, 13)], "tip": (3, 1),
            "eyes": [(7, 7), (10, 7)],
            "addons": [[(1, 3, "W"), (14, 3, "W"), (13, 2, "I"), (14, 2, "W")],
                       [(6, 1, "y"), (7, 1, "n"), (8, 1, "Y"), (9, 1, "Y"), (10, 1, "n"), (11, 1, "y")]]},
        "n": {"rows": [
            "................",
            ".........ww.Y...",
            "........wwwYnY..",
            ".I.....wwwwwy.I.",
            ".WI..wwwwwwwyIW.",
            ".WIIwwwwwwwiyIW.",
            ".WIIiwwwwwwiyIW.",
            ".IIuiwwwwwiiyII.",
            ".Iuuiiwwwiiiyuu.",
            "..uu.TwwwT.syu..",
            "..u.wiwInIwiyu..",
            "....wiiwwwiiy...",
            "....wInIwInIy...",
            ".....wii.iiwo...",
            ".....oo...oo....",
            "................"],
            "legs": {"walk_a": [".....wii.iiwo...", ".....oo........."],
                     "walk_b": [".....wii.iiwo...", "..........oo...."]},
            "tool": [(12, 1), (11, 2), (12, 2), (13, 2)] + [(12, y) for y in range(3, 13)], "tip": (12, 1),
            "eyes": [],
            "addons": [[(1, 2, "W"), (2, 2, "I"), (1, 1, "W"), (14, 2, "W"), (14, 1, "W")],
                       [(6, 1, "y"), (7, 1, "Y"), (8, 1, "n"), (9, 1, "y"), (10, 1, "y")]]},
    },
}


# ------------------------------------------------------------------ front (south) and back (north) views
# (docs/ANIMATION.md, "Directions"). Same colours as the side view, so the dye shader works on
# them too. Front: the tool in the right hand (screen left); back: in the right hand (screen
# right). Each view lists its addons' pixels in the same order as "addons".
def _tool(x, head):
    """The upright tool's cells: the head (rows 1-2) and the shaft (rows 3-12) in column x."""
    return head + [(x, y) for y in range(3, 13)]


OUTFITS["huntsman"]["views"] = {
    "s": {"rows": [
        "................",
        "..w.....hh......",
        ".Ww....hhgg.....",
        "..b...hhgggG....",
        "..b..hggggGGG...",
        "..b.hggGGGGGF...",
        "..b.GfffffffF...",
        "..b.fssessesF...",
        "..b.fsSsTsSsF...",
        "..b..TlLLLlT....",
        "..bslLggGgglL.s.",
        "..b.lLgGyGglL...",
        "..b.LlLlLLlLL...",
        "..0..LgG.GgL....",
        ".....LL...LL....",
        "................"],
        "legs": {"walk_a": ["..0..LgG.GgL....", ".....LL........."],
                 "walk_b": ["..0..LgG.GgL....", "..........LL...."]},
        "tool": _tool(2, [(2, 1), (1, 2), (2, 2)]), "tip": (2, 1), "eyes": [(7, 7), (10, 7)],
        "addons": [[(11, 3, "r"), (12, 3, "R"), (12, 4, "W")],
                   [(4, 9, "u"), (5, 9, "u"), (11, 9, "u"), (12, 9, "u"), (4, 10, "U"), (12, 10, "U")]]},
    "n": {"rows": [
        "................",
        "........hh....w.",
        ".......hhgg..Ww.",
        "......hhgggG..b.",
        ".....hggggGGG.b.",
        "....hggggGGGF.b.",
        "....GggggGGGF.b.",
        "....GgggGGGGF.b.",
        "....FGGGGGGFF.b.",
        ".....FlLLLlF..b.",
        "...slLLlLLlLLsb.",
        "....lLLyLLLlL.b.",
        "....LlLlLLlLL.b.",
        ".....LgG.GgL..0.",
        ".....LL...LL....",
        "................"],
        "legs": {"walk_a": [".....LgG.GgL..0.", ".....LL........."],
                 "walk_b": [".....LgG.GgL..0.", "..........LL...."]},
        "tool": _tool(14, [(14, 1), (13, 2), (14, 2)]), "tip": (14, 1), "eyes": [],
        "addons": [[(11, 3, "r"), (12, 3, "R"), (12, 4, "W")],
                   [(4, 9, "u"), (5, 9, "u"), (6, 9, "u"), (10, 9, "u"), (11, 9, "u"), (12, 9, "U"), (4, 10, "U")]]},
}

OUTFITS["thread_weaver"]["views"] = {
    "s": {"rows": [
        "................",
        "..Y.....pPP.....",
        ".yYy...pPPPP....",
        "..B...pPPPPPQ...",
        "..B..pPPPPPPQ...",
        "..B.pPPQQQQQQ...",
        "..B.QqqqqqqqQ...",
        "..B.qssessesq...",
        "..B.qsSsTsSsq...",
        "..B..TwrrrwT....",
        "..BsPpPrPPrPpPs.",
        "..B.pPrPPPPrPp..",
        "..B.PpPrPrPPPQ..",
        "..0..PPrPPrPQ...",
        ".....QQ...QQ....",
        "................"],
        "legs": {"walk_a": ["..0..PPrPPrPQ...", ".....QQ........."],
                 "walk_b": ["..0..PPrPPrPQ...", "..........QQ...."]},
        "tool": _tool(2, [(2, 1), (1, 2), (2, 2), (3, 2)]), "tip": (2, 1), "eyes": [(7, 7), (10, 7)],
        "addons": [[(5, 6, "y"), (6, 6, "y"), (7, 6, "Y"), (8, 6, "y"), (9, 6, "y"), (10, 6, "Y"), (11, 6, "y")],
                   [(4, 10, "r"), (5, 10, "w"), (12, 10, "w"), (13, 10, "r"), (4, 11, "r")]]},
    "n": {"rows": [
        "................",
        ".......pPP....Y.",
        "......pPPPP..yYy",
        ".....pPPPPPQ..B.",
        ".....pPPPPPPQ.B.",
        "....pPPPPPPPQ.B.",
        "....PPPPPPPPQ.B.",
        "....PPPPPPPQQ.B.",
        "....QPPPPPPQQ.B.",
        ".....QPrrPQ...B.",
        "...sPpPrPPrPpsB.",
        "....pPrPPPPrPpB.",
        "....PpPrPrPPPQB.",
        ".....PPrPPrPQ.0.",
        ".....QQ...QQ....",
        "................"],
        "legs": {"walk_a": [".....PPrPPrPQ.0.", ".....QQ........."],
                 "walk_b": [".....PPrPPrPQ.0.", "..........QQ...."]},
        "tool": _tool(14, [(14, 1), (13, 2), (14, 2), (15, 2)]), "tip": (14, 1), "eyes": [],
        "addons": [[(5, 6, "y"), (6, 6, "y"), (7, 6, "Y"), (8, 6, "y"), (9, 6, "y"), (10, 6, "Y"), (11, 6, "y")],
                   [(4, 10, "r"), (5, 10, "w"), (11, 10, "w"), (12, 10, "r")]]},
}

OUTFITS["ranger"]["views"] = {
    "s": {"rows": [
        "................",
        "..l.....bBB.....",
        ".lLl...bBBBB....",
        "..B....BBBBB....",
        "..B...bBBBBBB...",
        "..Booooooooooo..",
        "..B.TTTTTTTTT...",
        "..B.TssesseST...",
        "..B.TsSsTsSsT...",
        "..B..TgGGGgT....",
        "..BsgGgGGGgGgGs.",
        "..B.GgGyGGGgGG..",
        "..B.gGgGgGgGGg..",
        "..0..BoB.BoB....",
        ".....oo...oo....",
        "................"],
        "legs": {"walk_a": ["..0..BoB.BoB....", ".....oo........."],
                 "walk_b": ["..0..BoB.BoB....", "..........oo...."]},
        "tool": _tool(2, [(2, 1), (1, 2), (2, 2), (3, 2)]), "tip": (2, 1), "eyes": [(7, 7), (10, 7)],
        "addons": [[(6, 4, "l"), (7, 4, "L"), (8, 4, "l"), (9, 4, "L"), (10, 4, "l")],
                   [(11, 9, "R"), (12, 9, "W")]]},
    "n": {"rows": [
        "................",
        "........bBB...l.",
        ".......bBBBB.lLl",
        ".......BBBBB..B.",
        "......bBBBBBB.B.",
        "...oooooooooooB.",
        "....BBBBBBBBB.B.",
        "....BBBBBBBBB.B.",
        "....gBBBBBBBg.B.",
        ".....TgGGgT...B.",
        "...sgGgGGGgGgsB.",
        "....GgGgGGGgGGB.",
        "....gGgGgGgGGgB.",
        ".....BoB.BoB..0.",
        ".....oo...oo....",
        "................"],
        "legs": {"walk_a": [".....BoB.BoB..0.", ".....oo........."],
                 "walk_b": [".....BoB.BoB..0.", "..........oo...."]},
        "tool": _tool(14, [(14, 1), (13, 2), (14, 2), (15, 2)]), "tip": (14, 1), "eyes": [],
        "addons": [[(6, 4, "l"), (7, 4, "L"), (8, 4, "l"), (9, 4, "L"), (10, 4, "l")],
                   [(6, 8, "W"), (7, 8, "R"), (6, 9, "B"), (6, 10, "B"), (6, 11, "o")]]},
}

OUTFITS["warden"]["views"] = {
    "s": {"rows": [
        "................",
        "..W......MM.....",
        ".WMm....MmmM....",
        "..b...MMmmmMM...",
        "..b.MMMMMMMMM...",
        "..b.nmmmmmmmn...",
        "..b.nNNNNNNNn...",
        "..b.nssessesn...",
        "..b.nsSsTsSsn...",
        "..b..TLllLLT....",
        "..bmMLlwlwlLMms.",
        "..b.nLlLlLlLn...",
        "..b.NLwLLLwLN...",
        "..0..nlL.LlN....",
        ".....NN...NN....",
        "................"],
        "legs": {"walk_a": ["..0..nlL.LlN....", ".....NN........."],
                 "walk_b": ["..0..nlL.LlN....", "..........NN...."]},
        "tool": _tool(2, [(2, 1), (1, 2), (2, 2), (3, 2)]), "tip": (2, 1), "eyes": [(7, 7), (10, 7)],
        "addons": [[(7, 1, "r"), (8, 1, "R"), (8, 2, "r")],
                   [(3, 11, "D"), (3, 12, "L"), (13, 11, "D"), (13, 12, "L")]]},
    "n": {"rows": [
        "................",
        ".........MM...W.",
        "........MmmM.WMm",
        "......MMmmmMM.b.",
        "....MMMMMMMMM.b.",
        "....nmmmmmmmn.b.",
        "....nmmmmmmmn.b.",
        "....nmmmmmmmn.b.",
        "....NnnnnnnnN.b.",
        ".....TSSSSST..b.",
        "..smMLLLLLLLMsb.",
        "....nLLlLLLLn.b.",
        "....NLLLLLLLN.b.",
        ".....nlL.LlN..0.",
        ".....NN...NN....",
        "................"],
        "legs": {"walk_a": [".....nlL.LlN..0.", ".....NN........."],
                 "walk_b": [".....nlL.LlN..0.", "..........NN...."]},
        "tool": _tool(14, [(14, 1), (13, 2), (14, 2), (15, 2)]), "tip": (14, 1), "eyes": [],
        "addons": [[(8, 1, "r"), (9, 1, "R"), (9, 2, "r")],
                   [(4, 10, "D"), (5, 11, "L"), (4, 11, "D"), (4, 12, "L"), (5, 12, "D"), (6, 12, "L"),
                    (7, 12, "D"), (8, 12, "L"), (9, 12, "D"), (10, 12, "L"), (11, 12, "D"), (12, 12, "L")]]},
}


# ------------------------------------------------------------------ building the sheets
def _grid(rows):
    return [list(r) for r in rows]


def _rows(g):
    return ["".join(r) for r in g]


def _frames(o, extra=None, eyes=None):
    """The 8 pose frames of an outfit view (extra = addon pixels baked in; eyes = the two eye
    pixels closed on BLINK, none for a back view)."""
    eyes = EYES if eyes is None else eyes
    base = _grid(o["rows"])
    if extra:
        for (x, y, k) in extra:
            if 1 <= x <= 14 and 1 <= y <= 14 and k != ".":
                base[y][x] = k

    def with_legs(which):
        g = [r[:] for r in base]
        if which:
            for i, y in enumerate((13, 14)):
                for x, ch in enumerate(o["legs"][which][i]):
                    if 1 <= x <= 14:
                        g[y][x] = ch
                if extra:          # an addon on the leg rows stays put
                    for (ax, ay, k) in extra:
                        if ay == y and 1 <= ax <= 14 and k != ".":
                            g[y][ax] = k
        return g

    def move_tool(g, dx, dy):
        cells = [(x, y, g[y][x]) for (x, y) in o["tool"] if g[y][x] != "."]
        for (x, y, _) in cells:
            g[y][x] = "."
        for (x, y, k) in cells:
            nx, ny = x + dx, y + dy
            if 0 <= nx <= 15 and 1 <= ny <= 14:
                g[ny][nx] = k
        return g

    idle = with_legs(None)
    fr = [idle, with_legs("walk_a"), with_legs("walk_b")]
    blink = [r[:] for r in idle]
    for (x, y) in eyes:
        blink[y][x] = "S"
    fr.append(blink)
    fr.append(move_tool([r[:] for r in idle], 0, -1 if o["tip"][1] > 1 else 0) if o["tip"][1] > 1 else move_tool([r[:] for r in idle], -1, 0))
    fr.append(move_tool([r[:] for r in idle], 1, 1))
    tx, ty = o["tip"]
    c1 = [r[:] for r in idle]
    c1[ty][tx] = "*"
    c2 = [r[:] for r in c1]
    for (x, y) in ((tx - 1, ty + 1), (tx + 1, ty + 1)):
        if 1 <= x <= 14 and 1 <= y <= 14 and c2[y][x] == ".":
            c2[y][x] = "+"
    fr += [c1, c2]
    return [_rows(f) for f in fr]


def sheets():
    out = []
    for oid, o in OUTFITS.items():
        pal = {".": "transparent", **o["pal"], "*": "white", "+": "gold_hi"}
        for mask in range(4):
            extra, addon_pal = [], {}
            for i, a in enumerate(o["addons"]):
                if mask & (1 << i):
                    extra += a["pixels"]
                    addon_pal.update(a["pal"])
            p = {**pal, **addon_pal}
            names = [o["addons"][i]["name"] for i in range(2) if mask & (1 << i)]
            base_sid = "outfit_" + oid + ("" if mask == 0 else "_a%d" % mask)
            # the side view, then the front ("_s") and back ("_n") views when drawn
            for suffix, view in [("", None)] + [("_" + d, v) for d, v in o.get("views", {}).items()]:
                if view is None:
                    frames = _frames(o, extra)
                else:
                    vextra = []
                    for i in range(len(o["addons"])):
                        if mask & (1 << i):
                            vextra += view["addons"][i]
                    frames = _frames(view, vextra, view["eyes"])
                used = set("".join("".join(f) for f in frames)) - {"."}
                missing = used - set(p)
                assert not missing, (oid, mask, suffix, missing)
                out.append({"id": base_sid + suffix, "category": "characters", "size": 16, "outline": "auto",
                            "notes": o["notes"] + (" Addons: " + ", ".join(names) + "." if names else "")
                            + {"": "", "_s": " Front view.", "_n": " Back view."}[suffix] + " (tools/art/outfit_art.py)",
                            "palette": {".": "transparent", **{k: v for k, v in p.items() if k in used}},
                            "frames": frames})
    return out


def preview(out_png, sc=6):
    from PIL import Image
    pal = json.load(open("art_src/palette.json", encoding="utf-8"))["colors"]
    ss = sheets()
    img = Image.new("RGBA", (8 * (16 * sc + 4) + 8, len(ss) * (16 * sc + 4) + 8), (60, 90, 50, 255))
    for r, d in enumerate(ss):
        for fi, f in enumerate(d["frames"]):
            px = {}
            for y, row in enumerate(f):
                for x, ch in enumerate(row):
                    v = d["palette"][ch]
                    if v != "transparent":
                        v = pal.get(v, v)
                        px[(x, y)] = tuple(int(v[j:j + 2], 16) for j in (1, 3, 5))
            ol = tuple(int(pal["outline"][j:j + 2], 16) for j in (1, 3, 5))
            for y in range(16):
                for x in range(16):
                    c = px.get((x, y))
                    if c is None and any((x + a, y + b) in px for a, b in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                        c = ol
                    if c:
                        for a in range(sc):
                            for b in range(sc):
                                img.putpixel((4 + fi * (16 * sc + 4) + x * sc + a, 4 + r * (16 * sc + 4) + y * sc + b), c + (255,))
    img.save(out_png)
    print("preview ->", out_png)


if __name__ == "__main__":
    if "--preview" in sys.argv:
        preview(sys.argv[sys.argv.index("--preview") + 1])
    elif "--legacy" not in sys.argv:
        # D-091 (2026-10-29): the quest outfits now come from tools/art/outfit_final_art.py, one
        # complete sheet each, without addons. This file stays as the frame builder the Outfit
        # Studio uses (_frames); writing its old addon sheets would bring them back.
        sys.exit("outfit_art.py no longer writes sheets: run tools/art/outfit_final_art.py (or pass --legacy).")
    else:
        for d in sheets():
            json.dump(d, open("art_src/characters/%s.sprite.json" % d["id"], "w", encoding="utf-8", newline="\n"), indent=2)
            print("wrote", d["id"])
