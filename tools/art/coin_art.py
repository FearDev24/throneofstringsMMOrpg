"""Money icons (D-060): Gold, Platinum and Crystal Marks, each as one coin, a small pile
(2-9 coins) and a big pile (10+), like classic MMO coin stacks.

Coins are drawn with depth: an elliptic face lit from the top-left (a shine pixel and a
lighter rim on the upper-left), an engraved ring, and a darker edge under the face that
shows the coin's thickness. The Crystal Mark is cut, not struck: a faceted octagon with a
light upper half, a deeper lower half and a bright cross of light, so it reads apart from
the metal coins (in game it also glows: rarity rare + frost sparkles).

    PYTHONUTF8=1 python tools/art/coin_art.py [--preview out.png]
Writes art_src/items/<id>.sprite.json; export with tools/sprite_forge.gd.
"""
import json
import sys

PAL = {
    "gold": {"W": "db_white", "L": "db_peach", "Y": "db_yellow", "Z": "db_bronze", "H": "db_umber", "G": "db_bronze"},
    "platinum": {"W": "db_white", "L": "db_white", "Y": "db_ice", "Z": "db_steel", "H": "db_slate", "G": "db_steel"},
    "crystal": {"W": "db_white", "L": "db_ice", "Y": "db_cyan", "Z": "db_sky", "H": "db_navy", "G": "db_blue"},
}


def blank():
    return [["."] * 16 for _ in range(16)]


def inside(kind, x, y, cx, cy, rx, ry):
    dx, dy = (x + 0.5 - cx) / rx, (y + 0.5 - cy) / ry
    if kind == "crystal":                      # octagon: diamond and square blended
        return abs(dx) + abs(dy) <= 1.3 and abs(dx) <= 1.0 and abs(dy) <= 1.0
    return dx * dx + dy * dy <= 1.0


def coin(g, kind, cx, cy, rx, ry, thick):
    """One coin: edge first (the face, moved down `thick` px, in the dark edge colour),
    then the face over it."""
    for y in range(16):
        for x in range(16):
            for t in range(1, thick + 1):
                if inside(kind, x, y - t, cx, cy, rx, ry) and not inside(kind, x, y, cx, cy, rx, ry):
                    g[y][x] = "H"
    for y in range(16):
        for x in range(16):
            if not inside(kind, x, y, cx, cy, rx, ry):
                continue
            # face pixel: rim (outline of the face), light upper-left rim, engraving, body
            edge = not all(inside(kind, x + ax, y + ay, cx, cy, rx, ry) for ax, ay in ((1, 0), (-1, 0), (0, 1), (0, -1)))
            dx, dy = x + 0.5 - cx, y + 0.5 - cy
            if kind == "crystal":
                k = "L" if dy < 0 else "Y"
                if edge:
                    k = "Z" if (dx + dy) > 0 else "L"
                if abs(dx) < 0.6 or abs(dy) < 0.6:      # the cross of light through the cut
                    k = "W" if not edge else k
                g[y][x] = k
                continue
            if edge:
                # outline in the darker metal, with a short lit arc on the upper-left
                g[y][x] = "L" if (dy < -ry * 0.35 and dx < rx * 0.2) else "Z"
            elif rx > 3.5 and abs((dx / (rx * 0.55)) ** 2 + (dy / (ry * 0.55)) ** 2 - 1.0) < 0.35:
                g[y][x] = "G"                   # engraved ring (big coins only)
            else:
                g[y][x] = "Y"
    # shine on the upper-left of the face
    sx, sy = int(cx - rx * 0.45), int(cy - ry * 0.45)
    if 0 <= sx < 16 and 0 <= sy < 16 and g[sy][sx] in "YL":
        g[sy][sx] = "W"


def one(kind):
    g = blank()
    coin(g, kind, 8.0, 8.5, 5.6, 3.6, 2)
    return g


def few(kind):
    g = blank()
    for cx, cy in ((7.5, 6.6), (5.0, 10.0), (10.6, 10.4)):      # back to front
        coin(g, kind, cx, cy, 3.5, 2.2, 1)
    return g


def many(kind):
    g = blank()
    # a heap: back row, middle row, front row, and one on top (drawn back to front)
    for cx, cy in ((5.2, 6.4), (10.8, 6.4), (3.6, 9.6), (8.0, 9.2), (12.4, 9.6),
                   (5.8, 12.4), (10.4, 12.4), (8.0, 4.6)):
        coin(g, kind, cx, cy, 3.2, 2.0, 1)
    return g


def build():
    out = []
    for kind in ("gold", "platinum", "crystal"):
        for suffix, fn, label in (("", one, "one coin"), ("_few", few, "a small pile"), ("_many", many, "a big pile")):
            rows = ["".join(r) for r in fn(kind)]
            used = set("".join(rows)) - {"."}
            sid = "%s_mark%s" % (kind, suffix)
            out.append({"id": sid, "category": "items", "size": 16, "outline": "auto",
                        "notes": "%s Mark, %s (tools/art/coin_art.py, D-060)." % (kind.capitalize(), label),
                        "palette": {".": "transparent", **{k: v for k, v in PAL[kind].items() if k in used}},
                        "frames": [rows]})
    return out


if __name__ == "__main__":
    items = build()
    if "--preview" in sys.argv:
        from PIL import Image
        cols = json.load(open("art_src/palette.json", encoding="utf-8"))["colors"]
        sc = 6
        img = Image.new("RGB", (3 * (16 * sc + 8), 3 * (16 * sc + 8)), (58, 63, 74))
        for i, d in enumerate(items):
            ox, oy = (i % 3) * (16 * sc + 8), (i // 3) * (16 * sc + 8)
            for y, r in enumerate(d["frames"][0]):
                for x, ch in enumerate(r):
                    if ch == ".":
                        continue
                    v = cols[d["palette"][ch]]
                    c = tuple(int(v[j:j + 2], 16) for j in (1, 3, 5))
                    for a in range(sc):
                        for b in range(sc):
                            img.putpixel((ox + x * sc + a, oy + y * sc + b), c)
        img.save(sys.argv[sys.argv.index("--preview") + 1])
        print("preview written")
    else:
        for d in items:
            json.dump(d, open("art_src/items/%s.sprite.json" % d["id"], "w", encoding="utf-8"), indent=2)
        print("wrote %d coin icons" % len(items))
