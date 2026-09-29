"""Quest content art (D-046): the five new NPCs, three quest item icons and the Woven Stone decor.

Writes the usual art_src/**/*.sprite.json text grids (hand-editable), then forge them with
`godot --headless --path . --script res://tools/sprite_forge.gd -- all`.

NPCs follow the existing NPC sheets (art_src/npcs/warden.sprite.json): 16x16, facing right,
chibi head, signature item held upright on the right, 3 frames [IDLE][WALK_A][WALK_B] where only
the feet move. DawnBringer-32 colours only (art_src/palette.json), auto outline.
Run from the repository root:  python3 tools/art/quest_art.py [--preview out.png]
"""
import json
import sys

FEET = {  # row 14 of each frame: idle, walk A, walk B (same as the warden)
    "idle": "...{0}{0}..{0}{0}.......",
    "a": "..{0}{0}....{0}{0}......",
    "b": "....{0}{0}{0}{0}........",
}


def npc(rows14, foot):
    """Three frames from 14 body rows + the foot row pattern."""
    assert len(rows14) == 14, len(rows14)
    frames = []
    for k in ("idle", "a", "b"):
        f = rows14 + [FEET[k].format(foot), "." * 16]
        for r in f:
            assert len(r) == 16, (r, len(r))
        frames.append(f)
    return frames


NPCS = {
    "chronicler": ("Chronicler Maelis: grey hair in a bun, indigo scholar's robe with a gold stole, "
                   "a rolled scroll held upright on the right.", "h", {
        "g": "db_steel", "G": "db_mauve", "s": "skin_hi", "S": "skin", "T": "skin_lo", "e": "eye",
        "b": "db_navy", "B": "db_indigo", "y": "gold", "p": "db_peach", "P": "db_tan", "c": "db_brown",
        "h": "db_night"}, [
        "................",
        "....gg..........",
        "...gGGg.........",
        "...gggggg.......",
        "..gggggggG..cc..",
        "..gGsssssG..pP..",
        "..gsesseSG..pP..",
        "..gsssTsSG..cc..",
        "...SsSTTG...pP..",
        "...bBBBBb..SpP..",
        "..bByBByBb.TpP..",
        "..bByBByBb..cc..",
        "..bByBBybB......",
        "..BByBByBB......",
    ]),
    "captain": ("Captain Brannoc: steel helm with a red plume, brown beard, steel pauldrons over a "
                "navy tabard with a gold clasp, halberd held upright on the right.", "n", {
        "r": "db_crimson", "m": "db_ice", "M": "db_steel", "n": "db_slate", "s": "skin_hi", "S": "skin",
        "T": "skin_lo", "e": "eye", "b": "db_brown", "u": "db_navy", "U": "db_indigo", "y": "gold",
        "w": "db_brown", "x": "db_ice"}, [
        "......r.....x...",
        ".....rr....xMx..",
        "....mmmm....xM..",
        "...mMMMMn...w...",
        "..mMMMMMMn..w...",
        "..nnnnnnnn..w...",
        "..MsesseSn..w...",
        "..MsssTsSn..w...",
        "..nbbbbTbn..w...",
        "...nbbbbn..Sw...",
        "..mMuuuMMm.Tw...",
        "..MMuyuuMn..w...",
        "..nMuuuuMn..w...",
        "...nUUUUn...w...",
    ]),
    "peddler": ("Pell the Peddler: floppy green hat with a rose feather, red scarf, patched orange coat, "
                "a big travelling pack on his back and a walking stick on the right.", "d", {
        "g": "db_green", "G": "db_olive", "f": "db_rose", "s": "skin_hi", "S": "skin", "T": "skin_lo",
        "e": "eye", "c": "db_tan", "C": "db_brown", "r": "db_crimson", "R": "db_umber", "o": "db_orange",
        "O": "db_bronze", "w": "db_brown", "d": "db_umber"}, [
        "................",
        "......ggf.......",
        ".....ggggf......",
        "....gggggg......",
        "..GGGGGGGGGG....",
        ".cc.sesseSs..w..",
        "cCCcsssTsT...w..",
        "cCCcSsSTT....w..",
        "cCCcrrrrrR..Sw..",
        "cCCcooooOo..Tw..",
        "cCCooOooOo...w..",
        ".ccoooOooO...w..",
        "...oOooooO...w..",
        "...OOOOOO....w..",
    ]),
    "ranger": ("Ranger Tamsin: green hood and cloak, auburn hair, leather belt, a longbow held upright "
               "on the right (string toward her, limbs curving away).", "d", {
        "g": "db_olive", "G": "db_green", "D": "db_darkolive", "r": "db_orange", "s": "skin_hi",
        "S": "skin", "T": "skin_lo", "e": "eye", "b": "db_brown", "W": "db_brown", "k": "db_ice",
        "d": "db_umber"}, [
        "................",
        ".....gG.....W...",
        "....gGGG....kW..",
        "...gGGGGG...k.W.",
        "..gGGGGGGD..k.W.",
        "..gDrrrrrD..k..W",
        "..grsesseD..k..W",
        "..grssTsSD..k..W",
        "..DrrSTTD..Sk..W",
        "...gGGgD...Tk..W",
        "..gGGGGGgD..k.W.",
        "..gGbbbbGD..k.W.",
        "..DgGGGGDD..kW..",
        "...DDDDDD...W...",
    ]),
    "hermit": ("Old Hesk the hermit: grey fur hood, long white beard, patched brown coat, a staff with a "
               "lit lantern hanging from its top on the right.", "d", {
        "f": "db_steel", "F": "db_mauve", "d": "db_slate", "s": "skin_hi", "S": "skin", "T": "skin_lo",
        "e": "eye", "w": "db_white", "W": "db_ice", "c": "db_brown", "C": "db_umber", "k": "db_brown",
        "n": "db_charcoal", "y": "db_yellow", "o": "db_orange"}, [
        "................",
        ".....fF......n..",
        "....fFFF....nyn.",
        "...fFFFFd...non.",
        "..fFFFFFFd...k..",
        "..fddddddd...k..",
        "..fsesseSd...k..",
        "..fwwsTwwd...k..",
        "..dwWwwWwd...k..",
        "...wwWww....Sk..",
        "..cCwwWCcC..Tk..",
        "..cCcwCccC...k..",
        "..CcccccCC...k..",
        "...CCCCCC....k..",
    ]),
}

