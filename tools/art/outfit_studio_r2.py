"""Outfit Studio — second round (Update 3.1.5, docs/OUTFIT_STUDIO.md).

Round two of the definitive outfits, for the owner's visual review only:
- the five refined proposals (Huntsman, Ranger, Warden, Thread Weaver, Herald), next to the
  first round (tools/art/outfit_proposals.py, kept as it was) and to production;
- new, original outfits tied to the regions and the lore, each one complete and unique.

Isolated from production like round one: it never writes art_src/ or assets/, the game never
reads it, and nothing here enables an outfit in the client. Output: design/outfit_studio_r2/.

Poses come from the production frame builder (outfit_art._frames), so every sheet is the real
[IDLE][WALK_A][WALK_B][BLINK][ATTACK_A][ATTACK_B][CAST_A][CAST_B] layout. Round two adds
"anim": per-frame pixel edits on top of the built poses (a cape that sways on a step, wings
that lift, a tail that swings), still one complete sheet per view: no layers, no modular parts.

    PYTHONUTF8=1 python tools/art/outfit_studio_r2.py
"""
import json, os, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import outfit_art as oa            # noqa: E402  production frame builder (read only)
import outfit_proposals as r1      # noqa: E402  round one (read only): checks, rendering, R1 designs

ROOT = r1.ROOT
OUT = os.path.join(ROOT, "design", "outfit_studio_r2")
SCENES = os.path.join(ROOT, "design", "outfit_studio_r2", "_scenes")     # real game captures (map area)

import outfit_studio_r2_designs as D   # noqa: E402  the designs themselves

REFINED = D.REFINED      # round two of the five outfits that have addons today
CONCEPTS = D.CONCEPTS    # new outfits

# Frame order of the real sheets and how the client plays them (resources/data/sprites.json,
# client/scripts/world/entity_view.gd): walk [1, 0, 2, 0], one step per 4 px walked; attack
# [4, 5] and cast [6, 7, 6, 7] at 80 ms a pose; a 130 ms blink (frame 3) now and then.
POSES = ["IDLE", "WALK_A", "WALK_B", "BLINK", "ATTACK_A", "ATTACK_B", "CAST_A", "CAST_B"]


def frames_of(view):
    """The eight frames of a view: production poses, then this design's per-frame edits."""
    fr = [[list(r) for r in f] for f in r1.view_frames(view)]
    for fi, edits in view.get("anim", {}).items():
        for (x, y, ch) in edits:
            fr[fi][y][x] = ch
    return [["".join(r) for r in f] for f in fr]


def check(pid, p):
    """Round one's rules on every final frame: DawnBringer-32 (+ skin / eye anchors), dye
    channels never shared with another material or with each other, pixels inside 1..14."""
    errs = []
    pal = pal_of(p)
    dye_letters = set(p["dye"].get("primary", [])) | set(p["dye"].get("secondary", []))
    dye_cols = {r1.hexof(pal[k]) for k in dye_letters}
    both = {r1.hexof(pal[k]) for k in p["dye"].get("primary", [])} & {r1.hexof(pal[k]) for k in p["dye"].get("secondary", [])}
    if both:
        errs.append("%s: dye channels share %s" % (pid, sorted(both)))
    for vid in ("s", "side", "n"):
        if vid not in p["views"]:
            errs.append("%s: no %s view" % (pid, vid)); continue
        for fi, f in enumerate(frames_of(p["views"][vid])):
            if len(f) != 16 or any(len(r) != 16 for r in f):
                errs.append("%s %s f%d: not 16x16" % (pid, vid, fi)); continue
            for y, row in enumerate(f):
                for x, ch in enumerate(row):
                    if ch == ".":
                        continue
                    if not (1 <= x <= 14 and 1 <= y <= 14):
                        errs.append("%s %s f%d: pixel at %d,%d outside 1..14" % (pid, vid, fi, x, y))
                    if ch not in pal:
                        errs.append("%s %s f%d: letter %r has no colour" % (pid, vid, fi, ch)); continue
                    h = r1.hexof(pal[ch])
                    if h not in r1.DB32 and h not in r1.ANCHORS:
                        errs.append("%s: %r = %s is not DawnBringer-32" % (pid, ch, pal[ch]))
                    if ch not in dye_letters and h in dye_cols:
                        errs.append("%s %s: %r (%s) shares a dye colour" % (pid, vid, ch, pal[ch]))
    return errs


