"""Subtler side steps for the owner's knight (2026-11-09: "tente melhorar os pés ... somente os passos
das laterais"). The drawn side walk moved the front foot 3-4 px at once and dropped the whole body a
pixel, so every step read as a jolt. Here the head and torso stay still (the idle frame's rows) and
only the legs change, in four beats like the back and front views: a short stride (each foot about
a pixel out), feet together, the passing step (the far foot lifted under the body), feet together.
The facing-left frames are the same legs mirrored under the owner's own left-facing body.

Used by tools/art/knight_outfit.py and tools/art/knight_family.py (`side_frames()`); the owner's
drawings in `sprite test/` are not changed.

  python tools/art/knight_side_steps.py      # writes sprite test/passos_laterais.png (old vs new)
"""
import os

from PIL import Image, ImageDraw

SRC = "sprite test"
LEG_ROW = 11                          # rows from here down are the legs in the side view

# the legs, rows 11..15, facing right (K outline, A armour, O knee guard)
LEGS = {
    "together": [
        "......KKKAAK....",
        "......KOOKK.....",
        "......KOOKKK....",
        "......KKKKAAK...",
        ".......KKKKK....",
    ],
    "stride": [
        "......KKKAAK....",
        "......KOOKAK....",
        ".....KOOKKAK....",
        ".....KAAKKAAK...",
        ".....KKK.KKKK...",
    ],
    "passing": [
        "......KKKAAK....",
        "......KOOKK.....",
        "......KOOKKK....",
        ".....KAAKKAK....",
        "......KKKKKK....",
    ],
}


def _grid(im):
    return [[im.getpixel((x, y)) for x in range(16)] for y in range(16)]


def _frames(name, n):
    im = Image.open(os.path.join(SRC, name)).convert("RGBA")
    return [im.crop((16 * i, 0, 16 * i + 16, 16)) for i in range(n)]


def _colours(im):
    """The owner's own colours for the letters (read from the idle frame)."""
    return {"K": (0, 0, 0, 255), "A": (84, 78, 78, 255), "O": (248, 152, 80, 255)}


def _with_legs(body, legs, mirror=False):
    out = body.copy()
    pal = _colours(body)
    for i, row in enumerate(legs):
        r = row[::-1] if mirror else row
        y = LEG_ROW + i
        for x in range(16):
            out.putpixel((x, y), (0, 0, 0, 0) if r[x] == "." else pal[r[x]])
    return out


def side_frames():
    """{"east": [idle, stride, passing], "west": [idle, stride, passing]} as 16x16 images."""
    idle = _frames("idle de lado1.png", 2)[0]
    west_idle = _frames("cavaleiro  esq walk.png", 2)[0]
    return {
        "east": [_with_legs(idle, LEGS["together"]), _with_legs(idle, LEGS["stride"]), _with_legs(idle, LEGS["passing"])],
        "west": [_with_legs(west_idle, LEGS["together"], True), _with_legs(west_idle, LEGS["stride"], True),
                 _with_legs(west_idle, LEGS["passing"], True)],
    }


if __name__ == "__main__":
    sc, pad = 8, 10
    old = _frames("cavaleiro  dir walk.png", 2)
    idle = _frames("idle de lado1.png", 2)[0]
    new = side_frames()
    rows = [("antes: parado, passo 1, passo 2", [idle] + old),
            ("depois (direita): pés juntos, passo, cruzamento", new["east"]),
            ("depois (esquerda)", new["west"])]
    W = 4 * (16 * sc + pad) + 20
    out = Image.new("RGBA", (W, len(rows) * (16 * sc + 30) + 10), (58, 63, 74, 255))
    d = ImageDraw.Draw(out)
    for i, (label, fs) in enumerate(rows):
        y = 10 + i * (16 * sc + 30)
        d.text((10, y), label, fill=(255, 235, 160, 255))
        for j, f in enumerate(fs):
            out.alpha_composite(f.resize((16 * sc, 16 * sc), Image.NEAREST), (10 + j * (16 * sc + pad), y + 16))
    out.save(os.path.join(SRC, "passos_laterais.png"))
    print("sprite test/passos_laterais.png")
