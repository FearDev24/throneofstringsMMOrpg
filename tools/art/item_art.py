"""Item icons (art_src/items/*.sprite.json, 16x16, auto outline) built from hand-drawn
family templates recoloured per material, so every sword/axe/potion reads consistently.
Keys: A/B/C metal (light/mid/dark), W/E/F wood, Y/Z gold, G/H gem (light/dark),
L/M/N cloth or leather, P/Q/R liquid, K dark detail.

    PYTHONUTF8=1 python tools/art/item_art.py [--preview out.png]
"""
import json, os, sys

T = {}
T["sword"] = [
    "................",
    "............AA..",
    "...........ABA..",
    "..........ABC...",
    ".........ABC....",
    "........ABC.....",
    ".......ABC......",
    "......ABC.......",
    "..Z..ABC........",
    "...ZZBC.........",
    "...ZYZ..........",
    "..F.ZZ..........",
    ".FE..Z..........",
    ".YF.............",
    "................",
    "................"]
T["broadsword"] = [
    "............AAA.",
    "...........AABA.",
    "..........AABC..",
    ".........AABC...",
    "........AABC....",
    ".......AABC.....",
    "......AABC......",
    "...Z.AABC.......",
    "...ZZABC........",
    "....ZZC.........",
    "...ZYZZ.........",
    "..F..ZZZ........",
    ".FEF............",
    ".YF.............",
    "................",
    "................"]
T["axe"] = [
    "................",
    ".........BAA....",
    "........BAAAA...",
    ".......BAABBAA..",
    ".......CBBW.BA..",
    "........CCWE.B..",
    ".........WEF.C..",
    "........WEF.....",
    ".......WEF......",
    "......WEF.......",
    ".....WEF........",
    "....WEF.........",
    "...WEF..........",
    "...EF...........",
    "................",
    "................"]
T["battle_axe"] = [
    "......BAA..AAB..",
    ".....BAAAAAAAAB.",
    ".....BAABWEBAAB.",
    ".....CBB.WE.BBC.",
    "......CC.WE..CC.",
    ".........WE.....",
    "........WEF.....",
    "........WE......",
    ".......WEF......",
    ".......WE.......",
    "......WEF.......",
    "......WE........",
    ".....WEF........",
    ".....ZZ.........",
    "................",
    "................"]
T["mace"] = [
    "................",
    "..........A.A...",
    ".........ABABA..",
    "........BAABBAB.",
    ".........BBBCB..",
    "........ABCCCA..",
    ".........CWC.A..",
    "........WEF.....",
    ".......WEF......",
    "......WEF.......",
    ".....WEF........",
    "....WEF.........",
    "...ZZF..........",
    "...ZY...........",
    "................",
    "................"]
T["hammer"] = [
    "................",
    ".......AAB......",
    "......AABBB.....",
    ".....AABBBBC....",
    "....BBBBBBCC....",
    "....CBBBBCCW....",
    ".....CCCC.WE....",
    ".........WEF....",
    "........WEF.....",
    ".......WEF......",
    "......WEF.......",
    ".....WEF........",
    "....ZZF.........",
    "....ZY..........",
    "................",
    "................"]
T["bow"] = [
    "................",
    ".......WWE......",
    "......W.K.E.....",
    ".....W..K..E....",
    ".....W...K.E....",
    "....WE...K..E...",
    "....ZZ....K.E...",
    "....ZY....K.E...",
    "....WE...K..E...",
    ".....W...K.E....",
    ".....W..K..E....",
    "......W.K.E.....",
    ".......WWE......",
    "................",
    "................",
    "................"]
T["long_bow"] = [
    "......WWE.......",
    ".....W.KE.......",
    "....W..K.E......",
    "....W...K.E.....",
    "...WE...K.E.....",
    "...WE....K.E....",
    "...ZZ....K.E....",
    "...ZY....K.E....",
    "...WE....K.E....",
    "...WE...K.E.....",
    "....W...K.E.....",
    "....W..K.E......",
    ".....W.KE.......",
    "......WWE.......",
    "................",
    "................"]
