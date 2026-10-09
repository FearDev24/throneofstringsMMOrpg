"""Pose frames for the player vocations: blink, attack and cast, appended after the
classic [IDLE][WALK_A][WALK_B] frames, so every character sheet becomes

    [0 IDLE][1 WALK_A][2 WALK_B][3 BLINK][4 ATTACK_A][5 ATTACK_B][6 CAST_A][7 CAST_B]

(8 x 16 px = 128x16). Old 3-frame sheets keep working: the client only plays a pose when
the sheet has that frame (resources/data/sprites.json lists the frame indices).

The new frames are built from the approved frame 0 of each sprite by small, explicit
pixel edits (weapon moved, eyes closed, a glint on the weapon), so the character's look
never changes. Frames 0-2 are copied untouched.

- warrior / archer / cleric: edits on the grids in art_src/characters/<id>.sprite.json
  (the forge adds the outline).
- mage: since 2026-10-09 drawn by tools/art/char_dirs_art.py (all poses and directions).
  The old path below edited the hand-painted assets/characters/mage.png
  pixels. Frames 0-2 stay byte-identical; the extra frames reuse only its own colours
  plus the DawnBringer yellow/white of its staff glint (already in its walk frame).

    PYTHONUTF8=1 python tools/art/char_pose_art.py [--preview out.png]

Rerunning is safe: frames 3+ are always rebuilt from frames 0-2.
"""
import json, sys

LAYOUT = ["IDLE", "WALK_A", "WALK_B", "BLINK", "ATTACK_A", "ATTACK_B", "CAST_A", "CAST_B"]


# ------------------------------------------------------------------ grid helpers
def grid(frame):
    return [list(r) for r in frame]


def rows(g):
    return ["".join(r) for r in g]


def put(g, x, y, k, behind=False):
    """behind=True draws only on empty pixels (the item passes behind the body)."""
    if 1 <= x <= 14 and 1 <= y <= 14:        # keep row/col 0 and 15 free for the outline
        if not behind or g[y][x] == ".":
            g[y][x] = k


def erase(g, pts):
    for (x, y) in pts:
        g[y][x] = "."


def key_of(pal, name):
    for k, v in pal.items():
        if v == name:
            return k
    raise KeyError(name)


def ensure_key(pal, name, prefer):
    for k, v in pal.items():
        if v == name:
            return k
    for k in prefer:
        if k not in pal:
            pal[k] = name
            return k
    raise KeyError(name)


def blink(g, pal):
    """Closed eyes: the eye pixels take the darker skin tone (an eyelid line)."""
    e = key_of(pal, "eye")
    lid = key_of(pal, "skin_lo") if "skin_lo" in pal.values() else key_of(pal, "skin")
    for y in range(16):
        for x in range(16):
            if g[y][x] == e:
                g[y][x] = lid
    return g


# ------------------------------------------------------------------ warrior
def warrior(frames, pal):
    f0 = frames[0]
    W = ensure_key(pal, "white", "W!")
    M, m, n = key_of(pal, "steel_hi"), key_of(pal, "steel"), key_of(pal, "steel_lo")
    gk, G = key_of(pal, "gold"), key_of(pal, "gold_lo")
    b, B, o0 = key_of(pal, "wood_hi"), key_of(pal, "wood"), key_of(pal, "wood_lo")
    s = key_of(pal, "skin_hi")
    # the sword in frame 0: blade (12-13, 1-8), guard (11-14, 9), grip (12-13, 10-11), pommel (13, 12)
    sword = [(12, y) for y in range(1, 9)] + [(13, y) for y in range(2, 9)] + [(11, 9), (12, 9), (13, 9), (14, 9)] \
        + [(12, 10), (13, 10), (12, 11), (13, 11), (13, 12)]

    def bare():
        g = grid(f0)
        erase(g, sword)
        return g

    # ATTACK_A (wind-up): the blade tilts back toward the helm ("\"), grip and guard stay
    a = bare()
    for (x, y, k) in [(11, 9, gk), (12, 9, gk), (13, 9, gk), (14, 9, G), (12, 10, b), (13, 10, B),
                      (12, 11, b), (13, 11, o0), (13, 12, G)]:
        put(a, x, y, k)
    for y in range(6, 9):
        put(a, 12, y, M)
        put(a, 13, y, n)
    for y in range(2, 6):
        put(a, 11, y, M)
        put(a, 12, y, n)
    put(a, 11, 1, M)
    # ATTACK_B (strike): the blade leans forward ("/"), the arm reaches out
    bb = bare()
    for (x, y, k) in [(12, 10, s), (13, 10, b), (13, 11, o0), (12, 9, gk), (13, 9, gk), (14, 9, G),
                      (13, 8, M), (14, 8, n), (13, 7, M), (14, 7, n), (14, 6, M), (14, 5, M), (14, 4, W)]:
        put(bb, x, y, k)
    # CAST: the blade catches the light, a glint runs down it
    c1 = grid(f0)
    for (x, y) in [(12, 1), (12, 2), (13, 2)]:
        c1[y][x] = W
    c2 = grid(f0)
    for (x, y) in [(12, 4), (12, 5), (13, 5)]:
        c2[y][x] = W
    put(c2, 14, 2, W)
    put(c2, 10, 1, gk)
    return [blink(grid(f0), pal), a, bb, c1, c2]


