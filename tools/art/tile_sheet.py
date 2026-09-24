"""Contact sheets for terrain review (reads art_src sprite JSON, no Godot needed).

For every tile family it draws the base and each variant at 4x, then an 8x5 field where
the variant of each cell is picked with the same hash as the client (world_view.gd
_cell_hash), so repetition and seams show exactly as in game.

    PYTHONUTF8=1 python tools/art/tile_sheet.py out.png grass dirt sand ...
    PYTHONUTF8=1 python tools/art/tile_sheet.py out.png --objects bush stump log ...
"""
import json, os, sys
from PIL import Image, ImageDraw

PAL = json.load(open("art_src/palette.json", encoding="utf-8"))["colors"]


def load(cat, sid):
    p = "art_src/%s/%s.sprite.json" % (cat, sid)
    return json.load(open(p, encoding="utf-8")) if os.path.exists(p) else None


def to_img(d, frame=0):
    rows = d["frames"][frame]
    h, w = len(rows), len(rows[0])
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    for y, r in enumerate(rows):
        for x, ch in enumerate(r):
            v = d["palette"].get(ch, "transparent")
            v = PAL.get(v, v)
            if v != "transparent":
                img.putpixel((x, y), tuple(int(v[i:i + 2], 16) for i in (1, 3, 5)) + (255,))
    return img


def cell_hash(x, y):
    """Mirror of WorldView._cell_hash (64-bit ints in GDScript)."""
    def s64(v):
        v &= 0xFFFFFFFFFFFFFFFF
        return v - (1 << 64) if v >> 63 else v
    h = s64((x * 73856093) ^ (y * 19349663))
    h = s64((h ^ (h >> 13)) * 1274126177)
    return abs(s64(h ^ (h >> 16)))


def family(cat, tid):
    out = [load(cat, tid)]
    for v in range(1, 8):
        d = load(cat, "%s_v%d" % (tid, v))
        if d:
            out.append(d)
    return [d for d in out if d]


def tiles_sheet(ids, out):
    sc, fw, fh = 3, 8, 5
    fams = [(t, family("tiles", t)) for t in ids]
    width = max(16 * 4 * 8 + 16 * sc * fw + 40, 900)
    height = sum(16 * sc * fh + 30 for _ in fams) + 10
    img = Image.new("RGB", (width, height), (24, 22, 34))
    dr = ImageDraw.Draw(img)
    y0 = 10
    for tid, fam in fams:
        dr.text((10, y0), "%s (%d)" % (tid, len(fam)), fill=(230, 230, 230))
        for i, d in enumerate(fam):                       # singles, 4x
            t = to_img(d).resize((64, 64), Image.NEAREST)
            img.paste(t, (10 + (i % 4) * 68, y0 + 14 + (i // 4) * 68), t)
        fx0 = 10 + 4 * 68 + 20
        for cy in range(fh):                              # field, hash-picked like the client
            for cx in range(fw):
                d = fam[cell_hash(cx + 7, cy + 3) % len(fam)]
                t = to_img(d).resize((16 * sc, 16 * sc), Image.NEAREST)
                img.paste(t, (fx0 + cx * 16 * sc, y0 + 14 + cy * 16 * sc), t)
        y0 += 16 * sc * fh + 30
    img.save(out)


def objects_sheet(ids, out, bg="grass"):
    sc = 3
    ground = to_img(load("tiles", bg))
    n = len(ids)
    cols = min(n, 8)
    rows = (n + cols - 1) // cols
    img = Image.new("RGB", (cols * 40 * sc, rows * (40 * sc + 14)), (24, 22, 34))
    dr = ImageDraw.Draw(img)
    for i, sid in enumerate(ids):
        d = load("objects", sid)
        if not d:
            continue
        ox, oy = (i % cols) * 40 * sc, (i // cols) * (40 * sc + 14)
        tile = Image.new("RGBA", (40, 40))
        for gy in range(0, 48, 16):
            for gx in range(0, 48, 16):
                tile.paste(ground, (gx - 4, gy - 4))
        spr = to_img(d)
        tile.paste(spr, (20 - spr.width // 2, 36 - spr.height), spr)
        img.paste(tile.resize((40 * sc, 40 * sc), Image.NEAREST), (ox, oy + 14))
        dr.text((ox + 4, oy), sid, fill=(230, 230, 230))
    img.save(out)


if __name__ == "__main__":
    out = sys.argv[1]
    args = sys.argv[2:]
    if args and args[0] == "--objects":
        objects_sheet(args[1:], out)
    else:
        tiles_sheet(args, out)
    print("sheet written:", out)
