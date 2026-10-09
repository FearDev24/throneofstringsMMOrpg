"""Menu button icons for the HUD (art_src/ui/menu_*.sprite.json, 16x16, auto outline).
Original pixel art in the project palette, lit from the top-left like the rest of the art.
The other menu buttons reuse item / skill / HUD icons (GameHud.MENU_ICONS).

    PYTHONUTF8=1 python tools/art/menu_icons.py
    godot --headless --path . --script res://tools/sprite_forge.gd -- art_src/ui/menu_party.sprite.json   (each file)
"""
import json, os

ICONS = {
    # two adventurers, the one in front in blue
    "menu_party": ({"g": "green_lo", "G": "green", "h": "green_hi", "b": "blue_lo", "B": "blue", "H": "blue_hi"}, [
        "................",
        "..........gg....",
        ".........gGhg...",
        ".........gGGg...",
        ".....bb...gg....",
        "....bHBb.gGGGg..",
        "....bBBb.gGhGGg.",
        ".....bb..gGGGGg.",
        "...bbbbbbgGGGGg.",
        "..bBHHBBBb......",
        "..bBHBBBBb......",
        "..bBBBBBBb......",
        "..bBBBBBBb......",
        "..bbbbbbbb......",
        "................",
        "................"]),
    # a guild banner with a gold knot on its pole
    "menu_guild": ({"p": "wood_lo", "P": "wood", "u": "purple_lo", "U": "purple", "V": "purple_hi", "y": "gold", "Y": "gold_hi"}, [
        "................",
        "...Y............",
        "...PVVVVVVVVV...",
        "...PUUUUUUUUUu..",
        "...PUUUUyUUUUu..",
        "...PUUUyYyUUUu..",
        "...PUUUUyUUUUu..",
        "...PUUUUUUUUUu..",
        "...PUUUUUUUUUu..",
        "...PUUUu.uUUUu..",
        "...PUUu...uUUu..",
        "...PUu.....uUu..",
        "...P............",
        "...p............",
        "...p............",
        "................"]),
    # an idea: a lit bulb
    "menu_ideas": ({"y": "gold", "Y": "db_yellow", "W": "white", "s": "grey_lo", "S": "grey_hi"}, [
        "................",
        "......yyyy......",
        ".....yYYYYy.....",
        "....yYWWYYYy....",
        "....yYWYYYYy....",
        "....yYYYYYYy....",
        "....yYYYYYYy....",
        ".....yYYYYy.....",
        "......yYYy......",
        "......SSSS......",
        "......ssss......",
        "......SSSS......",
        ".......ss.......",
        "................",
        "................",
        "................"]),
    # the daily chest
    "menu_daily": ({"w": "wood_lo", "W": "wood", "h": "wood_hi", "y": "gold_lo", "Y": "gold_hi"}, [
        "................",
        "................",
        "................",
        "...wwwwwwwwww...",
        "..whhhhhhhhhhw..",
        "..wWyWWWWWWyWw..",
        "..yyyyyyyyyyyy..",
        "..wWWWWyYWWWWw..",
        "..wWyWWYyWWyWw..",
        "..wWWWWWWWWWWw..",
        "..wWWWWWWWWWWw..",
        "..wwwwwwwwwwww..",
        "................",
        "................",
        "................",
        "................"]),
    # a trophy
    "menu_awards": ({"y": "gold_lo", "Y": "gold", "W": "gold_hi", "b": "brown_lo", "B": "brown"}, [
        "................",
        "...yyyyyyyyyy...",
        "..yyWYYYYYYYyy..",
        ".y.yWYYYYYYYy.y.",
        ".y.yWYYYYYYYy.y.",
        "..yyYYYYYYYYyy..",
        "....yYYYYYYy....",
        ".....yYYYYy.....",
        "......yYYy......",
        "......yYYy......",
        ".....yyyyyy.....",
        "....bbbbbbbb....",
        "....bBBBBBBb....",
        "....bbbbbbbb....",
        "................",
        "................"]),
    # help: a blue book with a gold question mark
    "menu_help": ({"b": "blue_lo", "B": "blue", "W": "gold_hi", "p": "white", "P": "grey_hi"}, [
        "................",
        "..bbbbbbbbbbb...",
        "..bBBBBBBBBBBb..",
        "..bBBBWWWBBBBb..",
        "..bBBWBBBWBBBb..",
        "..bBBBBBBWBBBb..",
        "..bBBBBBWBBBBb..",
        "..bBBBBWBBBBBb..",
        "..bBBBBBBBBBBb..",
        "..bBBBBWBBBBBb..",
        "..bBBBBBBBBBBb..",
        "..bppppppppppp..",
        "..bPPPPPPPPPPP..",
        "..bbbbbbbbbbbb..",
        "................",
        "................"]),
    # hotkeys: a key cap
    "menu_keys": ({"s": "grey_lo", "S": "grey", "W": "grey_hi", "k": "db_charcoal"}, [
        "................",
        "................",
        "...ssssssssss...",
        "..sWWWWWWWWWWs..",
        "..sWSSSSSSSSWs..",
        "..sWSSSkkSSSWs..",
        "..sWSSkSSkSSWs..",
        "..sWSSkkkkSSWs..",
        "..sWSSkSSkSSWs..",
        "..sWSSSSSSSSWs..",
        "..sWWWWWWWWWWs..",
        "..ssssssssssss..",
        "...ssssssssss...",
        "................",
        "................",
        "................"]),
    # the backpack: leather with a flap and a buckle
    "menu_bag": ({"b": "brown_lo", "B": "brown", "h": "brown_hi", "t": "tan", "y": "gold"}, [
        "................",
        "......bbbb......",
        ".....b....b.....",
        "....bbbbbbbb....",
        "...bhhhhhhhhb...",
        "...bhBBBBBBhb...",
        "...bBBBBBBBBb...",
        "...bbbbyybbbb...",
        "...bBBByyBBBb...",
        "...bBBBBBBBBb...",
        "..tbBBBBBBBBbt..",
        "..tbBBBBBBBBbt..",
        "...bBBBBBBBBb...",
        "...bbbbbbbbbb...",
        "................",
        "................"]),
    # the bestiary: a paw print
    "menu_beasts": ({"b": "brown_lo", "B": "brown", "h": "brown_hi"}, [
        "................",
        "................",
        "....bb....bb....",
        "...bhBb..bhBb...",
        "...bBBb..bBBb...",
        "....bb....bb....",
        "..bb........bb..",
        ".bhBb.bbbb.bhBb.",
        ".bBBbbhBBBbbBBb.",
        "..bbbBBBBBBbbb..",
        "....bBBBBBBb....",
        "...bBBBBBBBBb...",
        "...bBBBBBBBBb...",
        "....bbbbbbbb....",
        "................",
        "................"]),
}

if __name__ == "__main__":
    for iid, (pal, rows) in ICONS.items():
        assert len(rows) == 16 and all(len(r) == 16 for r in rows), (iid, [len(r) for r in rows])
        os.makedirs("art_src/ui", exist_ok=True)
        json.dump({"id": iid, "category": "ui", "size": 16, "outline": "auto",
                   "notes": "HUD menu button icon (tools/art/menu_icons.py).",
                   "palette": {".": "transparent", **pal}, "frames": [rows]},
                  open("art_src/ui/%s.sprite.json" % iid, "w", encoding="utf-8"), indent=2)
    print("wrote %d icons" % len(ICONS))
