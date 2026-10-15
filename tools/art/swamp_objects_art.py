"""Corrupted Swamp objects and NPCs (Update 3.0, D-089): interactive objects, wall lanterns,
decor and the Fenwarden, as art_src/**/*.sprite.json for tools/sprite_forge.gd.

    PYTHONUTF8=1 python tools/art/swamp_objects_art.py

Rules (docs/ART_STANDARD.md, STRINGS_ART_DIRECTION_GUIDE.md): objects are 32x32 standing on the
bottom-centre tile (base on row 30, row 31 free for the outline), light from the top-left, volume by
material (wood: lit top and grain; stone: facets; metal: a 1-px glint), interactive objects
stand out from the decor. A `<id>_lit` frame shows the state the server opened for the
character (spring purified, valve open, gate unsealed) beside the generic embers.
"""
import json
import math
import os

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SRC = os.path.join(ROOT, "art_src")

PAL = {
    "K": "db_night", "k": "db_black", "C": "db_charcoal", "S": "db_stone", "s": "db_slate", "m": "db_mauve", "A": "db_steel",
    "i": "db_ice", "w": "db_white", "W": "db_brown", "u": "db_umber", "t": "db_tan", "q": "db_plum", "f": "db_peach",
    "G": "db_olive", "g": "db_moss", "D": "db_darkolive", "L": "db_lime", "l": "db_green", "T": "db_teal", "c": "db_cyan",
    "Z": "db_bronze", "Y": "db_yellow", "R": "db_crimson", "r": "db_rose", "P": "db_purple", "p": "db_pink",
    "n": "db_navy", "b": "db_blue", "o": "db_orange", "e": "skin", "E": "skin_lo", "h": "skin_hi", "x": "eye",
}


def blank(n=32):
    return [["."] * n for _ in range(n)]


def put(g, x, y, k):
    if 0 <= y < len(g) and 0 <= x < len(g[0]) and k != ".":
        g[y][x] = k


def rect(g, x0, y0, x1, y1, k):
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            put(g, x, y, k)


def ell(g, cx, cy, rx, ry, ramp, keep=None):
    """A lit volume (light from the top-left): ramp = light, mid, shade, deep."""
    for y in range(len(g)):
        for x in range(len(g[0])):
            nx, ny = (x + .5 - cx) / rx, (y + .5 - cy) / ry
            r2 = nx * nx + ny * ny
            if r2 > 1 or (keep and not keep(x, y)):
                continue
            v = -nx * 0.55 - ny * 0.65 + math.sqrt(1 - r2) * 0.52
            put(g, x, y, ramp[min(len(ramp) - 1, 0 if v > .8 else 1 if v > .3 else 2 if v > -.28 else 3)])


def stamp(g, x0, y0, rows):
    for y, r in enumerate(rows):
        for x, ch in enumerate(r):
            put(g, x0 + x, y0 + y, ch)


