"""Wing anatomy boards (D-092 wings review): the wings composed on real outfits in the four
facings, exactly as the client layers them (CosmeticFx "views"), enlarged, with the anatomy
marked: head, shoulders, torso, the attachment point, the wing root, rest and open poses.

    python tools/art/wings_anatomy_board.py <fx_dir> <out_dir> [label]

<fx_dir> is a cosmetic sheet folder with a manifest.json (design/cosmetic_fx_v2, or an
export of the first version for the before/after)."""
import json
import os
import sys

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
try:
    FONT = ImageFont.truetype("arial.ttf", 13)
    SMALL = ImageFont.truetype("arial.ttf", 11)
except OSError:
    FONT = SMALL = ImageFont.load_default()
BG = (34, 32, 44, 255)
INK = (235, 235, 240)
VIEWS = [("s", "frente"), ("n", "costas"), ("e", "lado (direita)"), ("w", "lado (esquerda)")]


def body(outfit, view, frame=0):
    suf = {"s": "_s", "n": "_n", "e": "", "w": ""}[view]
    for kind in ("concept", "refined"):
        p = os.path.join(ROOT, "design", "outfit_studio_r2", kind, outfit, "outfit_%s%s.png" % (outfit, suf))
        if os.path.exists(p):
            im = Image.open(p).convert("RGBA").crop((frame * 16, 0, frame * 16 + 16, 16))
            return im.transpose(Image.FLIP_LEFT_RIGHT) if view == "w" else im
    p = os.path.join(ROOT, "assets", "characters", "%s%s.png" % (outfit, suf))
    im = Image.open(p).convert("RGBA").crop((frame * 16, 0, frame * 16 + 16, 16))
    return im.transpose(Image.FLIP_LEFT_RIGHT) if view == "w" else im


def layers_for(m, view):
    """Which sheet goes behind / in front of the body in this facing (CosmeticFx's rule)."""
    v = m.get("views")
    if v:
        d = v.get("e" if view in ("e", "w") else view, {})
        return d.get("back", ""), d.get("front", "")
    # first version: the front sheet everywhere, in front of the body from behind, a side sheet
    if view == "n":
        return "", "main"
    if view in ("e", "w"):
        return "side", ""
    return "main", ""


def sheet(fx, fid, key):
    p = os.path.join(fx, "sheets", fid + ("" if key == "main" else "_" + key) + ".png")
    return Image.open(p).convert("RGBA") if os.path.exists(p) else None


def compose(fx, m, fid, view, frame, outfit, body_frame=0, bg=BG):
    W, H = m["w"], m["h"]
    ax, ay = m["anchor"]
    back, front = layers_for(m, view)
    fr = Image.new("RGBA", (W, H), bg)
    flip = view == "w"
    for key in (back,):
        if key:
            sh = sheet(fx, fid, key)
            if sh:
                c = sh.crop((frame * W, 0, frame * W + W, H))
                fr.alpha_composite(c.transpose(Image.FLIP_LEFT_RIGHT) if flip else c)
    bx = (W - ax) - 8 if flip else ax - 8
    fr.alpha_composite(body(outfit, view, body_frame), (bx, ay - 15))
    if front:
        sh = sheet(fx, fid, front)
        if sh:
            c = sh.crop((frame * W, 0, frame * W + W, H))
            fr.alpha_composite(c.transpose(Image.FLIP_LEFT_RIGHT) if flip else c)
    return fr, bx, ay - 15


def annotate(img, sc, bx, by, m, view, label):
    """Marks on an enlarged composition: head box, shoulder line, torso, attachment points."""
    d = ImageDraw.Draw(img)
    X = lambda x: x * sc
    # head rows 0-8, torso rows 9-12 of the 16 px body
    d.rectangle((X(bx), X(by), X(bx + 16) - 1, X(by + 9) - 1), outline=(255, 210, 90), width=1)
    d.rectangle((X(bx), X(by + 9), X(bx + 16) - 1, X(by + 13) - 1), outline=(120, 220, 255), width=1)
    d.line((X(bx - 3), X(by + 9), X(bx + 19), X(by + 9)), fill=(255, 120, 200), width=1)
    att = m.get("attach")
    pts = []
    if att:
        if view == "s":
            pts = att["s"]
        elif view == "n":
            pts = att["n"]
        else:
            pts = [att["e_near"], att["e_far"]]
            if view == "w":
                pts = [(15 - x, y) for x, y in pts]
    for (px, py) in pts:
        cx, cy = X(bx + px + 0.5), X(by + py + 0.5)
        d.ellipse((cx - 5, cy - 5, cx + 5, cy + 5), outline=(255, 70, 70), width=2)
        d.line((cx - 8, cy, cx + 8, cy), fill=(255, 70, 70))
        d.line((cx, cy - 8, cx, cy + 8), fill=(255, 70, 70))
    d.text((4, 2), label, fill=INK, font=SMALL)


