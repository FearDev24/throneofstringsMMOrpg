"""Strings logo (D-072): hand-made 13 px serif pixel letters with a 5-tone steel face, lit top
edges, a 3 px extrusion (depth) and a dark outline; a gold thread swash under the word ends in
a needle. Writes assets/ui/logo.png (game) and site/img/logo.png (website, scaled by CSS).

    python tools/art/logo_art.py
"""
from PIL import Image
import os, math

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
G = {
"S": ["...######..",
      ".#########.",
      "###.....###",
      "###......##",
      "####.......",
      ".#######...",
      "...#######.",
      ".....######",
      "........###",
      "##......###",
      "###.....###",
      ".#########.",
      "..#######.."],
"T": ["#############",
      "#############",
      "##...###...##",
      "#....###....#",
      ".....###.....",
      ".....###.....",
      ".....###.....",
      ".....###.....",
      ".....###.....",
      ".....###.....",
      ".....###.....",
      "....#####....",
      "...#######..."],
"R": ["#########...",
      ".###....###.",
      ".###.....###",
      ".###.....###",
      ".###....###.",
      ".########...",
      ".###..###...",
      ".###...###..",
      ".###....###.",
      ".###....###.",
      ".###.....###",
      ".###.....###",
      "#####...####"],
"I": ["#######",
      "..###..",
      "..###..",
      "..###..",
      "..###..",
      "..###..",
      "..###..",
      "..###..",
      "..###..",
      "..###..",
      "..###..",
      "..###..",
      "#######"],
"N": ["####....####",
      ".####....##.",
      ".#####...##.",
      ".##.###..##.",
      ".##..###.##.",
      ".##...#####.",
      ".##....####.",
      ".##.....###.",
      ".##......##.",
      ".##......##.",
      ".##......##.",
      ".##......##.",
      "####....####"],
"G": ["...######...",
      ".##########.",
      "###......###",
      "###.......##",
      "###.........",
      "###.........",
      "###...######",
      "###....#####",
      "###......###",
      "###......###",
      "###.....####",
      ".##########.",
      "...######..."],
}
WORD = "STRINGS"
H = 13
GAP = 2
EXT = 3

def hexc(s, a=255):
    s = s.lstrip("#"); return tuple(int(s[i:i+2], 16) for i in (0, 2, 4)) + (a,)

def word_mask():
    w = sum(len(G[c][0]) for c in WORD) + GAP * (len(WORD) - 1)
    mask = [[0] * w for _ in range(H)]
    x0 = 0
    for c in WORD:
        for y, row in enumerate(G[c]):
            for x, ch in enumerate(row):
                if ch == "#":
                    mask[y][x0 + x] = 1
        x0 += len(G[c][0]) + GAP
    return mask, w

def render(face, ext_cols, outline, thread, thread_hi, needle, glow=None):
    mask, w = word_mask()
    padx, top, bottom = 8, 4, 10
    W, Hh = w + padx * 2 + 4, top + H + EXT + bottom
    im = Image.new("RGBA", (W, Hh), (0, 0, 0, 0))
    px = im.load()
    ox, oy = padx, top
    def m(x, y):
        return 0 <= y < H and 0 <= x < w and mask[y][x]
    for d in range(EXT, 0, -1):
        for y in range(H):
            for x in range(w):
                if mask[y][x]:
                    px[ox + x, oy + y + d] = hexc(ext_cols[min(d - 1, len(ext_cols) - 1)])
    for y in range(H):
        for x in range(w):
            if mask[y][x]:
                c = face[min(len(face) - 1, y * len(face) // H)]
                if not m(x, y - 1):
                    c = face[0]                       # lit top edges
                elif not m(x - 1, y) and y < H // 2:
                    c = face[1]                       # soft light on left edges, upper half
                px[ox + x, oy + y] = hexc(c)
    # thread swash under the word: starts with a small curl at the left, waves gently,
    # rises at the right into a needle
    base = oy + H + EXT + 3
    pts = []
    for x in range(-5, w + 3):
        y = base + 1.3 * math.sin(x / 7.0)
        pts.append((ox + x, int(round(y))))
    curl = [(ox - 6, base - 1), (ox - 7, base - 2), (ox - 6, base - 3), (ox - 5, base - 2)]
    for X, Y in curl + pts:
        px[X, Y] = hexc(thread)
        px[X, Y - 1] = hexc(thread_hi) if px[X, Y - 1][3] == 0 else px[X, Y - 1]
    ex, ey = pts[-1]
    for i in range(1, 9):                             # needle rising to the right
        X, Y = ex + i // 2, ey - i
        px[X, Y] = hexc(needle[0])
        px[X + 1, Y] = hexc(needle[1])
    px[ex + 4, ey - 7] = (0, 0, 0, 0)                 # the needle's eye
    # outline
    src = im.copy(); sp = src.load()
    for y in range(Hh):
        for x in range(W):
            if sp[x, y][3] == 0:
                for dx, dy in ((1,0),(-1,0),(0,1),(0,-1)):
                    X, Y = x + dx, y + dy
                    if 0 <= X < W and 0 <= Y < Hh and sp[X, Y][3] > 0:
                        px[x, y] = hexc(outline); break
    if glow:
        g = Image.new("RGBA", im.size, (0, 0, 0, 0)); gp = g.load()
        for y in range(Hh):
            for x in range(W):
                if px[x, y][3] == 0:
                    for dx in (-2, -1, 0, 1, 2):
                        for dy in (-2, -1, 0, 1, 2):
                            X, Y = x + dx, y + dy
                            if abs(dx) + abs(dy) <= 2 and 0 <= X < W and 0 <= Y < Hh and px[X, Y][3] > 0:
                                gp[x, y] = hexc(glow, 110)
        g.alpha_composite(im)
        im = g
    return im

STEEL = dict(face=["#ffffff", "#dde6f5", "#aebccb", "#8090a3", "#5c6676"],
    ext_cols=["#3a3150", "#2a2338", "#1a1424"], outline="#0b0910", thread="#c9902f", thread_hi="#fbe36a",
    needle=["#ffffff", "#9badb7"])

if __name__ == "__main__":
    im = render(**STEEL)
    for rel in ("assets/ui/logo.png", "site/img/logo.png"):
        im.save(os.path.join(ROOT, rel))
        print("wrote %s %dx%d" % (rel, im.width, im.height))
