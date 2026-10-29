"""Mountain cliffs (art round A27, 2026-10-28). The first mountain (tools/art/mountain_layout.py)
first used the cave wall for its terraces, and outdoors it read wrong: a low mossy fence where
the drop faced south, a black hole where two walls stacked. Two tiles of their own:

  cliff       the rock of a terrace seen from above: weathered facets lit top-left, grey with
              a warm cast, a tuft of grass in the cracks (autoface: the top of the band)
  cliff_face  its front, drawn under it where lower ground lies south: a grass lip hanging over
              the edge, then a fluted rock face darkening down to a shadow on the grass below
  ledge       the rim where the drop faces away (north, east, west): a row of rounded outcrops
              breaking through the grass; no front to show

and the ground that tells the height (critic, A27: "every terrace the same green"):
  scree        the slopes: darker grass with gravel
  alpine       the plateau: a dry, straw-coloured upland meadow
  cliff_shadow the lower ground at the foot of a south-facing cliff
The rock is kept dark and warm so it never reads as ice beside the snow.
snow_cliff, snow_ledge, snow_scree, snow_shadow (A28): the same with snow for grass, for the Wyrm's Spine.
mesa_cliff, mesa_scree, mesa_shadow (A29): red sandstone over sand, for the High Mesas (its other rims: desert_art.py).

  python tools/art/cliff_art.py
  godot --headless --path . --script res://tools/sprite_forge.gd -- art_src/tiles/cliff*.sprite.json art_src/tiles/ledge*.sprite.json
      art_src/tiles/scree*.sprite.json art_src/tiles/alpine*.sprite.json art_src/tiles/snow_cliff*.sprite.json
      art_src/tiles/snow_ledge*.sprite.json art_src/tiles/snow_scree*.sprite.json art_src/tiles/snow_shadow*.sprite.json
      art_src/tiles/mesa_*.sprite.json
"""
import json
import math

N = 16
PAL = {"Y": "db_moss", "n": "db_tan", "W": "db_white", "S": "db_steel", "T": "db_stone", "D": "db_slate", "M": "db_mauve", "C": "db_charcoal",
       "K": "db_night", "o": "db_olive", "g": "db_green", "m": "db_moss", "r": "db_darkolive", "u": "db_umber"}


def hsh(x, y, s=0):
    return (((x * 73856093) ^ (y * 19349663) ^ (s * 83492791)) % 1000) / 1000.0


def facets(seed, n_cells, w=N, h=N, y0=0):
    """Rock seen from above: Voronoi facets, each lit on its upper left, cracks between."""
    pts = [(hsh(k, 1, seed) * w, y0 + hsh(k, 2, seed) * h) for k in range(n_cells)]
    out = {}
    for y in range(y0, y0 + h):
        for x in range(w):
            d = sorted(((x - px) ** 2 + (y - py) ** 2, i) for i, (px, py) in enumerate(pts)
                       for px, py in [(px + dx, py) for dx in (-w, 0, w)])
            (d1, i1), (d2, _) = d[0], d[1]
            if math.sqrt(d2) - math.sqrt(d1) < 0.9:
                out[(x, y)] = "C" if hsh(x, y, seed + 1) < 0.7 else "u"   # the crack between two facets
                continue
            px, py = pts[i1]
            lit = (px - x) + (py - y)                               # towards the light, top-left
            out[(x, y)] = "M" if lit > 2.6 else "D" if lit > -1.0 else "T"
    return out


def cliff(seed):
    g = [["T"] * N for _ in range(N)]
    for (x, y), c in facets(seed, 6).items():
        g[y][x] = c
    for k in range(2):                                              # grass in the cracks
        x, y = int(hsh(k, 5, seed) * 14) + 1, int(hsh(k, 6, seed) * 13) + 1
        if g[y][x] in "Cu":
            g[y][x], g[y - 1][x] = "m", "g"
    return g


