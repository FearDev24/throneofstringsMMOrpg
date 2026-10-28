"""Biome kit v3 (2026-09, D-040) — snow, ice, swamp mud, forest leaf litter, swamp and
sewer water, plus the murky-water overlay (effects/murk_anim). Borders between terrains are
generated at runtime from these textures (tiles.json `border` priorities), so only the base
texture is authored.

Same rules as tools/art/ground_art.py (whose noise and scatter helpers are reused):
16x16, outline none, DawnBringer-32 names only, light from the top-left (raised details lit
top-left and shaded bottom-right, hollows the opposite), clustered tones with no dithering,
calm bases, edge-pinned noise and details 1 px inside the tile so every variant joins every
other one. Rare details (twigs, rocks, tracks, puddles, acorns, lily pads...) live in their
own variants out of 8.

    PYTHONUTF8=1 python tools/art/biome_art.py
    PYTHONUTF8=1 python tools/art/tile_sheet.py out.png snow ice mud leaf_litter swamp_water sewer_water
"""
import json, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from ground_art import scatter, h01, grid, N


# organic patches (hollows, depths, frost): scattered shapes read calmer than noise masks at 16 px
BLOBS = [
    [".xx.", "xxxx", ".xx."],
    ["xx..", "xxx.", ".xxx"],
    [".xxx.", "xxxxx", "..xx."],
    ["..xx", ".xxx", "xxx."],
    [".xx..", "xxxxx", ".xxx."],
]
LENSES = [["..xxx", "xxxx."], [".xxxx.", "xxxx.."], ["xxx.", ".xxx"]]


def blobs(g, seed, ch, count, over, shapes=BLOBS):
    pats = [["".join(ch if c == "x" else c for c in row) for row in shp] for shp in shapes]
    scatter(g, seed, pats, count, over=over)


# ------------------------------------------------------------------ snow
# Wind drifts: a white crest lit on top, its lee (bottom-right) in steel, on ice-blue snow.
DRIFTS = [
    [".hhh..", "hhhhhl", "..lll."],
    ["hhhh.", "hhhhl", ".lll."],
    [".hhhhh.", "hhhhhhl", "...lll."],
    ["hhh.", ".hhl", "..l."],
]


def snow(seed, detail=None):
    g = grid("m")
    for y in range(N):
        for x in range(N):
            r = h01(x, y, seed + 5)
            if r > 0.992:
                g[y][x] = "l"                              # a rare blue grain
    scatter(g, seed + 3, DRIFTS, 2 + int(h01(seed, 2, 4) * 2), over="mhl")
    if detail == "twig":
        scatter(g, seed + 41, [["b....", ".bbu.", "...bu"]], 1, over="mhl")
    elif detail == "rock":                                 # a stone with a snow cap
        scatter(g, seed + 43, [[".hh.", "hhhg", "gGGl", ".ll."]], 1, over="mhl")
    elif detail == "tracks":                               # paired prints, pressed in
        scatter(g, seed + 45, [["l...", "....", "..l.", "....", "l..."], [".l..", "....", "l.l."]], 1, over="mhl")
    elif detail == "tuft":                                 # dry grass poking through
        scatter(g, seed + 47, [["t.t", "ttb", ".l."], [".t.", "tb.", ".l."]], 2, over="mhl")
    return g


SNOW_PAL = {"h": "db_white", "m": "db_ice", "l": "db_steel", "b": "db_brown", "u": "db_umber",
            "g": "db_mauve", "G": "db_slate", "t": "db_tan"}


