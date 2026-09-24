"""Biome kit — ground tiles (art_src/tiles, 16x16, outline none, 2-3 variants each).
Snow, ice, swamp mud, swamp water and forest leaf litter. Borders between terrains are
generated at runtime from these textures (tiles.json `border` priorities), so only the
base texture is authored. DawnBringer-32, light from the top-left.

    PYTHONUTF8=1 python tools/art/biome_art.py [--preview out.png]
"""
import json, math, sys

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


def snow(seed):
    g = g16("m")
    for y in range(16):
        for x in range(16):
            v = blob(x, y, seed) + (h01(x, y, seed) - 0.5) * 0.3
            g[y][x] = "h" if v > 0.3 else ("l" if v < -0.6 else "m")
            if h01(x, y, seed + 5) < 0.025:
                g[y][x] = "w" if g[y][x] != "l" else "m"          # sparkle
    return g


def ice(seed):
    g = g16("m")
    for y in range(16):
        for x in range(16):
            v = blob(x, y, seed)
            g[y][x] = "h" if v > 0.55 else ("l" if v < -0.55 else "m")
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


def mud(seed):
    g = g16("m")
    for y in range(16):
        for x in range(16):
            n = h01(x, y, seed)
            g[y][x] = "h" if n < 0.08 else ("d" if n > 0.9 else "m")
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
            v = blob(x, y, seed)
            g[y][x] = "l" if v < -0.3 else "m"
            if (y + seed) % 4 == 0 and 3 <= (x * 2 + y + seed) % 11 <= 5:
                g[y][x] = "h"                                         # ripple streak
    for i in range(2):                                                # lily pads
        lx, ly = int(h01(i, 9, seed) * 11) + 2, int(h01(i, 8, seed) * 11) + 2
        for (dx, dy) in ((0, 0), (1, 0), (0, 1), (1, 1), (-1, 0), (-1, 1)):
            if 0 <= lx + dx < 16 and 0 <= ly + dy < 16:
                g[ly + dy][lx + dx] = "G" if dy == 0 else "g"
    return g


def leaf_litter(seed):
    g = g16("m")
    for y in range(16):
        for x in range(16):
            n = h01(x, y, seed)
            g[y][x] = "o" if n < 0.1 else ("r" if n < 0.17 else ("y" if n < 0.2 else ("d" if n > 0.88 else "m")))
    return g


PAL = {
    "snow": {"w": "db_white", "h": "db_white", "m": "db_ice", "l": "db_steel"},
    "ice": {"w": "db_white", "h": "db_ice", "m": "db_cyan", "l": "db_sky", "d": "db_navy"},
    "mud": {"h": "db_tan", "m": "db_brown", "d": "db_umber", "p": "db_darkolive", "q": "db_moss"},
    "swamp_water": {"h": "db_teal", "m": "db_charcoal", "l": "db_night", "g": "db_olive", "G": "db_green"},
    "leaf_litter": {"m": "db_olive", "d": "db_darkolive", "o": "db_orange", "r": "db_brown", "y": "db_moss"},
}
FN = {"snow": snow, "ice": ice, "mud": mud, "swamp_water": swamp_water, "leaf_litter": leaf_litter}


def build():
    out = []
    for tid, fn in FN.items():
        for v, seed in enumerate((3, 17, 29)):
            sid = tid if v == 0 else "%s_v%d" % (tid, v)
            rows = ["".join(r) for r in fn(seed)]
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
