"""Monsters of the Ashfall Peaks (D-119), 16x16, 7 frames each like the rest (0 idle, 1-2-4-5 walk,
3 idle 2, 6 attack), lit from the top-left, auto outline:

  ash_hound    a hound of the volcano's foot: the wolf's build with soot-black fur, an ember mane
               and glowing cracks along the back, a flame for a tongue; the cracks pulse at idle
  basalt_golem the crater's guard: the glacier brute's bulk turned to basalt, lava spikes on the
               shoulders instead of ice, glowing veins and a molten mouth
  cinder_imp   new: a small horned imp that hovers on charred wings and throws cinders; its
               wings beat as it moves, a ball of fire rises over its head when it attacks

  python tools/art/volcano_monsters.py
  godot --headless --path . --script res://tools/sprite_forge.gd -- art_src/monsters/ash_hound.sprite.json ...
"""
import json

SRC = "art_src/monsters/%s.sprite.json"


def load(name):
    return json.load(open(SRC % name, encoding="utf-8"))


def save(name, palette, frames, notes):
    d = {"id": name, "category": "monsters", "size": 16, "outline": "auto", "notes": notes,
         "palette": palette, "frames": [["".join(r) for r in f] for f in frames]}
    for f in d["frames"]:
        assert len(f) == 16 and all(len(r) == 16 for r in f), name
    with open(SRC % name, "w", encoding="utf-8", newline="\n") as fh:
        json.dump(d, fh, indent=2)
        fh.write("\n")
    print("wrote", name)


def grid(frame):
    return [list(r) for r in frame]


def dots(frames, pts, k_on=(0, 1, 2, 4, 5, 6), alt=None):
    """Glowing pixels put on body pixels (never on empty space); `alt` replaces them in frame 3."""
    out = []
    for i, f in enumerate(frames):
        g = grid(f)
        for (x, y, c) in pts:
            if g[y][x] != ".":
                g[y][x] = alt if (alt and i == 3) else c
        out.append(g)
    return out


# ---- ash hound: the wolf, recoloured, with embers ---------------------------------------------
wolf = load("wolf")
hound = dots(wolf["frames"], [(5, 7, "e"), (7, 8, "e"), (9, 9, "e"), (4, 9, "E"), (6, 10, "e")], alt="E")
save("ash_hound", {".": "transparent", "h": "db_slate", "f": "db_charcoal", "F": "db_night", "D": "db_black",
                   "c": "db_crimson", "y": "db_yellow", "k": "outline", "r": "db_orange", "W": "db_orange",
                   "e": "db_orange", "E": "db_yellow"}, hound,
     "Ash Hound (volcano, hard): the wolf's build in soot-black fur lit slate from the top-left, an ember mane, "
     "glowing cracks along the back that flare yellow at idle, a crimson muzzle, a flame for a tongue. Attack: lunge.")

# ---- basalt golem: the glacier brute, in basalt and lava --------------------------------------
brute = load("glacier_brute")
golem = dots(brute["frames"], [(6, 9, "v"), (9, 10, "v"), (4, 10, "v"), (11, 8, "v"), (7, 11, "v")], alt="V")
save("basalt_golem", {".": "transparent", "w": "db_stone", "i": "db_slate", "s": "db_charcoal", "S": "db_night",
                      "n": "db_black", "c": "db_orange", "C": "db_crimson", "B": "db_yellow", "y": "db_yellow",
                      "t": "db_orange", "m": "db_crimson", "v": "db_crimson", "V": "db_orange"}, golem,
     "Basalt Golem (volcano, hard): a hulking giant of basalt, lit stone on the top-left sinking to charcoal and night, "
     "lava spikes on both shoulders, glowing veins that brighten at idle, a molten mouth. Attack: fist raised to slam.")

# ---- cinder imp: new ---------------------------------------------------------------------------
IMP = [
    "................",
    "................",
    ".....t....t.....",
    ".....toocct.....",
    "w...occccccp...w",
    "ww..cyccyccp..ww",
    "wWw..ccrrcp..wWw",
    ".wWw.occccp.wWw.",
    "..wWwoccccpwWw..",
    "...ww.occpp.ww..",
    "......occp......",
    ".....oc..cpr....",
    ".....c....p.r...",
    ".....p....p.....",
    "................",
    "................",
]


def shift(frame, dy):
    rows = ["." * 16] * max(0, dy) + list(frame) + ["." * 16] * max(0, -dy)
    return rows[max(0, -dy): max(0, -dy) + 16] if dy < 0 else rows[:16]


def wings_up(frame):
    """The wings one pixel higher (the up-beat), the body still."""
    g = grid(frame)
    out = [list(r) for r in g]
    for y in range(16):
        for x in range(16):
            if g[y][x] in "wW":
                out[y][x] = "."
    for y in range(16):
        for x in range(16):
            if g[y][x] in "wW" and y > 0:
                out[y - 1][x] = g[y][x]
    return ["".join(r) for r in out]


def fire_over(frame):
    g = grid(frame)
    for (x, y, c) in [(7, 0, "f"), (8, 0, "f"), (6, 1, "r"), (7, 1, "F"), (8, 1, "F"), (9, 1, "r"), (7, 2, "f"), (8, 2, "f"),
                      (4, 3, "o"), (11, 3, "o")]:                         # the ball of fire, arms raised to it
        g[y][x] = c
    return ["".join(r) for r in g]


