"""Visual sweep of every map (review 2026-11-06): the checks no single round ran across the whole
world. Read-only; prints a report and writes docs/art_review/img/sweep_report.json.

  1. missing art: tiles, wall fronts, decor, objects, monsters, NPCs, floor animations
  2. contrast: every spawn's monster against the floor it really stands on (the walkable cells
     inside its spawn radius), every NPC against the cell under it (the 15 L rule)
  3. eaten cells: a one-cell patch of a tile whose border priority is lower than all its
     neighbours' (they spill over it and leave a cross, like the lava before D-121)
  4. still liquids: unwalkable water-like tiles with no floor animation
  5. animation: monsters whose sheet has fewer than 7 frames or no animation entry

  python tools/art/visual_sweep.py
"""
import glob
import json
import os
from collections import Counter

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
os.chdir(ROOT)
TILES = json.load(open("resources/data/tiles.json", encoding="utf-8"))["tiles"]
BY_SYM = {t["symbol"]: t for t in TILES}
BY_ID = {t["id"]: t for t in TILES}
MONS = {m["id"]: m for m in json.load(open("resources/data/monsters.json", encoding="utf-8"))["monsters"]}
NPCS = {n["id"]: n for n in json.load(open("resources/data/npcs.json", encoding="utf-8"))["npcs"]}
ANIMS = json.load(open("resources/data/sprites.json", encoding="utf-8"))
ANIMS = ANIMS.get("sprites", ANIMS)
OUT = {(0x1d, 0x1d, 0x1c), (0, 0, 0)}


def L(c):
    return 0.299 * c[0] + 0.587 * c[1] + 0.114 * c[2]


_cache = {}


def mean_l(path, square=True):
    if path in _cache:
        return _cache[path]
    if not os.path.exists(path):
        _cache[path] = None
        return None
    im = Image.open(path).convert("RGBA")
    w = im.height if square else im.width
    s = n = 0
    px = im.load()
    for y in range(im.height):
        for x in range(min(w, im.width)):
            c = px[x, y]
            if c[3] == 0 or c[:3] in OUT:
                continue
            s += L(c)
            n += 1
    _cache[path] = s / n if n else None
    return _cache[path]


def art_id(t):
    return t.get("art") or t["id"]


def look(t):
    g = t.get("ground", "")
    if g and g != "auto" and g in BY_ID:
        return BY_ID[g]
    return t


report = {"missing": [], "contrast": [], "eaten": [], "still_liquids": [], "animation": []}

# 1. missing art ------------------------------------------------------------------------------
for t in TILES:
    a = art_id(t)
    if not os.path.exists("assets/tiles/%s.png" % a) and not t.get("decor"):
        report["missing"].append("tile %s (%s)" % (t["id"], a))
    if t.get("autoface") and not os.path.exists("assets/tiles/%s_face.png" % a):
        report["missing"].append("wall front %s_face" % a)
    if t.get("floor_anim") and not os.path.exists("assets/effects/%s.png" % t["floor_anim"]):
        report["missing"].append("floor animation %s" % t["floor_anim"])
for m in MONS.values():
    if not os.path.exists("assets/monsters/%s.png" % m["sprite"]):
        report["missing"].append("monster %s" % m["sprite"])
for n in NPCS.values():
    sp = n.get("sprite", n["id"])
    if not os.path.exists("assets/npcs/%s.png" % sp) and not os.path.exists("assets/characters/%s.png" % sp):
        report["missing"].append("npc %s" % sp)
maps = {}
for f in sorted(glob.glob("resources/maps/*.json")):
    d = json.load(open(f, encoding="utf-8"))
    maps[d["id"]] = d
    for dec in d.get("decor", []):
        if not os.path.exists("assets/objects/%s.png" % dec["sprite"]):
            report["missing"].append("%s: decor %s" % (d["id"], dec["sprite"]))
    for o in d.get("objects", []):
        sp = o.get("sprite")
        if sp and not os.path.exists("assets/objects/%s.png" % sp):
            report["missing"].append("%s: object %s" % (d["id"], sp))

# 2. contrast on the real floor ---------------------------------------------------------------
def floor_l(tid):
    t = BY_ID[tid]
    fs = sorted(f for f in glob.glob("assets/tiles/%s*.png" % art_id(t))
                if os.path.basename(f)[len(art_id(t)):] == ".png" or os.path.basename(f)[len(art_id(t)):].startswith("_v"))[:8]
    vals = [mean_l(f, square=False) for f in fs]
    vals = [v for v in vals if v is not None]
    return sum(vals) / len(vals) if vals else None