ITEMS = {
    "etched_rubbing": ("A charcoal rubbing of the Woven Stone: knot marks on parchment, rolled at the foot.", {
        "p": "db_peach", "P": "db_tan", "k": "db_charcoal", "d": "db_brown"}, [
        "................",
        "................",
        "...pppppppppP...",
        "...pkpppppkpP...",
        "...ppkpppkppP...",
        "...pppkpkpppP...",
        "...ppppkppppP...",
        "...pppkpkpppP...",
        "...ppkpppkppP...",
        "...pkpppppkpP...",
        "...ppkpppkppP...",
        "...pppkpkpppP...",
        "..PPPPPPPPPPPd..",
        "..dddddddddddd..",
        "................",
        "................",
    ]),
    "sealed_orders": ("A folded letter of the Hollowmere watch, closed with red wax.", {
        "w": "db_white", "W": "db_ice", "L": "db_steel", "r": "db_crimson", "R": "db_rose"}, [
        "................",
        "................",
        "................",
        "..WWWWWWWWWWWW..",
        "..WwwwwwwwwwwL..",
        "..WLwwwwwwwwLL..",
        "..WwLwwwwwwLwL..",
        "..WwwLwwwwLwwL..",
        "..WwwwLRrLwwwL..",
        "..WwwwwrRrwwwL..",
        "..WwwwwwrwwwwL..",
        "..LLLLLLLLLLLL..",
        "................",
        "................",
        "................",
        "................",
    ]),
    "gilded_strand": ("The Gilded Strand: a loop of golden thread tied in a knot pendant, lit top-left.", {
        "y": "db_yellow", "g": "gold", "G": "db_bronze", "w": "db_white"}, [
        "................",
        "...yy......gG...",
        "..y..y....g..G..",
        "..y...y..g...G..",
        "...y...yg...G...",
        "....y..yg..G....",
        ".....y.ygG.G....",
        "......yygGG.....",
        ".....ywyygG.....",
        "....yyw.ygGG....",
        "....yy.w.gGG....",
        ".....yy.gGG.....",
        "......yygG......",
        ".......GG.......",
        "................",
        "................",
    ]),
}