def facets(g, x0, y0, x1, y1, seed, hi="s", mid="S", lo="C", crack="K"):
    """Stone blocks lit top-left with dark cracks between them (irregular masonry)."""
    pts = []
    for i in range(int((x1 - x0) * (y1 - y0) / 30) + 2):
        h = (seed * 7919 + i * 104729) % 10007
        pts.append((x0 + (h % (x1 - x0 + 1)), y0 + ((h // 97) % (y1 - y0 + 1))))
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            ds = sorted((math.hypot(x - px, (y - py) * 1.3), i) for i, (px, py) in enumerate(pts))
            if len(ds) > 1 and ds[1][0] - ds[0][0] < 0.9:
                put(g, x, y, crack)
                continue
            px, py = pts[ds[0][1]]
            v = (-(x - px) - (y - py)) / 5.0
            put(g, x, y, hi if v > 0.6 else mid if v > -0.4 else lo)


def save(cat, sid, frames, notes, size=32, outline="auto"):
    used = set()
    for f in frames:
        for row in f:
            used.update(row)
    pal = {".": "transparent", **{ch: PAL[ch] for ch in sorted(used) if ch != "."}}
    d = {"id": sid, "category": cat, "size": size, "outline": outline, "notes": notes + " (tools/art/swamp_objects_art.py)",
         "palette": pal, "frames": [["".join(r) for r in f] for f in frames]}
    os.makedirs(os.path.join(SRC, cat), exist_ok=True)
    with open(os.path.join(SRC, cat, sid + ".sprite.json"), "w", encoding="utf-8", newline="\n") as fh:
        json.dump(d, fh, indent=2)
        fh.write("\n")


OUT = []


def obj(sid, notes, cat="objects", size=32):
    def deco(fn):
        OUT.append((cat, sid, fn, notes, size))
        return fn
    return deco


# ============================================================ passages
@obj("peat_cave_mouth", "Peat Grottos entrance: a low arch of peat and stone in the cliff, black inside, roots hanging over it, a warden's lantern on a stake.")
def peat_cave_mouth():
    g = blank()
    ell(g, 16, 22, 14, 10, "WuqK")                     # the peat mound around the mouth
    facets(g, 3, 13, 28, 30, 3, "t", "W", "u", "q")
    ell(g, 16, 25, 7.5, 7.5, "KKkk", keep=lambda x, y: y <= 30)   # the dark mouth
    for x in range(9, 24):
        put(g, x, 30, "k")
    for (x, y0) in ((10, 15), (14, 14), (19, 15), (22, 16)):
        for y in range(y0, y0 + 4 + (x % 3)):
            put(g, x, y, "Z" if y == y0 else "W")      # roots hanging over the arch
    for y in range(18, 31):
        put(g, 27, y, "W")                             # a lantern stake
    rect(g, 26, 16, 29, 18, "C"); put(g, 27, 17, "L"); put(g, 28, 17, "l")
    return g


@obj("cave_exit", "A way out of a cave: worn steps of packed peat climbing to a pale square of daylight.")
def cave_exit():
    g = blank()
    facets(g, 6, 12, 26, 30, 5, "S", "C", "K", "k")
    rect(g, 11, 13, 20, 20, "i"); rect(g, 12, 14, 19, 19, "w")   # daylight at the top
    for i, y in enumerate(range(21, 31, 2)):
        rect(g, 10 - i // 2, y, 21 + i // 2, y, "t")
        rect(g, 10 - i // 2, y + 1, 21 + i // 2, y + 1, "W")   # steps, lit edge then riser
    return g


def stairs_down(g, seed, rim_hi, rim_mid, rim_lo, glow=None):
    facets(g, 5, 17, 26, 30, seed, rim_hi, rim_mid, rim_lo, "K")
    rect(g, 9, 19, 22, 30, "k")
    for i, y in enumerate(range(20, 30, 2)):
        rect(g, 9 + i, y, 22 - i, y, rim_mid)           # steps going down into the dark
        rect(g, 9 + i, y + 1, 22 - i, y + 1, "K")
    if glow:
        put(g, 15, 29, glow); put(g, 16, 29, glow)


@obj("peat_stair_down", "A stair cut down into the peat, its steps sinking into darkness.")
def peat_stair_down():
    g = blank()
    stairs_down(g, 7, "W", "u", "q")
    return g


@obj("peat_stair_up", "A rough stair of peat and roots climbing up to a dim glow.")
def peat_stair_up():
    g = blank()
    facets(g, 6, 10, 25, 30, 9, "W", "u", "q", "K")
    rect(g, 12, 11, 19, 15, "Z"); rect(g, 13, 12, 18, 14, "t")    # dim light from above
    for i, y in enumerate(range(16, 31, 3)):
        rect(g, 12 - i // 2, y, 19 + i // 2, y, "t")
        rect(g, 12 - i // 2, y + 1, 19 + i // 2, y + 2, "u")
    return g


@obj("abbey_stair", "The drowned abbey's stair: a broken doorway of mossy stone with steps going down into flooded dark.")
def abbey_stair():
    g = blank()
    stairs_down(g, 11, "m", "S", "C", "T")
    rect(g, 6, 8, 9, 30, "S"); rect(g, 6, 8, 6, 30, "m")          # door posts
    rect(g, 22, 10, 25, 30, "S"); rect(g, 25, 10, 25, 30, "C")
    rect(g, 6, 7, 18, 9, "S"); rect(g, 6, 7, 18, 7, "m")          # broken lintel
    for (x, y) in ((7, 12), (8, 13), (23, 16), (24, 17), (12, 8)):
        put(g, x, y, "G")                                        # moss
    return g


@obj("abbey_stair_up", "A stone stair of the drowned abbey climbing up to grey light.")
def abbey_stair_up():
    g = blank()
    facets(g, 5, 10, 26, 30, 13, "m", "S", "C", "K")
    rect(g, 11, 11, 20, 15, "A"); rect(g, 12, 12, 19, 14, "i")
    for i, y in enumerate(range(16, 31, 3)):
        rect(g, 11 - i // 2, y, 20 + i // 2, y, "m")
        rect(g, 11 - i // 2, y + 1, 20 + i // 2, y + 2, "C")
    put(g, 6, 20, "G"); put(g, 25, 24, "G")
    return g


@obj("abbey_stair_down", "A narrow crypt stair of the drowned abbey going down, water lapping on the lower steps.")
def abbey_stair_down():
    g = blank()
    stairs_down(g, 17, "m", "S", "C", "T")
    for x in range(12, 20):
        put(g, x, 28, "n"); put(g, x, 29, "T" if x % 3 else "c")     # water on the lowest steps
    return g


@obj("sanctum_gate", "The Sanctum Gate: a tall door of black basalt grown over with roots, a toad crowned with a glowing pearl carved above it. Sealed (lit frame: the seal opened).")
def sanctum_gate():
    g = blank()
    facets(g, 3, 4, 28, 30, 21, "C", "K", "k", "k")             # the basalt frame
    rect(g, 9, 12, 22, 30, "K")                                 # the door leaf
    rect(g, 9, 12, 22, 12, "C")
    for y in range(13, 30, 4):
        rect(g, 10, y, 21, y, "k")
    rect(g, 15, 13, 16, 29, "k")                                # the seam
    ell(g, 16, 7, 5, 3.4, "GDCk")                               # carved crowned toad
    put(g, 16, 4, "c"); put(g, 15, 4, "T")                      # the pearl
    stamp(g, 13, 7, ["x..x"])
    for (x0, y0, x1, y1) in ((4, 6, 8, 28), (27, 7, 24, 29), (10, 11, 13, 26), (21, 11, 18, 27)):
        n = max(abs(x1 - x0), abs(y1 - y0))
        for i in range(n + 1):
            put(g, round(x0 + (x1 - x0) * i / n), round(y0 + (y1 - y0) * i / n), "W" if i % 3 else "Z")   # roots
    return g


def sanctum_gate_lit():
    g = sanctum_gate()
    for y in range(13, 30):
        put(g, 15, y, "T"); put(g, 16, y, "c")                  # light through the opened seam
    put(g, 16, 4, "w")
    return g


# ============================================================ signs
@obj("warden_board", "A Mire Warden notice board: two posts, a little shingle roof, pinned notes lit by a green lamp.")
def warden_board():
    g = blank()
    for x in (8, 23):
        rect(g, x, 12, x + 1, 30, "W"); put(g, x, 12, "t")
    rect(g, 7, 9, 24, 11, "u"); rect(g, 7, 9, 24, 9, "W"); rect(g, 6, 11, 25, 11, "q")   # roof
    rect(g, 9, 13, 22, 24, "t"); rect(g, 9, 13, 22, 13, "f"); rect(g, 22, 13, 22, 24, "W")   # board
    for (x0, y0) in ((10, 14), (15, 15), (11, 19), (17, 20)):
        rect(g, x0, y0, x0 + 3, y0 + 3, "w"); put(g, x0 + 3, y0 + 3, "A")
        put(g, x0 + 1, y0 + 1, "S"); put(g, x0 + 2, y0 + 2, "S")   # pinned notes, a line of writing
    put(g, 16, 13, "R")
    return g


@obj("mire_stele", "A drowned stele: a mossy standing stone carved with a crowned toad holding a pearl.")
def mire_stele():
    g = blank()
    facets(g, 10, 8, 21, 30, 25, "m", "S", "C", "K")
    for y in range(8, 11):
        for x in range(10, 22):
            if (x - 15.5) ** 2 / 36 + (y - 11) ** 2 / 9 > 1:
                g[y][x] = "."                                   # rounded top
    rect(g, 12, 14, 19, 22, "C")
    ell(g, 15.5, 19, 3.4, 2.4, "GDKk")                          # carved toad
    put(g, 15, 16, "T"); put(g, 16, 16, "c")
    for (x, y) in ((10, 26), (11, 27), (20, 24), (21, 25), (12, 9)):
        put(g, x, y, "G")
    rect(g, 9, 30, 22, 30, "C")
    return g


# ============================================================ lighting and decor
def swamp_lantern_frame(k):
    g = [["."] * 16 for _ in range(16)]
    rect(g, 7, 2, 8, 3, "C")                                    # the hook
    rect(g, 5, 4, 10, 10, "K")                                  # iron cage
    rect(g, 6, 5, 9, 9, "l")
    core = [(7, 6, 8, 8), (7, 5, 8, 8), (6, 6, 8, 8)][k]        # the pale flame flickers
    rect(g, core[0], core[1], core[2], core[3], "L")
    put(g, 7 + (k % 2), 7, "w")
    put(g, 5, 4, "A")                                           # glint on the cage
    rect(g, 6, 11, 9, 11, "C")
    return g


@obj("drowned_bones", "A few old bones half sunk in silt and moss (calm, not bright): the abbey's dead.")
def drowned_bones():
    g = blank()
    ell(g, 16, 27, 8, 3, "DGGC")                               # silt and moss
    for (x0, y0, x1) in ((10, 26, 17), (15, 28, 21)):
        rect(g, x0, y0, x1, y0, "m"); put(g, x0, y0 - 1, "A"); put(g, x1, y0 + 1, "S")
    ell(g, 21, 25, 2.2, 1.8, "mSCK")                           # a skull, mostly buried
    put(g, 20, 25, "K")
    return g


# ============================================================ the Fenwarden (NPC, 16x16, 3 frames)
def fenwarden_frame(step):
    rows = [
        "................",
        ".....GGG......t.",
        "....GGGGG....tLt",
        "...GgGGGGD...tlt",
        "...GmmmmmD....W.",
        "...GmhxhxD....W.",
        "...GmheEhD....W.",
        "...DmmEEmD...hW.",
        "...TGGGGGT...EW.",
        "..TGGGGGGGT...W.",
        "..TGGWWWGGT...W.",
        "..DGGGGGGGD...W.",
        "...DGGGGGD....W.",
        "...DDDDDDD....W.",
        "",
        "................",
    ]
    feet = {0: "...uu...uu......", 1: "..uu.....uu.....", 2: "....uu.uu......."}[step]
    rows[14] = feet
    return [list(r) for r in rows]


def npc_fenwarden():
    frames = [fenwarden_frame(i) for i in range(3)]
    save("npcs", "fenwarden", frames,
         "Fenwarden Orla: an oilskin hood and cloak in olive with a teal trim, grey braid framing a weathered face, a leather "
         "belt, waders, and a warden's pole with a green lantern held upright on the right.", size=16)


def main():
    for cat, sid, fn, notes, size in OUT:
        save(cat, sid, [fn()], notes, size=size)
    save("objects", "sanctum_gate_lit", [sanctum_gate_lit()], "The Sanctum Gate unsealed: teal light through the opened seam.")
    save("objects", "swamp_lantern", [swamp_lantern_frame(k) for k in range(3)],
         "A Mire Warden lantern hung on a wall front (the swamp's wall torch, 3 flicker frames like wall_torch): an iron cage, a pale green flame.", size=16)
    npc_fenwarden()
    print("swamp objects written: %d" % (len(OUT) + 2))


if __name__ == "__main__":
    main()


# ============================================================ item icons (16x16, auto outline)
def ico():
    return [["."] * 16 for _ in range(16)]


def line(g, x0, y0, x1, y1, k):
    n = max(abs(x1 - x0), abs(y1 - y0), 1)
    for i in range(n + 1):
        put(g, round(x0 + (x1 - x0) * i / n), round(y0 + (y1 - y0) * i / n), k)


def icons():
    out = {}
    g = ico(); rect(g, 4, 3, 11, 4, "W"); rect(g, 4, 3, 11, 3, "t")            # spawn jelly: a jar of jelly
    rect(g, 3, 5, 12, 13, "A"); rect(g, 4, 6, 11, 12, "i"); rect(g, 3, 5, 3, 13, "w"); rect(g, 12, 5, 12, 13, "m")
    for (x, y) in ((5, 8), (8, 7), (10, 10), (6, 11), (9, 12)):
        put(g, x, y, "K")
    out["spawn_jelly"] = (g, "Spawn Jelly: a glass jar of pale jelly with dark spawn in it.")
    g = ico(); ell(g, 7.5, 9, 5, 4.6, "oZWu"); ell(g, 6, 7, 1.6, 1.4, "Yo")      # spitter gland
    line(g, 11, 4, 13, 2, "W"); put(g, 8, 14, "L"); put(g, 8, 15, "l")
    out["spitter_gland"] = (g, "Spitter Gland: an orange venom sac, still dripping lime venom.")
    g = ico(); ell(g, 8, 8, 5.5, 5, "pPqK")                                     # spore sac
    for (x, y) in ((6, 6), (9, 5), (10, 9), (5, 10)):
        put(g, x, y, "f")
    put(g, 3, 3, "L"); put(g, 13, 2, "L"); put(g, 12, 4, "l")
    out["spore_sac"] = (g, "Spore Sac: a pink spotted sac with lime spores escaping.")
    g = ico(); rect(g, 3, 4, 12, 12, "W"); rect(g, 3, 4, 12, 4, "t"); rect(g, 3, 4, 3, 12, "t")   # bark slab
    rect(g, 12, 5, 12, 12, "u"); rect(g, 4, 12, 12, 12, "u")
    for x in (5, 8, 10):
        line(g, x, 5, x + (1 if x % 2 else -1), 11, "u")
    put(g, 6, 7, "G"); put(g, 7, 7, "g")
    out["rootwood_bark"] = (g, "Rootwood Bark: a hard slab of bark with deep grooves and a little moss.")
    g = ico(); ell(g, 8, 8.5, 6, 4.5, "tZWu", keep=lambda x, y: y < 13)          # chitin plate
    for x in (5, 8, 11):
        line(g, x, 5, x, 11, "q")
    put(g, 5, 6, "f")
    out["peat_chitin"] = (g, "Peat Chitin: a curved bronze plate of a crawler's shell.")
    g = ico(); rect(g, 6, 2, 9, 3, "W"); rect(g, 7, 4, 8, 5, "A")              # wisp essence: vial
    ell(g, 7.5, 10, 4.5, 4.5, "AmSC"); ell(g, 7.5, 10.4, 3.2, 3.2, "wLlT")
    put(g, 5, 8, "w")
    out["wisp_essence"] = (g, "Wisp Essence: a stoppered vial holding a cold green flame.")
    g = ico(); ell(g, 7.5, 8, 5, 4.6, "sPqk"); ell(g, 6, 6.5, 1.4, 1.2, "m")   # venom gland
    put(g, 8, 13, "L"); put(g, 8, 14, "L"); put(g, 8, 15, "l"); put(g, 11, 12, "L")
    out["venom_gland"] = (g, "Venomtongue Gland: a black-purple venom sac dripping lime.")
    g = ico()
    for (x, y) in ((5, 6), (9, 5), (7, 9), (11, 9), (4, 10), (8, 12)):          # brood sac: egg cluster
        ell(g, x + 1, y + 1, 2.2, 2.0, "wAmS"); put(g, x + 1, y + 1, "K")
    out["brood_sac"] = (g, "Brood Sac: a cluster of pale eggs with dark spawn inside, in jelly.")
    g = ico(); line(g, 7, 1, 9, 1, "Z"); line(g, 8, 1, 8, 3, "Z")              # abbey relic: medallion
    ell(g, 8, 9, 5.5, 5.5, "YZWu"); ell(g, 8, 9, 3, 3, "TnCK"); put(g, 8, 8, "c"); put(g, 6, 6, "Y")
    out["abbey_relic"] = (g, "Abbey Relic: a tarnished bronze medallion of the Brothers of the Mire with a teal enamel pearl.")
    g = ico(); ell(g, 8, 9, 4.6, 4.6, "wAms"); put(g, 6, 7, "w"); put(g, 6, 6, "w")   # brackish pearl
    rect(g, 3, 14, 13, 14, "T")
    out["brackish_pearl"] = (g, "Brackish Pearl: a grey pearl with a cool sheen, from the abbey's waters.")
    g = ico(); ell(g, 8, 8.5, 6, 5, "WuqK")                                     # blight heartwood
    for (x0, y0, x1, y1) in ((4, 6, 8, 10), (8, 4, 12, 11), (5, 11, 10, 7)):
        line(g, x0, y0, x1, y1, "P")
    put(g, 8, 8, "L"); put(g, 9, 8, "p"); put(g, 5, 5, "t")
    out["blight_heartwood"] = (g, "Blight Heartwood: dark heartwood veined with glowing purple blight.")
    g = ico(); line(g, 3, 13, 9, 7, "W"); line(g, 4, 13, 10, 7, "u")           # blightroot maul
    ell(g, 11, 5, 3.6, 3.2, "tWuq"); line(g, 9, 3, 14, 7, "A"); put(g, 12, 4, "P"); put(g, 10, 6, "P")
    out["blightroot_maul"] = (g, "Blightroot Maul: a gnarled root head bound with abbey iron on a stout haft.")
    g = ico()                                                                    # brackwater bow
    for i in range(12):
        y = 2 + i
        x = 6 + round(math.sin(i / 11 * math.pi) * 4)
        put(g, x, y, "W" if i % 3 else "u"); put(g, x + 1, y, "u")
    line(g, 6, 2, 6, 13, "A"); put(g, 10, 7, "T"); put(g, 11, 7, "T")
    out["brackwater_bow"] = (g, "Brackwater Bow: a longbow of drowned yew, tarred string, teal-bound grip.")
    g = ico(); line(g, 3, 13, 10, 6, "W"); line(g, 4, 13, 11, 6, "u")          # marshlight wand
    ell(g, 12, 4, 2.6, 2.6, "wLlT")
    out["marshlight_wand"] = (g, "Marshlight Wand: a reed wand with a captured wisp glowing green in its glass tip.")
    g = ico(); line(g, 3, 14, 9, 8, "u"); line(g, 4, 14, 10, 8, "W")           # abbey censer rod
    rect(g, 9, 3, 13, 7, "Z"); rect(g, 9, 3, 13, 3, "Y"); rect(g, 10, 4, 12, 6, "c"); put(g, 11, 5, "w")
    put(g, 11, 2, "s"); put(g, 12, 1, "s")
    out["abbey_censer_rod"] = (g, "Abbey Censer Rod: a bronze censer with a cyan glow on a black oak rod, a wisp of smoke.")
    g = ico(); rect(g, 3, 3, 12, 13, "m"); rect(g, 3, 3, 12, 3, "A"); rect(g, 3, 3, 3, 13, "A")   # drowned warden mail
    rect(g, 12, 4, 12, 13, "S"); rect(g, 1, 3, 2, 7, "m"); rect(g, 13, 3, 14, 7, "S")
    for y in (5, 7, 9, 11):
        line(g, 4, y, 11, y, "S")
    rect(g, 6, 4, 9, 5, "T"); put(g, 7, 9, "G"); put(g, 9, 12, "G")
    out["drowned_warden_mail"] = (g, "Drowned Warden Mail: scrubbed abbey mail with a teal collar and a little weed in the rings.")
    g = ico(); rect(g, 3, 3, 12, 13, "W"); rect(g, 4, 3, 12, 12, "t"); rect(g, 3, 3, 3, 13, "u")   # Aldren's journal
    for y in (5, 7, 9):
        line(g, 6, y, 11, y, "u")
    rect(g, 7, 11, 10, 12, "D"); put(g, 8, 4, "T"); put(g, 9, 4, "c")
    out["aldren_journal"] = (g, "Brother Aldren's Journal: a waterlogged book, the abbey's pearl on its cover, moss on its edge.")
    g = ico(); ell(g, 8, 8, 5.5, 5.5, "AmSC"); ell(g, 8, 8, 3, 3, "wcTn"); put(g, 6, 6, "w")    # warden's pearl seal
    put(g, 8, 1, "A"); put(g, 8, 2, "m")
    out["warden_pearl_seal"] = (g, "Warden's Pearl Seal: abbey silver set with a glowing venom-cured pearl.")
    g = ico(); ell(g, 8, 9, 5, 4.5, "itmS")                                     # bog snail shell
    for (x, y) in ((8, 9), (9, 8), (8, 7), (7, 8), (6, 10)):
        put(g, x, y, "S")
    out["bog_snail_shell"] = (g, "Bog Snail Shell: a chalky spiral shell.")
    g = ico()                                                                    # moonreed
    for x, top in ((6, 2), (8, 1), (10, 3)):
        line(g, x, top + 2, x, 14, "G"); put(g, x, top, "i"); put(g, x, top + 1, "w")
    line(g, 5, 14, 11, 14, "D")
    out["moonreed"] = (g, "Moonreed: pale reeds with silver tips, from clean water only.")
    g = ico(); rect(g, 3, 9, 12, 13, "W"); rect(g, 3, 9, 12, 9, "t")           # quicklime (a sack of lime)
    ell(g, 8, 7, 5, 3, "wiAm", keep=lambda x, y: y <= 9)
    out["quicklime"] = (g, "Quicklime: a little sack of white burnt lime.")
    g = ico(); ell(g, 8, 10, 5.5, 3.5, "SCKk"); ell(g, 8, 8.5, 4, 2, "pPqK")    # sporebane paste in a mortar
    put(g, 7, 7, "L")
    out["sporebane_paste"] = (g, "Sporebane Paste: a purple paste in a stone bowl.")
    g = ico(); rect(g, 6, 2, 9, 3, "W"); rect(g, 7, 4, 8, 5, "A")              # antivenom draught
    ell(g, 7.5, 10, 4.5, 4.5, "AmSC"); ell(g, 7.5, 10.4, 3.2, 3.2, "icTn"); put(g, 5, 8, "w")
    out["antivenom_draught"] = (g, "Antivenom Draught: a vial of clear blue antidote.")
    for sid, (g, notes) in out.items():
        save("items", sid, [g], notes, size=16)
    return len(out)


if __name__ == "__main__":
    print("icons:", icons())


# ============================================================ the Sanctum's puzzle objects (Update 3.0E)
def basin(g, water, rim_hi="m", rim="S", rim_lo="C"):
    """A stone spring basin seen from above, the water inside drawn with `water` = (hi, mid, lo)."""
    ell(g, 16, 25, 11, 6, (rim_hi, rim, rim_lo, "K"))
    ell(g, 16, 25, 8.5, 4.2, (water[0], water[1], water[2], water[2]))
    for x in range(6, 27, 4):
        put(g, x, 30, "K")


def spring(kind, clean):
    g = blank()
    if clean:
        basin(g, ("c", "T", "n"))
        put(g, 13, 23, "w"); put(g, 18, 25, "w")
        for (x, y) in ((9, 21), (24, 22)):
            put(g, x, y, "L")
        return g
    if kind == "spawn":
        basin(g, ("A", "m", "S"))
        for (x, y) in ((11, 24), (14, 26), (17, 23), (20, 26), (22, 24), (15, 24)):
            put(g, x, y, "K"); put(g, x + 1, y, "w")       # spawn eggs choking the water
    elif kind == "fungus":
        basin(g, ("G", "D", "C"))
        for (cx, cy) in ((11, 24), (19, 23), (16, 27), (22, 26)):
            ell(g, cx, cy, 2, 1.4, "pPqK")                # glowing caps floating on it
            put(g, cx, cy - 1, "L")
    else:
        basin(g, ("P", "q", "k"))
        for (x, y) in ((12, 24), (18, 26), (21, 23)):
            put(g, x, y, "L"); put(g, x + 1, y, "l")       # a black venom slick with lime glints
    return g


def wellhead(lit):
    g = blank()
    facets(g, 9, 16, 22, 30, 31, "m", "S", "C", "K")
    rect(g, 12, 18, 19, 24, "K")
    if lit:
        rect(g, 13, 19, 18, 23, "T"); rect(g, 14, 20, 17, 22, "c"); put(g, 15, 20, "w")
    else:
        rect(g, 13, 19, 18, 23, "D"); put(g, 15, 21, "L")
    rect(g, 8, 14, 23, 15, "S"); rect(g, 8, 14, 23, 14, "m")      # the coping
    ell(g, 16, 10, 3.2, 2.6, "GDCk"); put(g, 16, 8, "c" if lit else "T")   # the toad and its pearl
    return g


def shell_bed():
    g = blank()
    ell(g, 16, 27, 10, 3.6, "GDCK")                                   # wet silt
    for (x, y) in ((9, 26), (13, 28), (17, 25), (21, 27), (24, 26), (15, 26)):
        ell(g, x + 1, y, 1.6, 1.2, "itmS"); put(g, x + 1, y, "S")    # chalky snail shells
    return g


def moonreed_clump():
    g = blank()
    ell(g, 16, 28, 7, 2.4, "TnKK")                                    # a little clear pool
    for i, x in enumerate((11, 13, 15, 17, 19, 21)):
        top = 14 + (i * 5) % 7
        for y in range(top, 28):
            put(g, x, y, "G" if y > top + 2 else "g")
        put(g, x, top - 1, "w"); put(g, x, top - 2, "i")             # silver tips
    return g


def lime_kiln():
    g = blank()
    facets(g, 8, 12, 24, 30, 41, "t", "W", "u", "q")                  # a squat brick kiln
    rect(g, 13, 22, 19, 30, "K"); rect(g, 14, 24, 18, 29, "o"); rect(g, 15, 26, 17, 29, "Y")   # the fire mouth
    rect(g, 14, 6, 18, 11, "u"); put(g, 15, 4, "S"); put(g, 17, 2, "S")   # chimney and smoke
    return g


def herb_mortar():
    g = blank()
    rect(g, 10, 22, 22, 30, "W"); rect(g, 10, 22, 22, 22, "t")        # a little table
    ell(g, 16, 18, 5, 3.4, "mSCK"); ell(g, 16, 17.4, 3.4, 1.6, "PqKK")   # stone mortar with paste
    rect(g, 18, 10, 19, 17, "t"); put(g, 18, 9, "f")                   # the pestle
    put(g, 12, 21, "G"); put(g, 13, 21, "g")                            # a bundle of moonreed
    return g


def abbey_still():
    g = blank()
    ell(g, 13, 22, 6, 6, "YZWu")                                       # copper pot
    rect(g, 8, 27, 18, 30, "S"); rect(g, 9, 28, 17, 29, "o")            # a small fire under it
    line(g, 15, 15, 23, 12, "Z"); line(g, 23, 12, 24, 22, "Z")          # the copper pipe
    rect(g, 21, 22, 27, 30, "A"); rect(g, 22, 23, 26, 29, "c"); put(g, 22, 23, "w")   # the glass jar
    return g


def lectern(open_page="f"):
    g = blank()
    rect(g, 15, 18, 16, 30, "W"); rect(g, 12, 29, 19, 30, "u")
    rect(g, 9, 12, 22, 17, "u"); rect(g, 10, 12, 15, 16, open_page); rect(g, 16, 12, 21, 16, open_page)
    for y in (13, 15):
        line(g, 11, y, 14, y, "S"); line(g, 17, y, 20, y, "S")
    put(g, 15, 11, "R")
    return g


def valve(symbol, open_):
    g = blank()
    facets(g, 10, 18, 21, 30, 51, "m", "S", "C", "K")                   # a stone post in the channel
    ell(g, 16, 13, 6, 6, "AmSC")                                        # the iron wheel
    ell(g, 16, 13, 4, 4, "KKkk")
    ang = 0.0 if open_ else math.pi / 4
    for k in range(4):                                                   # spokes (turned when open)
        a = ang + k * math.pi / 2
        line(g, 16, 13, round(16 + math.cos(a) * 4), round(13 + math.sin(a) * 4), "A")
    ell(g, 16, 13, 1.6, 1.6, {"moon": "iiAm", "sun": "YYZo", "root": "GGDu"}[symbol])   # its sign at the hub
    if open_:
        for (x, y) in ((9, 29), (22, 28), (8, 27)):
            put(g, x, y, "c")                                            # water running
    return g


def water_gauge():
    g = blank()
    rect(g, 14, 6, 17, 30, "S"); rect(g, 14, 6, 14, 30, "m"); rect(g, 17, 6, 17, 30, "C")
    for y in range(8, 29, 4):
        rect(g, 12, y, 13, y, "A")                                       # depth marks
    rect(g, 15, 20, 16, 29, "T")                                         # the water line
    return g


SIGNS = {   # 7x7 pictograms of the sluice plaques (Update 3.1.1: shapes, not colour dots)
    "moon": ["..iii..", ".ii....", "ii.....", "ii.....", "ii.....", ".ii....", "..iii.."],
    "sun": ["Y..Y..Y", ".YYYYY.", ".YoooY.", "YYoooYY", ".YoooY.", ".YYYYY.", "Y..Y..Y"],
    "root": ["...G...", "...G...", "..GGG..", ".G.G.G.", "G..u..G", "..u.u..", ".u...u."],
    "wave": [".c...c.", "c.c.c.c", ".......", ".T...T.", "T.T.T.T", ".......", ".T...T."],
}


def plaque(sym):
    """A carved plaque of the Sluice Hall (its sign is the puzzle's clue): a stone slab in a
    bronze frame, the sign cut in the face as a clear pictogram."""
    g = blank()
    facets(g, 9, 13, 22, 30, 61, "m", "S", "C", "K")
    rect(g, 10, 14, 21, 24, "Z"); rect(g, 11, 15, 20, 23, "K")          # bronze frame, dark face
    rect(g, 10, 14, 21, 14, "Y")                                        # lit top edge of the frame
    for dy, row in enumerate(SIGNS[sym]):
        for dx, ch in enumerate(row):
            if ch != ".":
                put(g, 12 + dx, 16 + dy, ch)
    return g


def flooded_stair(dry):
    g = blank()
    facets(g, 4, 10, 27, 30, 71, "m", "S", "C", "K")
    rect(g, 9, 12, 22, 30, "k")
    for i, y in enumerate(range(13, 30, 3)):
        rect(g, 9 + i // 2, y, 22 - i // 2, y, "S")
    if not dry:
        rect(g, 9, 14, 22, 30, "n")                                      # the stair under black water
        for (x, y) in ((11, 18), (17, 22), (14, 26), (20, 15)):
            put(g, x, y, "T"); put(g, x + 1, y, "c")
    return g


def mire_heart():
    g = blank(48)
    ell(g, 24, 30, 18, 14, "WuqK")                                       # a knot of roots as big as a cart
    for (x0, y0, x1, y1) in ((8, 36, 2, 46), (40, 36, 46, 46), (16, 40, 12, 47), (32, 40, 36, 47), (24, 18, 24, 6)):
        line(g, x0, y0, x1, y1, "u"); line(g, x0 + 1, y0, x1 + 1, y1, "W")
    ell(g, 24, 28, 7, 6, "wcTn")                                         # the pearl-heart, pulsing light
    put(g, 21, 25, "w"); put(g, 22, 25, "w")
    for (x0, y0, x1, y1) in ((14, 26, 18, 30), (30, 30, 34, 26), (24, 36, 24, 40)):
        line(g, x0, y0, x1, y1, "T")
    return g


def heart_vein(kind, lit):
    g = blank()
    col = {"water": ("c", "T", "n"), "stone": ("A", "m", "S"), "brood": ("L", "l", "D")}[kind]
    for (x0, y0, x1, y1) in ((16, 30, 16, 10), (16, 18, 10, 12), (16, 20, 22, 13)):
        line(g, x0, y0, x1, y1, "u"); line(g, x0 + 1, y0, x1 + 1, y1, "W")
    ell(g, 16, 10, 4, 4, (col[0], col[1], col[2], "K") if lit else ("S", "C", "K", "k"))
    if lit:
        put(g, 15, 9, "w")
    rect(g, 12, 30, 21, 30, "u")
    return g


def brood_cradle(fed):
    g = blank()
    ell(g, 16, 25, 11, 5.5, "WuqK")                                      # a nest of roots
    ell(g, 16, 25, 7.5, 3.4, "GDCK")
    if fed:
        for (x, y) in ((11, 24), (14, 25), (17, 23), (20, 25), (15, 23)):
            ell(g, x + 1, y, 1.5, 1.2, "wAmS"); put(g, x + 1, y, "K")   # eggs laid in it
    return g


def heart_gate(open_):
    g = sanctum_gate()
    ell(g, 16, 7, 5, 3.4, "WuqK")                                        # a heart of roots instead of the toad
    put(g, 16, 7, "c" if open_ else "T")
    if open_:
        for y in range(13, 30):
            put(g, 15, y, "T"); put(g, 16, y, "c")
    return g


def side_door(open_=False):
    """Black oak door in the basalt, a pearl in its lock. Open (the Matriarch is beaten, Update
    3.1.1): the door swung in, seen edge-on, the passage dark with its floor lit and the pearl
    shining teal in the open lock plate."""
    g = blank()
    facets(g, 6, 8, 25, 30, 81, "C", "K", "k", "k")
    if open_:
        rect(g, 11, 13, 20, 30, "k")                                     # the open passage
        rect(g, 12, 27, 20, 30, "u")                                     # its floor
        rect(g, 11, 13, 13, 30, "W"); rect(g, 11, 13, 13, 13, "t")       # the door edge-on
        for y in (17, 22, 27):
            rect(g, 11, y, 13, y, "u")
        put(g, 13, 21, "c"); put(g, 13, 20, "T")                         # the pearl lit
    else:
        rect(g, 11, 13, 20, 30, "W"); rect(g, 11, 13, 20, 13, "t"); rect(g, 20, 14, 20, 30, "u")
        for y in (17, 22, 27):
            rect(g, 11, y, 20, y, "u")
        put(g, 18, 22, "c")                                              # a pearl lock
    return g


def mire_portal():
    g = blank()
    facets(g, 6, 6, 25, 30, 91, "C", "K", "k", "k")
    ell(g, 16, 19, 6.5, 10, "cTnK")                                      # a still pool of pearl light, standing
    ell(g, 16, 19, 3.5, 6, "wcTn")
    for (x0, y0, x1, y1) in ((6, 8, 9, 28), (25, 8, 22, 28)):
        line(g, x0, y0, x1, y1, "W")
    return g


SANCTUM = [
    ("spring_spawn", lambda: spring("spawn", False), "A spring of the Sanctum choked with pale spawn."),
    ("spring_spawn_lit", lambda: spring("spawn", True), "The spawn spring purified: clear teal water."),
    ("spring_fungus", lambda: spring("fungus", False), "A spring of the Sanctum choked with glowing fungus caps."),
    ("spring_fungus_lit", lambda: spring("fungus", True), "The fungus spring purified: clear teal water."),
    ("spring_venom", lambda: spring("venom", False), "A spring of the Sanctum fouled by a black venom slick."),
    ("spring_venom_lit", lambda: spring("venom", True), "The venom spring purified: clear teal water."),
    ("sanctum_wellhead", lambda: wellhead(False), "The Sanctum's wellhead, its basin dark and green."),
    ("sanctum_wellhead_lit", lambda: wellhead(True), "The wellhead running clean, the pearl lit."),
    ("shell_bed", shell_bed, "A bed of chalky bog snail shells in wet silt (gather)."),
    ("moonreed_clump", moonreed_clump, "Moonreed with silver tips in a little clear pool (gather)."),
    ("lime_kiln", lime_kiln, "The brothers' lime kiln, a fire in its mouth (brew)."),
    ("herb_mortar", herb_mortar, "A stone mortar and pestle on a little table (brew)."),
    ("abbey_still", abbey_still, "The brothers' copper still with its glass jar (brew)."),
    ("herbal_lectern", lectern, "A lectern with the brothers' herbal open on it."),
    ("sluice_valve_moon", lambda: valve("moon", False), "The Moon sluice: an iron wheel, shut."),
    ("sluice_valve_moon_lit", lambda: valve("moon", True), "The Moon sluice, open."),
    ("sluice_valve_sun", lambda: valve("sun", False), "The Sun sluice: an iron wheel, shut."),
    ("sluice_valve_sun_lit", lambda: valve("sun", True), "The Sun sluice, open."),
    ("sluice_valve_root", lambda: valve("root", False), "The Root sluice: an iron wheel, shut."),
    ("sluice_valve_root_lit", lambda: valve("root", True), "The Root sluice, open."),
    ("water_gauge", water_gauge, "A stone gauge post with depth marks."),
    ("plaque_moon", lambda: plaque("moon"), "A carved plaque with the Moon sign."),
    ("plaque_sun", lambda: plaque("sun"), "A carved plaque with the Sun sign."),
    ("plaque_root", lambda: plaque("root"), "A carved plaque with the Root sign."),
    ("plaque_wave", lambda: plaque("wave"), "A carved plaque with the wave sign (the sluice-keeper's rhyme)."),
    ("flooded_stair", lambda: flooded_stair(False), "The Flooded Stair under black water."),
    ("flooded_stair_lit", lambda: flooded_stair(True), "The Flooded Stair drained."),
    ("heart_vein_water", lambda: heart_vein("water", False), "The water vein of the Heart, dead."),
    ("heart_vein_water_lit", lambda: heart_vein("water", True), "The water vein, awake."),
    ("heart_vein_stone", lambda: heart_vein("stone", False), "The stone vein of the Heart, dead."),
    ("heart_vein_stone_lit", lambda: heart_vein("stone", True), "The stone vein, awake."),
    ("heart_vein_brood", lambda: heart_vein("brood", False), "The brood vein of the Heart, dead."),
    ("heart_vein_brood_lit", lambda: heart_vein("brood", True), "The brood vein, awake."),
    ("brood_cradle", lambda: brood_cradle(False), "The Brood Cradle, an empty nest of roots."),
    ("brood_cradle_lit", lambda: brood_cradle(True), "The Brood Cradle with eggs laid in it."),
    ("heart_gate", lambda: heart_gate(False), "The Heart Gate: basalt and roots, a heart of roots above it."),
    ("heart_gate_lit", lambda: heart_gate(True), "The Heart Gate open, light through its seam."),
    ("sanctum_side_door", side_door, "The Sanctum's side door, a pearl lock in the wood."),
    ("sanctum_side_door_lit", lambda: side_door(True), "The Sanctum's side door open for you (Update 3.1.1)."),
    ("mire_portal", mire_portal, "A standing pool of pearl light in a basalt frame (portal)."),
]


def sanctum_objects():
    for sid, fn, notes in SANCTUM:
        save("objects", sid, [fn()], notes)
    save("objects", "mire_heart", [mire_heart()], "The Heart of the Mire: a knot of roots around a pulsing pearl, 48x48 decor.", size=48)
    return len(SANCTUM) + 1


if __name__ == "__main__":
    print("sanctum objects:", sanctum_objects())
