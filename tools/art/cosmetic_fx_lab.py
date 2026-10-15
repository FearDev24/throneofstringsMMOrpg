"""Cosmetic FX lab (Outfit Studio, Update 3.1.5 proposals, docs/OUTFIT_STUDIO.md "Cosmetic effects").

Animated cosmetic effects drawn in a SEPARATE VFX layer: wings, auras and spiritual
manifestations anchored on a character. They never change the body, the equipment, the base
animation or collision (D-091 still forbids addons and modular clothing; a cosmetic effect is not
clothing). Proposals only: this writes design/cosmetic_fx/ (ignored by Godot, never read by the
game) and the isolated lab scene (tools/cosmetic_fx_lab/) renders them in the engine.

Each effect is pixel art in DawnBringer-32, larger than the 16x16 body where it is worth it:
- sheets: design/cosmetic_fx/sheets/<id>[_back|_front].png, frames left to right;
- manifest: design/cosmetic_fx/manifest.json: frame size, anchor (the character's feet centre
  inside the frame), frame timing, kind (aura | manifestation | wings), phases (enter / loop /
  action / exit), layering per facing, and the interval between manifestations.

    PYTHONUTF8=1 python tools/art/cosmetic_fx_lab.py
"""
import json, math, os, random
from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT = os.path.join(ROOT, "design", "cosmetic_fx")
PAL = json.load(open(os.path.join(ROOT, "art_src", "palette.json"), encoding="utf-8"))["colors"]
DB = {k[3:]: tuple(int(v[i:i + 2], 16) for i in (1, 3, 5)) for k, v in PAL.items() if k.startswith("db_")}
ALPHA = (255, 200, 140, 80)      # stepped translucency (no smooth alpha: pixel art)

MANIFEST = {}


# ------------------------------------------------------------------ drawing helpers
class Frame:
    def __init__(self, w, h):
        self.w, self.h = w, h
        self.px = {}

    def put(self, x, y, col, a=255):
        x, y = int(round(x)), int(round(y))
        if 0 <= x < self.w and 0 <= y < self.h:
            self.px[(x, y)] = (DB[col] if isinstance(col, str) else col, a)

    def get(self, x, y):
        return self.px.get((x, y))

    def line(self, x0, y0, x1, y1, col, a=255):
        x0, y0, x1, y1 = int(round(x0)), int(round(y0)), int(round(x1)), int(round(y1))
        dx, dy = abs(x1 - x0), -abs(y1 - y0)
        sx, sy = (1 if x0 < x1 else -1), (1 if y0 < y1 else -1)
        err = dx + dy
        while True:
            self.put(x0, y0, col, a)
            if x0 == x1 and y0 == y1:
                break
            e2 = 2 * err
            if e2 >= dy:
                err += dy; x0 += sx
            if e2 <= dx:
                err += dx; y0 += sy

    def ellipse(self, cx, cy, rx, ry, col, a=255, fill=False):
        for y in range(int(cy - ry) - 1, int(cy + ry) + 2):
            for x in range(int(cx - rx) - 1, int(cx + rx) + 2):
                d = ((x - cx) / max(rx, .1)) ** 2 + ((y - cy) / max(ry, .1)) ** 2
                if (fill and d <= 1.0) or (not fill and 0.72 <= d <= 1.15):
                    self.put(x, y, col, a)

    def poly(self, pts, col, a=255):
        """Scanline fill of a polygon (even-odd)."""
        ys = [p[1] for p in pts]
        for y in range(int(min(ys)), int(max(ys)) + 1):
            xs = []
            for (x0, y0), (x1, y1) in zip(pts, pts[1:] + pts[:1]):
                if (y0 <= y + 0.5 < y1) or (y1 <= y + 0.5 < y0):
                    xs.append(x0 + (y + 0.5 - y0) * (x1 - x0) / (y1 - y0))
            xs.sort()
            for xa, xb in zip(xs[0::2], xs[1::2]):
                for x in range(int(round(xa)), int(round(xb)) + 1):
                    self.put(x, y, col, a)

    def grid(self, ox, oy, rows, pal, a=255, flip=False):
        """Paste a hand-drawn letter grid ('.' = empty)."""
        w = max(len(r) for r in rows)
        for y, row in enumerate(rows):
            for x, ch in enumerate(row):
                if ch != "." and ch in pal:
                    xx = (w - 1 - x) if flip else x
                    self.put(ox + xx, oy + y, pal[ch], a)

    def image(self):
        im = Image.new("RGBA", (self.w, self.h), (0, 0, 0, 0))
        for (x, y), (c, a) in self.px.items():
            im.putpixel((x, y), c + (a,))
        return im


def rnd(seed):
    return random.Random(seed)


def reveal(frame, t, seed, from_bottom=True):
    """Materialise: keep pixels whose (height rank + noise) is under t (0..1), dithered."""
    r = rnd(seed)
    noise = {}
    keep = {}
    for (x, y), v in frame.px.items():
        n = noise.setdefault((x, y), r.random())
        h = (frame.h - y) / frame.h if from_bottom else 1 - abs(y - frame.h / 2) / (frame.h / 2)
        if h * 0.75 + n * 0.25 <= t:
            keep[(x, y)] = v
    frame.px = keep
    return frame


def dissolve(frame, t, seed, drift=(0, -6), palette_fade=None):
    """Break into pixels that drift and fade out (t 0..1)."""
    r = rnd(seed)
    out = {}
    for (x, y), (c, a) in frame.px.items():
        k = r.random()
        if k < t * 1.1 - 0.1:
            continue                                      # this pixel is gone
        if k < t + 0.35:                                  # a loose particle drifting away
            nx = x + drift[0] * t * (0.5 + r.random()) + r.choice((-1, 0, 1)) * t * 2
            ny = y + drift[1] * t * (0.5 + r.random())
            na = ALPHA[min(3, 1 + int(t * 3))]
            col = palette_fade if palette_fade else c
            out[(int(round(nx)), int(round(ny)))] = (DB[col] if isinstance(col, str) else col, min(a, na))
        else:
            out[(x, y)] = (c, a if t < 0.5 else min(a, ALPHA[1]))
    frame.px = {k: v for k, v in out.items() if 0 <= k[0] < frame.w and 0 <= k[1] < frame.h}
    return frame


