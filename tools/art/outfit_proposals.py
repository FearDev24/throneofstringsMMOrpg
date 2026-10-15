"""Update 3.1.5 — definitive outfit PROPOSALS (docs/OUTFIT_STUDIO.md).

The addon system is being retired: every outfit becomes one complete look (hat or helm,
clothes, cloak, shoulders, accessories, ornaments all drawn in), with its own silhouette and
full animation. This file holds the PROPOSED definitive versions of the five outfits that
have addons today, for the owner's visual approval.

It is isolated from production on purpose:
- it never writes art_src/ or assets/ and the game never reads it;
- it renders review images only, to design/outfit_proposals/;
- the production outfits (tools/art/outfit_art.py, outfits.json) stay as they are until the
  proposals are approved and a migration is authorised.

Each proposal is drawn as three views (side, front "s", back "n") on the 16x16 grid, and the
poses come from the same frame builder as production (outfit_art._frames), so the animations
stay compatible: [IDLE][WALK_A][WALK_B][BLINK][ATTACK_A][ATTACK_B][CAST_A][CAST_B].

Checks run on every build (the build fails if one does not hold):
- colours: DawnBringer-32 only, plus the project's skin / eye anchors (the outline is added);
- dye: no pixel outside the dye channels (wood, metal, skin, eyes, gold...) uses a colour that
  is in a dye channel, so recolouring never touches those materials; the two channels share no
  colour either;
- every pixel inside the 1..14 drawing area (room for the outline).

    PYTHONUTF8=1 python tools/art/outfit_proposals.py
"""
import json, os, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import outfit_art as oa  # noqa: E402  (the production frame builder, read only)

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT = os.path.join(ROOT, "design", "outfit_proposals")
PAL = json.load(open(os.path.join(ROOT, "art_src", "palette.json"), encoding="utf-8"))["colors"]
DB32 = {v.lower() for k, v in PAL.items() if k.startswith("db_")}
ANCHORS = {PAL[k].lower() for k in ("skin_hi", "skin", "skin_lo", "eye")}
OUTLINE = PAL["outline"]


def hexof(name):
    v = PAL.get(name, name)
    return v.lower()


def rgb(h):
    return tuple(int(h[i:i + 2], 16) for i in (1, 3, 5))


PROPOSALS = {}

# Each proposal: name, notes (design intent), pal (letter -> palette name), dye
# {"primary": [letters], "secondary": [letters]}, views {"side", "s", "n"} each with rows (16),
# legs {walk_a, walk_b} (rows 13-14), tool cells, tip, eyes.


