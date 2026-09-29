"""Renders a game map (resources/maps/<id>.json) to an RGBA image with the real tile art.

Follows the client's rules (client/scripts/world/world_view.gd) closely enough for an
overview: per-cell art variants chosen with the same cell hash, wall faces where the tile
below is not a wall, vertical battlement art, ground under decor ("auto" = most common
walkable neighbour), decor sprites standing on their tile, big map decor, objects, NPCs and
roofs. Terrain border blending and animations are left out.
"""
from __future__ import annotations

import os

from imaging import Image, read_png

TS = 16
_MASK = (1 << 64) - 1


def _s64(v: int) -> int:
    v &= _MASK
    return v - (1 << 64) if v >> 63 else v


def cell_hash(x: int, y: int) -> int:
    """world_view.gd _cell_hash with GDScript's 64-bit wrapping integers."""
    h = _s64((x * 73856093) ^ (y * 19349663))
    h = _s64((h ^ (h >> 13)) * 1274126177)
    return abs(_s64(h ^ (h >> 16)))


class Art:
    """Loads and caches sprites from assets/<category>/<id>.png (None when missing)."""

    def __init__(self, assets_dir: str):
        self.dir = assets_dir
        self.cache: dict[str, Image | None] = {}

    def get(self, category: str, name: str) -> Image | None:
        key = f"{category}/{name}"
        if key not in self.cache:
            p = os.path.join(self.dir, category, name + ".png")
            self.cache[key] = read_png(p) if os.path.isfile(p) else None
        return self.cache[key]


def _hex(c: str):
    c = (c or "000000").lstrip("#")
    return (int(c[0:2], 16), int(c[2:4], 16), int(c[4:6], 16), 255)


