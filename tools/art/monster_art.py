"""Monster art, hand-drawn to match the anchor mage: 1-px outline (auto), light from the
top-left (lighter tone on top/left edges, darker tone on bottom/right), a darkest tone for
feet and deep shadow, and a few bright accents (eyes, teeth, metal glints).
Frames: [IDLE, WALK_A, WALK_B] (16x16; the boss is 32x32).
Writes art_src/monsters/<id>.sprite.json; export with tools/sprite_forge.gd.

    PYTHONUTF8=1 python tools/art/monster_art.py [ids...] [--preview out.png]
"""
import json, sys

OUT = {}


def sprite(sid, pal, frames, notes, size=16):
    for f in frames:
        assert len(f) == size and all(len(r) == size for r in f), (sid, [len(r) for r in f])
        for r in f:
            for ch in r:
                assert ch == "." or ch in pal, (sid, ch)
    OUT[sid] = {"id": sid, "category": "monsters", "size": size, "outline": "auto", "notes": notes,
                "palette": {".": "transparent", **pal}, "frames": frames}


def legs(body, a, b, c):
    """IDLE / WALK_A / WALK_B share the body rows and swap the leg rows."""
    return [body + a, body + b, body + c]


# ---------------------------------------------------------------- rat (side view)
RAT = {"h": "db_mauve", "G": "db_slate", "u": "db_stone", "d": "db_charcoal", "b": "bone_lo",
       "q": "pink_hi", "P": "pink", "p": "skin_lo", "x": "skin", "k": "outline", "w": "white"}
rat_body = [
    "................",
    "................",
    "................",
    "................",
    ".........GG.....",
    "........GqqG....",
    "........Gqqhh...",
    ".....hhhhGhGGh..",
    "...hhGGGGhGGwk..",
    "..hGGGGGGGGGGGP.",
    ".pGGGGGGGGGGbw..",
    "p.uGGGGGGGubb...",
    "p.uuGGGGGuuu....",
]
sprite("rat", RAT, legs(rat_body,
    [".p.duuu.duu.....", "..p.xp...xp.....", "................"],
    [".p.duu...duu....", "..pxp......xp...", "................"],
    [".p..duuuduu.....", ".....xp.xp......", "................"]),
    "Sewer rat: grey-brown fur lit from the top-left, pale chest, pink ear, nose, feet and curled tail, "
    "white glint in the eye and a front tooth.")

# ---------------------------------------------------------------- wolf (side view)
WOLF = {"h": "db_steel", "f": "db_mauve", "F": "db_stone", "D": "db_charcoal", "c": "grey_hi",
        "y": "gold_hi", "k": "outline", "r": "red"}
wolf_body = [
    "................",
    "................",
    "................",
    ".........h.h....",
    "........hfhf....",
    ".h......ffffh...",
    "hf......fyfcc...",
    "hF.hhhhhffccck..",
    ".fFfffffffccr...",
    "..FfffffffFc....",
    "..DFFFFFFFFc....",
]
sprite("wolf", WOLF, legs(wolf_body,
    ["..FF.....fF.....", "..Ff.....fF.....", "..Ff.....fF.....", "..DD.....DD.....", "................"],
    [".FF.......fF....", ".Ff........fF...", "Ff.........fF...", "DD..........DD..", "................"],
    ["...FF...fF......", "...Ff...fF......", "....Ff.fF.......", "....DD.DD.......", "................"]),
    "Grey wolf: steel-lit back, mauve fur, stone and charcoal shade underneath, pale muzzle and chest, "
    "yellow eye, red tongue, raised tail.")


# ---------------------------------------------------------------- goblin (front view)
GOB = {"g": "green_hi", "G": "green", "D": "green_lo", "Z": "moss_lo", "y": "db_yellow", "k": "outline",
       "W": "white", "m": "db_plum", "t": "db_brown", "T": "db_umber", "U": "db_plum", "b": "db_bronze",
       "Y": "gold", "v": "wood", "s": "steel_hi", "S": "steel"}
