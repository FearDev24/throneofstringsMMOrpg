#!/usr/bin/env python3
"""Frame strips and GIFs from timed in-game screenshots (docs/ANIMATION.md).

The client saves real viewport screenshots with --shot=path@sec,...; this tool crops the
same box out of every frame, upscales it with nearest-neighbour (pixels stay square) and
writes:
  * a strip: the frames side by side (wrapped every --cols), each labelled with its time;
  * an animated GIF whose frame durations are the real time between the screenshots.

Frame times are read from the file names (e.g. f_07.250.png -> 7.25 s), so a timeline
shot at any rate plays back at real speed.

  python3 tools/anim_strip.py --frames "/tmp/run/f_*.png" --box 640,352,160,112 \
      --scale 3 --cols 6 --strip out_strip.png --gif out.gif [--pick 0,2,4] [--every 2]

--box is centre-x,centre-y,width,height in window pixels (the --shot coordinates).
Needs Pillow.
"""
import argparse
import glob
import os
import re

from PIL import Image, ImageDraw

BG = (34, 32, 52)          # DawnBringer "night" (#222034) between frames
LABEL = (203, 219, 252)    # DawnBringer "ice" (#cbdbfc)


def frame_time(path):
    m = re.search(r"(\d+(?:\.\d+)?)\.png$", os.path.basename(path))
    return float(m.group(1)) if m else 0.0


def load_frames(pattern, box, scale):
    cx, cy, w, h = box
    left, top = cx - w // 2, cy - h // 2
    out = []
    for p in sorted(glob.glob(pattern), key=frame_time):
        im = Image.open(p).convert("RGB").crop((left, top, left + w, top + h))
        out.append((frame_time(p), im.resize((w * scale, h * scale), Image.NEAREST)))
    return out


def make_strip(frames, cols, label=True):
    fw, fh = frames[0][1].size
    pad = 4
    lab = 12 if label else 0
    cols = max(1, min(cols, len(frames)))
    rows = (len(frames) + cols - 1) // cols
    img = Image.new("RGB", (cols * (fw + pad) + pad, rows * (fh + pad + lab) + pad), BG)
    d = ImageDraw.Draw(img)
    t0 = frames[0][0]
    for i, (t, im) in enumerate(frames):
        x = pad + (i % cols) * (fw + pad)
        y = pad + (i // cols) * (fh + pad + lab)
        img.paste(im, (x, y + lab))
        if label:
            d.text((x + 2, y), "+%.2fs" % (t - t0), fill=LABEL)
    return img


def make_gif(frames, path):
    # no dithering: flat pixel art stays flat and the GIF stays small (light gradients band)
    ims = [im.quantize(colors=255, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE) for _, im in frames]
    durs = []
    for i in range(len(frames)):
        nxt = frames[i + 1][0] if i + 1 < len(frames) else frames[i][0] + 0.6
        durs.append(max(20, int(round((nxt - frames[i][0]) * 1000))))
    ims[0].save(path, save_all=True, append_images=ims[1:], duration=durs, loop=0, optimize=True)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--frames", required=True, help="glob of timed screenshots")
    ap.add_argument("--box", required=True, help="cx,cy,w,h in window pixels")
    ap.add_argument("--scale", type=int, default=3)
    ap.add_argument("--cols", type=int, default=6)
    ap.add_argument("--every", type=int, default=1, help="strip: keep every Nth frame")
    ap.add_argument("--pick", default="", help="strip: explicit frame indices, e.g. 0,3,5")
    ap.add_argument("--strip", default="")
    ap.add_argument("--gif", default="")
    ap.add_argument("--gif-scale", type=int, default=0, help="GIF scale (default: --scale)")
    ap.add_argument("--no-label", action="store_true")
    a = ap.parse_args()
    box = [int(v) for v in a.box.split(",")]
    frames = load_frames(a.frames, box, a.scale)
    if not frames:
        raise SystemExit("no frames match " + a.frames)
    if a.strip:
        sel = [frames[int(i)] for i in a.pick.split(",")] if a.pick else frames[::max(1, a.every)]
        make_strip(sel, a.cols, not a.no_label).save(a.strip, optimize=True)
        print("strip:", a.strip, len(sel), "frames")
    if a.gif:
        gf = frames
        if a.gif_scale and a.gif_scale != a.scale:
            gf = load_frames(a.frames, box, a.gif_scale)
        make_gif(gf, a.gif)
        print("gif:", a.gif, len(gf), "frames")


if __name__ == "__main__":
    main()