T["wand"] = [
    "................",
    "...........G....",
    "..........GHG...",
    ".........GHHHG..",
    "..........HHG...",
    ".........ZYH....",
    "........ZYZ.....",
    ".......WEZ......",
    "......WEF.......",
    ".....WEF........",
    "....WEF.........",
    "...WEF..........",
    "...EF...........",
    "................",
    "................",
    "................"]
T["rod"] = [
    "..........GG....",
    ".........GHHG...",
    "........ZGHHZ...",
    "........ZYZZ....",
    ".........WZ.....",
    "........WEF.....",
    ".......WEF......",
    "......WEF.......",
    ".....WEF........",
    "....WEF.........",
    "...WEF..........",
    "...ZZ...........",
    "...ZY...........",
    "................",
    "................",
    "................"]
T["arrow"] = [
    "................",
    "................",
    "...........AA...",
    "..........ABA...",
    ".........WBC....",
    "........WE......",
    ".......WE.......",
    "......WE........",
    ".....WE.........",
    "....WE..........",
    "..LLE...........",
    "..LME...........",
    "...M............",
    "................",
    "................",
    "................"]
T["arrows"] = [
    "................",
    ".........AA.AA..",
    "........ABAABA..",
    ".......WBCWBC...",
    "......WE.WE.....",
    ".....WE.WE......",
    "....WE.WE.......",
    "...WE.WE........",
    "..LLELLE........",
    "..LMELME........",
    "...M..M.........",
    "................",
    "................",
    "................",
    "................",
    "................"]
T["shield_round"] = [
    "................",
    ".....EEEEEE.....",
    "...EEWWWWWWEE...",
    "..EWWEWWEWWWFE..",
    "..EWWEWWEWWWFE..",
    ".EWWWEWYEWWWWFE.",
    ".EWWWEYZYWWWWFE.",
    ".EWWWEWYEWWWWFE.",
    ".EWWWEWWEWWWWFE.",
    "..EWWEWWEWWWFE..",
    "..EFWEWWEWWFFE..",
    "...EEFFFFFFEE...",
    ".....EEEEEE.....",
    "................",
    "................",
    "................"]
T["shield_kite"] = [
    "................",
    "...BBBBBBBBBB...",
    "...BAAAAAAAAC...",
    "...BAABBYBBAC...",
    "...BABBYZYBBC...",
    "...BABBBYBBBC...",
    "...BABBBBBBBC...",
    "....BABBBBBC....",
    "....BABBBBBC....",
    ".....BABBBC.....",
    "......BABC......",
    ".......BC.......",
    "................",
    "................",
    "................",
    "................"]
T["helmet_cap"] = [
    "................",
    "................",
    "................",
    "......LLLL......",
    "....LLMMMMNN....",
    "...LMMMMMMMMN...",
    "...LMMMMMMMMN...",
    "...LMMNNNNMMN...",
    "..LLMN....NMNN..",
    "..LMMN....NMMN..",
    "...NN......NN...",
    "................",
    "................",
    "................",
    "................",
    "................"]
T["helmet_iron"] = [
    "................",
    ".......AA.......",
    "......ABBA......",
    "....AABBBBBC....",
    "...ABBBBBBBBC...",
    "...ABBBBBBBBC...",
    "...ABKKKKKKBC...",
    "...ABBBKKBBBC...",
    "...ABB.KK.BBC...",
    "...ABB.KK.BBC...",
    "....BC....BC....",
    "................",
    "................",
    "................",
    "................",
    "................"]
T["armor"] = [
    "................",
    "...LLL....LLL...",
    "..LMMMLLLLMMMN..",
    "..LMMMMMMMMMMN..",
    "..LMMMMZZMMMMN..",
    "..LMMMMMMMMMMN..",
    "...NLMMMMMMNN...",
    "....LMMMMMMN....",
    "....LMMNNMMN....",
    "....LMMMMMMN....",
    "....LMMMMMMN....",
    "....NNNNNNNN....",
    "................",
    "................",
    "................",
    "................"]
T["robe"] = [
    "................",
    "....LLL..LLL....",
    "...LMMMLLMMMN...",
    "...LMMMMMMMMN...",
    "..LMMMMZZMMMMN..",
    "..LMMMMMMMMMMN..",
    "...NLMMMMMMNN...",
    "....LMMMMMMN....",
    "...LMMMMMMMMN...",
    "...LMMMMMMMMN...",
    "..LMMMMMMMMMMN..",
    "..NNNNNNNNNNNN..",
    "................",
    "................",
    "................",
    "................"]
