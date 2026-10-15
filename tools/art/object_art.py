"""Interactive objects with depth (art_src/objects/*.sprite.json, 32x32, auto outline).
DEPTH RULE (docs/ART_STANDARD.md): the object stands on ONE tile (base on the bottom-center
of the canvas) and its art rises above that tile, so characters behind it are hidden.

    PYTHONUTF8=1 python tools/art/object_art.py [--preview out.png]
"""
import json, sys


def blank():
    return [["."] * 32 for _ in range(32)]


def rect(g, x0, y0, x1, y1, k):
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            if 0 <= x < 32 and 0 <= y < 32:
                g[y][x] = k


def shaded(g, x0, y0, x1, y1, hi, mid, lo):
    """Box lit from the top-left: light left/top edge, dark right/bottom edge."""
    rect(g, x0, y0, x1, y1, mid)
    rect(g, x0, y0, x0, y1, hi); rect(g, x0, y0, x1, y0, hi)
    rect(g, x1, y0, x1, y1, lo); rect(g, x0, y1, x1, y1, lo)


def dummy():
    g = blank()
    shaded(g, 15, 9, 16, 30, "W", "w", "u")          # post
    rect(g, 13, 30, 18, 30, "u"); rect(g, 12, 31, 19, 31, "u")      # post foot
    shaded(g, 8, 13, 23, 14, "W", "w", "u")          # crossbar arms
    shaded(g, 11, 11, 20, 24, "a", "A", "q")         # straw body
    for y in (13, 17, 21):                           # rope bindings
        rect(g, 11, y, 20, y, "q")
    rect(g, 14, 15, 17, 18, "R"); rect(g, 15, 16, 16, 17, "r")       # target
    shaded(g, 12, 4, 19, 10, "a", "A", "q")          # sack head
    rect(g, 13, 6, 13, 6, "u"); rect(g, 18, 6, 18, 6, "u")          # button eyes
    for x in (9, 22):                                # straw tufts at the arms
        rect(g, x, 12, x, 15, "A")
    return g


def statue():
    g = blank()
    shaded(g, 9, 25, 22, 31, "A", "B", "C")          # plinth
    rect(g, 9, 27, 22, 27, "C")
    shaded(g, 12, 13, 19, 24, "A", "B", "C")         # armoured body
    rect(g, 14, 20, 17, 24, "C")                     # legs gap
    rect(g, 15, 21, 16, 24, "B")
    shaded(g, 13, 6, 18, 12, "A", "B", "C")          # helmet
    rect(g, 14, 9, 17, 9, "K")                       # visor
    rect(g, 15, 3, 16, 5, "B")                       # crest
    shaded(g, 7, 13, 11, 21, "A", "B", "C")          # shield (left)
    rect(g, 9, 15, 9, 19, "A")
    shaded(g, 21, 2, 22, 18, "A", "B", "C")          # raised sword (right)
    rect(g, 19, 15, 24, 15, "C")                     # crossguard
    rect(g, 21, 16, 22, 19, "C")
    rect(g, 10, 29, 21, 29, "M")                     # moss on the plinth
    rect(g, 12, 30, 14, 30, "M")
    return g


def depot():
    g = blank()
    shaded(g, 8, 11, 23, 30, "t", "w", "u")          # locker body
    rect(g, 8, 31, 23, 31, "u")
    shaded(g, 7, 8, 24, 11, "t", "W", "u")           # lid
    for x in (11, 20):                               # iron bands
        rect(g, x, 8, x + 1, 30, "C")
        rect(g, x, 8, x, 30, "B")
    rect(g, 8, 20, 23, 20, "u")                      # drawer seam
    rect(g, 14, 13, 17, 17, "Y"); rect(g, 15, 14, 16, 16, "Z")      # lock plate
    rect(g, 14, 23, 17, 24, "Y")                     # drawer handle
    rect(g, 12, 6, 19, 7, "W"); rect(g, 13, 5, 18, 5, "t")          # crest board on top
    rect(g, 15, 5, 16, 6, "Y")
    return g