# ------------------------------------------------------------------ Huntsman (definitive)
# From the review: the Fur Mantle gives the silhouette its shoulders, the red feather is the
# accent that tells it apart from the Archer and the Ranger; the white feather quill and the
# grey fur (not DB32) go. One feather, a broad boar spear on an ash shaft (bronze: no dye
# channel), the leather vest and belt in the secondary channel only.
PROPOSALS["huntsman"] = {
    "name": "Huntsman",
    "notes": "A forest-green hood trimmed with wolf fur and one red feather, a thick grey wolf-fur mantle over the shoulders, "
             "a leather vest with a gold buckle, green breeches, dark boots and a broad boar spear.",
    "pal": {**oa.SKIN, "h": "db_lime", "g": "db_green", "G": "db_olive",
            "f": "db_steel", "u": "db_mauve", "l": "db_brown", "L": "db_umber", "k": "db_plum",
            "y": "db_yellow", "r": "db_rose", "R": "db_crimson",
            "M": "db_white", "m": "db_ice", "N": "db_slate", "b": "db_bronze", "0": "db_darkolive"},
    "dye": {"primary": ["h", "g", "G"], "secondary": ["l", "L"]},
    "views": {
        "side": {
            #        0123456789abcdef
            "rows": ["................",
                     "..r..hh.....M...",
                     "..Rhhggg....M...",
                     "..hhgggGG..MmN..",
                     "..hgggGGGG..b...",
                     "..ggGGGGGG..b...",
                     "..GffffffG..b...",
                     "..GssesseG..b...",
                     "..GsSsTSsT..b...",
                     ".ffuuTTuuffsbs..",
                     ".fuuLlllLuusb...",
                     "..uLlLyLlLu.b...",
                     "...LlLLlLL..b...",
                     "...gGGGgG...b...",
                     "...kk..kk...0...",
                     "................"],
            "legs": {"walk_a": ["..gGG..GgG..b...", "..kk....kk..0..."],
                     "walk_b": ["...gGGGg....b...", "....kkkk....0..."]},
            "tool": [(12, 1), (12, 2), (11, 3), (12, 3), (13, 3)] + [(12, y) for y in range(4, 15)],
            "tip": (12, 1), "eyes": [(5, 7), (8, 7)]},
        "s": {
            #        0123456789abcdef
            "rows": ["................",
                     "..M.....hh......",
                     "..M....hhgg.r...",
                     "..mN..hhgggGR...",
                     "..b..hggggGGG...",
                     "..b.hggGGGGGG...",
                     "..b.GfffffffG...",
                     "..b.GssessesG...",
                     "..b.GsSsTsSsG...",
                     "..bffuuTTTuuff..",
                     "..bsuLllLllLu.s.",
                     "..b..LLLyLLL....",
                     "..b..gGGgGGg....",
                     "..0..kgG.Ggk....",
                     ".....kk...kk....",
                     "................"],
            "legs": {"walk_a": ["..0..kgG.Ggk....", ".....kk........."],
                     "walk_b": ["..0..kgG.Ggk....", "..........kk...."]},
            "tool": [(2, 1), (2, 2), (2, 3), (3, 3)] + [(2, y) for y in range(4, 14)],
            "tip": (2, 1), "eyes": [(7, 7), (10, 7)]},
        "n": {
            #        0123456789abcdef
            "rows": ["................",
                     "........hh...M..",
                     ".......hhggr.M..",
                     "......hhgggRNm..",
                     ".....hggggGGGb..",
                     "....hggggGGGGb..",
                     "....GggggGGGGb..",
                     "....GgggGGGGGb..",
                     "....GGGGGGGGGb..",
                     "...ffuuuuuuffb..",
                     "...sfuuuuuufsb..",
                     "....LLuuuuLL.b..",
                     "....gGGfuGgG.b..",
                     ".....kgG.Ggk.0..",
                     ".....kk...kk....",
                     "................"],
            "legs": {"walk_a": [".....kgG.Ggk.0..", ".....kk........."],
                     "walk_b": [".....kgG.Ggk.0..", "..........kk...."]},
            "tool": [(13, 1), (13, 2), (12, 3), (13, 3)] + [(13, y) for y in range(4, 14)],
            "tip": (13, 1), "eyes": []},
    },
}


