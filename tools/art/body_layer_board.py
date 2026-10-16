"""Body-cosmetic layer boards (D-092 layer review): every cosmetic composed on real outfits in
the four facings with the game's own layer plan (CosmeticFx.layer_plan, mirrored here), the
front sheet's body cap applied, and the anatomy marked: 16x16 sprite box, head (rows 0-8), torso
(rows 9-12), feet, the effect's anchor and bounds, wing attachment points, the layer class.

    python tools/art/body_layer_board.py <fx_dir> <out_dir> [ids...]"""
import json
import os
import sys

from PIL import Image, ImageDraw, ImageFont

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import wings_anatomy_board as WB                     # noqa: E402

try:
    FONT = ImageFont.truetype("arial.ttf", 12)
except OSError:
    FONT = ImageFont.load_default()
INK = (235, 235, 240)
FRONT_BODY_ALPHA = 0.55
OUTFITS = ["warrior", "archer", "mage", "cleric", "huntsman", "warden", "thread_weaver", "herald"]
DIRS = [("s", "frente"), ("n", "costas"), ("e", "direita"), ("w", "esquerda")]


def plan(m, d):
    """CosmeticFx.layer_plan, mirrored (keep them identical)."""
    cls = m.get("layer_class", "around_body")
    facing = "e" if d in ("e", "w") else d
    v = m.get("views", {}).get(facing)
    if v is not None:
        back, front = v.get("back", ""), v.get("front", "")
    else:
        L = m.get("layers", ["main"])
        back, front = ("back" if "back" in L else "main"), ("front" if "front" in L else "")
    if cls == "manifest_behind":
        front = ""
    return {"class": cls, "back": back, "front": front, "flip": d == "w" and m.get("facing") in ("wings", "mirror"),
            "body_alpha": FRONT_BODY_ALPHA if cls == "around_body" else 1.0}


def compose(fx, m, fid, d, frame, outfit):
    W, H = m["w"], m["h"]
    ax, ay = m["anchor"]
    p = plan(m, d)
    fr = Image.new("RGBA", (W, H), WB.BG)
    if p["back"]:
        sh = WB.sheet(fx, fid, p["back"])
        if sh:
            c = sh.crop((frame * W, 0, frame * W + W, H))
            fr.alpha_composite(c.transpose(Image.FLIP_LEFT_RIGHT) if p["flip"] else c)
    bx = (W - ax) - 8 if p["flip"] else ax - 8
    fr.alpha_composite(WB.body(outfit, d), (bx, ay - 15))
    if p["front"]:
        sh = WB.sheet(fx, fid, p["front"])
        if sh:
            c = sh.crop((frame * W, 0, frame * W + W, H)).copy()
            hb = m.get("head_box", [ax - 8, ay - 16, ax + 8, ay - 6])
            px = c.load()
            for y in range(H):
                for x in range(W):
                    r, g, b, a = px[x, y]
                    if a == 0:
                        continue
                    if hb[0] <= x < hb[2] and hb[1] <= y < hb[3]:
                        px[x, y] = (0, 0, 0, 0)                          # the head is never covered
                    elif ax - 8 <= x < ax + 8 and ay - 6 <= y <= ay:
                        px[x, y] = (r, g, b, int(a * p["body_alpha"]))  # the body only faded (auras)
            fr.alpha_composite(c.transpose(Image.FLIP_LEFT_RIGHT) if p["flip"] else c)
    return fr, bx, ay - 15, p


def annotate(img, sc, bx, by, m, d, p, label):
    dr = ImageDraw.Draw(img)
    X = lambda v: v * sc
    dr.rectangle((X(bx), X(by), X(bx + 16) - 1, X(by + 16) - 1), outline=(255, 255, 255), width=1)
    dr.rectangle((X(bx), X(by), X(bx + 16) - 1, X(by + 9) - 1), outline=(255, 210, 90), width=2)
    dr.rectangle((X(bx), X(by + 9), X(bx + 16) - 1, X(by + 13) - 1), outline=(120, 220, 255), width=2)
    fx_, fy_ = X(bx + 8), X(by + 16)
    dr.line((fx_ - 8, fy_, fx_ + 8, fy_), fill=(110, 255, 110), width=2)
    ax, ay = m["anchor"]
    if p["flip"]:
        ax = m["w"] - ax
    dr.ellipse((X(ax + 0.5) - 4, X(ay + 0.5) - 4, X(ax + 0.5) + 4, X(ay + 0.5) + 4), outline=(255, 80, 255), width=2)
    dr.rectangle((0, 0, img.width - 1, img.height - 1), outline=(255, 140, 40), width=1)
    att = m.get("attach")
    if att:
        pts = att["s"] if d == "s" else att["n"] if d == "n" else [att["e_near"], att["e_far"]]
        if d == "w":
            pts = [(15 - x, y) for x, y in pts]
        for (px_, py_) in pts:
            cx, cy = X(bx + px_ + 0.5), X(by + py_ + 0.5)
            dr.ellipse((cx - 5, cy - 5, cx + 5, cy + 5), outline=(255, 60, 60), width=2)
    dr.rectangle((0, 0, img.width, 16), fill=(20, 19, 27))
    dr.text((4, 1), label, fill=INK, font=FONT)


