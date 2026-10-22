"""House hearth (2026-10-22, owner: "the houses have chimneys but no stoves"): a stone fireplace
built into the north wall of a house, under its roof's chimney, with a fire in 4 frames.

32x32 frames like the other decor; the art fills the bottom-centre 18x24 so it sits on the
inside face of a wood wall (wall row = the decor's footprint; the wall carries the collision).
Depth (docs/ART_STANDARD.md): stones lit on the left, dark on the right, a mantel shelf that
casts a dark lip on the opening, hearth stones in front.

    PYTHONUTF8=1 python tools/art/hearth_art.py
    godot --headless --path . --script res://tools/sprite_forge.gd -- art_src/objects/hearth.sprite.json
"""
import json
import os

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
W = H = 32
X0, X1 = 7, 24          # the hearth's columns (18 px)
Y0 = 8                  # its top row (24 px tall)

PAL = {"s": "db_slate", "S": "db_mauve", "d": "db_stone", "k": "db_charcoal",
       "w": "db_brown", "W": "db_tan", "u": "db_umber",
       "n": "db_night", "b": "db_black",
       "r": "db_crimson", "o": "db_orange", "y": "db_yellow", "Y": "db_white", "a": "db_umber"}


def frame(f):
    g = [["."] * W for _ in range(H)]

    def put(x, y, c):
        if 0 <= x < W and 0 <= y < H:
            g[y][x] = c
    # chimney breast: stone blocks in courses, lit on the left, shaded on the right
    for y in range(Y0, 31):
        for x in range(X0, X1 + 1):
            course = (y - Y0) // 3
            joint = (y - Y0) % 3 == 2 or (x - X0 + (3 if course % 2 else 0)) % 6 == 5
            c = "k" if joint else ("S" if x <= X0 + 1 else ("d" if x >= X1 - 1 else "s"))
            put(x, y, c)
    # mantel shelf (wood), its lit top and a dark lip below
    for x in range(X0 - 1, X1 + 2):
        put(x, 15, "W" if x < X1 else "w")
        put(x, 16, "w")
        put(x, 17, "u")
    # a small pot on the mantel
    for (x, y, c) in [(10, 13, "u"), (11, 13, "w"), (10, 14, "u"), (11, 14, "u")]:
        put(x, y, c)
    # the opening: an arch, dark inside
    for y in range(18, 29):
        half = 5 if y > 19 else (4 if y == 19 else 3)
        for x in range(15 - half, 17 + half):
            put(x, y, "n" if y < 26 else "b")
    # logs
    for x in range(11, 21):
        put(x, 28, "u")
        put(x, 27, "w" if x % 3 else "u")
    # fire: a different flicker each frame (tongues of flame over a glowing bed)
    shapes = [
        [(13, 26), (14, 25), (14, 24), (15, 23), (16, 22), (16, 24), (17, 25), (18, 24), (18, 26)],
        [(13, 25), (14, 24), (15, 22), (15, 23), (16, 23), (17, 22), (17, 24), (18, 25), (13, 26)],
        [(13, 26), (14, 23), (14, 25), (15, 24), (16, 21), (16, 23), (17, 24), (18, 23), (18, 26)],
        [(13, 25), (14, 26), (15, 22), (15, 24), (16, 22), (17, 23), (17, 25), (18, 24), (12, 26)],
    ][f]
    for x in range(12, 20):
        put(x, 26, "r")                                          # embers
    for (x, y) in shapes:
        put(x, y, "o")
        if y < 26:
            put(x, y + 1, "y" if (x + f) % 2 else "o")           # bright cores
    put(15 + (f % 2), 25, "Y")                                   # the hottest point
    # hearth stones in front (lit top), the base of the decor
    for x in range(X0 - 1, X1 + 2):
        put(x, 29, "S" if x < X1 else "d")
        put(x, 30, "s")
        put(x, 31, "k")
    return ["".join(r) for r in g]


def main():
    frames = [frame(f) for f in range(4)]
    used = set("".join("".join(fr) for fr in frames)) - {"."}
    d = {"id": "hearth", "category": "objects", "size": 32, "outline": "auto",
         "notes": "House hearth: stone fireplace in the north wall under the chimney, fire in 4 frames. (tools/art/hearth_art.py)",
         "palette": {".": "transparent", **{k: v for k, v in PAL.items() if k in used}}, "frames": frames}
    path = os.path.join(ROOT, "art_src", "objects", "hearth.sprite.json")
    with open(path, "w", encoding="utf-8", newline="\n") as fh:
        json.dump(d, fh, indent=2)
        fh.write("\n")
    print("wrote", path)


if __name__ == "__main__":
    main()
