"""The Ashfall Peaks (D-119, the region for levels 35-60): the volcano's ground, rock and lava.
Built on the mountain tiles of tools/art/cliff_art.py (the same facets, fluting, outcrops and
shadow), recoloured and with their own touches, lit from the top-left like the rest of the art:

  ash          the foot: pale grey ash, darker flecks, a cinder here and there (with depth: the
               flecks sit in small hollows, lit edge up-left)
  ash_shadow   ash at the foot of a south-facing cliff, fading down the tile
  crust        the slopes: cooled lava crust, dark plates split by thin glowing cracks
  obsidian     the plateau: black glassy ground with a violet sheen on the lit facets
  hot_rock     the crater floor: crust with more, brighter cracks
  basalt_cliff / basalt_cliff_face / basalt_ledge   the terraces' rock: dark basalt, lava glowing
               in the cracks instead of grass; the face has an ash lip and fluted columns
  lava         molten pools (not walkable): crimson and orange swirls, a yellow-white core,
               a dark crust drifting at the rim

  python tools/art/volcano_art.py
  godot --headless --path . --script res://tools/sprite_forge.gd -- art_src/tiles/<each written file>
"""
import json
import math
import os
import sys

import types

# the mountain tiles' drawing functions only: cliff_art.py writes its own tiles when it runs, and
# some of them were redrawn later by other scripts, so its writes must not run again from here
_src = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "cliff_art.py"), encoding="utf-8").read()
CA = types.ModuleType("cliff_art_defs")
exec(compile(_src[:_src.index('\nwrite("cliff", ')], "cliff_art.py", "exec"), CA.__dict__)

N = 16
hsh = CA.hsh

# the mountain palette letters, recoloured: grass -> ash / glow, rock -> basalt
PAL_BASALT = dict(CA.PAL, o="db_stone", g="db_orange", m="db_crimson", r="db_slate",
                  M="db_slate", D="db_charcoal", T="db_charcoal", C="db_night", u="db_black", Y="db_stone", n="db_white")
PAL_BASALT_FACE = dict(PAL_BASALT, o="db_slate", g="db_stone", r="db_charcoal", m="db_crimson")   # an ash lip, not snow
PAL_SHADOW = dict(PAL_BASALT, o="db_slate", r="db_stone", C="db_charcoal")   # review: the ash's own grey, darker toward the cliff


def ash(seed):
    """Pale ash with darker flecks in small hollows (a lit rim up-left, the dark inside), a cinder."""
    g = [["o" if hsh(x, y, seed) < 0.9 else "q" for x in range(N)] for y in range(N)]
    for k in range(5):
        x, y = 1 + int(hsh(k, 1, seed + 3) * 13), 1 + int(hsh(k, 2, seed + 3) * 13)
        g[y][x] = "r"
        g[y][x + 1] = "C" if k % 2 else "r"
        g[y - 1][x] = "W"                                       # the hollow's lit lip
    if seed % 2:
        x, y = 3 + int(hsh(3, 7, seed) * 9), 3 + int(hsh(4, 7, seed) * 9)
        g[y][x], g[y][x + 1], g[y + 1][x] = "m", "g", "C"         # a cinder still warm
    return g


PAL_ASH = {"o": "db_slate", "q": "db_steel", "W": "db_steel", "r": "db_stone", "C": "db_charcoal", "m": "db_crimson", "g": "db_orange"}   # pale ash: the hounds stand off it


def crust(seed, cracks=6, bright=False):
    """Cooled lava: dark plates (facets lit top-left) split by thin glowing cracks."""
    g = [["T"] * N for _ in range(N)]
    for (x, y), c in CA.facets(seed, 7).items():
        g[y][x] = c
    for k in range(cracks):                                     # a crack runs a few pixels
        x, y = int(hsh(k, 5, seed) * 15), int(hsh(k, 6, seed) * 15)
        for i in range(3 + int(hsh(k, 7, seed) * 3)):
            if 0 <= x < N and 0 <= y < N and g[y][x] in "Cu":
                g[y][x] = "g" if (bright and i % 2 == 0) else "m"
            x += 1 if hsh(k, i, seed) < 0.6 else 0
            y += 1 if hsh(k, i + 9, seed) < 0.5 else 0
    return g


PAL_CRUST = {"M": "db_slate", "D": "db_charcoal", "T": "db_charcoal", "C": "db_night", "u": "db_black",
             "m": "db_crimson", "g": "db_orange"}
PAL_HOT = dict(PAL_CRUST, g="db_yellow", m="db_orange", u="db_crimson")


def obsidian(seed):
    """Black glass: big facets, the lit ones with a violet sheen and a white glint."""
    g = [["T"] * N for _ in range(N)]
    for (x, y), c in CA.facets(seed, 6).items():
        g[y][x] = c
    for k in range(2):
        x, y = 2 + int(hsh(k, 3, seed) * 12), 2 + int(hsh(k, 4, seed) * 12)
        if g[y][x] == "M":
            g[y][x] = "W"
    return g