T["chain"] = [
    "................",
    "...BBB....BBB...",
    "..BACABBBBACAC..",
    "..BCACACACACAC..",
    "..BACACACACACC..",
    "..BCACACACACAC..",
    "...CBACACACCC...",
    "....BCACACAC....",
    "....BACACACC....",
    "....BCACACAC....",
    "....BACACACC....",
    "....CCCCCCCC....",
    "................",
    "................",
    "................",
    "................"]
T["legs"] = [
    "................",
    "................",
    "....LLLLLLLN....",
    "....LMMZZMMN....",
    "....LMMMMMMN....",
    "....LMMNLMMN....",
    "....LMMNLMMN....",
    "....LMMNLMMN....",
    "....LMMNLMMN....",
    "....LMMNLMMN....",
    "....LMMNLMMN....",
    "....NNN.NNNN....",
    "................",
    "................",
    "................",
    "................"]
T["boots"] = [
    "................",
    "................",
    "................",
    "...LLL...LLL....",
    "...LMN...LMN....",
    "...LMN...LMN....",
    "...LMN...LMN....",
    "...LMN...LMN....",
    "...LMMN..LMMN...",
    "...LMMMN.LMMMN..",
    "...NNNNN.NNNNN..",
    "................",
    "................",
    "................",
    "................",
    "................"]
T["potion"] = [
    "................",
    "................",
    "......FEEF......",
    "......BAAB......",
    ".......AB.......",
    "......APPB......",
    ".....APPPQB.....",
    "....APPPPQQB....",
    "....APAPPQQB....",
    "....APPPPQRB....",
    "....BQQQQRRB....",
    ".....BRRRRB.....",
    "......BBBB......",
    "................",
    "................",
    "................"]
T["potion_big"] = [
    "................",
    ".......FEF......",
    ".......BAB......",
    "......BAAAB.....",
    "......BPPPB.....",
    ".....APPPPQB....",
    "....APAPPPQQB...",
    "...APAPPPPQQRB..",
    "...APPPPPPQQRB..",
    "...APPPPPQQQRB..",
    "...BQQQQQQQRRB..",
    "....BRRRRRRRB...",
    ".....BBBBBBB....",
    "................",
    "................",
    "................"]
T["tail"] = [
    "................",
    "................",
    "..........LM....",
    ".........LMN....",
    "........LMN.....",
    ".......LMN......",
    "......LMN.......",
    ".....LMN........",
    "....LMN.........",
    "...LMN..........",
    "..LMN...........",
    "..MN............",
    "..N.............",
    "................",
    "................",
    "................"]
T["pelt"] = [
    "................",
    "..L.........L...",
    "..LLL.....LLL...",
    "...LMMLLLMMN....",
    "...LMMMMMMMN....",
    "....LMMMMMN.....",
    "....LMMMMMN.....",
    "...LMMMMMMMN....",
    "...LMMMNMMMN....",
    "..LMMN...NMMN...",
    "..LN.......NN...",
    "................",
    "................",
    "................",
    "................",
    "................"]
T["ear"] = [
    "................",
    "................",
    ".........LL.....",
    "........LMML....",
    ".......LMMMN....",
    "......LMMNMN....",
    ".....LMMNMMN....",
    "....LMMNMMN.....",
    "....LMMMMN......",
    "...LMMMMN.......",
    "...LMMNN........",
    "....NN..........",
    "................",
    "................",
    "................",
    "................"]
T["bone"] = [
    "................",
    "................",
    "..AA........AA..",
    ".ABBA......ABBA.",
    ".ABBBA....ABBBC.",
    "..CBBBAAAABBBC..",
    "...CBBBBBBBBC...",
    "..ABBBCCCCBBBA..",
    ".ABBBC....CBBBC.",
    ".ABBC......CBBC.",
    "..CC........CC..",
    "................",
    "................",
    "................",
    "................",
    "................"]
T["tusk"] = [
    "................",
    "................",
    "..........AA....",
    ".........ABB....",
    "........ABBC....",
    ".......ABBC.....",
    "......ABBC......",
    ".....ABBC.......",
    "....ABBC........",
    "...ABBCC........",
    "...FFCC.........",
    "...FF...........",
    "................",
    "................",
    "................",
    "................"]
