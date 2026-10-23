"""Art for the "Atlas de Fios" test demo (isometric 2:1), from ChatGPT/Codex's style mockup
(docs/art_review/styles_codex/01_atlas_de_fios/draw.py), cut into separate pieces the demo can
place on an isometric grid. Flat colours, hand-placed shapes, no filters.

Run from the project root:
  python demos/atlas_fios/make_assets.py
then import:  godot --headless --path . --import
"""
from pathlib import Path
from PIL import Image, ImageDraw

OUT = Path(__file__).parent / "art"
OUT.mkdir(exist_ok=True)
P = ['#202f3d', '#344a4c', '#597263', '#84977a', '#bdc49b', '#dacba4', '#816857', '#594954',
     '#963c4b', '#e06859', '#7d929c', '#c6d5cd', '#f1e4bd', '#d9ae58', '#62c8c0', '#3e7f80']
TW, TH = 64, 32      # one diamond


class Pen:
    def __init__(self, w, h):
        self.im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        self.d = ImageDraw.Draw(self.im)

    def r(self, b, c): self.d.rectangle(b, fill=P[c])
    def p(self, b, c): self.d.polygon(b, fill=P[c])
    def l(self, b, c, w=1): self.d.line(b, fill=P[c], width=w)
    def diamond(self, x, y, w, h, c): self.p([(x, y - h), (x + w, y), (x, y + h), (x - w, y)], c)


def tile(name, fill, marks=()):
    t = Pen(TW + 2, TH + 2)
    # the full diamond plus 1 px all round: neighbours overlap, so no seam line shows between them
    t.p([(33, 0), (66, 17), (33, 34), (0, 17)], fill)
    for m in marks:
        m(t)
    t.im.save(OUT / (name + ".png"))


def stitch(x, y, c):
    return lambda t: t.l([(x - 3, y + 1), (x + 1, y + 3), (x + 5, y + 1)], c)


def grass_tuft(x, y):
    return lambda t: (t.l([(x, y), (x + 1, y - 2)], 3), t.l([(x + 3, y), (x + 3, y - 3)], 3))