def face(seed, moss=False):
    g = [["C"] * N for _ in range(N)]
    for x in range(N):                                              # the grass lip over the edge
        hang = 2 + (1 if hsh(x, 0, seed) < 0.35 else 0) + (1 if hsh(x, 9, seed) < 0.12 else 0)
        for y in range(hang):
            g[y][x] = "g" if y == hang - 1 else "o"
        g[hang][x] = "r"                                            # its shadow on the rock
        col = (x + int(hsh(x // 3, 1, seed) * 3)) % 5              # fluting: vertical ribs of rock
        for y in range(hang + 1, N):
            depth = (y - hang) / float(N - hang)
            if col == 0:
                c = "M" if depth < 0.3 else "D"
            elif col in (1, 2):
                c = "D" if depth < 0.55 else "T"
            elif col == 3:
                c = "T" if depth < 0.7 else "u"
            else:
                c = "D" if depth < 0.6 else "C"
            if hsh(x, y, seed + 3) < 0.07:
                c = "C"                                             # pits
            if (y + seed) % 6 == 0 and hsh(x, y, seed) < 0.6 and c in "DT":
                c = "C"                                             # strata
            g[y][x] = c
    for x in range(N):                                              # where it meets the grass below
        g[N - 1][x] = "r" if hsh(x, 15, seed) < 0.6 else "C"
    if moss:
        for k in range(5):
            x, y = int(hsh(k, 7, seed) * 15), 5 + int(hsh(k, 8, seed) * 8)
            g[y][x] = "m"
            if y + 1 < N - 1:
                g[y + 1][x] = "r"
    return g


def ledge(seed):
    g = [["o"] * N for _ in range(N)]
    for y in range(N):
        for x in range(N):
            if hsh(x, y, seed + 2) < 0.08:
                g[y][x] = "g"
    # a cluster of outcrops filling most of the tile, so the rim reads as one band of rock
    # whichever way it runs (along a north edge or down an east or west one)
    base = [(4, 4, 4), (11, 5, 4), (5, 11, 4), (12, 12, 3)]
    stones = [(cx + int(hsh(k, 1, seed) * 3) - 1, cy + int(hsh(k, 2, seed) * 3) - 1, r + (1 if hsh(k, 3, seed) < 0.3 else 0))
              for k, (cx, cy, r) in enumerate(base)]
    for cx, cy, r in stones:
        for y in range(N):
            for x in range(N):
                dx, dy = x - cx, (y - cy) * 1.25
                d = math.hypot(dx, dy)
                if d <= r + 1.2 and d > r and dy > 0 and g[y][x] in "og":
                    g[y][x] = "r"                                   # shadow on the grass, below
                if d <= r:
                    lit = -dx - dy
                    g[y][x] = "M" if lit > r * 0.9 else "D" if lit > -r * 0.2 else "T" if lit > -r * 0.9 else "C"
    return g


def scree(seed, dark=0.32):
    """The slopes (L1): darker, stonier grass with gravel; the climb shows in the ground.
    Under snow (dark=0.06) the snow stays clean and only the gravel shows through."""
    g = [["o" if hsh(x, y, seed) >= dark else "r" for x in range(N)] for y in range(N)]
    for k in range(6):
        x, y = int(hsh(k, 1, seed + 4) * 14), int(hsh(k, 2, seed + 4) * 14)
        g[y][x], g[y][x + 1] = "M", "D"
        g[y + 1][x], g[y + 1][x + 1] = "T", "C"
    for k in range(2):
        x, y = int(hsh(k, 3, seed) * 15), 1 + int(hsh(k, 4, seed) * 14)
        g[y][x], g[y - 1][x] = "g", "g"
    return g


def alpine(seed):
    """The plateau (L2): a dry upland meadow, straw-coloured, bare earth and rock showing."""
    g = [["Y" if hsh(x, y, seed) < 0.74 else "o" for x in range(N)] for y in range(N)]
    for k in range(5):
        x, y = int(hsh(k, 1, seed + 2) * 15), 1 + int(hsh(k, 2, seed + 2) * 14)
        g[y][x], g[y - 1][x] = "n", "Y"                                    # straw tufts
    if seed % 3 == 0:                                                      # a bare stone
        x, y = 4 + int(hsh(1, 7, seed) * 8), 4 + int(hsh(2, 7, seed) * 8)
        g[y][x], g[y][x + 1], g[y + 1][x], g[y + 1][x + 1] = "M", "D", "T", "C"
        g[y + 2][x], g[y + 2][x + 1] = "r", "r"
    return g


def shadow(seed):
    """The ground at the foot of a cliff that faces south: its shadow, fading down the tile."""
    g = [["o"] * N for _ in range(N)]
    for y in range(N):
        for x in range(N):
            r = hsh(x, y, seed)
            if y < 3:
                g[y][x] = "C" if r < 0.55 else "r"
            elif y < 7:
                g[y][x] = "r" if r < 0.8 else "C" if r < 0.85 else "o"
            elif y < 10:
                g[y][x] = "r" if r < 0.4 else "o"
    return g


# A28: the same rock under snow (Wyrm's Spine): the grass becomes snow, its shadow blue-grey
PAL_SNOW = dict(PAL, o="db_white", g="db_ice", r="db_steel", m="db_steel")
PAL_SNOW_SHADOW = dict(PAL_SNOW, C="db_slate", r="db_steel")

# A29: red sandstone in the desert (High Mesas): the grass becomes sand, the rock rust and umber
PAL_MESA = dict(PAL, o="db_tan", g="db_peach", r="db_bronze", m="db_bronze",
                M="db_orange", D="db_brown", T="db_brown", C="db_umber", u="db_umber")   # few, soft cracks: calmer
PAL_MESA_SHADOW = dict(PAL_MESA, C="db_brown", r="db_bronze")


def write(name, frame, notes, pal=PAL):
    d = {"id": name, "category": "tiles", "size": 16, "outline": "none", "notes": notes, "palette": pal,
         "frames": [["".join(r) for r in frame]]}
    json.dump(d, open("art_src/tiles/%s.sprite.json" % name, "w", encoding="utf-8", newline="\n"), indent=2)


write("cliff", cliff(3), "Cliff top (A27): weathered rock facets lit top-left. Front: cliff_face. (tools/art/cliff_art.py)")
write("cliff_v1", cliff(8), "Cliff top variant.")
write("cliff_v2", cliff(21), "Cliff top variant.")
write("cliff_face", face(2), "Cliff front (A27): grass lip over the edge, fluted rock darkening down.")
write("cliff_face_v1", face(7), "Cliff front variant.")
write("cliff_face_v2", face(12, moss=True), "Cliff front variant with moss.")
write("ledge", ledge(4), "Ledge (A27): outcrops breaking through the grass on a terrace rim facing away.")
write("ledge_v1", ledge(11), "Ledge variant.")
write("ledge_v2", ledge(17), "Ledge variant.")
write("snow_cliff", cliff(5), "Snowy cliff top (A28): the cliff's rock with snow in the cracks.", PAL_SNOW)
write("snow_cliff_v1", cliff(14), "Snowy cliff top variant.", PAL_SNOW)
write("snow_cliff_face", face(3), "Snowy cliff front (A28): a lip of snow over the fluted rock.", PAL_SNOW)
write("snow_cliff_face_v1", face(10), "Snowy cliff front variant.", PAL_SNOW)
write("snow_ledge", ledge(6), "Snowy ledge (A28): outcrops breaking through the snow.", PAL_SNOW)
write("snow_ledge_v1", ledge(19), "Snowy ledge variant.", PAL_SNOW)
write("snow_scree", scree(4, 0.06), "Rocky snow (A28): the Wyrm's Spine's slopes, gravel through the snow.", PAL_SNOW)
write("snow_scree_v1", scree(11, 0.06), "Rocky snow variant.", PAL_SNOW)
write("snow_scree_v2", scree(18, 0.06), "Rocky snow variant.", PAL_SNOW)
write("snow_shadow", shadow(6), "Snow in a cliff's shadow (A28): blue-grey, fading down.", PAL_SNOW_SHADOW)
write("snow_shadow_v1", shadow(15), "Snow shadow variant.", PAL_SNOW_SHADOW)
write("mesa_cliff", cliff(4), "Mesa top (A29): red sandstone facets lit top-left, sand in the cracks.", PAL_MESA)
write("mesa_cliff_v1", cliff(16), "Mesa top variant.", PAL_MESA)
write("mesa_cliff_face", face(4), "Mesa front (A29): a lip of sand over fluted red sandstone.", PAL_MESA)
write("mesa_cliff_face_v1", face(9), "Mesa front variant.", PAL_MESA)
write("mesa_scree", scree(6, 0.2), "Stony sand (A29): the High Mesas' slopes, gravel in the sand.", PAL_MESA)
write("mesa_scree_v1", scree(13, 0.2), "Stony sand variant.", PAL_MESA)
write("mesa_shadow", shadow(7), "Sand in a mesa's shadow (A29).", PAL_MESA_SHADOW)
write("mesa_shadow_v1", shadow(17), "Mesa shadow variant.", PAL_MESA_SHADOW)
write("scree", scree(2), "Scree (A27): the mountain slopes, darker grass with gravel.")
write("scree_v1", scree(9), "Scree variant.")
write("scree_v2", scree(15), "Scree variant.")
write("alpine", alpine(3), "Upland meadow (A27): dry straw-coloured grass of a mountain plateau.")
write("alpine_v1", alpine(4), "Upland meadow variant.")
write("alpine_v2", alpine(6), "Upland meadow variant with a bare stone.")
write("cliff_shadow", shadow(5), "Cliff shadow (A27): ground at the foot of a south-facing cliff.")
write("cliff_shadow_v1", shadow(13), "Cliff shadow variant.")
print("cliff tiles written")
