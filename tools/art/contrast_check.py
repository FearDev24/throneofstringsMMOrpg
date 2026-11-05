"""Art Pass 3.1 rule 1 (docs/ART_STANDARD.md): a creature differs from the floor of its habitat by
at least 15 L on average (DB32 luminance of the sprite's first frame without its outline, against
the floor tile family).

    python tools/art/contrast_check.py            # the pairs below, worst first
"""
import glob
import os
import sys

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
MIN = 15
# the outline colours (art_src/palette.json "outline" and pure black), left out of the mean
OUTLINE = {(0x1d, 0x1d, 0x1c), (0, 0, 0)}
# (category, sprite id, floor family): the habitat each creature or NPC is mostly seen on
PAIRS = [
    ("monsters", "mire_toad", "marsh_grass"), ("monsters", "fen_spitter", "marsh_grass"),
    ("monsters", "bog_lurker", "marsh_grass"), ("monsters", "spawnling", "marsh_grass"),
    ("monsters", "gloomwing", "cave_floor"), ("monsters", "orc_shaman", "fort_floor"),
    ("monsters", "orc", "fort_floor"), ("monsters", "orc_guard", "fort_floor"), ("monsters", "orc_archer", "fort_floor"),
    ("monsters", "rat", "sewer_floor"), ("monsters", "rat", "cave_floor"), ("monsters", "wolf", "grass"), ("monsters", "thornling", "grass"),
    ("monsters", "goblin", "grass"), ("monsters", "goblin", "cave_moss"), ("monsters", "skeleton", "dungeon_floor"), ("monsters", "ashen_ghoul", "dungeon_floor"),
    ("monsters", "hollow_wraith", "dungeon_floor"), ("monsters", "orc", "dungeon_floor"),
    # the Ashfall Peaks and the Magma Caverns (D-119/D-120)
    ("monsters", "ash_hound", "ash"),
    ("monsters", "ash_hound", "crust"),
    ("monsters", "ash_hound", "obsidian"),
    ("monsters", "ash_hound", "cinder_path"),
    ("monsters", "cinder_imp", "crust"),
    ("monsters", "cinder_imp", "obsidian"),
    ("monsters", "cinder_imp", "hot_rock"),
    ("monsters", "cinder_imp", "magma_cave_floor"),
    ("monsters", "basalt_golem", "hot_rock"),
    ("monsters", "basalt_golem", "obsidian"),
    ("monsters", "basalt_golem", "magma_cave_floor"),
    ("monsters", "magma_salamander", "magma_cave_floor"),
    ("monsters", "magma_salamander", "hot_rock"),
    ("monsters", "obsidian_sentinel", "magma_cave_floor"),
    ("monsters", "obsidian_sentinel", "hot_rock"),
    ("npcs", "huntmaster", "town_stone"), ("npcs", "blacksmith", "town_stone"), ("npcs", "warden", "town_stone"),
    ("npcs", "merchant", "town_stone"), ("npcs", "banker", "town_stone"), ("npcs", "captain", "town_stone"),
]


def lum(c):
    return 0.299 * c[0] + 0.587 * c[1] + 0.114 * c[2]


def sprite_l(path):
    im = Image.open(path).convert("RGBA")
    h = im.size[1]
    fr = im.crop((0, 0, h, h))
    vals = [lum(p) for p in fr.getdata() if p[3] > 0 and p[:3] not in OUTLINE]     # without its outline
    return sum(vals) / max(1, len(vals))


def floor_l(family):
    files = sorted(glob.glob(os.path.join(ROOT, "assets", "tiles", family + "*.png")))
    files = [f for f in files if os.path.basename(f)[len(family):len(family) + 1] in ("", "_", ".") or os.path.basename(f) == family + ".png"]
    if not files:
        return None
    vals = []
    for f in files[:8]:
        vals.extend(lum(p) for p in Image.open(f).convert("RGBA").getdata() if p[3] > 0)
    return sum(vals) / max(1, len(vals))


def rows():
    out = []
    for cat, sid, fam in PAIRS:
        sp = os.path.join(ROOT, "assets", cat, sid + ".png")
        fl = floor_l(fam)
        if not os.path.exists(sp) or fl is None:
            continue
        d = sprite_l(sp) - fl
        out.append((abs(d), cat, sid, fam, d))
    return sorted(out)


if __name__ == "__main__":
    bad = 0
    for a, cat, sid, fam, d in rows():
        ok = a >= MIN
        bad += 0 if ok else 1
        print("%-4s %-10s %-14s on %-12s %+6.1f L" % ("ok" if ok else "LOW", cat, sid, fam, d))
    print("%d below %d L" % (bad, MIN))
    sys.exit(0)