# ------------------------------------------------------------------ Ranger (definitive)
# From the review: the wide-brimmed hat is what sets the Ranger apart from the two green
# hoods (Archer, Huntsman), so it leads: a broad dark brim, a leaf band, and the quiver over
# the shoulder (its fletching above the brim from every side). The cloak goes darker and
# muted (moss and olive). The hat crown is the secondary channel, the staff is never dyed.
PROPOSALS["ranger"] = {
    "name": "Ranger",
    "notes": "A wide-brimmed leather hat with a band of fresh leaves, a long moss-green hooded cloak "
             "with a gold clasp, a quiver of red-fletched arrows on the back, a walking staff with a leaf sprig.",
    "pal": {**oa.SKIN, "b": "db_tan", "B": "db_brown", "o": "db_umber", "k": "db_darkolive",
            "g": "db_moss", "G": "db_olive", "l": "db_lime", "L": "db_green", "y": "db_yellow",
            "R": "db_crimson", "W": "db_white", "u": "db_bronze", "0": "db_night"},
    "dye": {"primary": ["g", "G"], "secondary": ["b", "B"]},
    "views": {
        "side": {
            #        0123456789abcdef
            "rows": ["................",
                     ".....bBB....l...",
                     "....bBBBB..lLl..",
                     "....BBBBB...u...",
                     ".RW.lLlBB...u...",
                     ".oooooooooo.u...",
                     ".oTTTTTTTT..u...",
                     ".oTssesseT..u...",
                     ".oTsSsTSsT..u...",
                     ".o.TgGGgT..sus..",
                     ".oGgGGGgGgGsu...",
                     "..GgGyGGgG..u...",
                     "..gGgGgGgG..u...",
                     "...kkk.kk...u...",
                     "...oo..oo...0...",
                     "................"],
            "legs": {"walk_a": ["..kk...kkk..u...", "..oo....oo..0..."],
                     "walk_b": ["....kkkk....u...", "....oooo....0..."]},
            "tool": [(12, 1), (11, 2), (12, 2), (13, 2)] + [(12, y) for y in range(3, 15)],
            "tip": (12, 1), "eyes": [(5, 7), (8, 7)]},
        "s": {
            #        0123456789abcdef
            "rows": ["................",
                     "..l.....bBB.....",
                     "..Ll...bBBBB....",
                     "..u....BBBBB.W..",
                     "..u...lLlBBB.R..",
                     "..uooooooooooo..",
                     "..u.TTTTTTTTT...",
                     "..u.TssesseST...",
                     "..u.TsSsTsSsT...",
                     "..u..TgGGGgT....",
                     "..usgGgGGGgGgGs.",
                     "..u.GgGyGGGgGG..",
                     "..u.gGgGgGgGGg..",
                     "..0..kkk.kkk....",
                     ".....oo...oo....",
                     "................"],
            "legs": {"walk_a": ["..0..kkk.kkk....", ".....oo........."],
                     "walk_b": ["..0..kkk.kkk....", "..........oo...."]},
            "tool": [(2, 1), (2, 2), (3, 2)] + [(2, y) for y in range(3, 14)],
            "tip": (2, 1), "eyes": [(7, 7), (10, 7)]},
        "n": {
            #        0123456789abcdef
            "rows": ["................",
                     "........bBB..l..",
                     ".......bBBBBlL..",
                     ".......BBBBB.u..",
                     "......lLlBBB.u..",
                     "...oooooooooou..",
                     "....gGGGGGGg.u..",
                     "....WRGGGGGG.u..",
                     "....GoGGGGGG.u..",
                     "....GoGGGGGg.u..",
                     "...sGoGGGGGGsu..",
                     "....GoGgGGGG.u..",
                     "....gGgGgGgG.u..",
                     ".....kkk.kkk.0..",
                     ".....oo...oo....",
                     "................"],
            "legs": {"walk_a": [".....kkk.kkk.0..", ".....oo........."],
                     "walk_b": [".....kkk.kkk.0..", "..........oo...."]},
            "tool": [(13, 1), (12, 2), (13, 2)] + [(13, y) for y in range(3, 14)],
            "tip": (13, 1), "eyes": []},
    },
}


# ------------------------------------------------------------------ Warden (definitive)
# From the review: the red Crest Plume is the strongest mark of the Watch and stays (it becomes
# the secondary dye channel: a plume colour); the Watch Cape stays as a short cape that shows on
# the side and fills the back. The halberd's blade is drawn to one side so it never leaves the
# drawing area when it strikes. Steel is never dyed.
PROPOSALS["warden"] = {
    "name": "Warden",
    "notes": "A steel kettle helm with a red crest plume and cheek guards, steel pauldrons, a blue tabard "
             "with the white crest of the Watch, a short blue cape and a halberd.",
    "pal": {**oa.SKIN, "M": "db_ice", "m": "db_steel", "n": "db_mauve", "N": "db_stone",
            "l": "db_sky", "L": "db_blue", "D": "db_indigo", "w": "db_white",
            "r": "db_rose", "R": "db_crimson", "W": "db_white", "b": "db_tan", "0": "db_umber"},
    "dye": {"primary": ["l", "L", "D"], "secondary": ["r", "R"]},
    "views": {
        "side": {
            #        0123456789abcdef
            "rows": ["................",
                     "...rrMMM....W...",
                     "..Rr.MmmM..WMm..",
                     "..MMMMMMMMM.b...",
                     "..NnnnnnnnN.b...",
                     "..nmmmmmmmn.b...",
                     "..nNNNNNNNn.b...",
                     "..nssesseSn.b...",
                     "..nsSsTSsTn.b...",
                     ".D.TLllLT..sbs..",
                     ".DMmLwlwLMmsb...",
                     ".DnLlwlLLnm.b...",
                     ".DLLwLLwLL..b...",
                     ".DNlLLlLN...b...",
                     "...NN..NN...0...",
                     "................"],
            "legs": {"walk_a": [".DNlL..lLN..b...", "..NN....NN..0..."],
                     "walk_b": [".D.lLLlLN...b...", "....NNNN....0..."]},
            "tool": [(12, 1), (11, 2), (12, 2), (13, 2)] + [(12, y) for y in range(3, 15)],
            "tip": (12, 1), "eyes": [(5, 7), (8, 7)]},
        "s": {
            #        0123456789abcdef
            "rows": ["................",
                     "..W....rRr......",
                     "..MW...rMMr.....",
                     "..b...MMmmmMM...",
                     "..b.MMMMMMMMM...",
                     "..b.nmmmmmmmn...",
                     "..b.nNNNNNNNn...",
                     "..b.nssessesn...",
                     "..b.nsSsTsSsn...",
                     "..b..TLllLLT....",
                     "..bmMLlwlwlLMms.",
                     "..bDnLLwwwLLnD..",
                     "..bDNLlLwLlLND..",
                     "..0..NlL.LlN....",
                     ".....NN...NN....",
                     "................"],
            "legs": {"walk_a": ["..0..NlL.LlN....", ".....NN........."],
                     "walk_b": ["..0..NlL.LlN....", "..........NN...."]},
            "tool": [(2, 1), (2, 2), (3, 2)] + [(2, y) for y in range(3, 14)],
            "tip": (2, 1), "eyes": [(7, 7), (10, 7)]},
        "n": {
            #        0123456789abcdef
            "rows": ["................",
                     "......rRr....W..",
                     ".....rMMMr..WM..",
                     ".....MMmmmMM.b..",
                     "....MMMMMMMMMb..",
                     "....nmmmmmmmnb..",
                     "....nmmmmmmmnb..",
                     "....nmmmmmmmnb..",
                     "....NnnnnnnnNb..",
                     "....DNnnnnnNDb..",
                     "...sMDLLLLLDMb..",
                     "....DLlLLLlLDb..",
                     "....DLLlLlLLDb..",
                     ".....NlL.LlN.0..",
                     ".....NN...NN....",
                     "................"],
            "legs": {"walk_a": [".....NlL.LlN.0..", ".....NN........."],
                     "walk_b": [".....NlL.LlN.0..", "..........NN...."]},
            "tool": [(13, 1), (12, 2), (13, 2)] + [(13, y) for y in range(3, 14)],
            "tip": (13, 1), "eyes": []},
    },
}


