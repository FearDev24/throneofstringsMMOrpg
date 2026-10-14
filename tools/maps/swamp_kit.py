"""Map-building kit for the Corrupted Swamp region (Update 3.0, D-089).

Organic shapes for the map scripts in tools/maps/: a character grid, noisy blobs (ponds,
clearings, cave chambers), thick noisy paths (trails, tunnels), noisy borders, decor scatter
that keeps routes clear, and a connectivity check (8-way, no corner cutting, objects block)
that every map script runs before it writes its JSON.
"""
import json
import math
import os

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
MAPS = os.path.join(ROOT, "resources", "maps")
TILES = {t["symbol"]: t for t in json.load(open(os.path.join(ROOT, "resources", "data", "tiles.json"), encoding="utf-8"))["tiles"]}


def h01(x, y, s=0):
    v = (x * 374761393 + y * 668265263 + s * 2246822519) & 0xFFFFFFFF
    v = ((v ^ (v >> 13)) * 1274126177) & 0xFFFFFFFF
    return ((v ^ (v >> 16)) & 0xFFFF) / 65536.0


def noise(x, y, s, cell=4.0):
    """Smooth value noise in [0, 1]."""
    fx, fy = x / cell, y / cell
    i0, j0 = int(math.floor(fx)), int(math.floor(fy))
    tx, ty = fx - i0, fy - j0
    sx, sy = tx * tx * (3 - 2 * tx), ty * ty * (3 - 2 * ty)
    a, b = h01(i0, j0, s), h01(i0 + 1, j0, s)
    c, d = h01(i0, j0 + 1, s), h01(i0 + 1, j0 + 1, s)
    return (a + (b - a) * sx) * (1 - sy) + (c + (d - c) * sx) * sy


class Grid:
    def __init__(self, w, h, fill, seed=1):
        self.w, self.h, self.seed = w, h, seed
        self.g = [[fill] * w for _ in range(h)]
        self.keep = set()                     # tiles decor and walls must never cover (routes, doors)

    def inside(self, x, y):
        return 0 <= x < self.w and 0 <= y < self.h

    def at(self, x, y):
        return self.g[y][x] if self.inside(x, y) else None

    def put(self, x, y, ch, force=False):
        if self.inside(x, y) and (force or (x, y) not in self.keep):
            self.g[y][x] = ch

    def rect(self, x0, y0, x1, y1, ch, force=False):
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                self.put(x, y, ch, force)

    def blob(self, cx, cy, rx, ry, ch, rough=0.25, seed=0, only=None, force=False):
        """A noisy ellipse; `only` limits it to tiles that currently hold one of those chars."""
        s = self.seed * 131 + seed
        for y in range(int(cy - ry - 3), int(cy + ry + 4)):
            for x in range(int(cx - rx - 3), int(cx + rx + 4)):
                if not self.inside(x, y):
                    continue
                d = math.hypot((x + 0.5 - cx) / max(0.5, rx), (y + 0.5 - cy) / max(0.5, ry))
                if d <= 1.0 + (noise(x, y, s, 3.0) - 0.5) * 2 * rough:
                    if only is None or self.g[y][x] in only:
                        self.put(x, y, ch, force)

    def ring(self, cx, cy, rx, ry, width, ch, rough=0.15, seed=0, only=None):
        """The band of a noisy ellipse (a pond's shallow shore, a moat)."""
        s = self.seed * 137 + seed
        for y in range(int(cy - ry - width - 3), int(cy + ry + width + 4)):
            for x in range(int(cx - rx - width - 3), int(cx + rx + width + 4)):
                if not self.inside(x, y):
                    continue
                d = math.hypot((x + 0.5 - cx) / max(0.5, rx), (y + 0.5 - cy) / max(0.5, ry))
                inner = 1.0 + (noise(x, y, s, 3.0) - 0.5) * 2 * rough
                outer = inner + width / max(rx, ry)
                if inner < d <= outer and (only is None or self.g[y][x] in only):
                    self.put(x, y, ch)

    def path(self, pts, width, ch, wobble=0.0, seed=0, keep=True, only=None, force=False):
        """A thick polyline (trail, tunnel). keep=True protects it from later decor."""
        s = self.seed * 139 + seed
        for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
            n = max(abs(x1 - x0), abs(y1 - y0)) * 2 + 1
            for i in range(n + 1):
                t = i / n
                x = x0 + (x1 - x0) * t
                y = y0 + (y1 - y0) * t
                w = width + (noise(x, y, s, 5.0) - 0.5) * 2 * wobble
                r = max(0.5, w / 2.0)
                for yy in range(int(y - r - 1), int(y + r + 2)):
                    for xx in range(int(x - r - 1), int(x + r + 2)):
                        if self.inside(xx, yy) and math.hypot(xx - x, yy - y) <= r:
                            if only is None or self.g[yy][xx] in only:
                                self.put(xx, yy, ch, force)
                            if keep:
                                self.keep.add((xx, yy))

    def border(self, ch, depth, rough=2.0, seed=0, sides="nsew", gaps=()):
        """Fills the map edges `depth` (+- rough) tiles deep, leaving `gaps` [(x0,y0,x1,y1)] open."""
        s = self.seed * 149 + seed
        for y in range(self.h):
            for x in range(self.w):
                if any(gx0 <= x <= gx1 and gy0 <= y <= gy1 for (gx0, gy0, gx1, gy1) in gaps):
                    continue
                d = depth + (noise(x, y, s, 4.0) - 0.5) * 2 * rough
                edge = min(x if "w" in sides else 999, (self.w - 1 - x) if "e" in sides else 999,
                           y if "n" in sides else 999, (self.h - 1 - y) if "s" in sides else 999)
                if edge < d:
                    self.put(x, y, ch)

    def scatter(self, ch, density, region=None, on=None, seed=0, near=None, near_d=2, spacing=1):
        """Decor on `on` tiles, `density` per tile, never on kept tiles; `near` = only within
        `near_d` of a tile of those chars (reeds along water, stalagmites against walls)."""
        s = self.seed * 151 + seed
        x0, y0, x1, y1 = [int(v) for v in (region or (0, 0, self.w - 1, self.h - 1))]
        placed = []
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                if not self.inside(x, y) or (x, y) in self.keep:
                    continue
                if on is not None and self.g[y][x] not in on:
                    continue
                if h01(x, y, s) >= density:
                    continue
                if near is not None and not any(self.at(x + dx, y + dy) in near
                                                for dx in range(-near_d, near_d + 1) for dy in range(-near_d, near_d + 1)):
                    continue
                if spacing > 1 and any(abs(px - x) < spacing and abs(py - y) < spacing for px, py in placed):
                    continue
                self.g[y][x] = ch
                placed.append((x, y))
        return placed

    def rows(self):
        return ["".join(r) for r in self.g]