T["totem"] = [
    "................",
    ".....ZYYYZ......",
    "....ZWEEEWZ.....",
    "....ZEKEKEZ.....",
    "....ZEEEEEZ.....",
    "....ZEKKKEZ.....",
    ".....ZEEEZ......",
    "....LZWEWZN.....",
    "...LMZEEEZMN....",
    "....NZWEWZN.....",
    ".....ZEEEZ......",
    ".....ZEEEZ......",
    "......ZZZ.......",
    "................",
    "................",
    "................"]
T["signet"] = [
    "................",
    "................",
    "......ZYYZ......",
    ".....ZGHHGZ.....",
    ".....ZHGGHZ.....",
    "......ZYYZ......",
    ".....ZZ..ZZ.....",
    "....ZY....YZ....",
    "....Z......Z....",
    "....ZY....YZ....",
    ".....ZZ..ZZ.....",
    "......ZZZZ......",
    "................",
    "................",
    "................",
    "................"]

# ---- fine versions: rare and epic items carry gems, gold bands and a glint (S) that
# the commons do not have, so better gear reads richer at a glance.
T["broadsword_fine"] = [
    "............AAS.",
    "...........AABA.",
    "..........AABC..",
    ".........AABC...",
    "........AABC....",
    ".......AABC.....",
    "......AABC......",
    "..YZ.AABC.......",
    "...ZZABC........",
    "....ZGC.........",
    "...ZHZZ.........",
    "..F..ZZY........",
    ".FEF............",
    ".GF.............",
    "................",
    "................"]
T["battle_axe_fine"] = [
    "......BAS..SAB..",
    ".....BAAAAAAAAB.",
    ".....BAAZGHZAAB.",
    ".....CBBZYZZBBC.",
    "......CC.WE..CC.",
    ".........WE.....",
    "........WEF.....",
    "........ZY......",
    ".......WEF......",
    ".......WE.......",
    "......WEF.......",
    "......ZY........",
    ".....WEF........",
    ".....ZZ.........",
    "................",
    "................"]
T["hammer_fine"] = [
    "................",
    ".......ASB......",
    "......AABBB.....",
    ".....AABBBBC....",
    "....ZYZZZZZZ....",
    "....CBBGHBCW....",
    ".....CCCC.WE....",
    ".........WEF....",
    "........ZYF.....",
    ".......WEF......",
    "......WEF.......",
    ".....ZYF........",
    "....ZZF.........",
    "....ZY..........",
    "................",
    "................"]
T["long_bow_fine"] = [
    "......YWE.......",
    ".....W.KE.......",
    "....W..K.E......",
    "....W...K.E.....",
    "...WE...K.E.....",
    "...WE....K.E....",
    "...GZ....K.E....",
    "...HY....K.E....",
    "...WE....K.E....",
    "...WE...K.E.....",
    "....W...K.E.....",
    "....W..K.E......",
    ".....W.KE.......",
    "......YWE.......",
    "................",
    "................"]
T["wand_fine"] = [
    "...........Y....",
    "..........GSG...",
    ".........GHHHGY.",
    "........YGHHHG..",
    "..........HHGZ..",
    ".........ZYHZ...",
    "........ZYZ.....",
    ".......WEZ......",
    "......WYF.......",
    ".....WEF........",
    "....WYF.........",
    "...WEF..........",
    "...ZF...........",
    "...Y............",
    "................",
    "................"]
T["rod_fine"] = [
    "..........GG....",
    ".........GSHG...",
    "........ZGHHZ...",
    "........ZYZZ.L..",
    ".........WZLM...",
    "........WEF.....",
    ".......WYFL.....",
    "......WEFLM.....",
    ".....WEF........",
    "...L.YF.........",
    "...MWEF.........",
    "...ZZ...........",
    "...ZY...........",
    "................",
    "................",
    "................"]
T["chain_fine"] = [
    "................",
    "...ZYZ....ZYZ...",
    "..BACABBBBACAC..",
    "..BCACACACACAC..",
    "..BACACGCACACC..",
    "..BCACACACACAC..",
    "...CBACACACCC...",
    "....BCACACAC....",
    "....BACACACC....",
    "....BCACACAC....",
    "....BACACACC....",
    "....ZZYZZYZZ....",
    "................",
    "................",
    "................",
    "................"]

