"""Definitive outfits (D-091 phase 1, approved by the owner on 2026-10-29): one complete sheet per
outfit and view, no addons, no layers. Replaces tools/art/outfit_art.py for the quest outfits.

The designs are the Outfit Studio round two (tools/art/outfit_studio_r2_designs.py, approved board
design/outfit_studio_r2/_colecao_comparada.png); this script only turns the approved ones into
production sprite sources and prints their dye channels for resources/data/outfits.json:

    outfit_<id>.png (side)  outfit_<id>_s.png (front)  outfit_<id>_n.png (back)

    PYTHONUTF8=1 python tools/art/outfit_final_art.py          # writes art_src/characters/
    PYTHONUTF8=1 python tools/art/outfit_final_art.py --dye    # the dye hexes, light to dark

then render with tools/sprite_forge.gd as usual.
"""
import json, os, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import outfit_studio_r2 as r2      # noqa: E402  frames_of, check, pal_of (read only)

# the owner's approval of 2026-10-29: the five refined quest outfits and eight new ones
APPROVED = ["huntsman", "ranger", "warden", "thread_weaver", "herald",
            "wyrmslayer", "sunscar_nomad", "ashen_exorcist", "grove_keeper",
            "needlebearer", "tunnel_delver", "portal_chronicler", "tusk_raider"]
VIEWS = (("side", ""), ("s", "_s"), ("n", "_n"))

PALETTE = json.load(open(os.path.join(r2.ROOT, "art_src", "palette.json"), encoding="utf-8"))["colors"]


def designs():
    d = r2.all_designs()
    missing = [k for k in APPROVED if k not in d]
    assert not missing, missing
    return {k: d[k] for k in APPROVED}


def sheets():
    out = []
    for pid, p in designs().items():
        bad = r2.check(pid, p)
        assert not bad, bad
        pal = r2.pal_of(p)
        for vid, suf in VIEWS:
            frames = r2.frames_of(p["views"][vid])
            used = set("".join("".join(f) for f in frames)) - {"."}
            out.append({"id": "outfit_%s%s" % (pid, suf), "category": "characters", "size": 16, "outline": "auto",
                        "notes": p["notes"] + {"": "", "_s": " Front view.", "_n": " Back view."}[suf]
                        + " Definitive outfit, no addons (D-091; tools/art/outfit_final_art.py).",
                        "palette": {".": "transparent", **{k: pal[k] for k in sorted(used)}},
                        "frames": frames})
    return out


def _lum(hx):
    r, g, b = (int(hx[i:i + 2], 16) for i in (1, 3, 5))
    return 0.299 * r + 0.587 * g + 0.114 * b


def dye():
    """outfits.json dye channels: the colours of each channel, light to dark."""
    res = {}
    for pid, p in designs().items():
        ch = {}
        for part in ("primary", "secondary"):
            cols = []
            for k in p["dye"].get(part, []):
                hx = PALETTE[p["pal"][k]].lower()
                if hx not in cols:
                    cols.append(hx)
            ch[part] = sorted(cols, key=_lum, reverse=True)
        res[pid] = {"name": p["name"], "dye": ch}
    return res


if __name__ == "__main__":
    if "--dye" in sys.argv:
        print(json.dumps(dye(), indent=1))
    else:
        for d in sheets():
            json.dump(d, open(os.path.join(r2.ROOT, "art_src", "characters", "%s.sprite.json" % d["id"]), "w",
                              encoding="utf-8", newline="\n"), indent=2)
            print("wrote", d["id"])
