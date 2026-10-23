"""Helpers for hand-placed 32x32 hero frames: spans 'x:str', layered parts, sel-out outline."""
import json, os
from PIL import Image

W = H = 32


def blank():
    return [["."] * W for _ in range(H)]


def stamp(cv, spec, dx=0, dy=0):
    """spec: {row: "x:str x:str"} hand-placed spans; '.' in str is transparent."""
    for y, line in spec.items():
        for tok in line.split():
            x, s = tok.split(":", 1)
            x = int(x)
            for i, ch in enumerate(s):
                if ch == ".":
                    continue
                X, Y = x + i + dx, y + dy
                if 0 <= X < W and 0 <= Y < H:
                    cv[Y][X] = ch


def selout(cv, dark, light_dirs=((1, 0), (0, 1)), keep=()):
    """Outline every empty pixel touching the figure. If the figure pixel it wraps lies to its
    right or below (outline on the top/left = lit side) use that colour's dark ramp end,
    else near-black K."""
    out = [r[:] for r in cv]
    for y in range(H):
        for x in range(W):
            if cv[y][x] != ".":
                continue
            nb = {}
            for dx, dy in ((1, 0), (0, 1), (-1, 0), (0, -1)):
                X, Y = x + dx, y + dy
                if 0 <= X < W and 0 <= Y < H and cv[Y][X] != ".":
                    nb[(dx, dy)] = cv[Y][X]
            if not nb:
                continue
            lit = all(d in light_dirs for d in nb)  # only figure to the right/below
            c = None
            if lit:
                for d in light_dirs:
                    if d in nb:
                        c = dark.get(nb[d])
                        break
            out[y][x] = c or "K"
    return out


def rows(cv):
    return ["".join(r) for r in cv]


def preview(path, frames, palette, pal_lookup, scale=10):
    ims = []
    for name, rws in frames.items():
        im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        for y, r in enumerate(rws):
            for x, ch in enumerate(r):
                if ch != ".":
                    v = palette[ch]
                    v = pal_lookup.get(v, v).lstrip("#")
                    im.putpixel((x, y), (int(v[:2], 16), int(v[2:4], 16), int(v[4:], 16), 255))
        ims.append(im)
    out = Image.new("RGBA", ((W * scale + 8) * len(ims), H * scale), (70, 100, 60, 255))
    for i, im in enumerate(ims):
        out.alpha_composite(im.resize((W * scale, H * scale), Image.NEAREST), (i * (W * scale + 8), 0))
    out.save(path)
