"""Cosmetic FX 2.0 (proposals, second art round; docs/COSMETIC_FX.md).

The first round (tools/art/cosmetic_fx_lab.py -> design/cosmetic_fx/) is kept untouched as the
"before". This round writes design/cosmetic_fx_v2/ (same sheet + manifest format, read by the
isolated lab tools/cosmetic_fx_lab/lab.gd with --fx=res://design/cosmetic_fx_v2/):
- the two discreet auras that already worked are carried over unchanged;
- Tecelagem Arcana, both wings, Lobo, Espirito da Floresta and Sentinela are refined;
- Avatar Carmesim and Guardiao das Cordas are redrawn, in two alternative silhouettes each.

The large manifestations are built as pixel-art puppets: shapes (ellipses, tapered limbs,
polygons) with a 4-step DB32 ramp lit from the top-left, an inner contour where a part overlaps
the one behind it, a dark outline and a soft glow ring. Every frame re-renders the puppet from
its joint angles, so in-between frames stay crisp (no resampled pixels). Each manifestation runs
the seven beats: preparation, energy, materialisation, anticipation, action, hold, dissolution.

    PYTHONUTF8=1 python tools/art/cosmetic_fx_v2.py
"""
import json, math, os, shutil, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import cosmetic_fx_lab as v1                          # noqa: E402
from cosmetic_fx_lab import Frame, ALPHA, DB, rnd, reveal, dissolve, flame_tongue   # noqa: E402
from PIL import Image                                 # noqa: E402

ROOT = v1.ROOT
OUT = os.path.join(ROOT, "design", "cosmetic_fx_v2")
MANIFEST = {}


def save_sheet(name, frames):
    os.makedirs(os.path.join(OUT, "sheets"), exist_ok=True)
    w, h = frames[0].w, frames[0].h
    im = Image.new("RGBA", (w * len(frames), h), (0, 0, 0, 0))
    for i, f in enumerate(frames):
        im.paste(f.image(), (i * w, 0))
    im.save(os.path.join(OUT, "sheets", name + ".png"))


def register(fid, **kw):
    MANIFEST[fid] = kw


def lerp(a, b, t):
    return a + (b - a) * t


def ease(t):                       # smoothstep: slow in, slow out
    t = max(0.0, min(1.0, t))
    return t * t * (3 - 2 * t)


def keys(track, f):
    """Interpolate a dict of parameters along keyframes [(frame, {..}), ...] (eased)."""
    for (f0, k0), (f1, k1) in zip(track, track[1:]):
        if f0 <= f <= f1:
            t = ease((f - f0) / max(1, f1 - f0))
            out = {}
            for k in k0:
                a, b = k0[k], k1.get(k, k0[k])
                out[k] = [lerp(x, y, t) for x, y in zip(a, b)] if isinstance(a, (list, tuple)) else lerp(a, b, t)
            return out
    return dict(track[-1][1])


# ======================================================================================
# the puppet renderer
# ======================================================================================