gob_body = [
    "................",
    ".............s..",
    ".............s..",
    ".g..gggG...D.sS.",
    ".gg.gGGGGDGD.v..",
    "..ggGGGGGGD..v..",
    "...GykGGykD..v..",
    "...GGGGGGDD..v..",
    "...GmWmWmD...v..",
    "....DDDDD....v..",
    "...gtttTTUggGv..",
    "...GtTTTTU...v..",
    "....bbYbb....v..",
]
sprite("goblin", GOB, legs(gob_body,
    [".....D.D.....v..", "....ZZ.ZZ.......", "................"],
    ["....D...D....v..", "...ZZ...ZZ......", "................"],
    [".....DD......v..", ".....ZZZ........", "................"]),
    "Goblin spear thrower: lime-lit green head with big ears, yellow eyes, toothy grin, brown rag tunic "
    "shaded to plum, bronze belt with a gold buckle, wooden spear with a steel tip.")

# ---------------------------------------------------------------- orc (front view)
ORC = {"s": "steel_hi", "S": "steel", "n": "steel_lo", "h": "bone_hi", "H": "bone", "g": "moss_hi",
       "G": "moss", "D": "moss_lo", "k": "db_charcoal", "e": "eye_red", "W": "white", "m": "db_plum",
       "A": "db_mauve", "a": "db_slate", "z": "db_stone", "t": "db_umber", "y": "gold", "w": "wood"}
orc_body = [
    "................",
    ".h.........h....",
    ".Hh......hH.sSs.",
    "..hSsssSSnh.sSn.",
    "...sSSSSnn..SSn.",
    "...ggggggD...w..",
    "...gkegkeD...w..",
    "...ggGgGGD...w..",
    "...gWmmmWD...w..",
    "..AAaaaaaz...w..",
    ".gAaaaaaazGGGw..",
    ".GaaaayaazD..w..",
    "..zttttttz...w..",
]
sprite("orc", ORC, legs(orc_body,
    ["....t..t.....w..", "...kk..kk.......", "................"],
    ["...t....t....w..", "..kk....kk......", "................"],
    [".....tt......w..", "....kkkk........", "................"]),
    "Orc warrior: lit iron helm with curved bone horns, moss-green face with a dark brow, red eyes and "
    "white tusks, slate plate armour lit from the top-left, gold buckle, iron axe.")

# ---------------------------------------------------------------- skeleton (front view)
SKEL = {"W": "bone_hi", "B": "bone", "b": "bone_lo", "x": "grey_lo", "k": "outline", "e": "eye_red",
        "m": "steel_hi", "M": "steel", "r": "db_bronze", "R": "db_umber"}
skel_body = [
    "................",
    ".............m..",
    "....WWWBB....m..",
    "...WWBBBBBb..mM.",
    "...WkkBkkBb..mM.",
    "...BkeBkebb..mM.",
    "...BBBkBBBb..mM.",
    "....bWbWbWx..mM.",
    ".....bbbbx...mM.",
    "......bb.....M..",
    "...bWWWWWbbrrrr.",
    "...BkWkWkb...R..",
    "....BBBBb....R..",
]
sprite("skeleton", SKEL, legs(skel_body,
    [".....b.b........", "....BB.BB.......", "................"],
    ["....b...b.......", "...BB...BB......", "................"],
    [".....bb.........", ".....BBB........", "................"]),
    "Skeleton: big skull lit from the top-left with dark sockets and red glints, teeth, ribcage, "
    "steel sword with a bronze guard.")


# ---------------------------------------------------------------- orc chief (boss, 32x32)
# Base grid: tools/art/orc_chief_base.json (the original drawing). The pass below relights it
# like the anchor: the face gets the bright moss tone with the dark tone only on the right
# edge, the plate armour gets a stone shade on its right/bottom, the axe blade a steel glint.
def _chief():
    base = json.load(open("tools/art/orc_chief_base.json", encoding="utf-8"))
    pal = dict(base["palette"])
    pal.pop(".", None)
    pal["z"] = "db_stone"
    pal["s"] = "steel_hi"
    frames = []
    for fr in base["frames"]:
        g = [list(r) for r in fr]
        for y in range(6, 16):                   # face: bright moss, shaded on the right
            for x in range(7, 20):
                if g[y][x] == "G":
                    g[y][x] = "g" if x < 17 else "G"
        for y in range(20, 26):                  # armour: stone shade right / bottom
            for x in range(6, 22):
                if g[y][x] == "a" and (x >= 19 or y == 25):
                    g[y][x] = "z"
        for (y, x) in ((4, 28), (5, 23), (6, 24)):   # glint on the axe blade
            if g[y][x] in ("m", "M"):
                g[y][x] = "s"
        frames.append(["".join(r) for r in g])
    sprite("orc_chief", pal, frames, "Orc Chief (boss, 32x32): gold crown with cyan gems, bright moss face shaded on the "
           "right, red eyes, bone tusks, tan pauldrons, slate plate with stone shade, crimson cape, great axe.", size=32)


