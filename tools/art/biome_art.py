"""Biome kit — ground tiles (art_src/tiles, 16x16, outline none, 2-3 variants each).
Snow, ice, swamp mud, swamp water and forest leaf litter. Borders between terrains are
generated at runtime from these textures (tiles.json `border` priorities), so only the
base texture is authored. DawnBringer-32, light from the top-left.

    PYTHONUTF8=1 python tools/art/biome_art.py [--preview out.png]
"""
import json, math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from ground_art import fbm, scatter

def h01(x, y, s=0):
    v = (x * 374761393 + y * 668265263 + s * 2246822519) & 0xFFFFFFFF
    v = ((v ^ (v >> 13)) * 1274126177) & 0xFFFFFFFF
    return ((v ^ (v >> 16)) & 0xFFFF) / 65536.0


def g16(k="m"):
    return [[k] * 16 for _ in range(16)]


def blob(x, y, seed):
    """Soft, tileable low-frequency noise in [-1, 1] (period 16)."""
    k = 2 * math.pi / 16
    return (math.sin(x * k * 2 + seed) + math.sin(y * k * 2 + seed * 1.7) + math.sin((x + y) * k + seed * 0.3)) / 3


def snow(seed, detail=None):
    """Soft drifts (white) on ice-blue snow; every drift is shaded on its bottom-right
    (light from the top-left). Seam-safe noise from ground_art (variants join)."""
    g = g16("m")
    for y in range(16):
        for x in range(16):
            if fbm(x, y, seed, 111) > 0.6:
                g[y][x] = "h"
    for y in range(15, 0, -1):
        for x in range(15, 0, -1):
            if g[y][x] == "m" and g[y - 1][x - 1] == "h" and g[y - 1][x] == "h" and 0 < x < 15 and 0 < y < 15:
                g[y][x] = "l"                                          # drift shade
    for y in range(1, 15):
        for x in range(1, 15):
            if g[y][x] == "h" and h01(x, y, seed + 5) < 0.03:
                g[y][x] = "w"                                          # sparkle (rare)
    if detail == "twig":
        scatter(g, seed + 41, [["u...", ".uu.", "..bu"]], 1, over="mhl")
    elif detail == "rock":
        scatter(g, seed + 43, [["hh.", "gGl", ".ll"]], 1, over="mhl")
    elif detail == "tracks":
        scatter(g, seed + 45, [["l.l.", "....", ".l.l"]], 1, over="mhl")
    return g


def ice(seed):
    g = g16("m")
    for y in range(16):
        for x in range(16):
            v = fbm(x, y, seed, 121)
            g[y][x] = "h" if v > 0.64 else ("l" if v < 0.3 else "m")
    for i in range(3):                                           # short glints
        gx, gy = int(h01(i, 2, seed) * 13) + 1, int(h01(i, 3, seed) * 13) + 1
        for k in range(3):
            if gx + k < 16 and gy - k >= 0:
                g[gy - k][gx + k] = "w"
    cx, cy = int(h01(1, 1, seed) * 10) + 3, int(h01(2, 1, seed) * 10) + 3    # hairline crack
    for i in range(6):
        if 0 <= cx < 16 and 0 <= cy < 16:
            g[cy][cx] = "d"
        cx += 1 if h01(i, 3, seed) < 0.6 else -1
        cy += 1 if h01(i, 4, seed) < 0.5 else 0
    return g


def mud(seed, puddle=False):
    g = g16("m")
    for y in range(16):
        for x in range(16):
            if fbm(x, y, seed, 131) < 0.3:
                g[y][x] = "d"                                     # wet hollows
    scatter(g, seed + 3, [["h.", "hd"], [".h", "hd"], ["hh", ".d"]], 3, over="md")   # lit clods
    if not puddle:
        return g
    px, py = int(h01(5, 5, seed) * 9) + 3, int(h01(6, 5, seed) * 9) + 3     # puddle
    for y in range(16):
        for x in range(16):
            if ((x - px) / 3.2) ** 2 + ((y - py) / 2.0) ** 2 <= 1.0:
                g[y][x] = "p" if y > py - 1 else "q"
    return g