class Puppet:
    """Shapes drawn back to front into a material buffer, then shaded and outlined."""

    def __init__(self, w, h, mats):
        self.w, self.h = w, h
        self.mats = mats           # name -> {"ramp": [dark, mid, light, hi], "line": c, "a": (a0..a3)}
        self.buf = {}              # (x, y) -> (shape id, group, material, level)
        self.sid = 0

    def _put(self, x, y, mat, lv, group):
        if 0 <= x < self.w and 0 <= y < self.h:
            self.buf[(x, y)] = (self.sid, group, mat, lv)

    @staticmethod
    def light(nx, ny):
        d2 = nx * nx + ny * ny
        nz = math.sqrt(max(0.0, 1.0 - d2))
        b = -0.5 * nx - 0.62 * ny + 0.6 * nz          # lit from the top-left, towards the viewer
        return 3 if b > 0.86 else 2 if b > 0.42 else 1 if b > -0.05 else 0

    def ellipse(self, cx, cy, rx, ry, mat, group=None, flat=None):
        self.sid += 1
        g = group if group is not None else self.sid
        rx, ry = max(rx, 0.6), max(ry, 0.6)
        for y in range(int(cy - ry) - 1, int(cy + ry) + 2):
            for x in range(int(cx - rx) - 1, int(cx + rx) + 2):
                u, v = (x + 0.5 - cx) / rx, (y + 0.5 - cy) / ry
                if u * u + v * v <= 1.0:
                    self._put(x, y, mat, flat if flat is not None else self.light(u, v), g)

    def limb(self, x0, y0, x1, y1, r0, r1, mat, group=None, flat=None):
        """A tapered capsule from (x0, y0) radius r0 to (x1, y1) radius r1."""
        self.sid += 1
        g = group if group is not None else self.sid
        dx, dy = x1 - x0, y1 - y0
        L2 = dx * dx + dy * dy or 1e-6
        R = max(r0, r1) + 1
        for y in range(int(min(y0, y1) - R), int(max(y0, y1) + R) + 1):
            for x in range(int(min(x0, x1) - R), int(max(x0, x1) + R) + 1):
                px, py = x + 0.5, y + 0.5
                t = max(0.0, min(1.0, ((px - x0) * dx + (py - y0) * dy) / L2))
                qx, qy = x0 + dx * t, y0 + dy * t
                r = max(0.55, r0 + (r1 - r0) * t)
                ex, ey = px - qx, py - qy
                if ex * ex + ey * ey <= r * r:
                    self._put(x, y, mat, flat if flat is not None else self.light(ex / r, ey / r), g)

    def chain(self, pts, r0, r1, mat, group=None):
        """A curved limb through several points (horns, tails, roots), tapering r0 -> r1."""
        g = group if group is not None else self.sid + 1
        n = len(pts) - 1
        for i in range(n):
            ra, rb = lerp(r0, r1, i / n), lerp(r0, r1, (i + 1) / n)
            self.limb(pts[i][0], pts[i][1], pts[i + 1][0], pts[i + 1][1], ra, rb, mat, g)

    def poly(self, pts, mat, lv=1, group=None):
        self.sid += 1
        g = group if group is not None else self.sid
        ys = [p[1] for p in pts]
        for y in range(int(min(ys)), int(max(ys)) + 1):
            xs = []
            for (xa, ya), (xb, yb) in zip(pts, pts[1:] + pts[:1]):
                if (ya <= y + 0.5 < yb) or (yb <= y + 0.5 < ya):
                    xs.append(xa + (y + 0.5 - ya) * (xb - xa) / (yb - ya))
            xs.sort()
            for xa, xb in zip(xs[0::2], xs[1::2]):
                for x in range(int(round(xa)), int(round(xb))):
                    self._put(x, y, mat, lv, g)

    def render(self, fr, outline="night", glow=None, glow_a=ALPHA[3], weave=None):
        """Into a Frame: ramp colours, inner contour where a part overlaps an earlier part of
        another group, a 1 px outline and an optional 1 px glow ring outside it.
        `weave` = set of materials drawn as woven thread (alternate rows, small gaps)."""
        b = self.buf
        for (x, y), (sid, g, mat, lv) in b.items():
            m = self.mats[mat]
            if weave and mat in weave:
                if (y % 2 == 1 and (x + y // 2) % 3 == 0):
                    continue                                  # a gap between threads
                lv = max(0, lv - (1 if y % 2 else 0))
            col, a = m["ramp"][lv], m.get("a", (ALPHA[1], ALPHA[1], 255, 255))[lv]
            for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                o = b.get((nx, ny))
                if o and o[0] < sid and o[1] != g and m.get("line"):
                    col, a = m["line"], 255
                    break
            fr.put(x, y, col, a)
        edge = set()
        for (x, y) in b:
            for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                if (nx, ny) not in b:
                    edge.add((nx, ny))
        if outline:
            for (x, y) in edge:
                fr.put(x, y, outline, 255)
        if glow:
            ring = set()
            for (x, y) in edge:
                for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                    if (nx, ny) not in b and (nx, ny) not in edge:
                        ring.add((nx, ny))
            for (x, y) in ring:
                fr.put(x, y, glow, glow_a)


def arm_points(sx, sy, side, a_sh, a_el, l1, l2):
    """Shoulder (sx, sy); a_sh = upper arm angle from straight down (0) outwards (90 = level,
    180 = straight up); a_el bends the forearm back towards the body (positive = inward)."""
    a1 = math.radians(a_sh)
    ex, ey = sx + side * math.sin(a1) * l1, sy + math.cos(a1) * l1
    a2 = math.radians(a_sh - a_el)
    wx, wy = ex + side * math.sin(a2) * l2, ey + math.cos(a2) * l2
    return (ex, ey), (wx, wy), a2


def claws(pp, wx, wy, side, a2, open_, n, length, mat, r=1.3, group=None, spread=70):
    """Fingers or claws from the wrist, fanned by open_ (0 fist .. 1 spread)."""
    for k in range(n):
        f = (k / (n - 1) - 0.5) if n > 1 else 0
        ang = a2 + math.radians(f * spread * (0.25 + open_))
        ln = length * (0.45 + 0.55 * open_) * (1 - abs(f) * 0.3)
        tx, ty = wx + side * math.sin(ang) * ln, wy + math.cos(ang) * ln
        kx, ky = wx + side * math.sin(ang) * ln * 0.55, wy + math.cos(ang) * ln * 0.55
        bend = math.radians(18 * side)
        tx2 = kx + (tx - kx) * math.cos(bend) - (ty - ky) * math.sin(bend)
        ty2 = ky + (tx - kx) * math.sin(bend) + (ty - ky) * math.cos(bend)
        pp.chain([(wx, wy), (kx, ky), (tx2, ty2)], r, 0.5, mat, group)


def embers_up(fr, cx, cy, k, n, spread, height, cols=("orange", "yellow"), seed=0):
    r = rnd(seed)
    for e in range(n):
        ph = r.random()
        t = ((k * 0.09) + ph) % 1.0
        x = cx + (r.random() - 0.5) * spread + math.sin(t * 7 + e) * 1.5
        y = cy - t * height
        fr.put(x, y, cols[e % len(cols)], ALPHA[0] if t < 0.4 else ALPHA[1] if t < 0.75 else ALPHA[2])


def converge(fr, cx, cy, t, n, radius, col, seed):
    """Sparks pulled into a point (the preparation beat)."""
    r = rnd(seed)
    for e in range(n):
        a = r.random() * 2 * math.pi
        d = radius * (1 - t) * (0.5 + 0.5 * r.random())
        fr.put(cx + math.cos(a) * d, cy + math.sin(a) * d * 0.6, col, ALPHA[0] if r.random() < 0.5 else ALPHA[1])


def ring(fr, cx, cy, rad, col, a, squash=0.45, step=6):
    for d in range(0, 360, step):
        t = math.radians(d)
        fr.put(cx + math.cos(t) * rad, cy + math.sin(t) * rad * squash, col, a)


def finish(frames, k, fr, t_reveal=None, t_gone=None, seed=0, drift=(0, -10), fade=None):
    if t_reveal is not None:
        reveal(fr, t_reveal, 7000 + seed + k)
    if t_gone is not None:
        dissolve(fr, t_gone, 8000 + seed + k, drift=drift, palette_fade=fade)
    frames.append(fr)


# ======================================================================================
# Avatar Carmesim
# ======================================================================================

AV_MATS = {
    "skin": {"ramp": ["plum", "crimson", "crimson", "rose"], "line": "plum", "a": (255, 255, 255, 255)},
    "dark": {"ramp": ["night", "plum", "crimson", "rose"], "line": "night"},
    "bone": {"ramp": ["umber", "tan", "peach", "white"], "line": "umber", "a": (255, 255, 255, 255)},
    "eye": {"ramp": ["orange", "yellow", "white", "white"], "a": (255, 255, 255, 255)},
    "maw": {"ramp": ["night", "plum", "orange", "yellow"], "a": (255, 255, 255, 255)},
    "band": {"ramp": ["umber", "bronze", "tan", "yellow"], "line": "umber", "a": (255, 255, 255, 255)},
}
FIRE = ["crimson", "orange", "yellow", "white"]


def avatar_a_pose(pp, ox, oy, s, p):
    """Colosso: an upright, top-heavy titan of red spirit-flesh rising out of a column of fire;
    broad shoulders with bone spurs, a heavy brow, tusks (the raider's own mark), swept horns,
    thick forearms with gold bands and four claws per hand."""
    P = lambda x, y: (ox + x * s, oy + (y + p["hunch"] * 2) * s)
    sh_y = -27 + p["shrug"] * 3
    # the column it rises from (drawn first: the figure comes out of it)
    pp.limb(*P(0, 30), *P(0, 2), 2.5 * s, 9 * s, "skin", group=1)
    pp.ellipse(*P(0, -5), 11 * s, 9 * s, "skin", group=1)                         # belly
    pp.ellipse(*P(0, -19), 17 * s, 11.5 * s, "skin", group=2)                     # chest
    pp.limb(*P(-6, -21), *P(-1, -15), 1.2 * s, 0.6 * s, "skin", group=2, flat=0)  # pectoral split
    pp.limb(*P(6, -21), *P(1, -15), 1.2 * s, 0.6 * s, "skin", group=2, flat=0)
    for sd in (-1, 1):                                                             # abdomen plates
        pp.limb(*P(sd * 4, -9), *P(sd * 4, -2), 0.7 * s, 0.7 * s, "skin", group=1, flat=0)
    hy = -41 + p["hunch"] * 6 - p["head_up"] * 2
    pp.limb(*P(0, sh_y), *P(0, hy + 6), 6 * s, 5 * s, "skin", group=2)            # neck
    for sd in (-1, 1):                                                             # shoulders
        pp.ellipse(*P(sd * 19, sh_y), 9 * s, 7.5 * s, "skin", group=10 + sd)
        for k in range(3):                                                         # bone spurs
            bx = sd * (14 + k * 4)
            pp.chain([P(bx, sh_y - 5 + k), P(bx + sd * 2, sh_y - 9 + k), P(bx + sd * 3, sh_y - 12 + k * 1.5)], 1.6 * s, 0.5 * s, "bone", group=20 + sd)
    # head
    pp.ellipse(*P(0, hy), 8.5 * s, 8.5 * s, "skin", group=30)
    pp.ellipse(*P(0, hy + 5), 7 * s, 4.5 * s, "skin", group=30)                   # jaw
    for sd in (-1, 1):                                                             # horns
        pp.chain([P(sd * 6, hy - 5), P(sd * 11, hy - 8), P(sd * 15, hy - 13), P(sd * 15, hy - 19), P(sd * 12, hy - 23)],
                 2.8 * s, 0.6 * s, "bone", group=31)
    pp.poly([P(-8, hy - 2), P(8, hy - 2), P(6, hy + 1), P(-6, hy + 1)], "dark", lv=1, group=30)  # brow shadow
    eg = p["eyes"]
    for sd in (-1, 1):
        pp.ellipse(*P(sd * 3.6, hy - 0.2), (1.6 + 0.6 * eg) * s, 1.1 * s, "eye", group=30, flat=min(3, 1 + int(eg * 1.5)))
    mo = p["mouth"]
    pp.ellipse(*P(0, hy + 5.5), (3.5 + 1.5 * mo) * s, (0.8 + 2.6 * mo) * s, "maw", group=30, flat=0 if mo < 0.4 else 2)
    for sd in (-1, 1):                                                             # tusks
        pp.chain([P(sd * 3.2, hy + 7 + mo), P(sd * 4.2, hy + 3 + mo), P(sd * 4, hy + 0.5 + mo)], 1.3 * s, 0.5 * s, "bone", group=32)
    # arms (in front of the torso)
    for sd, (a_sh, a_el) in ((-1, p["armL"]), (1, p["armR"])):
        sx, sy = P(sd * 21, sh_y + 2)
        (ex, ey), (wx, wy), a2 = arm_points(sx, sy, sd, a_sh, a_el, 14 * s, 13 * s)
        g = 40 + sd
        pp.limb(sx, sy, ex, ey, 6 * s, 5 * s, "skin", group=g)
        pp.limb(ex, ey, wx, wy, 5 * s, 6.2 * s, "skin", group=g + 4)
        bx, by = ex + (wx - ex) * 0.8, ey + (wy - ey) * 0.8                       # bronze wrist band
        pp.limb(bx - (wx - ex) * 0.04, by - (wy - ey) * 0.04, bx + (wx - ex) * 0.04, by + (wy - ey) * 0.04, 6.4 * s, 6.4 * s, "band", group=g + 5, flat=2)
        hx, hy2 = wx + side_dir(sd, a2)[0] * 3.5 * s, wy + side_dir(sd, a2)[1] * 3.5 * s
        pp.ellipse(hx, hy2, 5.6 * s, 5.4 * s, "skin", group=g + 6)
        claws(pp, hx, hy2, sd, a2, p["open"], 4, 12 * s, "bone", r=1.8 * s, group=g + 7, spread=95)


def side_dir(side, a):
    return side * math.sin(a), math.cos(a)


def avatar_mane(fr, ox, oy, s, k, height):
    """A mane of fire behind the head and shoulders (drawn into the frame first)."""
    for i, (dx, h, w) in enumerate(((-24, 10, 5), (-17, 15, 6), (-9, 20, 7), (0, 24, 8), (9, 20, 7), (17, 15, 6), (24, 10, 5))):
        hh = h * height * (0.85 + 0.2 * math.sin(k * 0.9 + i * 1.7))
        if hh > 1:
            flame_tongue(fr, ox + dx * s, oy - 28 * s, hh * s, w * s, (dx / 8) * s, k * 0.8 + i, FIRE, ALPHA[1])


AV_A_TRACK = [
    # frame: rise (px down), scale, hunch, shrug, head_up, eyes, mouth, open, armL/armR (shoulder, elbow)
    (7,  dict(rise=18, s=0.55, hunch=0.4, shrug=0, head_up=0, eyes=0.3, mouth=0, open=0.0, armL=[25, 120], armR=[25, 120], mane=0.3)),
    (12, dict(rise=0, s=1.0, hunch=0.0, shrug=0, head_up=0, eyes=0.6, mouth=0, open=0.0, armL=[28, 118], armR=[28, 118], mane=0.6)),
    (14, dict(rise=0, s=1.0, hunch=0.0, shrug=0, head_up=0.2, eyes=0.7, mouth=0, open=0.0, armL=[30, 116], armR=[30, 116], mane=0.6)),
    (18, dict(rise=3, s=1.0, hunch=1.0, shrug=1.0, head_up=-0.5, eyes=0.4, mouth=0.1, open=0.0, armL=[12, 35], armR=[12, 35], mane=0.4)),
    (21, dict(rise=-3, s=1.0, hunch=-0.4, shrug=0.2, head_up=1.0, eyes=2.0, mouth=1.0, open=1.0, armL=[150, -15], armR=[150, -15], mane=1.3)),
    (23, dict(rise=-2, s=1.0, hunch=-0.3, shrug=0.0, head_up=1.0, eyes=2.0, mouth=1.0, open=1.0, armL=[135, -5], armR=[135, -5], mane=1.2)),
    (28, dict(rise=-1, s=1.0, hunch=-0.1, shrug=0.0, head_up=0.6, eyes=1.4, mouth=0.4, open=0.8, armL=[128, 0], armR=[128, 0], mane=1.0)),
    (36, dict(rise=-4, s=1.05, hunch=0.0, shrug=0.0, head_up=0.6, eyes=1.0, mouth=0.2, open=0.6, armL=[120, 10], armR=[120, 10], mane=0.8)),
]


def avatar_carmesim_a():
    """Avatar Carmesim, proposal A, "Colosso" (Tusk Raider): an upright titan, top-heavy V
    silhouette. Sparks gather on the raider, a column of fire climbs out of him, the titan
    grows out of it with arms crossed, crouches and gathers itself, then throws both arms up with
    open claws and roars (eyes and maw flare, a shock ring of embers), holds, burns away upwards."""
    W, H, ax, ay = 96, 104, 48, 102
    ox, oy0 = ax, ay - 28                         # the waist: the column joins the raider's chest
    frames = []
    N = 37
    for k in range(N):
        fr = Frame(W, H)
        if k <= 2:                                                      # 1 preparation
            converge(fr, ax, ay - 8, (k + 1) / 3, 26, 22, "orange", 11 + k)
            converge(fr, ax, ay - 8, (k + 1) / 3, 10, 14, "yellow", 31 + k)
            finish(frames, k, fr)
            continue
        if k <= 6:                                                      # 2 energy: a column of fire
            t = (k - 2) / 4
            for i, dx in enumerate((-4, -1, 2, 5)):
                flame_tongue(fr, ax + dx, ay - 6, 10 + 38 * t * (0.7 + 0.3 * math.sin(i * 2.1 + k)), 6, (i - 1.5) * 0.8, k + i, FIRE, ALPHA[1])
            embers_up(fr, ax, ay - 10, k, 10, 18, 50 * t, seed=k)
            finish(frames, k, fr)
            continue
        p = keys(AV_A_TRACK, k)
        oy = oy0 + p["rise"]
        avatar_mane(fr, ox, oy, p["s"], k, p["mane"])
        pp = Puppet(W, H, AV_MATS)
        avatar_a_pose(pp, ox, oy, p["s"], p)
        pp.render(fr, outline="plum", glow="orange", glow_a=ALPHA[2])
        for i, dx in enumerate((-3, 0, 3)):                             # it still burns at the root
            flame_tongue(fr, ax + dx, ay - 4, 9 + 3 * math.sin(k + i), 5, 0, k + i, FIRE, ALPHA[1])
        if 19 <= k <= 25:                                               # the roar: a shock ring
            r_ = (k - 18) * 7
            ring(fr, ax, ay - 2, r_, "yellow" if k < 22 else "orange", ALPHA[1] if k < 23 else ALPHA[2], 0.35, 4)
            ring(fr, ax, oy - 40, r_ * 0.8, "orange", ALPHA[2], 0.9, 8)
        if k >= 19:
            embers_up(fr, ax, oy - 10, k, 18, 70, 70, seed=90)
        if k <= 12:                                                     # 3 materialisation
            finish(frames, k, fr, t_reveal=0.25 + 0.75 * (k - 6) / 6, seed=1)
        elif k >= 29:                                                   # 7 dissolution
            finish(frames, k, fr, t_gone=(k - 28) / 8, seed=1, drift=(0, -16), fade="orange")
        else:
            finish(frames, k, fr)
    save_sheet("avatar_carmesim_a", frames)
    register("avatar_carmesim_a", name="Avatar Carmesim — A: Colosso", outfit="tusk_raider", kind="manifestation",
             w=W, h=H, anchor=[ax, ay], frames=N, frame_ms=75, layers=["main"],
             phases={"prep": [0, 2], "energy": [3, 6], "enter": [7, 12], "anticipation": [13, 18], "action": [19, 23], "hold": [24, 28], "exit": [29, 36]},
             interval_s=12.0, facing="same", alt_of="avatar_carmesim",
             note="Titã ereto de carne espiritual vermelha (silhueta em V, ombros largos com esporões de osso, presas como as do saqueador, chifres, antebraços com braçadeiras de ouro e garras). Faíscas se juntam, uma coluna de fogo sobe do personagem, o titã cresce dela de braços cruzados, se encolhe juntando força, ergue os braços com as garras abertas e ruge (olhos e boca acendem, anel de choque de brasas), sustenta e queima para cima.")
    return frames


def avatar_b_pose(pp, ox, oy, s, p, tips=None):
    """Furia: a hunched, long-armed predator spirit, a wide low silhouette: shoulders above the
    head, the skull thrust forward between them with one swept crest-horn and a long jaw, a
    ridge of fire along the spine, arms that reach the ground, three long talons per hand."""
    P = lambda x, y: (ox + x * s, oy + y * s)
    sh_y = -24 + p["shrug"] * 3
    pp.limb(*P(0, 26), *P(0, 0), 2.5 * s, 8 * s, "skin", group=1)                # the column
    pp.ellipse(*P(0, -6), 12 * s, 8 * s, "skin", group=1)                         # belly
    pp.ellipse(*P(0, -17), 20 * s, 10 * s, "skin", group=2)                       # broad hunched chest
    for k in range(4):                                                             # ribs
        y = -19 + k * 3
        for sd in (-1, 1):
            pp.limb(*P(sd * 5, y), *P(sd * (12 - k), y + 1.5), 0.7 * s, 0.5 * s, "skin", group=2, flat=0)
    for sd in (-1, 1):                                                             # high shoulders
        pp.ellipse(*P(sd * 17, sh_y), 8.5 * s, 8 * s, "skin", group=10 + sd)
        pp.chain([P(sd * 13, sh_y - 6), P(sd * 16, sh_y - 11), P(sd * 21, sh_y - 13)], 2.0 * s, 0.6 * s, "bone", group=20 + sd)
    hy = -22 + p["head_dn"] * 4 - p["head_up"] * 7                                 # head low between them
    pp.ellipse(*P(0, hy), 7 * s, 7 * s, "skin", group=30)
    pp.limb(*P(0, hy + 2), *P(0, hy + 8 + p["mouth"] * 2), 5.5 * s, 3.8 * s, "skin", group=30)   # long jaw
    for dx, top, r0 in ((0, 13, 2.6), (-4.5, 8, 1.9), (4.5, 8, 1.9), (-8, 4, 1.5), (8, 4, 1.5)):   # a crown of bone spikes
        pp.chain([P(dx, hy - 4), P(dx * 1.25, hy - 4 - top * 0.6), P(dx * 1.45, hy - 4 - top)], r0 * s, 0.5 * s, "bone", group=31)
    pp.poly([P(-7, hy - 2), P(7, hy - 2), P(5, hy + 1), P(-5, hy + 1)], "dark", lv=1, group=30)
    eg = p["eyes"]
    for sd in (-1, 1):
        pp.ellipse(*P(sd * 3.2, hy - 0.3), (1.4 + 0.6 * eg) * s, 1.0 * s, "eye", group=30, flat=min(3, 1 + int(eg * 1.5)))
    mo = p["mouth"]
    pp.ellipse(*P(0, hy + 6.5 + mo), (2.6 + 1.2 * mo) * s, (0.7 + 2.4 * mo) * s, "maw", group=30, flat=0 if mo < 0.4 else 2)
    for sd in (-1, 1):
        pp.chain([P(sd * 2.6, hy + 8 + mo * 2), P(sd * 3.4, hy + 5 + mo), P(sd * 3, hy + 3)], 1.1 * s, 0.4 * s, "bone", group=32)
    for sd, (a_sh, a_el) in ((-1, p["armL"]), (1, p["armR"])):
        sx, sy = P(sd * 19, sh_y + 2)
        (ex, ey), (wx, wy), a2 = arm_points(sx, sy, sd, a_sh, a_el, 13 * s, 13.5 * s)
        g = 40 + sd
        pp.limb(sx, sy, ex, ey, 5.2 * s, 4.2 * s, "skin", group=g)
        pp.limb(ex, ey, wx, wy, 4.4 * s, 4.8 * s, "skin", group=g + 4)
        dx, dy = side_dir(sd, a2)
        hx, hy2 = wx + dx * 3 * s, wy + dy * 3 * s
        pp.ellipse(hx, hy2, 4.6 * s, 4.4 * s, "skin", group=g + 6)
        claws(pp, hx, hy2, sd, a2, p["open"], 3, 13 * s, "bone", r=1.9 * s, group=g + 7, spread=60)
        if tips is not None:
            tips.append((hx + dx * 12 * s, hy2 + dy * 12 * s))


def spine_fire(fr, ox, oy, s, k, height):
    for i, (dx, h, w) in enumerate(((-14, 9, 5), (-8, 14, 6), (-3, 17, 6), (3, 17, 6), (8, 14, 6), (14, 9, 5))):
        hh = h * height * (0.8 + 0.25 * math.sin(k * 1.1 + i * 2.3))
        if hh > 1:
            flame_tongue(fr, ox + dx * s, oy - 26 * s, hh * s, w * s, -dx / 5 * s, k + i, FIRE, ALPHA[1])


AV_B_TRACK = [
    (7,  dict(rise=16, s=0.55, shrug=0.5, head_dn=1, head_up=0, eyes=0.3, mouth=0, open=0.2, armL=[14, 4], armR=[14, 4], fire=0.3)),
    (12, dict(rise=0, s=1.0, shrug=0.5, head_dn=1, head_up=0, eyes=0.7, mouth=0.1, open=0.3, armL=[16, 6], armR=[16, 6], fire=0.6)),
    (14, dict(rise=2, s=1.0, shrug=0.9, head_dn=1, head_up=0, eyes=0.8, mouth=0.2, open=0.3, armL=[12, 10], armR=[12, 10], fire=0.6)),
    (17, dict(rise=-4, s=1.0, shrug=1.0, head_dn=0, head_up=0.6, eyes=1.2, mouth=0.5, open=1.0, armL=[42, -205], armR=[42, -205], fire=1.0)),
    (18, dict(rise=-4, s=1.0, shrug=1.0, head_dn=0, head_up=0.6, eyes=1.6, mouth=0.8, open=1.0, armL=[46, -200], armR=[46, -200], fire=1.1)),
    (20, dict(rise=1, s=1.0, shrug=0.6, head_dn=0.6, head_up=0, eyes=2.0, mouth=1.0, open=1.0, armL=[100, 5], armR=[100, 5], fire=1.4)),
    (22, dict(rise=3, s=1.0, shrug=0.9, head_dn=0.8, head_up=0, eyes=2.0, mouth=1.0, open=1.0, armL=[45, 20], armR=[45, 20], fire=1.3)),
    (27, dict(rise=2, s=1.0, shrug=0.7, head_dn=0.3, head_up=0.4, eyes=1.5, mouth=0.9, open=0.9, armL=[50, 16], armR=[50, 16], fire=1.0)),
    (35, dict(rise=-3, s=1.05, shrug=0.5, head_dn=0, head_up=0.5, eyes=1.0, mouth=0.3, open=0.7, armL=[52, 12], armR=[52, 12], fire=0.8)),
]


def avatar_carmesim_b():
    """Avatar Carmesim, proposal B, "Furia" (Tusk Raider): a hunched long-armed predator spirit,
    a wide low silhouette (B against A's tall V). Embers gather, fire climbs from the raider, the
    beast grows out of it hunched, rears back with both arms crossed high over its head, then
    tears them down and outwards: an X of claw trails across the air; it holds, snarling, and
    burns away."""
    W, H, ax, ay = 96, 92, 48, 90
    ox, oy0 = ax, ay - 26
    frames = []
    N = 36
    prev = None
    for k in range(N):
        fr = Frame(W, H)
        if k <= 2:
            converge(fr, ax, ay - 8, (k + 1) / 3, 26, 22, "orange", 51 + k)
            converge(fr, ax, ay - 8, (k + 1) / 3, 10, 14, "yellow", 71 + k)
            finish(frames, k, fr)
            continue
        if k <= 6:
            t = (k - 2) / 4
            for i, dx in enumerate((-6, -2, 2, 6)):
                flame_tongue(fr, ax + dx, ay - 6, 8 + 30 * t * (0.7 + 0.3 * math.sin(i * 1.7 + k)), 6, (i - 1.5) * 1.4, k + i, FIRE, ALPHA[1])
            embers_up(fr, ax, ay - 10, k, 10, 22, 40 * t, seed=k + 5)
            finish(frames, k, fr)
            continue
        p = keys(AV_B_TRACK, k)
        oy = oy0 + p["rise"]
        spine_fire(fr, ox, oy, p["s"], k, p["fire"])
        tips = []
        pp = Puppet(W, H, AV_MATS)
        avatar_b_pose(pp, ox, oy, p["s"], p, tips)
        pp.render(fr, outline="plum", glow="orange", glow_a=ALPHA[2])
        if 19 <= k <= 24:                                 # the X: three claw marks each way, torn in the air
            grow = min(1.0, (k - 18) / 2)
            cx, cy, R = ox, oy - 20, 28 * grow
            a = ALPHA[0] if k <= 21 else ALPHA[1] if k <= 23 else ALPHA[2]
            for sgn in (-1, 1):
                for j in (-1, 0, 1):
                    off = j * 4
                    x0, y0 = cx - R, cy - sgn * R * 0.8 + off
                    x1, y1 = cx + R, cy + sgn * R * 0.8 + off
                    fr.line(x0, y0, x1, y1, "white" if j == 0 and k <= 21 else "yellow", a)
                    fr.line(x0, y0 + 1, x1, y1 + 1, "orange", min(a, ALPHA[1]))
        prev = tips
        for i, dx in enumerate((-3, 0, 3)):
            flame_tongue(fr, ax + dx, ay - 4, 9 + 3 * math.sin(k + i), 5, 0, k + i, FIRE, ALPHA[1])
        if 20 <= k <= 25:
            ring(fr, ax, ay - 2, (k - 19) * 7, "yellow" if k < 23 else "orange", ALPHA[1] if k < 24 else ALPHA[2], 0.35, 4)
        if k >= 20:
            embers_up(fr, ax, oy - 6, k, 16, 70, 60, seed=93)
        if k <= 12:
            finish(frames, k, fr, t_reveal=0.25 + 0.75 * (k - 6) / 6, seed=2)
        elif k >= 28:
            finish(frames, k, fr, t_gone=(k - 27) / 8, seed=2, drift=(0, -16), fade="orange")
        else:
            finish(frames, k, fr)
    save_sheet("avatar_carmesim_b", frames)
    register("avatar_carmesim_b", name="Avatar Carmesim — B: Fúria", outfit="tusk_raider", kind="manifestation",
             w=W, h=H, anchor=[ax, ay], frames=N, frame_ms=75, layers=["main"],
             phases={"prep": [0, 2], "energy": [3, 6], "enter": [7, 12], "anticipation": [13, 17], "action": [18, 22], "hold": [23, 27], "exit": [28, 35]},
             interval_s=12.0, facing="same", alt_of="avatar_carmesim",
             note="Fera espiritual curvada, de braços longos (silhueta larga e baixa): ombros acima da cabeça, crânio projetado com uma crista-chifre e mandíbula longa, crista de fogo na espinha, três garras longas por mão. Surge curvada do fogo, recua cruzando os braços sobre a cabeça e os rasga para baixo e para fora, deixando um X de rastros de garra no ar; sustenta rosnando e queima.")
    return frames


GU_MATS = {
    "gold": {"ramp": ["bronze", "bronze", "yellow", "white"], "line": "umber", "a": (ALPHA[1], 255, 255, 255)},
    "void": {"ramp": ["night", "night", "indigo", "indigo"], "a": (255, 255, 255, 255)},
    "silver": {"ramp": ["navy", "steel", "ice", "white"], "line": "navy", "a": (ALPHA[1], 255, 255, 255)},
    "blue": {"ramp": ["indigo", "blue", "sky", "ice"], "line": "indigo", "a": (ALPHA[1], 255, 255, 255)},
    "needle": {"ramp": ["bronze", "yellow", "white", "white"], "line": "umber", "a": (255, 255, 255, 255)},
}


def poly_grad(pp, pts, mat, group, cx, w):
    """A polygon lit from the left: light third, mid third, shadow third."""
    pp.sid += 1
    ys = [p[1] for p in pts]
    for y in range(int(min(ys)), int(max(ys)) + 1):
        xs = []
        for (xa, ya), (xb, yb) in zip(pts, pts[1:] + pts[:1]):
            if (ya <= y + 0.5 < yb) or (yb <= y + 0.5 < ya):
                xs.append(xa + (y + 0.5 - ya) * (xb - xa) / (yb - ya))
        xs.sort()
        for xa, xb in zip(xs[0::2], xs[1::2]):
            for x in range(int(round(xa)), int(round(xb))):
                u = (x + 0.5 - cx) / max(1.0, w)
                pp._put(x, y, mat, 2 if u < -0.1 else 1 if u < 0.6 else 0, group)


def fingers(pp, wx, wy, side, a2, open_, n, length, mat, r, group, spread=80):
    """Long thin fingers; returns the tip positions (the strings hang from them)."""
    tips = []
    for k in range(n):
        f = (k / (n - 1) - 0.5) if n > 1 else 0
        ang = a2 + math.radians(f * spread * (0.2 + open_))
        ln = length * (0.5 + 0.5 * open_)
        kx, ky = wx + side * math.sin(ang) * ln * 0.55, wy + math.cos(ang) * ln * 0.55
        tx, ty = wx + side * math.sin(ang) * ln, wy + math.cos(ang) * ln
        pp.chain([(wx, wy), (kx, ky), (tx, ty)], r, 0.5, mat, group)
        tips.append((tx, ty))
    return tips


def strings(fr, tips, k, tension, length, col="cyan", seed=0):
    """A puppeteer's string from each fingertip: slack ones hang and sway each on its own
    phase; taut ones (tension 1) are pulled straight up."""
    for i, (tx, ty) in enumerate(tips):
        ph = k * 0.7 + i * 1.9 + seed
        ex = tx + math.sin(ph) * 3 * (1 - tension)
        ey = ty + length * (1 - 2 * tension)
        pts = []
        for j in range(9):
            u = j / 8
            bend = math.sin(u * math.pi) * math.sin(ph + u * 3) * 2.5 * (1 - tension)
            pts.append((tx + (ex - tx) * u + bend, ty + (ey - ty) * u))
        for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
            fr.line(x0, y0, x1, y1, col, ALPHA[1] if tension < 0.5 else ALPHA[0])
        fr.put(ex, ey, "white", ALPHA[0])


def strands(fr, ox, oy, ax, ay, s, n, col, a, wave=0.0, k=0):
    """Threads from the figure's hem down into the character: it is woven out of them."""
    for i in range(n):
        f = i / (n - 1) - 0.5
        x0, y0 = ox + f * 30 * s, oy
        pts = [(lerp(x0, ax + f * 6, u) + math.sin(u * 5 + i + k * 0.6) * wave, lerp(y0, ay - 6, u)) for u in (0, .25, .5, .75, 1)]
        for (xa, ya), (xb, yb) in zip(pts, pts[1:]):
            fr.line(xa, ya, xb, yb, col, a)


def threads_rise(fr, ax, ay, t, k, n, height, cols):
    for i in range(n):
        f = i / (n - 1) - 0.5
        top = ay - 6 - height * t * (0.75 + 0.25 * math.sin(i * 2.3))
        for y in range(int(top), int(ay - 6)):
            u = (ay - 6 - y) / max(1.0, height)
            x = ax + f * (6 + 30 * u) + math.sin(y * 0.3 + i + k) * 1.2
            fr.put(x, y, cols[i % len(cols)], ALPHA[1])
        fr.put(ax + f * (6 + 30 * (ay - 6 - top) / max(1.0, height)), top, "white", ALPHA[0])


def unravel(fr, t, seed, cols, n=18):
    """Loose filaments flying off a dissolving thread figure."""
    r = rnd(seed)
    pts = list(fr.px.keys())
    if not pts:
        return
    for i in range(n):
        x, y = pts[r.randrange(len(pts))]
        L = 4 + r.random() * 8
        ang = -math.pi / 2 + (r.random() - 0.5) * 1.6
        dx, dy = math.cos(ang) * L, math.sin(ang) * L
        fr.line(x + dx * t, y + dy * t - 6 * t, x + dx * (t + 0.6), y + dy * (t + 0.6) - 6 * t, cols[i % len(cols)], ALPHA[2] if t > 0.5 else ALPHA[1])


# ---------------------------------------------------------------------- A: Tecelão Velado

def guard_a_pose(pp, ox, oy, s, p):
    P = lambda x, y: (ox + x * s, oy + y * s)
    poly_grad(pp, [P(-8, -46), P(8, -46), P(17, -36), P(22, -4), P(15, 2), P(7, -2), P(0, 3), P(-7, -2), P(-15, 2), P(-22, -4), P(-17, -36)],
              "gold", 1, ox - 3 * s, 20 * s)                                       # the cloak, ragged hem
    for x0, x1 in ((-9, -12), (-2, -2), (6, 9)):                                   # its folds
        pp.limb(*P(x0, -32), *P(x1, -4), 0.6 * s, 0.9 * s, "gold", group=1, flat=0)
    for sd in (-1, 1):
        pp.ellipse(*P(sd * 13, -38), 7 * s, 5 * s, "gold", group=2)
    tilt = p["bow"]
    hx, hy = 0 + tilt * 1.5, -50 + tilt * 3
    pp.ellipse(*P(hx, hy), 9.5 * s, 10.5 * s, "gold", group=3)                    # the hood
    pp.poly([P(hx - 6, hy - 6), P(hx + 6, hy - 6), P(hx + 3, hy - 16), P(hx - 1, hy - 20)], "gold", lv=2, group=3)   # its peak
    pp.ellipse(*P(hx + 0.5, hy + 2), 6 * s, 7.5 * s, "void", group=3, flat=0)     # the dark inside
    for sd, (a_sh, a_el) in ((-1, p["armL"]), (1, p["armR"])):
        sx, sy = P(sd * 15, -36)
        (ex, ey), (wx, wy), a2 = arm_points(sx, sy, sd, a_sh, a_el, 12 * s, 13 * s)
        g = 40 + sd
        pp.limb(sx, sy, ex, ey, 2.8 * s, 2.3 * s, "gold", group=g)
        pp.limb(ex, ey, wx, wy, 2.3 * s, 2.0 * s, "gold", group=g + 2)
        p.setdefault("_tips", []).extend(fingers(pp, wx, wy, sd, a2, p["open"], 4, 8 * s, "gold", 0.9 * s, g + 3))
    return P(hx + 0.5, hy + 2)


GU_A_TRACK = [
    (7,  dict(rise=14, s=0.7, bow=0, open=0.2, tension=0, web=0, eye=0.3, armL=[14, 8], armR=[14, 8])),
    (13, dict(rise=0, s=1.0, bow=0, open=0.3, tension=0, web=0, eye=0.6, armL=[18, 10], armR=[18, 10])),
    (17, dict(rise=2, s=1.0, bow=1.0, open=0.0, tension=0.1, web=0, eye=0.4, armL=[34, 105], armR=[34, 105])),
    (19, dict(rise=-3, s=1.0, bow=-0.5, open=1.0, tension=1.0, web=0.3, eye=1.6, armL=[160, 8], armR=[160, 8])),
    (22, dict(rise=-3, s=1.0, bow=-0.5, open=1.0, tension=1.0, web=1.0, eye=2.0, armL=[150, -10], armR=[150, -10])),
    (27, dict(rise=-2, s=1.0, bow=-0.3, open=0.9, tension=0.8, web=1.0, eye=1.5, armL=[146, -12], armR=[146, -12])),
    (37, dict(rise=-5, s=1.0, bow=0, open=0.6, tension=0.2, web=0.4, eye=0.8, armL=[130, -5], armR=[130, -5])),
]


def guardiao_das_cordas_a():
    """Guardiao das Cordas, proposal A, "Tecelao Velado" (Needlebearer): a tall hooded figure
    woven of gold thread, nothing inside the hood but dark and a needle's-eye of light; long
    arms with puppeteer strings hanging from every finger, each swaying on its own. Threads
    shoot up from the bearer and weave it bottom-up; it bows and draws its hands in, then
    throws them up: the strings snap taut and a cat's cradle of light stretches between its
    hands; it holds it, then comes undone into loose filaments."""
    W, H, ax, ay = 80, 100, 40, 98
    ox, oy0 = ax, ay - 20
    frames = []
    N = 38
    for k in range(N):
        fr = Frame(W, H)
        if k <= 2:
            converge(fr, ax, ay - 8, (k + 1) / 3, 24, 22, "yellow", 111 + k)
            converge(fr, ax, ay - 8, (k + 1) / 3, 8, 12, "cyan", 131 + k)
            finish(frames, k, fr)
            continue
        if k <= 6:
            threads_rise(fr, ax, ay, (k - 2) / 4, k, 7, 70, ("yellow", "yellow", "cyan"))
            finish(frames, k, fr)
            continue
        p = keys(GU_A_TRACK, k)
        oy = oy0 + p["rise"]
        strands(fr, ox, oy, ax, ay, p["s"], 7, "bronze", ALPHA[1], wave=1.0, k=k)
        pp = Puppet(W, H, GU_MATS)
        p["_tips"] = []
        eye = guard_a_pose(pp, ox, oy, p["s"], p)
        pp.render(fr, outline="night", glow="yellow", glow_a=ALPHA[3], weave={"gold"})
        # the needle's eye in the dark of the hood
        ex, ey = eye
        e = p["eye"]
        fr.ellipse(ex, ey, 1.6 + 0.4 * e, 3.2 + 0.6 * e, "cyan" if e < 1.5 else "white", 255)
        fr.put(ex, ey, "white", ALPHA[1])
        tips = p["_tips"]
        strings(fr, tips, k, p["tension"], 22, "cyan", seed=3)
        if p["web"] > 0.05 and len(tips) == 8:                     # the cat's cradle between the hands
            L, R = tips[:4], tips[4:]
            a = ALPHA[0] if p["web"] > 0.6 else ALPHA[1]
            for i in range(4):
                for j in (i, 3 - i):
                    if (i + j) % 2 == 0 or j == 3 - i:
                        x0, y0 = L[i]
                        x1, y1 = R[j]
                        mx, my = (x0 + x1) / 2, (y0 + y1) / 2 + (6 if i % 2 else -6) * p["web"]
                        xm0, ym0 = lerp(x0, mx, p["web"]), lerp(y0, my, p["web"])
                        fr.line(x0, y0, xm0, ym0, "white" if i == j else "cyan", a)
                        fr.line(x1, y1, lerp(x1, mx, p["web"]), lerp(y1, my, p["web"]), "white" if i == j else "cyan", a)
        if 20 <= k <= 24:
            ring(fr, ox, oy - 40, (k - 19) * 6, "cyan", ALPHA[1] if k < 23 else ALPHA[2], 0.8, 8)
        if k <= 13:
            finish(frames, k, fr, t_reveal=0.2 + 0.8 * (k - 6) / 7, seed=3)
        elif k >= 28:
            t = (k - 27) / 10
            dissolve(fr, t, 9100 + k, drift=(5, -12), palette_fade="bronze")
            unravel(fr, t, 9300 + k, ("yellow", "bronze", "cyan"))
            frames.append(fr)
        else:
            finish(frames, k, fr)
    save_sheet("guardiao_das_cordas_a", frames)
    register("guardiao_das_cordas_a", name="Guardião das Cordas — A: Tecelão Velado", outfit="needlebearer", kind="manifestation",
             w=W, h=H, anchor=[ax, ay], frames=N, frame_ms=75, layers=["main"],
             phases={"prep": [0, 2], "energy": [3, 6], "enter": [7, 13], "anticipation": [14, 17], "action": [18, 22], "hold": [23, 27], "exit": [28, 37]},
             interval_s=12.0, facing="same", alt_of="guardiao_das_cordas",
             note="Figura alta de capuz e manto tecidos em fio dourado; no capuz, só escuridão e um olho em forma de buraco de agulha. Braços longos com fios de marionete pendendo de cada dedo, cada um balançando no seu ritmo. Fios sobem do portador e a tecem de baixo para cima; ela se curva e recolhe as mãos, depois as ergue: os fios se esticam e uma cama de gato de luz se forma entre as mãos; sustenta e se desfaz em filamentos soltos.")
    return frames


# ---------------------------------------------------------------------- B: Sentinela Tecida

def guard_b_pose(pp, ox, oy, s, p):
    P = lambda x, y: (ox + x * s, oy + y * s)
    poly_grad(pp, [P(-13, -14), P(13, -14), P(17, 0), P(9, -2), P(0, 2), P(-9, -2), P(-17, 0)], "blue", 1, ox - 2 * s, 15 * s)  # tassets
    pp.ellipse(*P(0, -24), 13 * s, 12 * s, "silver", group=2)                     # cuirass
    pp.limb(*P(0, -34), *P(0, -15), 0.7 * s, 0.7 * s, "silver", group=2, flat=0)   # its keel
    for sd in (-1, 1):                                                             # layered pauldrons
        pp.ellipse(*P(sd * 15, -33), 9.5 * s, 7 * s, "silver", group=10 + sd)
        pp.ellipse(*P(sd * 17, -28), 7.5 * s, 4.5 * s, "silver", group=12 + sd)
    hy = -45 - p["look"] * 1.5
    pp.ellipse(*P(0, hy), 7.5 * s, 8.5 * s, "silver", group=20)                   # helm
    pp.poly([P(-6, hy - 1), P(6, hy - 1), P(5, hy + 2), P(-5, hy + 2)], "void", lv=0, group=20)   # visor slit
    pp.chain([P(0, hy - 7), P(0, hy - 14), P(0.5, hy - 20), P(1, hy - 25)], 2.2 * s, 0.5 * s, "needle", group=21)  # needle crest
    for sd in (-1, 1):
        pp.chain([P(sd * 6, hy - 3), P(sd * 10, hy - 8), P(sd * 11, hy - 12)], 1.4 * s, 0.5 * s, "silver", group=22)  # helm wings
    out = {}
    for sd, (a_sh, a_el) in ((-1, p["armL"]), (1, p["armR"])):
        sx, sy = P(sd * 17, -31)
        (ex, ey), (wx, wy), a2 = arm_points(sx, sy, sd, a_sh, a_el, 11 * s, 11 * s)
        g = 40 + sd
        pp.limb(sx, sy, ex, ey, 4.2 * s, 3.6 * s, "silver", group=g)
        pp.limb(ex, ey, wx, wy, 3.8 * s, 4.2 * s, "silver", group=g + 2)
        pp.ellipse(wx, wy, 3.6 * s, 3.6 * s, "silver", group=g + 3)              # gauntlet
        out[sd] = (wx, wy)
    # the great needle in the right hand (tip down), drawn over the hand
    nx, ny = out[1]
    pp.limb(nx, ny - 26 * s, nx, ny + 24 * s, 2.0 * s, 0.6 * s, "needle", group=50)
    pp.ellipse(nx, ny - 21 * s, 1.0 * s, 2.6 * s, "void", group=50, flat=0)       # its eye
    pp.ellipse(nx, ny, 3.6 * s, 3.2 * s, "silver", group=51)                      # the fist round it
    return P(0, hy + 0.5), (nx, ny - 21 * s), (nx, ny + 24 * s)


GU_B_TRACK = [
    (7,  dict(rise=14, s=0.7, look=0, visor=0.3, armL=[16, 20], armR=[22, 70])),
    (13, dict(rise=0, s=1.0, look=0, visor=0.6, armL=[16, 20], armR=[22, 70])),
    (17, dict(rise=-6, s=1.0, look=1.0, visor=1.0, armL=[60, 90], armR=[150, 12])),
    (18, dict(rise=-7, s=1.0, look=1.0, visor=1.2, armL=[62, 90], armR=[156, 8])),
    (20, dict(rise=2, s=1.0, look=-0.5, visor=2.0, armL=[30, 40], armR=[30, 60])),
    (21, dict(rise=3, s=1.0, look=-0.5, visor=2.0, armL=[28, 40], armR=[24, 60])),
    (27, dict(rise=2, s=1.0, look=0, visor=1.4, armL=[22, 30], armR=[24, 60])),
    (37, dict(rise=-2, s=1.0, look=0, visor=0.8, armL=[18, 20], armR=[22, 65])),
]


def guardiao_das_cordas_b():
    """Guardiao das Cordas, proposal B, "Sentinela Tecida" (Needlebearer): a broad knight woven
    of silver-blue thread, a needle for a crest, layered pauldrons, a visor of light, holding a
    great gold needle tip down. Woven up from the bearer, it lifts the needle high, then drives it
    into the ground: a dome of woven threads (rings and spokes) springs up round the bearer;
    it stands guard, then comes undone."""
    W, H, ax, ay = 80, 100, 40, 98
    ox, oy0 = ax - 2, ay - 22
    frames = []
    N = 38
    for k in range(N):
        fr = Frame(W, H)
        if k <= 2:
            converge(fr, ax, ay - 8, (k + 1) / 3, 24, 22, "ice", 211 + k)
            converge(fr, ax, ay - 8, (k + 1) / 3, 8, 12, "yellow", 231 + k)
            finish(frames, k, fr)
            continue
        if k <= 6:
            threads_rise(fr, ax, ay, (k - 2) / 4, k, 7, 64, ("ice", "sky", "yellow"))
            finish(frames, k, fr)
            continue
        p = keys(GU_B_TRACK, k)
        oy = oy0 + p["rise"]
        strands(fr, ox, oy, ax, ay, p["s"], 7, "sky", ALPHA[1], wave=0.8, k=k)
        if 20 <= k <= 30:                                          # the woven dome round the bearer
            t = min(1.0, (k - 19) / 3)
            fade = ALPHA[0] if k <= 23 else ALPHA[1] if k <= 27 else ALPHA[2]
            R = 34 * t
            for lvl in range(4):
                rr = R * (1 - lvl * 0.22)
                hh = lvl * 9 * t
                ring(fr, ax, ay - 4 - hh, rr, "ice" if lvl else "white", fade, 0.42, 5)
            for sp in range(10):
                a = sp / 10 * 2 * math.pi
                x0, y0 = ax + math.cos(a) * R, ay - 4 + math.sin(a) * R * 0.42
                fr.line(x0, y0, ax + math.cos(a) * R * 0.3, ay - 4 - 30 * t + math.sin(a) * R * 0.12, "sky", min(fade, ALPHA[1]))
        pp = Puppet(W, H, GU_MATS)
        visor, eye, tip = guard_b_pose(pp, ox, oy, p["s"], p)
        pp.render(fr, outline="night", glow="ice", glow_a=ALPHA[3], weave={"silver", "blue"})
        vx, vy = visor
        v = p["visor"]
        fr.line(vx - 4, vy, vx + 4, vy, "cyan" if v < 1.5 else "white", 255)
        if v >= 1.5:
            fr.line(vx - 6, vy, vx + 6, vy, "cyan", ALPHA[1])
        # a thread through the needle's eye, trailing behind it
        nx, ny = eye
        for j in range(14):
            u = j / 13
            fr.put(nx + 2 + u * 10 + math.sin(u * 6 + k * 0.7) * 2, ny + u * 14, "yellow", ALPHA[1])
        if 20 <= k <= 22:                                          # the impact
            tx, ty = tip
            for d in range(8):
                a = d / 8 * 2 * math.pi
                fr.line(tx, ty, tx + math.cos(a) * (k - 18) * 3, ty + math.sin(a) * (k - 18) * 1.5, "white", ALPHA[0])
        if k <= 13:
            finish(frames, k, fr, t_reveal=0.2 + 0.8 * (k - 6) / 7, seed=4)
        elif k >= 28:
            t = (k - 27) / 10
            dissolve(fr, t, 9500 + k, drift=(-5, -12), palette_fade="sky")
            unravel(fr, t, 9700 + k, ("ice", "sky", "yellow"))
            frames.append(fr)
        else:
            finish(frames, k, fr)
    save_sheet("guardiao_das_cordas_b", frames)
    register("guardiao_das_cordas_b", name="Guardião das Cordas — B: Sentinela Tecida", outfit="needlebearer", kind="manifestation",
             w=W, h=H, anchor=[ax, ay], frames=N, frame_ms=75, layers=["main"],
             phases={"prep": [0, 2], "energy": [3, 6], "enter": [7, 13], "anticipation": [14, 18], "action": [19, 22], "hold": [23, 27], "exit": [28, 37]},
             interval_s=12.0, facing="same", alt_of="guardiao_das_cordas",
             note="Cavaleiro largo tecido em fio prateado e azul: crista em forma de agulha, ombreiras em camadas, viseira de luz e uma grande agulha dourada de ponta para baixo. Tecido a partir do portador, ergue a agulha e a crava no chão: uma cúpula de fios (anéis e raios) se ergue em volta do portador; fica de guarda e se desfaz.")
    return frames


WING_MATS = {
    "feather": {"ramp": ["sky", "ice", "white", "white"], "line": "blue", "a": (ALPHA[1], 255, 255, 255)},
    "covert": {"ramp": ["ice", "white", "white", "white"], "line": "sky", "a": (255, 255, 255, 255)},
    "far": {"ramp": ["blue", "sky", "ice", "ice"], "line": "navy", "a": (ALPHA[1], ALPHA[1], 255, 255)},
    "membrane": {"ramp": ["night", "plum", "purple", "pink"], "line": "night", "a": (255, 255, 255, 255)},
    "bone": {"ramp": ["black", "night", "plum", "rose"], "line": "black", "a": (255, 255, 255, 255)},
    "farm": {"ramp": ["night", "night", "plum", "purple"], "line": "black", "a": (ALPHA[1], ALPHA[1], 255, 255)},
}


def wing_bones(rx, ry, side, th, el, wr, size, sq=1.0):
    """Shoulder -> elbow -> wrist -> tip. th: humerus angle above the horizontal (outwards);
    el folds the forearm back down towards the body; wr turns the hand. sq squashes x (the
    side view sees the wing foreshortened)."""
    L1, L2, L3 = 8 * size, 10 * size, 9 * size
    a1 = math.radians(th)
    a2 = math.radians(th - el)
    a3 = math.radians(th - el + wr)
    e = (rx + side * math.cos(a1) * L1 * sq, ry - math.sin(a1) * L1)
    w = (e[0] + side * math.cos(a2) * L2 * sq, e[1] - math.sin(a2) * L2)
    t = (w[0] + side * math.cos(a3) * L3 * sq, w[1] - math.sin(a3) * L3)
    return e, w, t, (a1, a2, a3)


def angel_wing(pp, rx, ry, side, th, el, wr, spread, lag, size=1.0, sq=1.0, mat="feather", cov="covert", g0=100):
    """Feathers first (primaries from the hand, secondaries from the forearm), coverts over
    them, so each feather keeps its own contour. lag bends every feather against the motion."""
    e, w, t, (a1, a2, a3) = wing_bones(rx, ry, side, th, el, wr, size, sq)
    gid = g0
    # primaries: 7 from the wrist to the tip, fanned downwards and outwards
    for i in range(7):
        f = i / 6
        bx, by = lerp(w[0], t[0], f), lerp(w[1], t[1], f)
        ang = a3 - math.radians(100 - 70 * f * (0.4 + 0.6 * spread)) + math.radians(lag)
        ln = (7 + 8 * f) * size * (0.45 + 0.55 * spread)
        tx, ty = bx + side * math.cos(ang) * ln * sq, by - math.sin(ang) * ln
        gid += 1
        pp.limb(bx, by, tx, ty, 1.9 * size, 0.6, mat, group=gid)
    # secondaries: 5 along the forearm, hanging
    for i in range(5):
        f = i / 4
        bx, by = lerp(e[0], w[0], f), lerp(e[1], w[1], f)
        ang = a2 - math.radians(105) + math.radians(lag * 0.6)
        ln = (6 + 2 * f) * size * (0.5 + 0.5 * spread)
        tx, ty = bx + side * math.cos(ang) * ln * sq, by - math.sin(ang) * ln
        gid += 1
        pp.limb(bx, by, tx, ty, 2.0 * size, 0.8, mat, group=gid)
    # coverts: the rounded leading mass over the bones
    gid += 1
    pp.limb(rx, ry, e[0], e[1], 2.6 * size, 2.4 * size, cov, group=gid)
    pp.limb(e[0], e[1], w[0], w[1], 2.4 * size, 2.0 * size, cov, group=gid)
    pp.limb(w[0], w[1], t[0], t[1], 1.8 * size, 0.8, cov, group=gid)
    return t


# ---------------------------------------------------------------------- wing anatomy
# Wings join the body at the SHOULDER BLADES, never the head. Measured on every outfit sheet
# (outfit_studio_r2 and assets/characters, 16x16): the chibi head fills rows 0-8 and the
# shoulders / upper back start at row 9 in all three views. The first round put the roots at
# ay - 11 = body row 4, the middle of the head: that is why the wings seemed to grow out of it.
# Each view has its own attachment points (body pixels, x from the left, y from the top):
WING_W, WING_H, WING_AX, WING_AY = 80, 60, 40, 47
WING_ATTACH = {
    "s": [(4, 9), (11, 9)],      # front: behind the shoulders, hidden by the torso
    "n": [(6, 9), (9, 9)],       # back: on the upper back, either side of the spine, visible
    "e_near": (4, 9),            # side (facing right): the back edge; the near wing overlaps it
    "e_far": (6, 8),             # the far wing: a pixel higher and inside, behind the body
}
# behind_body: the feathers / membranes are ALWAYS behind the body; only the arm, the bones and
# the joints may come in front (back and side views), and never over the head (LAYER RULES below)
WING_VIEWS = {"s": {"back": "main"}, "n": {"back": "n_back", "front": "n"}, "e": {"back": "side", "front": "side_front"}}


def body_xy(bx, by):
    """A body pixel's centre inside the effect frame (the frame's anchor = the feet)."""
    return (WING_AX - 8 + bx + 0.5, WING_AY - 15 + by + 0.5)


def wing_bones3(rx, ry, side, th, el, wr, size, sq=1.0):
    """Root (shoulder blade) -> elbow -> wrist -> tip; the humerus is the longest bone so the
    elbow stands well away from the head."""
    L1, L2, L3 = 10 * size, 10 * size, 9 * size
    a1, a2, a3 = math.radians(th), math.radians(th - el), math.radians(th - el + wr)
    e = (rx + side * math.cos(a1) * L1 * sq, ry - math.sin(a1) * L1)
    w = (e[0] + side * math.cos(a2) * L2 * sq, e[1] - math.sin(a2) * L2)
    t = (w[0] + side * math.cos(a3) * L3 * sq, w[1] - math.sin(a3) * L3)
    return e, w, t, (a1, a2, a3)


def angel_wing3(pp, rx, ry, side, pose, sq=1.0, mat="feather", cov="covert", g0=100, root_blob=False, parts="all"):
    """parts: "all", "feathers" (primaries, secondaries, tertials) or "arm" (coverts over the
    bones and the root joint): the back and side views split them between the two layers."""
    th, el, wr, spread, lag, size = pose
    e, w, t, (a1, a2, a3) = wing_bones3(rx, ry, side, th, el, wr, size, sq)
    gid = g0
    feathers = parts in ("all", "feathers")
    for i in range(7 if feathers else 0):                                         # primaries from the hand
        f = i / 6
        bx, by = lerp(w[0], t[0], f), lerp(w[1], t[1], f)
        ang = a3 - math.radians(100 - 70 * f * (0.4 + 0.6 * spread)) + math.radians(lag)
        ln = (7 + 8 * f) * size * (0.45 + 0.55 * spread)
        gid += 1
        pp.limb(bx, by, bx + side * math.cos(ang) * ln * sq, by - math.sin(ang) * ln, 1.9 * size, 0.6, mat, group=gid)
    for i in range(6 if feathers else 0):                      # secondaries along the forearm
        f = i / 5
        bx, by = lerp(e[0], w[0], f), lerp(e[1], w[1], f)
        ang = a2 - math.radians(105) + math.radians(lag * 0.6)
        ln = (6 + 2 * f) * size * (0.5 + 0.5 * spread)
        gid += 1
        pp.limb(bx, by, bx + side * math.cos(ang) * ln * sq, by - math.sin(ang) * ln, 2.0 * size, 0.8, mat, group=gid)
    for i in range(3 if feathers else 0):                      # tertials near the root, short
        f = 0.35 + i * 0.25
        bx, by = lerp(rx, e[0], f), lerp(ry, e[1], f)
        ang = a1 - math.radians(110)
        ln = (4 + i) * size * (0.5 + 0.5 * spread)
        gid += 1
        pp.limb(bx, by, bx + side * math.cos(ang) * ln * sq, by - math.sin(ang) * ln, 1.8 * size, 0.8, mat, group=gid)
    gid += 1                                                   # coverts: the leading edge over the bones
    if parts not in ("all", "arm"):
        return e, w, t
    pp.limb(rx, ry, e[0], e[1], 2.6 * size, 2.3 * size, cov, group=gid)
    pp.limb(e[0], e[1], w[0], w[1], 2.3 * size, 1.9 * size, cov, group=gid)
    pp.limb(w[0], w[1], t[0], t[1], 1.7 * size, 0.8, cov, group=gid)
    if root_blob:                                              # the joint on the back, seen from behind
        pp.ellipse(rx, ry, 2.2 * size, 1.8 * size, cov, group=gid)
    return e, w, t


# poses: (humerus th, elbow el, wrist wr, spread, feather lag, size)
FOLDED = (15, 165, 30, 0.0, 0, 0.7)        # folded: a hump behind each shoulder, forearm and primaries tucked behind the back
OPEN_LOW = (16, 4, 10, 1.0, 0, 1.0)        # wide, a gentle upward arc (end of a downstroke)
OPEN_HIGH = (36, -24, -14, 0.72, 0, 1.0)   # raised: the humerus out-and-up, the forearm higher


def mix(a, b, u, lag=0.0, size=None, feathers=None):
    """Joint angles move with u; the feathers' spread and the size follow `feathers` (a faster or
    slower curve), so a folding wing tucks its feathers first instead of hanging open."""
    p = tuple(lerp(x, y, u) for x, y in zip(a, b))
    fu = u if feathers is None else feathers
    return (p[0], p[1], p[2], lerp(a[3], b[3], fu), lag, (lerp(a[5], b[5], fu) if size is None else size))


HERALD_SEQ = []                                      # (pose, motes, dissolve t)
for i in range(9):                                   # enter: buds at the shoulder blades, unfold from the root out
    u = ease(i / 8)
    HERALD_SEQ.append((mix(FOLDED, OPEN_LOW, u, size=lerp(0.35, 1.0, min(1.0, i / 3)) * lerp(0.7, 1.0, u * u), feathers=u * u), i <= 1, None))
for i in range(12):                                  # loop: slow upstroke (wrist leads, feathers trail), fast downstroke
    ph = i / 12
    if ph < 0.6:
        HERALD_SEQ.append((mix(OPEN_LOW, OPEN_HIGH, ease(ph / 0.6), lag=-14), False, None))
    else:
        u = ease((ph - 0.6) / 0.4)
        HERALD_SEQ.append((mix(OPEN_HIGH, OPEN_LOW, u, lag=16 * math.sin(u * math.pi)), False, None))
for i in range(8):                                   # exit: fold back along the back, then scatter
    u = ease(min(1.0, i / 5))
    HERALD_SEQ.append((mix(OPEN_LOW, FOLDED, u, feathers=min(1.0, u * 1.8)), False, (i - 4) / 4 if i >= 5 else None))


def _wing_sheets(draw, glow, outline, motes_col, k, motes, gone, seed):
    """The four views of one frame: front (s), back (n), side far wing, side near wing."""
    W, H = WING_W, WING_H
    out = {}
    for view in ("main", "n_back", "n", "side", "side_front"):
        fr = Frame(W, H)
        if motes:
            cx, cy = body_xy(7.5, 9) if view in ("main", "n_back", "n") else body_xy(4, 9)
            converge(fr, cx, cy, (k + 1) / 2, 16, 14, motes_col, 400 + k)
        pp = Puppet(W, H, WING_MATS)
        draw(pp, view)
        pp.render(fr, outline=outline, glow=glow, glow_a=ALPHA[3])
        if gone is not None and gone > 0:
            dissolve(fr, gone, seed + k * 7 + len(view), drift=(0, -8), palette_fade="ice" if glow == "cyan" else "plum")
        out[view] = fr
    return out


# ---------------------------------------------------------------------- Asas do Arauto, final pass (5)
# Art pass 4 (approved direction: chibi proportion, ~54 px span, level humerus) plus the owner's
# final notes (2026-10-16): from behind, the two roots and the level arm read as one white band
# across the back; the side was stiff and shallow; the feathers thin at real scale; the
# shoulder blade > joint > feathers transition not organic. This pass:
# - three alternatives for the ROOT (how the wing joins the back), kept for review:
#     a  "tufos"  : two separate tear-shaped scapular tufts, tilted up-and-out, the spine visible
#                   between them; two small scapular feathers lead into the arm
#     b  "manto"  : three short scapular feathers per side fanning down-and-out over the shoulder
#                   (a V, never a line); the arm leaves from the top of the fan
#     c  "borda"  : the root at the body's edge, a small rounded shoulder; almost nothing over the back
#   the arm near the root is narrower and leaves slightly upwards, so no horizontal line forms;
# - volume: thicker secondaries and a row of greater coverts, with no wider span;
# - side: the near wing fuller (a little bigger, its upper surface showing), the far wing
#   smaller, darker, further up-and-in, and a frame behind the near one (organic motion);
# - feather drag: on opening the feathers trail behind the arm, on closing they lag then catch up.
AR_W, AR_H, AR_AX, AR_AY = 56, 46, 28, 38
AR_VARIANTS = {
    "a": {"name": "tufos de escápula", "attach_n": [(4, 10), (11, 10)], "near": (4, 10), "joint": [2.2, 3.0, -0.5]},
    "b": {"name": "manto de escapulares", "attach_n": [(4, 10), (11, 10)], "near": (4, 10), "joint": [3.0, 3.2, 1.6]},
    "c": {"name": "raiz na borda", "attach_n": [(2, 10), (13, 10)], "near": (3, 10), "joint": [1.9, 1.9, 0.0]},
}
AR_CHOSEN = "a"                                # the production candidate (see the review notes)

AR_MATS = dict(WING_MATS)
AR_MATS["feather"] = {"ramp": ["sky", "ice", "white", "white"], "line": "blue", "a": (255, 255, 255, 255)}
AR_MATS["primary"] = {"ramp": ["blue", "sky", "ice", "white"], "line": "navy", "a": (255, 255, 255, 255)}
AR_MATS["covert"] = {"ramp": ["ice", "white", "white", "white"], "line": "sky", "a": (255, 255, 255, 255)}
AR_MATS["scap"] = {"ramp": ["sky", "ice", "ice", "white"], "line": "blue", "a": (255, 255, 255, 255)}
# the far wing: one step darker than the near one (depth), not a dark crest
AR_MATS["far"] = {"ramp": ["blue", "sky", "ice", "ice"], "line": "navy", "a": (255, 255, 255, 255)}
AR_MATS["farp"] = {"ramp": ["navy", "blue", "sky", "ice"], "line": "navy", "a": (255, 255, 255, 255)}


def ar_xy(bx, by):
    return (AR_AX - 8 + bx + 0.5, AR_AY - 15 + by + 0.5)


def ar_root(pp, rx, ry, side, style, size, g, cmat="scap"):
    """The root on the back, by style (see AR_VARIANTS)."""
    if style == "a":                               # a tear-shaped tuft tilted up-and-out + two scapulars
        pp.limb(rx - side * 0.3, ry + 1.6, rx + side * 1.2, ry - 1.2, 1.7 * size, 1.1 * size, cmat, group=g)
        for i, (dx, dy, ln) in enumerate(((0.4, 0.6, 3.0), (1.4, 0.2, 2.6))):
            ang = math.radians(-75 + i * 22)
            x0, y0 = rx + side * dx, ry + dy
            pp.limb(x0, y0, x0 + side * math.cos(ang) * ln, y0 - math.sin(ang) * ln, 1.0 * size, 0.5, "feather", group=g + 1 + i)
    elif style == "b":                             # three scapulars fanning down-and-out: a V over the shoulder
        for i in range(3):
            ang = math.radians(-60 - i * 18)
            x0, y0 = rx + side * (0.6 + 0.4 * i), ry - 0.3 + 0.5 * i
            ln = (3.4 - 0.4 * i) * size
            pp.limb(x0, y0, x0 + side * math.cos(ang) * ln, y0 - math.sin(ang) * ln, 1.4 * size, 0.6, cmat if i == 0 else "feather", group=g + i)
    else:                                          # a small rounded shoulder at the body's edge
        pp.ellipse(rx + side * 0.4, ry, 1.6 * size, 1.4 * size, cmat, group=g)


def ar_wing(pp, rx, ry, side, pose, sq=1.0, mats=("feather", "primary", "covert"), g0=100, parts="all",
            ripple=0.0, drag=0.0, root=None, size_k=1.0):
    """A chibi angel wing. pose = (th, el, wr, spread, size, fold). ripple = a wave running along
    the feathers root to tip; drag = degrees the feathers trail behind the arm's motion."""
    th, el, wr, spread, size, fold = pose
    size *= size_k
    sq = sq * fold
    L1, L2, L3 = 5 * size, 5.5 * size, 4.5 * size
    a1 = math.radians(th)
    a2 = math.radians(th - el)
    a3 = math.radians(th - el + wr)
    e = (rx + side * math.cos(a1) * L1 * sq, ry - math.sin(a1) * L1)
    w = (e[0] + side * math.cos(a2) * L2 * sq, e[1] - math.sin(a2) * L2)
    t = (w[0] + side * math.cos(a3) * L3 * sq, w[1] - math.sin(a3) * L3)
    fmat, pmat, cmat = mats
    gid = g0
    if parts in ("all", "feathers"):
        for i in range(5):                         # five primaries: the tip trails most
            f = i / 4
            bx, by = lerp(w[0], t[0], 0.15 + 0.85 * f), lerp(w[1], t[1], 0.15 + 0.85 * f)
            lag = 9 * math.sin(ripple - 1.6 - f * 1.2) + drag * (0.6 + 0.6 * f)
            ang = a3 - math.radians(96 - 62 * f * (0.35 + 0.65 * spread) - lag)
            ln = (4.0 + 5.0 * f) * size * (0.45 + 0.55 * spread)
            gid += 1
            pp.limb(bx, by, bx + side * math.cos(ang) * ln * sq, by - math.sin(ang) * ln, 1.6 * size, 0.6, pmat, group=gid)
        for i in range(5):                         # five secondaries, fuller (volume, not span)
            f = i / 4
            bx, by = lerp(e[0], w[0], f), lerp(e[1], w[1], f)
            lag = 7 * math.sin(ripple - 0.8 - f * 0.8) + drag * 0.5
            ang = a2 - math.radians(100 - lag)
            ln = (4.2 + 1.2 * f) * size * (0.55 + 0.45 * spread)
            gid += 1
            pp.limb(bx, by, bx + side * math.cos(ang) * ln * sq, by - math.sin(ang) * ln, 2.0 * size, 0.85, fmat, group=gid)
        for i in range(2):                         # tertials by the root
            f = 0.35 + 0.4 * i
            bx, by = lerp(rx, e[0], f), lerp(ry, e[1], f)
            lag = 5 * math.sin(ripple - f * 0.6) + drag * 0.3
            ang = a1 - math.radians(106 - lag)
            ln = (3.0 + i) * size * (0.6 + 0.4 * spread)
            gid += 1
            pp.limb(bx, by, bx + side * math.cos(ang) * ln * sq, by - math.sin(ang) * ln, 1.6 * size, 0.85, fmat, group=gid)
    if parts in ("all", "arm"):
        gid += 1                                   # greater coverts: a soft second row under the leading edge
        for i in range(4):
            f = 0.1 + i * 0.27
            bx, by = lerp(e[0], w[0], f), lerp(e[1], w[1], f)
            ang = a2 - math.radians(95)
            ln = 2.4 * size
            pp.limb(bx, by, bx + side * math.cos(ang) * ln * sq, by - math.sin(ang) * ln, 1.3 * size, 0.7, "scap", group=gid + i)
        gid += 5                                   # the leading edge, narrow at the root (no band)
        pp.limb(rx, ry, e[0], e[1], 1.2 * size, 1.7 * size, cmat, group=gid)
        pp.limb(e[0], e[1], w[0], w[1], 1.7 * size, 1.35 * size, cmat, group=gid)
        pp.limb(w[0], w[1], t[0], t[1], 1.25 * size, 0.6, cmat, group=gid)
        if root:
            ar_root(pp, rx, ry, side, root, size, gid + 1)
    return e, w, t


# The chibi head fills the whole sprite width down to row 8, so a wing arm that rises straight
# from the shoulder blade passes behind the head and reads as growing from it: the humerus
# leaves the shoulder blade (nearly) level, out past the body edge, and only then does the
# wing rise. Poses: (th, el, wr, spread, size, fold).
AR_FOLD = (6, -30, -10, 0.0, 0.85, 0.28)
AR_REST = (6, -40, -10, 0.9, 1.0, 1.0)
AR_HIGH = (12, -54, -14, 0.8, 1.0, 1.0)
AS_FOLD = (-62, 18, 10, 0.3, 0.38, 0.8)
AS_REST = (6, -48, -10, 0.95, 1.0, 1.0)
AS_HIGH = (12, -64, -12, 0.85, 1.0, 1.0)


def ar_mix(a, b, u, fu=None):
    fu = u if fu is None else fu
    return (lerp(a[0], b[0], u), lerp(a[1], b[1], u), lerp(a[2], b[2], u), lerp(a[3], b[3], fu), lerp(a[4], b[4], fu), lerp(a[5], b[5], u))


def ar_cascade(a, b, u):
    """Unfold from the root out: shoulder first, elbow later, wrist later still, feathers last
    (with a small overshoot)."""
    us, ue, uw = ease(min(1, u * 1.6)), ease(min(1, max(0, u * 1.6 - 0.25))), ease(min(1, max(0, u * 1.6 - 0.5)))
    uf = min(1.0, max(0.0, u * 1.4 - 0.4))
    over = 1 + 0.12 * math.sin(uf * math.pi) if uf < 1 else 1.0
    return (lerp(a[0], b[0], us), lerp(a[1], b[1], ue), lerp(a[2], b[2], uw), min(1.05, lerp(a[3], b[3], uf) * over), lerp(a[4], b[4], ue),
            lerp(a[5], b[5], us))


def ar_fold(a, b, u):
    """Fold: the feathers tuck first, then the wrist and elbow, the shoulder settles last."""
    uf = ease(min(1, u * 1.8))
    uw, ue, us = ease(min(1, max(0, u * 1.6 - 0.1))), ease(min(1, max(0, u * 1.5 - 0.2))), ease(min(1, max(0, u * 1.4 - 0.4)))
    return (lerp(a[0], b[0], us), lerp(a[1], b[1], ue), lerp(a[2], b[2], uw), lerp(a[3], b[3], uf), lerp(a[4], b[4], uf),
            lerp(a[5], b[5], ue))


AR_SEQ = []                                    # (front pose, side pose, root lift, ripple, drag, motes, gone)
for i in range(10):                            # opening: root first; the feathers trail behind the arm
    u = i / 9
    AR_SEQ.append((ar_cascade(AR_FOLD, AR_REST, u), ar_cascade(AS_FOLD, AS_REST, u), 0, i * 0.6, 14 * math.sin(u * math.pi), i <= 1, None))
for i in range(16):                            # breathing: the shoulder lifts, a wave along the feathers
    ph = i / 16 * 2 * math.pi
    b = 0.5 - 0.5 * math.cos(ph)
    fp = (AR_REST[0] + 3 * b, AR_REST[1] - 2 * b, AR_REST[2], AR_REST[3] + 0.05 * b, 1.0, 1.0)
    sp = (AS_REST[0] + 3 * b, AS_REST[1] - 2 * b, AS_REST[2], AS_REST[3], 1.0, 1.0)
    AR_SEQ.append((fp, sp, round(b), ph, -3 * math.sin(ph), False, None))
for i in range(8):                             # a soft beat: up slowly, down quickly (the feathers bend up on the way down)
    if i < 5:
        u = ease(i / 4)
        AR_SEQ.append((ar_mix(AR_REST, AR_HIGH, u), ar_mix(AS_REST, AS_HIGH, u), 1, 2 * math.pi + i * 0.4, 6 * math.sin(u * math.pi), False, None))
    else:
        u = ease((i - 4) / 3)
        AR_SEQ.append((ar_mix(AR_HIGH, AR_REST, u), ar_mix(AS_HIGH, AS_REST, u), 0, 2 * math.pi + i * 0.9, -12 * math.sin(u * math.pi), False, None))
for i in range(9):                             # closing: the feathers lag then catch up, tuck, scatter
    u = min(1.0, i / 6)
    AR_SEQ.append((ar_fold(AR_REST, AR_FOLD, u), ar_fold(AS_REST, AS_FOLD, u), 0, 0.0, -10 * math.sin(u * math.pi), False, (i - 5) / 4 if i >= 6 else None))


def asas_do_arauto_variant(key, fid):
    """One root alternative of the Herald's Wings (or the production candidate)."""
    var = AR_VARIANTS[key]
    views = ("main", "n_back", "n", "side", "side_front")
    sheets = {v: [] for v in views}
    prev_side = AR_SEQ[0][1]
    for k, (fp, sp, lift, rip, drag, motes, gone) in enumerate(AR_SEQ):
        for view in views:
            fr = Frame(AR_W, AR_H)
            if motes:
                cx, cy = ar_xy(7.5, 9) if view in ("main", "n_back", "n") else ar_xy(4, 9)
                converge(fr, cx, cy, (k + 1) / 2, 14, 12, "white", 400 + k)
            pp = Puppet(AR_W, AR_H, AR_MATS)
            if view == "main":                      # front: behind the torso, roots hidden
                for sd, (bx, by) in zip((-1, 1), [(4, 10), (11, 10)]):
                    rx, ry = ar_xy(bx, by - lift)
                    ar_wing(pp, rx, ry, sd, fp, g0=100 + sd * 50, ripple=rip, drag=drag)
            elif view in ("n_back", "n"):           # back: feathers behind, arm + root (by style) in front
                for sd, (bx, by) in zip((-1, 1), var["attach_n"]):
                    rx, ry = ar_xy(bx, by - lift)
                    ar_wing(pp, rx, ry, sd, fp, g0=100 + sd * 50, parts="feathers" if view == "n_back" else "arm",
                            ripple=rip, drag=drag, root=key if view == "n" else None)
            elif view == "side":                    # the far wing (smaller, darker, higher, a frame late) + near feathers
                rx, ry = ar_xy(6, 9)
                far = (prev_side[0] + 10, prev_side[1], prev_side[2], prev_side[3], prev_side[4], prev_side[5])
                ar_wing(pp, rx + 1.5, ry - 1.5 - lift, -1, far, sq=0.85, mats=("far", "farp", "far"), g0=10, ripple=rip + 0.9, drag=drag * 0.8, size_k=0.8)
                rx, ry = ar_xy(*var["near"])
                ar_wing(pp, rx, ry - lift, -1, sp, sq=1.0, g0=60, parts="feathers", ripple=rip, drag=drag, size_k=1.06)
            else:                                   # the near wing's arm and root over the back edge
                rx, ry = ar_xy(*var["near"])
                ar_wing(pp, rx, ry - lift, -1, sp, sq=1.0, g0=60, parts="arm", ripple=rip, drag=drag, root=key, size_k=1.06)
            pp.render(fr, outline="navy", glow=None)
            if gone is not None and gone > 0:
                dissolve(fr, gone, 4500 + k * 7 + len(view), drift=(0, -8), palette_fade="ice")
            sheets[view].append(fr)
        prev_side = sp
    save_sheet(fid, sheets["main"])
    for v in views[1:]:
        save_sheet(fid + "_" + v, sheets[v])
    n = len(AR_SEQ)
    attach = {"s": [(4, 10), (11, 10)], "n": var["attach_n"], "e_near": var["near"], "e_far": (6, 9)}
    alt = "" if fid == "asas_do_arauto" else " — raiz %s: %s" % (key.upper(), var["name"])
    register(fid, name="Asas do Arauto" + alt, outfit="herald", kind="wings",
             w=AR_W, h=AR_H, anchor=[AR_AX, AR_AY], frames=n, frame_ms=95, layers=["main"],
             views=WING_VIEWS, attach=attach, joint=var["joint"], root_style=key,
             phases={"enter": [0, 9], "loop": [10, 33], "exit": [34, 42]}, facing="wings", refined_from="asas_do_arauto",
             note="Asas de luz em proporção chibi (envergadura de cerca de três corpos), presas às escápulas (raiz: %s). De costas a raiz liga as asas ao dorso sem formar faixa; de lado a asa próxima é mais cheia e a distante, menor, mais escura e um quadro atrasada, dá profundidade. Abrem a partir da raiz com as penas arrastando atrás do braço, respiram devagar, dão uma batida suave e se recolhem com as penas atrasando e depois alcançando." % var["name"])


def asas_do_arauto():
    asas_do_arauto_variant(AR_CHOSEN, "asas_do_arauto")
    for key in AR_VARIANTS:
        asas_do_arauto_variant(key, "asas_do_arauto_raiz_" + key)
    for key in SW_DESIGNS:
        asas_do_arauto_silhouette(key)


# ---------------------------------------------------------------------- Asas do Arauto, silhouette review
# Owner's notes on candidate A (2026-10-16): still too horizontal, reads as open ARMS, the joints
# look low on the torso. The cause is the sprite: the 16x16 body is a full block (the head fills
# the width on rows 0-8, the torso on rows 9-12), so all that shows of a wing seen from the front
# is what leaves the body's outline, and a wing leaving it on row 10 sits exactly where arms would.
# Two genuinely different designs, both for review, neither integrated:
#   p1  compact and anatomical: ~40 px, the wing rises from the upper back, a clear elbow, the
#       primaries pointing up-and-back; opens, flexes (elbows bend in and out), folds
#   p2  majestic angel: ~50 px, a raised wing shoulder (wrist) beside the head, a bend at every
#       joint, the primaries cascading diagonally down-and-out; folded, it lies along the back
# Both are drawn ONCE in the wing's own plane (u = out along the span, v = up) and projected for
# each facing with the wing swept back by `sweep` (a real 3/4 top-down projection): from the
# front the sweep lifts the tips (away from the camera), from the back it lowers them (towards
# it), and from the side the near wing comes towards the camera while the far one goes away
# (true foreshortening) instead of two flat copies.
SW_KY = 0.34                                    # screen pixels per pixel of depth (the 3/4 camera)
SW_DESIGNS = {
    # lengths in body pixels: humerus, forearm, hand, inner / outer primary, secondary
    "p1": {"name": "compactas e anatômicas", "L": (5.4, 5.0, 3.6, 5.0, 8.8, 6.0), "tilt": 26, "root_n": [(4, 9), (11, 9)], "root_s": [(4, 9), (11, 9)],
           "side_root": (3.5, 9.0), "joint": [2.2, 2.4, 0.0]},
    "p2": {"name": "angelicais majestosas", "L": (7.3, 7.3, 5.4, 7.3, 13.2, 8.2), "tilt": 40, "root_n": [(4, 9), (11, 9)], "root_s": [(4, 9), (11, 9)],
           "side_root": (3.5, 9.0), "joint": [2.2, 2.4, 0.0]},
}
# poses: (humerus, forearm, hand, inner primary, outer primary, secondaries: absolute angles in the
# wing plane, 0 = out, 90 = up), spread, size, sweep (degrees back)
SW_POSES = {
    "p1": {"fold": (40, 92, -96, -98, -92, -96, 0.15, 0.85, 62),
           "open": (22, 60, 84, 28, 84, -14, 1.0, 1.0, 26),
           "flex": (30, 90, 100, 60, 100, -40, 0.7, 0.95, 42),
           "high": (28, 70, 90, 36, 90, -8, 1.0, 1.0, 22)},
    "p2": {"fold": (40, 90, -94, -96, -90, -96, 0.2, 0.9, 64),
           "open": (26, 74, -36, -80, -46, -100, 1.0, 1.0, 38),
           "flex": (34, 84, -60, -92, -66, -102, 0.8, 0.98, 46),
           "high": (32, 80, -18, -70, -32, -96, 1.0, 1.0, 34)},
}


def sw_dir(a):
    a = math.radians(a)
    return math.cos(a), math.sin(a)


def sw_proj(view, rx, ry, side, sweep, u, v, tilt=0.0):
    """A wing-plane point (u out, v up) to the screen, for one facing. The wing is swept back
    by `sweep` and leans back by `tilt` the further it reaches up or down from the root."""
    s, tl = math.radians(sweep), math.radians(tilt)
    L, B = u * math.cos(s), u * math.sin(s) + abs(v) * math.sin(tl)
    v = v * math.cos(tl)
    if view == "s":                              # facing the camera: back = away = up the screen
        return rx + side * L, ry - v - B * SW_KY
    if view == "n":                              # back to the camera: back = towards it = down
        return rx + side * L, ry - v + B * SW_KY
    if view == "near":                           # facing east: back = left, the near span towards the camera
        return rx - B, ry - v + L * SW_KY
    return rx - B, ry - v - L * SW_KY            # "far": the far span away from the camera


def sw_wing(pp, view, rx, ry, side, P, Ls, mats=("feather", "primary", "covert"), g0=100, parts="all",
            ripple=0.0, drag=0.0, root=None, size_k=1.0, tilt=0.0):
    hum, fore, hand, p_in, p_out, sec, spread, size, sweep = P
    size *= size_k
    L1, L2, L3, lpi, lpo, lsec = (l * size for l in Ls)
    d1, d2, d3 = sw_dir(hum), sw_dir(fore), sw_dir(hand)
    e = (d1[0] * L1, d1[1] * L1)
    w = (e[0] + d2[0] * L2, e[1] + d2[1] * L2)
    t = (w[0] + d3[0] * L3, w[1] + d3[1] * L3)
    S = lambda q: sw_proj(view, rx, ry, side, sweep, q[0], q[1], tilt)
    fmat, pmat, cmat = mats
    gid = g0

    def feather(base, ang, ln, r0, r1, mat, g):
        d = sw_dir(ang)
        x0, y0 = S(base)
        x1, y1 = S((base[0] + d[0] * ln, base[1] + d[1] * ln))
        pp.limb(x0, y0, x1, y1, r0, r1, mat, group=g)

    if parts in ("all", "feathers"):
        fs = 0.45 + 0.55 * spread
        for i in range(5):                         # primaries from the hand, the outermost longest
            f = i / 4
            base = (lerp(w[0], t[0], 0.15 + 0.85 * f), lerp(w[1], t[1], 0.15 + 0.85 * f))
            lag = 8 * math.sin(ripple - 1.6 - f * 1.2) + drag * (0.6 + 0.6 * f)
            gid += 1
            feather(base, lerp(p_in, p_out, f) + lag, lerp(lpi, lpo, f) * fs, 1.6 * size, 0.6, pmat, gid)
        for i in range(5):                         # secondaries along the forearm
            f = i / 4
            base = (lerp(e[0], w[0], f), lerp(e[1], w[1], f))
            lag = 6 * math.sin(ripple - 0.8 - f * 0.8) + drag * 0.5
            gid += 1
            feather(base, sec + 10 * f + lag, lsec * (0.85 + 0.3 * f) * (0.55 + 0.45 * spread), 2.0 * size, 0.85, fmat, gid)
        for i in range(2):                         # tertials along the humerus
            f = 0.4 + 0.35 * i
            base = (e[0] * f, e[1] * f)
            gid += 1
            feather(base, sec - 12 + 4 * math.sin(ripple - f) + drag * 0.3, lsec * (0.55 + 0.15 * i) * (0.6 + 0.4 * spread), 1.6 * size, 0.85, fmat, gid)
    if parts in ("all", "arm"):
        gid += 1                                   # greater coverts over the base of the secondaries
        for i in range(4):
            f = 0.1 + i * 0.27
            base = (lerp(e[0], w[0], f), lerp(e[1], w[1], f))
            feather(base, sec + 8 * f, 2.3 * size, 1.3 * size, 0.7, "scap", gid + i)
        gid += 5
        r, E, W_, T = S((0, 0)), S(e), S(w), S(t)
        pp.limb(r[0], r[1], E[0], E[1], 1.1 * size, 1.5 * size, cmat, group=gid)     # narrow at the root
        pp.limb(E[0], E[1], W_[0], W_[1], 1.5 * size, 1.3 * size, cmat, group=gid)
        pp.limb(W_[0], W_[1], T[0], T[1], 1.2 * size, 0.6, cmat, group=gid)
        pp.ellipse(E[0], E[1], 1.35 * size, 1.25 * size, cmat, group=gid + 1)         # the elbow, readable
        pp.ellipse(W_[0], W_[1], 1.2 * size, 1.2 * size, cmat, group=gid + 2)         # the wrist (wing shoulder)
        if root:
            ar_root(pp, rx, ry, side, root, size, gid + 3)


def sw_cascade(a, b, u):
    """Unfold from the root: shoulder and sweep first, elbow, wrist, the feathers last (overshoot)."""
    us, ue, uw = ease(min(1, u * 1.6)), ease(min(1, max(0, u * 1.6 - 0.25))), ease(min(1, max(0, u * 1.6 - 0.5)))
    uf = min(1.0, max(0.0, u * 1.4 - 0.4))
    over = 1 + 0.1 * math.sin(uf * math.pi) if uf < 1 else 1.0
    return (lerp(a[0], b[0], us), lerp(a[1], b[1], ue), lerp(a[2], b[2], uw), lerp(a[3], b[3], uf), lerp(a[4], b[4], uf),
            lerp(a[5], b[5], uw), min(1.05, lerp(a[6], b[6], uf) * over), lerp(a[7], b[7], ue), lerp(a[8], b[8], us))


def sw_fold(a, b, u):
    """Fold: the feathers tuck first, then wrist and elbow, the shoulder and sweep settle last."""
    uf = ease(min(1, u * 1.8))
    uw, ue, us = ease(min(1, max(0, u * 1.6 - 0.1))), ease(min(1, max(0, u * 1.5 - 0.2))), ease(min(1, max(0, u * 1.4 - 0.4)))
    return (lerp(a[0], b[0], us), lerp(a[1], b[1], ue), lerp(a[2], b[2], uw), lerp(a[3], b[3], uf), lerp(a[4], b[4], uf),
            lerp(a[5], b[5], uf), lerp(a[6], b[6], uf), lerp(a[7], b[7], ue), lerp(a[8], b[8], us))


def sw_mix(a, b, u):
    return tuple(lerp(x, y, u) for x, y in zip(a, b))


def sw_seq(key):
    """(pose, root lift, ripple, drag, motes, gone): open 10, breathe 16, flex / beat 8, close 9."""
    Q = SW_POSES[key]
    seq = []
    for i in range(10):
        u = i / 9
        seq.append((sw_cascade(Q["fold"], Q["open"], u), 0, i * 0.6, 12 * math.sin(u * math.pi), i <= 1, None))
    for i in range(16):
        ph = i / 16 * 2 * math.pi
        b = 0.5 - 0.5 * math.cos(ph)
        o = Q["open"]
        seq.append(((o[0] + 3 * b, o[1] + 2 * b, o[2] + 2 * b, o[3], o[4], o[5], o[6], o[7], o[8] - 3 * b), round(b), ph, -3 * math.sin(ph), False, None))
    for i in range(8):
        # p1 flexes (the elbows bend in, the wing half-closes, then opens again); p2 beats once,
        # slowly up and quickly down, the feathers bending against the motion
        tgt = Q["flex"] if key == "p1" else Q["high"]
        if i < 5:
            u = ease(i / 4)
            seq.append((sw_mix(Q["open"], tgt, u), 1 if key == "p2" else 0, 2 * math.pi + i * 0.4, 6 * math.sin(u * math.pi), False, None))
        else:
            u = ease((i - 4) / 3)
            seq.append((sw_mix(tgt, Q["open"], u), 0, 2 * math.pi + i * 0.9, -10 * math.sin(u * math.pi), False, None))
    for i in range(9):
        u = min(1.0, i / 6)
        seq.append((sw_fold(Q["open"], Q["fold"], u), 0, 0.0, -10 * math.sin(u * math.pi), False, (i - 5) / 4 if i >= 6 else None))
    return seq


def asas_do_arauto_silhouette(key):
    """One silhouette proposal (lab only, for review): the same wing in every facing."""
    D = SW_DESIGNS[key]
    fid = "asas_do_arauto_" + key
    views = ("main", "n_back", "n", "side", "side_front")
    sheets = {v: [] for v in views}
    seq = sw_seq(key)
    for k, (P, lift, rip, drag, motes, gone) in enumerate(seq):
        for view in views:
            fr = Frame(AR_W, AR_H)
            if motes:
                cx, cy = ar_xy(7.5, 8) if view in ("main", "n_back", "n") else ar_xy(4, 8)
                converge(fr, cx, cy, (k + 1) / 2, 14, 12, "white", 400 + k)
            pp = Puppet(AR_W, AR_H, AR_MATS)
            if view == "main":                      # front: all behind the body
                for sd, (bx, by) in zip((-1, 1), D["root_s"]):
                    rx, ry = ar_xy(bx - 0.5, by - lift)
                    sw_wing(pp, "s", rx, ry, sd, P, D["L"], g0=100 + sd * 50, ripple=rip, drag=drag, tilt=D["tilt"])
            elif view in ("n_back", "n"):           # back: feathers behind, arm + scapular tuft in front
                for sd, (bx, by) in zip((-1, 1), D["root_n"]):
                    rx, ry = ar_xy(bx - 0.5, by - lift)
                    sw_wing(pp, "n", rx, ry, sd, P, D["L"], g0=100 + sd * 50, parts="feathers" if view == "n_back" else "arm",
                            ripple=rip, drag=drag, root="a" if view == "n" else None, tilt=D["tilt"])
            elif view == "side":                    # the far wing (going away) + the near wing's feathers
                bx, by = D["side_root"]
                rx, ry = ar_xy(bx - 0.5, by - lift)
                sw_wing(pp, "far", rx + 0.5, ry - 1.2, -1, P, D["L"], mats=("far", "farp", "far"), g0=10, ripple=rip + 0.5, drag=drag, size_k=0.94, tilt=D["tilt"])
                sw_wing(pp, "near", rx, ry + 0.6, -1, P, D["L"], g0=60, parts="feathers", ripple=rip, drag=drag, tilt=D["tilt"])
            else:                                   # the near wing's arm and root over the back edge
                bx, by = D["side_root"]
                rx, ry = ar_xy(bx - 0.5, by - lift)
                sw_wing(pp, "near", rx, ry + 0.6, -1, P, D["L"], g0=60, parts="arm", ripple=rip, drag=drag, root="a", tilt=D["tilt"])
            pp.render(fr, outline="navy", glow=None)
            if gone is not None and gone > 0:
                dissolve(fr, gone, 4600 + k * 7 + len(view), drift=(0, -8), palette_fade="ice")
            sheets[view].append(fr)
    save_sheet(fid, sheets["main"])
    for v in views[1:]:
        save_sheet(fid + "_" + v, sheets[v])
    n = len(seq)
    sr = D["side_root"]
    attach = {"s": D["root_s"], "n": D["root_n"], "e_near": (int(sr[0]), int(sr[1] + 0.6)), "e_far": (int(sr[0]), int(sr[1] - 1.2))}
    register(fid, name="Asas do Arauto — proposta %s: %s" % (key[1], D["name"]), outfit="herald", kind="wings",
             w=AR_W, h=AR_H, anchor=[AR_AX, AR_AY], frames=n, frame_ms=95, layers=["main"],
             views=WING_VIEWS, attach=attach, joint=D["joint"], root_style="a", silhouette=key,
             phases={"enter": [0, 9], "loop": [10, 33], "exit": [34, 42]}, facing="wings", refined_from="asas_do_arauto",
             note="Proposta de silhueta %s (%s): a asa é desenhada no próprio plano e projetada em cada direção, varrida para trás; sai do alto das costas, abaixo da nuca, e sobe antes de abrir." % (key[1], D["name"]))


# ---------------------------------------------------------------------- battle pass wings (D-094)
# The beta battle pass ends with a choice of two wings. Angel = the Herald's p2 silhouette
# ("angelicais majestosas"). Demon = the same skeleton, projection, timing and layer views, but
# a membrane wing: humerus and forearm, three long fingers fanning from the wrist, the membrane
# scalloped between the finger tips and running back to the lower back, a pale claw at the wrist.
# Production copies (assets/cosmetics/pass_wings_*) are made by tools/art/pass_wings_art.py.
DW_L = (7.0, 7.2, 12.5, 12.0, 9.5, 5.0)          # humerus, forearm, upper / middle / lower finger, membrane down the back
DW_POSES = {
    # (humerus, forearm, upper, middle, lower finger angles; unused; spread, size, sweep)
    "fold": (44, 96, -86, -96, -106, 0, 0.15, 0.9, 64),
    "open": (26, 74, 6, -34, -72, 0, 1.0, 1.0, 38),
    "high": (32, 82, 24, -14, -56, 0, 1.0, 1.0, 34),
}
DW_MATS = dict(AR_MATS)
DW_MATS["dmem"] = {"ramp": ["crimson", "rose", "rose", "pink"], "line": "black", "a": (255, 255, 255, 255)}
DW_MATS["dbone"] = {"ramp": ["plum", "umber", "brown", "tan"], "line": "black", "a": (255, 255, 255, 255)}
DW_MATS["dclaw"] = {"ramp": ["mauve", "steel", "ice", "white"], "line": "night", "a": (255, 255, 255, 255)}
DW_MATS["dmemf"] = {"ramp": ["plum", "crimson", "crimson", "rose"], "line": "black", "a": (255, 255, 255, 255)}
DW_MATS["dbonef"] = {"ramp": ["night", "plum", "plum", "umber"], "line": "black", "a": (255, 255, 255, 255)}


def dw_wing(pp, view, rx, ry, side, P, Ls, far=False, g0=100, parts="all", ripple=0.0, drag=0.0, size_k=1.0, tilt=0.0):
    hum, fore, f_up, f_mid, f_low, _unused, spread, size, sweep = P
    size *= size_k
    L1, L2, l1, l2, l3, lb = (l * size for l in Ls)
    d1, d2 = sw_dir(hum), sw_dir(fore)
    e = (d1[0] * L1, d1[1] * L1)
    w = (e[0] + d2[0] * L2, e[1] + d2[1] * L2)
    fs = 0.45 + 0.55 * spread
    tips = []
    for i, (a, ln) in enumerate(((f_up, l1), (f_mid, l2), (f_low, l3))):
        a += 5 * math.sin(ripple - 1.2 - i * 0.9) + drag * (0.5 + 0.3 * i)
        d = sw_dir(a)
        tips.append((w[0] + d[0] * ln * fs, w[1] + d[1] * ln * fs))
    back = (0.8 * size, -lb)                          # the membrane ends low on the back
    S = lambda q: sw_proj(view, rx, ry, side, sweep, q[0], q[1], tilt)
    mem, bone = ("dmemf", "dbonef") if far else ("dmem", "dbone")
    if parts in ("all", "feathers"):
        chain = tips + [back]
        pts = [(0, 0), e, w, tips[0]]
        for j, (p0, p1) in enumerate(zip(chain, chain[1:])):
            mx, my = (p0[0] + p1[0]) / 2, (p0[1] + p1[1]) / 2
            k = 0.3 + 0.1 * math.sin(ripple + j * 1.7)        # the scallop billows between the fingers
            pts.append((mx + (w[0] - mx) * k, my + (w[1] - my) * k))
            pts.append(p1)
        pp.poly([S(q) for q in pts], mem, lv=1, group=g0 + 1)
    if parts not in ("all", "arm"):
        return
    W_ = S(w)
    for tx, ty in (S(t) for t in tips):
        pp.limb(W_[0], W_[1], tx, ty, 0.7 * size, 0.4, bone, group=g0 + 2, flat=1)
    r, E = S((0, 0)), S(e)
    pp.limb(r[0], r[1], E[0], E[1], 0.9 * size, 1.1 * size, bone, group=g0 + 3, flat=1)
    pp.limb(E[0], E[1], W_[0], W_[1], 1.1 * size, 0.9 * size, bone, group=g0 + 3, flat=1)
    claw = S((w[0] + d2[0] * 2.6 * size, w[1] + d2[1] * 2.6 * size + 0.6))
    pp.limb(W_[0], W_[1], claw[0], claw[1], 0.9 * size, 0.4, "dclaw", group=g0 + 4)
    pp.ellipse(W_[0], W_[1], 1.1 * size, 1.1 * size, bone, group=g0 + 4, flat=3)
    pp.ellipse(r[0], r[1], 1.4 * size, 1.2 * size, bone, group=g0 + 5, flat=2)     # the root on the shoulder blade


def dw_seq():
    """Open 10, breathe 16, one slow beat 8, close 9 (the same timing as the angel wings)."""
    Q = DW_POSES
    seq = []
    for i in range(10):
        u = i / 9
        seq.append((sw_cascade(Q["fold"], Q["open"], u), 0, i * 0.6, 10 * math.sin(u * math.pi), i <= 1, None))
    for i in range(16):
        ph = i / 16 * 2 * math.pi
        b = 0.5 - 0.5 * math.cos(ph)
        o = Q["open"]
        seq.append(((o[0] + 3 * b, o[1] + 2 * b, o[2] + 3 * b, o[3] + 2 * b, o[4] + 1 * b, 0, o[6], o[7], o[8] - 3 * b), round(b), ph, -3 * math.sin(ph), False, None))
    for i in range(8):
        if i < 5:
            u = ease(i / 4)
            seq.append((sw_mix(Q["open"], Q["high"], u), 1, 2 * math.pi + i * 0.4, 6 * math.sin(u * math.pi), False, None))
        else:
            u = ease((i - 4) / 3)
            seq.append((sw_mix(Q["high"], Q["open"], u), 0, 2 * math.pi + i * 0.9, -10 * math.sin(u * math.pi), False, None))
    for i in range(9):
        u = min(1.0, i / 6)
        seq.append((sw_fold(Q["open"], Q["fold"], u), 0, 0.0, -10 * math.sin(u * math.pi), False, (i - 5) / 4 if i >= 6 else None))
    return seq


def asas_demoniacas():
    """Demon wings for the battle pass (lab preview; production copy by pass_wings_art.py)."""
    D = SW_DESIGNS["p2"]
    fid = "asas_demoniacas"
    views = ("main", "n_back", "n", "side", "side_front")
    sheets = {v: [] for v in views}
    seq = dw_seq()
    tilt = 30
    for k, (P, lift, rip, drag, motes, gone) in enumerate(seq):
        for view in views:
            fr = Frame(AR_W, AR_H)
            if motes:
                cx, cy = ar_xy(7.5, 8) if view in ("main", "n_back", "n") else ar_xy(4, 8)
                converge(fr, cx, cy, (k + 1) / 2, 14, 12, "crimson", 700 + k)
            pp = Puppet(AR_W, AR_H, DW_MATS)
            if view == "main":
                for sd, (bx, by) in zip((-1, 1), D["root_s"]):
                    rx, ry = ar_xy(bx - 0.5, by - lift)
                    dw_wing(pp, "s", rx, ry, sd, P, DW_L, g0=100 + sd * 50, ripple=rip, drag=drag, tilt=tilt)
            elif view in ("n_back", "n"):
                for sd, (bx, by) in zip((-1, 1), D["root_n"]):
                    rx, ry = ar_xy(bx - 0.5, by - lift)
                    dw_wing(pp, "n", rx, ry, sd, P, DW_L, g0=100 + sd * 50, parts="feathers" if view == "n_back" else "arm",
                            ripple=rip, drag=drag, tilt=tilt)
            elif view == "side":
                bx, by = D["side_root"]
                rx, ry = ar_xy(bx - 0.5, by - lift)
                dw_wing(pp, "far", rx + 0.5, ry - 1.2, -1, P, DW_L, far=True, g0=10, ripple=rip + 0.5, drag=drag, size_k=0.94, tilt=tilt)
                dw_wing(pp, "near", rx, ry + 0.6, -1, P, DW_L, g0=60, parts="feathers", ripple=rip, drag=drag, tilt=tilt)
            else:
                bx, by = D["side_root"]
                rx, ry = ar_xy(bx - 0.5, by - lift)
                dw_wing(pp, "near", rx, ry + 0.6, -1, P, DW_L, g0=60, parts="arm", ripple=rip, drag=drag, tilt=tilt)
            pp.render(fr, outline="black", glow=None)
            if gone is not None and gone > 0:
                dissolve(fr, gone, 4800 + k * 7 + len(view), drift=(0, -8), palette_fade="crimson")
            sheets[view].append(fr)
    save_sheet(fid, sheets["main"])
    for v in views[1:]:
        save_sheet(fid + "_" + v, sheets[v])
    sr = D["side_root"]
    attach = {"s": D["root_s"], "n": D["root_n"], "e_near": (int(sr[0]), int(sr[1] + 0.6)), "e_far": (int(sr[0]), int(sr[1] - 1.2))}
    register(fid, name="Asas Demoníacas", outfit="herald", kind="wings",
             w=AR_W, h=AR_H, anchor=[AR_AX, AR_AY], frames=len(seq), frame_ms=95, layers=["main"],
             views=WING_VIEWS, attach=attach, joint=D["joint"], root_style="a", silhouette="demon",
             phases={"enter": [0, 9], "loop": [10, 33], "exit": [34, 42]}, facing="wings", refined_from="asas_do_arauto_p2",
             note="Asas de membrana para o passe de batalha: o mesmo esqueleto e a mesma projeção das asas de anjo (p2), com úmero e antebraço, três dedos longos abrindo do pulso, a membrana em festões entre as pontas e descendo até a lombar, e uma garra clara no pulso.")


# Season 1 (D-118): the Ashen Wings, the premium track's last reward. The demon wings' skeleton
# and timing, cooled lava instead of flesh: charcoal membrane that glows orange toward the edges,
# soot-black bones, a molten claw, and embers rising off the wings while they are open.
CZ_MATS = dict(DW_MATS)
CZ_MATS["dmem"] = {"ramp": ["night", "charcoal", "orange", "yellow"], "line": "black", "a": (255, 255, 255, 255)}
CZ_MATS["dbone"] = {"ramp": ["black", "charcoal", "stone", "slate"], "line": "black", "a": (255, 255, 255, 255)}
CZ_MATS["dclaw"] = {"ramp": ["crimson", "orange", "yellow", "white"], "line": "night", "a": (255, 255, 255, 255)}
CZ_MATS["dmemf"] = {"ramp": ["black", "night", "crimson", "orange"], "line": "black", "a": (255, 255, 255, 255)}
CZ_MATS["dbonef"] = {"ramp": ["black", "night", "charcoal", "stone"], "line": "black", "a": (255, 255, 255, 255)}


def lava_rim(fr, k):
    """Cooled lava: the membrane's lower, scalloped edge glows crimson (lava dripping), and a few
    scattered membrane pixels are live embers (orange, a yellow core now and then), shifting."""
    char, black = DB["charcoal"], DB["black"]
    hot = []
    for (x, y), (col, a) in list(fr.px.items()):
        if col != char:
            continue
        below = fr.px.get((x, y + 1))
        edge = below is not None and below[0] == black and fr.px.get((x, y + 2)) is None   # the scalloped lower edge
        if edge:
            hot.append((x, y, "crimson"))
        elif (x * 7 + y * 13 + k * 3) % 23 == 0:
            hot.append((x, y, "yellow" if (x + y + k) % 3 == 0 else "orange"))
    for x, y, c in hot:
        fr.put(x, y, c)


def asas_de_cinza():
    """Ashen Wings (season 1 premium pass): production copy by pass_wings_art.py."""
    D = SW_DESIGNS["p2"]
    fid = "asas_de_cinza"
    views = ("main", "n_back", "n", "side", "side_front")
    sheets = {v: [] for v in views}
    seq = dw_seq()
    tilt = 30
    for k, (P, lift, rip, drag, motes, gone) in enumerate(seq):
        open_ = 10 <= k <= 33                                     # the loop: wings spread
        for view in views:
            fr = Frame(AR_W, AR_H)
            if motes:
                cx, cy = ar_xy(7.5, 8) if view in ("main", "n_back", "n") else ar_xy(4, 8)
                converge(fr, cx, cy, (k + 1) / 2, 14, 12, "orange", 900 + k)
            if open_ and view in ("main", "n_back", "side"):        # embers drift up behind the body
                cx, cy = ar_xy(7.5, 6) if view != "side" else ar_xy(4, 6)
                embers_up(fr, cx, cy, k, 5, 18 if view != "side" else 10, 22, cols=("orange", "yellow"), seed=3100 + len(view))
            pp = Puppet(AR_W, AR_H, CZ_MATS)
            if view == "main":
                for sd, (bx, by) in zip((-1, 1), D["root_s"]):
                    rx, ry = ar_xy(bx - 0.5, by - lift)
                    dw_wing(pp, "s", rx, ry, sd, P, DW_L, g0=100 + sd * 50, ripple=rip, drag=drag, tilt=tilt)
            elif view in ("n_back", "n"):
                for sd, (bx, by) in zip((-1, 1), D["root_n"]):
                    rx, ry = ar_xy(bx - 0.5, by - lift)
                    dw_wing(pp, "n", rx, ry, sd, P, DW_L, g0=100 + sd * 50, parts="feathers" if view == "n_back" else "arm",
                            ripple=rip, drag=drag, tilt=tilt)
            elif view == "side":
                bx, by = D["side_root"]
                rx, ry = ar_xy(bx - 0.5, by - lift)
                dw_wing(pp, "far", rx + 0.5, ry - 1.2, -1, P, DW_L, far=True, g0=10, ripple=rip + 0.5, drag=drag, size_k=0.94, tilt=tilt)
                dw_wing(pp, "near", rx, ry + 0.6, -1, P, DW_L, g0=60, parts="feathers", ripple=rip, drag=drag, tilt=tilt)
            else:
                bx, by = D["side_root"]
                rx, ry = ar_xy(bx - 0.5, by - lift)
                dw_wing(pp, "near", rx, ry + 0.6, -1, P, DW_L, g0=60, parts="arm", ripple=rip, drag=drag, tilt=tilt)
            pp.render(fr, outline="black", glow=None)
            lava_rim(fr, k)
            if gone is not None and gone > 0:
                dissolve(fr, gone, 5200 + k * 7 + len(view), drift=(0, -10), palette_fade="orange")
            sheets[view].append(fr)
    save_sheet(fid, sheets["main"])
    for v in views[1:]:
        save_sheet(fid + "_" + v, sheets[v])
    sr = D["side_root"]
    attach = {"s": D["root_s"], "n": D["root_n"], "e_near": (int(sr[0]), int(sr[1] + 0.6)), "e_far": (int(sr[0]), int(sr[1] - 1.2))}
    register(fid, name="Asas de Cinza", outfit="herald", kind="wings",
             w=AR_W, h=AR_H, anchor=[AR_AX, AR_AY], frames=len(seq), frame_ms=95, layers=["main"],
             views=WING_VIEWS, attach=attach, joint=D["joint"], root_style="a", silhouette="demon",
             phases={"enter": [0, 9], "loop": [10, 33], "exit": [34, 42]}, facing="wings", refined_from="asas_demoniacas",
             note="Asas da temporada 1 (passe premium): o esqueleto das asas demoníacas em lava resfriada, membrana carvão que brilha laranja nas bordas, ossos de fuligem, garra derretida e brasas subindo com as asas abertas.")


def bat_wing3(pp, rx, ry, side, th, el, spread, ripple, size=1.0, sq=1.0, mem="membrane", bone="bone", g0=0, root_blob=False, parts="all"):
    """A torn shadow wing joined at the shoulder blade: humerus, forearm, three long fingers
    and a thumb claw; the membrane runs from the fingers back to the body ALONG THE BACK (from
    the root down to the lower back), scalloped and billowing between the finger tips."""
    e, w, t, (a1, a2, a3) = wing_bones3(rx, ry, side, th, el, 0, size, sq)
    tips = []
    for i in range(3):
        f = i / 2
        ang = a2 + math.radians(20 - (40 + 70 * spread) * f)
        ln = (17 - 4 * f) * size * (0.5 + 0.5 * spread)
        tips.append((w[0] + side * math.cos(ang) * ln * sq, w[1] - math.sin(ang) * ln))
    back = (rx - side * 0.5, ry + 4.5 * size)                   # the lower back: where the membrane ends
    pts = [(rx, ry), e, w, tips[0]]
    chain_pts = tips + [back]
    for (p0, p1), j in zip(zip(chain_pts, chain_pts[1:]), range(4)):
        mx, my = (p0[0] + p1[0]) / 2, (p0[1] + p1[1]) / 2
        k = 0.32 + 0.12 * math.sin(ripple + j * 1.7)
        pts.append((mx + (w[0] - mx) * k, my + (w[1] - my) * k))
        pts.append(p1)
    if parts in ("all", "feathers"):                         # the membrane (behind the body in every view)
        pp.poly(pts, mem, lv=1, group=g0 + 1)
    if parts not in ("all", "arm"):
        return
    # bones in one even tone (both wings alike: the light must not make them asymmetric),
    # a rose glint on each wrist and thumb claw
    for (tx, ty) in tips:
        pp.limb(w[0], w[1], tx, ty, 1.1 * size, 0.5, bone, group=g0 + 2, flat=1)
    pp.limb(rx, ry, e[0], e[1], 2.2 * size, 1.8 * size, bone, group=g0 + 3, flat=1)
    pp.limb(e[0], e[1], w[0], w[1], 1.8 * size, 1.4 * size, bone, group=g0 + 3, flat=1)
    thumb = (w[0] + side * math.cos(a2 + 0.9) * 3 * size * sq, w[1] - math.sin(a2 + 0.9) * 3 * size)
    pp.chain([w, thumb], 1.2 * size, 0.5, bone, group=g0 + 4)
    pp.ellipse(w[0], w[1], 1.0 * size, 1.0 * size, bone, group=g0 + 4, flat=3)
    if root_blob:
        pp.ellipse(rx, ry, 2.0 * size, 1.7 * size, bone, group=g0 + 5, flat=2)


# (kind, t, (th, el, spread, ripple, size))
B_FOLD, B_MID, B_UP, B_DOWN = (15, 165, 0.0), (14, 2, 1.0), (30, -12, 1.0), (-2, 22, 1.0)
ABYSS_PLAN = []
for i in range(4):
    ABYSS_PLAN.append(("smoke", (i + 1) / 4, None))
for i in range(8):                                   # emerge folded on the back, unfold joint by joint
    u = ease(i / 7)
    fu = u * u                                       # the membrane opens last
    ABYSS_PLAN.append(("wing", None, (lerp(B_FOLD[0], B_MID[0], u), lerp(B_FOLD[1], B_MID[1], u), lerp(B_FOLD[2], B_MID[2], fu), i, lerp(0.4, 1.0, min(1, i / 3)) * lerp(0.7, 1.0, fu))))
for i in range(3):                                   # anticipation: rise and gather
    u = ease((i + 1) / 3)
    ABYSS_PLAN.append(("wing", None, tuple(lerp(a, b, u) for a, b in zip(B_MID, B_UP)) + (10 + i, 1.0)))
for i in range(3):                                   # the great downbeat
    u = ease((i + 1) / 3)
    ABYSS_PLAN.append(("beat", None, tuple(lerp(a, b, u) for a, b in zip(B_UP, B_DOWN)) + (13 + i, 1.0)))
for i in range(4):                                   # hold: a slow flutter
    u = 0.5 + 0.5 * math.sin(i / 3 * math.pi)
    ABYSS_PLAN.append(("wing", None, tuple(lerp(a, b, u) for a, b in zip(B_DOWN, B_MID)) + (17 + i, 1.0)))
for i in range(5):                                   # fold back along the back
    u = ease((i + 1) / 5)
    fu = min(1.0, u * 1.8)                           # and closes first
    ABYSS_PLAN.append(("wing", None, (lerp(B_MID[0], B_FOLD[0], u), lerp(B_MID[1], B_FOLD[1], u), lerp(B_MID[2], B_FOLD[2], fu), 21 + i, lerp(1.0, 0.7, fu))))
for i in range(6):
    ABYSS_PLAN.append(("gone", (i + 1) / 6, B_FOLD + (26, 0.7)))


def asas_do_abismo():
    """Asas do Abismo (Patchwork Knight), anatomy pass: joined at the shoulder blades like the
    Herald's, the membrane closing along the back; every few seconds out of combat smoke seeps
    from the back, the wings unfold joint by joint, rise, give one great downbeat (a gust at
    the feet), flutter, fold back along the back and sink into smoke. Four views as the
    Herald's (front behind the torso, back in front with the joints visible, side far + near)."""
    sheets = {v: [] for v in ("main", "n_back", "n", "side", "side_front")}
    for k, (kind, t, wp) in enumerate(ABYSS_PLAN):
        if kind == "smoke":
            for v in sheets:
                fr = Frame(WING_W, WING_H)
                cx, cy = body_xy(7.5, 9) if v in ("main", "n_back", "n") else body_xy(4, 9)
                if v in ("main", "n_back", "side"):          # the smoke is behind the body
                    v1.smoke(fr, cx, cy, t, 7)
                sheets[v].append(fr)
            continue
        th, el, sp, rp, size = wp

        def draw(pp, view, th=th, el=el, sp=sp, rp=rp, size=size):
            if view == "main":
                for sd, (bx, by) in zip((-1, 1), WING_ATTACH["s"]):
                    bat_wing3(pp, *body_xy(bx, by), sd, th, el, sp, rp * 1.3, size, g0=200 + sd * 20)
            elif view in ("n_back", "n"):              # from behind: membrane behind, bones and joints in front
                for sd, (bx, by) in zip((-1, 1), WING_ATTACH["n"]):
                    bat_wing3(pp, *body_xy(bx, by), sd, th, el, sp, rp * 1.3, size, g0=200 + sd * 20, root_blob=view == "n",
                              parts="feathers" if view == "n_back" else "arm")
            elif view == "side":
                bat_wing3(pp, *body_xy(*WING_ATTACH["e_far"]), -1, th + 8, el, sp, rp * 1.3 + 1, size * 0.92, sq=0.5, mem="farm", g0=10)
                bat_wing3(pp, *body_xy(*WING_ATTACH["e_near"]), -1, th, el, sp, rp * 1.3, size, sq=0.66, g0=60, parts="feathers")
            else:
                bat_wing3(pp, *body_xy(*WING_ATTACH["e_near"]), -1, th, el, sp, rp * 1.3, size, sq=0.66, g0=60, root_blob=True, parts="arm")
        fr = _wing_sheets(draw, "purple", "black", "plum", k, False, t if kind == "gone" else None, 4700)
        if kind == "beat":                              # the gust of smoke at the feet
            g = k - 14
            for v in ("main", "n_back", "side"):
                for sd in (-1, 1):
                    for j in range(10):
                        fr[v].put(WING_AX + sd * (6 + j * 2 + g * 4), WING_AY - 1 - (j % 3), "night" if j % 2 else "plum", ALPHA[1])
        if kind == "gone":
            for v in ("main", "n_back", "side"):
                cx, cy = body_xy(7.5, 9) if v in ("main", "n_back") else body_xy(4, 9)
                v1.smoke(fr[v], cx, cy, 1 - t * 0.5, 9, count=12)
        for v in sheets:
            sheets[v].append(fr[v])
    n = len(ABYSS_PLAN)
    save_sheet("asas_do_abismo", sheets["main"])
    for v in ("n_back", "n", "side", "side_front"):
        save_sheet("asas_do_abismo_" + v, sheets[v])
    register("asas_do_abismo", name="Asas do Abismo", outfit="patchwork_knight", kind="wings",
             w=WING_W, h=WING_H, anchor=[WING_AX, WING_AY], frames=n, frame_ms=80, layers=["main"],
             views=WING_VIEWS, attach=WING_ATTACH,
             phases={"prep": [0, 3], "enter": [4, 11], "anticipation": [12, 14], "action": [15, 17], "hold": [18, 21], "exit": [22, n - 1]},
             interval_s=10.0, facing="wings", refined_from="asas_do_abismo",
             note="Asas de morcego de sombra presas às escápulas, com a membrana fechando ao longo das costas: a cada 10 s fora de combate a fumaça sai das costas, as asas se abrem articulação por articulação, sobem, dão uma batida forte (rajada de fumaça nos pés), tremulam, se recolhem ao longo das costas e afundam em fumaça. De costas as articulações aparecem; de lado a asa distante fica atrás e a próxima sobre o dorso.")


SPIRIT_MATS = {
    "spirit": {"ramp": ["blue", "sky", "ice", "white"], "line": "navy", "a": (ALPHA[1], 255, 255, 255)},
    "spirit2": {"ramp": ["navy", "blue", "sky", "ice"], "line": "navy", "a": (ALPHA[1], ALPHA[1], 255, 255)},
    "eye": {"ramp": ["cyan", "cyan", "white", "white"], "a": (255, 255, 255, 255)},
    "maw": {"ramp": ["night", "navy", "cyan", "white"], "a": (255, 255, 255, 255)},
    "steel": {"ramp": ["navy", "sky", "ice", "white"], "line": "navy", "a": (ALPHA[1], ALPHA[1], 255, 255)},
    "blade": {"ramp": ["sky", "ice", "white", "white"], "line": "navy", "a": (255, 255, 255, 255)},
    "plume": {"ramp": ["indigo", "blue", "sky", "cyan"], "line": "navy", "a": (ALPHA[1], 255, 255, 255)},
    "moss": {"ramp": ["darkolive", "olive", "green", "lime"], "line": "darkolive", "a": (255, 255, 255, 255)},
    "bark": {"ramp": ["umber", "brown", "tan", "tan"], "line": "umber", "a": (255, 255, 255, 255)},
    "root": {"ramp": ["umber", "brown", "brown", "tan"], "line": "umber", "a": (255, 255, 255, 255)},
}


def ik(sx, sy, hx, hy, l1, l2, out):
    """Two-bone reach from the shoulder to the hand; the elbow bends towards `out` (+1/-1)."""
    dx, dy = hx - sx, hy - sy
    d = max(1e-3, min(l1 + l2 - 0.01, math.hypot(dx, dy)))
    a = math.atan2(dy, dx)
    c = (l1 * l1 + d * d - l2 * l2) / (2 * l1 * d)
    b = math.acos(max(-1.0, min(1.0, c)))
    ang = a - b * out
    return sx + math.cos(ang) * l1, sy + math.sin(ang) * l1


# ---------------------------------------------------------------------- Lobo Ancestral

def wolf_pose(pp, bx, by, s, p, k):
    """A side-view spirit wolf facing right; legs from p['legs'] (front/back swing), crouch,
    head angle, jaw, tail."""
    P = lambda x, y: (bx + x * s, by + (y + p["crouch"] * (1 if x < 0 else 0.4)) * s)
    lg = p["legs"]
    # far legs first (darker), near legs last
    def leg(hx, hy, swing, near, g):
        mat = "spirit" if near else "spirit2"
        a = math.radians(swing)
        kx, ky = hx + math.sin(a) * 5 * s, hy + math.cos(a) * 5 * s
        fx, fy = kx + math.sin(a * 0.4) * 5.5 * s, ky + 5.5 * s * math.cos(a * 0.4)
        fy = min(fy, by + 12 * s)
        pp.limb(hx, hy, kx, ky, 2.6 * s, 1.9 * s, mat, group=g)
        pp.limb(kx, ky, fx, fy, 1.9 * s, 1.5 * s, mat, group=g)
        pp.ellipse(fx + 1 * s, fy, 2.0 * s, 1.2 * s, mat, group=g)
    leg(*P(9, 2), lg[1], False, 1)
    leg(*P(-9, 2), lg[3], False, 2)
    tail = p["tail"]
    pp.chain([P(-13, -3), P(-18, -4 - tail * 3), P(-22, -2 - tail * 5), P(-25, 1 - tail * 7)], 3.4 * s, 1.0 * s, "spirit", group=3)   # bushy tail
    pp.ellipse(*P(-8, -1), 6.5 * s, 5.5 * s, "spirit", group=4)                   # haunch
    pp.ellipse(*P(0, -1), 10 * s, 5.0 * s, "spirit", group=4)                     # barrel
    pp.ellipse(*P(8, -2 - p["rear"] * 2), 7 * s, 6.5 * s, "spirit", group=4)       # deep chest
    ha = math.radians(p["head"])                                                    # 0 level, -70 thrown up
    nx, ny = P(12, -4 - p["rear"] * 4)
    na = ha - math.radians(35)                                                      # a short thick neck
    hx, hy = nx + math.cos(na) * 4 * s, ny + math.sin(na) * 4 * s
    pp.limb(nx, ny, hx, hy, 5.2 * s, 4.4 * s, "spirit", group=5)
    for j in range(4):                                                            # the ruff, swept back
        rx_, ry_ = lerp(nx, hx, j / 3) - 1 * s, lerp(ny, hy, j / 3) - 3.8 * s
        pp.limb(rx_, ry_ + 2 * s, rx_ - 4 * s, ry_ - 1 * s, 1.8 * s, 0.5, "spirit", group=5)
    ea = ha - math.radians(75)
    for off in (-1.5, 1.0):                                                       # tall pointed ears
        ex, ey = hx + off * s, hy - 3 * s
        pp.limb(ex, ey, ex + math.cos(ea - 0.25) * 5.5 * s, ey + math.sin(ea - 0.25) * 5.5 * s, 1.9 * s, 0.5, "spirit" if off > 0 else "spirit2", group=8)
    pp.ellipse(hx, hy, 4.8 * s, 4.0 * s, "spirit", group=6)                       # skull
    sa = ha + math.radians(8)
    tx, ty = hx + math.cos(sa) * 10 * s, hy + math.sin(sa) * 10 * s
    pp.limb(hx + math.cos(sa) * 2 * s, hy - 0.8 * s, tx, ty, 2.8 * s, 1.1 * s, "spirit", group=6)   # long pointed muzzle
    pp.ellipse(tx, ty, 1.1 * s, 0.9 * s, "spirit2", group=6, flat=0)              # nose
    ja = sa + math.radians(14 + 34 * p["jaw"])
    pp.limb(hx + math.cos(sa) * 2 * s, hy + 2 * s, hx + math.cos(ja) * 8.5 * s, hy + 2 * s + math.sin(ja) * 8.5 * s, 1.6 * s, 0.8 * s, "spirit2", group=7)  # jaw
    if p["jaw"] > 0.3:
        mx, my = hx + math.cos(sa + 0.3) * 5.5 * s, hy + 1 * s + math.sin(sa + 0.3) * 5.5 * s
        pp.ellipse(mx, my, 1.6 * s, 1.0 * s, "maw", group=7, flat=1)
    pp.ellipse(hx + math.cos(sa) * 2.2 * s, hy - 1.4 * s + math.sin(sa) * 2.2 * s, 1.2 * s, 0.7 * s, "eye", group=6, flat=2)
    leg(*P(-7, 2), lg[2], True, 9)
    leg(*P(10, 2), lg[0], True, 10)
    return (tx, ty), (hx, hy)


def run_legs(ph, amp=34):
    return [math.sin(ph) * amp, math.sin(ph + math.pi) * amp, math.sin(ph + math.pi * 0.6) * amp, math.sin(ph + math.pi * 1.6) * amp]


def lobo_ancestral():
    """Lobo Ancestral (Huntsman), refined: a full spirit wolf twice the hunter's size. Mist
    gathers at the hunter's feet and streaks out; the wolf forms running out from behind him,
    prowls two slow steps, crouches, then rears and throws its head back in a howl (rings of
    sound from the open jaw, the breath of the howl), holds, and streams back as mist."""
    W, H, ax, ay = 80, 56, 26, 54
    frames = []
    N = 36
    for k in range(N):
        fr = Frame(W, H)
        if k <= 2:
            converge(fr, ax, ay - 3, (k + 1) / 3, 22, 18, "ice", 600 + k)
            finish(frames, k, fr)
            continue
        if k <= 5:                                                     # a streak of mist running out
            t = (k - 2) / 3
            for j in range(26):
                x = ax + j * 1.6 * t
                fr.put(x, ay - 4 - math.sin(j * 0.6 + k) * 2, "ice" if j % 3 else "white", ALPHA[1] if j > 6 else ALPHA[2])
            finish(frames, k, fr)
            continue
        # body position and pose per beat
        if k <= 11:                                                    # forms while running out
            u = (k - 6) / 5
            bx, crouch, rear, head, jaw, tail = lerp(ax + 4, ax + 20, ease(u)), 0, 0, 0, 0, 0.6
            legs = run_legs(k * 1.6)
        elif k <= 15:                                                  # prowls, head low
            u = (k - 12) / 3
            bx, crouch, rear, head, jaw, tail = ax + 20 + 4 * u, 0.5, 0, 10, 0, 0.2
            legs = run_legs(k * 0.9, 18)
        elif k <= 18:                                                  # crouches, gathering
            u = ease((k - 15) / 3)
            bx, crouch, rear, head, jaw, tail = ax + 24, lerp(0.5, 2.5, u), 0, lerp(10, 20, u), 0, lerp(0.2, -0.2, u)
            legs = [10, -10, -15, 15]
        elif k <= 25:                                                  # rears and howls
            u = ease((k - 18) / 3)
            bx, crouch, rear, head, jaw, tail = ax + 24, lerp(2.5, 1.2, u), lerp(0, 1.4, u), lerp(20, -62, u), lerp(0, 1, u), lerp(-0.2, 0.8, u)
            legs = [lerp(0, -30, u), lerp(0, -20, u), 10, -5]
        else:                                                          # holds, lowers the head
            u = ease((k - 26) / 9)
            bx, crouch, rear, head, jaw, tail = ax + 24, lerp(1.2, 0.5, u), lerp(1.4, 0.3, u), lerp(-62, -15, u), lerp(1, 0.1, u), 0.6
            legs = [lerp(-30, 0, u), lerp(-20, 0, u), 5, -5]
        by = ay - 12
        pp = Puppet(W, H, SPIRIT_MATS)
        s = 1.0 if k > 8 else lerp(0.7, 1.0, (k - 6) / 2)
        snout, headp = wolf_pose(pp, bx, by, s, dict(crouch=crouch, rear=rear, head=head, jaw=jaw, tail=tail, legs=legs), k)
        pp.render(fr, outline="navy", glow="cyan", glow_a=ALPHA[3])
        if 20 <= k <= 29:                                              # rings of the howl
            n = k - 20
            for r_ in range(3):
                rad = 3 + n * 2.2 + r_ * 4
                if rad > 26:
                    continue
                for a in range(-60, 61, 8):
                    t_ = math.radians(a - 75)
                    fr.put(snout[0] + math.cos(t_) * rad, snout[1] + math.sin(t_) * rad, "cyan" if r_ == 0 else "ice",
                           ALPHA[0] if r_ == 0 and n < 6 else ALPHA[2])
        if k <= 6:
            finish(frames, k, fr, t_reveal=0.5, seed=6)
        elif k <= 9:
            finish(frames, k, fr, t_reveal=0.4 + 0.2 * (k - 6), seed=6)
        elif k >= 30:
            finish(frames, k, fr, t_gone=(k - 29) / 6, seed=6, drift=(-14, -4), fade="ice")
        else:
            finish(frames, k, fr)
    save_sheet("lobo_ancestral", frames)
    register("lobo_ancestral", name="Lobo Ancestral", outfit="huntsman", kind="manifestation",
             w=W, h=H, anchor=[ax, ay], frames=N, frame_ms=80, layers=["main"],
             phases={"prep": [0, 2], "energy": [3, 5], "enter": [6, 11], "anticipation": [12, 18], "action": [19, 25], "hold": [26, 29], "exit": [30, 35]},
             interval_s=10.0, facing="mirror", refined_from="lobo_ancestral",
             note="Um lobo espiritual inteiro, duas vezes o tamanho do caçador: a névoa se junta nos pés e corre para o lado; o lobo se forma correndo de trás dele, espreita dois passos de cabeça baixa, agacha, empina e joga a cabeça para trás num uivo (anéis de som saindo da boca aberta), sustenta e volta como névoa.")


# ---------------------------------------------------------------------- Espírito da Floresta

def antler(pp, x, y, side, grow, sway, s, g):
    """A living-branch antler: a main beam with three tines, grown by `grow` (0..1)."""
    tips = []
    beam = [(x, y)]
    L = 24 * s * grow
    for i in range(1, 6):                    # the beam sweeps outwards, then curls up at the end
        deg = -70 + 22 * i if i < 5 else -40
        a = math.radians(deg) if side > 0 else math.radians(180 - deg)
        a += math.radians(sway * 4)
        px_, py_ = beam[-1]
        beam.append((px_ + math.cos(a) * L / 5, py_ + math.sin(a) * L / 5))
    if grow > 0.05:
        pp.chain(beam, 2.0 * s, 0.7, "bark", group=g)
        tips.append(beam[-1])
        for j, (i, ln) in enumerate(((1, 7), (2, 9), (3, 8), (4, 6))):
            if grow > 0.2 + j * 0.15:
                bx, by = beam[i]
                tl = ln * s * min(1.0, (grow - 0.2 - j * 0.15) * 3)
                a = math.radians(-90 - side * (8 - j * 6) + sway * 5)
                tx, ty = bx + math.cos(a) * tl, by + math.sin(a) * tl
                pp.chain([(bx, by), (bx + math.cos(a) * tl * 0.5 + side * 0.8, by + math.sin(a) * tl * 0.5), (tx, ty)], 1.3 * s, 0.5, "bark", group=g)
                tips.append((tx, ty))
    return tips


def root_curl(pp, x, y, side, grow, k, i, g):
    pts = [(x, y)]
    n = 6
    for j in range(1, n + 1):
        u = j / n
        if u > grow:
            break
        a = math.radians(-90 + side * (30 + 80 * u) * (1 if j < n - 1 else 1.4) + math.sin(k * 0.4 + i) * 6)
        px_, py_ = pts[-1]
        pts.append((px_ + math.cos(a) * 3.2, py_ + math.sin(a) * 3.2))
    if len(pts) > 1:
        pp.chain(pts, 2.2, 0.6, "root", group=g)
    return pts[-1]


def espirito_da_floresta():
    """Espirito da Floresta (Grove Keeper), refined: roots break out of the ground round the
    keeper and curl up; out of them a stag of moss and bark rises to the chest, its antlers
    growing tine by tine; it lifts its head, the antlers burst into leaf and blossom and a
    swirl of leaves flies round; it holds, the leaves blow away, the stag sinks and the roots
    draw back into the ground."""
    W, H, ax, ay = 72, 80, 36, 78
    frames = []
    N = 38
    roots = [(-14, -1), (-8, 1), (-3, 1), (3, 1), (9, 1), (15, -1)]
    for k in range(N):
        fr = Frame(W, H)
        if k <= 2:
            converge(fr, ax, ay - 2, (k + 1) / 3, 20, 22, "lime", 700 + k)
            finish(frames, k, fr)
            continue
        rg = min(1.0, (k - 2) / 5) if k < 31 else max(0.0, 1 - (k - 30) / 6)       # roots grow / draw back
        pp = Puppet(W, H, SPIRIT_MATS)
        root_tips = []
        for i, (dx, dy) in enumerate(roots):
            sd = -1 if dx < 0 else 1
            root_tips.append(root_curl(pp, ax + dx, ay + dy, sd, rg, k, i, 300 + i))
        stag = k >= 6
        if stag:
            if k <= 12:
                u = ease((k - 6) / 6); rise, head_up, grow, bloom = lerp(18, 0, u), 0, 0.2 * u, 0
            elif k <= 18:
                u = ease((k - 12) / 6); rise, head_up, grow, bloom = 0, lerp(0, -0.4, u), lerp(0.2, 0.75, u), 0
            elif k <= 24:
                u = ease((k - 18) / 6); rise, head_up, grow, bloom = lerp(0, -3, u), lerp(-0.4, 1, u), lerp(0.75, 1.0, u), u
            else:
                u = ease((k - 24) / 13); rise, head_up, grow, bloom = lerp(-3, 4, u), lerp(1, 0.3, u), 1.0, 1.0
            ox, oy = ax, ay - 24 + rise
            sway = math.sin(k * 0.35)
            pp.ellipse(ox, oy + 10, 15, 7, "moss", group=10)                         # shoulders of moss
            for j in range(5):                                                       # bark ribs
                pp.limb(ox - 10 + j * 5, oy + 6, ox - 11 + j * 5.5, oy + 15, 0.8, 0.8, "bark", group=10, flat=1)
            hy = oy - 6 - head_up * 3
            pp.limb(ox, oy + 6, ox, hy + 3, 5.0, 4.2, "moss", group=11)              # neck
            pp.ellipse(ox, hy, 5, 5.2, "moss", group=12)                             # head
            pp.limb(ox, hy + 1, ox, hy + 9 - head_up, 3.4, 2.2, "moss", group=12)   # long muzzle
            pp.ellipse(ox, hy + 9 - head_up, 1.8, 1.2, "bark", group=12, flat=0)     # nose
            for sd in (-1, 1):
                pp.ellipse(ox + sd * 2.6, hy + 0.5, 1.2, 1.0, "eye", group=12, flat=2)
                pp.limb(ox + sd * 4, hy - 1, ox + sd * 9, hy + 1, 1.6, 0.6, "moss", group=13)   # ears out to the sides
            tips = []
            for sd in (-1, 1):
                tips += antler(pp, ox + sd * 2.5, hy - 4, sd, grow, sway, 1.0, 20 + sd)
            pp.render(fr, outline="darkolive", glow="lime", glow_a=ALPHA[3] if bloom < 0.5 else ALPHA[2])
            if bloom > 0:                                                            # leaves and blossoms on the tines
                r = rnd(42)
                for (tx, ty) in tips:
                    for e in range(int(1 + 4 * bloom)):
                        fr.put(tx + r.choice((-1, 0, 1)), ty + r.choice((-1, 0)), "pink" if e == 0 and r.random() < 0.6 else "lime", 255)
            if 20 <= k <= 30:                                                        # the swirl of leaves
                t = (k - 20) / 10
                for e in range(18):
                    a = e / 18 * 2 * math.pi + t * 5
                    rad = 10 + 20 * t
                    fr.put(ox + math.cos(a) * rad, oy - 6 + math.sin(a) * rad * 0.5 - t * 8, "lime" if e % 3 else "green", ALPHA[0] if t < 0.6 else ALPHA[2])
        else:
            pp.render(fr, outline="darkolive")
        for (tx, ty) in root_tips:                                                   # sprouts on the root tips
            if rg > 0.8:
                fr.put(tx, ty - 1, "lime", ALPHA[1])
        if 6 <= k <= 12:
            finish(frames, k, fr, t_reveal=0.25 + 0.75 * (k - 6) / 6, seed=8)
        elif k >= 30:
            t = (k - 29) / 8
            dissolve(fr, t, 9900 + k, drift=(12, -5), palette_fade="green")
            frames.append(fr)
        else:
            finish(frames, k, fr)
    save_sheet("espirito_da_floresta", frames)
    register("espirito_da_floresta", name="Espírito da Floresta", outfit="grove_keeper", kind="manifestation",
             w=W, h=H, anchor=[ax, ay], frames=N, frame_ms=80, layers=["main"],
             phases={"prep": [0, 2], "energy": [3, 5], "enter": [6, 12], "anticipation": [13, 18], "action": [19, 24], "hold": [25, 29], "exit": [30, 37]},
             interval_s=11.0, facing="same", refined_from="espirito_da_floresta",
             note="Raízes rompem o chão em volta da guardiã e se enrolam para cima; delas sobe um cervo de musgo e casca até o peito, a galhada crescendo ponta por ponta; ele ergue a cabeça, a galhada brota em folhas e flores e um redemoinho de folhas gira; sustenta, as folhas voam, o cervo afunda e as raízes voltam para a terra.")


# ---------------------------------------------------------------------- Sentinela Fantasma

def knight_pose(pp, ox, oy, s, p):
    """A spectral knight from the waist up (it rises out of mist): plumed helm with a visor of
    light, pauldrons, breastplate, tabard; both hands on a greatsword at (hx, hy), blade
    direction sa (degrees, 0 = point down)."""
    P = lambda x, y: (ox + x * s, oy + y * s)
    hyb = -46 + p["bow"] * 3
    pp.poly([P(-10, -16), P(10, -16), P(13, 4), P(5, 1), P(0, 5), P(-5, 1), P(-13, 4)], "plume", lv=1, group=1)   # tabard
    pp.ellipse(*P(0, -24), 12 * s, 11 * s, "steel", group=2)                       # breastplate
    pp.limb(*P(0, -33), *P(0, -15), 0.6 * s, 0.6 * s, "steel", group=2, flat=0)
    for sd in (-1, 1):
        pp.ellipse(*P(sd * 13, -32), 7 * s, 5.5 * s, "steel", group=10 + sd)
    pp.ellipse(*P(0, hyb), 6.5 * s, 7.5 * s, "steel", group=20)                    # helm
    pp.poly([P(-5, hyb - 0.5), P(5, hyb - 0.5), P(4, hyb + 1.5), P(-4, hyb + 1.5)], "maw", lv=0, group=20)
    pp.chain([P(0, hyb - 7), P(-3, hyb - 12), P(-8, hyb - 13), P(-12, hyb - 10 + p["plume"])], 2.4 * s, 0.8 * s, "plume", group=21)  # plume
    hx, hy = p["hand"]
    H_ = P(hx, hy)
    sa = math.radians(p["sword"])
    dx, dy = math.sin(sa), math.cos(sa)
    # blade behind the arms when raised, in front otherwise: draw it first
    tip = (H_[0] + dx * 30 * s, H_[1] + dy * 30 * s)
    pp.limb(H_[0] + dx * 3 * s, H_[1] + dy * 3 * s, tip[0], tip[1], 2.0 * s, 0.6 * s, "blade", group=30)
    gx, gy = H_[0] + dx * 3 * s, H_[1] + dy * 3 * s
    pp.limb(gx - dy * 5 * s, gy + dx * 5 * s, gx + dy * 5 * s, gy - dx * 5 * s, 1.3 * s, 1.3 * s, "steel", group=31)   # crossguard
    pp.limb(H_[0], H_[1], H_[0] - dx * 5 * s, H_[1] - dy * 5 * s, 1.1 * s, 1.1 * s, "plume", group=31)                  # grip
    pp.ellipse(H_[0] - dx * 6 * s, H_[1] - dy * 6 * s, 1.6 * s, 1.6 * s, "steel", group=31)                              # pommel
    for sd in (-1, 1):
        sx, sy = P(sd * 14, -30)
        hxx, hyy = H_[0] + sd * 1.5 * s, H_[1]
        ex, ey = ik(sx, sy, hxx, hyy, 10 * s, 10 * s, sd)
        pp.limb(sx, sy, ex, ey, 3.4 * s, 3.0 * s, "steel", group=40 + sd)
        pp.limb(ex, ey, hxx, hyy, 3.0 * s, 3.2 * s, "steel", group=42 + sd)
        pp.ellipse(hxx, hyy, 2.8 * s, 2.8 * s, "steel", group=44 + sd)
    return tip, P(0, hyb + 0.5)


KN_TRACK = [
    # hand (x, y) relative to the waist, sword angle (0 = point down), bow, plume
    (7,  dict(rise=14, s=0.75, hand=[0, -20], sword=0, bow=1, plume=0, visor=0.3)),
    (12, dict(rise=0, s=1.0, hand=[0, -20], sword=0, bow=1, plume=0, visor=0.6)),
    (15, dict(rise=1, s=1.0, hand=[10, -10], sword=-40, bow=0.3, plume=1, visor=0.8)),
    (17, dict(rise=2, s=1.0, hand=[14, -6], sword=-70, bow=0, plume=2, visor=1.0)),
    (19, dict(rise=-3, s=1.0, hand=[8, -44], sword=-170, bow=-0.5, plume=-1, visor=1.6)),
    (21, dict(rise=-4, s=1.0, hand=[0, -54], sword=180, bow=-0.8, plume=-2, visor=2.0)),
    (24, dict(rise=-4, s=1.0, hand=[0, -54], sword=180, bow=-0.8, plume=-1, visor=2.0)),
    (26, dict(rise=3, s=1.0, hand=[0, -14], sword=0, bow=0.6, plume=2, visor=1.6)),
    (35, dict(rise=2, s=1.0, hand=[0, -16], sword=0, bow=0.8, plume=1, visor=0.8)),
]


def sentinela_fantasma():
    """Sentinela Fantasma (Warden), refined: mist rises behind the warden and a spectral knight
    takes shape from the waist up, head bowed over the planted greatsword; he draws it to his
    side, swings it up overhead in a wide arc of light (a flash at the top), holds the salute,
    then drives it down into the ground (a ring of cold light) and fades from the plume down."""
    W, H, ax, ay = 72, 100, 36, 98
    ox, oy0 = ax, ay - 18
    frames = []
    N = 36
    trail = []
    for k in range(N):
        fr = Frame(W, H)
        if k <= 2:
            converge(fr, ax, ay - 6, (k + 1) / 3, 22, 20, "ice", 800 + k)
            finish(frames, k, fr)
            continue
        if k <= 6:
            t = (k - 2) / 4
            for j in range(40):
                r = rnd(820 + j)
                x = ax + (r.random() - 0.5) * 22
                y = ay - 4 - r.random() * 60 * t
                fr.put(x + math.sin(y * 0.2 + k) * 2, y, "ice" if j % 3 else "white", ALPHA[1] if r.random() < 0.5 else ALPHA[2])
            finish(frames, k, fr)
            continue
        p = keys(KN_TRACK, k)
        oy = oy0 + p["rise"]
        for j in range(24):                                                # it rises out of mist
            r = rnd(840 + j)
            fr.put(ox + (r.random() - 0.5) * 26, oy + r.random() * 16 + math.sin(k * 0.5 + j) * 1.5, "ice" if j % 2 else "sky", ALPHA[2])
        pp = Puppet(W, H, SPIRIT_MATS)
        tip, visor = knight_pose(pp, ox, oy, p["s"], p)
        if 17 <= k <= 22:                                                  # the arc of light behind the swing
            trail.append(tip)
            for (x0, y0), (x1, y1) in zip(trail, trail[1:]):
                fr.line(x0, y0, x1, y1, "white", ALPHA[1])
                fr.line(x0 + 1, y0 + 1, x1 + 1, y1 + 1, "cyan", ALPHA[2])
        pp.render(fr, outline="navy", glow="cyan", glow_a=ALPHA[3])
        vx, vy = visor
        fr.line(vx - 3, vy, vx + 3, vy, "cyan" if p["visor"] < 1.5 else "white", 255)
        if 21 <= k <= 23:                                                  # the flash at the top
            tx, ty = tip
            n = 3 + (k - 21) * 2
            for (dx, dy) in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                fr.line(tx, ty, tx + dx * n, ty + dy * n, "white", 255)
            for (dx, dy) in ((1, 1), (-1, 1), (1, -1), (-1, -1)):
                fr.line(tx, ty, tx + dx * n * 0.5, ty + dy * n * 0.5, "cyan", ALPHA[1])
        if 26 <= k <= 30:                                                  # driven into the ground
            ring(fr, ax, ay - 2, (k - 25) * 6, "white" if k < 28 else "cyan", ALPHA[1] if k < 29 else ALPHA[2], 0.35, 4)
        if k <= 12:
            finish(frames, k, fr, t_reveal=0.25 + 0.75 * (k - 6) / 6, seed=9)
        elif k >= 29:
            t = (k - 28) / 7
            g = Frame(W, H)
            g.px = dict(fr.px)
            reveal(g, 1 - t, 9990 + k)                                     # fades from the plume down
            dissolve(g, t * 0.6, 9800 + k, drift=(0, -10), palette_fade="ice")
            frames.append(g)
        else:
            finish(frames, k, fr)
    save_sheet("sentinela_fantasma", frames)
    register("sentinela_fantasma", name="Sentinela Fantasma", outfit="warden", kind="manifestation",
             w=W, h=H, anchor=[ax, ay], frames=N, frame_ms=80, layers=["main"],
             phases={"prep": [0, 2], "energy": [3, 6], "enter": [7, 12], "anticipation": [13, 17], "action": [18, 23], "hold": [24, 28], "exit": [29, 35]},
             interval_s=10.0, facing="same", refined_from="sentinela_fantasma",
             note="A névoa sobe atrás do guardião e um cavaleiro espectral se forma da cintura para cima, cabeça baixa sobre a espada plantada; ele a puxa para o lado, ergue-a num grande arco de luz (clarão no alto), sustenta a saudação, crava a espada no chão (anel de luz fria) e some do penacho para baixo.")


# ---------------------------------------------------------------------- Tecelagem Arcana (aura)

def tecelagem_arcana():
    """Tecelagem Arcana (Thread Weaver), refined for legibility: two threads instead of three,
    on clearly tilted orbits (waist and knees); each carries a bold comet (a 2 px head and a
    tapering tail), the rest of the orbit is a faint dotted guide; the half behind the body goes
    in the back layer. 16-frame loop."""
    W, H, ax, ay = 40, 34, 20, 32
    n = 16
    orbits = [("cyan", "teal", 14, 3.4, 0.2, -7, 1, 0.0), ("yellow", "bronze", 12, 2.8, -0.24, -3, -1, math.pi)]
    back, front = [], []
    for i in range(n):
        fb, ff = Frame(W, H), Frame(W, H)
        for (col, dim, rx, ry, tilt, dy, sense, off) in orbits:
            cy = ay + dy
            head = (sense * i / n * 2 * math.pi + off) % (2 * math.pi)
            for s_ in range(96):
                a = s_ / 96 * 2 * math.pi
                x = ax + math.cos(a) * rx
                y = cy + math.sin(a) * ry + math.cos(a) * rx * tilt
                behind = math.sin(a) < 0
                d = ((head - a) * sense) % (2 * math.pi)
                tgt = fb if behind else ff
                if d < 0.12:
                    tgt.put(x, y, "white", 255)
                    tgt.put(x, y - 1, col, 255)
                elif d < 0.9:
                    tgt.put(x, y, col, ALPHA[0] if d < 0.5 else ALPHA[1])
                elif s_ % 4 == 0:
                    tgt.put(x, y, dim, ALPHA[2] if not behind else ALPHA[3])
        back.append(fb)
        front.append(ff)
    save_sheet("tecelagem_arcana_back", back)
    save_sheet("tecelagem_arcana_front", front)
    register("tecelagem_arcana", name="Tecelagem Arcana", outfit="thread_weaver", kind="aura",
             w=W, h=H, anchor=[ax, ay], frames=n, frame_ms=80, layers=["back", "front"], facing="same", refined_from="tecelagem_arcana",
             note="Dois fios (ciano e ouro) em órbitas bem inclinadas na cintura e nos joelhos, cada um com um cometa forte (cabeça de 2 px e cauda que afina); o resto da órbita é um pontilhado fraco. Passam atrás e na frente do corpo, nunca sobre o rosto.")


def carry_over(fid):
    """Auras that already worked: copied from round one unchanged."""
    m = json.load(open(os.path.join(v1.OUT, "manifest.json"), encoding="utf-8"))[fid]
    for l in m["layers"]:
        nm = fid + ("" if l == "main" else "_" + l)
        os.makedirs(os.path.join(OUT, "sheets"), exist_ok=True)
        shutil.copy(os.path.join(v1.OUT, "sheets", nm + ".png"), os.path.join(OUT, "sheets", nm + ".png"))
    MANIFEST[fid] = dict(m, carried_over=True)


# ======================================================================================
# LAYER RULES (D-092 body-cosmetic layer review): every cosmetic has an explicit layer class
# ======================================================================================
# The class decides, for each facing, which sheet is drawn behind the owner and which may come
# in front, and what the front sheet may never cover. The client (CosmeticFx.layer_plan), the
# Outfit window preview and the lab all follow it; nothing is implicit any more.
LAYER_CLASSES = {
    "behind_body": "wings: behind the body; only the arm, bones and joints may come in front (back and side views); never over the head",
    "above_head": "halos, crowns, runes: the far half behind the head, the near half in front only ABOVE the head line; follows the head when the torso lifts",
    "around_body": "body auras: a behind half and a near half; the near half may cross torso and legs at reduced opacity (client cap), never the head",
    "manifest_behind": "spirits and manifestations: only behind the owner (no front layer at all); fade over any character they would cover (wings fade to 60 % over a player behind the owner)",
}
# The chibi head: body rows 0-8 (measured on every outfit); one row more above for the sheets
# whose walk frames lift the torso a pixel. No front sheet may draw there.
HEAD_ROWS = (-1, 8)


def layer_class_of(fid, m):
    if m["kind"] == "wings":
        return "behind_body"
    if m["kind"] == "manifestation":
        return "manifest_behind"
    if fid == "coroa_espectral":
        return "above_head"
    return "around_body"


def head_box(m):
    ax, ay = m["anchor"]
    return [ax - 8, ay - 15 + HEAD_ROWS[0], ax + 8, ay - 15 + HEAD_ROWS[1] + 1]     # x0, y0, x1, y1 (exclusive)


def apply_layer_rules():
    """Sets each cosmetic's layer class and per-facing sheets, then bakes the head rule into the
    sheets: any front-sheet pixel over the head moves to the facing's back sheet (so it is
    drawn BEHIND the head instead of over it). Returns what moved, for the review."""
    report = {}
    for fid, m in MANIFEST.items():
        cls = layer_class_of(fid, m)
        m["layer_class"] = cls
        if cls == "manifest_behind":
            m["views"] = {f: {"back": "main"} for f in ("s", "n", "e")}
        elif cls in ("above_head", "around_body"):
            # the near half of an orbit is the LOWER one on screen in every facing (top-down
            # view): never swap the halves when the character turns its back
            m["views"] = {f: {"back": "back", "front": "front"} for f in ("s", "n", "e")}
        m["head_box"] = head_box(m)
        W, H, n = m["w"], m["h"], m["frames"]
        ax_, ay_ = m["anchor"]
        x0, y0, x1, y1 = m["head_box"]
        pairs = sorted(set((v.get("front", ""), v.get("back", "")) for v in m["views"].values() if v.get("front")))
        moved = 0
        torso_moved = 0
        # behind_body: inside the body (rows 9-15) only the root joints stay in front: a small
        # disc round each attachment point; the rest of the arm passes behind the body
        joints = {}
        if cls == "behind_body" and m.get("attach"):
            att = m["attach"]
            joints["n"] = [tuple(p_) for p_ in att["n"]]
            joints["side_front"] = [tuple(att["e_near"])]
        for fk, bk in pairs:
            fpath = os.path.join(OUT, "sheets", fid + ("" if fk == "main" else "_" + fk) + ".png")
            bpath = os.path.join(OUT, "sheets", fid + ("" if bk == "main" else "_" + bk) + ".png")
            fim = Image.open(fpath).convert("RGBA")
            bim = Image.open(bpath).convert("RGBA") if bk and os.path.exists(bpath) else None
            for i in range(n):
                for y in range(max(0, y0), min(H, y1)):
                    for x in range(max(0, x0), min(W, x1)):
                        px = fim.getpixel((i * W + x, y))
                        if px[3] > 0:
                            if bim is not None:
                                bim.putpixel((i * W + x, y), px)
                            fim.putpixel((i * W + x, y), (0, 0, 0, 0))
                            moved += 1
            if fk in joints:
                pts = [(ax_ - 8 + jx + 0.5, ay_ - 15 + jy + 0.5) for (jx, jy) in joints[fk]]
                jr = m.get("joint", [2.6, 2.6])            # the joint disc (or the scapular tuft) kept in front
                for i in range(n):
                    for y in range(max(0, y1), min(H, ay_ + 1)):
                        for x in range(max(0, x0), min(W, x1)):
                            if any(((x + 0.5 - px_) / jr[0]) ** 2 + ((y + 0.5 - py_ - (jr[2] if len(jr) > 2 else 0)) / jr[1]) ** 2 <= 1.0 for (px_, py_) in pts):
                                continue
                            px = fim.getpixel((i * W + x, y))
                            if px[3] > 0:
                                if bim is not None:
                                    bim.putpixel((i * W + x, y), px)
                                fim.putpixel((i * W + x, y), (0, 0, 0, 0))
                                torso_moved += 1
            fim.save(fpath)
            if bim is not None:
                bim.save(bpath)
        report[fid] = {"class": cls, "front_pixels_moved_off_the_head": moved, "front_pixels_moved_off_the_torso": torso_moved}
    return report


def build():
    MANIFEST.clear()
    avatar_carmesim_a()
    avatar_carmesim_b()
    guardiao_das_cordas_a()
    guardiao_das_cordas_b()
    asas_do_arauto()
    asas_demoniacas()
    asas_de_cinza()
    asas_do_abismo()
    lobo_ancestral()
    espirito_da_floresta()
    sentinela_fantasma()
    tecelagem_arcana()
    carry_over("coroa_espectral")
    carry_over("chamas_da_alma")
    rules = apply_layer_rules()
    json.dump(MANIFEST, open(os.path.join(OUT, "manifest.json"), "w", encoding="utf-8"), indent=1, ensure_ascii=False)
    json.dump(rules, open(os.path.join(OUT, "layer_rules_report.json"), "w", encoding="utf-8"), indent=1, ensure_ascii=False)
    print("v2 effects:", ", ".join(MANIFEST))
    print("layer rules:", rules)


if __name__ == "__main__":
    build()


def preview(fid, sc=3, step=1, bg=(34, 32, 44, 255), only=None):
    """Every `step`-th frame with the outfit (back/main, body, front), enlarged, in rows of 8."""
    m = MANIFEST[fid]
    W, H, n = m["w"], m["h"], m["frames"]
    ax, ay = m["anchor"]
    sheets = {l: Image.open(os.path.join(OUT, "sheets", "%s%s.png" % (fid, "" if l == "main" else "_" + l))).convert("RGBA") for l in m["layers"]}
    body = v1.body_sheet(m["outfit"], "s")
    idx = only if only is not None else list(range(0, n, step))
    cols = min(8, len(idx))
    rows = (len(idx) + cols - 1) // cols
    out = Image.new("RGBA", (cols * (W * sc + 4), rows * (H * sc + 4)), (12, 12, 16, 255))
    for j, i in enumerate(idx):
        fr = Image.new("RGBA", (W, H), bg)
        for l in ("back", "main"):
            if l in sheets:
                fr.alpha_composite(sheets[l].crop((i * W, 0, i * W + W, H)))
        if body:
            fr.alpha_composite(body.crop((0, 0, 16, 16)), (ax - 8, ay - 15))
        if "front" in sheets:
            fr.alpha_composite(sheets["front"].crop((i * W, 0, i * W + W, H)))
        out.paste(fr.resize((W * sc, H * sc), Image.NEAREST), ((j % cols) * (W * sc + 4), (j // cols) * (H * sc + 4)))
    os.makedirs(os.path.join(OUT, "previews"), exist_ok=True)
    p = os.path.join(OUT, "previews", "%s_board.png" % fid)
    out.save(p)
    return p