imp = [IMP, shift(IMP, -1), wings_up(IMP), wings_up(IMP), shift(wings_up(IMP), -1), IMP, fire_over(IMP)]
save("cinder_imp", {".": "transparent", "o": "db_orange", "c": "db_crimson", "p": "db_plum", "t": "db_tan",
                    "y": "db_yellow", "r": "db_orange", "w": "db_charcoal", "W": "db_night", "f": "db_yellow",
                    "F": "db_white"}, imp,
     "Cinder Imp (volcano, hard): a small horned imp, crimson skin lit orange from the top-left, plum shade, tan horns, "
     "yellow eyes, a glowing mouth, charred wings that beat as it hovers, an ember-tipped tail. Attack: a ball of fire "
     "rises over its head between its raised hands.")


# ---- corpses (art_src/effects, 16x16, one frame): what each leaves on the ground ------------------
def corpse(sid, pal, rows, notes):
    grid_ = ["." * 16] * (16 - len(rows)) + rows
    assert all(len(r) == 16 for r in grid_), sid
    d = {"id": "corpse_" + sid, "category": "effects", "size": 16, "outline": "auto", "notes": notes,
         "palette": dict({".": "transparent"}, **pal), "frames": [grid_]}
    with open("art_src/effects/corpse_%s.sprite.json" % sid, "w", encoding="utf-8", newline="\n") as fh:
        json.dump(d, fh, indent=2)
        fh.write("\n")
    print("wrote corpse", sid)


corpse("ash_hound", {"h": "db_slate", "f": "db_charcoal", "F": "db_night", "D": "db_black", "c": "db_crimson", "k": "outline",
                     "a": "db_stone", "A": "db_slate", "e": "db_orange"}, [
    "........F.F.....",
    "...hhhhhfffhh...",
    ".hfefffefffcck..",
    "..FFFFFFFFFFc...",
    ".DD.D.aAAD..DD..",
    "...aAaAAaAAa....",
    "................",
], "Dead ash hound on its side, legs out, the embers on its back gone dull, a spill of ash under it.")
corpse("cinder_imp", {"o": "db_orange", "c": "db_crimson", "p": "db_plum", "t": "db_tan", "w": "db_charcoal", "W": "db_night",
                      "a": "db_stone", "A": "db_slate", "e": "db_yellow"}, [
    "................",
    ".ww.......ww....",
    "wWww.tcct.wWw...",
    ".wWwocccpwWw....",
    "...ppccpp.......",
    "..aAaAeAaAa.....",
    "................",
], "Dead cinder imp, wings spread flat, crumbling into a heap of ash with one last ember.")
corpse("basalt_golem", {"w": "db_stone", "i": "db_slate", "s": "db_charcoal", "S": "db_night", "n": "db_black",
                        "c": "db_orange", "C": "db_crimson", "a": "db_stone", "A": "db_slate"}, [
    "................",
    "....wwis..wi....",
    "..wwiisSs.iisS..",
    ".iisSssCssssSn..",
    ".sSnSsCcCsSnn...",
    "..nnAaAaAaAnn...",
    "................",
], "A broken basalt golem: rubble of dark stone, the lava inside cooling to a last crimson glow.")


# ---- part 2 (D-120): the magma caverns ---------------------------------------------------------
scorch = load("scorchback")
sal = dots(scorch["frames"], [(5, 10, "g"), (8, 10, "g"), (11, 10, "g")], alt="G")
save("magma_salamander", {".": "transparent", "o": "db_orange", "t": "db_stone", "T": "db_slate", "U": "db_charcoal",
                          "y": "db_yellow", "Y": "db_orange", "c": "db_crimson", "K": "db_black", "B": "db_crimson",
                          "g": "db_orange", "G": "db_yellow"}, sal,
     "Magma Salamander (magma caverns, hard): a heavy low lizard of cooled lava, slate lit from the top-left sinking to "
     "charcoal and night, a belly glowing orange, crimson spine plates with molten tips, spots of magma along its flank "
     "that flare at idle. Attack: the head snaps forward with a gout of fire.")
sentinel = load("threadbound_sentinel")
save("obsidian_sentinel", {".": "transparent", "i": "db_mauve", "s": "db_plum", "S": "db_night", "a": "db_black",
                           "K": "db_black", "p": "db_orange", "q": "db_crimson", "e": "db_yellow", "W": "db_charcoal",
                           "E": "db_night", "w": "db_white"}, [grid(f) for f in sentinel["frames"]],
     "Obsidian Sentinel (magma depths, hard, armoured): a guardian of stacked obsidian slabs, black glass with a mauve and "
     "plum sheen lit from the top-left, bound by seams of lava instead of thread, yellow eyes, a basalt staff. "
     "Attack: the staff swings down.")
corpse("magma_salamander", {"t": "db_slate", "T": "db_charcoal", "U": "db_night", "o": "db_orange", "c": "db_crimson",
                            "a": "db_stone", "A": "db_slate"}, [
    "................",
    "....tcoctTT.....",
    "..TTTTTTUUUTT...",
    ".UTTUUUUUU.U....",
    "..aAaAoAaAa.....",
    "................",
], "Dead magma salamander on its side, its belly gone dark, a last ember in a spill of ash.")
corpse("obsidian_sentinel", {"i": "db_mauve", "s": "db_plum", "S": "db_night", "a": "db_black", "p": "db_orange", "w": "db_white"}, [
    "................",
    "...is.....si....",
    "..isSs.isSSs....",
    ".isSaSssSapSa...",
    ".SSaaSpSSaaSS...",
    "................",
], "A shattered obsidian sentinel: shards of black glass, its lava seams cooling to dark.")