def save_sheet(name, frames):
    os.makedirs(os.path.join(OUT, "sheets"), exist_ok=True)
    w, h = frames[0].w, frames[0].h
    im = Image.new("RGBA", (w * len(frames), h), (0, 0, 0, 0))
    for i, f in enumerate(frames):
        im.paste(f.image(), (i * w, 0))
    im.save(os.path.join(OUT, "sheets", name + ".png"))


def register(fid, **kw):
    MANIFEST[fid] = kw


# ======================================================================================
# A — continuous auras
# ======================================================================================

def coroa_espectral():
    """Spectral Crown (Portal Chronicler): a gold halo floating just over the hat, four small
    glyphs of the Chronicler's records orbiting close round it on a tilted ring; the back half
    of the orbit passes behind the head, the front half in front. 12-frame loop, a gentle bob."""
    W, H = 32, 32
    ax, ay = 16, 31
    n = 12
    glyphs = [["y.y", ".y.", "y.y"], ["yy", "y.", "yy"], [".y.", "yyy"], ["y.", "yy", ".y"]]
    back, front = [], []
    for i in range(n):
        fb, ff = Frame(W, H), Frame(W, H)
        bob = round(0.6 * math.sin(i / n * 2 * math.pi))
        cy = ay - 19 + bob                         # over the tallest headgear (the Chronicler's cap)
        for k in range(56):
            a = k / 56 * 2 * math.pi
            x, y = ax + math.cos(a) * 6, cy + math.sin(a) * 1.6
            front_half = math.sin(a) > 0
            (ff if front_half else fb).put(x, y, "yellow" if front_half else "bronze")
        sa = i / n * 2 * math.pi                   # a white sheen running round the ring
        (ff if math.sin(sa) > 0 else fb).put(ax + math.cos(sa) * 6, cy + math.sin(sa) * 1.6, "white")
        for g in range(4):
            a = -sa + g * math.pi / 2
            x = ax + math.cos(a) * 9 - 1
            y = cy - 4 + math.sin(a) * 2
            near = math.sin(a) > 0
            (ff if near else fb).grid(x, y, glyphs[g], {"y": "white" if near else "sky"}, ALPHA[0] if near else ALPHA[2])
        back.append(fb); front.append(ff)
    save_sheet("coroa_espectral_back", back)
    save_sheet("coroa_espectral_front", front)
    register("coroa_espectral", name="Coroa Espectral", outfit="portal_chronicler", kind="aura",
             w=W, h=H, anchor=[ax, ay], frames=n, frame_ms=110, layers=["back", "front"],
             facing="same", note="Halo dourado logo acima da cabeça, com quatro glifos dos registros orbitando de perto; a metade de trás passa atrás da cabeça.")


def flame_tongue(fr, bx, by, height, width, lean, ph, ramp, alpha_cap=255):
    """One tongue of fire: wide at the base, tapering, its tip swaying; core light, edge dark."""
    for s in range(int(height)):
        f = s / max(height, 1)
        half = width * (1 - f) ** 0.9 / 2
        cx = bx + lean * f * f + math.sin(ph + f * 3) * 0.7 * f
        for dx in range(-int(half + 0.5), int(half + 0.5) + 1):
            edge = abs(dx) >= half - 0.5
            k = (0 if edge else 1) + (1 if f > 0.45 else 0) + (1 if f > 0.75 and not edge else 0)
            col = ramp[min(len(ramp) - 1, k)]
            a = ALPHA[0] if f < 0.55 else ALPHA[1] if f < 0.85 else ALPHA[2]
            fr.put(cx + dx, by - s, col, min(a, alpha_cap))


def chamas_da_alma():
    """Soul Flames (Ashen Exorcist): pale blue spirit fire. Tongues of flame rise behind the body
    and lick up its sides (never over the face); a low ring of small flames burns at the feet in
    front. Seamless 8-frame loop (every tongue's height and sway are periodic)."""
    W, H = 34, 36
    ax, ay = 17, 34
    n = 8
    ramp = ["blue", "sky", "cyan", "white"]
    back, front = [], []
    tongues_back = [(-8, 12, 4, -2), (-5, 16, 5, -1), (-1, 19, 5, 0), (3, 17, 5, 1), (7, 13, 4, 2), (10, 8, 3, 2), (-11, 8, 3, -2)]
    tongues_front = [(-9, 4, 3, -1), (-4, 3, 3, 0), (1, 4, 3, 0), (6, 3, 3, 1), (10, 3, 2, 1)]
    for i in range(n):
        fb, ff = Frame(W, H), Frame(W, H)
        ph = i / n * 2 * math.pi
        for k, (dx, h, w, lean) in enumerate(tongues_back):
            hh = h * (0.8 + 0.25 * math.sin(ph + k * 2.1))
            flame_tongue(fb, ax + dx, ay - 2, hh, w, lean * 1.5 + math.sin(ph + k) * 1.5, ph + k, ramp)
        for k, (dx, h, w, lean) in enumerate(tongues_front):
            hh = h * (0.75 + 0.35 * math.sin(ph * 2 + k * 1.3))
            flame_tongue(ff, ax + dx, ay, hh, w, lean, ph + k * 2, ramp, ALPHA[1])
        for e in range(4):                         # sparks rising behind
            t = ((i / n) + e / 4) % 1.0
            fb.put(ax + (e - 1.5) * 5 + math.sin(t * 6 + e) * 1.5, ay - 8 - t * 24, "white" if t < 0.5 else "cyan",
                   ALPHA[0] if t < 0.6 else ALPHA[2])
        back.append(fb); front.append(ff)
    save_sheet("chamas_da_alma_back", back)
    save_sheet("chamas_da_alma_front", front)
    register("chamas_da_alma", name="Chamas da Alma", outfit="ashen_exorcist", kind="aura",
             w=W, h=H, anchor=[ax, ay], frames=n, frame_ms=95, layers=["back", "front"], facing="same",
             note="Fogo espiritual azul-claro: línguas de chama subindo atrás e pelos lados do corpo (nunca sobre o rosto) e um anel baixo de chamas nos pés.")


