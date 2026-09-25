"""Tiny pure-Python image toolkit for the wiki generator (no Pillow, no network).

Only what the wiki needs: read 8-bit RGB/RGBA PNGs (the game's art), compose RGBA
canvases with alpha, write PNGs and animated GIFs. Pixel art stays pixel-true:
scaling is nearest-neighbour only.
"""
from __future__ import annotations

import struct
import zlib

PNG_SIG = b"\x89PNG\r\n\x1a\n"


class Image:
    """RGBA image stored as one bytearray (row-major, 4 bytes per pixel)."""

    __slots__ = ("w", "h", "px")

    def __init__(self, w: int, h: int, px: bytearray | None = None, fill=(0, 0, 0, 0)):
        self.w, self.h = w, h
        self.px = px if px is not None else bytearray(bytes(fill) * (w * h))

    def get(self, x: int, y: int):
        i = (y * self.w + x) * 4
        return tuple(self.px[i:i + 4])

    def crop(self, x: int, y: int, w: int, h: int) -> "Image":
        out = Image(w, h)
        for r in range(h):
            sy = y + r
            if sy < 0 or sy >= self.h:
                continue
            x0, x1 = max(x, 0), min(x + w, self.w)
            if x1 <= x0:
                continue
            s = (sy * self.w + x0) * 4
            d = (r * w + (x0 - x)) * 4
            out.px[d:d + (x1 - x0) * 4] = self.px[s:s + (x1 - x0) * 4]
        return out

    def scaled(self, k: int) -> "Image":
        """Nearest-neighbour upscale by an integer factor."""
        out = bytearray()
        for y in range(self.h):
            row = self.px[y * self.w * 4:(y + 1) * self.w * 4]
            big = bytearray()
            for x in range(self.w):
                big += row[x * 4:x * 4 + 4] * k
            out += bytes(big) * k
        return Image(self.w * k, self.h * k, out)

    def blit(self, src: "Image", dx: int, dy: int) -> None:
        """Alpha-composite `src` over this image at (dx, dy)."""
        sw, dw = src.w, self.w
        for sy in range(src.h):
            ty = dy + sy
            if ty < 0 or ty >= self.h:
                continue
            x0 = max(0, -dx)
            x1 = min(sw, dw - dx)
            if x1 <= x0:
                continue
            srow = src.px[(sy * sw + x0) * 4:(sy * sw + x1) * 4]
            alphas = srow[3::4]
            base = (ty * dw + dx + x0) * 4
            if alphas.count(255) == len(alphas):           # fully opaque run: plain copy
                self.px[base:base + len(srow)] = srow
                continue
            for i in range(x1 - x0):
                a = srow[i * 4 + 3]
                if a == 0:
                    continue
                d = base + i * 4
                if a == 255:
                    self.px[d:d + 4] = srow[i * 4:i * 4 + 4]
                    continue
                da = self.px[d + 3]
                oa = a + da * (255 - a) // 255
                for c in range(3):
                    sc, dc = srow[i * 4 + c], self.px[d + c]
                    self.px[d + c] = (sc * a + dc * da * (255 - a) // 255) // max(oa, 1)
                self.px[d + 3] = oa

    def fill_rect(self, x: int, y: int, w: int, h: int, rgba) -> None:
        tile = Image(w, h, fill=rgba)
        self.blit(tile, x, y)


# ---- PNG ---------------------------------------------------------------------------

def _paeth(a: int, b: int, c: int) -> int:
    p = a + b - c
    pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
    if pa <= pb and pa <= pc:
        return a
    return b if pb <= pc else c


def read_png(path: str) -> Image:
    data = open(path, "rb").read()
    if data[:8] != PNG_SIG:
        raise ValueError(f"{path}: not a PNG")
    pos, idat = 8, bytearray()
    w = h = depth = ctype = 0
    palette, trns = b"", b""
    while pos < len(data):
        (ln,) = struct.unpack(">I", data[pos:pos + 4])
        kind = data[pos + 4:pos + 8]
        body = data[pos + 8:pos + 8 + ln]
        pos += 12 + ln
        if kind == b"IHDR":
            w, h, depth, ctype, _, _, inter = struct.unpack(">IIBBBBB", body)
            if depth != 8 or inter != 0 or ctype not in (2, 3, 6, 0, 4):
                raise ValueError(f"{path}: unsupported PNG (depth {depth}, type {ctype}, interlace {inter})")
        elif kind == b"PLTE":
            palette = body
        elif kind == b"tRNS":
            trns = body
        elif kind == b"IDAT":
            idat += body
        elif kind == b"IEND":
            break
    raw = zlib.decompress(bytes(idat))
    bpp = {0: 1, 2: 3, 3: 1, 4: 2, 6: 4}[ctype]
    stride = w * bpp
    rows, prev, i = [], bytearray(stride), 0
    for _ in range(h):
        f = raw[i]
        line = bytearray(raw[i + 1:i + 1 + stride])
        i += 1 + stride
        if f == 1:
            for x in range(bpp, stride):
                line[x] = (line[x] + line[x - bpp]) & 255
        elif f == 2:
            for x in range(stride):
                line[x] = (line[x] + prev[x]) & 255
        elif f == 3:
            for x in range(stride):
                left = line[x - bpp] if x >= bpp else 0
                line[x] = (line[x] + ((left + prev[x]) >> 1)) & 255
        elif f == 4:
            for x in range(stride):
                left = line[x - bpp] if x >= bpp else 0
                ul = prev[x - bpp] if x >= bpp else 0
                line[x] = (line[x] + _paeth(left, prev[x], ul)) & 255
        rows.append(line)
        prev = line
    px = bytearray()
    for line in rows:
        if ctype == 6:
            px += line
        elif ctype == 2:
            for x in range(w):
                px += line[x * 3:x * 3 + 3] + b"\xff"
        elif ctype == 0:
            for v in line:
                px += bytes((v, v, v, 255))
        elif ctype == 4:
            for x in range(w):
                v, a = line[x * 2], line[x * 2 + 1]
                px += bytes((v, v, v, a))
        else:  # palette
            for v in line:
                a = trns[v] if v < len(trns) else 255
                px += palette[v * 3:v * 3 + 3] + bytes((a,))
    return Image(w, h, px)


def _chunk(kind: bytes, body: bytes) -> bytes:
    return struct.pack(">I", len(body)) + kind + body + struct.pack(">I", zlib.crc32(kind + body) & 0xFFFFFFFF)


def png_bytes(img: Image) -> bytes:
    stride = img.w * 4
    raw = bytearray()
    for y in range(img.h):
        raw += b"\x00" + img.px[y * stride:(y + 1) * stride]
    return (PNG_SIG + _chunk(b"IHDR", struct.pack(">IIBBBBB", img.w, img.h, 8, 6, 0, 0, 0))
            + _chunk(b"IDAT", zlib.compress(bytes(raw), 9)) + _chunk(b"IEND", b""))


def write_png(img: Image, path: str) -> None:
    with open(path, "wb") as f:
        f.write(png_bytes(img))


# ---- GIF ---------------------------------------------------------------------------

def _lzw(indices: bytes, min_size: int) -> bytes:
    clear, eoi = 1 << min_size, (1 << min_size) + 1
    out, bitbuf, nbits = bytearray(), 0, 0
    size = min_size + 1

    def emit(code: int) -> None:
        nonlocal bitbuf, nbits
        bitbuf |= code << nbits
        nbits += size
        while nbits >= 8:
            out.append(bitbuf & 255)
            bitbuf >>= 8
            nbits -= 8

    table = {bytes((i,)): i for i in range(clear)}
    nxt = eoi + 1
    emit(clear)
    w = b""
    for b in indices:
        wc = w + bytes((b,))
        if wc in table:
            w = wc
            continue
        emit(table[w])
        if nxt < 4096:
            table[wc] = nxt
            nxt += 1
            if nxt > (1 << size) and size < 12:
                size += 1
        else:
            emit(clear)
            table = {bytes((i,)): i for i in range(clear)}
            nxt, size = eoi + 1, min_size + 1
        w = bytes((b,))
    if w:
        emit(table[w])
    emit(eoi)
    if nbits:
        out.append(bitbuf & 255)
    blocks = bytearray()
    for i in range(0, len(out), 255):
        part = out[i:i + 255]
        blocks += bytes((len(part),)) + part
    return bytes(blocks) + b"\x00"


def gif_bytes(frames: list[Image], delays_ms: list[int]) -> bytes:
    """Animated, looping GIF. Pixels with alpha < 128 become transparent."""
    w, h = frames[0].w, frames[0].h
    colours: dict[tuple, int] = {}
    for fr in frames:
        for i in range(0, len(fr.px), 4):
            if fr.px[i + 3] >= 128:
                c = (fr.px[i], fr.px[i + 1], fr.px[i + 2])
                if c not in colours and len(colours) < 255:
                    colours[c] = len(colours) + 1
    bits = max(2, (len(colours)).bit_length())
    ncol = 1 << bits
    pal = bytearray(b"\x00\x00\x00")
    for c in sorted(colours, key=colours.get):
        pal += bytes(c)
    pal += b"\x00" * (ncol * 3 - len(pal))

    def nearest(c):
        return min(colours, key=lambda k: sum((a - b) ** 2 for a, b in zip(k, c)))

    out = bytearray(b"GIF89a" + struct.pack("<HHBBB", w, h, 0x80 | (bits - 1), 0, 0) + pal)
    out += b"\x21\xff\x0bNETSCAPE2.0\x03\x01\x00\x00\x00"
    for fr, dl in zip(frames, delays_ms):
        idx = bytearray()
        for i in range(0, len(fr.px), 4):
            if fr.px[i + 3] < 128:
                idx.append(0)
            else:
                c = (fr.px[i], fr.px[i + 1], fr.px[i + 2])
                idx.append(colours.get(c) or colours[nearest(c)])
        out += b"\x21\xf9\x04" + bytes((0x09,)) + struct.pack("<H", max(2, round(dl / 10))) + b"\x00\x00"
        out += b"\x2c" + struct.pack("<HHHHB", 0, 0, w, h, 0)
        out += bytes((bits,)) + _lzw(bytes(idx), bits)
    out += b"\x3b"
    return bytes(out)


def write_gif(frames: list[Image], delays_ms: list[int], path: str) -> None:
    with open(path, "wb") as f:
        f.write(gif_bytes(frames, delays_ms))
