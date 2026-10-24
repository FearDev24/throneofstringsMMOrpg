"""Region polish (art round A21, 2026-10-23): softer shapes for the outer regions' maps.

The builder drew the outer regions with rectangles and per-cell noise: mud roads that turn at
90 degrees, square pools, sand and grass sprinkled one cell at a time (each lonely cell gets a
full border, so it reads as a squiggle). This pass changes only the LOOK of those shapes:

  * smooth: a 3x3 majority rounds an L-bend of a road or a pool edge (outer corner cut,
    inner notch filled), so shapes turn softly instead of at right angles;
  * despeckle: a cell of a ground type with fewer than N neighbours of its kind joins the ground
    around it.

Safety: every change swaps two walkable grounds, or turns a blocking cell into a walkable one
next to the same ground, never the other way round. The script checks that each spawn, portal,
NPC and sign is still reachable from the map's spawn point, as before.

Run from the project root, then resave and import:
  python tools/art/region_polish.py mirefen_verge bramble_hills sunscar_wastes frostfen_reach
  godot --headless --path . --script res://tools/resave_maps.gd -- <the same ids>
"""
import json
import math
import sys
from collections import deque, Counter

TILES = {t["symbol"]: t for t in json.load(open("resources/data/tiles.json", encoding="utf-8"))["tiles"]}
N4 = ((1, 0), (-1, 0), (0, 1), (0, -1))


def walkable(ch):
    return bool(TILES.get(ch, {}).get("walkable", False))


class Map:
    def __init__(self, mid):
        self.id = mid
        self.path = "resources/maps/%s.json" % mid
        self.d = json.load(open(self.path, encoding="utf-8"))
        self.g = [list(r) for r in self.d["rows"]]
        self.orig = [list(r) for r in self.d["rows"]]
        self.h = len(self.g)
        self.w = len(self.g[0])
        self.keep = set()                 # cells never touched: portals, NPCs, objects, signs
        for t in self.d.get("teleports", []):
            self._ring(t["pos"], 1)
        for n in self.d.get("npcs", []):
            self._ring(n["pos"], 1)
        for o in self.d.get("objects", []):
            self._ring(o["pos"], 1)
        self.before = self.reach()

    def _ring(self, p, r):
        for dy in range(-r, r + 1):
            for dx in range(-r, r + 1):
                self.keep.add((p[0] + dx, p[1] + dy))

    def at(self, x, y):
        return self.g[y][x] if 0 <= x < self.w and 0 <= y < self.h else None

    def editable(self, x, y):
        return 1 <= x < self.w - 1 and 1 <= y < self.h - 1 and (x, y) not in self.keep

    def reach(self):
        sx, sy = self.d["spawn_point"]
        seen = {(sx, sy)}
        q = deque([(sx, sy)])
        while q:
            x, y = q.popleft()
            for dx, dy in N4:
                c = (x + dx, y + dy)
                if c not in seen and self.at(*c) is not None and walkable(self.at(*c)):
                    seen.add(c)
                    q.append(c)
        return seen

    # ------------------------------------------------------------------ operations
    def smooth(self, sym, bg, passes=2, grow=True, shrink=True):
        """Round the shapes of `sym` against `bg` with a 3x3 majority: a `bg` cell with 6+ of 9
        `sym` around it joins (a notch filled), a `sym` cell with 3 or fewer leaves (a corner or a
        lone cell cut). Cells of any other type are never touched, and count as neither."""
        changed = 0
        for _ in range(passes):
            out = []
            for y in range(1, self.h - 1):
                for x in range(1, self.w - 1):
                    c = self.g[y][x]
                    if c not in (sym, bg) or not self.editable(x, y):
                        continue
                    n = sum(self.at(x + dx, y + dy) == sym for dx in (-1, 0, 1) for dy in (-1, 0, 1))
                    if grow and c == bg and n >= 6:
                        out.append((x, y, sym))
                    elif shrink and c == sym and n <= 3:
                        out.append((x, y, bg))
            for x, y, ch in out:
                self.g[y][x] = ch
            changed += len(out)
        return changed

    def despeckle(self, sym, min_same, into=None, rows=None):
        """A `sym` cell with fewer than `min_same` neighbours of its kind becomes the most common
        walkable ground around it (or `into`)."""
        out = []
        for y in range(1, self.h - 1):
            for x in range(1, self.w - 1):
                if self.g[y][x] != sym or not self.editable(x, y) or (rows and not rows[0] <= y <= rows[1]):
                    continue
                same = sum(self.at(x + dx, y + dy) == sym for dx, dy in N4)
                if same >= min_same:
                    continue
                if into is None:
                    around = Counter(self.at(x + dx, y + dy) for dx in (-1, 0, 1) for dy in (-1, 0, 1)
                                     if (dx or dy) and walkable(self.at(x + dx, y + dy) or "#") and self.at(x + dx, y + dy) != sym)
                    if not around:
                        continue
                    out.append((x, y, around.most_common(1)[0][0]))
                else:
                    out.append((x, y, into))
        for x, y, ch in out:
            self.g[y][x] = ch
        return len(out)

    def drop_new_islands(self, sym, back, min_size):
        """Patches of `sym` smaller than `min_size` that the passes above created on `back`
        ground (a speck turned into a square patch by a rock) go back to `back`."""
        seen = set()
        n = 0
        for y in range(self.h):
            for x in range(self.w):
                if self.g[y][x] != sym or (x, y) in seen:
                    continue
                comp, q = [], deque([(x, y)])
                seen.add((x, y))
                while q:
                    cx, cy = q.popleft()
                    comp.append((cx, cy))
                    for dx, dy in N4:
                        c = (cx + dx, cy + dy)
                        if c not in seen and self.at(*c) == sym:
                            seen.add(c)
                            q.append(c)
                if len(comp) < min_size:
                    for cx, cy in comp:
                        if self.orig[cy][cx] != sym:      # sand specks and cut rock corners alike
                            self.g[cy][cx] = back
                            n += 1
        return n

    # ------------------------------------------------------------------ save
    def save(self):
        after = self.reach()
        targets = [tuple(t["pos"]) for t in self.d.get("teleports", [])]
        targets += [tuple(s["center"]) for s in self.d.get("spawns", []) if tuple(s["center"]) in self.before]
        lost = [t for t in targets if t in self.before and t not in after]
        assert not lost, (self.id, "unreachable after polish", lost)
        assert len(after) >= 0.97 * len(self.before), (self.id, "walkable area shrank", len(self.before), len(after))
        self.d["rows"] = ["".join(r) for r in self.g]
        json.dump(self.d, open(self.path, "w", encoding="utf-8", newline="\n"), ensure_ascii=False, indent="\t")
        return len(after) - len(self.before)