# ------------------------------------------------------------------ Thread Weaver (definitive)
# From the review: the robe's light purple and the pink soul thread were the same colour
# (#d77bba), so dyeing one dyed the other; the thread now glows cyan, which also reads far better
# on purple. The Loom Circlet stays (gold, with a cyan gem); the Thread Shawl becomes thread at
# the shoulders, and the scattered stitches become one glowing seam down the robe (scattered
# pixels were noise at 16 px). The spindle-staff is wood and gold, never dyed.
PROPOSALS["thread_weaver"] = {
    "name": "Thread Weaver",
    "notes": "A deep purple hooded robe with a gold circlet set with a cyan gem, glowing cyan soul thread "
             "at the shoulders and down the seam, a white collar, a spindle-staff with a gold whorl.",
    "pal": {**oa.SKIN, "p": "db_pink", "P": "db_purple", "Q": "db_plum", "c": "db_cyan", "C": "db_teal",
            "w": "db_white", "y": "db_yellow", "Y": "db_white", "B": "db_brown", "0": "db_umber"},
    "dye": {"primary": ["p", "P", "Q"], "secondary": ["c", "C"]},
    "views": {
        "side": {
            #        0123456789abcdef
            "rows": ["................",
                     "....pPP.....Y...",
                     "...pPPPP...yYy..",
                     "..pPPPPPP...B...",
                     "..PPPPPPQ...B...",
                     "..PyycyyQ...B...",
                     "..QQQQQQQ...B...",
                     "..QssesseQ..B...",
                     "..QsSsTSsQ..B...",
                     "...TwwwwT..sBs..",
                     ".cPCPPPPCPcsB...",
                     ".pPPcPPPPPp.B...",
                     ".PpPcPPPPPQ.B...",
                     "..PPcPPPPQ..B...",
                     "...QQ..QQ...0...",
                     "................"],
            "legs": {"walk_a": ["..PPcP.PPPQ.B...", "..QQ....QQ..0..."],
                     "walk_b": ["...PcPPPPQ..B...", "....QQQQ....0..."]},
            "tool": [(12, 1), (11, 2), (12, 2), (13, 2)] + [(12, y) for y in range(3, 15)],
            "tip": (12, 1), "eyes": [(5, 7), (8, 7)]},
        "s": {
            #        0123456789abcdef
            "rows": ["................",
                     "..Y.....pPP.....",
                     "..y....pPPPP....",
                     "..B...pPPPPPQ...",
                     "..B..pPPPPPPQ...",
                     "..B.pPPPPPPPQ...",
                     "..B.QyyycyyyQ...",
                     "..B.QssessesQ...",
                     "..B.QsSsTsSsQ...",
                     "..B..TwwwwwT....",
                     "..BscPPPcPPPcs..",
                     "..B.pPPPcPPPp...",
                     "..B.PpPPcPPPQ...",
                     "..0..PPc.PPQ....",
                     ".....QQ...QQ....",
                     "................"],
            "legs": {"walk_a": ["..0..PPc.PPQ....", ".....QQ........."],
                     "walk_b": ["..0..PPc.PPQ....", "..........QQ...."]},
            "tool": [(2, 1), (2, 2)] + [(2, y) for y in range(3, 14)],
            "tip": (2, 1), "eyes": [(7, 7), (10, 7)]},
        "n": {
            #        0123456789abcdef
            "rows": ["................",
                     ".......pPP...Y..",
                     "......pPPPP..y..",
                     ".....pPPPPPQ.B..",
                     ".....pPPPPPPQB..",
                     "....pPPPPPPPQB..",
                     "....yPPPPPPPyB..",
                     "....PPPPPPPQQB..",
                     "....QPPPPPPQQB..",
                     ".....QPPPPQ..B..",
                     "...scPPcPPPcsB..",
                     "....pPPcPPPPpB..",
                     "....PpPcPPPPQB..",
                     ".....PPc.PPQ.0..",
                     ".....QQ...QQ....",
                     "................"],
            "legs": {"walk_a": [".....PPc.PPQ.0..", ".....QQ........."],
                     "walk_b": [".....PPc.PPQ.0..", "..........QQ...."]},
            "tool": [(13, 1), (13, 2)] + [(13, y) for y in range(3, 14)],
            "tip": (13, 1), "eyes": []},
    },
}