STEEL = {"A": "db_white", "B": "db_steel", "C": "db_mauve"}
IRON = {"A": "db_ice", "B": "db_steel", "C": "db_slate"}
RUST = {"A": "db_tan", "B": "db_brown", "C": "db_umber"}
TRAIN = {"A": "db_peach", "B": "db_tan", "C": "db_brown"}          # wooden practice blades
WOOD = {"W": "db_tan", "E": "db_brown", "F": "db_umber"}
DARKWOOD = {"W": "db_brown", "E": "db_umber", "F": "db_plum"}
GOLD = {"Y": "db_yellow", "Z": "db_bronze"}
LEATHER = {"L": "db_tan", "M": "db_brown", "N": "db_umber"}
CLOTH_BLUE = {"L": "db_sky", "M": "db_blue", "N": "db_indigo"}
FEATHER = {"L": "db_white", "M": "db_rose", "N": "db_crimson"}
GLASS = {"A": "db_white", "B": "db_steel"}
RUBY = {"G": "db_rose", "H": "db_crimson"}
SAPPHIRE = {"G": "db_sky", "H": "db_blue"}
EMERALD = {"G": "db_lime", "H": "db_green"}
SHINE = {"S": "db_white"}


def P(*ds):
    out = {}
    for d in ds:
        out.update(d)
    return out


ITEMS = {
    "rusty_sword": ("sword", P(RUST, WOOD, GOLD)),
    "short_sword": ("sword", P(STEEL, WOOD, GOLD)),
    "broadsword": ("broadsword_fine", P(IRON, DARKWOOD, GOLD, RUBY, SHINE)),
    "hand_axe": ("axe", P(STEEL, WOOD)),
    "battle_axe": ("battle_axe_fine", P(IRON, DARKWOOD, GOLD, RUBY, SHINE)),
    "mace": ("mace", P(STEEL, WOOD, GOLD)),
    "war_hammer": ("hammer_fine", P(IRON, DARKWOOD, GOLD, SAPPHIRE, SHINE)),
    "hunting_bow": ("bow", P(WOOD, GOLD, {"K": "db_ice"})),
    "long_bow": ("long_bow_fine", P(DARKWOOD, GOLD, EMERALD, {"K": "db_ice"})),
    "apprentice_wand": ("wand", P(WOOD, GOLD, {"G": "db_yellow", "H": "db_orange"})),
    "ember_wand": ("wand_fine", P(DARKWOOD, GOLD, SHINE, {"G": "db_orange", "H": "db_crimson"})),
    "prayer_rod": ("rod", P(WOOD, GOLD, {"G": "db_ice", "H": "db_cyan"})),
    "sacred_rod": ("rod_fine", P(DARKWOOD, GOLD, SHINE, {"G": "db_lime", "H": "db_green", "L": "db_lime", "M": "db_green"})),
    "arrow": ("arrows", P(STEEL, WOOD, FEATHER)),
    "wooden_shield": ("shield_round", P(WOOD, GOLD)),
    "iron_shield": ("shield_kite", P(IRON, GOLD)),
    "leather_helmet": ("helmet_cap", P(LEATHER)),
    "leather_armor": ("armor", P(LEATHER, GOLD)),
    "leather_legs": ("legs", P(LEATHER, GOLD)),
    "leather_boots": ("boots", P(LEATHER)),
    "cloth_robe": ("robe", P(CLOTH_BLUE, GOLD)),
    "iron_helmet": ("helmet_iron", P(IRON, {"K": "db_night"})),
    "chain_armor": ("chain_fine", P(IRON, GOLD, {"G": "db_sky"})),
    "iron_legs": ("legs", P({"L": "db_ice", "M": "db_steel", "N": "db_slate"}, GOLD)),
    "health_potion": ("potion", P(GLASS, {"E": "db_brown", "F": "db_umber", "P": "db_rose", "Q": "db_crimson", "R": "db_umber"})),
    "mana_potion": ("potion", P(GLASS, {"E": "db_brown", "F": "db_umber", "P": "db_sky", "Q": "db_blue", "R": "db_indigo"})),
    "strong_health_potion": ("potion_big", P(GLASS, {"E": "db_yellow", "F": "db_bronze", "P": "db_rose", "Q": "db_crimson", "R": "db_umber"})),
    "strong_mana_potion": ("potion_big", P(GLASS, {"E": "db_yellow", "F": "db_bronze", "P": "db_sky", "Q": "db_blue", "R": "db_indigo"})),
    "training_sword": ("sword", P(TRAIN, DARKWOOD, {"Y": "db_tan", "Z": "db_brown"})),
    "training_axe": ("axe", P(TRAIN, DARKWOOD)),
    "training_club": ("mace", P(TRAIN, DARKWOOD, {"Y": "db_tan", "Z": "db_brown"})),
    "training_bow": ("bow", P(TRAIN, {"W": "db_peach", "E": "db_tan", "F": "db_brown"}, {"Y": "db_tan", "Z": "db_brown", "K": "db_white"})),
    "training_wand": ("wand", P(DARKWOOD, {"Y": "db_tan", "Z": "db_brown", "G": "db_ice", "H": "db_sky"})),
    "training_shield": ("shield_round", P({"W": "db_peach", "E": "db_tan", "F": "db_brown"}, {"Y": "db_tan", "Z": "db_brown"})),
    "rat_tail": ("tail", P({"L": "db_pink", "M": "db_rose", "N": "db_plum"})),
    "wolf_pelt": ("pelt", P({"L": "db_steel", "M": "db_mauve", "N": "db_slate"})),
    "goblin_ear": ("ear", P({"L": "db_lime", "M": "db_green", "N": "db_olive"})),
    "bone_shard": ("bone", P({"A": "db_white", "B": "db_ice", "C": "db_steel"})),
    "orc_tusk": ("tusk", P({"A": "db_white", "B": "db_peach", "C": "db_tan", "F": "db_umber"})),
    "war_totem": ("totem", P(DARKWOOD, GOLD, {"K": "db_crimson", "L": "db_rose", "M": "db_crimson", "N": "db_umber"})),
    "chief_signet": ("signet", P(GOLD, {"G": "db_rose", "H": "db_crimson"})),
}