def actor(kind, pose):
    """The Codex actor at 40x48 (pose 0 idle, 1-2 walk, 3 attack, 4 front, 5 back)."""
    a = Pen(40, 48)
    r, p, l = a.r, a.p, a.l
    oy = 6
    back, front = pose == 5, pose == 4
    if kind == "rat":
        p([(7, 39), (11, 33), (22, 32), (29, 37), (33, 40), (28, 43), (12, 43)], 7)
        p([(10, 36), (14, 33), (22, 33), (25, 36)], 6); r((23, 33, 26, 36), 6); r((29, 38, 30, 39), 12)
        l([(8, 40), (3, 39), (2, 35 if pose != 1 else 37)], 8)
        r((13 + (pose == 1), 43, 16 + (pose == 1), 44), 0); r((25 - (pose == 1), 43, 28 - (pose == 1), 44), 0)
        return a.im
    if kind == "orc":
        bob = 1 if pose == 1 else 0
        p([(10, 24 + bob), (7, 29), (8, 39), (13, 40), (14, 44), (26, 44), (27, 38), (31, 37), (30, 26), (24, 23 + bob)], 0)
        r((12, 23 + bob, 27, 36), 2); r((11, 24 + bob, 16, 34), 3); r((14, 35, 26, 40), 7)
        r((13, 40, 17, 45), 0); r((23, 40, 27, 45), 0)
        p([(11, 15 + bob), (16, 12 + bob), (25, 13 + bob), (29, 18 + bob), (27, 26 + bob), (15, 27 + bob), (11, 22 + bob)], 2)
        r((14, 15 + bob, 23, 19 + bob), 3); r((17, 20 + bob, 19, 21 + bob), 0); r((24, 20 + bob, 26, 21 + bob), 0)
        r((17, 24 + bob, 18, 27 + bob), 12); r((25, 24 + bob, 26, 27 + bob), 12)
        if pose == 3:
            l([(30, 40), (38, 22)], 6, 3); p([(34, 14), (40, 17), (39, 24), (34, 22)], 10)
        else:
            l([(33, 42), (33, 20)], 6, 3); p([(29, 16), (38, 18), (39, 25), (32, 24)], 10)
        return a.im
    boot = 1 if pose == 1 else -1 if pose == 2 else 0
    if kind == "mage":
        bob = -1 if pose in (1, 2) else 0
        p([(15, 23), (25, 23), (29, 42), (10, 42)], 8); l([(14, 27), (12, 39), (18, 39)], 9, 2)
        r((15, 15 + oy + bob, 25, 24 + oy + bob), 6)
        p([(9, 17 + oy + bob), (15, 12 + oy + bob), (19, 1 + oy + bob), (23, 6 + oy + bob), (27, 16 + oy + bob), (30, 19 + oy + bob), (9, 19 + oy + bob)], 8)
        l([(12, 16 + oy + bob), (17, 12 + oy + bob), (19, 4 + oy + bob)], 9, 2)
        if not back:
            p([(15, 23), (24, 23), (23, 30), (19, 34), (16, 29)], 12)
        r((14 - boot, 40, 17 - boot, 45), 7); r((23 + boot, 40, 26 + boot, 45), 7)
        if pose == 3:
            l([(30, 40), (37, 14)], 6, 2); r((35, 9, 39, 13), 13); r((37, 5, 38, 8), 12); r((39, 10, 40, 11), 14)
        else:
            l([(33, 43), (33, 12)], 6, 2); r((30, 10, 36, 12), 13); r((32, 7, 34, 15), 13); r((32, 8, 33, 10), 12)
        return a.im
    # warrior
    bob = -1 if pose in (1, 2) else 0
    r((14 - boot, 39, 17 - boot, 45 if pose != 2 else 43), 0); r((23 + boot, 39, 26 + boot, 43 if pose == 1 else 45), 0)
    p([(13, 26 + bob), (25, 26 + bob), (28, 39), (11, 39)], 8)
    r((13, 29 + bob, 17, 36), 9); r((12, 36, 27, 38), 7); r((20, 36, 22, 38), 13)
    r((13, 16 + oy + bob, 26, 24 + oy + bob), 6)
    if not back:
        r((14, 18 + oy + bob, 23, 22 + oy + bob), 5); r((22, 18 + oy + bob, 24, 19 + oy + bob), 0)
    p([(11, 16 + oy + bob), (12, 10 + oy + bob), (16, 7 + oy + bob), (24, 7 + oy + bob), (28, 12 + oy + bob), (28, 18 + oy + bob), (11, 18 + oy + bob)], 10)
    p([(12, 14 + oy + bob), (14, 10 + oy + bob), (17, 8 + oy + bob), (23, 8 + oy + bob), (23, 11 + oy + bob), (17, 11 + oy + bob), (17, 14 + oy + bob)], 11)
    r((25, 13 + oy + bob, 27, 22 + oy + bob), 10)
    p([(18, 7 + oy + bob), (18, 3 + oy + bob), (22, 1 + oy + bob), (27, 2 + oy + bob), (26, 5 + oy + bob), (22, 5 + oy + bob), (22, 7 + oy + bob)], 8)
    r((19, 3 + oy + bob, 23, 4 + oy + bob), 9)
    if back:
        r((13, 18 + oy + bob, 26, 22 + oy + bob), 10)
        r((14, 28 + bob, 25, 35), 8); l([(15, 30 + bob), (23, 34)], 7)
    if pose == 3:
        p([(29, 28), (36, 17), (39, 15), (38, 20), (31, 31)], 11); l([(28, 27), (34, 31)], 13, 2)
    else:
        r((32, 19 + bob, 33, 35 + bob), 10); r((32, 17 + bob, 32, 32 + bob), 12); r((30, 34 + bob, 35, 35 + bob), 13); r((32, 36 + bob, 33, 39 + bob), 6)
    p([(6, 28), (12, 26), (16, 29), (15, 37), (11, 40), (6, 36)], 7)
    p([(7, 29), (12, 28), (14, 30), (13, 36), (10, 38), (7, 35)], 6)
    l([(9, 30), (9, 35)], 5); r((11, 32, 12, 33), 11)
    r((14 - boot, 40, 17 - boot, 45 if pose != 2 else 43), 7); r((23 + boot, 40, 26 + boot, 43 if pose == 1 else 45), 7)
    if front:
        r((14, 18 + oy, 24, 22 + oy), 5); r((16, 19 + oy, 17, 20 + oy), 0); r((22, 19 + oy, 23, 20 + oy), 0); r((19, 17 + oy, 20, 21 + oy), 11)
    return a.im


def sheet(name, kind, poses):
    s = Image.new("RGBA", (40 * len(poses), 48), (0, 0, 0, 0))
    for i, po in enumerate(poses):
        s.alpha_composite(actor(kind, po), (i * 40, 0))
    s.save(OUT / (name + ".png"))


def tree(name, variant):
    t = Pen(80, 112)
    x, y = 40, 104
    t.p([(x - 24, y + 3), (x + 17, y - 4), (x + 38, y + 6), (x + 4, y + 7)], 1)
    t.p([(x - 32, y - 35), (x - 31, y - 61), (x - 12, y - 86), (x + 8, y - 92), (x + 30, y - 65), (x + 37, y - 34), (x + 11, y - 17), (x - 17, y - 20)], 1)
    t.r((x - 5, y - 50, x + 5, y), 6); t.r((x + 2, y - 49, x + 6, y), 7)
    blobs = [(0, -64), (-18, -48), (19, -43), (0, -31)] if variant == 0 else [(0, -60), (-16, -42), (16, -40)]
    for dx, dy in blobs:
        t.p([(x + dx - 22, y + dy), (x + dx - 15, y + dy - 15), (x + dx, y + dy - 24), (x + dx + 17, y + dy - 12), (x + dx + 23, y + dy + 6), (x + dx + 8, y + dy + 15), (x + dx - 14, y + dy + 12)], 3)
        t.p([(x + dx - 20, y + dy - 2), (x + dx - 13, y + dy - 14), (x + dx, y + dy - 21), (x + dx + 8, y + dy - 12), (x + dx - 2, y + dy - 4)], 4)
        t.l([(x + dx - 12, y + dy - 12), (x + dx - 4, y + dy - 16)], 4)
    t.im.save(OUT / (name + ".png"))