def all_designs():
    return {**{k: dict(v, kind="refined") for k, v in REFINED.items()},
            **{k: dict(v, kind="concept") for k, v in CONCEPTS.items()}}


# ------------------------------------------------------------------ images
def pal_of(p):
    # the cast glint ("*", "+") may be set by a design whose dye uses the default colours
    return {"*": "db_white", "+": "db_yellow", **p["pal"]}


def sheet_png(p, vid):
    from PIL import Image
    fr = frames_of(p["views"][vid])
    im = Image.new("RGBA", (16 * 8, 16), (0, 0, 0, 0))
    for i, f in enumerate(fr):
        im.paste(r1.render(f, pal_of(p), 1), (16 * i, 0))
    return im


def big(im, s):
    from PIL import Image
    return im.resize((im.width * s, im.height * s), Image.NEAREST)


def frame_img(p, vid, fi, sc=1, flip=False):
    from PIL import ImageOps
    im = r1.render(frames_of(p["views"][vid])[fi], pal_of(p), sc)
    return ImageOps.mirror(im) if flip else im


def board(pid, p):
    """Large board: the three views at 8x, then the eight poses of each view at 5x, labelled."""
    from PIL import Image, ImageDraw
    sc, sm = 8, 5
    W = 8 * (16 * sm + 8) + 170
    H = 90 + 16 * sc + 30 + 3 * (16 * sm + 46)
    img = Image.new("RGB", (W, H), (58, 66, 52))
    d = ImageDraw.Draw(img)
    d.text((14, 10), p["name"], font=r1._font(22, True), fill=(251, 242, 54))
    d.text((14, 40), p.get("tagline", ""), font=r1._font(14), fill=(230, 230, 230))
    for i, vid in enumerate(("s", "side", "n")):
        im = frame_img(p, vid, 0, sc)
        img.paste(im, (170 + i * (16 * sc + 30), 70), im)
        d.text((170 + i * (16 * sc + 30), 70 + 16 * sc + 2), {"s": "frente", "side": "lado", "n": "costas"}[vid],
               font=r1._font(13), fill=(220, 220, 220))
    y = 90 + 16 * sc + 30
    for vid in ("s", "side", "n"):
        d.text((10, y + 30), {"s": "frente", "side": "lado", "n": "costas"}[vid], font=r1._font(14, True), fill=(255, 255, 255))
        for i in range(8):
            im = frame_img(p, vid, i, sm)
            img.paste(im, (170 + i * (16 * sm + 8), y), im)
            if vid == "s":
                d.text((170 + i * (16 * sm + 8), y - 18), POSES[i], font=r1._font(11), fill=(200, 200, 200))
        y += 16 * sm + 46
    return img