# ------------------------------------------------------------------ ice
def ice(seed, detail=None, glints=1):
    """Ice as a SOLID surface (A25, critic: the old calm cyan with ripples read as water):
    pale ice with steel-grey glassy patches, thin broken cracks (sky blue with a white lit lip)
    and short diagonal glints top-left. No wave strokes."""
    g = grid("m")                                          # A28: a pale, frosted steel surface...
    # ...split by a network of deep cracks (A28 critic: pools of navy read as bricks or camouflage).
    # Every tile's cracks leave by the same edge points (x 6 on top and bottom, y 9 on the sides),
    # so across the sheet they join into one network, whichever variants sit side by side. The
    # dark cracks also keep white beasts standing out (rule 1).
    nx, ny = 4 + int(h01(seed, 1, 31) * 8), 4 + int(h01(seed, 2, 31) * 8)
    ends = [(6, -1), (6, N), (-1, 9), (N, 9)]
    skip = int(h01(seed, 3, 31) * 6)                       # most tiles drop one arm: dead ends, not a grid
    for e, (ex, ey) in enumerate(ends):
        if e == skip:
            continue
        steps = max(abs(ex - nx), abs(ey - ny))
        for t in range(steps + 1):
            x = int(round(nx + (ex - nx) * t / float(steps)))
            y = int(round(ny + (ey - ny) * t / float(steps)))
            for cx, cy in ((x, y), (x + 1, y) if abs(ey - ny) > abs(ex - nx) else (x, y + 1)):
                if 0 <= cx < N and 0 <= cy < N:
                    g[cy][cx] = "q"
            if 0 <= x - 1 < N and 0 <= y - 1 < N and g[y - 1][x - 1] == "m" and h01(x, y, seed + 33) < 0.4:
                g[y - 1][x - 1] = "w"                          # the lit lip on the upper-left side
    blobs(g, seed + 1, "l", 1 + int(h01(seed, 5, 1) * 2), "m", LENSES)   # frost catching the light
    cracks = [["c.....", ".cc...", "...cw.", "....c."], ["..c..", ".cw..", ".c...", "c...."],
              ["cc.....", "..ccw..", ".....cc"]]
    scatter(g, seed + 31, cracks, 1 + int(h01(seed, 8, 2) * 2), over="mlq")
    for k in range(glints):                               # light on the hard surface, top-left
        scatter(g, seed + 9 + k, [["..w", ".w.", "w.."], [".w", "w."]], 1, over="ml",
                test=lambda x, y: x < N // 2 + 2 and y < N // 2 + 2)
    if detail == "crack":                                  # one long crack across the sheet
        scatter(g, seed + 41, [["cc......", "..cw....", "...ccc..", "......cw"], ["c...", "cw..", ".cc.", "..cw"]], 2, over="ml")
    elif detail == "bubbles":                              # air trapped under the sheet
        scatter(g, seed + 43, [[".l.", "l.l", ".l."], ["ll", "ll"]], 2, over="m")
    elif detail == "snow":                                 # a little blown snow
        scatter(g, seed + 45, [[".ww.", "wwwl", ".ll."]], 1, over="ml")
    return g


# a step below the snow and the white beasts that walk on it (critic: glacier brutes vanished on db_ice)
# A28 (critic: db_sky with pale strokes read as water again): a pale, unsaturated steel surface, deep
# navy where you look into clear ice, db_ice only where it catches the light, cracks as dark broken lines
# with a white lit lip
ICE_PAL = {"w": "db_white", "m": "db_steel", "q": "db_navy", "l": "db_ice", "c": "db_indigo", "d": "db_navy"}


# ------------------------------------------------------------------ mud
CLODS = [["h.", "md"], [".h", "hd"], ["hh", "md"]]


def mud(seed, detail=None):
    """Swamp mud: brown, wet umber hollows (a dark upper wall, damp olive sheen inside) and a
    few lit clods."""
    g = grid("m")
    for y in range(N):
        for x in range(N):
            if h01(x, y, seed + 5) > 0.985:
                g[y][x] = "d"                              # grit
    blobs(g, seed + 1, "d", 2 + int(h01(seed, 5, 1) * 2), "m")           # wet hollows
    for y in range(1, N - 1):                              # damp sheen low in each hollow
        for x in range(1, N - 1):
            if g[y][x] == "d" and g[y - 1][x] == "d" and g[y - 1][x - 1] == "d" and g[y + 1][x] != "d" \
                    and h01(x, y, seed + 7) < 0.45:
                g[y][x] = "p"
    scatter(g, seed + 3, CLODS, 1 + int(h01(seed, 1, 9) * 2), over="m")
    if detail == "puddle":
        scatter(g, seed + 41, [[".ddd.", "dpqpd", "dpppd", ".mdm."], ["dddd", "dqpp", ".ddd"]], 1, over="mdp")
    elif detail == "prints":                               # a boot pair, pressed in
        scatter(g, seed + 43, [["dd...", "dp...", "...dd", "...dp"]], 1, over="mdp")
    elif detail == "root":
        scatter(g, seed + 45, [["b.....", "ubbb..", "..uubb", "....uu"]], 1, over="mdp")
    elif detail == "sprout":                               # reed shoots
        scatter(g, seed + 47, [["g.g", "GgG", ".d."], [".g", "gG", "d."]], 2, over="mdp")
    return g


MUD_PAL = {"h": "db_tan", "m": "db_brown", "d": "db_umber", "p": "db_darkolive", "q": "db_moss",
           "b": "db_bronze", "u": "db_plum", "g": "db_green", "G": "db_olive"}


# ------------------------------------------------------------------ leaf litter
# fallen leaves: lit tip (tan), body (orange / moss / bronze), shaded stem side (brown)
LEAVES = [["to", "or"], [".t", "or"], ["to.", "oor"], ["t.", "yr"], ["ty", "yr"], ["tb", "br"]]


def leaf_litter(seed, detail=None):
    """Forest floor: olive earth with darker hollows and a few fallen leaves lit top-left."""
    g = grid("m")
    for y in range(N):
        for x in range(N):
            r = h01(x, y, seed + 5)
            if r > 0.985:
                g[y][x] = "y"                              # a dry moss speck
    blobs(g, seed + 1, "d", 1 + int(h01(seed, 5, 1) * 2), "m")           # hollows
    scatter(g, seed + 3, LEAVES, 3 + int(h01(seed, 4, 2) * 2), over="md")
    if detail == "twig":
        scatter(g, seed + 41, [["b.....", ".bbr..", "...bbr"]], 1, over="mdy")
    elif detail == "acorn":
        scatter(g, seed + 43, [["rb", "tr"], ["br", "tr"]], 2, over="mdy")
    elif detail == "fern":
        scatter(g, seed + 45, [["G.G.G", ".GgG.", "..d.."]], 1, over="mdy")
    elif detail == "mushroom":
        scatter(g, seed + 47, [["kK.", "Kkr", ".w."]], 1, over="mdy")
    return g


# Art Pass 3.1 (D-090): the Rootwood Hollow's own floor (the only map that uses it widely):
# darker and browner than the Verge's marsh grass, leaves rotting to bronze, so the two regions
# no longer read as the same green field
LEAF_PAL = {"m": "db_darkolive", "d": "db_umber", "o": "db_bronze", "r": "db_umber", "y": "db_olive",
            "t": "db_tan", "b": "db_bronze", "G": "db_green", "g": "db_olive", "k": "db_rose",
            "K": "db_crimson", "w": "db_peach"}


# ------------------------------------------------------------------ swamp / sewer water
def murk(seed, detail=None):
    """Still, murky water: charcoal with soft night-dark depths and a faint teal sheen
    (lit side up-left). Moving rings and bubbles: effects/murk_anim."""
    g = grid("m")
    blobs(g, seed + 1, "l", 1 + int(h01(seed, 5, 1) * 2), "m", LENSES)   # depths
    scatter(g, seed + 3, [["hh."], ["hhh"], [".hh"]], 1 + int(h01(seed, 3, 5) * 2), over="m")
    if detail == "lily":                                   # pads: lit rim top-left, shaded bottom-right
        scatter(g, seed + 41, [[".GG.", "GggG", "gggd", ".dd."], ["GG.", "Ggd", ".d."]], 1, over="ml")
    elif detail == "flower":
        scatter(g, seed + 43, [[".GG.", "GkwG", "gggd", ".dd."]], 1, over="ml")
    elif detail == "scum":                                 # floating algae
        scatter(g, seed + 45, [[".gg..", "ggggg", "..gg."], ["gg.", "ggg"]], 2, over="ml")
    elif detail == "debris":                               # sewer: floating plank / rag
        scatter(g, seed + 47, [["bbbb", "uuuu"], ["bb", "bu"]], 1, over="ml")
    return g


SWAMP_PAL = {"m": "db_charcoal", "l": "db_night", "h": "db_teal", "G": "db_green", "g": "db_olive",
             "d": "db_darkolive", "k": "db_pink", "w": "db_white"}
SEWER_PAL = {"m": "db_charcoal", "l": "db_night", "h": "db_olive", "g": "db_darkolive", "G": "db_moss",
             "b": "db_bronze", "u": "db_umber"}


def murk_anim():
    """Transparent overlay, 24 frames at 9 fps: now and then a bubble rises, pops and leaves a
    ring that widens and fades. Few events per tile, each cell with its own phase (client)."""
    events = [(4, 5, 0), (11, 11, 12)]
    frames = []
    for f in range(24):
        g = [["."] * N for _ in range(N)]
        for (cx, cy, t0) in events:
            t = (f - t0) % 24
            if t < 2:
                pts = [(0, 0, "b")]                         # bubble
            elif t < 4:
                pts = [(0, -1, "b"), (-1, 0, "a"), (1, 0, "a"), (0, 1, "a")]
            elif t < 7:
                pts = [(-1, -1, "a"), (0, -1, "b"), (1, -1, "a"), (-2, 0, "a"), (2, 0, "a"),
                       (-1, 1, "a"), (0, 1, "a"), (1, 1, "a")]
            elif t < 9:
                pts = [(-1, -2, "a"), (1, -2, "a"), (-2, 0, "a"), (2, 0, "a"), (0, 2, "a")]
            else:
                pts = []
            for (dx, dy, ch) in pts:
                x, y = cx + dx, cy + dy
                if 1 <= x < N - 1 and 1 <= y < N - 1:
                    g[y][x] = ch
        frames.append(["".join(r) for r in g])
    return frames


# ------------------------------------------------------------------ build
def tile(sid, g, pal, notes):
    rows = ["".join(r) for r in g]
    used = set("".join(rows))
    return {"id": sid, "category": "tiles", "size": 16, "outline": "none", "notes": notes + " (tools/art/biome_art.py)",
            "palette": {".": "transparent", **{k: v for k, v in pal.items() if k in used}},
            "frames": [rows]}


FAMILIES = [
    ("snow", SNOW_PAL, "Snow: ice-blue field, sunlit swells and wind drifts (white crest, steel lee).",
     [snow(3), snow(17), snow(29), snow(41), snow(53), snow(67, "twig"), snow(79, "rock"), snow(83, "tracks")]),
    ("ice", ICE_PAL, "Ice (A25): a solid pale sheet, steel glassy patches, broken sky-blue cracks, glints.",
     [ice(3), ice(17, glints=0), ice(29), ice(41, glints=0), ice(53, "crack"), ice(67, "bubbles")]),
    ("mud", MUD_PAL, "Swamp mud: brown, wet umber hollows with an olive sheen, lit clods.",
     [mud(3), mud(17), mud(29), mud(41), mud(53, "puddle"), mud(67), mud(79, "prints"), mud(83, "sprout")]),
    ("leaf_litter", LEAF_PAL, "Leaf litter: olive forest floor, darker hollows, fallen leaves lit top-left.",
     [leaf_litter(3), leaf_litter(17), leaf_litter(29), leaf_litter(41), leaf_litter(53),
      leaf_litter(67, "twig"), leaf_litter(79, "acorn"), leaf_litter(83, "fern")]),
    ("swamp_water", SWAMP_PAL, "Swamp water: still charcoal murk, night depths, faint teal sheen (bubbles: effects/murk_anim).",
     [murk(3), murk(17), murk(29, "lily"), murk(41), murk(53, "scum"), murk(67), murk(79), murk(83, "flower")]),
    ("sewer_water", SEWER_PAL, "Sewer channel water: charcoal murk, night depths, olive sheen (bubbles: effects/murk_anim).",
     [murk(5), murk(19, "debris")]),
]


def build():
    out = []
    for tid, pal, notes, gens in FAMILIES:
        for v, g in enumerate(gens):
            sid = tid if v == 0 else "%s_v%d" % (tid, v)
            out.append(tile(sid, g, pal, notes + (" Variant %d." % v if v else "")))
    out.append({"id": "murk_anim", "category": "effects", "size": 16, "outline": "none",
                "notes": "Bubbles and fading rings over swamp and sewer water (floor_anim, 24 frames, phase per cell). (tools/art/biome_art.py)",
                "palette": {".": "transparent", "b": "db_teal", "a": "db_stone"}, "frames": murk_anim()})
    return out


if __name__ == "__main__":
    items = build()
    for d in items:
        json.dump(d, open("art_src/%s/%s.sprite.json" % (d["category"], d["id"]), "w", encoding="utf-8"), indent=2)
    print("wrote %d biome sprites" % len(items))