def build():
    out = []
    for iid, (tpl, pal) in ITEMS.items():
        rows = T[tpl]
        if rows[0].strip(".") and not rows[-1].strip("."):
            rows = ["." * 16] + rows[:-1]          # keep a 1-px margin for the outline
        assert len(rows) == 16 and all(len(r) == 16 for r in rows), (tpl, [len(r) for r in rows])
        used = set("".join(rows)) - {"."}
        missing = used - set(pal)
        assert not missing, (iid, tpl, missing)
        out.append({"id": iid, "category": "items", "size": 16, "outline": "auto",
                    "notes": "Item icon from the '%s' template (tools/art/item_art.py)." % tpl,
                    "palette": {".": "transparent", **{k: v for k, v in pal.items() if k in used}},
                    "frames": [rows]})
    return out


if __name__ == "__main__":
    items = build()
    if "--preview" in sys.argv:
        from PIL import Image
        cols = json.load(open("art_src/palette.json", encoding="utf-8"))["colors"]
        sc, per = 4, 10
        img = Image.new("RGB", (per * (16 * sc + 6), ((len(items) + per - 1) // per) * (16 * sc + 6)), (58, 63, 74))
        for i, d in enumerate(items):
            ox, oy = (i % per) * (16 * sc + 6), (i // per) * (16 * sc + 6)
            for y, r in enumerate(d["frames"][0]):
                for x, ch in enumerate(r):
                    if ch == ".": continue
                    v = cols[d["palette"][ch]]
                    c = tuple(int(v[j:j + 2], 16) for j in (1, 3, 5))
                    for a in range(sc):
                        for b in range(sc):
                            img.putpixel((ox + x * sc + a, oy + y * sc + b), c)
        img.save(sys.argv[sys.argv.index("--preview") + 1])
        print("preview written")
    else:
        for d in items:
            json.dump(d, open("art_src/items/%s.sprite.json" % d["id"], "w", encoding="utf-8"), indent=2)
        print("wrote %d item icons" % len(items))