PAL_OBSIDIAN = {"M": "db_plum", "D": "db_night", "T": "db_black", "C": "db_charcoal", "u": "db_black", "W": "db_mauve"}   # black glass, a plum sheen (indigo read as water)


def cinder_path(seed):
    """The trail: packed cinders, warm brown-grey, darker grit, a fleck of red now and then."""
    g = [["o" if hsh(x, y, seed) < 0.7 else "r" for x in range(N)] for y in range(N)]
    for k in range(6):
        x, y = int(hsh(k, 1, seed + 5) * 15), int(hsh(k, 2, seed + 5) * 15)
        g[y][x] = "C"
        if k % 3 == 0:
            g[y][x + 1 if x < 15 else x] = "m"
    for k in range(4):                                          # pebbles, lit up-left
        x, y = 1 + int(hsh(k, 3, seed) * 13), 1 + int(hsh(k, 4, seed) * 13)
        g[y][x], g[y + 1][x] = "q", "C"
    return g


PAL_CINDER_PATH = {"o": "db_umber", "r": "db_charcoal", "C": "db_night", "m": "db_crimson", "q": "db_brown"}   # dark: monsters stand off it


def lava(seed):
    """Molten rock: swirling bands, a bright core, dark crust floating at the edges."""
    g = [["c"] * N for _ in range(N)]
    for y in range(N):
        for x in range(N):
            v = math.sin(x * 0.7 + seed) + math.sin(y * 0.55 - seed * 0.7) + math.sin((x + y) * 0.35 + seed * 1.3)
            g[y][x] = "Y" if v > 1.9 else "y" if v > 1.1 else "o" if v > 0.0 else "c" if v > -1.2 else "K"
    for k in range(3):                                          # crust floating
        x, y = int(hsh(k, 1, seed) * 13), int(hsh(k, 2, seed) * 13)
        g[y][x], g[y][x + 1], g[y + 1][x + 1] = "K", "C", "K"
    return g


PAL_LAVA = {"c": "db_crimson", "o": "db_orange", "y": "db_yellow", "Y": "db_white", "K": "db_black", "C": "db_charcoal"}


def write(name, frame, notes, pal):
    CA.write(name, frame, notes + " (tools/art/volcano_art.py)", pal)


written = []


def w(name, frame, notes, pal):
    write(name, frame, notes, pal)
    written.append(name)


w("ash", ash(2), "Ash (D-119): the volcano's foot, pale ash with dark flecks in lit hollows.", PAL_ASH)
w("ash_v1", ash(5), "Ash variant with a warm cinder.", PAL_ASH)
w("ash_v2", ash(8), "Ash variant.", PAL_ASH)
w("ash_shadow", CA.shadow(5), "Ash in a cliff's shadow.", PAL_SHADOW)
w("ash_shadow_v1", CA.shadow(11), "Ash shadow variant.", PAL_SHADOW)
w("crust", crust(3), "Lava crust (D-119): the slopes, dark plates split by glowing cracks.", PAL_CRUST)
w("crust_v1", crust(9), "Lava crust variant.", PAL_CRUST)
w("crust_v2", crust(14, 4), "Lava crust variant, fewer cracks.", PAL_CRUST)
w("obsidian", obsidian(4), "Obsidian (D-119): the plateau, black glass with a violet sheen.", PAL_OBSIDIAN)
w("obsidian_v1", obsidian(10), "Obsidian variant.", PAL_OBSIDIAN)
w("hot_rock", crust(6, 9, True), "Hot rock (D-119): the crater floor, bright cracks all over.", PAL_HOT)
w("hot_rock_v1", crust(12, 9, True), "Hot rock variant.", PAL_HOT)
w("basalt_cliff", CA.cliff(6), "Basalt cliff top (D-119): dark facets, lava glowing in the cracks.", PAL_BASALT)
w("basalt_cliff_v1", CA.cliff(19), "Basalt cliff top variant.", PAL_BASALT)
w("basalt_cliff_face", CA.face(5), "Basalt cliff front (D-119): a lip of ash over fluted basalt columns.", PAL_BASALT_FACE)
w("basalt_cliff_face_v1", CA.face(11), "Basalt cliff front variant.", PAL_BASALT_FACE)
w("basalt_ledge", CA.ledge(7), "Basalt ledge (D-119): outcrops through the ash on a rim facing away.", PAL_BASALT)
w("basalt_ledge_v1", CA.ledge(13), "Basalt ledge variant.", PAL_BASALT)
w("cinder_path", cinder_path(2), "Cinder path (D-119): the volcano's trail, packed cinders.", PAL_CINDER_PATH)
w("cinder_path_v1", cinder_path(7), "Cinder path variant.", PAL_CINDER_PATH)
w("lava", lava(1), "Lava (D-119): a molten pool, not walkable.", PAL_LAVA)
w("lava_v1", lava(4), "Lava variant.", PAL_LAVA)
w("lava_v2", lava(7), "Lava variant (review: a lake showed the tile repeating).", PAL_LAVA)
w("lava_v3", lava(11), "Lava variant.", PAL_LAVA)