def compare_rounds(pid):
    """Production (no addon / both), round one, round two: the three views at 6x."""
    from PIL import Image, ImageDraw
    p2 = REFINED[pid]
    p1 = r1.PROPOSALS[pid]
    sc = 6
    cell = 16 * sc + 12
    rows = []
    for both, label in ((False, "Produção, sem addons"), (True, "Produção, com os dois addons")):
        fr, cpal = r1.current_frames(pid, both)
        rows.append((label, {v: r1.render(fr[v][0], cpal, sc) for v in ("s", "side", "n")}))
    rows.append(("1ª rodada", {v: r1.render(r1.view_frames(p1["views"][v])[0], {**p1["pal"], "*": "db_white", "+": "db_yellow"}, sc) for v in ("s", "side", "n")}))
    rows.append(("2ª rodada (nova)", {v: frame_img(p2, v, 0, sc) for v in ("s", "side", "n")}))
    W = 230 + 3 * cell
    H = 50 + len(rows) * (cell + 8)
    img = Image.new("RGB", (W, H), (58, 66, 52))
    d = ImageDraw.Draw(img)
    d.text((12, 10), "%s: produção x 1ª rodada x 2ª rodada" % p2["name"], font=r1._font(18, True), fill=(251, 242, 54))
    y = 46
    for label, ims in rows:
        d.text((12, y + cell // 2 - 10), label, font=r1._font(14, True) if "2ª" in label else r1._font(14),
               fill=(251, 242, 54) if "2ª" in label else (255, 255, 255))
        for i, v in enumerate(("s", "side", "n")):
            img.paste(ims[v], (230 + i * cell, y), ims[v])
        y += cell + 8
    return img


def gif(p, path, sc=4):
    """A demo in the client's own timing: walking down (front), across (side, moving 4 px a
    step on a floor strip), up (back), then a blink, an attack and a cast, at sc x."""
    from PIL import Image
    tile = Image.open(os.path.join(ROOT, "assets", "tiles", p.get("ground", "grass") + ".png")).convert("RGBA")
    W, H = 80, 24
    floor = Image.new("RGBA", (W, H))
    for x in range(0, W, 16):
        for y in range(0, H, 16):
            floor.paste(tile, (x, y))
    frames, durations = [], []

    def put(fi, vid, x, flip=False, ms=150):
        bg = floor.copy()
        im = frame_img(p, vid, fi, 1, flip)
        bg.paste(im, (int(x), 4), im)
        frames.append(big(bg, sc).convert("P", palette=Image.ADAPTIVE, colors=255))
        durations.append(ms)

    for k in range(8):                                  # walking toward the camera
        put([1, 0, 2, 0][k % 4], "s", 32)
    for k in range(16):                                 # across, 4 px a step
        put([1, 0, 2, 0][k % 4], "side", 4 + k * 4)
    for k in range(16):                                 # and back, facing left (flipped)
        put([1, 0, 2, 0][k % 4], "side", 64 - k * 4, True)
    for k in range(8):                                  # walking away
        put([1, 0, 2, 0][k % 4], "n", 32)
    put(0, "s", 32, ms=700)
    put(3, "s", 32, ms=130)                             # blink
    put(0, "s", 32, ms=500)
    for _ in range(2):                                  # attack (side)
        put(0, "side", 32, ms=300)
        put(4, "side", 32, ms=80)
        put(5, "side", 32, ms=160)
    put(0, "side", 32, ms=300)
    for fi in (6, 7, 6, 7, 6, 7):                       # cast (side)
        put(fi, "side", 32, ms=80)
    put(0, "side", 32, ms=600)
    frames[0].save(path, save_all=True, append_images=frames[1:], duration=durations, loop=0, disposal=2)


SCENE_OF = {   # design -> real capture of its region (design/outfit_studio_r2/_scenes/, 1366x768 at 1x)
    "huntsman": "greenwood", "ranger": "greenwood", "warden": "town", "thread_weaver": "frostfen",
    "herald": "town", "wyrmslayer": "frostfen", "sunscar_nomad": "sunscar", "ashen_exorcist": "ashen",
    "tusk_raider": "rootwood", "needlebearer": "frayed", "patchwork_knight": "frayed",
    "grove_keeper": "rootwood", "tunnel_delver": "sewers", "portal_chronicler": "town", "festival_dancer": "town",
}
PLAYER_AT = (518, 299)      # top-left of the player's sprite in these 1366x768 captures (the game at 2x)


def scene_preview(pid, p):
    """The design standing in a real game capture of its region, next to the player (Bram), at
    the game's own scale: the captures are the game at 2x, so the sprites go in at 2x, on the
    player's baseline. The image is 1:1 with the screen (the catalogue enlarges it, pixelated)."""
    from PIL import Image
    path = os.path.join(SCENES, SCENE_OF.get(pid, "town") + ".png")
    if not os.path.exists(path):
        return None
    cap = Image.open(path).convert("RGBA")
    px, py = PLAYER_AT
    box = (px - 176, py - 72, px + 208, py + 80)
    bg = cap.crop(box)
    spots = [(px - 132, "s", False), (px - 88, "side", False), (px + 52, "side", True), (px + 96, "n", False)]
    for (x, vid, flip) in spots:
        im = big(frame_img(p, vid, 0, 1, flip), 2)
        bg.paste(im, (x - box[0], py - box[1]), im)
    return bg


def dye_grid(designs, sc=4):
    """Every design in the twelve colours of outfits.json, primary then secondary channel: the
    dye shader's shade-for-shade swap (light to dark). Wood, metal, skin must never change."""
    from PIL import Image, ImageDraw
    cols = json.load(open(os.path.join(ROOT, "resources", "data", "outfits.json"), encoding="utf-8"))["colors"]
    rows = [(pid, part) for pid, p in designs.items() for part in ("primary", "secondary") if p["dye"].get(part)]
    cell = 16 * sc + 8
    W = 250 + (len(cols) + 1) * cell
    H = 40 + len(rows) * (cell + 4)
    img = Image.new("RGB", (W, H), (40, 36, 48))
    d = ImageDraw.Draw(img)
    d.text((250, 10), "Original", font=r1._font(12), fill=(230, 230, 230))
    for i, c in enumerate(cols):
        d.text((250 + (i + 1) * cell, 10), c["name"], font=r1._font(12), fill=(230, 230, 230))
    y = 34
    for pid, part in rows:
        p = designs[pid]
        d.text((8, y + cell // 2 - 8), "%s - %s" % (p["name"], "principal" if part == "primary" else "secundária"),
               font=r1._font(13, True), fill=(251, 242, 54))
        letters = p["dye"][part]
        frame = frames_of(p["views"]["s"])[0]
        for k in range(len(cols) + 1):
            pal = pal_of(p)
            if k > 0:
                shades = cols[k - 1]["shades"]
                order = sorted({r1.hexof(p["pal"][ch]) for ch in letters}, key=lambda h: -sum(r1.rgb(h)))
                for ch in letters:
                    pal[ch] = shades[min(order.index(r1.hexof(p["pal"][ch])), len(shades) - 1)]
            im = r1.render(frame, pal, sc)
            img.paste(im, (250 + k * cell, y), im)
        y += cell + 4
    return img


def production_looks():
    """The nine production outfits as players see them today: the four base outfits and the
    five quest outfits with both addons (their most complete look), frame 0 of each view."""
    from PIL import Image
    out = []
    for oid in ("warrior", "archer", "mage", "cleric"):
        fr = {}
        for vid, suf in (("s", "_s"), ("side", ""), ("n", "_n")):
            im = Image.open(os.path.join(ROOT, "assets", "characters", oid + suf + ".png")).convert("RGBA")
            fr[vid] = im.crop((0, 0, 16, 16))
        out.append((oid.capitalize(), fr))
    for oid in ("huntsman", "ranger", "warden", "thread_weaver", "herald"):
        fr = {}
        for vid, suf in (("s", "_s"), ("side", ""), ("n", "_n")):
            im = Image.open(os.path.join(ROOT, "assets", "characters", "outfit_%s_a3%s.png" % (oid, suf))).convert("RGBA")
            fr[vid] = im.crop((0, 0, 16, 16))
        out.append((r1.PROPOSALS[oid]["name"] if oid in r1.PROPOSALS else oid, fr))
    return out


def collection(sc=4):
    """Three bands: production today, the five refined, the new concepts; three views each,
    on four of the game's grounds (grass, fortress stone, peat, Sanctum)."""
    from PIL import Image, ImageDraw
    bands = [("Produção hoje (9 outfits; os de quest com os dois addons)", production_looks()),
             ("Refinados: 2ª rodada (sem addons)", [(p["name"], {v: frame_img(p, v, 0) for v in ("s", "side", "n")}) for p in REFINED.values()]),
             ("Conceitos inéditos (sem addons)", [(p["name"], {v: frame_img(p, v, 0) for v in ("s", "side", "n")}) for p in CONCEPTS.values()])]
    grounds = ["grass", "fort_stone", "peat_floor", "sanctum_floor"]
    cw = 3 * 16 * sc + 30
    per_row = 5
    rows_total = sum((len(b[1]) + per_row - 1) // per_row for b in bands)
    W = 20 + per_row * cw
    H = 20 + len(bands) * 40 + rows_total * (16 * sc + 40)
    img = Image.new("RGB", (W, H), (36, 32, 44))
    d = ImageDraw.Draw(img)
    y = 14
    gi = 0
    for title, looks in bands:
        d.text((14, y), title, font=r1._font(20, True), fill=(251, 242, 54))
        y += 36
        for k in range(0, len(looks), per_row):
            for j, (name, fr) in enumerate(looks[k:k + per_row]):
                x = 14 + j * cw
                g = Image.open(os.path.join(ROOT, "assets", "tiles", grounds[gi % len(grounds)] + ".png")).convert("RGBA")
                gi += 1
                strip = Image.new("RGBA", (3 * 16 + 8, 16))
                for gx in range(0, strip.width, 16):
                    strip.paste(g, (gx, 0))
                strip = big(strip, sc)
                img.paste(strip, (x - 4, y + 18 + 16 * sc - strip.height // 2))
                d.text((x, y), name, font=r1._font(13, True), fill=(235, 235, 235))
                for vi, vid in enumerate(("s", "side", "n")):
                    im = big(fr[vid], sc)
                    img.paste(im, (x + vi * (16 * sc + 2), y + 18), im)
            y += 16 * sc + 40
        y += 4
    return img


def build():
    designs = all_designs()
    bad = []
    for pid, p in designs.items():
        bad += check(pid, p)
    if bad:
        print("\n".join(sorted(set(bad))))
        sys.exit(1)
    os.makedirs(OUT, exist_ok=True)
    for pid, p in designs.items():
        d = os.path.join(OUT, p["kind"], pid)
        os.makedirs(d, exist_ok=True)
        for vid, suf in (("s", "_s"), ("side", ""), ("n", "_n")):
            sheet_png(p, vid).save(os.path.join(d, "outfit_%s%s.png" % (pid, suf)))
        board(pid, p).save(os.path.join(d, "%s_prancha.png" % pid))
        gif(p, os.path.join(d, "%s_animacoes.gif" % pid))
        if p["kind"] == "refined":
            compare_rounds(pid).save(os.path.join(d, "%s_comparacao_rodadas.png" % pid))
        sp = scene_preview(pid, p)
        if sp is not None:
            sp.save(os.path.join(d, "%s_cenario_real.png" % pid))
        print("built", p["kind"], pid)
    collection().save(os.path.join(OUT, "_colecao_comparada.png"))
    dye_grid({k: v for k, v in designs.items() if v["kind"] == "refined"}).save(os.path.join(OUT, "_cores_refinados.png"))
    dye_grid({k: v for k, v in designs.items() if v["kind"] == "concept"}).save(os.path.join(OUT, "_cores_conceitos.png"))
    collection(sc=2).save(os.path.join(OUT, "_colecao_comparada_escala_jogo.png"))
    return designs


if __name__ == "__main__":
    build()
