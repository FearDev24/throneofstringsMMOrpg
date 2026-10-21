"""Battle-pass pets (D-094): each pet is a Strings creature sheet repainted on its own colour
ramp (shade by shade, the outline kept dark), with a small beta sparkle, and a 16x16 token
icon (the item that carries the pet) showing the pet's first frame on a medallion.
Bestiary miniatures need no art: they draw the creature's own sheet, smaller.
Every colour is snapped to the master palette (art_src/palette.json), and each token also gets
its editable grid in art_src/items/pet_token_<id>.sprite.json (outline drawn by hand).

    python tools/art/pet_art.py
"""
import json
import os

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
PETS = json.load(open(os.path.join(ROOT, "resources", "data", "pets.json"), encoding="utf-8"))["pets"]
OUT_PETS = os.path.join(ROOT, "assets", "pets")
OUT_ITEMS = os.path.join(ROOT, "assets", "items")
ART_ITEMS = os.path.join(ROOT, "art_src", "items")
PALETTE = {k: v for k, v in json.load(open(os.path.join(ROOT, "art_src", "palette.json"), encoding="utf-8"))["colors"].items()
           if isinstance(v, str) and v.startswith("#")}
GRID_KEYS = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789"


def hexc(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def lum(c):
    return (0.299 * c[0] + 0.587 * c[1] + 0.114 * c[2]) / 255.0


def recolour(sheet, ramp):
    """Every opaque pixel takes the ramp tone of its own brightness; near-black stays outline."""
    ramp = [hexc(c) for c in ramp]
    out = sheet.copy()
    px = out.load()
    w, h = out.size
    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            if a == 0:
                continue
            l = lum((r, g, b))
            if l < 0.13:
                d = ramp[0]
                px[x, y] = (d[0] // 3, d[1] // 3, d[2] // 3, a)
                continue
            i = min(len(ramp) - 1, int((l - 0.13) / 0.87 * len(ramp)))
            px[x, y] = ramp[i] + (a,)
    return out


def sparkle(sheet, colour, frame_w):
    """A two-pixel beta sparkle on the top-right of the body in every frame."""
    px = sheet.load()
    w, h = sheet.size
    c = hexc(colour) + (255,)
    for f in range(w // frame_w):
        x0 = f * frame_w
        top = None
        for y in range(h):
            row = [x for x in range(x0, x0 + frame_w) if px[x, y][3] > 0]
            if row:
                top = (max(row), y)
                break
        if top is None:
            continue
        sx, sy = min(x0 + frame_w - 1, top[0] + 1), max(0, top[1] - 1)
        if px[sx, sy][3] == 0:
            px[sx, sy] = c
        if sy > 0 and px[sx, sy - 1][3] == 0 and (f % 2 == 0):
            px[sx, sy - 1] = (255, 255, 255, 255)
    return sheet


def nearest(c):
    """The palette colour name closest to an RGB colour."""
    best, bd = None, 1e9
    for name, h in PALETTE.items():
        r, g, b = hexc(h)
        d = (r - c[0]) ** 2 + (g - c[1]) ** 2 + (b - c[2]) ** 2
        if d < bd:
            best, bd = name, d
    return best


def snap(img):
    """Every opaque pixel on the master palette, fully opaque."""
    out = img.copy()
    px = out.load()
    w, h = out.size
    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            if a == 0:
                continue
            px[x, y] = hexc(PALETTE[nearest((r, g, b))]) + (255,)
    return out


def grid_json(img, item_id, note):
    """The editable grid of a 16x16 icon (sprite_forge format)."""
    keys, rows = {}, []
    px = img.load()
    for y in range(16):
        row = ""
        for x in range(16):
            r, g, b, a = px[x, y]
            if a == 0:
                row += "."
                continue
            name = nearest((r, g, b))
            if name not in keys:
                keys[name] = GRID_KEYS[len(keys)]
            row += keys[name]
        rows.append(row)
    pal = {".": "transparent"}
    pal.update({k: n for n, k in keys.items()})
    return {"id": item_id, "category": "items", "size": 16, "outline": "none", "notes": note, "palette": pal, "frames": [rows]}


def token(frame, rim, face):
    """The pet's first frame on a round medallion (16x16)."""
    img = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
    px = img.load()
    rim_c, face_c = hexc(rim), hexc(face)
    dark = tuple(v // 3 for v in rim_c)
    for y in range(16):
        for x in range(16):
            d = ((x - 7.5) ** 2 + (y - 7.5) ** 2) ** 0.5
            if d <= 7.6:
                px[x, y] = dark + (255,) if d > 6.8 else (rim_c + (255,) if d > 5.6 else face_c + (255,))
    small = frame.resize((11, 11), Image.NEAREST)
    img.alpha_composite(small, (3, 3))
    px[4, 3] = (255, 255, 255, 255)                  # shine
    return img


def main():
    os.makedirs(OUT_PETS, exist_ok=True)
    for p in PETS:
        src = Image.open(os.path.join(ROOT, "assets", "monsters", p["base"] + ".png")).convert("RGBA")
        fw = src.size[1]
        sheet = snap(sparkle(recolour(src, p["ramp"]), p["ramp"][-1], fw))
        sheet.save(os.path.join(OUT_PETS, p["id"] + ".png"))
        icon = snap(token(sheet.crop((0, 0, fw, fw)), p["token_rim"], p["token_face"]))
        tid = "pet_token_" + p["id"]
        icon.save(os.path.join(OUT_ITEMS, tid + ".png"))
        note = "%s Token: the pet's first frame on a medallion (tools/art/pet_art.py)." % p["name"]
        with open(os.path.join(ART_ITEMS, tid + ".sprite.json"), "w", encoding="utf-8", newline="\n") as f:
            json.dump(grid_json(icon, tid, note), f, indent=2)
            f.write("\n")
        print("pet", p["id"])


if __name__ == "__main__":
    main()
