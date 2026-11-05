"""Battle-pass wings (D-094): the production copies of the two wings the beta pass offers, and
their token icons.

    python tools/art/pass_wings_art.py

- Angel = the Herald's silhouette proposal p2 ("angelicais majestosas"); Demon = asas_demoniacas.
  Both are drawn by tools/art/cosmetic_fx_v2.py (design/cosmetic_fx_v2/sheets); this copies every
  facing sheet to assets/cosmetics/pass_wings_<kind>[_view].png and writes their entries in
  resources/data/cosmetics.json from the design manifest (same size, anchor, views, phases).
- Token icons: assets/items/wings_token_<kind>.png and the editable grid in art_src/items.
"""
import json
import os
import shutil
import sys

from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import pet_art as PA                                 # noqa: E402  (palette snap, grids, medallion)

ROOT = PA.ROOT
DESIGN = os.path.join(ROOT, "design", "cosmetic_fx_v2")
ASSETS = os.path.join(ROOT, "assets", "cosmetics")
COSMETICS = os.path.join(ROOT, "resources", "data", "cosmetics.json")
WINGS = [
    {"kind": "angel", "src": "asas_do_arauto_p2", "name": "Angel Wings", "rim": "#e8e8f0", "face": "#1a2240",
     "how": "Battle pass, beta season: defeat the Orc Chief and the Mire Matriarch 15 times each."},
    {"kind": "demon", "src": "asas_demoniacas", "name": "Demon Wings", "rim": "#c8a040", "face": "#2a1018",
     "how": "Battle pass, beta season: defeat the Orc Chief and the Mire Matriarch 15 times each."},
    {"kind": "ashen", "src": "asas_de_cinza", "name": "Ashen Wings", "rim": "#d87020", "face": "#201818",
     "how": "Battle pass, season 1 (premium track): its last reward."},
]
VIEWS = ["", "_n_back", "_n", "_side", "_side_front"]
KEEP = ["w", "h", "anchor", "frames", "frame_ms", "layers", "views", "phases", "facing", "layer_class", "head_box"]


def main():
    manifest = json.load(open(os.path.join(DESIGN, "manifest.json"), encoding="utf-8"))
    os.makedirs(ASSETS, exist_ok=True)
    doc = json.load(open(COSMETICS, encoding="utf-8"))
    entries = [c for c in doc.get("cosmetics", []) if not str(c.get("id", "")).startswith("pass_wings_")]
    passes = []                                       # listed first, as before
    for wdef in WINGS:
        cid = "pass_wings_" + wdef["kind"]
        for v in VIEWS:
            shutil.copyfile(os.path.join(DESIGN, "sheets", wdef["src"] + v + ".png"), os.path.join(ASSETS, cid + v + ".png"))
        m = manifest[wdef["src"]]
        e = {"id": cid, "name": wdef["name"], "category": "wings", "behavior": "continuous", "approved": True,
             "source": "battle_pass", "how": wdef["how"]}
        e.update({k: m[k] for k in KEEP if k in m})
        passes.append(e)
        # the token: an open frame of the wings (front view), cropped to the wings, on a medallion
        sheet = Image.open(os.path.join(ASSETS, cid + ".png")).convert("RGBA")
        f = 20
        fr = sheet.crop((f * m["w"], 0, f * m["w"] + m["w"], m["h"]))
        box = fr.getbbox()
        fr = fr.crop(box)
        side = max(fr.size)
        sq = Image.new("RGBA", (side, side), (0, 0, 0, 0))
        sq.alpha_composite(fr, ((side - fr.width) // 2, (side - fr.height) // 2))
        icon = PA.snap(PA.token(sq, wdef["rim"], wdef["face"]))
        tid = "wings_token_" + wdef["kind"]
        icon.save(os.path.join(PA.OUT_ITEMS, tid + ".png"))
        note = "%s Token: the wings open, on a medallion (tools/art/pass_wings_art.py)." % wdef["name"]
        with open(os.path.join(PA.ART_ITEMS, tid + ".sprite.json"), "w", encoding="utf-8", newline="\n") as fh:
            json.dump(PA.grid_json(icon, tid, note), fh, indent=2)
            fh.write("\n")
        print("wings", cid)
    doc["cosmetics"] = passes + entries
    with open(COSMETICS, "w", encoding="utf-8", newline="\n") as fh:
        json.dump(doc, fh, indent=1, ensure_ascii=False)
        fh.write("\n")


if __name__ == "__main__":
    main()