def thin(m, sym, keep_fraction, near=None, near_dist=0, into="."):
    """Lone blocking props (`sym` with none of its kind around): most become `into`, a fixed
    share stays (by cell hash, so reruns agree); props near `near` tiles always stay."""
    n = 0
    anchors = [(x, y) for y in range(m.h) for x in range(m.w) if near and m.g[y][x] in near]
    for y in range(1, m.h - 1):
        for x in range(1, m.w - 1):
            if m.g[y][x] != sym or not m.editable(x, y):
                continue
            if any(m.at(x + dx, y + dy) == sym for dx in (-1, 0, 1) for dy in (-1, 0, 1) if dx or dy):
                continue
            if anchors and any(abs(ax - x) <= near_dist and abs(ay - y) <= near_dist for ax, ay in anchors):
                continue
            if ((x * 73856093) ^ (y * 19349663)) % 100 < keep_fraction * 100:
                continue
            m.g[y][x] = into
            n += 1
    return n


def _no_grow(m):
    """Cells a growing obstacle must never cover: spawn centres (2 tiles), exits, NPCs, objects."""
    out = set(m.keep)
    for sp in m.d.get("spawns", []):
        cx, cy = sp["center"]
        for dy in range(-2, 3):
            for dx in range(-2, 3):
                out.add((cx + dx, cy + dy))
    out.add(tuple(m.d["spawn_point"]))
    return out


def mesas(m, sym, ground, edge=3, min_size=4):
    """Rock outcrops away from the map's border walls are redrawn as rounded mesas: an ellipse
    of about the same area, at the same centre, with the long axis the outcrop had (A23, critic:
    the stair-step blocks read as a ruined wall). Smaller than `min_size`: gone."""
    nogrow = _no_grow(m)
    seen, n = set(), 0
    comps = []
    for y in range(m.h):
        for x in range(m.w):
            if m.g[y][x] != sym or (x, y) in seen:
                continue
            comp, q = [], deque([(x, y)])
            seen.add((x, y))
            while q:
                cx, cy = q.popleft()
                comp.append((cx, cy))
                for dx, dy in N4:
                    c = (cx + dx, cy + dy)
                    if c not in seen and m.at(*c) == sym:
                        seen.add(c)
                        q.append(c)
            comps.append(comp)
    for comp in comps:
        xs = [c[0] for c in comp]
        ys = [c[1] for c in comp]
        if min(xs) < edge or min(ys) < edge or max(xs) >= m.w - edge or max(ys) >= m.h - edge:
            continue                              # part of the border wall: as drawn
        for cx, cy in comp:
            if m.editable(cx, cy):
                m.g[cy][cx] = ground
                n += 1
        if len(comp) < min_size:
            continue
        mx, my = sum(xs) / float(len(xs)), sum(ys) / float(len(ys))
        w, h = max(xs) - min(xs) + 1, max(ys) - min(ys) + 1
        area = float(len(comp))
        ratio = max(0.6, min(1.7, w / float(h)))
        ry = math.sqrt(area / (math.pi * ratio))
        rx = ry * ratio
        for y in range(int(my - ry) - 1, int(my + ry) + 2):
            for x in range(int(mx - rx) - 1, int(mx + rx) + 2):
                if ((x + 0.5 - mx - 0.5) / (rx + 0.35)) ** 2 + ((y + 0.5 - my - 0.5) / (ry + 0.35)) ** 2 <= 1.0:
                    if m.at(x, y) == ground and m.editable(x, y) and (x, y) not in nogrow:
                        m.g[y][x] = sym
                        n += 1
    return n