def tecelagem_arcana():
    """Arcane Weaving (Thread Weaver): three luminous threads on tilted orbits round the waist
    and legs (never across the face); each thread is a fine line with a bright comet running
    along it; the part of each orbit behind the body goes in the back layer. 16-frame loop."""
    W, H = 40, 34
    ax, ay = 20, 32
    n = 16
    orbits = [("cyan", "teal", 13, 3.2, 0.22, -6, 1), ("pink", "purple", 11, 2.6, -0.3, -4, -1), ("yellow", "bronze", 15, 3.6, 0.08, -9, 1)]
    back, front = [], []
    for i in range(n):
        fb, ff = Frame(W, H), Frame(W, H)
        for (col, dim, rx, ry, tilt, dy, sense) in orbits:
            cy = ay + dy
            head = (sense * i / n * 2 * math.pi) % (2 * math.pi)
            for s in range(120):
                a = s / 120 * 2 * math.pi
                x = ax + math.cos(a) * rx
                y = cy + math.sin(a) * ry + math.cos(a) * rx * tilt
                behind = math.sin(a) < 0
                d = ((head - a) * sense) % (2 * math.pi)          # distance behind the comet
                if d < 0.25:
                    c, al = "white", ALPHA[0]
                elif d < 1.1:
                    c, al = col, ALPHA[0]
                elif d < 2.0:
                    c, al = dim, ALPHA[1]
                else:
                    continue                                       # no full ring: the comets carry it
                if behind and al == ALPHA[0]:
                    al = ALPHA[1]
                (fb if behind else ff).put(x, y, c, al)
        back.append(fb); front.append(ff)
    save_sheet("tecelagem_arcana_back", back)
    save_sheet("tecelagem_arcana_front", front)
    register("tecelagem_arcana", name="Tecelagem Arcana", outfit="thread_weaver", kind="aura",
             w=W, h=H, anchor=[ax, ay], frames=n, frame_ms=80, layers=["back", "front"], facing="same",
             note="Três fios (ciano, rosa, ouro) em órbitas inclinadas na cintura e nas pernas, cada um com um cometa de luz correndo; passam atrás e na frente do corpo, nunca sobre o rosto.")


# ======================================================================================
# C — wings (true motion: the arm angle and the spread change every frame)
# ======================================================================================

def feather_wing(fr, rx, ry, side, theta, spread, length, glow, alpha=255):
    """An angel's energy wing: an arm from the shoulder (rx, ry) at angle theta (degrees above
    the horizontal, pointing away from the body on `side` -1/+1), with seven primaries hanging
    from it, fanned by `spread` (0 folded .. 1 open). Light core, ice body, sky edge, cyan tips."""
    th = math.radians(theta)
    ex, ey = rx + side * math.cos(th) * length, ry - math.sin(th) * length
    pts = []
    for k in range(7):
        f = (k + 1) / 7
        px_, py_ = rx + (ex - rx) * f, ry + (ey - ry) * f
        # each primary hangs down and out; the outer ones longer, fanned by spread
        ang = th - math.radians(78 + 26 * (1 - f) * spread - 20 * f * spread)
        ln = (5 + 12 * f) * (0.55 + 0.45 * spread)
        tx, ty = px_ + side * math.cos(ang) * ln, py_ - math.sin(ang) * ln
        pts.append((px_, py_, tx, ty, f))
    # the wing's body: one filled shape from the shoulder along the arm and back by the tips
    outline = [(rx, ry), (ex, ey)] + [(tx, ty) for (_, _, tx, ty, _) in reversed(pts)] + [(rx, ry + 3)]
    fr.poly(outline, "ice", min(alpha, ALPHA[1]))
    for (px_, py_, tx, ty, f) in reversed(pts):                 # outer feathers behind inner ones
        fr.line(px_, py_, tx, ty, "sky", min(alpha, ALPHA[1]))
        fr.line(px_ - side, py_ + 1, tx - side, ty, "ice", alpha)
        fr.line(px_ - side, py_ + 1, (px_ + tx) / 2 - side, (py_ + ty) / 2, "white", alpha)
        if glow > 0:
            fr.put(tx, ty, "cyan", alpha)
            if glow > 0.5:
                fr.put(tx, ty + 1, "white", min(alpha, ALPHA[1]))
    fr.line(rx, ry, ex, ey, "white", alpha)                      # the leading edge
    fr.line(rx, ry + 1, ex, ey + 1, "ice", alpha)


def asas_do_arauto():
    """Herald's Wings (Herald): energy wings that unfold from the shoulders (6 frames), then
    beat slowly and pulse (8-frame loop): the arms rise and fall, the primaries fan and close,
    the tips glow in turn. Front: behind the body; back view: in front of it; side: the far
    wing alone, sweeping back."""
    W, H = 64, 44
    ax, ay = 32, 42
    out = {"s": [], "side": []}
    seq = []
    for i in range(6):                                          # unfold
        t = (i + 1) / 6
        seq.append((-60 + 95 * t, 0.15 + 0.85 * t, 0.4 + 15 * t, t > 0.5, ALPHA[2] if t < 0.4 else ALPHA[0]))
    for i in range(8):                                          # beat and pulse
        ph = i / 8 * 2 * math.pi
        seq.append((34 + 14 * math.sin(ph), 0.8 + 0.2 * math.cos(ph), 15.5 + 1.5 * math.sin(ph), 0.5 + 0.5 * math.sin(ph + 1), 255))
    for (theta, spread, length, glow, alpha) in seq:
        fs, fsd = Frame(W, H), Frame(W, H)
        feather_wing(fs, ax - 4, ay - 12, -1, theta, spread, length, float(glow), alpha)
        feather_wing(fs, ax + 3, ay - 12, 1, theta, spread, length, float(glow), alpha)
        feather_wing(fsd, ax - 3, ay - 12, -1, theta - 8, spread, length + 2, float(glow), alpha)
        out["s"].append(fs); out["side"].append(fsd)
    save_sheet("asas_do_arauto", out["s"])
    save_sheet("asas_do_arauto_side", out["side"])
    register("asas_do_arauto", name="Asas do Arauto", outfit="herald", kind="wings",
             w=W, h=H, anchor=[ax, ay], frames=len(seq), frame_ms=110, layers=["main"],
             phases={"enter": [0, 5], "loop": [6, 13]}, facing="wings",
             note="Asas de energia: abrem a partir dos ombros e depois batem devagar e pulsam (braços sobem e descem, penas abrem e fecham, pontas acendem em sequência).")


