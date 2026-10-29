"""Store cosmetics (D-103): the production copies of the six cosmetics the owner approved for the
PC Store on 2026-10-29 (board docs/decisoes/cosmeticos_todos.png).

    python tools/art/store_cosmetics_art.py

- All six are drawn by tools/art/cosmetic_fx_v2.py (design/cosmetic_fx_v2/sheets); this copies
  every facing sheet to assets/cosmetics/<id>[_view].png and writes their entries in
  resources/data/cosmetics.json from the design manifest (same size, anchor, views, phases).
- Avatar Carmesim and Guardião das Cordas are the owner's B alternatives; Asas do Arauto is the
  large v1 (the p2 silhouette is already the pass Angel Wings).
- Prices live in resources/data/cash_shop.json (products of kind "cosmetic").
"""
import json
import os
import shutil

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
DESIGN = os.path.join(ROOT, "design", "cosmetic_fx_v2")
ASSETS = os.path.join(ROOT, "assets", "cosmetics")
COSMETICS = os.path.join(ROOT, "resources", "data", "cosmetics.json")
# id, design source, English name (pt-BR in resources/i18n/pt_BR.json), category, behaviour
STORE = [
    ("ancestral_wolf", "lobo_ancestral", "Ancestral Wolf", "spirit", "periodic_out_of_combat"),
    ("forest_spirit", "espirito_da_floresta", "Forest Spirit", "spirit", "periodic_out_of_combat"),
    ("phantom_sentinel", "sentinela_fantasma", "Phantom Sentinel", "spirit", "periodic_out_of_combat"),
    ("herald_wings", "asas_do_arauto", "Herald's Wings", "wings", "continuous"),
    ("crimson_avatar", "avatar_carmesim_b", "Crimson Avatar", "spirit", "periodic_out_of_combat"),
    ("string_guardian", "guardiao_das_cordas_b", "Guardian of the Strings", "spirit", "periodic_out_of_combat"),
]
VIEWS = ["", "_n_back", "_n", "_side", "_side_front"]
KEEP = ["w", "h", "anchor", "frames", "frame_ms", "layers", "views", "phases", "facing", "layer_class", "head_box"]
HOW = "Store (PC client): buy it with Spools."


def main():
    manifest = json.load(open(os.path.join(DESIGN, "manifest.json"), encoding="utf-8"))
    doc = json.load(open(COSMETICS, encoding="utf-8"))
    ids = {s[0] for s in STORE}
    entries = [c for c in doc.get("cosmetics", []) if str(c.get("id", "")) not in ids]
    for cid, src, name, cat, beh in STORE:
        n = 0
        for v in VIEWS:
            f = os.path.join(DESIGN, "sheets", src + v + ".png")
            if os.path.exists(f):
                shutil.copyfile(f, os.path.join(ASSETS, cid + v + ".png"))
                n += 1
        m = manifest[src]
        e = {"id": cid, "name": name, "category": cat, "behavior": beh, "approved": True,
             "source": "store", "how": HOW}
        e.update({k: m[k] for k in KEEP if k in m})
        entries.append(e)
        print("cosmetic", cid, "from", src, "sheets", n)
    doc["cosmetics"] = entries
    with open(COSMETICS, "w", encoding="utf-8", newline="\n") as fh:
        json.dump(doc, fh, indent=1, ensure_ascii=False)
        fh.write("\n")


if __name__ == "__main__":
    main()