def woven_stone():
    """Standing stone, 32x32 on a 1-tile base: lit left face, shaded right, a lattice of carved
    crossings (dark groove over a lit lip) and one gold thread running through the knot."""
    g = [["."] * 32 for _ in range(32)]
    x0, x1, top = 10, 21, 5                       # body columns and the rounded crown
    for y in range(top, 31):
        inset = {top: 3, top + 1: 1}.get(y, 0)
        for x in range(x0 + inset, x1 + 1 - inset):
            u = (x - x0) / (x1 - x0)
            g[y][x] = "A" if u < 0.3 else ("B" if u < 0.7 else "C")
        if y >= top + 2:
            g[y][x1] = "K"                          # dark right rim
    for y in range(9, 27):                          # carved crossings on the face
        for x in range(x0 + 2, x1 - 1):
            d1, d2 = (x - x0 + y) % 6, (x - x0 - y) % 6
            if d1 == 0 or d2 == 0:
                g[y][x] = "D"
                if y + 1 < 27 and g[y + 1][x] not in "D":
                    g[y + 1][x] = "L"               # lit lower lip of the groove
    for y in range(13, 24):                         # the gold thread through the knot, one groove only
        x = x0 + 2 + (y - 13) % 6 if (y - 13) // 6 % 2 == 0 else x0 + 7 - (y - 13) % 6
        if x0 + 2 <= x < x1 - 1:
            g[y][x] = "Y"
    for x in range(x0 - 1, x1 + 2):                 # base stones on the ground row
        g[30][x] = "C" if x > (x0 + x1) // 2 else "B"
    for (x, y) in ((x0 - 2, 30), (x1 + 2, 30), (x0 - 1, 29)):
        g[y][x] = "K" if x > 16 else "B"
    return ["".join(r) for r in g]


STONE_PAL = {"A": "grey_hi", "B": "grey", "C": "grey_lo", "K": "grey_dk", "D": "db_charcoal",
             "L": "db_steel", "Y": "gold"}


def build():
    out = []
    for sid, (notes, foot, pal, rows) in NPCS.items():
        frames = npc(rows, foot)
        used = set("".join("".join(f) for f in frames)) - {"."}
        assert not used - set(pal), (sid, used - set(pal))
        out.append(("npcs", {"id": sid, "category": "npcs", "size": 16, "outline": "auto", "notes": notes,
                             "palette": {".": "transparent", **{k: v for k, v in pal.items() if k in used}},
                             "frames": frames}))
    for iid, (notes, pal, rows) in ITEMS.items():
        assert len(rows) == 16 and all(len(r) == 16 for r in rows), iid
        used = set("".join(rows)) - {"."}
        assert not used - set(pal), (iid, used - set(pal))
        out.append(("items", {"id": iid, "category": "items", "size": 16, "outline": "auto", "notes": notes,
                              "palette": {".": "transparent", **{k: v for k, v in pal.items() if k in used}},
                              "frames": [rows]}))
    rows = woven_stone()
    used = set("".join(rows)) - {"."}
    out.append(("objects", {"id": "woven_stone", "category": "objects", "size": 32, "outline": "auto",
                            "notes": "Woven Stone: a carved standing stone found in the Mossy Cave, the Sunscar Wastes and "
                                     "Frostfen Reach (quest landmark, tools/art/quest_art.py). Base on the bottom-center tile.",
                            "palette": {".": "transparent", **{k: v for k, v in STONE_PAL.items() if k in used}},
                            "frames": [rows]}))
    return out


if __name__ == "__main__":
    sprites = build()
    if "--preview" in sys.argv:
        from PIL import Image
        cols = json.load(open("art_src/palette.json", encoding="utf-8"))["colors"]
        sc = 6
        img = Image.new("RGB", (len(sprites) * 3 * (32 * sc // 2 + 4), 32 * sc + 8), (58, 63, 74))
        ox = 4
        for cat, d in sprites:
            n = d["size"]
            for f in d["frames"]:
                for y, r in enumerate(f):
                    for x, ch in enumerate(r):
                        if ch == ".":
                            continue
                        v = cols[d["palette"][ch]]
                        c = tuple(int(v[j:j + 2], 16) for j in (1, 3, 5))
                        for a in range(sc):
                            for b in range(sc):
                                img.putpixel((ox + x * sc + a, 4 + y * sc + b), c)
                ox += n * sc + 6
        img.crop((0, 0, ox, img.height)).save(sys.argv[sys.argv.index("--preview") + 1])
        print("preview written")
    else:
        for cat, d in sprites:
            json.dump(d, open("art_src/%s/%s.sprite.json" % (cat, d["id"]), "w", encoding="utf-8"), indent=2)
        print("wrote %d quest sprites" % len(sprites))