# ------------------------------------------------------------------ Herald (definitive)
# From the review: the wings are the Herald's silhouette, so the Second Wings stay and make them
# taller; the Crown of Eyes goes (a row of alternating gold and navy pixels was noise at 16 px):
# a plain gold circlet remains. The staff was gold and fell in the gold dye channel: it is now
# pale steel with the open eye on top, never dyed. The Herald is hidden (not released): its
# outfit and addon quests do not exist yet (docs/OUTFIT_STUDIO.md).
PROPOSALS["herald"] = {
    "name": "Herald",
    "notes": "A white hooded vestment with eyes woven into the cloth, tall pale wings, a gold circlet and "
             "collar, and a pale steel staff crowned by an open eye. In game a soft light surrounds it.",
    "pal": {**oa.SKIN, "w": "db_white", "i": "db_ice", "I": "db_sky", "u": "db_blue", "W": "db_white",
            "n": "db_navy", "y": "db_yellow", "Y": "db_white", "o": "db_bronze",
            "K": "db_ice", "k": "db_steel", "N": "db_stone"},
    "dye": {"primary": ["I", "u"], "secondary": ["y", "o"]},
    "views": {
        "side": {
            #        0123456789abcdef
            "rows": ["................",
                     ".WI..wwwy...K...",
                     ".II.wiwwwi.KnK..",
                     ".IWwwwwwwwi.k...",
                     ".IWwwwwwiiu.k...",
                     ".IWwwiiiiuu.k...",
                     ".IWuyyYyyyo.k...",
                     ".IIusesseSu.k...",
                     ".IuusSsTsSu.k...",
                     "..u.TTyyTT.sks..",
                     "..uwwiInIiwsk...",
                     "..uwiiwyywiik...",
                     "...wInIwwiwik...",
                     "...wiiwiiwi.k...",
                     "...NN..NN...k...",
                     "................"],
            "legs": {"walk_a": ["..wii.wiiw..k...", "..NN....NN..k..."],
                     "walk_b": ["...wiiwiiw..k...", "....NNNN....k..."]},
            "tool": [(12, 1), (11, 2), (12, 2), (13, 2)] + [(12, y) for y in range(3, 15)],
            "tip": (12, 1), "eyes": [(5, 7), (8, 7)]},
        "s": {
            #        0123456789abcdef
            "rows": ["................",
                     "...K....ww...W..",
                     ".WKnK..wwww..IW.",
                     ".WIk..wwwwwi.IW.",
                     ".WIk.wwwwwwiiIW.",
                     ".WIkwwiiiiiiiIW.",
                     ".WIkuyyYyyyyuIW.",
                     ".IIkussessesuII.",
                     ".IukusSsTsSsuuI.",
                     "..uk.TTyyyTT.u..",
                     "..uswiwInIwiwsu.",
                     "...kwiiwyywiiw..",
                     "...kwInIwwInIw..",
                     "...k.wii.iiw....",
                     ".....NN...NN....",
                     "................"],
            "legs": {"walk_a": ["...k.wii.iiw....", ".....NN........."],
                     "walk_b": ["...k.wii.iiw....", "..........NN...."]},
            "tool": [(3, 1), (2, 2), (3, 2), (4, 2)] + [(3, y) for y in range(3, 14)],
            "tip": (3, 1), "eyes": [(7, 7), (10, 7)]},
        "n": {
            #        0123456789abcdef
            "rows": ["................",
                     ".W.......ww.K.W.",
                     ".WI.....wwwKnKW.",
                     ".I.....wwwwwk.I.",
                     ".WI..wwwwwwwkIW.",
                     ".WIIwwwwwwwikIW.",
                     ".WIIiwwwwwwikIW.",
                     ".IIuiwwwwwiikII.",
                     ".Iuuiiwwwiiikuu.",
                     "..uu.TwwwT.sku..",
                     "..u.wiwInIwiku..",
                     "....wiiwwwiik...",
                     "....wInIwInIk...",
                     ".....wii.iiwk...",
                     ".....NN...NN....",
                     "................"],
            "legs": {"walk_a": [".....wii.iiwk...", ".....NN........."],
                     "walk_b": [".....wii.iiwk...", "..........NN...."]},
            "tool": [(12, 1), (11, 2), (12, 2), (13, 2)] + [(12, y) for y in range(3, 14)],
            "tip": (12, 1), "eyes": []},
    },
}