# ------------------------------------------------------------------ archer
def archer(frames, pal):
    f0 = frames[0]
    W = ensure_key(pal, "white", "W!")
    n = key_of(pal, "steel")
    b, B = key_of(pal, "wood_hi"), key_of(pal, "wood")
    s = key_of(pal, "skin_hi")
    y_ = key_of(pal, "gold")
    Y = ensure_key(pal, "gold_hi", "Y!")
    string = [(12, y) for y in range(2, 12)]

    # ATTACK_A (draw): the string is pulled back to the hand, an arrow is nocked
    a = grid(f0)
    erase(a, [p for p in string if a[p[1]][p[0]] == n])
    for (x, y) in [(12, 2), (12, 3), (11, 4), (11, 5), (10, 6), (10, 8), (11, 9), (11, 10), (12, 11)]:
        put(a, x, y, n, behind=True)
    for x in range(10, 15):
        put(a, x, 7, B)
    put(a, 11, 7, b)
    put(a, 14, 7, n)            # steel head just past the bow
    put(a, 10, 7, s)            # the drawing hand holds the nock
    put(a, 11, 9, ".")
    # ATTACK_B (release): the string snaps forward, the arrow is gone
    bb = grid(f0)
    erase(bb, [p for p in string if bb[p[1]][p[0]] == n])
    for y in range(2, 12):
        put(bb, 13 if 5 <= y <= 8 else 12, y, n)
    put(bb, 12, 9, s)
    # CAST: the bow limbs glow gold (holy arrows, blessings)
    c1 = grid(f0)
    for y in range(16):
        for x in range(12, 15):
            if c1[y][x] == b:
                c1[y][x] = Y
    c2 = grid(c1)
    for y in range(16):
        for x in range(12, 15):
            if c2[y][x] == B:
                c2[y][x] = y_
    put(c2, 13, 1, W)
    put(c2, 10, 3, Y)
    return [blink(grid(f0), pal), a, bb, c1, c2]


# ------------------------------------------------------------------ cleric
def cleric(frames, pal):
    f0, f1 = frames[0], frames[1]
    W = ensure_key(pal, "white", "W!")
    y_, Y = key_of(pal, "gold"), key_of(pal, "gold_hi")
    Bk = key_of(pal, "wood")
    s = key_of(pal, "skin_hi")
    staff = [(12, y) for y in range(1, 14)] + [(11, 2), (13, 2), (11, 3), (13, 3)]

    # ATTACK_A (wind-up): staff lowered and drawn back (WALK_A staff), symbol dimmed
    a = grid(f0)
    erase(a, staff)
    for y in range(16):
        for x in range(11, 14):
            if f1[y][x] not in ".s":
                a[y][x] = f1[y][x]
    # ATTACK_B (smite): the staff leans forward, its symbol flashes
    bb = grid(f0)
    erase(bb, staff)
    for (x, y) in [(12, 12), (12, 11), (12, 10), (13, 9), (13, 8), (13, 7), (13, 6), (14, 5)]:
        put(bb, x, y, Bk)
    for (x, y, k) in [(14, 2, y_), (13, 3, y_), (14, 3, W), (14, 4, y_)]:
        put(bb, x, y, k)
    put(bb, 12, 9, s)
    # CAST: the holy symbol lights up, sparks around it
    c1 = grid(f0)
    for (x, y) in [(12, 2)]:
        c1[y][x] = W
    for (x, y) in [(11, 2), (13, 2), (12, 1), (12, 3)]:
        if c1[y][x] == y_:
            c1[y][x] = Y
    c2 = grid(c1)
    c2[1][12] = W
    put(c2, 10, 1, Y)
    put(c2, 14, 4, Y)
    put(c2, 14, 1, W)
    return [blink(grid(f0), pal), a, bb, c1, c2]


