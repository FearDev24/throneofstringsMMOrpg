"""Corrupted Swamp creatures (Update 3.0, D-089): monster sheets and corpses for
art_src/monsters and art_src/effects, drawn with the monster_art kit (lit ellipses, light from
the top-left, auto 1-px outline, the 7-frame sheet [IDLE][WALK_A][WALK_B][IDLE_B][PASS_1]
[PASS_2][ATTACK]).

    PYTHONUTF8=1 python tools/art/swamp_monster_art.py [ids...] [--preview out.png]

Every creature reads by its SILHOUETTE first (STRINGS_ART_DIRECTION_GUIDE.md):
  spawnling           low and small, a tadpole tail          fen_spitter      tall and thin, long legs, throat sac
  sporecap            a big cap on stubby feet               rootbound_shambler  hunched trunk, dangling root arms
  peat_crawler        long and flat, segmented, mandibles    mirelight_wisp   a green flame on a tail of mist
  venomtongue_toad    a wide dark toad, black tongue         brood_keeper     a toad under a mound of eggs
  drowned_sentry      a big round shield and a helm          drowned_chanter  a tall hood and a lantern-censer
  blightroot_colossus (32x32) a walking hill of roots with a glowing heart
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
os.chdir(os.path.dirname(os.path.dirname(HERE)))
import monster_art as M  # noqa: E402
from monster_art import Cv, sprite, sheet, ORDER, corpse, ICHOR  # noqa: E402

IDS = []


def reg(sid, pal, fn, notes, size=16):
    sprite(sid, pal, sheet({p: fn(p) for p in ORDER}), notes, size=size)
    IDS.append(sid)


STEP = {"idle": 0, "idle_b": 0, "walk_a": -1, "walk_b": 1, "pass_a": 0, "pass_b": 0, "attack": 0}


# ------------------------------------------------------------------ spawnling (easy, melee)
SPAWN = {"g": "db_lime", "G": "db_green", "D": "db_olive", "K": "db_darkolive", "y": "db_peach", "Y": "db_tan",
         "e": "db_crimson", "m": "db_plum", "w": "db_ice", "t": "db_teal"}


def spawnling(pose):
    c = Cv(16)
    s = STEP[pose]
    # tadpole tail behind (not finished turning into a toad)
    c.poly([(2, 10), (6, 9.5), (6, 12.5), (1 + s * 0.5, 13)], "D")
    c.line(1, 11 + (1 if pose in ("walk_a", "pass_b") else 0), 4, 11, "t")
    c.ell(8.5, 11.2, 4.4, 2.8, "gGDK")                 # squat body, low to the ground
    c.ell(11.6, 9.6, 2.9, 2.5, "gGDK")                 # big head
    c.ell(11.8, 12.4, 2.4, 0.9, "yY")                  # pale throat
    c.stamp(11, 7, ["ee", "eK"])                        # red eyes of the brood
    c.stamp(12, 10, ["mmm"])                           # wide mouth
    c.px(7, 9, "w")                                    # a pearl-white spot of the Matriarch
    legs = {"idle": ["....KD...DK.....", ".....K...K......"],
            "idle_b": ["....KD...DK.....", ".....K...K......"],
            "walk_a": ["...KD.....DK....", "...K.......K...."],
            "walk_b": [".....KD.DK......", "......K.K......."],
            "pass_a": ["....KD..DK......", "....K....K......"],
            "pass_b": [".....KD..DK.....", ".....K....K....."],
            "attack": ["....KD....DK....", ".....K.....K...."]}[pose]
    c.stamp(0, 14, legs)
    if pose == "idle_b":
        c.ell(12.0, 12.2, 2.6, 1.2, "yY")
    if pose == "attack":
        c.move(7, 14, 6, 16, 1, 0, smear=True)
        c.stamp(12, 10, ["mmmm"])
        c.stamp(13, 11, ["mKm"])
    return c.rows()


reg("spawnling", SPAWN, spawnling,
    "Spawnling (swamp, easy, fast melee): a half-grown toad of the Matriarch's brood, low and small, lime "
    "lit from the top-left to olive, still dragging a teal-edged tadpole tail, big red eyes, a pearl-white spot "
    "on the back. Walk: the tail flicks; attack: lunges with the mouth open.")


# ------------------------------------------------------------------ fen spitter (ranged, venom)
# Art review 2026-10-22 (rule 1): one value step up off the marsh grass
SPIT = {"g": "db_lime", "G": "db_green", "D": "db_olive", "K": "db_charcoal", "o": "db_orange", "O": "db_bronze",
        "y": "db_yellow", "l": "db_lime", "t": "db_tan", "T": "db_brown", "e": "db_yellow", "k": "outline"}


def fen_spitter(pose):
    c = Cv(16)
    # long thin legs (the silhouette is tall and spindly)
    legs = {"idle": [(6, 9, 6, 15), (9, 9, 10, 15)], "idle_b": [(6, 9, 6, 15), (9, 9, 10, 15)],
            "walk_a": [(6, 9, 4, 15), (9, 9, 11, 15)], "walk_b": [(6, 9, 8, 15), (9, 9, 8, 15)],
            "pass_a": [(6, 9, 5, 15), (9, 9, 10, 15)], "pass_b": [(6, 9, 7, 15), (9, 9, 9, 15)],
            "attack": [(6, 9, 5, 15), (9, 9, 11, 15)]}[pose]
    for (x0, y0, x1, y1) in legs:
        c.line(x0, y0, x1, y1, "D")
        c.px(x1 + 1, y1, "D")
    c.line(1, 6, 5, 8, "G")                           # long tail kept up for balance
    c.px(1, 5, "D")
    c.ell(7.4, 7.6, 3.6, 2.2, "gGDK")                  # slim body
    c.line(9, 6, 11, 3, "G")                           # long neck
    c.line(10, 6, 12, 3, "D")
    c.ell(12.6, 2.6, 2.4, 1.6, "gGDK")                 # narrow head
    c.px(12, 2, "e")
    c.px(14, 3, "K")                                  # nostril and eye
    c.ell(11.6, 5.4, 1.4, 1.4, "oO")                  # orange throat sac full of venom
    for x in (5, 7, 9):
        c.px(x, 5, "t")                                # frill spines along the back
    if pose == "idle_b":
        c.ell(11.6, 5.6, 1.8, 1.6, "yo")              # the sac swells
    if pose == "attack":
        c.stamp(13, 3, ["...", "lll", ".l."])         # venom spat forward
        c.px(15, 4, "l")
        c.ell(11.6, 5.4, 1.0, 1.0, "O")
    return c.rows()


reg("fen_spitter", SPIT, fen_spitter,
    "Fen Spitter (swamp, ranged, venom): a long-legged marsh lizard, tall and spindly, green lit from the "
    "top-left to olive, tail held up, a long neck and narrow head, an orange throat sac full of venom and tan "
    "frill spines. Idle: the sac swells; attack: spits lime venom.")


# ------------------------------------------------------------------ sporecap (support)
CAP = {"P": "db_pink", "p": "db_purple", "q": "db_plum", "w": "db_peach", "W": "db_white", "t": "db_tan", "T": "db_brown",
       "c": "db_cyan", "C": "db_teal", "l": "db_lime", "K": "db_night", "e": "db_lime"}


def sporecap(pose):
    c = Cv(16)
    s = STEP[pose]
    feet = {"idle": ["....TT..TT......", "...KKK..KKK....."], "idle_b": ["....TT..TT......", "...KKK..KKK....."],
            "walk_a": ["...TT....TT.....", "..KKK....KKK...."], "walk_b": [".....TTTT.......", ".....KKKK......."],
            "pass_a": ["....TT.TT.......", "...KKK.KKK......"], "pass_b": [".....TT.TT......", "....KKK.KKK....."],
            "attack": ["...TT....TT.....", "..KKK....KKK...."]}[pose]
    c.stamp(0, 13, feet)
    c.rect(6, 8, 9, 12, "w")                          # pale stalk body
    c.rect(9, 8, 9, 12, "t")
    c.stamp(6, 10, ["K.K"])                           # little dark eyes on the stalk
    c.px(7, 11, "q")
    c.ell(7.8, 5.0, 6.6, 3.8, "PpqK", keep=lambda x, y: y <= 7)   # the big cap
    c.rect(2, 7, 13, 7, "C")                          # glowing gills under the cap
    for x in (3, 6, 9, 12):
        c.px(x, 7, "c")
    for (x, y) in ((5, 3), (9, 2), (11, 4), (4, 5)):
        c.px(x, y, "W")                               # white spots
    if pose == "idle_b":
        for (x, y) in ((2, 1), (13, 0), (7, 0)):
            c.px(x, y, "l")                            # spores puffing up
    if pose == "attack":
        for (x, y) in ((1, 3), (14, 2), (12, 0), (3, 0), (8, 1)):
            c.px(x, y, "l")
        c.move(0, 8, 0, 16, 0, 1, smear=True)
    return c.rows()


reg("sporecap", CAP, sporecap,
    "Sporecap (swamp, support): a walking toadstool, a wide pink-to-plum cap lit from the top-left with white "
    "spots and glowing teal gills, a pale stalk body with small dark eyes, stubby feet. Idle and attack: lime "
    "spores puff out of the cap.")


# ------------------------------------------------------------------ rootbound shambler (resistant melee)
ROOT = {"t": "db_tan", "b": "db_brown", "u": "db_umber", "q": "db_plum", "K": "db_night", "g": "db_moss", "G": "db_olive",
        "e": "db_lime", "E": "db_green", "k": "outline"}


def rootbound(pose):
    c = Cv(16)
    s = STEP[pose]
    legs = {"idle": ["....ub...bu.....", "...uu.....uu...."], "idle_b": ["....ub...bu.....", "...uu.....uu...."],
            "walk_a": ["...ub.....bu....", "..uu.......uu..."], "walk_b": [".....ub.bu......", "....uu...uu....."],
            "pass_a": ["....ub..bu......", "...uu....uu....."], "pass_b": [".....ub..bu.....", "....uu....uu...."],
            "attack": ["...ub.....bu....", "..uu.......uu..."]}[pose]
    c.stamp(0, 14, legs)
    # a hunched trunk (wider than tall at the shoulders)
    c.poly([(4, 6), (11, 5), (11, 9), (10, 14), (6, 14), (5, 10)], "b")
    c.poly([(4, 6), (8, 5), (7, 9), (5, 10)], "t")     # lit top-left bark
    c.poly([(10, 7), (11, 9), (10, 14), (9, 14)], "u")  # shaded right
    for y in (8, 10, 12):
        c.px(6 + (y % 3), y, "u")                       # bark grooves
        c.px(9, y + 1, "q")
    c.ell(7.5, 3.6, 3.0, 2.4, "tbuq")                 # knotted head sunk between the shoulders
    c.rect(5, 1, 9, 1, "g")                           # moss on the head
    c.px(6, 0, "G"); c.px(8, 0, "g")
    c.stamp(6, 3, ["e.e"])                            # lime eyes in the knots
    # long dangling root arms (the silhouette's signature)
    arm_l = [(4, 6), (2, 7), (1, 10), (1, 13)]
    arm_r = [(11, 6), (13, 7), (14, 10), (14, 13)] if pose != "attack" else [(11, 6), (13, 6), (15, 7), (15, 8)]
    for pts, col in ((arm_l, "u"), (arm_r, "b")):
        for a, b2 in zip(pts, pts[1:]):
            c.line(a[0], a[1], b2[0], b2[1], col)
    if pose == "idle_b":
        c.px(1, 15, "u"); c.px(15, 15, "u")            # root tips dig in
    if pose == "attack":
        c.stamp(13, 9, ["..u", ".uu", "uu."])          # roots lash forward
    return c.rows()


reg("rootbound_shambler", ROOT, rootbound,
    "Rootbound Shambler (swamp, resistant melee): roots that took a corpse's shape, a hunched bark trunk "
    "lit tan on the top-left and sinking to umber and plum, a knotted head sunk between the shoulders with moss "
    "and lime eyes, long root arms dangling to the ground. Attack: the roots lash forward.")


# ------------------------------------------------------------------ peat crawler (cave melee)
CRAWL = {"h": "db_steel", "b": "db_mauve", "B": "db_slate", "u": "db_charcoal", "q": "db_night", "K": "db_night",
         "e": "db_orange", "m": "db_steel", "k": "outline"}


def peat_crawler(pose):
    c = Cv(16)
    wig = {"idle": 0, "idle_b": 0, "walk_a": 1, "walk_b": -1, "pass_a": 0, "pass_b": 0, "attack": 0}[pose]
    # five chitin plates, long and flat (low silhouette across the whole frame)
    for i, cx in enumerate((2.4, 5.0, 7.6, 10.2)):
        cy = 10.6 + (wig if i % 2 else -wig) * 0.5 - (0.6 if i in (1, 2) else 0)
        c.ell(cx, cy, 1.6, 2.6 - abs(i - 1.5) * 0.3, "hbBu")
        c.px(int(cx) - 1, int(cy) - 2, "h")
    for x in (3, 6, 8):                                # dark seams between the plates
        for y in range(8, 14):
            if c.get(x, y) not in (".",):
                c.px(x, y, "q")
    c.ell(12.8, 10.8, 2.0, 2.0, "bBuq")                # head plate
    c.px(12, 10, "e")                                  # small orange eye
    if pose == "attack":
        c.stamp(13, 9, ["..mm", ".m..", "....", ".m..", "..mm"])   # mandibles wide open
    else:
        c.stamp(14, 10, ["mm", ".m", "mm"])            # mandibles closed
    shift = 1 if pose in ("walk_a", "pass_a") else 0
    for i, x in enumerate((1, 3, 5, 7, 9, 11)):
        y = 14 if (i + shift) % 2 else 13
        c.px(x, y, "K"); c.px(x - 1 if (i + shift) % 2 else x + 1, 14, "K")   # six pairs of short legs
    if pose == "idle_b":
        c.move(0, 9, 0, 11, 0, 1)
    return c.rows()


reg("peat_crawler", CRAWL, peat_crawler,
    "Peat Crawler (cave, melee): a plated larva as long as a man, low and long across the frame, five "
    "bronze chitin plates lit tan at the top-left sinking to umber, a plum-shaded head plate with a small orange "
    "eye and steel mandibles, many short legs. Walk: the plates ripple; attack: the mandibles snap open.")


# ------------------------------------------------------------------ mirelight wisp (ranged energy)
WISPG = {"w": "db_white", "l": "db_lime", "g": "db_green", "t": "db_teal", "T": "db_charcoal", "n": "db_night",
         "s": "db_steel", "S": "db_mauve"}


def mirelight(pose):
    c = Cv(16)
    sway = {"idle": 0, "idle_b": 0, "walk_a": -1, "walk_b": 1, "pass_a": 0, "pass_b": 0, "attack": 0}[pose]
    # a tail of marsh mist that touches the ground (it never floats)
    c.poly([(6, 10), (10, 10), (9 + sway, 13), (8.4 + sway, 14.9), (7.6 + sway, 14.9), (6.6, 13)], "S")
    c.poly([(7, 10), (9, 10), (8.4 + sway, 13), (7.9, 14.4)], "s")
    # the flame: a teardrop pointing up, flickering at the tip
    tip = {"idle": 1, "idle_b": 0, "walk_a": 2, "walk_b": 1, "pass_a": 1, "pass_b": 2, "attack": 0}[pose]
    c.poly([(8 + (tip - 1), 0), (12, 6), (11, 10), (5, 10), (4, 6)], "g")
    c.poly([(8 + (tip - 1), 1), (10, 6), (9.5, 9), (6.5, 9), (6, 6)], "l")
    c.ell(8.0, 7.0, 1.6, 1.8, "wl")                   # white-hot core
    c.stamp(6, 6, ["n...n"])                          # hollow eyes
    c.px(4, 7, "t"); c.px(12, 7, "t")                 # cold teal edges
    if pose == "attack":
        c.stamp(12, 3, ["..w", ".ll", "lg."])         # a flare thrown forward
        c.px(14, 2, "l")
    return c.rows()


reg("mirelight_wisp", WISPG, mirelight,
    "Mirelight Wisp (cave, ranged energy): a will-o'-wisp, a teardrop of lime and green marsh fire lit "
    "white-hot at the core, cold teal edges and hollow eyes, standing on a mauve tail of mist that touches the "
    "ground. The flame tip flickers; attack: a flare thrown forward.")


# ------------------------------------------------------------------ venomtongue toad (venomous melee)
VTOAD = {"g": "db_steel", "G": "db_mauve", "D": "db_purple",   # Art Pass 3.1: one value step up off the flagstones (A6)
         "K": "db_night", "y": "db_moss", "Y": "db_darkolive",
         "e": "db_yellow", "m": "db_black", "l": "db_lime", "L": "db_green", "w": "db_mauve"}


def venomtongue(pose):
    c = Cv(16)
    c.ell(6.8, 10.6, 5.8, 3.8, "gGDK")                # wide heavy body (fills the frame)
    c.ell(11.6, 9.4, 3.4, 2.9, "gGDK")
    c.ell(11.8, 12.4, 2.8, 1.1, "yY")                 # sickly olive throat
    c.ell(10.8, 6.6, 1.7, 1.5, "gGD")
    c.stamp(10, 6, ["ee", "eK"])
    c.stamp(12, 10, ["mmmm"])
    for (x, y) in ((3, 8), (5, 7), (7, 8), (2, 10), (6, 10)):
        c.px(x, y, "l")                                # glowing venom warts
    c.ell(3.6, 12.0, 2.8, 2.2, "gGDK")
    legs = {"idle": ["..KDDDD...DDK...", "................"], "idle_b": ["..KDDDD...DDK...", "................"],
            "walk_a": [".KDDD......DDK..", "................"], "walk_b": ["...KDDDD.DDK....", "................"],
            "pass_a": ["..KDDD....DDK...", "................"], "pass_b": ["...KDDD...DDK...", "................"],
            "attack": ["..KDDDD....DDK..", "................"]}[pose]
    c.stamp(0, 14, legs)
    c.px(13, 13, "L")                                  # venom dripping from the jaw
    if pose == "idle_b":
        c.px(13, 14, "l")
    if pose == "attack":
        c.move(5, 14, 8, 16, 1, 0, smear=True)
        c.stamp(12, 10, ["mmmm"])
        c.stamp(13, 11, ["mmm"])
        c.px(15, 11, "m"); c.px(15, 12, "l")          # the black tongue whips out
    return c.rows()


reg("venomtongue_toad", VTOAD, venomtongue,
    "Venomtongue Toad (cave, venomous melee): a toad the size of a calf, wide and heavy across the frame, "
    "slate lit from the top-left sinking to purple and plum, glowing lime venom warts, a sickly olive throat, "
    "yellow eyes, venom dripping from the jaw. Attack: the black tongue whips out.")


# ------------------------------------------------------------------ brood keeper (special, summons)
BROOD = {"g": "db_moss", "G": "db_olive", "D": "db_darkolive", "K": "db_charcoal", "y": "db_peach", "Y": "db_tan",
         "e": "db_crimson", "m": "db_plum", "j": "db_steel", "J": "db_mauve", "o": "db_charcoal", "w": "db_white"}


def brood_keeper(pose):
    c = Cv(16)
    c.ell(7.6, 11.4, 5.4, 3.2, "gGDK")                # bloated body
    c.ell(12.0, 10.4, 2.8, 2.4, "gGDK")
    c.ell(12.2, 12.8, 2.2, 0.9, "yY")
    c.stamp(12, 8, ["eK"])
    c.stamp(12, 11, ["mmm"])
    # a mound of eggs carried on the back (taller silhouette than any toad)
    c.ell(6.4, 7.6, 4.6, 3.2, "jJJo")                 # the jelly that holds the eggs together
    eggs = [(3, 7), (5, 6), (7, 6), (9, 7), (4, 5), (6, 4), (8, 5), (6, 8)]
    for (x, y) in eggs:
        c.px(x, y, "w"); c.px(x + 1, y, "j"); c.px(x, y + 1, "j"); c.px(x + 1, y + 1, "o")   # lit egg, dark spawn
    legs = {"idle": ["...KDDD..DDK....", "................"], "idle_b": ["...KDDD..DDK....", "................"],
            "walk_a": ["..KDDD....DDK...", "................"], "walk_b": ["....KDDDDDK.....", "................"],
            "pass_a": ["...KDD...DDK....", "................"], "pass_b": ["....KDDD.DDK....", "................"],
            "attack": ["..KDDD.....DDK..", "................"]}[pose]
    c.stamp(0, 14, legs)
    if pose == "idle_b":
        c.px(6, 4, "j"); c.px(6, 3, "w")              # an egg twitches
    if pose == "attack":
        c.stamp(12, 11, ["mmmm"])
        c.move(10, 14, 9, 16, 1, 0, smear=True)
    return c.rows()


reg("brood_keeper", BROOD, brood_keeper,
    "Brood Keeper (dungeon, special: calls its brood): a bloated toad matron moss-green lit from the top-left, "
    "carrying a tall mound of pale eggs on her back with dark spawn inside, crimson eyes, peach throat. Idle: "
    "an egg twitches; attack: lunges with the mouth open.")


# ------------------------------------------------------------------ drowned sentry (resistant melee)
SENT = {"s": "db_steel", "S": "db_mauve", "n": "db_stone", "N": "db_charcoal", "t": "db_teal", "T": "db_olive",
        "e": "db_cyan", "K": "db_night", "b": "db_brown", "B": "db_umber", "g": "db_moss", "w": "db_ice"}


def drowned_sentry(pose):
    c = Cv(16)
    legs = {"idle": [".....NN.NN......", "....NNN.NNN....."], "idle_b": [".....NN.NN......", "....NNN.NNN....."],
            "walk_a": ["....NN...NN.....", "...NNN...NNN...."], "walk_b": ["......NNNN......", "......NNNNN....."],
            "pass_a": [".....NN.NN......", "....NNN.NNN....."], "pass_b": ["......NN.NN.....", ".....NNN.NNN...."],
            "attack": ["....NN...NN.....", "...NNN...NNN...."]}[pose]
    c.stamp(0, 14, legs)
    c.rect(5, 7, 10, 13, "S")                         # waterlogged mail
    c.rect(5, 7, 6, 13, "s")
    c.rect(10, 7, 10, 13, "n")
    for y in (9, 11):
        c.rect(5, y, 10, y, "n")                       # mail rows
    c.ell(7.8, 4.2, 3.0, 2.8, "ssSn")                 # helm
    c.rect(5, 4, 10, 4, "N")                          # visor slit
    c.px(7, 4, "e"); c.px(9, 4, "e")                  # drowned blue light behind the visor
    c.px(6, 2, "t"); c.px(9, 2, "t")                  # verdigris
    # the big round shield on its left (the silhouette's signature)
    c.ell(4.0, 9.6, 3.2, 3.8, "tTNK")
    c.px(3, 8, "w"); c.px(4, 9, "s")                  # boss of the shield
    # a short spear on the right
    sp = [(12, 3), (12, 13)] if pose != "attack" else [(11, 8), (15, 8)]
    c.line(sp[0][0], sp[0][1], sp[1][0], sp[1][1], "b")
    tip = (12, 2) if pose != "attack" else (15, 7)
    c.px(tip[0], tip[1], "w"); c.px(tip[0], tip[1] + 1 if pose != "attack" else tip[1] + 2, "s")
    c.px(8, 13, "g"); c.px(6, 12, "g")                # weed hanging off the mail
    if pose == "idle_b":
        c.px(7, 4, "t"); c.px(9, 4, "t")              # the light in the visor dims
    return c.rows()


reg("drowned_sentry", SENT, drowned_sentry,
    "Drowned Sentry (ruins, resistant melee): a guard of the drowned abbey in waterlogged mail, a steel helm "
    "with verdigris and a cold cyan light behind the visor slit, a big round teal-green shield on its left (its "
    "signature), a short spear, weed hanging off the mail. Attack: the spear thrusts forward.")


# ------------------------------------------------------------------ drowned chanter (support ranged)
CHANT = {"r": "db_mauve", "R": "db_slate", "q": "db_stone",   # Art Pass 3.1: one value step up off the flagstones (A6)
          "K": "db_night", "t": "db_teal", "c": "db_cyan",
         "w": "db_white", "b": "db_bronze", "B": "db_brown", "f": "db_mauve", "g": "db_olive"}


def drowned_chanter(pose):
    c = Cv(16)
    hem = {"idle": "....rRRRRq......", "idle_b": "....rRRRRq......", "walk_a": "...rRRRRRq......",
           "walk_b": ".....rRRRRq.....", "pass_a": "....rRRRRq......", "pass_b": ".....rRRRq......",
           "attack": "...rRRRRRq......"}[pose]
    c.poly([(5, 4), (10, 4), (11, 14), (4, 14)], "R")  # tall robe (narrow and high silhouette)
    c.poly([(5, 4), (7, 4), (6, 14), (4, 14)], "r")
    c.poly([(9, 6), (10, 4), (11, 14), (9, 14)], "q")
    c.stamp(0, 14, [hem, "....KK..KK......"])
    c.ell(7.4, 3.2, 2.8, 2.8, "rRqK", keep=lambda x, y: y <= 5)   # a deep pointed hood
    c.px(7, 0, "r"); c.px(7, 1, "r")
    c.rect(6, 3, 8, 4, "K")                            # no face in the hood
    c.px(6, 3, "t"); c.px(8, 3, "t")                   # two teal points of light
    c.rect(6, 9, 9, 9, "g")                            # a weed sash
    # a lantern-censer on a chain held out to the right
    cy = 9 if pose != "attack" else 6
    c.line(10, 7, 12, cy - 1, "b")
    c.rect(12, cy, 14, cy + 2, "B")
    c.px(13, cy + 1, "c"); c.px(12, cy, "b")
    if pose == "idle_b":
        c.px(13, cy + 1, "w")                          # the censer glows brighter
    if pose == "attack":
        c.px(15, cy - 1, "c"); c.px(15, cy, "t")
    return c.rows()


reg("drowned_chanter", CHANT, drowned_chanter,
    "Drowned Chanter (ruins, support caster): a drowned brother of the abbey, a tall narrow slate robe lit "
    "from the top-left, a deep pointed hood with no face and two teal points of light, a weed sash, a bronze "
    "lantern-censer with a cyan glow held out on a chain. Attack: the censer swings up, flaring.")


# ------------------------------------------------------------------ blightroot colossus (32x32 special)
COL = {"t": "db_tan", "b": "db_brown", "u": "db_umber", "q": "db_plum", "K": "db_night", "v": "db_purple",
       "V": "db_pink", "l": "db_lime", "L": "db_green", "s": "db_mauve", "S": "db_stone", "k": "outline"}


def colossus(pose):
    c = Cv(32)
    feet = {"idle": [(5, 11), (19, 25)], "idle_b": [(5, 11), (19, 25)], "walk_a": [(2, 8), (21, 27)],
            "walk_b": [(8, 14), (16, 22)], "pass_a": [(4, 10), (19, 25)], "pass_b": [(6, 12), (18, 24)],
            "attack": [(4, 10), (21, 27)]}[pose]
    for (x0, x1) in feet:                              # root feet spreading on the ground
        c.rect(x0, 27, x1, 29, "u")
        c.rect(x0, 27, x1, 27, "b")
        for x in range(x0, x1 + 1, 2):
            c.px(x, 30, "K")
    c.ell(15.5, 18.0, 12.5, 10.0, "tbuq")             # a hill of roots
    for (x, y, r) in ((8, 10, 4.2), (21, 9, 4.6), (14, 8, 3.6)):
        c.ell(x, y, r, r * 0.9, "tbuq")                # lumpy, uneven top
    for (x0, y0, x1, y1) in ((4, 20, 1, 27), (6, 24, 3, 29), (27, 21, 30, 27)):
        c.line(x0, y0, x1, y1, "u"); c.line(x0 + 1, y0, x1 + 1, y1, "b")   # roots trailing to the ground
    for i in range(7):                                  # root bands wrapping the mound
        y = 9 + i * 3
        for x in range(4, 28):
            if c.get(x, y) != "." and (x + i) % 5 != 0:
                c.px(x, y, "u" if x > 15 else "b")
    for (x0, y0, x1, y1) in ((10, 10, 13, 22), (19, 9, 17, 24), (7, 16, 11, 25), (23, 14, 21, 22)):
        c.line(x0, y0, x1, y1, "v")                    # purple blight veins
    c.ell(15.5, 16.0, 3.4, 3.4, "lLvq")               # the glowing heart in the middle
    c.px(14, 15, "l")
    for (x0, y0, x1, y1) in ((9, 7, 5, 1), (15, 6, 15, 0), (21, 7, 26, 2), (12, 6, 10, 2)):
        c.line(x0, y0, x1, y1, "s")                    # a crown of dead branches
    c.stamp(21, 11, ["l.l"])                           # small eyes deep in the roots
    arm = [(27, 14), (30, 19), (30, 25)] if pose != "attack" else [(27, 14), (31, 13), (31, 10)]
    for a, b2 in zip(arm, arm[1:]):
        c.line(a[0], a[1], b2[0], b2[1], "u")
        c.line(a[0] - 1, a[1], b2[0] - 1, b2[1], "b")
    if pose == "idle_b":
        c.ell(15.5, 16.0, 2.4, 2.4, "lL")              # the heart pulses
    if pose == "attack":
        for (x, y) in ((2, 26), (29, 27), (8, 30), (24, 30)):
            c.px(x, y, "v")                             # roots bursting around it
    return c.rows()


reg("blightroot_colossus", COL, colossus,
    "Blightroot Colossus (ruins, special, 32x32): a walking hill of roots, tan bark lit from the top-left and "
    "sinking to umber and plum, wrapped in root bands, purple blight veins running into a glowing lime heart, "
    "a crown of grey dead branches, small lime eyes, root feet spreading on the ground. Attack: an arm of roots "
    "rises and roots burst around it.", size=32)


# ------------------------------------------------------------------ corpses
corpse("spawnling", SPAWN, ["...............", "....gGGgD.......", "..DGGGGGGDyy....", ".t.KKmmKKK......",
                            "..rRRRRRRr......", "................"], "Dead spawnling on its back, tail limp, in bog water.", pool=ICHOR)
corpse("fen_spitter", SPIT, ["................", "..G.....gGG.....", ".DGGgggGGDoO....", "..D.D..D.Kl.....",
                             "...rRRRRRRrl....", "................"], "Dead fen spitter, legs folded, its venom sac burst.", pool=ICHOR)
corpse("sporecap", CAP, ["................", "...PPppqq.......", "..PpWpppqqK.....", "...CcCcCw.t.....",
                         "....rRRRRr......", "................"], "A collapsed sporecap, its cap split, gills still glowing faintly.",
       pool={"r": "db_plum", "R": "db_purple"})
corpse("rootbound_shambler", ROOT, ["................", ".u..tbbu...b....", "..bbtbbbuuu.b...", ".u.uubqquu..u...",
                                    "..rRRRRRRRr.....", "................"], "A heap of dead roots and bark, the lime eyes gone dark.",
       pool={"r": "db_umber", "R": "db_brown"})
corpse("peat_crawler", CRAWL, ["................", "..hbbhbbhbbBb...", ".BbBBbBBbBBuKm..", "..K.K.K.K.K.....",
                               "...rRRRRRRRr....", "................"], "A dead peat crawler curled on its side, legs up.",
       pool={"r": "db_umber", "R": "db_plum"})
corpse("mirelight_wisp", WISPG, ["................", "................", "......gl........", ".....SgwlS......",
                                 "....SSsSSS......", "................"], "A guttering green flame over a puddle of mist.",
       pool={"r": "db_mauve", "R": "db_steel"})
corpse("venomtongue_toad", VTOAD, ["................", "...GGgggGD......", ".DGGlGGGGGDyy...", "..KDDDKKmmmmm.l.",
                                   "..rRRRRRRRRr....", "................"], "A dead venomtongue, its black tongue lolling in a lime pool.",
       pool={"r": "db_green", "R": "db_lime"})
corpse("brood_keeper", BROOD, ["................", "..wjwjw.........", ".JwjjwjJgG......", "..DGGGGGGGDyy...",
                               "..rRRRRRRRRr....", "................"], "A dead brood keeper, the eggs on her back gone grey.", pool=ICHOR)
corpse("drowned_sentry", SENT, ["................", "..tTT....ssS....", ".tTNKt.SSSSNbbbw", "..TT..SnSnS.....",
                                "...rRRRRRRRr....", "................"], "Waterlogged mail and a round shield in a puddle of brackish water.",
       pool={"r": "db_navy", "R": "db_teal"})
corpse("drowned_chanter", CHANT, ["................", "..rRRRRqq.......", ".rRRgRRRqKBc....", "..rRRRRRq.bb....",
                                  "...rRRRRRr......", "................"], "An empty robe and a cold censer in brackish water.",
       pool={"r": "db_navy", "R": "db_teal"})
corpse("blightroot_colossus", COL, ["." * 32, "." * 32, "....s.....s.......s.....s.......", "...bbtbbubbubbtbbuubbbtbbubbu....",
                                    "..bbvbbbuuubbLlbbbuuvbbbuubbbu...", ".uuuuqquuuuqqvvquuuuqquuuuquuu...",
                                    "..rRRRRRRRRRRRRRRRRRRRRRRRRRRr...", "." * 32],
       "The collapsed roots of a blightroot colossus, its heart burnt out.", pool={"r": "db_plum", "R": "db_purple"}, size=32)
IDS += ["corpse_" + i for i in list(IDS)]


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if not a.startswith("--") and not a.endswith(".png")]
    ids = args or IDS
    if "--preview" in sys.argv:
        M.preview([i for i in ids if not i.startswith("corpse_")] + [i for i in ids if i.startswith("corpse_")],
                  sys.argv[sys.argv.index("--preview") + 1], 5)
    else:
        M.write(ids)