_chief()


# ---------------------------------------------------------------- corpses (one per monster)
# Each monster leaves its own body (you can tell what died), lying on the ground in its
# palette, a little darker, over a small dark pool. Category "effects": corpse_<monster>.
BLOOD = {"r": "red_lo", "R": "red"}


def corpse(sid, pal, rows, notes):
    grid = ["................"] * (16 - len(rows)) + rows
    sprite("corpse_" + sid, {**pal, **BLOOD}, [grid], notes)
    OUT["corpse_" + sid]["category"] = "effects"


corpse("rat", RAT, [
    "......p..p......",
    "....hGGGGGhq....",
    "..pGGGGGGGGGGk..",
    ".p..uuGGGGuubb..",
    "..rRRuuuuuuRRr..",
    "...rRRRRRRRRr...",
    "................",
], "Dead rat on its back, feet up, pink tail, small pool.")

corpse("wolf", WOLF, [
    "........F.F.....",
    "...hhhhhfffhh...",
    ".hfffffffffcck..",
    "..FFFFFFFFFFcr..",
    ".DD.D.rRRD..DD..",
    "...rRRRRRRRRr...",
    "................",
], "Dead wolf lying on its side, legs out, tongue out, pool under it.")

corpse("goblin", GOB, [
    "..........s.....",
    ".....gGGD..v....",
    "..tTttgkkD..v...",
    ".GtTTTTDDD...v..",
    "..rRRRRrZZ......",
    "...rRRRRRr......",
    "................",
], "Dead goblin face down in its rag tunic, dropped spear beside it.")

corpse("orc", ORC, [
    ".........sSn....",
    "...gggGD..nn....",
    ".AAgkkGD........",
    ".aaaaaaaazGG....",
    "..zttttttzrRr...",
    "...rRRRRRRRRr...",
    "................",
], "Dead orc in slate armour, horned helm fallen off, pool under it.")

corpse("skeleton", SKEL, [
    "......WWB.......",
    "....WkkBkb......",
    "..bWWBBBbbW.....",
    ".B.bWbWbWb.BB.m.",
    "..BB.bb..bB..mM.",
    "................",
    "................",
], "Collapsed skeleton: skull on top of a pile of bones, sword on the ground.")


def write(ids):
    for sid in ids:
        json.dump(OUT[sid], open("art_src/%s/%s.sprite.json" % (OUT[sid]["category"], sid), "w", encoding="utf-8"), indent=2)
        print("wrote", sid)


def preview(ids, out):
    from PIL import Image
    pal = json.load(open("art_src/palette.json", encoding="utf-8"))["colors"]
    sc = 8
    rows = []
    for sid in ids:
        d = OUT[sid]
        n = d["size"]
        img = Image.new("RGBA", (n * sc * 3 + 16, n * sc), (70, 110, 60, 255))
        for fi, fr in enumerate(d["frames"]):
            for y, r in enumerate(fr):
                for x, ch in enumerate(r):
                    v = d["palette"].get(ch, "transparent")
                    v = pal.get(v, v)
                    if v == "transparent":
                        continue
                    c = tuple(int(v[j:j + 2], 16) for j in (1, 3, 5)) + (255,)
                    for a in range(sc):
                        for b in range(sc):
                            img.putpixel((fi * (n * sc + 8) + x * sc + a, y * sc + b), c)
        rows.append(img)
    W = max(i.width for i in rows)
    H = sum(i.height + 8 for i in rows)
    out_img = Image.new("RGBA", (W, H), (40, 40, 40, 255))
    y = 0
    for i in rows:
        out_img.alpha_composite(i, (0, y))
        y += i.height + 8
    out_img.save(out)
    print("preview ->", out)


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if not a.startswith("--") and not a.endswith(".png")]
    ids = args or list(OUT)
    if "--preview" in sys.argv:
        preview(ids, sys.argv[sys.argv.index("--preview") + 1])
    else:
        write(ids)
