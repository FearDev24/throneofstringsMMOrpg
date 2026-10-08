"""HUD action/status icons (art_src/ui/icon_*.sprite.json, 16x16, auto outline).

    PYTHONUTF8=1 python tools/art/hud_icons.py
"""
import json, os

ICONS = {
    "icon_attack": ({"A": "db_white", "B": "db_steel", "C": "db_mauve", "Y": "db_yellow", "Z": "db_bronze", "E": "db_brown"}, [
        "................",
        "............AA..",
        "...........ABA..",
        "..........ABC...",
        ".........ABC....",
        "........ABC.....",
        ".......ABC......",
        "..Y...ABC.......",
        "...YZABC........",
        "....ZYC.........",
        "....EZY.........",
        "...E..ZY........",
        "..E.............",
        ".Y..............",
        "................",
        "................"]),
    "icon_stop": ({"R": "db_crimson", "Q": "db_rose", "w": "db_white"}, [
        "................",
        "................",
        "...QR......QR...",
        "...RQR....QRR...",
        "....RQR..QRR....",
        ".....RQRQRR.....",
        "......RQRR......",
        "......QRRR......",
        ".....QRRRRR.....",
        "....QRR..RRR....",
        "...QRR....RRR...",
        "...RR......RR...",
        "................",
        "................",
        "................",
        "................"]),
    "icon_loot": ({"t": "db_tan", "b": "db_brown", "u": "db_umber", "y": "db_yellow", "Y": "db_bronze"}, [
        "................",
        "......bbbb......",
        ".....b.tt.b.....",
        "......buub......",
        ".....bbttbb.....",
        "....btttttbb....",
        "...bttttttbub...",
        "...btttyytbub...",
        "..bttttyYttbub..",
        "..btttttttttub..",
        "..bttttttttbub..",
        "..bbtttttttbub..",
        "...bbbbbbbbuu...",
        "....uuuuuuuu....",
        "................",
        "................"]),
    "icon_use": ({"s": "db_peach", "S": "db_tan", "d": "db_brown"}, [
        "................",
        "......s.........",
        ".....sSs.s......",
        ".....sSssSs.s...",
        ".....sSsSSssSs..",
        ".....sSsSSsSSs..",
        "..s..sSSSSSSSs..",
        ".sSs.sSSSSSSSs..",
        ".sSSssSSSSSSSs..",
        "..sSSSSSSSSSSs..",
        "...sSSSSSSSSds..",
        "....sSSSSSSds...",
        ".....sSSSSds....",
        "......ssssd.....",
        "................",
        "................"]),
    "icon_chase": ({"g": "db_lime", "G": "db_green", "w": "db_white"}, [
        "................",
        "................",
        ".G....G....G....",
        ".gG...gG...gG...",
        ".ggG..ggG..ggG..",
        ".gggG.gggG.gggG.",
        ".ggggGggggGgggg.",
        ".gggG.gggG.gggG.",
        ".ggG..ggG..ggG..",
        ".gG...gG...gG...",
        ".G....G....G....",
        "................",
        "................",
        "................",
        "................",
        "................"]),
    "icon_stand": ({"B": "db_steel", "A": "db_white", "C": "db_mauve", "L": "db_blue", "M": "db_sky"}, [
        "................",
        "...BBBBBBBBBB...",
        "...BAAAAAAAAC...",
        "...BAMMMMMMAC...",
        "...BAMLLLLMAC...",
        "...BAMLLLLMAC...",
        "...BAMMMMMMAC...",
        "...BAAAAAAAAC...",
        "....BAAAAAAC....",
        "....BAAMMAAC....",
        ".....BAAAAC.....",
        "......BAAC......",
        ".......BC.......",
        "................",
        "................",
        "................"]),
    "icon_potion_hp": ({"g": "db_ice", "G": "db_steel", "r": "db_rose", "R": "db_crimson", "k": "db_umber", "w": "db_white"}, [
        "................",
        "......kkkk......",
        "......GggG......",
        ".......gg.......",
        "......gGGg......",
        ".....gwrrRg.....",
        "....gwrrrrRg....",
        "....gwrrrrRg....",
        "....grrrrrRg....",
        "....gRRRRRRg....",
        ".....gRRRRg.....",
        "......gggg......",
        "................",
        "................",
        "................",
        "................"]),
    "icon_potion_mp": ({"g": "db_ice", "G": "db_steel", "r": "db_sky", "R": "db_blue", "k": "db_umber", "w": "db_white"}, [
        "................",
        "......kkkk......",
        "......GggG......",
        ".......gg.......",
        "......gGGg......",
        ".....gwrrRg.....",
        "....gwrrrrRg....",
        "....gwrrrrRg....",
        "....grrrrrRg....",
        "....gRRRRRRg....",
        ".....gRRRRg.....",
        "......gggg......",
        "................",
        "................",
        "................",
        "................"]),
    "icon_menu": ({"t": "db_tan", "b": "db_bronze"}, [
        "................",
        "................",
        "................",
        "...tttttttttt...",
        "...bbbbbbbbbb...",
        "................",
        "................",
        "...tttttttttt...",
        "...bbbbbbbbbb...",
        "................",
        "................",
        "...tttttttttt...",
        "...bbbbbbbbbb...",
        "................",
        "................",
        "................"]),
    "icon_list": ({"t": "db_tan", "b": "db_bronze", "r": "db_rose"}, [
        "................",
        "................",
        "...rr..tttttttt.",
        "...rr..bbbbbbbb.",
        "................",
        "................",
        "...rr..tttttttt.",
        "...rr..bbbbbbbb.",
        "................",
        "................",
        "...rr..tttttttt.",
        "...rr..bbbbbbbb.",
        "................",
        "................",
        "................",
        "................"]),
    "status_battle": ({"A": "db_white", "B": "db_steel", "R": "db_crimson"}, [
        "................",
        "................",
        "..A.........A...",
        "...A.......A....",
        "....B.....B.....",
        ".....B...B......",
        "......B.B.......",
        ".......B........",
        "......B.B.......",
        ".....R...R......",
        "....R.....R.....",
        "...R.......R....",
        "................",
        "................",
        "................",
        "................"]),
    "status_pz": ({"G": "db_green", "J": "db_lime", "T": "db_teal", "w": "db_white"}, [
        "................",
        "...GGGGGGGGG....",
        "...GJJJJJJJT....",
        "...GJJJwJJJT....",
        "...GJJJwJJJT....",
        "...GJwwwwwJT....",
        "...GJJJwJJJT....",
        "...GJJJwJJJT....",
        "....GJJJJJT.....",
        ".....GJJJT......",
        "......GJT.......",
        ".......T........",
        "................",
        "................",
        "................",
        "................"]),
}

