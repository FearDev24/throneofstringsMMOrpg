"""Ambient animation frames (Art Pass 3.1, D-090): turns approved still art into short loops.

    PYTHONUTF8=1 python tools/art/ambient_anim_art.py          # after the art generators
    godot --headless --path . --script res://tools/sprite_forge.gd -- all

Run it AFTER the generators that draw the base art (orc_fortress_art.py, swamp_art.py,
swamp_objects_art.py): it reads frame 0 of each listed sprite in art_src/ and rewrites the sheet
with the loop, so the approved still stays frame 0 and the base generator stays the source of
the drawing. It is idempotent.

Rules (STRINGS_ART_DIRECTION_GUIDE.md section 11, docs/ANIMATION.md):
- 3-4 frames, small moves: 1 px of sway or a one-step colour change; nothing jumps.
- Only what is made of fire, cloth, water or light moves; wood, stone and metal stay still.
- DawnBringer-32 only; the outline is recomputed by sprite_forge for every frame.
- Timing and the frame order live in resources/data/sprites.json (idle_frames, frame_ms); the
  client gives every cell / object its own phase, so neighbours never move in step.

Kinds:
  flame  fire pixels (white / yellow / orange) sway at the tip and change heat
  cloth  a banner's cloth waves: rows below the top shift 1 px in a travelling wave
  pulse  the glow colours of a ramp step brighter / darker together (pearl light, spores,
         clean water, a beating heart)
"""
import json
import os

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SRC = os.path.join(ROOT, "art_src")
SPRITES = os.path.join(ROOT, "resources", "data", "sprites.json")

FIRE = ["db_white", "db_yellow", "db_orange"]          # hottest first


def load(cat, sid):
    p = os.path.join(SRC, cat, sid + ".sprite.json")
    return p, json.load(open(p, encoding="utf-8"))


def grid(rows):
    return [list(r) for r in rows]


def letter_for(pal, name):
    for k, v in pal.items():
        if v == name:
            return k
    for k in "0123456789#%&+=~^":
        if k not in pal:
            pal[k] = name
            return k
    raise SystemExit("palette full")


def h(x, y, k):
    v = (x * 374761393 + y * 668265263 + k * 2246822519) & 0xFFFFFFFF
    v = ((v ^ (v >> 13)) * 1274126177) & 0xFFFFFFFF
    return ((v ^ (v >> 16)) & 0xFFFF) / 65536.0


def flame(g, pal, k, n):
    """Frame k of n: the top of the fire sways (rows above the fire's middle shift by a sine of
    the row and the frame, 1 px at most) and a few pixels change heat."""
    fire = {letter_for(pal, c): i for i, c in enumerate(FIRE) if c in pal.values()}
    if not fire:
        return g
    H, W = len(g), len(g[0])
    ys = [y for y in range(H) for x in range(W) if g[y][x] in fire]
    if not ys:
        return g
    top, bottom = min(ys), max(ys)
    mid = (top + bottom) // 2
    out = [r[:] for r in g]
    import math
    for y in range(top, mid + 1):
        s = int(round(math.sin(2 * math.pi * k / n + (y - top) * 0.9) * (1.0 if y < mid else 0.5)))
        if s == 0:
            continue
        row = [g[y][x] if g[y][x] in fire else None for x in range(W)]
        for x in range(W):
            if row[x] is not None and out[y][x] in fire:
                out[y][x] = "."                                        # lift the fire pixel...
        for x in range(W):
            if row[x] is not None and 0 <= x + s < W and (g[y][x + s] in fire or g[y][x + s] == "."):
                out[y][x + s] = row[x]                                 # ...and set it down 1 px over
    order = sorted(fire, key=lambda c: fire[c])                       # hottest first
    for y in range(H):
        for x in range(W):
            c = out[y][x]
            if c in fire and h(x, y, k) < 0.22:
                i = fire[c] + (1 if h(x, y, k + 7) < 0.5 else -1)
                out[y][x] = order[max(0, min(len(order) - 1, i))]
    return out


def cloth(g, pal, k, n, cloth_colours, rows=5):
    """A banner waves: the lowest `rows` rows of the cloth (its torn hem) shift by -1, 0 or +1 px
    in a wave travelling down; pole and frame pixels never move or get covered."""
    import math
    H, W = len(g), len(g[0])
    cl = {l for l, v in pal.items() if v in cloth_colours}
    ys = [y for y in range(H) for x in range(W) if g[y][x] in cl]
    if not ys:
        return g
    bottom = max(ys)
    out = [r[:] for r in g]
    for y in range(bottom - rows + 1, bottom + 1):
        s = int(round(math.sin(2 * math.pi * k / n - (bottom - y) * 0.8)))
        if s == 0:
            continue
        src = [x for x in range(W) if g[y][x] in cl]
        for x in src:
            out[y][x] = "."
        for x in src:
            t = x + s
            if 0 <= t < W and (g[y][t] in cl or g[y][t] == "."):
                out[y][t] = g[y][x]
            elif out[y][x] == ".":
                out[y][x] = g[y][x]                                    # blocked by the pole: stays
    return out


def pulse(g, pal, k, n, ramp, shape=(0, 1, 0, -1)):
    """The colours of `ramp` (brightest first) step together by `shape[k]`."""
    letters = [letter_for(pal, c) if c in pal.values() else None for c in ramp]
    idx = {l: i for i, l in enumerate(letters) if l is not None}
    if not idx:
        return g
    off = shape[k % len(shape)]
    out = [r[:] for r in g]
    for y in range(len(g)):
        for x in range(len(g[0])):
            c = g[y][x]
            if c in idx:
                j = max(0, min(len(ramp) - 1, idx[c] - off))
                out[y][x] = letter_for(pal, ramp[j])
    return out