# ------------------------------------------------------------------ building and checks
def view_frames(v):
    return oa._frames({"rows": v["rows"], "legs": v["legs"], "tool": v["tool"], "tip": v["tip"]}, None, v["eyes"])


def check(pid, p):
    errs = []
    pal = {**p["pal"], "*": "db_white", "+": "db_yellow"}
    dye_letters = set(p["dye"].get("primary", [])) | set(p["dye"].get("secondary", []))
    dye_cols = {hexof(pal[k]) for k in dye_letters}
    both = {hexof(pal[k]) for k in p["dye"].get("primary", [])} & {hexof(pal[k]) for k in p["dye"].get("secondary", [])}
    if both:
        errs.append("%s: the primary and secondary dye channels share %s" % (pid, sorted(both)))
    for vid, v in p["views"].items():
        for fi, f in enumerate(view_frames(v)):
            assert len(f) == 16 and all(len(r) == 16 for r in f), (pid, vid, fi, "16x16")
            for y, row in enumerate(f):
                for x, ch in enumerate(row):
                    if ch == ".":
                        continue
                    if not (1 <= x <= 14 and 1 <= y <= 14):
                        errs.append("%s %s f%d: pixel at %d,%d outside 1..14" % (pid, vid, fi, x, y))
                    if ch not in pal:
                        errs.append("%s %s: letter %r has no colour" % (pid, vid, ch)); continue
                    h = hexof(pal[ch])
                    if h not in DB32 and h not in ANCHORS:
                        errs.append("%s: %r = %s is not DawnBringer-32" % (pid, ch, pal[ch]))
                    if ch not in dye_letters and h in dye_cols:
                        errs.append("%s %s: %r (%s) shares a dye colour: the dye would repaint it" % (pid, vid, ch, pal[ch]))
    return sorted(set(errs))