def walkable_fn(rows, objects=()):
    blocked = {tuple(o["pos"]) for o in objects}

    def ok(x, y):
        if not (0 <= y < len(rows) and 0 <= x < len(rows[0])):
            return False
        t = TILES.get(rows[y][x])
        return bool(t and t["walkable"]) and (x, y) not in blocked
    return ok


def reachable(rows, start, objects=()):
    """All tiles a player can walk to from `start` (8-way, no squeezing between corners)."""
    ok = walkable_fn(rows, objects)
    seen = {tuple(start)}
    q = [tuple(start)]
    while q:
        x, y = q.pop()
        for dx in (-1, 0, 1):
            for dy in (-1, 0, 1):
                if dx == 0 and dy == 0:
                    continue
                n = (x + dx, y + dy)
                if n in seen or not ok(*n):
                    continue
                if dx and dy and not (ok(x + dx, y) and ok(x, y + dy)):
                    continue
                seen.add(n)
                q.append(n)
    return seen


def check(mid, rows, start, must, objects=(), spawns=()):
    """Every point of `must` (name -> (x, y)) is walkable and reachable from `start`; for an
    object, a tile next to it is. A spawn whose centre fell on decor is moved to the nearest
    reachable tile first (its centre must be walkable, tests/unit/test_data.gd). Raises with the
    list of what fails."""
    reach = reachable(rows, start, objects)
    for s in spawns:
        c = tuple(s["center"])
        if c in reach:
            continue
        best = None
        for r in range(1, 8):
            ring = [(c[0] + dx, c[1] + dy) for dx in range(-r, r + 1) for dy in range(-r, r + 1) if max(abs(dx), abs(dy)) == r]
            cand = [p for p in ring if p in reach and TILES[rows[p[1]][p[0]]].get("pz") is not True]
            if cand:
                best = min(cand, key=lambda p: (abs(p[0] - c[0]) + abs(p[1] - c[1]), p))
                break
        if best:
            s["center"] = [best[0], best[1]]
            must[s["id"]] = best
    bad = []
    for name, (x, y) in must.items():
        if (x, y) in reach:
            continue
        if any((x + dx, y + dy) in reach for dx in (-1, 0, 1) for dy in (-1, 0, 1)):
            continue
        bad.append("%s %s" % (name, (x, y)))
    if bad:
        raise SystemExit("%s: unreachable: %s" % (mid, ", ".join(bad)))
    return reach


def write(mid, data):
    path = os.path.join(MAPS, mid + ".json")
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        json.dump(data, f, indent=2, ensure_ascii=False)
        f.write("\n")


def sp(prefix, sid, mon, x, y, r, n, resp, **extra):
    d = {"id": "%s_%s" % (prefix, sid), "monster": mon, "center": [x, y], "radius": r, "count": n, "respawn_seconds": resp}
    d.update(extra)
    return d


def sign(x, y, sprite, title, text, **kw):
    d = {"type": "sign", "pos": [x, y], "sprite": sprite, "name": title, "title": title, "text": text}
    d.update(kw)
    return d