def boss_lever():
    """The only way into a boss room (docs/BOSSES.md). Update 3.1.1: it reads as the door to a
    boss at a glance: a stone plinth taller than a character's knee with a crimson rune cut in
    its face, a bronze toothed quadrant behind the pivot and a long iron arm with a red grip.
    Three frames for the pull: up (idle), halfway, down (the rune flares gold)."""
    frames = []
    for f, (kx, ky) in enumerate([(10, 8), (17, 6), (24, 10)]):
        g = blank()
        # toothed quadrant (behind the arm): a bronze half-disc on the plinth, every other tooth
        for y in range(12, 21):
            for x in range(9, 24):
                d = ((x - 16) ** 2 + (y - 20) ** 2) ** 0.5
                if 4.0 <= d <= 7.4 and y <= 19:
                    edge = d > 6.4
                    if edge and (x + y) % 2 == 0:
                        continue                                 # the gaps between teeth
                    g[y][x] = "W" if (edge or x > 17) else "Z"
        shaded(g, 8, 20, 23, 30, "A", "B", "C")                  # stone plinth, lit top-left
        rect(g, 8, 20, 23, 20, "A")                              # top rim
        rect(g, 9, 31, 22, 31, "K")                              # foot line
        rect(g, 11, 23, 20, 29, "K")                             # rune panel, cut deep
        rect(g, 12, 24, 19, 28, "C")
        rune, glow = ("R", "r") if f < 2 else ("Y", "y")
        for (x, y) in ((15, 24), (16, 24), (14, 25), (17, 25), (15, 26), (16, 26), (13, 27), (18, 27), (15, 28), (16, 28)):
            g[y][x] = rune                                       # a crowned-eye rune, 6 px wide
        g[24][15] = glow
        px, py = 16, 19                                          # pivot
        steps = max(abs(kx - px), abs(ky - py))
        for k in range(steps + 1):                               # iron arm, 2 px thick
            x = px + round((kx - px) * k / steps)
            y = py + round((ky - py) * k / steps)
            rect(g, x, y, x + 1, y, "C")
            rect(g, x, y, x, y, "B")
        shaded(g, 14, 18, 18, 21, "Y", "Z", "W")                 # bronze hub
        g[19][16] = "K"
        shaded(g, kx - 2, ky - 2, kx + 2, ky + 2, "r", "R", "M")  # red grip
        g[ky - 1][kx - 1] = "y"                                  # glint
        frames.append(g)
    return frames


def anvil():
    """Weaver's Anvil (docs/FORGE.md): an iron anvil on a wooden block, its waist wrapped in
    glowing soul thread, a spool of thread standing on its face. Lit from the top-left:
    light top face, darker front, dark right/bottom edges."""
    g = blank()
    shaded(g, 9, 25, 22, 30, "W", "w", "u")          # wooden block
    rect(g, 9, 25, 22, 25, "t")                      # its lit top face
    rect(g, 8, 31, 23, 31, "K")                      # foot line
    for x in (12, 16, 19):                           # wood grain
        rect(g, x, 27, x, 29, "u")
    shaded(g, 10, 22, 21, 24, "B", "C", "K")         # anvil feet
    shaded(g, 12, 17, 19, 21, "B", "C", "K")         # waist
    shaded(g, 6, 11, 25, 16, "A", "B", "C")          # body
    rect(g, 6, 11, 25, 12, "A"); rect(g, 7, 11, 24, 11, "y")    # polished top face
    rect(g, 7, 16, 25, 16, "K")                      # shadow under the face
    for x, y0, y1 in ((5, 11, 14), (4, 11, 13), (3, 12, 13), (2, 12, 12)):   # horn, tapering
        rect(g, x, y0, x, y1, "B")
        rect(g, x, y0, x, y0, "A")
    # soul thread wrapped around the waist (two turns), glowing
    for i, y in enumerate((18, 20)):
        rect(g, 11, y, 20, y, "M")
        rect(g, 12 + 2 * i, y, 15 + 2 * i, y, "L")
    rect(g, 11, 19, 11, 19, "N"); rect(g, 20, 21, 20, 21, "N")
    # spool standing on the face
    rect(g, 17, 5, 22, 5, "t"); rect(g, 17, 6, 22, 6, "u")      # top flange
    rect(g, 18, 7, 21, 9, "M"); rect(g, 18, 7, 18, 9, "L"); rect(g, 21, 7, 21, 9, "N")   # thread
    rect(g, 17, 10, 22, 10, "W")                     # bottom flange on the face
    # a loose strand rising from the spool and curling
    for (x, y) in ((17, 4), (16, 3), (15, 2), (15, 1), (16, 1)):
        rect(g, x, y, x, y, "L")
    return g


