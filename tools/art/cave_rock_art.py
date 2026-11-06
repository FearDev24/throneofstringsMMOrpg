"""World sweep item 2 (docs/art_review/2026-11-06_varredura.md): natural caves read as natural.

1. The cave wall's front is natural rock (ground_art.cave_face: boulders split by cracks, no
   brick courses). This writes the three cave_wall_face sources and derives the ice and sand
   ones (tools/art/ice_cave_art.py) and the magma ones (volcano_art's MAGMA_WALL table) from them.
2. The light a natural cave has of its own, hung on the wall fronts instead of torches (the
   map's `torch` block picks the sprite, colour and pace; see world_view._place_torches):
     glow_crystal  cold crystals (Crystal Hollow, the Rimefall)
     glow_quartz   amethyst (the Sand Burrows, the Frayed Approach)
     glow_fungus   glowing shelf fungi (the Mossy caves, the Peat grottos)
     lava_vein     a crack of molten rock (the Magma caves)
   Torches stay where someone lives or built the place (goblins, sewers, dungeons).

  python tools/art/cave_rock_art.py
  godot --headless --path . --script res://tools/sprite_forge.gd -- <the files it lists>
"""
import ast
import json
import subprocess
import sys

sys.path.insert(0, "tools/art")
import ground_art as G  # noqa: E402

written = []


def dump(d, path):
    with open(path, "w", encoding="utf-8", newline="\n") as fh:
        json.dump(d, fh, indent=2)
        fh.write("\n")
    written.append(path)


# 1. the fronts
for sid, g in (("cave_wall_face", G.cave_face(2)), ("cave_wall_face_v1", G.cave_face(9)),
               ("cave_wall_face_v2", G.cave_face_moss(13))):
    dump(G.tile(sid, g, G.CAVEWALL_PAL, "Cave wall front, natural rock: jagged lit lip, boulders split by cracks, "
                "shaded base (sweep 2026-11-06). (tools/art/ground_art.py via tools/art/cave_rock_art.py)"),
         "art_src/tiles/%s.sprite.json" % sid)
subprocess.run([sys.executable, "tools/art/ice_cave_art.py"], check=True)
for fam in ("ice_cave_wall_face", "sand_cave_wall_face"):
    for suf in ("", "_v1", "_v2"):
        written.append("art_src/tiles/%s%s.sprite.json" % (fam, suf))
tree = ast.parse(open("tools/art/volcano_art.py", encoding="utf-8").read())
MAGMA = next(ast.literal_eval(n.value) for n in tree.body
             if isinstance(n, ast.Assign) and getattr(n.targets[0], "id", "") == "MAGMA_WALL")
for suf in ("", "_v1", "_v2"):
    d = json.load(open("art_src/tiles/cave_wall_face%s.sprite.json" % suf, encoding="utf-8"))
    d["id"] = "magma_cave_wall_face" + suf
    d["palette"] = {k: MAGMA.get(v, v) for k, v in d["palette"].items()}
    d["notes"] = "Magma cave (D-120): cave_wall_face%s recoloured (tools/art/cave_rock_art.py)." % suf
    dump(d, "art_src/tiles/magma_cave_wall_face%s.sprite.json" % suf)

# 2. the lights: 16x16, three frames, hung like the torch (the sprite's row 5 is the face's top)
E = "." * 16
CRYSTAL = [E, E, E, E, E,
           "......1.........",
           "......wc....2...",
           "..3...wcs..wc...",
           "..wc..wcs..wcs..",
           ".wcs.wccs.wccs..",
           ".wcsiwccsiwcss..",
           ".iccsiccsiccsi..",
           "..iiiiiiiiiii...",
           "...kkkkkkkkk....",
           E, E]


def glint(rows, frame):
    """Tips 1..3 glint in turn; the rest stay lit."""
    out = []
    for r in rows:
        out.append("".join(("W" if c == str(frame + 1) else "w") if c in "123" else c for c in r))
    return out


crystal_frames = [glint(CRYSTAL, f) for f in range(3)]
dump({"id": "glow_crystal", "category": "objects", "size": 16, "outline": "none",
      "notes": "Glowing crystals growing from a cave wall front (sweep 2026-11-06): the light of a natural ice or "
               "crystal cave instead of a torch; the tips glint in turn. (tools/art/cave_rock_art.py)",
      "palette": {".": "transparent", "W": "db_white", "w": "db_ice", "c": "db_cyan", "s": "db_sky",
                  "i": "db_indigo", "k": "db_night"},
      "frames": crystal_frames}, "art_src/objects/glow_crystal.sprite.json")
dump({"id": "glow_quartz", "category": "objects", "size": 16, "outline": "none",
      "notes": "Amethyst in a sandstone cave wall (sweep 2026-11-06): glow_crystal's drawing in violet (amber "
               "read as flames on the plum rock). (tools/art/cave_rock_art.py)",
      "palette": {".": "transparent", "W": "db_white", "w": "db_pink", "c": "db_purple", "s": "db_rose",
                  "i": "db_plum", "k": "db_night"},
      "frames": crystal_frames}, "art_src/objects/glow_quartz.sprite.json")

FUNGUS = [E, E, E, E, E, E,
          "....llll........",
          "...lg1gglk......",
          "...kttttk..lll..",
          "...........lg2gl",
          "...........kttk.",
          "..lll...........",
          ".lg3gl..........",
          ".kttk...........",
          E, E]
fungus_frames = []
for f in range(3):
    fungus_frames.append(["".join(("G" if c == str(f + 1) else "g") if c in "123" else c for c in r) for r in FUNGUS])
dump({"id": "glow_fungus", "category": "objects", "size": 16, "outline": "none",
      "notes": "Glowing shelf fungi on a cave wall front (sweep 2026-11-06): the light of the mossy and peat caves "
               "instead of torches; their spots brighten in turn. (tools/art/cave_rock_art.py)",
      "palette": {".": "transparent", "l": "db_lime", "g": "db_green", "G": "db_ice", "t": "db_teal",
                  "k": "db_charcoal"},
      "frames": fungus_frames}, "art_src/objects/glow_fungus.sprite.json")

# the vein: a crack down the face, a bright pulse running down it
VEIN = [(7, 6), (7, 7), (7, 8), (6, 9), (7, 9), (7, 10), (8, 11), (9, 11), (8, 12), (7, 12), (7, 13), (6, 14)]
vein_frames = []
for f in range(3):
    g = [list(E) for _ in range(16)]
    for i, (x, y) in enumerate(VEIN):
        for dx, dy in ((-1, 0), (1, 0)):
            if g[y][x + dx] == ".":
                g[y][x + dx] = "u"
        hot = (i - f * 4) % 12
        g[y][x] = "y" if hot < 2 else ("o" if hot < 5 else "r")
    for x, y in VEIN:
        g[y][x] = g[y][x]
    vein_frames.append(["".join(r) for r in g])
dump({"id": "lava_vein", "category": "objects", "size": 16, "outline": "none",
      "notes": "A crack of molten rock in a magma cave wall (sweep 2026-11-06): the light of the magma caves "
               "instead of torches; a bright pulse runs down it. (tools/art/cave_rock_art.py)",
      "palette": {".": "transparent", "y": "db_yellow", "o": "db_orange", "r": "db_crimson", "u": "db_umber"},
      "frames": vein_frames}, "art_src/objects/lava_vein.sprite.json")
print(" ".join(written))
