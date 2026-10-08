"""Strings key art (D-073): a staged boss fight at the game's own pixel scale, built from the
real sprites, tiles and effects. 240x135 art pixels, 8 screen pixels each at 1920x1080: the four
vocations on the left, the Unspooler and its creatures coming out of a rift on the right,
spells and a loose thread crossing the middle (kept calm for the logo and the login panel).
Light is added after the upscale: torches, the rift, the spells. No drop shadows.

    python tools/art/key_art.py      -> assets/ui/key_art.png (960x540, the game's login and
                                        lobby backdrop) and site/img/key_art.jpg (1920x1080)
"""
from PIL import Image, ImageDraw, ImageChops
import os, random, math

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
W, H, K = 240, 135, 8
rnd = random.Random(11)

def A(rel):
    return Image.open(os.path.join(ROOT, "assets", rel)).convert("RGBA")

def fr(rel, i, w, h=None):
    s = A(rel)
    h = h or s.height
    return s.crop((i * w, 0, i * w + w, h))

scene = Image.new("RGBA", (W, H), (0, 0, 0, 255))
d = ImageDraw.Draw(scene)

# ---- back wall with torches, broken open by the rift on the right ----
wall_h = 36
wf = A("tiles/dungeon_wall_face.png")
for y in range(0, wall_h, 16):
    for x in range(0, W, 16):
        scene.alpha_composite(wf, (x, y))
d.rectangle((0, wall_h - 2, W, wall_h - 1), fill=(30, 22, 40, 255))      # wall foot
# the rift: a torn hole in the wall, void and stars inside, a portal at its heart
rx, ry, rw, rh = 178, 0, 58, 46
for yy in range(rh):
    for xx in range(rw):
        nx, ny = (xx - rw / 2) / (rw / 2), (yy - rh / 2) / (rh / 2)
        ragged = 0.82 + 0.18 * math.sin(xx * 1.7 + yy * 0.9) * math.cos(yy * 1.3)
        if nx * nx + ny * ny < ragged:
            t = math.sqrt(nx * nx + ny * ny)
            c = (int(40 + 70 * (1 - t)), int(14 + 20 * (1 - t)), int(60 + 90 * (1 - t)))
            scene.putpixel((rx + xx, ry + yy), c + (255,))
            if 0.7 < nx * nx + ny * ny < ragged:
                scene.putpixel((rx + xx, ry + yy), (215, 120, 235, 255))      # glowing torn edge
for _ in range(26):
    xx, yy = rnd.randrange(rw), rnd.randrange(rh)
    nx, ny = (xx - rw / 2) / (rw / 2), (yy - rh / 2) / (rh / 2)
    if nx * nx + ny * ny < 0.55:
        scene.putpixel((rx + xx, ry + yy), (250, 240, 255, 255))