PAL = {
    "training_dummy": {"a": "db_peach", "A": "db_tan", "q": "db_bronze", "W": "db_brown", "w": "db_umber",
                       "u": "db_plum", "r": "db_rose", "R": "db_crimson"},
    "training_statue": {"A": "db_ice", "B": "db_steel", "C": "db_slate", "K": "db_night", "M": "db_olive"},
    "depot": {"t": "db_tan", "W": "db_brown", "w": "db_umber", "u": "db_plum", "B": "db_steel",
              "C": "db_slate", "Y": "db_yellow", "Z": "db_bronze"},
    "boss_lever": {"A": "db_steel", "B": "db_slate", "C": "db_stone", "K": "db_night", "R": "db_crimson",
                   "r": "db_rose", "M": "db_umber", "Y": "db_yellow", "Z": "db_bronze", "W": "db_umber", "y": "db_white"},
    "forge": {"A": "db_ice", "B": "db_steel", "C": "db_slate", "K": "db_night", "y": "db_white",
              "t": "db_tan", "W": "db_brown", "w": "db_umber", "u": "db_plum",
              "L": "db_pink", "M": "db_purple", "N": "db_plum"},
}
BUILD = {"training_dummy": dummy, "training_statue": statue, "depot": depot, "boss_lever": boss_lever, "forge": anvil}


def build():
    out = []
    for sid, fn in BUILD.items():
        res = fn()
        grids = res if isinstance(res[0][0], list) else [res]          # one frame or several
        frames = []
        for gr in grids:
            rows = ["".join(r) for r in gr]
            frames.append(rows[1:] + ["." * 32])  # keep the bottom row free for the outline (base line)
        used = set("".join("".join(f) for f in frames)) - {"."}
        out.append({"id": sid, "category": "objects", "size": 32, "outline": "auto",
                    "notes": "Object with depth: 1-tile base at the bottom-center, art rises above (tools/art/object_art.py).",
                    "palette": {".": "transparent", **{k: v for k, v in PAL[sid].items() if k in used}},
                    "frames": frames})
    return out


if __name__ == "__main__":
    items = build()
    if "--preview" in sys.argv:
        from PIL import Image
        cols = json.load(open("art_src/palette.json", encoding="utf-8"))["colors"]
        sc = 5
        flat = [(d, fr) for d in items for fr in d["frames"]]
        img = Image.new("RGB", (len(flat) * (32 * sc + 8), 32 * sc + 8), (120, 118, 110))
        for i, (d, fr) in enumerate(flat):
            for y, r in enumerate(fr):
                for x, ch in enumerate(r):
                    if ch == ".": continue
                    v = cols[d["palette"][ch]]
                    c = tuple(int(v[j:j + 2], 16) for j in (1, 3, 5))
                    for a in range(sc):
                        for b in range(sc):
                            img.putpixel((i * (32 * sc + 8) + x * sc + a, 4 + y * sc + b), c)
        img.save(sys.argv[sys.argv.index("--preview") + 1])
        print("preview written")
    else:
        for d in items:
            json.dump(d, open("art_src/objects/%s.sprite.json" % d["id"], "w", encoding="utf-8"), indent=2)
        print("wrote %d objects" % len(items))