def bat_wing(fr, rx, ry, side, theta, spread, length, alpha=255):
    """A shadow wing: an arm to the wrist, three finger bones fanned by `spread`, membrane
    filled between them down to a scalloped trailing edge; dark bones, plum/purple membrane,
    a rose rim on the edge."""
    th = math.radians(theta)
    wx, wy = rx + side * math.cos(th) * length * 0.45, ry - math.sin(th) * length * 0.45
    tips = []
    for k in range(3):
        ang = th + math.radians(25 - (35 + 40 * spread) * k / 2)
        ln = length * (0.75 - 0.15 * k)
        tips.append((wx + side * math.cos(ang) * ln, wy - math.sin(ang) * ln))
    anchors = [(rx, ry + 6)] + tips[::-1]
    poly = [(wx, wy)] + tips + [(rx, ry + 6)]
    # membrane: fill triangles (wrist, tip_k, tip_k+1) and (wrist, last tip, body)
    tris = [(poly[0], tips[0], tips[1]), (poly[0], tips[1], tips[2]), (poly[0], tips[2], (rx, ry + 6)), (poly[0], (rx, ry), (rx, ry + 6))]
    for (p0, p1, p2) in tris:
        xs, ys = [p0[0], p1[0], p2[0]], [p0[1], p1[1], p2[1]]
        for y in range(int(min(ys)), int(max(ys)) + 1):
            for x in range(int(min(xs)), int(max(xs)) + 1):
                d = (p1[1] - p2[1]) * (p0[0] - p2[0]) + (p2[0] - p1[0]) * (p0[1] - p2[1])
                if d == 0:
                    continue
                l1 = ((p1[1] - p2[1]) * (x - p2[0]) + (p2[0] - p1[0]) * (y - p2[1])) / d
                l2 = ((p2[1] - p0[1]) * (x - p2[0]) + (p0[0] - p2[0]) * (y - p2[1])) / d
                if l1 >= -0.02 and l2 >= -0.02 and 1 - l1 - l2 >= -0.02:
                    fr.put(x, y, "plum" if (x + y) % 5 else "purple", alpha)
    # scalloped trailing edge between consecutive tips: notch towards the wrist
    for (p1, p2) in zip(tips, tips[1:] + [(rx, ry + 6)]):
        mx, my = (p1[0] + p2[0]) / 2, (p1[1] + p2[1]) / 2
        nx, ny = mx + (wx - mx) * 0.3, my + (wy - my) * 0.3
        for (qa, qb) in ((p1, (nx, ny)), ((nx, ny), p2)):
            fr.line(qa[0], qa[1], qb[0], qb[1], "rose", alpha)
        for y in range(int(min(ny, my)), int(max(ny, my)) + 1):
            pass
    # bones on top
    fr.line(rx, ry, wx, wy, "night", alpha)
    for (tx, ty) in tips:
        fr.line(wx, wy, tx, ty, "black", alpha)
    fr.put(wx, wy, "pink", alpha)


def smoke(fr, cx, cy, t, seed, spread=10, count=26):
    r = rnd(seed)
    for k in range(count):
        a = r.random() * 2 * math.pi
        d = spread * (0.3 + 0.7 * r.random()) * t
        x, y = cx + math.cos(a) * d, cy - abs(math.sin(a)) * d * 0.8 - t * 4
        fr.put(x, y, "night" if k % 3 else "plum", ALPHA[1] if t < 0.6 else ALPHA[2])


def asas_do_abismo():
    """Abyss Wings (Patchwork Knight): every few seconds a dark smoke seeps from the shoulders,
    torn bat-like wings unfold out of it, give one great beat, fold and dissolve back into
    smoke. 23 frames: seep 0-2, unfold 3-8, beat 9-12, hold 13-14, fold 15-18, dissolve 19-22."""
    W, H = 64, 44
    ax, ay = 32, 42
    rx_l, rx_r, ry = ax - 4, ax + 3, ay - 11
    plan = []
    for i in range(3):
        plan.append(("smoke", (i + 1) / 3))
    for i in range(6):
        t = (i + 1) / 6
        plan.append(("wing", (-60 + 85 * t, 0.2 + 0.8 * t, 6 + 14 * t)))
    for th in (40, 55, 10, -10):
        plan.append(("wing", (th, 1.0 if th > 0 else 0.7, 20)))
    plan += [("wing", (25, 1.0, 20))] * 2
    for i in range(4):
        t = (i + 1) / 4
        plan.append(("wing", (25 - 80 * t, 1.0 - 0.8 * t, 20 - 12 * t)))
    for i in range(4):
        plan.append(("gone", (i + 1) / 4))
    sheets = {"s": [], "side": []}
    for k, (kind, v) in enumerate(plan):
        fs, fsd = Frame(W, H), Frame(W, H)
        if kind == "smoke":
            smoke(fs, ax, ry, v, 7); smoke(fsd, ax - 3, ry, v, 7)
        elif kind == "wing":
            th, sp, ln = v
            bat_wing(fs, rx_l, ry, -1, th, sp, ln)
            bat_wing(fs, rx_r, ry, 1, th, sp, ln)
            bat_wing(fsd, ax - 3, ry, -1, th - 6, sp, ln + 2)
        else:
            th, sp, ln = -55, 0.2, 8
            for f_, rx_, sd in ((fs, rx_l, -1), (fs, rx_r, 1), (fsd, ax - 3, -1)):
                g = Frame(W, H)
                bat_wing(g, rx_, ry, sd, th, sp, ln)
                dissolve(g, v, 11 + k, drift=(0, -8), palette_fade="plum")
                f_.px.update(g.px)
            smoke(fs, ax, ry, 1 - v * 0.5, 9, count=14); smoke(fsd, ax - 3, ry, 1 - v * 0.5, 9, count=10)
        sheets["s"].append(fs); sheets["side"].append(fsd)
    save_sheet("asas_do_abismo", sheets["s"])
    save_sheet("asas_do_abismo_side", sheets["side"])
    register("asas_do_abismo", name="Asas do Abismo", outfit="patchwork_knight", kind="wings",
             w=W, h=H, anchor=[ax, ay], frames=len(plan), frame_ms=90, layers=["main"],
             phases={"enter": [0, 8], "action": [9, 12], "hold": [13, 14], "exit": [15, 22]},
             interval_s=7.0, facing="wings",
             note="Asas de morcego rasgadas, de sombra: a cada poucos segundos uma fumaça escura sai dos ombros, as asas abrem, dão uma batida forte, fecham e se desfazem em fumaça.")