if __name__ == "__main__":
    print("volcano tiles written:", " ".join(written))


# ---- part 2 (D-120): the magma caverns under the crater ----------------------------------------
# The cave wall, floor and mouth recoloured (the same drawing, so they read as one family with the
# other caves): basalt walls with embers in the cracks, a dark floor whose light cracks glow, and a
# basalt mouth whose arch glows like a forge.
import glob                                              # noqa: E402

MAGMA_WALL = {"db_stone": "db_slate", "db_charcoal": "db_charcoal", "db_night": "db_black", "db_slate": "db_stone",
              "db_plum": "db_umber", "db_mauve": "db_slate",                 # warm dark cracks (crimson read as brick)
              "db_olive": "db_crimson", "db_teal": "db_orange"}              # review: the moss of one face variant glows instead
MAGMA_FLOOR = {"db_stone": "db_charcoal", "db_charcoal": "db_night", "db_slate": "db_slate", "db_mauve": "db_crimson"}
MAGMA_MOUTH = {"db_steel": "db_stone", "db_mauve": "db_slate", "db_slate": "db_charcoal", "db_stone": "db_charcoal",
               "db_charcoal": "db_night", "db_night": "db_black", "db_ice": "db_orange", "db_olive": "db_crimson",
               "db_moss": "db_orange", "db_cyan": "db_yellow", "db_indigo": "db_crimson"}


def recolour(src, dst, table, what):
    d = json.load(open(src, encoding="utf-8"))
    d["id"] = os.path.basename(dst).replace(".sprite.json", "")
    d["palette"] = {k: table.get(v, v) for k, v in d["palette"].items()}
    d["notes"] = "%s: %s recoloured by tools/art/volcano_art.py." % (what, os.path.basename(src).replace(".sprite.json", ""))
    with open(dst, "w", encoding="utf-8", newline="\n") as fh:
        json.dump(d, fh, indent=2)
    written.append(d["id"])


for f in sorted(glob.glob("art_src/tiles/cave_wall*.sprite.json")):
    recolour(f, f.replace("cave_wall", "magma_cave_wall"), MAGMA_WALL, "Magma cave (D-120)")
for f in sorted(glob.glob("art_src/tiles/cave_floor*.sprite.json"))[:4]:
    recolour(f, f.replace("cave_floor", "magma_cave_floor"), MAGMA_FLOOR, "Magma cave floor (D-120)")
recolour("art_src/objects/cave_mouth.sprite.json", "art_src/objects/basalt_mouth.sprite.json", MAGMA_MOUTH,
         "Basalt cave mouth (D-120): the crater's way down, the arch glowing like a forge")
print("magma cave tiles written")


# ---- review (D-121): the lava moves ------------------------------------------------------------
def lava_anim():
    """Overlay for the lava tile (floor_anim, 24 frames at the client's 9 fps, phase per cell): a
    blister swells (crimson rim, orange, a yellow then white-hot core), bursts into a ring and
    two sparks, and fades; two of them at different times, so a pool never pulses all at once."""
    frames = []
    events = [(4, 5, 0), (10, 10, 12)]
    for f in range(24):
        g = [["."] * N for _ in range(N)]
        for (cx, cy, t0) in events:
            t = (f - t0) % 24
            if t < 3:                                                   # a bright point appears
                g[cy][cx] = "y"
            elif t < 7:                                                 # the blister swells
                for dx, dy in ((0, 0), (1, 0), (0, 1), (1, 1)):
                    g[cy + dy][cx + dx] = "W" if (dx, dy) == (0, 0) else "y"
                for dx, dy in ((-1, 0), (2, 0), (0, -1), (1, -1), (0, 2), (1, 2)):
                    g[cy + dy][cx + dx] = "o" if t < 5 else "c"
            elif t < 9:                                                 # it bursts: a ring, two sparks
                for dx, dy in ((-1, -1), (2, -1), (-1, 2), (2, 2), (-2, 0), (3, 1)):
                    g[cy + dy][cx + dx] = "o"
                g[cy - 2][cx], g[cy - 3 + (t - 7)][cx + 1] = "y", "W"
            elif t < 11:                                                # the ring cools and fades
                for dx, dy in ((-1, -1), (2, -1), (-1, 2), (2, 2)):
                    g[cy + dy][cx + dx] = "c"
        frames.append(["".join(r) for r in g])
    return frames


d = {"id": "lava_anim", "category": "effects", "size": 16, "outline": "none",
     "notes": "Blisters swelling and bursting over the lava (floor_anim, 24 frames, phase per cell). (tools/art/volcano_art.py)",
     "palette": {".": "transparent", "c": "db_crimson", "o": "db_orange", "y": "db_yellow", "W": "db_white"},
     "frames": lava_anim()}
with open("art_src/effects/lava_anim.sprite.json", "w", encoding="utf-8", newline="\n") as fh:
    json.dump(d, fh, indent=2)
print("lava_anim written")