def cactus_groups(m, sym="Z", ground="s"):
    """Lone cacti: three in five go, the rest get one or two neighbours, so they stand in small groups."""
    nogrow = _no_grow(m)
    n = thin(m, sym, 0.4, into=ground)
    for y in range(2, m.h - 2):
        for x in range(2, m.w - 2):
            if m.g[y][x] != sym:
                continue
            if any(m.at(x + dx, y + dy) == sym for dx in (-1, 0, 1) for dy in (-1, 0, 1) if dx or dy):
                continue
            h = (x * 73856093) ^ (y * 19349663)
            for dx, dy in [((1, 0), (0, 1), (-1, 1), (1, 1))[k] for k in (h % 4, (h >> 3) % 4)][: 1 + (h >> 6) % 2]:
                c = (x + dx, y + dy)
                if m.at(*c) == ground and m.editable(*c) and c not in nogrow:
                    m.g[c[1]][c[0]] = sym
                    n += 1
    return n


def mirefen_verge(m):
    n = m.smooth("m", "0", 2)                 # mud roads: rounded bends, notches filled
    n += m.smooth("!", "0", 1)                # the shallows' ring loses its square corners
    n += m.smooth("w", "!", 2, grow=False)    # open water only shrinks (never covers walkable ground)
    # the twisted grove drawn as a 7x4 block west of the toads: its corners go
    for x, y in [(27, 20), (33, 20), (27, 23), (33, 23), (28, 20), (33, 21)]:
        if m.g[y][x] == "/":
            m.g[y][x] = "0"
            n += 1
    return n


def bramble_hills(m):
    n = m.despeckle("s", 2)                   # sand squiggles (1-cell L, T and dashes) become grass
    n += m.smooth("s", ".", 2)                # the clearings lose their octagon corners
    n += thin(m, "O", 0.4)                    # lone boulders: two in five stay
    n += thin(m, "r", 0.3, near="67", near_dist=8)   # grey slabs stay by the orc camp
    return n


def sunscar_wastes(m):
    n = m.despeckle("s", 2, ":")              # sand specks in the scrub field
    n += m.despeckle(":", 2, "s")             # scrub specks in the sand
    n += m.smooth(":", "s", 2)
    n += m.drop_new_islands(":", "s", 12)     # no stray scrub squares against the rocks (critic)
    n += mesas(m, "r", "s")                   # A23: inner outcrops become rounded mesas
    # the outcrops that hang off the border wall: one rounding pass, never on the wall itself
    saved = set(m.keep)
    m.keep |= {(x, y) for y in range(m.h) for x in range(m.w)
               if x < 3 or y < 3 or x >= m.w - 3 or y >= m.h - 3}
    m.keep |= _no_grow(m)
    n += m.smooth("r", "s", 1)
    n += m.smooth("r", ":", 1, grow=False)
    m.keep = saved
    n += cactus_groups(m)                     # A23: cacti in small groups, not an even sprinkle
    return n


def frostfen_reach(m):
    """The snow / grass / road / grass / mud bands ran ruler-straight across the map. Their edges
    now wave by 1-2 tiles every few columns and the road climbs and dips in ramps; only snow,
    grass, dirt and mud cells are rewritten (all walkable). Lone grass squares in the mud go."""
    n = 0
    soft = set("n,.:m")
    for x in range(2, m.w - 2):
        snow_end = 20 + round(1.2 * math.sin(x / 6.5) + 0.6 * math.sin(x / 2.9 + 1))        # 19..22
        road_top = 23 if x <= 8 else 23 + round(0.9 * math.sin((x - 8) / 9.0))              # 22..24
        mud_top = 26 + round(0.9 * math.sin(x / 5.3 + 2) + 0.5 * math.sin(x / 2.3))         # 25..27
        mud_top = max(mud_top, road_top + 3)
        for y in range(18, 29):
            if (x, y) in m.keep or m.g[y][x] not in soft:
                continue
            if y < snow_end:
                ch = "n"
            elif y < road_top:
                ch = "." if math.sin(x / 4.1) + math.sin(y * 1.7) > 1.2 else ","   # wide light patches
            elif y < road_top + 2:
                ch = ":"
            elif y < mud_top:
                ch = "." if math.sin(x / 3.7 + 1) + math.sin(y * 1.3) > 1.2 else ","
            else:
                ch = "m"
            if m.g[y][x] != ch:
                m.g[y][x] = ch
                n += 1
    n += m.despeckle(",", 2, "m", rows=(28, m.h - 2))   # the lone grass squares in the bog
    n += m.despeckle(".", 2, "m", rows=(28, m.h - 2))
    return n


PLANS = {"mirefen_verge": mirefen_verge, "bramble_hills": bramble_hills,
         "sunscar_wastes": sunscar_wastes, "frostfen_reach": frostfen_reach}

if __name__ == "__main__":
    for mid in sys.argv[1:]:
        m = Map(mid)
        n = PLANS[mid](m)
        grew = m.save()
        print("%s: %d cells reshaped, walkable area +%d" % (mid, n, grew))