# ======================================================================================
# B — periodic manifestations
# ======================================================================================

def mirror(rows):
    """Front-view figures are drawn as the left half plus the centre column, then mirrored."""
    return [r + r[-2::-1] for r in rows]


def manifestation(fid, name, outfit, W, H, ax, ay, poses, plan, pal, note, frame_ms=95, interval=8.0,
                  extra=None, drift=(0, -8), fade="ice", flip_side=True):
    """Build a manifestation from hand-drawn poses and a plan of steps:
       ("energy", t)       wisps rising from the character
       ("form", pose, t)   the pose materialises from the bottom (dithered)
       ("pose", pose)      fully shown
       ("gone", pose, t)   dissolving into drifting pixels
    `extra(frame, step_index, step)` may add per-frame details (a howl, embers, sparks)."""
    frames = []
    for k, step in enumerate(plan):
        fr = Frame(W, H)
        kind = step[0]
        if kind == "energy":
            t = step[1]
            r = rnd(100 + k)
            for e in range(int(10 + 14 * t)):
                x = ax + (r.random() - 0.5) * 12
                y = ay - 4 - r.random() * 18 * t
                fr.put(x, y, pal.get("energy", "white"), ALPHA[0] if r.random() < 0.4 else ALPHA[1])
        else:
            pose = poses[step[1]]
            g = Frame(W, H)
            g.grid(pose["x"], pose["y"], pose["rows"], pal, pose.get("a", 255))
            if kind == "form":
                reveal(g, step[2], 200 + k)
            elif kind == "gone":
                dissolve(g, step[2], 300 + k, drift=drift, palette_fade=fade)
            fr.px.update(g.px)
        if extra:
            extra(fr, k, step)
        frames.append(fr)
    save_sheet(fid, frames)
    enter = next(i for i, st in enumerate(plan) if st[0] == "pose")
    exit_ = next(i for i, st in enumerate(plan) if st[0] == "gone")
    register(fid, name=name, outfit=outfit, kind="manifestation", w=W, h=H, anchor=[ax, ay], frames=len(plan),
             frame_ms=frame_ms, layers=["main"], phases={"enter": [0, enter - 1], "action": [enter, exit_ - 1], "exit": [exit_, len(plan) - 1]},
             interval_s=interval, facing="mirror" if flip_side else "same", note=note)


WOLF_A = [
    "........................i.i.....",
    "........................wiwi....",
    ".......................iwwwwi...",
    "......................iwwcwwwww.",
    ".ss...................iwwwwwwwwb",
    "sis..iiiiiiiiiiiiiiiiwwwwwwss...",
    ".sii.iwwwwwwwwwwwwwwwwwwwws.....",
    "..siiwwwwwwwwwwwwwwwwwwwwis.....",
    "...iwwwwwwwwwwwwwwwwwwwwis......",
    "....iiwwwwwwwwwwwwwwwwwis.......",
    "....siiiiiiiiiiiiiiiiiis........",
    ".....sii.sis.....sii.sis........",
    ".....si..si......si..si.........",
    ".....si..si......si..si.........",
    ".....ss..ss......ss..ss.........",
]
WOLF_B = [
    ".........................ww.....",
    "........................iwwb....",
    ".......................iwwws....",
    "......................iwwwws....",
    ".......................iwcw.....",
    ".ss..................iwwwwi.....",
    "sis..iiiiiiiiiiiiiiiiwwwws......",
    ".sii.iwwwwwwwwwwwwwwwwwws.......",
    "..siiwwwwwwwwwwwwwwwwwwis.......",
    "...iwwwwwwwwwwwwwwwwwwis........",
    "....siiiiiiiiiiiiiiiiis.........",
    ".....sii.sis.....sii.sis........",
    ".....si..si......si..si.........",
    ".....si..si......si..si.........",
    ".....ss..ss......ss..ss.........",
]


def lobo_ancestral():
    """Ancestral Wolf (Huntsman): a pale wolf spirit rises out of mist behind the hunter, lifts
    its head and howls without a sound (rings open from its muzzle), then breaks into motes."""
    W, H, ax, ay = 48, 32, 24, 30
    pal = {"w": "white", "i": "ice", "s": "sky", "b": "blue", "c": "cyan", "energy": "ice"}
    poses = {"A": {"x": 6, "y": 12, "rows": WOLF_A, "a": ALPHA[1]}, "B": {"x": 6, "y": 11, "rows": WOLF_B, "a": ALPHA[1]}}
    plan = [("energy", .3), ("energy", .7), ("energy", 1.0), ("form", "A", .3), ("form", "A", .6), ("form", "A", .85),
            ("pose", "A"), ("pose", "A"), ("pose", "B"), ("pose", "B"), ("pose", "B"), ("pose", "B"), ("pose", "B"),
            ("pose", "A"), ("gone", "A", .2), ("gone", "A", .4), ("gone", "A", .6), ("gone", "A", .8), ("gone", "A", 1.0)]

    def howl(fr, k, step):
        if step[0] == "pose" and step[1] == "B":
            n = k - 8                                    # 0..4: rings open from the muzzle
            for r in range(3):
                rad = 2 + n + r * 3
                if rad > 13:
                    continue
                for a in range(-50, 51, 10):
                    t = math.radians(a - 60)
                    fr.put(6 + 26 + math.cos(t) * rad, 11 + 1 + math.sin(t) * rad, "cyan" if r == 0 else "sky",
                           ALPHA[1] if r == 0 else ALPHA[2])
    manifestation("lobo_ancestral", "Lobo Ancestral", "huntsman", W, H, ax, ay, poses, plan, pal,
                  "Um lobo espiritual pálido surge da névoa atrás do caçador, ergue a cabeça e uiva sem som (anéis saem do focinho), depois se desfaz em partículas.",
                  extra=howl, interval=9.0)