def legend(w):
    im = Image.new("RGBA", (w, 22), (20, 19, 27, 255))
    d = ImageDraw.Draw(im)
    x = 6
    for col, t in [((255, 210, 90), "cabeça (linhas 0-8)"), ((120, 220, 255), "tronco (9-12)"), ((255, 120, 200), "linha dos ombros (9)"),
                   ((255, 70, 70), "ponto de fixação = raiz da asa")]:
        d.rectangle((x, 6, x + 10, 16), outline=col, width=2)
        d.text((x + 15, 4), t, fill=INK, font=SMALL)
        x += 30 + int(d.textlength(t, font=SMALL))
    return im


def pose_frames(m):
    ph = m.get("phases", {})
    rest = ph["enter"][0] + (1 if "prep" not in ph else 0)
    if "loop" in ph:
        a, b = ph["loop"]
        return [("repouso (dobradas)", ph["enter"][0] + 2), ("abrindo", (ph["enter"][0] + ph["enter"][1]) // 2),
                ("aberta (baixo)", a), ("aberta (alto)", a + 6), ("recolhendo", ph["exit"][0] + 3)]
    a, b = ph["enter"]
    return [("repouso (dobradas)", a), ("abrindo", (a + b) // 2), ("aberta", ph["anticipation"][1]),
            ("batida", ph["action"][1]), ("recolhendo", ph["exit"][0] + 2)]


def board(fx, fid, outfit, out_png, sc=6, title=""):
    man = json.load(open(os.path.join(fx, "manifest.json"), encoding="utf-8"))
    m = man[fid]
    poses = pose_frames(m)
    W, H = m["w"], m["h"]
    cw, ch = W * sc + 8, H * sc + 8
    head = 30
    img = Image.new("RGBA", (len(poses) * cw + 8, head + len(VIEWS) * ch + 26), (20, 19, 27, 255))
    d = ImageDraw.Draw(img)
    d.text((8, 6), title or m["name"], fill=INK, font=FONT)
    for r, (view, vname) in enumerate(VIEWS):
        for c, (pname, f) in enumerate(poses):
            comp, bx, by = compose(fx, m, fid, view, f, outfit)
            big = comp.resize((W * sc, H * sc), Image.NEAREST)
            annotate(big, sc, bx, by, m, view, "%s · %s · quadro %d" % (vname, pname, f))
            img.paste(big, (8 + c * cw, head + r * ch))
    img.paste(legend(img.width), (0, img.height - 24))
    img.save(out_png)


def strip_real(fx, fid, outfit, out_png, view="s", sc=2):
    """The whole animation in one facing at the game's 2x, unannotated (to judge it as a player)."""
    man = json.load(open(os.path.join(fx, "manifest.json"), encoding="utf-8"))
    m = man[fid]
    W, H = m["w"], m["h"]
    n = m["frames"]
    img = Image.new("RGBA", (min(n, 10) * (W * sc + 4), ((n + 9) // 10) * (H * sc + 4)), (20, 19, 27, 255))
    for i in range(n):
        comp, _, _ = compose(fx, m, fid, view, i, outfit)
        img.paste(comp.resize((W * sc, H * sc), Image.NEAREST), ((i % 10) * (W * sc + 4), (i // 10) * (H * sc + 4)))
    img.save(out_png)


if __name__ == "__main__":
    fx, out = sys.argv[1], sys.argv[2]
    label = sys.argv[3] if len(sys.argv) > 3 else ""
    os.makedirs(out, exist_ok=True)
    for fid, outfit in (("asas_do_arauto", "herald"), ("asas_do_abismo", "patchwork_knight")):
        board(fx, fid, outfit, os.path.join(out, "%s_ancoragem%s.png" % (fid, label)), title="%s %s" % (fid, label))
        for v in ("s", "n", "e", "w"):
            strip_real(fx, fid, outfit, os.path.join(out, "%s_%s_quadros%s.png" % (fid, v, label)), v)
    print("boards:", out)