# Language flags (login screen and Menu). Drawn flat, then shaded for depth: the left column
# catches the light, the right column and the bottom row fall into shadow (cloth thickness).
FLAG_SHADE = {"G": ("g+", "g-"), "Y": ("Y", "y-"), "B": ("b+", "b-"), "W": ("W", "w-"),
              "R": ("r+", "r-"), "S": ("S", "w-")}
FLAG_PAL = {"G": "db_green", "g+": "db_lime", "g-": "db_olive", "Y": "db_yellow", "y-": "db_bronze",
            "B": "db_navy", "b+": "db_blue", "b-": "db_indigo", "W": "db_white", "w-": "db_ice",
            "S": "db_white", "R": "db_crimson", "r+": "db_rose", "r-": "db_plum"}
FLAGS = {
    "flag_br": [
        ".GGGGGGGGGGGGGG.",
        ".GGGGGGYYGGGGGG.",
        ".GGGGYYBBYYGGGG.",
        ".GGYYYBBBBYYYGG.",
        ".GYYYBWWWBBYYYG.",
        ".GYYBBBBWWWBYYG.",
        ".GYYYBBBBBBYYYG.",
        ".GGYYYBBBBYYYGG.",
        ".GGGGYYBBYYGGGG.",
        ".GGGGGGYYGGGGGG.",
        ".GGGGGGGGGGGGGG."],
    "flag_us": [
        ".BBBBBBRRRRRRRR.",
        ".BSBSBSWWWWWWWW.",
        ".BBBBBBRRRRRRRR.",
        ".BSBSBSWWWWWWWW.",
        ".BBBBBBRRRRRRRR.",
        ".WWWWWWWWWWWWWW.",
        ".RRRRRRRRRRRRRR.",
        ".WWWWWWWWWWWWWW.",
        ".RRRRRRRRRRRRRR.",
        ".WWWWWWWWWWWWWW.",
        ".RRRRRRRRRRRRRR."],
}

def flag_icon(rows):
    """11 flag rows -> 16x16 grid (rows 3..13) with light/shadow keys, plus its palette."""
    keys, out = {}, []
    for y, row in enumerate(rows):
        line = ""
        for x, ch in enumerate(row):
            if ch == ".":
                line += "."
                continue
            k = ch
            if x == 1:
                k = FLAG_SHADE[ch][0]
            if x == 14 or y == len(rows) - 1:
                k = FLAG_SHADE[ch][1]
            if k not in keys:
                keys[k] = "abcdefhijklmnopqrstuvxz"[len(keys)]
            line += keys[k]
        out.append(line)
    grid = ["." * 16] * 3 + out + ["." * 16] * (13 - len(out))
    return {c: FLAG_PAL[k] for k, c in keys.items()}, grid

for _fid, _rows in FLAGS.items():
    ICONS[_fid] = flag_icon(_rows)

# Community link (login / lobby and the website): the Discord mascot's face in pixel art, in its
# brand blurple with a lit top and a darker jaw for depth.
ICONS["icon_discord"] = ({"L": "#9aa3ff", "B": "#5865f2", "D": "#3b44a8", "w": "db_white"}, [
    "................",
    "................",
    "...LL......LL...",
    "..LBBL....LBBL..",
    "..LBBBLLLLBBBL..",
    ".LBBBBBBBBBBBBL.",
    ".BBBBBBBBBBBBBB.",
    ".BBBwwBBBBwwBBB.",
    ".BBBwwBBBBwwBBB.",
    ".BBBBBBBBBBBBBB.",
    ".DBBBBBBBBBBBBD.",
    "..DDBBBBBBBBDD..",
    "..DDD......DDD..",
    "................",
    "................",
    "................"])

if __name__ == "__main__":
    for iid, (pal, rows) in ICONS.items():
        assert len(rows) == 16 and all(len(r) == 16 for r in rows), (iid, [len(r) for r in rows])
        os.makedirs("art_src/ui", exist_ok=True)
        json.dump({"id": iid, "category": "ui", "size": 16, "outline": "auto",
                   "notes": "HUD icon (DawnBringer-32, auto outline).",
                   "palette": {".": "transparent", **pal}, "frames": [rows]},
                  open("art_src/ui/%s.sprite.json" % iid, "w", encoding="utf-8"), indent=2)
    print("wrote %d icons" % len(ICONS))