KNIGHT_A = [   # the ghost knight leaning on his planted sword (front view)
    "..........iiiii...........",
    ".........iwwwwwi..........",
    ".........iwwwwwi..........",
    ".........innnnni..........",
    ".........incwcni..........",
    ".........iwwwwwi..........",
    "..........iwwwi...........",
    "....iiiiiiswwwsiiiiii.....",
    "...iwwwwisiwwwisiwwwwi....",
    "...iwwwisiiwwwiisiwwwi....",
    "....isi.siwwwwwis.isi.....",
    "....isi.siwwwwwis.isi.....",
    ".....si.siwwwwwis.is......",
    ".....si.siwwwwwis.is......",
    "......sisiwwwwwisis.......",
    ".......sswwwwwwwss........",
    "..........snwns...........",
    ".........sinnnis..........",
    "...........iwi............",
    "..........siwis...........",
    "..........siwis...........",
    ".........s.iwi.s..........",
    "........s..iwi..s.........",
    ".......s...iwi...s........",
    "...........iwi............",
    "...........iwi............",
    "............w.............",
    "............s.............",
]
KNIGHT_B = [   # ... and lifting it high overhead
    "............w.............",
    "...........iwi............",
    "...........iwi............",
    "...........iwi............",
    "...........iwi............",
    "...........iwi............",
    ".........sinnnis..........",
    "..........snwns...........",
    ".........ssiwiss..........",
    "........s.iiiii.s.........",
    ".......s.iwwwwwi.s........",
    ".......s.iwwwwwi.s........",
    "......s..innnnni..s.......",
    "......s..incwcni..s.......",
    ".....is..iwwwwwi..si......",
    ".....is...iwwwi...si......",
    "....iiiiiiswwwsiiiiii.....",
    "...iwwwwisiwwwisiwwwwi....",
    "...iwwwisiiwwwiisiwwwi....",
    "....iii..siwwwis..iii.....",
    ".........siwwwis..........",
    ".........siwwwis..........",
    "........s.iwwwi.s.........",
    ".......s...iwi...s........",
    "......s....iwi....s.......",
    "...........isi............",
    "............s.............",
    "..........................",
]


def sentinela_fantasma():
    """Phantom Sentinel (Frostfen Wyrmslayer): the ghost of an old slayer rises behind him out of
    frost mist, leaning on his planted sword, then lifts it high overhead (the blade flashes),
    holds, and fades back into snow motes."""
    W, H, ax, ay = 40, 48, 20, 46
    pal = {"w": "white", "i": "ice", "s": "sky", "n": "navy", "c": "cyan", "energy": "ice"}
    poses = {"A": {"x": 7, "y": 17, "rows": KNIGHT_A, "a": ALPHA[1]}, "B": {"x": 7, "y": 8, "rows": KNIGHT_B, "a": ALPHA[1]}}
    plan = [("energy", .3), ("energy", .7), ("energy", 1.0), ("form", "A", .3), ("form", "A", .55), ("form", "A", .8),
            ("pose", "A"), ("pose", "A"), ("pose", "A"), ("pose", "B"), ("pose", "B"), ("pose", "B"), ("pose", "B"),
            ("pose", "B"), ("gone", "B", .2), ("gone", "B", .4), ("gone", "B", .6), ("gone", "B", .8), ("gone", "B", 1.0)]

    def flash(fr, k, step):
        if step[0] == "pose" and step[1] == "B" and k in (9, 10):
            cx, cy = 7 + 12, 8
            for d in range(1, 4 + (k - 9) * 2):
                for (dx, dy) in ((d, 0), (-d, 0), (0, -d), (0, d)):
                    fr.put(cx + dx, cy + dy, "white" if d < 3 else "cyan", ALPHA[0] if d < 3 else ALPHA[2])
    manifestation("sentinela_fantasma", "Sentinela Fantasma", "wyrmslayer", W, H, ax, ay, poses, plan, pal,
                  "O fantasma de um antigo caçador de wyrms surge da névoa gelada apoiado na espada fincada, ergue-a acima da cabeça (a lâmina brilha), mantém e se desfaz em flocos.",
                  extra=flash, interval=10.0, flip_side=False)


AVATAR_A = mirror([   # horned war-spirit, arms crossed (left half + centre column)
    "......r..........",
    ".....rR..........",
    ".....RR..........",
    "......RR.......kk",
    ".......RRk...kkRR",
    "........RRkkkRRRR",
    ".........kRRRRRRR",
    ".........kRRRkkkk",
    ".........kRRykRRR",
    ".........kRRRRRRR",
    "..........kRRRkoo",
    "...kkkkkk..kRRRRR",
    "..kRRRRRRkkkkRRRR",
    ".kRRrrRRRRRRRRRRR",
    ".kRrRRRRRRRRRRRRR",
    ".kRRRRkkkkkkkkkkk",
    ".kRRRRkrRRRRRRRRR",
    "..kRRRkRRRRRRRRRR",
    "..kRRRRkkkkkkkkkk",
    "...kRRRRRRRRRRRRR",
    "...kRRRRRRRRRRRRR",
    "....kRRRRRRRRRRRR",
    "....kRRRRRRRRRRRR",
    ".....oRRoRRRoRRRR",
    "......o..o...o...",
])
AVATAR_B = mirror([   # ... both fists thrown up, roaring
    "..kk.r...........",
    ".kRRkrR..........",
    ".kRRkRR..........",
    "..kRk.RR.......kk",
    "..kRk..RRk...kkRR",
    "..kRk...RRkkkRRRR",
    "..kRRk...kRRRRRRR",
    "...kRk...kRRRkkkk",
    "...kRRk..kRRykRRR",
    "....kRk..kRRRRRRR",
    "....kRRk..kRRkooo",
    ".....kRRkkkRRkooo",
    "......kRRRRRRRRRR",
    ".....kRRRRRRRRRRR",
    ".....kRRrRRRRRRRR",
    ".....kRRRRRRRRRRR",
    "......kRRRRRRRRRR",
    "......kRRRRRRRRRR",
    "......kRRRRRRRRRR",
    ".....kRRRRRRRRRRR",
    ".....kRRRRRRRRRRR",
    "....kRRRRRRRRRRRR",
    "....kRRRRRRRRRRRR",
    ".....oRRoRRRoRRRR",
    "......o..o...o...",
])


