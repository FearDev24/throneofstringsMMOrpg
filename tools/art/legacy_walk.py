"""The knight's walk on the older outfits (owner, 2026-11-10): empty hands (no weapon to redraw
for every step) and the knight's subtle side steps, where only the legs move (D-134,
tools/art/knight_side_steps.py).

Works on the generated sheets in art_src/characters/ (8 frames: IDLE, WALK_A, WALK_B, BLINK,
ATTACK_A, ATTACK_B, CAST_A, CAST_B) and rewrites them in place; a sheet already done is marked
in its notes and skipped, so run it after the generators (outfit_final_art.py and the rest):

  side view   the weapon taken out of every frame; the walk frames rebuilt from the idle body
              (head and torso still) with the knight's three leg poses: stride (feet 1 px apart
              more), passing (the back foot lifted 1 px); sprites.json walks them [1, 0, 2, 0]
  front/back  the weapon taken out; the two steps keep the sheet's own legs and bob, now with
              the idle torso (no hand or weapon jitter)

  PYTHONUTF8=1 python tools/art/legacy_walk.py [--dry] [--preview out.png] [ids...]
"""
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
CHARS = os.path.join(ROOT, "art_src", "characters")
MARK = " Knight walk, empty hands (tools/art/legacy_walk.py)."

IDS = ["warrior", "archer", "mage", "cleric"] + ["outfit_" + x for x in (
    "huntsman", "ranger", "warden", "thread_weaver", "herald", "tunnel_delver", "wyrmslayer",
    "sunscar_nomad", "grove_keeper", "tusk_raider", "ashen_exorcist", "needlebearer", "portal_chronicler")]

SKIN_NAMES = ("skin", "skin_hi", "skin_lo")


def _cols(cond):
    return [(x, y) for y in range(16) for x in range(16) if cond(x, y)]


# the weapon pixels of the vocation sheets (hand-drawn grids with no tool list), on the idle frame
BASE_TOOL = {
    "warrior": _cols(lambda x, y: x >= 12) + [(11, 9)],
    "warrior_s": _cols(lambda x, y: x <= 2) + [(3, 10)],
    "warrior_n": _cols(lambda x, y: x >= 14) + [(13, 10)],
    "archer": _cols(lambda x, y: x >= 12),
    "archer_s": _cols(lambda x, y: x <= 1 or (x == 2 and y != 10)),
    "archer_n": _cols(lambda x, y: x >= 14 or (x == 13 and y != 10)),
    "mage": _cols(lambda x, y: x == 14 or (x == 13 and y != 9)),
    "mage_s": _cols(lambda x, y: x == 14 or (x == 13 and y != 9)),
    "mage_n": _cols(lambda x, y: x == 1 or (x == 2 and y != 9)),
    "cleric": _cols(lambda x, y: x >= 12 or (x == 11 and y in (2, 3))),
    "cleric_s": _cols(lambda x, y: x <= 1 or (x == 2 and y != 10)),
    "cleric_n": _cols(lambda x, y: x >= 14 or (x == 13 and y != 10) or (x == 12 and y == 2)),
}


def tool_of(sid):
    if sid in BASE_TOOL:
        return BASE_TOOL[sid]
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    import outfit_studio_r2 as r2
    base, view = sid, "side"
    if sid.endswith("_s") or sid.endswith("_n"):
        base, view = sid[:-2], sid[-1]
    return list(r2.all_designs()[base[len("outfit_"):]]["views"][view]["tool"])


def load(sid):
    with open(os.path.join(CHARS, sid + ".sprite.json"), encoding="utf-8") as fh:
        return json.load(fh)


def grid(rows):
    return [list(r) for r in rows]


def rows_of(g):
    return ["".join(r) for r in g]


def foot_row(g):
    for y in range(15, -1, -1):
        if any(c != "." for c in g[y]):
            return y
    return 15


def top_row(g):
    return next(y for y in range(16) if any(c != "." for c in g[y]))


def cut(g, tool, dy=0):
    """The weapon out, then any pixel left alone with nothing around it (a fist on the haft)."""
    out = [r[:] for r in g]
    for (x, y) in tool:
        if 0 <= y + dy < 16:
            out[y + dy][x] = "."
    for _ in range(2):
        alone = [(x, y) for y in range(16) for x in range(16) if out[y][x] != "." and not any(
            0 <= x + a < 16 and 0 <= y + b < 16 and (a or b) and out[y + b][x + a] != "."
            for a in (-1, 0, 1) for b in (-1, 0, 1))]
        for (x, y) in alone:
            out[y][x] = "."
    return out