scene.alpha_composite(fr("effects/portal_anim.png", 3, 24), (rx + rw // 2 - 12, ry + rh // 2 - 12))
torch = fr("objects/wall_torch.png", 1, 16)
torches = [(22, 12), (86, 12), (150, 12)]
for tx, ty in torches:
    scene.alpha_composite(torch, (tx, ty))

# ---- floor: the boss room's tiles, with old corpses and fire on the ground ----
floors = [A("tiles/dungeon_floor.png")] + [A("tiles/dungeon_floor_v%d.png" % i) for i in range(1, 6)]
for y in range(wall_h - 4, H, 16):
    for x in range(0, W, 16):
        scene.alpha_composite(rnd.choice(floors), (x, y))
d.rectangle((0, wall_h - 2, W, wall_h - 1), fill=(30, 22, 40, 255))
for name, x, y in [("rock_small", 4, 108), ("rock_small", 120, 112), ("stalagmite", 2, 30)]:
    scene.alpha_composite(A("objects/%s.png" % name), (x, y))
# threads the Unspooler has pulled loose across the floor
for fx, fy in [(160, 64), (226, 76)]:
    scene.alpha_composite(fr("effects/field_energy.png", rnd.randrange(3), 16), (fx, fy))
for fx, fy in [(128, 80), (142, 84)]:
    scene.alpha_composite(fr("effects/field_fire.png", rnd.randrange(3), 16), (fx, fy))


# ---- actors, drawn by their feet (lower ones in front) ----
actors = [
    # the Unspooler in front of its rift
    (fr("monsters/unspooler.png", 6, 32), 190, 24),
    (fr("monsters/gloomwing.png", 1, 16), 160, 22),
    (fr("monsters/gloomwing.png", 6, 16).transpose(Image.FLIP_LEFT_RIGHT), 222, 34),
    (fr("monsters/spindle_hound.png", 6, 16).transpose(Image.FLIP_LEFT_RIGHT), 150, 70),
    (fr("monsters/threadbound_sentinel.png", 6, 16), 214, 60),
    (fr("monsters/frayed_revenant.png", 6, 16), 178, 80),
    (fr("monsters/hollow_wraith.png", 6, 16), 214, 94),
    (fr("monsters/loomstalker.png", 6, 16), 170, 104),
    # the party
    (fr("characters/cleric.png", 7, 16), 18, 74),
    (fr("characters/mage.png", 7, 16), 40, 62),
    (fr("characters/archer.png", 4, 16), 42, 94),
    (fr("characters/warrior.png", 7, 16), 68, 78),
]
for spr, x, y in sorted(actors, key=lambda a: a[2] + a[0].height):
    scene.alpha_composite(spr, (x, y))

# ---- spells in flight and landing ----
scene.alpha_composite(fr("effects/fx_ult_fire.png", 2, 32), (140, 58))      # fireball bursting on the hound
scene.alpha_composite(fr("effects/fx_ult_holy.png", 2, 32), (208, 42))      # holy pillar on the sentinel
scene.alpha_composite(fr("effects/fx_ult_ice.png", 2, 32), (170, 88))       # ice spikes under the revenant
scene.alpha_composite(fr("effects/bolt_fire.png", 0, 16), (104, 64))        # the mage's next fireball
scene.alpha_composite(fr("effects/bolt_ice.png", 1, 16), (96, 98))
scene.alpha_composite(fr("effects/bolt_holy.png", 2, 16), (118, 44))
scene.alpha_composite(fr("effects/fx_heal.png", 2, 16), (68, 66))           # the cleric's heal on the warrior
scene.alpha_composite(fr("effects/fx_holy.png", 2, 16), (24, 62))
# a loose thread from the Unspooler's spindle to the warrior's sword: the duel of the scene
pts = []
for i in range(0, 61):
    t = i / 60
    x = 198 + (82 - 198) * t
    y = 50 + (80 - 50) * t + 8 * math.sin(math.pi * t)
    pts.append((round(x), round(y)))
for x, y in pts:
    scene.putpixel((x, y), (230, 110, 210, 255))

# ---- upscale, then light ----
big = scene.resize((W * K, H * K), Image.NEAREST).convert("RGB")
BW, BH = big.size

def radial(cx, cy, r, rgb, power=1.0):
    """An additive light: rgb at the centre fading to black at radius r (screen pixels)."""
    L = Image.new("RGB", (BW, BH), (0, 0, 0))
    ld = ImageDraw.Draw(L)
    steps = 48
    for s in range(steps, 0, -1):
        rr = r * s / steps
        f = (1 - s / steps) ** 1.8 * power
        ld.ellipse((cx - rr, cy - rr, cx + rr, cy + rr), fill=tuple(int(c * f) for c in rgb))
    return L

# ambient darkness: the room is lit only by what burns and glows
amb = Image.new("RGB", (BW, BH), (62, 56, 90))
lit = ImageChops.multiply(big, amb)
lights = Image.new("RGB", (BW, BH), (0, 0, 0))
for tx, ty in torches:
    lights = ImageChops.add(lights, radial((tx + 8) * K, (ty + 6) * K, 360, (255, 170, 90), 0.9))
lights = ImageChops.add(lights, radial((rx + rw // 2) * K, (ry + rh // 2 + 10) * K, 760, (190, 90, 255), 1.0))
lights = ImageChops.add(lights, radial(156 * K, 74 * K, 420, (255, 140, 50), 1.0))
lights = ImageChops.add(lights, radial(224 * K, 62 * K, 300, (255, 230, 120), 0.9))
lights = ImageChops.add(lights, radial(186 * K, 108 * K, 260, (120, 210, 255), 0.8))
lights = ImageChops.add(lights, radial(52 * K, 84 * K, 560, (255, 210, 150), 0.8))
lights = ImageChops.add(lights, radial(112 * K, 72 * K, 200, (255, 150, 60), 0.8))
# light reveals the scene's colours (multiply by the light), plus a little glow on top
revealed = ImageChops.multiply(big, ImageChops.add(amb, lights))
final = ImageChops.add(revealed, Image.eval(lights, lambda v: v // 6))
# vignette and a darker middle band where the logo / login panel go
vig = Image.new("L", (BW, BH), 0)
vd = ImageDraw.Draw(vig)
for s in range(60, 0, -1):
    f = s / 60
    vd.ellipse((BW / 2 - BW * 0.75 * f, BH * 0.45 - BH * 0.85 * f, BW / 2 + BW * 0.75 * f, BH * 0.45 + BH * 0.85 * f),
               fill=int(255 * (1 - f) ** 0.6))
final = Image.composite(final, Image.new("RGB", (BW, BH), (6, 4, 12)), vig)
final.resize((BW // 2, BH // 2), Image.NEAREST).save(os.path.join(ROOT, "assets/ui/key_art.png"), optimize=True)
final.save(os.path.join(ROOT, "site/img/key_art.jpg"), quality=88, optimize=True, progressive=True)
print("wrote assets/ui/key_art.png and site/img/key_art.jpg")