def swamp_water(seed):
    g = g16("m")
    for y in range(16):
        for x in range(16):
            v = fbm(x, y, seed, 151)
            g[y][x] = "l" if v < 0.38 else "m"
            if (y + seed) % 4 == 0 and 3 <= (x * 2 + y + seed) % 11 <= 5:
                g[y][x] = "h"                                         # ripple streak
    for i in range(2):                                                # lily pads
        lx, ly = int(h01(i, 9, seed) * 11) + 2, int(h01(i, 8, seed) * 11) + 2
        for (dx, dy) in ((0, 0), (1, 0), (0, 1), (1, 1), (-1, 0), (-1, 1)):
            if 0 <= lx + dx < 16 and 0 <= ly + dy < 16:
                g[ly + dy][lx + dx] = "G" if dy == 0 else "g"
    return g


def leaf_litter(seed):
    """Forest floor: olive ground, darker hollows, fallen leaves lit on the top-left."""
    g = g16("m")
    for y in range(16):
        for x in range(16):
            if fbm(x, y, seed, 141) < 0.32:
                g[y][x] = "d"
    leaves = [["o.", "or"], [".o", "or"], ["oo", ".r"], ["y.", "yd"], ["r.", "rd"], ["oy", "r."]]
    scatter(g, seed + 3, leaves, 7, over="md")
    return g


PAL = {
    "snow": {"w": "db_cyan", "h": "db_white", "m": "db_ice", "l": "db_steel", "u": "db_umber", "b": "db_brown",
             "g": "db_slate", "G": "db_stone"},
    "ice": {"w": "db_white", "h": "db_ice", "m": "db_cyan", "l": "db_sky", "d": "db_navy"},
    "mud": {"h": "db_tan", "m": "db_brown", "d": "db_umber", "p": "db_darkolive", "q": "db_moss"},
    "swamp_water": {"h": "db_teal", "m": "db_charcoal", "l": "db_night", "g": "db_olive", "G": "db_green"},
    "leaf_litter": {"m": "db_olive", "d": "db_darkolive", "o": "db_orange", "r": "db_brown", "y": "db_moss"},
}
FN = {"snow": snow, "ice": ice, "mud": mud, "swamp_water": swamp_water, "leaf_litter": leaf_litter}


def build():
    out = []
    for tid, fn in FN.items():
        gens = [fn(sd) for sd in (3, 17, 29)]
        if tid == "snow":                                            # big snowfields: more variants
            gens += [snow(41), snow(53), snow(67, "twig"), snow(79, "rock"), snow(83, "tracks")]
        elif tid == "mud":
            gens += [mud(41), mud(53, puddle=True)]
        elif tid == "leaf_litter":
            gens += [leaf_litter(41), leaf_litter(53)]
        for v, gg in enumerate(gens):
            sid = tid if v == 0 else "%s_v%d" % (tid, v)
            rows = ["".join(r) for r in gg]
            used = set("".join(rows))
            out.append({"id": sid, "category": "tiles", "size": 16, "outline": "none",
                        "notes": "Biome kit ground tile (tools/art/biome_art.py).",
                        "palette": {".": "transparent", **{k: c for k, c in PAL[tid].items() if k in used}},
                        "frames": [rows]})
    return out


if __name__ == "__main__":
    items = build()
    if "--preview" in sys.argv:
        from PIL import Image
        cols = json.load(open("art_src/palette.json", encoding="utf-8"))["colors"]
        sc = 3
        img = Image.new("RGB", (len(FN) * 3 * 16 * sc, 3 * 16 * sc), (0, 0, 0))
        for t, tid in enumerate(FN):
            vs = [d for d in items if d["id"] == tid or d["id"].startswith(tid + "_v")]
            for ty in range(3):
                for tx in range(3):
                    d = vs[(tx + ty * 2) % len(vs)]
                    for y, r in enumerate(d["frames"][0]):
                        for x, ch in enumerate(r):
                            v = cols[d["palette"][ch]]
                            c = tuple(int(v[j:j + 2], 16) for j in (1, 3, 5))
                            for a in range(sc):
                                for b in range(sc):
                                    img.putpixel(((t * 3 + tx) * 16 * sc + x * sc + a, (ty * 16 + y) * sc + b), c)
        img.save(sys.argv[sys.argv.index("--preview") + 1])
        print("preview written")
    else:
        for d in items:
            json.dump(d, open("art_src/tiles/%s.sprite.json" % d["id"], "w", encoding="utf-8"), indent=2)
        print("wrote %d biome tiles" % len(items))
