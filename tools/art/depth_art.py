"""Mountain depth (D-122, owner 2026-11-06: "you cannot see the character is on top of a
mountain"). A terrace's cliff front was one tile tall (16 px) and read as a low wall, and the
row above it showed the same rock facets as the ground on top. Now the front is two tiles tall:

  <family>_drop   the face's upper half: the lip of the terrace's ground catching the light, then
                  the rock columns (the old face art, its bottom row continued); it replaces the
                  cliff-top cell right above a front (tools/art/mountain_layout.py add_drops)
  <family>_face   the face's lower half: the columns going on, darker toward the foot, then the
                  ground's edge (derived from the drop art, so the two halves join)

for the four cliff families: cliff (Split Ridge), snow_cliff (Wyrm's Spine), mesa_cliff (High
Mesas), basalt_cliff (Ashfall Peaks). Run after cliff_art.py / volcano_art.py (they write the
face art this one starts from, kept as <family>_drop).

  python tools/art/depth_art.py
  godot --headless --path . --script res://tools/sprite_forge.gd -- art_src/tiles/*_drop*.sprite.json art_src/tiles/*cliff_face*.sprite.json
"""
import glob
import json
import os

FAMILIES = ["cliff", "snow_cliff", "mesa_cliff", "basalt_cliff"]
DB = None


def palette_l():
    global DB
    if DB is None:
        p = json.load(open("art_src/palette.json", encoding="utf-8"))
        cols = p.get("colors", p)
        DB = {}
        for k, v in cols.items():
            if isinstance(v, str) and v.startswith("#"):
                DB[k] = 0.299 * int(v[1:3], 16) + 0.587 * int(v[3:5], 16) + 0.114 * int(v[5:7], 16)
    return DB


def darker(pal, letters):
    """Each letter -> the next darker letter among `letters` (by the palette's luminance)."""
    L = palette_l()
    ranked = sorted(letters, key=lambda c: L.get(pal.get(c, ""), 0))
    return {c: ranked[max(0, i - 1)] for i, c in enumerate(ranked)}


def lower_half(rows, pal):
    """The face's lower half: its columns (rows 3-14) continued down, darker toward the foot,
    and the original bottom row (the ground's edge) last."""
    cols = rows[3:15]                                       # 12 rows of columns
    body = cols + cols[-3:]                                 # 15 rows
    letters = sorted(set("".join(body)) - {"."})
    d1 = darker(pal, letters)
    out = []
    for y, r in enumerate(body):
        if y >= 11:
            r = "".join(d1[d1[c]] if c in d1 else c for c in r)
        elif y >= 6:
            r = "".join(d1.get(c, c) for c in r)
        out.append(r)
    out.append(rows[15])
    return out


def upper_half(rows):
    """The face's upper half: the old face (the lip, then the columns), its last row (the
    ground's edge) replaced by the column row above it, so it runs on into the lower half."""
    return rows[:15] + [rows[14]]


written = []
for fam in FAMILIES:
    for src in sorted(glob.glob("art_src/tiles/%s_face*.sprite.json" % fam)):
        suffix = os.path.basename(src)[len(fam + "_face"):-len(".sprite.json")]      # "" or "_v1"
        drop = "art_src/tiles/%s_drop%s.sprite.json" % (fam, suffix)
        if os.path.exists(drop):                            # run again: start from the kept original
            base = json.load(open(drop, encoding="utf-8"))
            orig = base["original_face"]
        else:
            base = json.load(open(src, encoding="utf-8"))
            orig = base["frames"][0]
        pal = base["palette"]
        up = dict(base, id="%s_drop%s" % (fam, suffix), frames=[upper_half(orig)], original_face=orig,
                  notes="Upper half of a two-tile cliff front (D-122): the terrace's lip and the rock columns. (tools/art/depth_art.py)")
        lo = dict(base, id="%s_face%s" % (fam, suffix), frames=[lower_half(orig, pal)],
                  notes="Lower half of a two-tile cliff front (D-122): the columns, darker toward the foot. (tools/art/depth_art.py)")
        lo.pop("original_face", None)
        for d, path in ((up, drop), (lo, src)):
            with open(path, "w", encoding="utf-8", newline="\n") as fh:
                json.dump(d, fh, indent=2)
            written.append(path)
print("depth art written:", len(written), "files")
