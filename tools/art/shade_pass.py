"""Volume pass for character/NPC sprites (light from the top-left, like the anchor mage).
For every opaque pixel of a material: if the pixel on its top/left belongs to another
material (or is empty), it takes the material's lighter tone; if the pixel on its
bottom/right does, it takes the darker tone. Tones come from the palette ramps
(`x_hi` / `x` / `x_lo`), so shading always stays inside the DawnBringer set.

    PYTHONUTF8=1 python tools/art/shade_pass.py art_src/characters/warrior.sprite.json [--write] [--preview out.png]
"""
import json, sys

PAL = json.load(open("art_src/palette.json", encoding="utf-8"))["colors"]


def ramp_of(name):
    """(lighter, darker) palette names for a colour name, or (None, None)."""
    if name.endswith("_hi"):
        return None, name[:-3]
    if name.endswith("_lo"):
        return name[:-3], None
    lighter = name + "_hi" if name + "_hi" in PAL else None
    darker = name + "_lo" if name + "_lo" in PAL else None
    return lighter, darker


def shade(d):
    pal = dict(d["palette"])
    key_of = {v: k for k, v in pal.items()}
    free = [c for c in "0123456789!@$&*?^~<>" if c not in pal]

    def key_for(name):
        if name in key_of:
            return key_of[name]
        k = free.pop(0)
        pal[k] = name
        key_of[name] = k
        return k

    new_frames = []
    for fr in d["frames"]:
        g = [list(r) for r in fr]
        n = len(g)
        out = [r[:] for r in g]
        for y in range(n):
            for x in range(n):
                k = g[y][x]
                if k == ".":
                    continue
                name = pal.get(k, "")
                if name in ("outline", "eye", "eye_hi", "mouth", "white") or name.startswith("db_"):
                    continue
                lighter, darker = ramp_of(name)
                base = name
                def same(xx, yy):
                    return 0 <= xx < n and 0 <= yy < n and g[yy][xx] != "." and \
                        (pal.get(g[yy][xx], "").replace("_hi", "").replace("_lo", "") == base.replace("_hi", "").replace("_lo", ""))
                if darker and (not same(x + 1, y) or not same(x, y + 1)) and same(x - 1, y) and same(x, y - 1):
                    out[y][x] = key_for(darker)
                elif lighter and (not same(x - 1, y) or not same(x, y - 1)) and same(x + 1, y) and same(x, y + 1):
                    out[y][x] = key_for(lighter)
        new_frames.append(["".join(r) for r in out])
    d2 = dict(d)
    d2["palette"] = pal
    d2["frames"] = new_frames
    return d2


def render(d, sc=8):
    from PIL import Image
    n = d["size"]
    img = Image.new("RGBA", (n * sc * len(d["frames"]), n * sc), (0, 0, 0, 0))
    for fi, fr in enumerate(d["frames"]):
        for y, r in enumerate(fr):
            for x, ch in enumerate(r):
                v = d["palette"].get(ch, "transparent")
                v = PAL.get(v, v)
                if v == "transparent":
                    continue
                c = tuple(int(v[j:j + 2], 16) for j in (1, 3, 5)) + (255,)
                for a in range(sc):
                    for b in range(sc):
                        img.putpixel((fi * n * sc + x * sc + a, y * sc + b), c)
    return img


if __name__ == "__main__":
    path = sys.argv[1]
    d = json.load(open(path, encoding="utf-8"))
    d2 = shade(d)
    if "--preview" in sys.argv:
        from PIL import Image
        a, b = render(d), render(d2)
        out = Image.new("RGBA", (a.width, a.height * 2 + 8), (70, 110, 60, 255))
        out.alpha_composite(a, (0, 0)); out.alpha_composite(b, (0, a.height + 8))
        out.save(sys.argv[sys.argv.index("--preview") + 1])
        print("preview written")
    if "--write" in sys.argv:
        json.dump(d2, open(path, "w", encoding="utf-8"), indent=2)
        print("shaded", path)
