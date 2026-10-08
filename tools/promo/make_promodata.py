"""Promo videos (docs/PROMO.md), step 0: builds <work>/promodata_base, the scratch server data the
scenes run on. Four level-100 heroes at the Hollowmere temple, one per vocation, each on its own
test account (all with the source account's test password):
    dev/Bram (warrior, GM on --gm-insecure-test)   admin/Lyra (archer, GM)
    promo3/Ilsa (mage)                             promo4/Oren (cleric)

    python tools/promo/make_promodata.py <source data dir> [work dir]

<source data dir> is a throw-away test data folder (never the real save) that has
accounts/dev.json and at least one character file to copy the record layout from.
"""
import copy, glob, json, os, shutil, sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
HEROES = [
    ("dev", "Bram", "warrior", {"weapon": "dawnsplitter", "shield": "wardens_bulwark", "body": "glacier_plate", "head": "frostforged_helm"}),
    ("admin", "Lyra", "archer", {"weapon": "gloamstring_longbow", "body": "scorchscale_vest", "head": "trackers_hood",
                                 "ammo": "wyrmbone_arrow"}),
    ("promo3", "Ilsa", "mage", {"weapon": "hoarfrost_scepter", "body": "loomspun_robe"}),
    ("promo4", "Oren", "cleric", {"weapon": "wraithbane_rod", "body": "mirewoven_robe"}),
]

def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    src = sys.argv[1]
    work = sys.argv[2] if len(sys.argv) > 2 else os.path.join(ROOT, "build", "promo")
    acc = json.load(open(os.path.join(src, "accounts", "dev.json"), encoding="utf-8"))
    chars = [p for p in glob.glob(os.path.join(src, "characters", "*.json"))]
    if not chars:
        sys.exit("no character file in %s/characters to copy the layout from" % src)
    tpl = json.load(open(chars[0], encoding="utf-8"))
    out = os.path.join(work, "promodata_base")
    shutil.rmtree(out, ignore_errors=True)
    os.makedirs(os.path.join(out, "accounts")); os.makedirs(os.path.join(out, "characters"))
    for account, name, voc, eq in HEROES:
        c = copy.deepcopy(tpl)
        c.update(name=name, vocation=voc, account=account, level=100, xp=0, map="town", x=17, y=12, hp=99999, mana=99999)
        c["equipment"] = {slot: {"id": item, "count": 900 if slot == "ammo" else 1} for slot, item in eq.items()}
        c["skills"] = {k: {"level": 70, "tries": 0.0} for k in c.get("skills", {})}
        c["skills"]["magic"] = {"level": 60 if voc in ("mage", "cleric") else 20, "tries": 0.0}
        c["tutorial"] = {"skipped": True, "step": "done", "tips": []}
        json.dump(c, open(os.path.join(out, "characters", name.lower() + ".json"), "w", encoding="utf-8"), indent=1)
        a = copy.deepcopy(acc)
        a["name"] = account
        a["characters"] = [name]
        json.dump(a, open(os.path.join(out, "accounts", account + ".json"), "w", encoding="utf-8"), indent=1)
    print("wrote", out)

main()