def side_walk(idle):
    """The knight's side legs on this body: [stride, passing] from the idle frame's last two rows."""
    fy = foot_row(idle)
    ly = fy - 1
    feet = [x for x in range(16) if idle[fy][x] != "."]
    if not feet:
        return [idle, idle]
    gaps = [x for x in range(feet[0], feet[-1]) if idle[fy][x] == "."]
    mid = gaps[len(gaps) // 2] if gaps else (feet[0] + feet[-1]) // 2

    def shift(rowl, d, keep):
        new = ["."] * 16
        for x, c in enumerate(rowl):
            if c != "." and keep(x) and 0 <= x + d < 16:
                new[x + d] = c
        return new

    stride = [r[:] for r in idle]
    for y in (ly, fy):
        back = shift(idle[y], -1, lambda x: x < mid)
        front = shift(idle[y], 1, lambda x: x > mid)
        stride[y] = [front[x] if front[x] != "." else back[x] for x in range(16)]
        if idle[y][mid] != ".":
            stride[y][mid] = idle[y][mid]
    passing = [r[:] for r in idle]
    # the back foot lifted: its foot row moves up onto the leg row, the foot row empties
    for x in range(16):
        if x < mid and idle[fy][x] != ".":
            passing[ly][x] = idle[fy][x]
            passing[fy][x] = "."
    return [stride, passing]


def poses(idle, step, view, skin, glint):
    """Attack and cast with empty hands: a lunge (side) or a step, and a glint at the hand."""
    if view == "side":
        a = [["."] + r[:15] for r in idle]
    else:
        a = [r[:] for r in step]          # a step forward into the blow
    hands = [(x, y) for y in range(7, 13) for x in range(16) if idle[y][x] in skin]
    if view == "side":
        hx, hy = max(hands) if hands else (11, 10)
    elif view == "s":
        hx, hy = min(hands) if hands else (3, 10)
    else:
        hx, hy = max(hands) if hands else (12, 10)
    c1 = [r[:] for r in idle]
    star, plus = glint
    gx, gy = min(14, max(1, hx + (1 if view != "s" else -1))), max(1, hy - 1)
    c1[gy][gx] = star
    c2 = [r[:] for r in c1]
    for (x, y) in ((gx - 1, gy - 1), (gx + 1, gy - 1), (gx, gy - 2)):
        if 1 <= x <= 14 and 1 <= y <= 14 and c2[y][x] == ".":
            c2[y][x] = plus
    return [a, [r[:] for r in idle], c1, c2]


def convert(sid, d):
    pal = d["palette"]
    skin = {k for k, v in pal.items() if v in SKIN_NAMES or str(v).lower() in ("#eec39a", "#f4c5b2", "#df9f8d", "#f4bfad")}
    tool = tool_of(sid)
    src = [grid(f) for f in d["frames"]]
    view = "n" if sid.endswith("_n") else "s" if sid.endswith("_s") else "side"
    idle = cut(src[0], tool)
    blink = cut(src[3], tool)
    if view == "side":
        stride, passing = side_walk(idle)
    else:
        fy = foot_row(idle)
        steps = []
        for i in (1, 2):
            bob = max(0, top_row(src[0]) - top_row(src[i]))
            g = cut(src[i], tool, -bob)
            new = [["."] * 16 for _ in range(16)]
            for y in range(0, fy - 1):            # the idle torso, raised by the step's bob
                if y - bob >= 0:
                    new[y - bob] = idle[y][:]
            for y in range(fy - 1 - bob, 16):     # the step's own legs
                new[y] = g[y][:]
            steps.append(new)
        stride, passing = steps
    star = next((k for k, v in pal.items() if v in ("white", "db_white")), "*")
    plus = next((k for k, v in pal.items() if v in ("gold_hi", "db_yellow")), "+")
    pal.setdefault(star, "white")
    pal.setdefault(plus, "gold_hi")
    frames = [idle, stride, passing, blink] + poses(idle, stride, view, skin, (star, plus))
    d["frames"] = [rows_of(g) for g in frames]
    used = set("".join("".join(f) for f in d["frames"])) - {"."}
    d["palette"] = {k: v for k, v in pal.items() if k == "." or k in used}
    d["notes"] = d.get("notes", "") + MARK
    return d, len(tool)


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    dry = "--dry" in sys.argv
    prev = None
    if "--preview" in sys.argv:
        prev = sys.argv[sys.argv.index("--preview") + 1]
        args = [a for a in args if a != prev]
    ids = args or IDS
    before, after = [], []
    for base in ids:
        for suf in ("", "_s", "_n"):
            sid = base + suf
            d = load(sid)
            if MARK in d.get("notes", ""):
                print("skip (done)", sid)
                continue
            before.append((sid, json.loads(json.dumps(d))))
            d, rng = convert(sid, d)
            after.append((sid, d))
            print(sid, "weapon pixels", rng)
            if not dry:
                with open(os.path.join(CHARS, sid + ".sprite.json"), "w", encoding="utf-8", newline="\n") as fh:
                    json.dump(d, fh, indent=2)
                    fh.write("\n")
    if prev:
        preview(before, after, prev)


def _render(d, i):
    from PIL import Image
    pj = json.load(open(os.path.join(ROOT, "art_src", "palette.json"), encoding="utf-8"))["colors"]
    im = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
    for y, r in enumerate(d["frames"][i]):
        for x, c in enumerate(r):
            if c == ".":
                continue
            v = d["palette"][c]
            if v == "outline":
                v = "#222034"
            hx = v if str(v).startswith("#") else pj.get(v, "#ff00ff")
            im.putpixel((x, y), tuple(int(hx[j:j + 2], 16) for j in (1, 3, 5)) + (255,))
    return im


def preview(before, after, path):
    from PIL import Image
    S = 4
    order = [0, 1, 2, 4, 5, 6, 7]
    W = (16 * S + 2) * len(order) * 2 + 30
    H = (16 * S + 4) * len(before)
    b = Image.new("RGBA", (W, H), (74, 84, 74, 255))
    for r, ((sid, a), (_, c)) in enumerate(zip(before, after)):
        for k, i in enumerate(order):
            for half, d in ((0, a), (1, c)):
                im = _render(d, i).resize((16 * S, 16 * S), Image.NEAREST)
                b.alpha_composite(im, (half * ((16 * S + 2) * len(order) + 30) + k * (16 * S + 2), r * (16 * S + 4)))
    b.save(path)
    print("preview", path)


if __name__ == "__main__":
    main()