PEARL = ["db_white", "db_cyan", "db_teal", "db_navy"]
VENOM = ["db_lime", "db_green", "db_olive", "db_darkolive"]
BREW = ["moss_hi", "db_moss", "db_olive", "db_darkolive"]
LANTERN = ["db_lime", "db_green", "db_olive"]

# sprite -> (category, kind, frames, frame_ms, extra)
SPEC = {
    # Orc Fortress
    "brazier": ("objects", "flame", 4, 120, {}),
    "orc_campfire": ("objects", "flame", 4, 110, {}),
    "war_altar_lit": ("objects", "flame", 4, 115, {}),
    "orc_totem_horn_lit": ("objects", "flame", 3, 170, {}),
    "orc_totem_axe_lit": ("objects", "flame", 3, 170, {}),
    "orc_totem_skull_lit": ("objects", "flame", 3, 170, {}),
    "orc_totem_banner_lit": ("objects", "flame", 3, 170, {}),
    "chief_seal_lit": ("objects", "flame", 3, 160, {}),
    "orc_banner": ("objects", "cloth", 4, 240, {"cloth": ["db_crimson", "db_rose", "db_plum", "db_night", "db_white", "db_peach"]}),
    "orc_banner_sign": ("objects", "cloth", 4, 240, {"cloth": ["db_crimson", "db_rose", "db_plum", "db_night", "db_white", "db_peach"]}),
    "orc_cauldron": ("objects", "pulse", 4, 260, {"ramp": BREW}),
    # swamp and caves
    "fungus_cluster": ("objects", "pulse", 4, 320, {"ramp": PEARL}),
    "stilt_lamp": ("objects", "pulse", 3, 180, {"ramp": LANTERN, "shape": (0, 1, 0)}),
    # the Sanctum
    "spring_spawn_lit": ("objects", "pulse", 4, 240, {"ramp": PEARL}),
    "spring_fungus_lit": ("objects", "pulse", 4, 240, {"ramp": PEARL}),
    "spring_venom_lit": ("objects", "pulse", 4, 240, {"ramp": PEARL}),
    "spring_fungus": ("objects", "pulse", 4, 300, {"ramp": ["db_pink", "db_purple", "db_plum"]}),
    "sanctum_wellhead_lit": ("objects", "pulse", 4, 220, {"ramp": PEARL}),
    "sluice_valve_moon_lit": ("objects", "pulse", 3, 160, {"ramp": PEARL, "shape": (0, 1, -1)}),
    "sluice_valve_sun_lit": ("objects", "pulse", 3, 160, {"ramp": PEARL, "shape": (0, 1, -1)}),
    "sluice_valve_root_lit": ("objects", "pulse", 3, 160, {"ramp": PEARL, "shape": (0, 1, -1)}),
    "heart_vein_water_lit": ("objects", "pulse", 4, 230, {"ramp": PEARL}),
    "heart_vein_stone_lit": ("objects", "pulse", 4, 230, {"ramp": ["db_white", "db_ice", "db_steel", "db_slate"]}),
    "heart_vein_brood_lit": ("objects", "pulse", 4, 230, {"ramp": VENOM}),
    "brood_cradle_lit": ("objects", "pulse", 4, 300, {"ramp": ["db_white", "db_ice", "db_steel"]}),
    "mire_heart": ("objects", "pulse", 4, 260, {"ramp": PEARL, "shape": (0, 1, 1, 0)}),
    "mire_portal": ("objects", "pulse", 4, 200, {"ramp": PEARL}),
}


# sprites whose frames come from their own generator (only their timing is set here)
TIMING = {"orc_portal_lit": (4, 120)}


def build():
    anims = {sid: {"frame_ms": ms, "idle_frames": list(range(n))} for sid, (n, ms) in TIMING.items()}
    for sid, (cat, kind, n, ms, extra) in SPEC.items():
        p, d = load(cat, sid)
        pal = d["palette"]
        base = grid(d["frames"][0])
        frames = []
        for k in range(n):
            if kind == "flame":
                g = flame(base, pal, k, n)
            elif kind == "cloth":
                g = cloth(base, pal, k, n, extra["cloth"])
            else:
                g = pulse(base, pal, k, n, extra["ramp"], extra.get("shape", (0, 1, 0, -1)))
            frames.append(["".join(r) for r in (base if k == 0 else g)])
        d["frames"] = frames
        d["notes"] = d["notes"].split(" [anim")[0] + " [anim: %s, %d frames, %d ms; tools/art/ambient_anim_art.py]" % (kind, n, ms)
        with open(p, "w", encoding="utf-8", newline="\n") as fh:
            json.dump(d, fh, indent=2)
            fh.write("\n")
        anims[sid] = {"frame_ms": ms, "idle_frames": list(range(n))}
    # timing in resources/data/sprites.json (one line per sprite, like the rest of the file)
    raw = open(SPRITES, encoding="utf-8", newline="").read()
    nl = "\r\n" if "\r\n" in raw else "\n"
    import re
    for sid, a in anims.items():
        raw = re.sub(r'    "%s": \{[^\r\n]*\},?\r?\n' % re.escape(sid), "", raw)
        anchor = raw.index('    "spindle_hound"')
        raw = raw[:anchor] + '    "%s": %s,' % (sid, json.dumps(a)) + nl + raw[anchor:]
    open(SPRITES, "w", encoding="utf-8", newline="").write(raw)
    json.loads(raw)
    return len(anims)


if __name__ == "__main__":
    print("animated sprites:", build())