def key_frames(m):
    ph = m.get("phases", {})
    n = m["frames"]
    if m.get("layer_class") == "manifest_behind" or "action" in ph:
        out = []
        for k in ("enter", "action", "hold", "exit"):
            if k in ph:
                a, b = ph[k]
                out.append((k, (a + b) // 2))
        return out[:4]
    if "loop" in ph:
        return [("repouso", ph["enter"][0] + 2), ("aberta", ph["loop"][0]), ("alto", ph["loop"][0] + 6), ("recolhendo", ph["exit"][0] + 3)]
    return [("quadro %d" % f, f) for f in (0, n // 3, 2 * n // 3)]


def board_dirs(fx, man, fid, outfit, out, sc=4):
    """One cosmetic on one outfit: rows = facings, columns = key frames."""
    m = man[fid]
    kf = key_frames(m)
    W, H = m["w"], m["h"]
    cw, ch = W * sc + 6, H * sc + 6
    img = Image.new("RGBA", (len(kf) * cw + 6, 26 + len(DIRS) * ch), (20, 19, 27, 255))
    ImageDraw.Draw(img).text((6, 6), "%s  ·  classe: %s  ·  outfit: %s" % (m["name"], m.get("layer_class", "?"), outfit), fill=INK, font=FONT)
    for r, (d, dn) in enumerate(DIRS):
        for c, (kn, f) in enumerate(kf):
            comp, bx, by, p = compose(fx, m, fid, d, f, outfit)
            big = comp.resize((W * sc, H * sc), Image.NEAREST)
            annotate(big, sc, bx, by, m, d, p, "%s · %s · atrás:%s frente:%s" % (dn, kn, p["back"] or "-", p["front"] or "-"))
            img.paste(big, (6 + c * cw, 26 + r * ch))
    img.save(out)


def board_outfits(fx, man, fid, out, sc=3):
    """One cosmetic, one key frame, on the eight outfits, front / side / back."""
    m = man[fid]
    kf = key_frames(m)
    f = kf[min(1, len(kf) - 1)][1]
    W, H = m["w"], m["h"]
    cw, ch = W * sc + 6, H * sc + 6
    img = Image.new("RGBA", (len(OUTFITS) * cw + 6, 26 + 3 * ch), (20, 19, 27, 255))
    ImageDraw.Draw(img).text((6, 6), "%s sobre oito outfits (quadro %d)" % (m["name"], f), fill=INK, font=FONT)
    for c, o in enumerate(OUTFITS):
        for r, d in enumerate(("s", "e", "n")):
            comp, bx, by, p = compose(fx, m, fid, d, f, o)
            big = comp.resize((W * sc, H * sc), Image.NEAREST)
            annotate(big, sc, bx, by, m, d, p, "%s · %s" % (o, d))
            img.paste(big, (6 + c * cw, 26 + r * ch))
    img.save(out)


if __name__ == "__main__":
    fx, out = sys.argv[1], sys.argv[2]
    ids = sys.argv[3:]
    man = json.load(open(os.path.join(fx, "manifest.json"), encoding="utf-8"))
    os.makedirs(out, exist_ok=True)
    for fid, m in man.items():
        if ids and fid not in ids:
            continue
        board_dirs(fx, man, fid, m["outfit"] if m["outfit"] in OUTFITS else "warrior", os.path.join(out, "%s_direcoes.png" % fid))
        board_outfits(fx, man, fid, os.path.join(out, "%s_outfits.png" % fid))
    print("boards:", out)
