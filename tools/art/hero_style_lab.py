"""Hero style lab (art round H1, 2026-10-23): renders hero style PROPOSALS, never the game's sprites.

A proposal is a JSON file in docs/art_review/heroes/proposals/<style>/<hero>.json:
  {
    "w": 24, "h": 24,                       // frame size; frames are bottom-centred on the tile
    "outline": "auto" | "none",             // auto = 1-px outline (#1d1d1c) around opaque pixels
    "palette": {"k": "outline", "s": "skin", "x": "#7a4a2a", ...},   // names from art_src/palette.json or #hex
    "frame_palettes": {"front_idle": {...}},   // optional, when one view uses other letters
    "frames": {"side_idle": [rows...], "side_walk_a": [...], "side_walk_b": [...],
               "side_attack": [...], "front_idle": [...], "back_idle": [...]}
  }
'.' is transparent. Every row has exactly w chars; every frame has exactly h rows.

Run from the project root:
  python tools/art/hero_style_lab.py
Writes, next to each proposal, <hero>.png (all frames in a row, 1x), and the boards
docs/art_review/heroes/03_estilos_lado_a_lado.png (every style, 6x) and
docs/art_review/heroes/04_estilos_no_jogo.png (each style's idle pasted at the game's real 2x
scale into a real client capture, beside the rat, then enlarged 2x to look at).
"""
import json
import os
import glob
from PIL import Image, ImageDraw

ROOT = "docs/art_review/heroes"
PROPS = os.path.join(ROOT, "proposals")
PAL = json.load(open("art_src/palette.json", encoding="utf-8"))["colors"]
ORDER = ["side_idle", "side_walk_a", "side_walk_b", "side_attack", "front_idle", "back_idle"]
OUTLINE = (0x1d, 0x1d, 0x1c, 255)
CAPTURE = os.path.join(os.environ.get("LOCALAPPDATA", ""), "StringsE2E/out/e2e_gw/floresta/03_lago.png")


def colour(v):
    v = PAL.get(v, v)
    v = v.lstrip("#")
    return (int(v[0:2], 16), int(v[2:4], 16), int(v[4:6], 16), 255)


def render_frame(p, rows, pal=None):
    pal = pal or p["palette"]
    w, h = int(p["w"]), int(p["h"])
    assert len(rows) == h, "frame has %d rows, expected %d" % (len(rows), h)
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    for y, r in enumerate(rows):
        assert len(r) == w, "row %d has %d chars, expected %d: %r" % (y, len(r), w, r)
        for x, ch in enumerate(r):
            if ch != ".":
                im.putpixel((x, y), colour(pal[ch]))
    if p.get("outline", "auto") == "auto":
        src = im.copy()
        for y in range(h):
            for x in range(w):
                if src.getpixel((x, y))[3] == 0:
                    for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                        nx, ny = x + dx, y + dy
                        if 0 <= nx < w and 0 <= ny < h and src.getpixel((nx, ny))[3] > 0:
                            im.putpixel((x, y), OUTLINE)
                            break
    return im


def load():
    styles = {}
    for f in sorted(glob.glob(os.path.join(PROPS, "*", "*.json"))):
        style = os.path.basename(os.path.dirname(f))
        hero = os.path.splitext(os.path.basename(f))[0]
        p = json.load(open(f, encoding="utf-8"))
        fp = p.get("frame_palettes", {})     # optional: a palette for one frame (views drawn apart)
        frames = [(k, render_frame(p, p["frames"][k], fp.get(k))) for k in ORDER if k in p["frames"]]
        strip = Image.new("RGBA", (sum(im.width for _, im in frames), int(p["h"])), (0, 0, 0, 0))
        x = 0
        for _, im in frames:
            strip.alpha_composite(im, (x, 0))
            x += im.width
        strip.save(os.path.join(os.path.dirname(f), hero + ".png"))
        styles.setdefault(style, []).append((hero, p, frames))
    return styles


def board(styles):
    S = 6
    rows = []
    for style, heroes in styles.items():
        for hero, p, frames in heroes:
            rows.append(("%s / %s (%dx%d)" % (style, hero, p["w"], p["h"]), frames, int(p["h"])))
    width = 260 + max(sum(im.width * S + 12 for _, im in fr) for _, fr, _ in rows)
    height = sum(h * S + 26 for _, _, h in rows) + 10
    out = Image.new("RGBA", (width, height), (58, 90, 52, 255))
    d = ImageDraw.Draw(out)
    y = 10
    for label, frames, h in rows:
        d.text((8, y + h * S // 2), label, fill=(255, 255, 255, 255))
        x = 260
        for name, im in frames:
            out.alpha_composite(im.resize((im.width * S, im.height * S), Image.NEAREST), (x, y))
            d.text((x, y + h * S + 4), name, fill=(220, 220, 200, 255))
            x += im.width * S + 12
        y += h * S + 26
    out.save(os.path.join(ROOT, "03_estilos_lado_a_lado.png"))


def in_game(styles):
    if not os.path.exists(CAPTURE):
        print("no capture at", CAPTURE)
        return
    cap = Image.open(CAPTURE).convert("RGBA")
    # the scene around the rat west of the pond: grass, a rat, the current hero (Bram) for scale
    base = cap.crop((380, 230, 640, 400))
    tiles = []
    for style, heroes in styles.items():
        scene = base.copy()
        x = 20
        for hero, p, frames in heroes:
            idle = dict(frames).get("side_idle")
            if idle is None:
                continue
            big = idle.resize((idle.width * 2, idle.height * 2), Image.NEAREST)   # the game's 2x
            feet_y = 158                                                            # a tile's bottom line
            scene.alpha_composite(big, (x, feet_y - big.height))
            x += big.width + 8
        orc = Image.open("assets/monsters/orc.png").convert("RGBA").crop((0, 0, 16, 16))
        scene.alpha_composite(orc.resize((32, 32), Image.NEAREST), (x + 4, 158 - 32))   # a humanoid monster, for scale
        d = ImageDraw.Draw(scene)
        d.rectangle((0, 0, scene.width, 12), fill=(20, 16, 24, 255))
        d.text((4, 0), style, fill=(255, 255, 255, 255))
        tiles.append(scene.resize((scene.width * 2, scene.height * 2), Image.NEAREST))
    if not tiles:
        return
    cols = 2
    tw, th = tiles[0].size
    out = Image.new("RGBA", (tw * cols + 8, (th + 8) * ((len(tiles) + cols - 1) // cols)), (20, 16, 24, 255))
    for i, t in enumerate(tiles):
        out.alpha_composite(t, ((i % cols) * (tw + 8), (i // cols) * (th + 8)))
    out.save(os.path.join(ROOT, "04_estilos_no_jogo.png"))


if __name__ == "__main__":
    s = load()
    board(s)
    in_game(s)
    print({k: [h for h, _, _ in v] for k, v in s.items()})