def render_map(m: dict, tiles: list[dict], art: Art, npc_defs: dict | None = None) -> Image:
    by_sym = {t["symbol"]: t for t in tiles}
    by_id = {t["id"]: t for t in tiles}
    void = by_id.get("void", {"id": "void", "color": "000000", "walkable": False})
    rows = m["rows"]
    W, H = int(m["width"]), int(m["height"])

    def tile_at(x, y):
        if y < 0 or y >= H or x < 0 or x >= W or x >= len(rows[y]):
            return void
        return by_sym.get(rows[y][x], void)

    def look(t):
        g = t.get("ground", "")
        if g and g != "auto" and g in by_id:
            return by_id[g]
        return t

    def look_at(t, x, y):
        if t.get("ground", "") != "auto":
            return look(t)
        count: dict[str, int] = {}
        order: list[str] = []
        for ox, oy in ((1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (-1, -1), (1, -1), (-1, 1)):
            qx, qy = x + ox, y + oy
            if qx < 0 or qy < 0 or qx >= W or qy >= H:
                continue
            n = look(tile_at(qx, qy))
            if n.get("walkable") and n.get("ground", "") != "auto":
                if n["id"] not in count:
                    order.append(n["id"])
                count[n["id"]] = count.get(n["id"], 0) + 1
        best = None
        for k in order:
            if best is None or count[k] > count[best]:
                best = k
        return by_id[best] if best else by_id.get("dirt", t)

    variants: dict[str, list[Image]] = {}

    def tile_art(t) -> list[Image]:
        aid = t.get("art") or t["id"]
        if aid not in variants:
            base = art.get("tiles", aid)
            vs = [base] if base else []
            for vn in range(1, 8):
                v = art.get("tiles", f"{aid}_v{vn}")
                if v:
                    vs.append(v)
            variants[aid] = vs
        return variants[aid]

    faces: dict[str, list[Image]] = {}

    def face_art(t) -> list[Image]:
        aid = t.get("art") or t["id"]
        if aid not in faces:
            fs = [a for a in [art.get("tiles", aid + "_face")] + [art.get("tiles", f"{aid}_face_v{n}") for n in range(1, 8)] if a]
            faces[aid] = fs
        return faces[aid]

    img = Image(W * TS, H * TS, fill=(0, 0, 0, 255))
    decor: list[tuple[int, int, Image]] = []          # (base_y, x, sprite, px, py)
    for y in range(H):
        row = rows[y]
        for x in range(W):
            raw = tile_at(x, y)
            if raw.get("decor"):
                sid = raw["decor"][cell_hash(x, y) % len(raw["decor"])]
                spr = art.get("objects", sid)
                if spr:
                    decor.append(((y + 1) * TS - 1, x, spr, x * TS + TS // 2 - spr.w // 2, (y + 1) * TS - spr.h))
            t = look_at(raw, x, y)
            arts = tile_art(t)
            if t.get("autoface") and y + 1 < H and face_art(t):
                below = tile_at(x, y + 1)
                if not below.get("autoface"):
                    arts = face_art(t)
            if t.get("vertical_art"):
                sym = row[x] if x < len(row) else " "
                horiz = (x > 0 and row[x - 1] == sym) or (x + 1 < W and x + 1 < len(row) and row[x + 1] == sym)
                vert = (y > 0 and x < len(rows[y - 1]) and rows[y - 1][x] == sym) or (y + 1 < H and x < len(rows[y + 1]) and rows[y + 1][x] == sym)
                v = art.get("tiles", (t.get("art") or t["id"]) + "_vert")
                if vert and not horiz and v:
                    arts = [v]
            if arts:
                a = arts[0] if len(arts) == 1 else arts[cell_hash(x, y) % len(arts)]
                img.blit(a, x * TS, y * TS)
            else:
                img.fill_rect(x * TS, y * TS, TS, TS, _hex(t.get("color")))
            if raw.get("floor_anim") == "portal_anim":
                sheet = art.get("effects", "portal_anim")
                if sheet:
                    fr = sheet.crop(0, 0, sheet.h, sheet.h)
                    img.blit(fr, x * TS + TS // 2 - fr.w // 2, y * TS + TS // 2 - fr.h // 2)
    for d in m.get("decor", []):
        spr = art.get("objects", str(d.get("sprite", "")))
        if not spr:
            continue
        w, h = int(d.get("w", 1)), int(d.get("h", 1))
        bx = (int(d.get("x", 0)) + w * 0.5) * TS
        by = (int(d.get("y", 0)) + h) * TS
        decor.append((int(by), int(d.get("x", 0)), spr, int(bx - spr.w // 2), int(by - spr.h)))
    for o in m.get("objects", []):
        spr = art.get("objects", str(o.get("type", "")))
        if spr:
            x, y = o["pos"]
            decor.append(((y + 1) * TS - 1, x, spr, x * TS + TS // 2 - spr.w // 2, (y + 1) * TS - spr.h))
    for n in m.get("npcs", []):
        nd = (npc_defs or {}).get(n["def"], {})
        sheet = art.get("npcs", nd.get("sprite", n["def"]))
        if sheet:
            spr = sheet.crop(0, 0, sheet.h, sheet.h)
            x, y = n["pos"]
            decor.append(((y + 1) * TS - 1, x, spr, x * TS + TS // 2 - spr.w // 2, (y + 1) * TS - spr.h))
    for r in m.get("roofs", []):
        rx, ry, rw, rh = int(r.get("x", 0)), int(r.get("y", 0)), int(r.get("w", 1)), int(r.get("h", 1))
        lift, style = int(r.get("lift", 1)), str(r.get("style", "red"))
        nrows = rh + lift
        roof = Image(rw * TS, nrows * TS)
        for yy in range(nrows):
            part = "_ridge" if yy == 0 else ("_eave" if yy == nrows - 1 else "")
            tex = art.get("tiles", f"roof_{style}{part}")
            for xx in range(rw):
                if tex:
                    roof.blit(tex, xx * TS, yy * TS)
                else:
                    roof.fill_rect(xx * TS, yy * TS, TS, TS, (138, 58, 46, 255))
        roof.fill_rect(0, 0, 3, roof.h, (0, 0, 0, 56))
        roof.fill_rect(roof.w - 3, 0, 3, roof.h, (0, 0, 0, 77))
        base = (ry + rh + 1) * TS
        decor.append((base, rx, roof, rx * TS, (ry - lift) * TS))
    decor.sort(key=lambda d: (d[0], d[1]))
    for _, _, spr, px, py in decor:
        img.blit(spr, px, py)
    return img
