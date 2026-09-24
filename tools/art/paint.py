"""Tiny painter used to author sprite grids with shapes (the output is the usual
art_src/*.sprite.json text grid, so everything stays hand-editable)."""
import json

class Canvas:
    def __init__(self, size=16):
        self.n = size
        self.g = [['.'] * size for _ in range(size)]
    def put(self, x, y, ch):
        if 0 <= x < self.n and 0 <= y < self.n:
            self.g[y][x] = ch
    def pts(self, ch, *pts):
        for (x, y) in pts:
            self.put(x, y, ch)
    def rect(self, x, y, w, h, ch):
        for yy in range(y, y + h):
            for xx in range(x, x + w):
                self.put(xx, yy, ch)
    def hline(self, x0, x1, y, ch):
        for x in range(x0, x1 + 1):
            self.put(x, y, ch)
    def vline(self, x, y0, y1, ch):
        for y in range(y0, y1 + 1):
            self.put(x, y, ch)
    def copy(self):
        c = Canvas(self.n)
        c.g = [r[:] for r in self.g]
        return c
    def rows(self):
        return ["".join(r) for r in self.g]

def save(cat, sid, frames, palette, notes, size=16, outline="auto"):
    rows = [f.rows() for f in frames]
    for f in rows:
        assert len(f) == size
        for r in f:
            assert len(r) == size, r
            for ch in r:
                assert ch == '.' or ch in palette, (sid, ch)
    pal = {".": "transparent", **palette}
    json.dump({"id": sid, "category": cat, "size": size, "outline": outline, "notes": notes,
               "palette": pal, "frames": rows},
              open(f"art_src/{cat}/{sid}.sprite.json", "w", encoding="utf-8"), indent=2)