def portal_frames():
    for f in range(4):
        t = Pen(140, 136)
        x, y = 70, 116
        t.diamond(x, y + 7, 66, 13, 10); t.diamond(x, y + 3, 60, 11, 11)
        t.p([(x - 41, y), (x - 41, y - 91), (x - 28, y - 111), (x + 28, y - 111), (x + 41, y - 91), (x + 41, y), (x + 27, y), (x + 27, y - 85), (x + 18, y - 96), (x - 18, y - 96), (x - 27, y - 85), (x - 27, y)], 10)
        t.l([(x - 41, y), (x - 41, y - 91), (x - 28, y - 111), (x + 28, y - 111)], 11, 3)
        t.r((x + 35, y - 89, x + 41, y), 7)
        for dx in (-34, 33):
            for yy in range(y - 82, y - 9, 17):
                t.l([(x + dx - 2, yy + 5), (x + dx - 2, yy), (x + dx + 3, yy), (x + dx + 3, yy - 4)], 13)
        t.p([(x - 10, y - 103), (x, y - 109), (x + 10, y - 103), (x, y - 98)], 12); t.r((x - 1, y - 107, x + 1, y - 101), 0)
        sway = [0, 2, 0, -2][f]
        for i, dx in enumerate((-17, -5, 8, 20)):
            s = sway if i % 2 == 0 else -sway
            t.l([(x + dx, y - 7), (x + dx - 4 + s, y - 30), (x + dx + 2 - s, y - 56), (x + dx + s, y - 80)], 14 if (i + f) % 3 else 12)
        t.l([(x - 23, y - 3), (x + 23, y - 3)], 13)
        t.im.save(OUT / ("portal_%d.png" % f))


def seam_frames():
    for f in range(4):
        t = Pen(30, 72)
        sx, sy = 15, 52
        t.l([(sx, sy - 45), (sx, sy + 18)], 0, 5); t.l([(sx - 1, sy - 45), (sx - 1, sy + 18)], 14 if f % 2 == 0 else 12)
        for k, yy in enumerate(range(sy - 40, sy + 18, 9)):
            w = 11 if (k + f) % 2 == 0 else 8
            t.l([(sx - w, yy - 3), (sx - 4, yy), (sx + 4, yy), (sx + w, yy + 3)], 13)
        t.im.save(OUT / ("seam_%d.png" % f))


def house():
    t = Pen(140, 160)
    o = (-4, 0)
    def P2(pts): return [(px + o[0] + 4, py - 30) for px, py in pts]
    t.p(P2([(16, 87), (79, 55), (141, 86), (78, 118)]), 8)
    t.p(P2([(20, 89), (78, 118), (78, 185), (20, 156)]), 5); t.p(P2([(78, 118), (137, 89), (137, 157), (78, 185)]), 6)
    t.p(P2([(12, 86), (74, 36), (145, 83), (78, 117)]), 8); t.p(P2([(12, 86), (74, 36), (78, 63), (43, 100)]), 9)
    t.p(P2([(44, 120), (62, 129), (62, 161), (44, 152)]), 7); t.p(P2([(94, 128), (115, 117), (115, 137), (94, 148)]), 0)
    t.im.save(OUT / "house.png")


def misc():
    s = Pen(36, 12); s.diamond(18, 6, 17, 5, 1); s.im.save(OUT / "shadow.png")
    c = Pen(44, 14)
    for side in (-1, 1):
        c.l([(22 + side * 15, 3), (22 + side * 18, 7), (22 + side * 15, 11)], 12)
    c.im.save(OUT / "select.png")
    st = Pen(20, 12)
    st.p([(4, 8), (7, 2), (14, 2), (18, 8), (14, 11), (5, 11)], 10); st.l([(5, 7), (8, 3), (13, 3)], 11)
    st.im.save(OUT / "stone.png")
    sw = Pen(48, 40)
    sw.d.arc((4, 2, 44, 38), 280, 80, fill=P[12], width=3); sw.d.arc((8, 6, 40, 34), 290, 70, fill=P[11], width=1)
    sw.im.save(OUT / "slash.png")


tile("grass_0", 2)
tile("grass_1", 2, [grass_tuft(22, 15), grass_tuft(38, 19)])
tile("grass_2", 2, [stitch(32, 14, 3)])
tile("path_0", 5, [stitch(26, 16, 6)])
tile("path_1", 5)
sheet("warrior", "warrior", [0, 1, 2, 3, 4, 5])
sheet("mage", "mage", [0, 1, 2, 3, 4, 5])
sheet("rat", "rat", [0, 1])
sheet("orc", "orc", [0, 1, 3])
tree("tree_0", 0); tree("tree_1", 1)
portal_frames(); seam_frames(); house(); misc()
print("art ->", OUT)