def avatar_carmesim():
    """Crimson Avatar (Tusk Raider): a towering red war-spirit rises out of a column of embers
    behind the raider: horned, eyes burning gold, arms crossed; it throws both fists up and
    roars (the mouth opens, the eyes flare), then burns away into rising embers."""
    W, H, ax, ay = 48, 56, 24, 54
    pal = {"R": "crimson", "r": "rose", "k": "orange", "y": "white", "o": "yellow", "energy": "orange"}   # a burning rim: reads on dark and brown ground
    poses = {"A": {"x": 7, "y": 21, "rows": AVATAR_A, "a": ALPHA[1]}, "B": {"x": 7, "y": 21, "rows": AVATAR_B, "a": ALPHA[1]}}
    plan = [("energy", .4), ("energy", .8), ("energy", 1.0), ("form", "A", .3), ("form", "A", .55), ("form", "A", .8),
            ("pose", "A"), ("pose", "A"), ("pose", "B"), ("pose", "B"), ("pose", "B"), ("pose", "B"), ("pose", "A"),
            ("gone", "A", .2), ("gone", "A", .4), ("gone", "A", .6), ("gone", "A", .8), ("gone", "A", 1.0)]

    def embers(fr, k, step):
        r = rnd(500 + k)
        for e in range(8 if step[0] != "energy" else 0):
            t = ((k * 0.13) + e / 8) % 1.0
            fr.put(5 + 4 + r.random() * 30, 52 - t * 40, "orange" if e % 2 else "yellow", ALPHA[1] if t < 0.5 else ALPHA[2])
        if step[0] == "pose" and step[1] == "B" and k in (8, 9):
            for (x, y) in ((7 + 12, 29), (7 + 20, 29)):  # the eyes flare
                for dx in (-1, 1):
                    fr.put(x + dx, y, "yellow", ALPHA[0])
    manifestation("avatar_carmesim", "Avatar Carmesim", "tusk_raider", W, H, ax, ay, poses, plan, pal,
                  "Um espírito de guerra vermelho e imponente surge de uma coluna de brasas atrás do saqueador: chifres, olhos dourados, braços cruzados; ergue os punhos e ruge, depois queima em brasas.",
                  extra=embers, interval=10.0, drift=(0, -10), fade="orange", flip_side=False)


STAG = mirror([
    "..l.........",
    "..L..l......",
    "..L.lL......",
    ".lLLL....l..",
    "..LL....lL..",
    "...LL..LL...",
    "....LLLL....",
    "......LL..bb",
    "......bbbbgg",
    ".....bggggGG",
    ".....bgGGGGG",
    "......bgGyGG",
    "......bgGGGG",
    ".......bgGGG",
    ".......bggGG",
    "........bggg",
    "........bggb",
    ".........bbb",
])


def espirito_da_floresta():
    """Forest Spirit (Grove Keeper): roots and vines spiral up behind the keeper and a stag's head
    of bark and moss grows out of them, antlers of living branches; the antlers burst into leaf
    and blossom, then the leaves blow away and the spirit sinks back into the ground."""
    W, H, ax, ay = 48, 48, 24, 46
    pal = {"g": "green", "G": "olive", "b": "brown", "L": "umber", "l": "lime", "y": "yellow", "energy": "lime"}
    poses = {"A": {"x": 13, "y": 11, "rows": STAG, "a": ALPHA[0]}}
    plan = [("energy", .4), ("energy", .8), ("energy", 1.0), ("form", "A", .3), ("form", "A", .55), ("form", "A", .8),
            ("pose", "A"), ("pose", "A"), ("pose", "A"), ("pose", "A"), ("pose", "A"), ("pose", "A"), ("pose", "A"),
            ("gone", "A", .2), ("gone", "A", .4), ("gone", "A", .6), ("gone", "A", .8), ("gone", "A", 1.0)]

    def vines(fr, k, step):
        grow = min(1.0, k / 6)
        for side in (-1, 1):                              # two vines spiral up from the feet to the head
            for s_ in range(int(40 * grow)):
                t = s_ / 40
                x = ax + side * (7 + 3 * math.sin(t * 9 + side)) * (1 - t * 0.4)
                y = ay - 2 - t * 26
                fr.put(x, y, "olive" if s_ % 3 else "green", ALPHA[1] if step[0] != "gone" else ALPHA[2])
                if s_ % 7 == 3:
                    fr.put(x + side, y, "lime", ALPHA[1])
        if step[0] == "pose" and k >= 8:                  # blossoms and new leaves on the antlers
            r = rnd(42)
            for e in range(min(12, (k - 7) * 3)):
                x = 13 + r.random() * 23
                y = 11 + r.random() * 7
                fr.put(x, y, "pink" if e % 3 == 0 else "lime", ALPHA[0])
        if step[0] == "gone":                             # leaves blown sideways
            r = rnd(77 + k)
            for e in range(16):
                fr.put(ax + (r.random() - 0.3) * 30 + step[2] * 12, 10 + r.random() * 28 + step[2] * 6, "lime" if e % 2 else "green", ALPHA[1])
    manifestation("espirito_da_floresta", "Espírito da Floresta", "grove_keeper", W, H, ax, ay, poses, plan, pal,
                  "Raízes e vinhas sobem em espiral atrás da guardiã e delas cresce uma cabeça de cervo de casca e musgo com galhadas de galhos vivos; as galhadas brotam folhas e flores, as folhas voam e o espírito volta para a terra.",
                  extra=vines, interval=10.0, drift=(5, -3), fade="green", flip_side=False)


