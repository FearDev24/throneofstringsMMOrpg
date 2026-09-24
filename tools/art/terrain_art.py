"""Reusable terrain tiles: rock mass (top) and cliff front (face), seamless.
Cells-based stones (wrapping Voronoi) so neighbouring tiles join without visible seams.

    PYTHONUTF8=1 python tools/art/terrain_art.py [--preview out.png]
"""
import json, math, sys

def h01(x, y, s=0):
    v = (x * 374761393 + y * 668265263 + s * 2246822519) & 0xFFFFFFFF
    v = ((v ^ (v >> 13)) * 1274126177) & 0xFFFFFFFF
    return ((v ^ (v >> 16)) & 0xFFFF) / 65536.0


def seeds(seed, n=6):
    return [(h01(i, 1, seed) * 16, h01(i, 2, seed) * 16) for i in range(n)]


def wrap_d(ax, ay, bx, by):
    dx = min(abs(ax - bx), 16 - abs(ax - bx))
    dy = min(abs(ay - by), 16 - abs(ay - by))
    return math.hypot(dx, dy), (bx - ax, by - ay)


def rock_top(seed):
    pts = seeds(seed)
    g = [["M"] * 16 for _ in range(16)]
    for y in range(16):
        for x in range(16):
            ds = sorted((wrap_d(x + 0.5, y + 0.5, px, py)[0], i) for i, (px, py) in enumerate(pts))
            d1, i1 = ds[0]
            d2 = ds[1][0]
            if d2 - d1 < 1.0:
                g[y][x] = "K"                                  # crack between stones
                continue
            px, py = pts[i1]
            dx = ((x + 0.5 - px + 8) % 16) - 8
            dy = ((y + 0.5 - py + 8) % 16) - 8
            l = (-dx - dy) / 6.0
            v = l + (h01(x, y, seed + 9) - 0.5) * 0.4
            g[y][x] = "H" if v > 0.55 else ("M" if v > -0.25 else "D")
            if d2 - d1 < 1.8 and g[y][x] == "M":
                g[y][x] = "D"
    return g


def rock_face(seed):
    g = [["M"] * 16 for _ in range(16)]
    for x in range(16):
        g[0][x] = "H"; g[1][x] = "H" if h01(x, 1, seed) < 0.6 else "M"; g[2][x] = "D"
        g[15][x] = "S"; g[14][x] = "K"
    for y in range(3, 14):
        for x in range(16):
            band = (y + int(h01(x // 4, 0, seed) * 3)) % 4
            g[y][x] = "D" if band == 3 else ("H" if band == 0 and h01(x, y, seed) < 0.3 else "M")
    for i in range(3):                                           # vertical cracks
        cx = int(h01(i, 7, seed) * 14) + 1
        for y in range(3, 14):
            if h01(cx, y, seed + i) < 0.8:
                g[y][cx] = "K"
            cx = min(15, max(0, cx + (1 if h01(y, i, seed) < 0.25 else (-1 if h01(y, i, seed) > 0.8 else 0))))
    return g


ROCK = {"H": "db_steel", "M": "db_slate", "D": "db_stone", "K": "db_charcoal", "S": "db_night"}
SPR = {
    "rock": rock_top(3), "rock_v1": rock_top(11), "rock_v2": rock_top(23),
    "rock_face": rock_face(2), "rock_face_v1": rock_face(7),
}

if __name__ == "__main__":
    out = []
    for sid, g in SPR.items():
        rows = ["".join(r) for r in g]
        used = set("".join(rows))
        out.append({"id": sid, "category": "tiles", "size": 16, "outline": "none",
                    "notes": "Seamless rock %s (tools/art/terrain_art.py)." % ("cliff front" if "face" in sid else "mass"),
                    "palette": {".": "transparent", **{k: v for k, v in ROCK.items() if k in used}}, "frames": [rows]})
    if "--preview" in sys.argv:
        from PIL import Image
        cols = json.load(open("art_src/palette.json", encoding="utf-8"))["colors"]
        img = Image.new("RGB", (16 * 4 * 5, 16 * 4 * 2), (0, 0, 0))
        top = [d for d in out if "face" not in d["id"]]
        for ty in range(4):                                     # 4x4 mosaic of mixed variants + a face row
            for tx in range(5):
                d = top[(tx * 7 + ty * 3) % len(top)] if ty < 3 else [x for x in out if "face" in x["id"]][tx % 2]
                for y, r in enumerate(d["frames"][0]):
                    for x, ch in enumerate(r):
                        v = cols[d["palette"][ch]]
                        c = tuple(int(v[j:j + 2], 16) for j in (1, 3, 5))
                        for a in range(2):
                            for b in range(2):
                                img.putpixel(((tx * 16 + x) * 2 + a, (ty * 16 + y) * 2 + b), c)
        img = img.resize((img.width * 2, img.height * 2), Image.NEAREST)
        img.save(sys.argv[sys.argv.index("--preview") + 1])
        print("preview written")
    else:
        for d in out:
            json.dump(d, open("art_src/tiles/%s.sprite.json" % d["id"], "w", encoding="utf-8"), indent=2)
        print("wrote %d rock tiles" % len(out))
