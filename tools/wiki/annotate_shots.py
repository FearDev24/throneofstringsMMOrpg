"""Annotated screenshots for the wiki guides (docs/guides/img/<guide>/*.png).

    PYTHONUTF8=1 python tools/wiki/annotate_shots.py <spec.json> <folder with the raw shots>

Takes real game screenshots (PC 1366x768) and, like a professional game wiki, crops them to
the map and draws numbered callouts (a highlighted box and a numbered badge) on what each step
is about. The guide's Markdown then explains each number under the picture.

spec.json: {"out_dir": "docs/guides/img/fortaleza_orc", "crop": [0, 22, 965, 618],
            "shots": [{"src": "...png", "out": "01_brannoc.png", "marks": [[x, y, w, h], ...]}]}
Marks are in the screenshot's own pixels (before the crop): the box centre and its size.
Needs Pillow (a dev tool: the wiki build itself never needs it).
"""
import json
import os
import sys

from PIL import Image, ImageDraw, ImageFont

GOLD = (251, 242, 54, 255)
DARK = (20, 16, 24, 255)
FONTS = [r"C:\Windows\Fonts\segoeuib.ttf", r"C:\Windows\Fonts\arialbd.ttf", "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"]


def font(size):
    for f in FONTS:
        if os.path.exists(f):
            return ImageFont.truetype(f, size)
    return ImageFont.load_default()


def annotate(src, out, marks, crop):
    im = Image.open(src).convert("RGBA")
    if crop:
        im = im.crop(tuple(crop))
        ox, oy = crop[0], crop[1]
    else:
        ox = oy = 0
    over = Image.new("RGBA", im.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(over)
    f = font(20)
    for i, (x, y, w, h) in enumerate(marks, 1):
        x0, y0 = x - ox - w // 2, y - oy - h // 2
        x1, y1 = x0 + w, y0 + h
        d.rounded_rectangle((x0 - 2, y0 - 2, x1 + 2, y1 + 2), radius=8, outline=DARK, width=7)
        d.rounded_rectangle((x0, y0, x1, y1), radius=7, outline=GOLD, width=3)
        bx, by = max(15, x0 - 4), max(15, y0 - 4)          # numbered badge on the top-left corner
        d.ellipse((bx - 15, by - 15, bx + 15, by + 15), fill=GOLD, outline=DARK, width=3)
        t = str(i)
        tw = d.textlength(t, font=f)
        d.text((bx - tw / 2, by - 13), t, font=f, fill=DARK)
    im = Image.alpha_composite(im, over).convert("RGB")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    im.save(out, optimize=True)


def main():
    spec = json.load(open(sys.argv[1], encoding="utf-8"))
    raw = sys.argv[2] if len(sys.argv) > 2 else "."
    for s in spec["shots"]:
        annotate(s["src"].replace("SHOTS", raw), os.path.join(spec["out_dir"], s["out"]), s.get("marks", []), s.get("crop", spec.get("crop")))
        print("wrote", s["out"])


if __name__ == "__main__":
    main()