def build_grid_sprite(path, fn):
    d = json.load(open(path, encoding="utf-8"))
    base = d["frames"][:3]
    pal = d["palette"]
    extra = fn(base, pal)
    d["frames"] = base + [rows(g) if isinstance(g[0], list) else g for g in extra]
    note = " Frames: " + ", ".join("%d %s" % (i, n) for i, n in enumerate(LAYOUT)) + " (poses by tools/art/char_pose_art.py)."
    d["notes"] = d.get("notes", "").split(" Frames: ")[0] + note
    return d


def dump(d, path):
    """Compact layout like the other character sources: one frame row per line."""
    out = ["{"]
    keys = [k for k in d if k != "frames"]
    for k in keys:
        if k == "palette":
            out.append('  "palette": {')
            items = list(d["palette"].items())
            for i, (pk, pv) in enumerate(items):
                out.append('    %s: %s%s' % (json.dumps(pk), json.dumps(pv), "," if i < len(items) - 1 else ""))
            out.append("  },")
        else:
            out.append("  %s: %s," % (json.dumps(k), json.dumps(d[k], ensure_ascii=False)))
    out.append('  "frames": [')
    for fi, fr in enumerate(d["frames"]):
        out.append("    [")
        for ri, r in enumerate(fr):
            out.append('      "%s"%s' % (r, "," if ri < len(fr) - 1 else ""))
        out.append("    ]%s" % ("," if fi < len(d["frames"]) - 1 else ""))
    out.append("  ]")
    out.append("}")
    with open(path, "w", encoding="utf-8") as f:
        f.write("\n".join(out) + "\n")


# ------------------------------------------------------------------ mage (PNG, anchor)
MAGE = "assets/characters/mage.png"
YELLOW = (0xfb, 0xf2, 0x36, 255)     # DB32 yellow: the staff tip colour of its WALK_A frame
WHITE = (255, 255, 255, 255)


def mage_frames():
    from PIL import Image
    src = Image.open(MAGE).convert("RGBA")
    base = src.crop((0, 0, 48, 16))
    out = Image.new("RGBA", (16 * len(LAYOUT), 16), (0, 0, 0, 0))
    out.paste(base, (0, 0))
    f0 = base.crop((0, 0, 16, 16))

    def fr(edits):
        im = f0.copy()
        for (x, y), c in edits.items():
            im.putpixel((x, y), c)
        return im

    # eyes (6,7) and (8,7) close: the lid takes the mage's own shaded skin (pixel (9,7))
    lid = f0.getpixel((9, 7))
    blink_f = fr({(6, 7): lid, (8, 7): lid})
    # staff tip (13,1) gold gem, (12,1)/(13,2) red: the gem lights up, then flares
    glow1 = fr({(13, 1): YELLOW, (13, 2): YELLOW})
    glow2 = fr({(13, 1): WHITE, (13, 2): YELLOW, (12, 2): YELLOW, (13, 5): YELLOW})
    for i, im in enumerate([blink_f, glow1, glow2, glow1, glow2]):
        out.paste(im, (16 * (3 + i), 0))
    # frames 0-2 must stay exactly the anchor art
    assert out.crop((0, 0, 48, 16)).tobytes() == base.tobytes()
    return out


def preview(sheets, out, scale=8):
    from PIL import Image
    h = 16 * scale + 8
    img = Image.new("RGBA", (16 * len(LAYOUT) * scale + 16, h * len(sheets)), (74, 110, 70, 255))
    for i, s in enumerate(sheets):
        img.alpha_composite(s.resize((s.width * scale, s.height * scale), Image.NEAREST), (8, 4 + i * h))
    img.save(out)
    print("preview ->", out)


if __name__ == "__main__":
    for voc, fn in (("warrior", warrior), ("archer", archer), ("cleric", cleric)):
        p = "art_src/characters/%s.sprite.json" % voc
        dump(build_grid_sprite(p, fn), p)
        print("poses ->", p)
    # The Mage was redrawn in the standard style with all its poses and directions
    # (tools/art/char_dirs_art.py, 2026-10-09): its old PNG path below is no longer run.