seen_pairs = {}
for mid, d in maps.items():
    rows = d["rows"]
    H, W = d["height"], d["width"]
    for sp in d.get("spawns", []):
        m = MONS.get(sp["monster"])
        if not m:
            continue
        cx, cy = sp["center"]
        r = int(sp.get("radius", 3))
        cnt = Counter()
        for y in range(max(0, cy - r), min(H, cy + r + 1)):
            for x in range(max(0, cx - r), min(W, cx + r + 1)):
                t = BY_SYM.get(rows[y][x])
                if t and t["walkable"]:
                    cnt[look(t)["id"]] += 1
        total = sum(cnt.values()) or 1
        ml = mean_l("assets/monsters/%s.png" % m["sprite"])
        for tid, n in cnt.items():
            if n / total < 0.2 or ml is None:
                continue                                  # the floor it is mostly seen on
            fl = floor_l(tid)
            if fl is None:
                continue
            key = (m["id"], tid)
            if key in seen_pairs:
                seen_pairs[key][2].add(mid)
                continue
            seen_pairs[key] = [abs(ml - fl), round(n / total, 2), {mid}]
    for np_ in d.get("npcs", []):
        n = NPCS.get(np_.get("def", ""))
        if not n:
            continue
        x, y = np_["pos"]
        t = BY_SYM.get(rows[y][x])
        if not t:
            continue
        sp = n.get("sprite", n["id"])
        p = "assets/npcs/%s.png" % sp if os.path.exists("assets/npcs/%s.png" % sp) else "assets/characters/%s.png" % sp
        ml, fl = mean_l(p), floor_l(look(t)["id"])
        if ml is not None and fl is not None and abs(ml - fl) < 15:
            report["contrast"].append({"what": "npc %s" % n["id"], "floor": look(t)["id"], "diff": round(abs(ml - fl), 1), "maps": [mid]})
for (mid_, tid), (diff, share, ms) in seen_pairs.items():
    if diff < 15:
        report["contrast"].append({"what": "monster %s" % mid_, "floor": tid, "diff": round(diff, 1), "share": share, "maps": sorted(ms)})
report["contrast"].sort(key=lambda e: e["diff"])

# 3. eaten one-cell patches -------------------------------------------------------------------
eaten = Counter()
where = {}
for mid, d in maps.items():
    rows = d["rows"]
    H, W = d["height"], d["width"]
    for y in range(1, H - 1):
        for x in range(1, W - 1):
            t = BY_SYM.get(rows[y][x])
            if not t or "border" not in t or t.get("decor"):
                continue
            ns = [BY_SYM.get(rows[y + dy][x + dx]) for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))]
            if all(n and n["id"] != t["id"] and n.get("border", 0) > t["border"] for n in ns):
                k = (mid, t["id"])
                eaten[k] += 1
                where.setdefault(k, (x, y))
for (mid, tid), n in eaten.most_common():
    report["eaten"].append({"map": mid, "tile": tid, "cells": n, "first": where[(mid, tid)]})

# 4. still liquids ----------------------------------------------------------------------------
for t in TILES:
    i = t["id"]
    if not t["walkable"] and any(w in i for w in ("water", "pool", "lava", "mud", "tar", "bog", "acid", "lake")) and not t.get("floor_anim"):
        used = [mid for mid, d in maps.items() if any(t["symbol"] in r for r in d["rows"])]
        if used:
            report["still_liquids"].append({"tile": i, "maps": used})

# 5. animation --------------------------------------------------------------------------------
for m in MONS.values():
    p = "assets/monsters/%s.png" % m["sprite"]
    if not os.path.exists(p):
        continue
    im = Image.open(p)
    frames = im.width // im.height if im.height else 0
    if m["sprite"] not in ANIMS:
        report["animation"].append("%s: no animation entry" % m["sprite"])
    elif frames < 7:
        report["animation"].append("%s: %d frames (7 expected)" % (m["sprite"], frames))

os.makedirs("docs/art_review/img", exist_ok=True)
json.dump(report, open("docs/art_review/img/sweep_report.json", "w", encoding="utf-8"), indent=1, ensure_ascii=False, default=list)
for k, v in report.items():
    print("== %s: %d" % (k, len(v)))
    for e in v[:40]:
        print("  ", e)
