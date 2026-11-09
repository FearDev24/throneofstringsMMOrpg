"""The owner's knight (2026-11-09, `sprite test/`): their own 16x16 frames turned into the game's
outfit sheets, colours kept exactly as drawn. Each view is one 8-frame sheet
[IDLE, WALK_A, WALK_B, BLINK, ATTACK_A, ATTACK_B, CAST_A, CAST_B] (docs/OUTFITS.md):

  outfit_knight      the side view, facing right ("idle de lado1" + "cavaleiro  dir walk")
  outfit_knight_w    facing left, drawn by the owner (the plume shows): "cavaleiro  esq walk"
                     (the client uses it instead of mirroring the side view when it exists)
  outfit_knight_n    the back ("cavaleiro walk north", 4 steps)
  outfit_knight_s    the front ("cavaleiro_southwalk", 4 steps)

The drawings have no attack or cast frames yet: those reuse the walk and idle frames. The walk
(sprites.json "outfit_knight"): on the side four beats [1, 0, 2, 0] (stride, feet together,
passing, feet together; tools/art/knight_side_steps.py: only the legs move), on the back and
front the four drawn steps in order, a quarter tile each (stride 4 px): one cycle per tile.

  python tools/art/knight_outfit.py
  godot --headless --path . --script res://tools/sprite_forge.gd -- art_src/characters/outfit_knight*.sprite.json
"""
import json
import os

from PIL import Image

SRC = "sprite test"


def frames(name, n):
    im = Image.open(os.path.join(SRC, name)).convert("RGBA")
    assert im.size == (16 * n, 16), (name, im.size)
    return [im.crop((16 * i, 0, 16 * i + 16, 16)) for i in range(n)]


idle = frames("idle de lado1.png", 2)
# the side steps: the subtler four-beat walk (tools/art/knight_side_steps.py), the owner's
# drawings in sprite test/ left as they are
import sys  # noqa: E402
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from knight_side_steps import side_frames  # noqa: E402
_sf = side_frames()
east = _sf["east"][1:]                     # stride, passing
west = _sf["west"]                         # together, stride, passing
north = frames("cavaleiro walk north.png", 4)
south = frames("cavaleiro_southwalk.png", 4)

SHEETS = {
    # side, facing right: idle, the two steps, the second idle as the blink, then the poses
    "outfit_knight": [idle[0], east[0], east[1], idle[1], east[0], idle[0], idle[1], idle[0]],
    "outfit_knight_w": [west[0], west[1], west[2], west[0], west[1], west[0], west[0], west[0]],
    # back and front: the owner's four steps in order (sprites.json walks them 0, 1, 2, 3 there:
    # dir_walk_frames), so no step is skipped or repeated
    "outfit_knight_n": [north[0], north[1], north[2], north[3], north[1], north[0], north[2], north[0]],
    "outfit_knight_s": [south[0], south[1], south[2], south[3], south[1], south[0], south[2], south[0]],
}

KEYS = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"
for sid, fs in SHEETS.items():
    pal = {".": "transparent"}
    rev = {}
    out = []
    for im in fs:
        rows = []
        for y in range(16):
            r = ""
            for x in range(16):
                p = im.getpixel((x, y))
                if p[3] < 128:
                    r += "."
                    continue
                hx = "#%02x%02x%02x" % p[:3]
                if hx not in rev:
                    rev[hx] = KEYS[len(rev)]
                    pal[rev[hx]] = hx
                r += rev[hx]
            rows.append(r)
        out.append(rows)
    d = {"id": sid, "category": "characters", "size": 16, "outline": "none",
         "notes": "The owner's knight (sprite test/, 2026-11-09), colours as drawn. (tools/art/knight_outfit.py)",
         "palette": pal, "frames": out}
    with open("art_src/characters/%s.sprite.json" % sid, "w", encoding="utf-8", newline="\n") as fh:
        json.dump(d, fh, indent=2)
        fh.write("\n")
    print("art_src/characters/%s.sprite.json" % sid)