def render(frame, pal, sc, outline=True):
    from PIL import Image
    px = {}
    for y, row in enumerate(frame):
        for x, ch in enumerate(row):
            if ch != ".":
                px[(x, y)] = rgb(hexof(pal[ch]))
    img = Image.new("RGBA", (16 * sc, 16 * sc), (0, 0, 0, 0))
    ol = rgb(OUTLINE)
    for y in range(16):
        for x in range(16):
            c = px.get((x, y))
            if c is None and outline and any((x + a, y + b) in px for a, b in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                c = ol
            if c:
                for a in range(sc):
                    for b in range(sc):
                        img.putpixel((x * sc + a, y * sc + b), c + (255,))
    return img


def current_frames(oid, both):
    """Production frames of an outfit (frame lists per view), with no addon or with both."""
    o = oa.OUTFITS[oid]
    out = {}
    extra = [px for a in o["addons"] for px in a["pixels"]] if both else None
    out["side"] = oa._frames(o, extra)
    for vid, v in o.get("views", {}).items():
        vx = [px for a in v["addons"] for px in a] if both else None
        out[vid] = oa._frames(v, vx, v["eyes"])
    pal = {**o["pal"], "*": "white", "+": "gold_hi"}
    for a in o["addons"]:
        pal.update(a["pal"])
    return out, pal


def board(pid, sc=8):
    """Review board: production without addons, production with both, the proposal; then the
    proposal's eight poses for each view."""
    from PIL import Image, ImageDraw, ImageFont
    p = PROPOSALS[pid]
    pal = {**p["pal"], "*": "db_white", "+": "db_yellow"}
    try:
        f = ImageFont.truetype(r"C:\Windows\Fonts\segoeuib.ttf", 18)
        fs = ImageFont.truetype(r"C:\Windows\Fonts\segoeui.ttf", 14)
    except OSError:
        f = fs = ImageFont.load_default()
    cell = 16 * sc + 12
    W = max(3 * cell + 260, 8 * (16 * 5 + 6) + 140)
    H = 60 + 3 * (cell + 10) + 3 * (16 * 5 + 40) + 20
    img = Image.new("RGB", (W, H), (58, 66, 52))
    d = ImageDraw.Draw(img)
    d.text((12, 10), "%s: atual x proposta definitiva (sem addons)" % p["name"], font=f, fill=(251, 242, 54))
    y = 50
    rows = []
    if pid in oa.OUTFITS:
        for both, label in ((False, "Atual, sem addons"), (True, "Atual, com os dois addons")):
            fr, cpal = current_frames(pid, both)
            rows.append((label, fr, cpal))
    rows.append(("PROPOSTA", {v: view_frames(p["views"][v]) for v in p["views"]}, pal))
    for label, fr, rp in rows:
        d.text((12, y + cell // 2 - 10), label, font=fs, fill=(255, 255, 255))
        for i, vid in enumerate(("s", "side", "n")):
            if vid in fr:
                im = render(fr[vid][0], rp, sc)
                img.paste(im, (250 + i * cell, y), im)
        y += cell + 10
    d.text((250, 40), "frente                         lado                          costas", font=fs, fill=(220, 220, 220))
    for vid, label in (("s", "frente"), ("side", "lado"), ("n", "costas")):
        if vid not in p["views"]:
            continue
        d.text((12, y + 30), "proposta, %s" % label, font=fs, fill=(255, 255, 255))
        for i, fr in enumerate(view_frames(p["views"][vid])):
            im = render(fr, pal, 5)
            img.paste(im, (140 + i * (16 * 5 + 6), y), im)
        y += 16 * 5 + 40
    os.makedirs(OUT, exist_ok=True)
    img.save(os.path.join(OUT, "%s_board.png" % pid))
    return img


def _font(size, bold=False):
    from PIL import ImageFont
    try:
        return ImageFont.truetype(r"C:\\Windows\\Fonts\\%s.ttf" % ("segoeuib" if bold else "segoeui"), size)
    except OSError:
        return ImageFont.load_default()


def lineup(sc=4):
    """All nine outfits as the collection would look: the four base outfits as they are, the five
    proposals; front, side and back, on four of the game's grounds."""
    from PIL import Image, ImageDraw
    looks = []
    for oid in ("warrior", "archer", "mage", "cleric"):
        sid = oid
        fr = {}
        for vid, suf in (("s", "_s"), ("side", ""), ("n", "_n")):
            im = Image.open(os.path.join(ROOT, "assets", "characters", sid + suf + ".png")).convert("RGBA")
            fr[vid] = im.crop((0, 0, 16, 16))
        looks.append((oid.capitalize(), "base (sem mudanca)", fr))
    for pid, p in PROPOSALS.items():
        pal = {**p["pal"], "*": "db_white", "+": "db_yellow"}
        looks.append((p["name"], "PROPOSTA", {v: render(view_frames(p["views"][v])[0], pal, 1) for v in ("s", "side", "n")}))
    grounds = [("grass", "grama"), ("fort_stone", "pedra"), ("peat_floor", "turfa"), ("sanctum_floor", "Santuario")]
    cw = 3 * 16 * sc + 24
    W = 130 + len(looks) * cw
    H = 70 + len(grounds) * (16 * sc + 34)
    img = Image.new("RGB", (W, H), (36, 32, 44))
    d = ImageDraw.Draw(img)
    for i, (n, tag, _) in enumerate(looks):
        d.text((130 + i * cw, 8), n, font=_font(16, True), fill=(251, 242, 54) if tag == "PROPOSTA" else (230, 230, 230))
        d.text((130 + i * cw, 30), tag, font=_font(12), fill=(200, 200, 200))
    y = 60
    for gid, glabel in grounds:
        g = Image.open(os.path.join(ROOT, "assets", "tiles", gid + ".png")).convert("RGBA")
        strip = Image.new("RGBA", ((W - 130) // sc + 16, 16 + 8))
        for x in range(0, strip.width, 16):
            strip.paste(g, (x, 0))
            strip.paste(g, (x, 16))
        strip = strip.resize((strip.width * sc, strip.height * sc), Image.NEAREST)
        img.paste(strip.crop((0, 0, W - 130, 16 * sc + 24)), (130, y))
        d.text((10, y + 16 * sc // 2), glabel, font=_font(14), fill=(230, 230, 230))
        for i, (_, _, fr) in enumerate(looks):
            for j, vid in enumerate(("s", "side", "n")):
                im = fr[vid].resize((16 * sc, 16 * sc), Image.NEAREST)
                img.paste(im, (130 + i * cw + j * (16 * sc + 2), y + 12), im)
        y += 16 * sc + 34
    img.save(os.path.join(OUT, "_colecao_nos_chaos.png"))


def dye_grid(sc=4):
    """Each proposal in the twelve colours of outfits.json, primary then secondary channel, the
    same shade-for-shade swap as the dye shader: wood, metal and skin must not change."""
    from PIL import Image, ImageDraw
    cols = json.load(open(os.path.join(ROOT, "resources", "data", "outfits.json"), encoding="utf-8"))["colors"]
    rows = [(pid, part) for pid in PROPOSALS for part in ("primary", "secondary") if PROPOSALS[pid]["dye"].get(part)]
    cell = 16 * sc + 8
    W = 220 + (len(cols) + 1) * cell
    H = 40 + len(rows) * (cell + 4)
    img = Image.new("RGB", (W, H), (40, 36, 48))
    d = ImageDraw.Draw(img)
    d.text((220, 10), "Original", font=_font(12), fill=(230, 230, 230))
    for i, c in enumerate(cols):
        d.text((220 + (i + 1) * cell, 10), c["name"], font=_font(12), fill=(230, 230, 230))
    y = 34
    for pid, part in rows:
        p = PROPOSALS[pid]
        d.text((8, y + cell // 2 - 8), "%s - %s" % (p["name"], "principal" if part == "primary" else "secundaria"), font=_font(14, True), fill=(251, 242, 54))
        letters = p["dye"][part]
        frame = view_frames(p["views"]["s"])[0]
        for k in range(len(cols) + 1):
            pal = {**p["pal"], "*": "db_white", "+": "db_yellow"}
            if k > 0:
                shades = cols[k - 1]["shades"]
                src = [hexof(p["pal"][ch]) for ch in letters]
                # the shader matches colours, light to dark: map each channel colour to a shade
                order = sorted(set(src), key=lambda h: -sum(rgb(h)))
                for ch in letters:
                    pal[ch] = shades[min(order.index(hexof(p["pal"][ch])), len(shades) - 1)]
            im = render(frame, pal, sc)
            img.paste(im, (220 + k * cell, y), im)
        y += cell + 4
    img.save(os.path.join(OUT, "_cores_das_propostas.png"))


def build():
    bad = []
    for pid, p in PROPOSALS.items():
        bad += check(pid, p)
    if bad:
        print("\n".join(bad))
        sys.exit(1)
    os.makedirs(OUT, exist_ok=True)
    from PIL import Image
    for pid, p in PROPOSALS.items():
        pal = {**p["pal"], "*": "db_white", "+": "db_yellow"}
        # the three sheets at 1x (what the game would load) and a 6x review sheet
        rows = []
        for vid in [v for v in ("s", "side", "n") if v in p["views"]]:
            fr = view_frames(p["views"][vid])
            sheet = Image.new("RGBA", (16 * 8, 16), (0, 0, 0, 0))
            for i, f in enumerate(fr):
                sheet.paste(render(f, pal, 1), (16 * i, 0))
            sheet.save(os.path.join(OUT, "%s_%s.png" % (pid, vid)))
            rows.append(fr)
        board(pid)
        print("built", pid)
    lineup()
    dye_grid()
    return PROPOSALS


if __name__ == "__main__":
    build()