def guardiao_das_cordas():
    """Guardian of the Strings (Needlebearer): golden threads shoot up from the bearer's back and
    weave a tall faceless figure of thread (a spool for a head, long arms), which pulls a cradle
    of threads taut between its hands, then the threads loosen and drift away."""
    W, H, ax, ay = 48, 56, 24, 54
    plan = ["rise"] * 4 + ["weave"] * 4 + ["pull"] * 6 + ["hold"] * 2 + ["fray"] * 6
    frames = []
    figure = [  # polylines of the thread figure (x, y), from the bearer's back upward
        [(24, 46), (22, 36), (21, 26), (20, 18)], [(24, 46), (26, 36), (27, 26), (28, 18)],     # body
        [(20, 18), (24, 14), (28, 18)],                                                          # shoulders
        [(21, 18), (14, 22), (9, 28)], [(27, 18), (34, 22), (39, 28)],                          # arms
        [(24, 14), (24, 11)],                                                                    # neck
    ]
    spool = [(20, 5), (28, 5), (20, 11), (28, 11)]
    for k, ph in enumerate(plan):
        fr = Frame(W, H)
        i = plan[:k].count(ph)
        n = plan.count(ph)
        t = (i + 1) / n
        grow = {"rise": 0.35 * t, "weave": 0.35 + 0.65 * t}.get(ph, 1.0)
        arm_open = {"pull": t, "hold": 1.0, "fray": 1.0}.get(ph, 0.0)
        fray = t if ph == "fray" else 0.0
        r = rnd(900 + k)
        lines = [list(l) for l in figure]
        # the arms pull apart: hands move outward and up
        lines[3][-1] = (9 - 4 * arm_open, 28 - 6 * arm_open)
        lines[4][-1] = (39 + 4 * arm_open, 28 - 6 * arm_open)
        for l in lines:
            total = sum(math.dist(a, b) for a, b in zip(l, l[1:]))
            done = 0
            for a, b in zip(l, l[1:]):
                seg = math.dist(a, b)
                steps = int(seg * 2)
                for s_ in range(steps):
                    f = (done + seg * s_ / steps) / total
                    if f > grow:
                        break
                    if fray and r.random() < fray:
                        continue
                    x = a[0] + (b[0] - a[0]) * s_ / steps + (r.random() - .5) * fray * 6
                    y = a[1] + (b[1] - a[1]) * s_ / steps - fray * 8 * r.random()
                    fr.put(x, y, "yellow" if (s_ + k) % 5 else "white", ALPHA[0] if not fray else ALPHA[1])
                done += seg
        if grow > 0.8:                                    # the spool head
            for (x, y) in spool:
                if not fray or r.random() > fray:
                    fr.put(x, y, "orange")
            for y in range(6, 11):
                if not fray or r.random() > fray:
                    fr.line(20, y, 28, y, "yellow" if y % 2 else "bronze", ALPHA[0] if not fray else ALPHA[2])
        if arm_open > 0:                                  # the cradle of threads between the hands
            hl, hr = lines[3][-1], lines[4][-1]
            for c in range(4):
                yy = hl[1] + (c - 1.5) * 2.5
                pts = [(hl[0], yy), (24, yy + (6 if c % 2 else -6) * arm_open), (hr[0], yy)]
                for a, b in zip(pts, pts[1:]):
                    for s_ in range(int(math.dist(a, b) * 2)):
                        u = s_ / max(1, int(math.dist(a, b) * 2))
                        if fray and r.random() < fray * 1.2:
                            continue
                        fr.put(a[0] + (b[0] - a[0]) * u, a[1] + (b[1] - a[1]) * u - fray * 6 * r.random(),
                               "cyan" if c % 2 else "yellow", ALPHA[1])
        if ph == "rise":                                  # threads shooting up from the back
            for e in range(6):
                x = 24 + (e - 2.5) * 1.5
                for y in range(int(46 - 30 * t), 46):
                    if (y + e) % 3:
                        fr.put(x + math.sin(y * 0.4 + e) * 1.2, y, "yellow", ALPHA[1])
        frames.append(fr)
    save_sheet("guardiao_das_cordas", frames)
    register("guardiao_das_cordas", name="Guardião das Cordas", outfit="needlebearer", kind="manifestation",
             w=W, h=H, anchor=[ax, ay], frames=len(plan), frame_ms=95, layers=["main"],
             phases={"enter": [0, 7], "action": [8, 15], "exit": [16, 21]}, interval_s=11.0, facing="same",
             note="Fios dourados saem das costas e tecem uma figura alta, sem rosto, de fio (um carretel por cabeça); ela estica um berço de fios entre as mãos e depois os fios se soltam e vão embora.")


def body_sheet(outfit, view="s"):
    """The outfit's round-two proposal sheet (design/outfit_studio_r2), frame 0..7 of a view."""
    suf = {"s": "_s", "side": "", "n": "_n"}[view]
    for kind in ("concept", "refined"):
        p = os.path.join(ROOT, "design", "outfit_studio_r2", kind, outfit, "outfit_%s%s.png" % (outfit, suf))
        if os.path.exists(p):
            return Image.open(p).convert("RGBA")
    return None


def preview(fid, sc=5, view="s", step=1):
    """Frames of an effect composited with the outfit's body (back layer, body, front layer)."""
    m = MANIFEST[fid]
    W, H, n = m["w"], m["h"], m["frames"]
    ax, ay = m["anchor"]
    layers = m.get("layers", ["main"])
    sheets = {l: Image.open(os.path.join(OUT, "sheets", "%s%s.png" % (fid, "" if l == "main" else "_" + l))).convert("RGBA") for l in layers}
    body = body_sheet(m["outfit"], view)
    idx = list(range(0, n, step))
    out = Image.new("RGBA", (len(idx) * (W * sc + 6), H * sc), (34, 32, 44, 255))
    for j, i in enumerate(idx):
        fr = Image.new("RGBA", (W, H), (34, 32, 44, 255))
        for l in layers:
            if l in ("back", "main"):
                fr.alpha_composite(sheets[l].crop((i * W, 0, i * W + W, H)))
        if body:
            fr.alpha_composite(body.crop((0, 0, 16, 16)), (ax - 8, ay - 15))
        if "front" in layers:
            fr.alpha_composite(sheets["front"].crop((i * W, 0, i * W + W, H)))
        out.paste(fr.resize((W * sc, H * sc), Image.NEAREST), (j * (W * sc + 6), 0))
    os.makedirs(os.path.join(OUT, "previews"), exist_ok=True)
    out.save(os.path.join(OUT, "previews", "%s_strip.png" % fid))


def build():
    coroa_espectral()
    chamas_da_alma()
    tecelagem_arcana()
    asas_do_arauto()
    asas_do_abismo()
    lobo_ancestral()
    sentinela_fantasma()
    avatar_carmesim()
    espirito_da_floresta()
    guardiao_das_cordas()
    os.makedirs(OUT, exist_ok=True)
    json.dump(MANIFEST, open(os.path.join(OUT, "manifest.json"), "w", encoding="utf-8"), indent=1, ensure_ascii=False)
    for fid in MANIFEST:
        preview(fid, step=max(1, MANIFEST[fid]["frames"] // 8))
    print("effects:", ", ".join(MANIFEST))


if __name__ == "__main__":
    build()
