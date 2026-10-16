"""Three original interface proposals for Strings (Tibia reference audit, 2026-10-16):
A Classic, B Modern, C Hybrid, each as full-screen mockups at 1366x768 and 1920x1080 over real
Strings world frames, plus a board of every component (HUD, inventory, action bar, analysers,
minimap, battle list, equipment, settings, outfit and cosmetics).

Everything is drawn from Strings' own pieces: the UI palette of client/scripts/ui/ui_kit.gd, the
game's item, spell, monster and outfit sprites, real map data for the minimaps and world frames
captured from the client (--cinematic). No reference-game asset is used.

    python tools/art/ui_proposals.py <scenes_1366_dir> <scenes_1920_dir> <out_dir>"""
import json
import os
import sys

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
A = os.path.join(ROOT, "assets")


def rgb(c, a=255):
    return (int(c[0] * 255), int(c[1] * 255), int(c[2] * 255), a)


# client/scripts/ui/ui_kit.gd
C_BG = rgb((0.07, 0.06, 0.09), 235)
C_BG_LIGHT = rgb((0.14, 0.12, 0.17), 242)
C_TEXT = rgb((0.93, 0.9, 0.84))
C_MUTED = rgb((0.76, 0.73, 0.67))
C_ACCENT = rgb((0.95, 0.72, 0.3))
C_HP = rgb((0.85, 0.18, 0.18))
C_MP = rgb((0.22, 0.42, 0.95))
C_XP = rgb((0.95, 0.8, 0.25))
C_GOOD = rgb((0.4, 0.9, 0.45))
C_BAD = rgb((1.0, 0.4, 0.35))
C_SLOT = rgb((0.1, 0.09, 0.12))
C_SLOT_DARK = rgb((0.03, 0.02, 0.04))
C_FRAME_OUT = rgb((0.02, 0.015, 0.03), 242)
C_GOLD = rgb((0.66, 0.5, 0.27))
C_GOLD_DK = rgb((0.3, 0.21, 0.12))
C_GLASS = (12, 10, 16, 190)


def font(sz, bold=False):
    for f in (("segoeuib.ttf" if bold else "segoeui.ttf"), "arial.ttf"):
        try:
            return ImageFont.truetype(f, sz)
        except OSError:
            pass
    return ImageFont.load_default()


def sprite(rel, frame=0, size=16):
    p = os.path.join(A, rel)
    if not os.path.exists(p):
        return None
    im = Image.open(p).convert("RGBA")
    w = min(size, im.width)
    return im.crop((frame * w, 0, frame * w + w, min(im.height, size)))


def icon(rel, px):
    s = sprite(rel)
    return s.resize((px, px), Image.NEAREST) if s else None


class Kit:
    """Panels and widgets at a UI scale `k` (1 at 1366x768)."""

    def __init__(self, img, k=1.0):
        self.img = img
        self.d = ImageDraw.Draw(img, "RGBA")
        self.k = k

    def s(self, v):
        return int(round(v * self.k))

    def text(self, xy, t, size=11, col=C_TEXT, bold=False, anchor="la"):
        self.d.text(xy, t, fill=col, font=font(self.s(size), bold), anchor=anchor)

    def frame(self, r, title=None, glass=False, tabs=None):
        x0, y0, x1, y1 = r
        self.d.rectangle(r, fill=C_GLASS if glass else C_BG)
        self.d.rectangle(r, outline=C_FRAME_OUT, width=1)
        self.d.rectangle((x0 + 1, y0 + 1, x1 - 1, y1 - 1), outline=C_GOLD if not glass else (168, 128, 69, 150), width=1)
        if title:
            self.d.rectangle((x0 + 2, y0 + 2, x1 - 2, y0 + self.s(17)), fill=C_BG_LIGHT)
            self.text((x0 + self.s(7), y0 + self.s(3)), title, 10, C_ACCENT, True)
            for i, g in enumerate(("×", "–")):
                cx = x1 - self.s(10) - i * self.s(14)
                self.text((cx, y0 + self.s(2)), g, 10, C_MUTED, anchor="ma")
            return y0 + self.s(20)
        if tabs:
            tx = x0 + self.s(4)
            for i, t in enumerate(tabs):
                w = self.s(8 + 6.2 * len(t))
                self.d.rectangle((tx, y0 + self.s(3), tx + w, y0 + self.s(17)), fill=C_BG_LIGHT if i == 0 else C_SLOT, outline=C_GOLD if i == 0 else C_GOLD_DK)
                self.text((tx + w // 2, y0 + self.s(5)), t, 9, C_ACCENT if i == 0 else C_MUTED, i == 0, "ma")
                tx += w + self.s(3)
            return y0 + self.s(21)
        return y0 + self.s(4)

    def bar(self, r, frac, col, label=None):
        self.d.rectangle(r, fill=C_SLOT_DARK, outline=C_FRAME_OUT)
        x0, y0, x1, y1 = r
        self.d.rectangle((x0 + 1, y0 + 1, x0 + 1 + int((x1 - x0 - 2) * frac), y1 - 1), fill=col)
        self.d.line((x0 + 1, y0 + 1, x0 + 1 + int((x1 - x0 - 2) * frac), y0 + 1), fill=(255, 255, 255, 60))
        if label:
            self.text(((x0 + x1) // 2, y0 + (y1 - y0) // 2), label, 9, C_TEXT, True, "mm")

    def slot(self, x, y, sz, rel=None, count=None, key=None, cd=0.0, rare=None, sel=False):
        self.d.rectangle((x, y, x + sz, y + sz), fill=C_SLOT, outline=C_GOLD_DK if not sel else C_ACCENT, width=1 if not sel else 2)
        self.d.line((x + 1, y + sz - 1, x + sz - 1, y + sz - 1), fill=(77, 66, 61))
        if rare:
            self.d.rectangle((x + 1, y + 1, x + sz - 1, y + sz - 1), outline=rare)
        if rel:
            ic = icon(rel, sz - self.s(6))
            if ic:
                self.img.alpha_composite(ic, (x + self.s(3), y + self.s(3)))
        if cd > 0:
            self.d.rectangle((x + 1, y + 1, x + sz - 1, y + 1 + int((sz - 2) * cd)), fill=(0, 0, 0, 150))
            self.text((x + sz // 2, y + sz // 2), "%d" % max(1, int(cd * 12)), 10, C_TEXT, True, "mm")
        if count:
            self.text((x + sz - self.s(2), y + sz - self.s(1)), str(count), 8, C_TEXT, True, "rd")
        if key:
            self.text((x + self.s(2), y + self.s(1)), key, 7, C_ACCENT, True)


ITEMS = ["items/health_potion.png", "items/mana_potion.png", "items/broadsword.png", "items/hunting_bow.png", "items/arrow.png",
         "items/gold_mark_many.png", "items/crawler_fang.png", "items/bone_shard.png", "items/iron_helmet.png", "items/chain_armor.png",
         "items/garnet_amulet.png", "items/copper_ring.png", "items/blank_rune.png", "items/battle_axe.png", "items/bog_opal_ring.png",
         "items/huntmasters_fang.png", "items/barbed_arrow.png", "items/gold_mark_few.png"]
SPELLS = ["skills/cleave.png", "skills/battle_fury.png", "skills/blessing.png", "skills/arc_beam.png", "skills/circle_of_life.png",
          "skills/arcane_chorus.png", "skills/bruise_bane.png", "skills/conjure_ember_burst.png", "skills/conjure_frost_burst.png",
          "skills/conjure_rock_burst.png", "skills/conjure_storm_burst.png", "skills/conjure_venom_bomb.png"]
MONSTERS = [("Mire Toad", "monsters/mire_toad.png", 0.8), ("Fen Spitter", "monsters/fen_spitter.png", 0.55), ("Bog Lurker", "monsters/bog_lurker.png", 1.0),
            ("Peat Crawler", "monsters/peat_crawler.png", 0.3), ("Mirelight Wisp", "monsters/mirelight_wisp.png", 0.9)]


# ---------------------------------------------------------------------------------- widgets
def w_vitals(kt, r, compact=False):
    x0, y0, x1, y1 = r
    y = kt.frame(r, None if compact else "Bram · nível 61")
    h = kt.s(13)
    kt.bar((x0 + kt.s(6), y, x1 - kt.s(6), y + h), 0.82, C_HP, "1105 / 1335")
    kt.bar((x0 + kt.s(6), y + h + kt.s(4), x1 - kt.s(6), y + 2 * h + kt.s(4)), 0.64, C_MP, "266 / 415")
    if not compact:
        kt.bar((x0 + kt.s(6), y + 2 * h + kt.s(9), x1 - kt.s(6), y + 2 * h + kt.s(15)), 0.37, C_XP)
        kt.text((x0 + kt.s(6), y + 2 * h + kt.s(18)), "XP 37% · Stamina 41:20 · Cap 30/50", 8, C_MUTED)


def minimap_img(map_id, cx, cy, w, h, marks=True, fog=False):
    tiles = {t["symbol"]: t["color"] for t in json.load(open(os.path.join(ROOT, "resources", "data", "tiles.json"), encoding="utf-8"))["tiles"]}
    m = json.load(open(os.path.join(ROOT, "resources", "maps", map_id + ".json"), encoding="utf-8"))
    im = Image.new("RGBA", (w, h), (6, 5, 8, 255))
    px = im.load()
    for y in range(h):
        for x in range(w):
            mx, my = cx - w // 2 + x, cy - h // 2 + y
            if 0 <= my < len(m["rows"]) and 0 <= mx < len(m["rows"][my]):
                c = tiles.get(m["rows"][my][mx], "000000")
                if fog and (abs(mx - cx) > 16 or abs(my - cy) > 12) and (mx + my) % 7 != 0 and not (mx < cx and my < cy):
                    continue
                px[x, y] = (int(c[0:2], 16), int(c[2:4], 16), int(c[4:6], 16), 255)
    return im, m["name"]


def w_minimap(kt, r, map_id="mirefen_verge", cx=30, cy=30, title=True, marks=True, fog=False, controls=True):
    x0, y0, x1, y1 = r
    y = kt.frame(r, "Mapa" if title else None)
    zoom = max(2, kt.s(2))
    w, h = (x1 - x0 - kt.s(10)) // zoom, (y1 - y - kt.s(8)) // zoom
    mm, name = minimap_img(map_id, cx, cy, w, h, fog=fog)
    kt.img.alpha_composite(mm.resize((w * zoom, h * zoom), Image.NEAREST), (x0 + kt.s(5), y + kt.s(2)))
    ox, oy = x0 + kt.s(5), y + kt.s(2)
    c = (ox + w * zoom // 2, oy + h * zoom // 2)
    kt.d.rectangle((c[0] - 2, c[1] - 2, c[0] + 2, c[1] + 2), fill=(80, 255, 80))
    if marks:
        for (dx, dy, col) in ((14, -9, (255, 215, 60)), (-18, 10, (255, 80, 64)), (8, 16, (110, 180, 255))):
            p = (c[0] + dx * zoom, c[1] + dy * zoom)
            rr = kt.s(5)
            kt.d.polygon([(p[0], p[1] - rr), (p[0] + rr, p[1]), (p[0], p[1] + rr), (p[0] - rr, p[1])], fill=col, outline=(0, 0, 0))
    kt.text((ox + kt.s(3), oy + h * zoom - kt.s(14)), name, 9, (255, 255, 255, 220), True)
    if controls:
        for i, g in enumerate(("+", "–", "▲", "▼")):
            bx = x1 - kt.s(22)
            by = y + kt.s(4) + i * kt.s(18)
            kt.d.rectangle((bx, by, bx + kt.s(16), by + kt.s(15)), fill=C_BG_LIGHT, outline=C_GOLD_DK)
            kt.text((bx + kt.s(8), by + kt.s(1)), g, 9, C_TEXT, True, "ma")


def w_battle(kt, r, title=True, rows=MONSTERS):
    x0, y0, x1, y1 = r
    y = kt.frame(r, "Batalha" if title else None)
    fx = x0 + kt.s(5)
    for i, f in enumerate(("Mon", "Jog", "NPC", "Grp")):
        w = kt.s(30)
        kt.d.rectangle((fx, y, fx + w, y + kt.s(14)), fill=C_BG_LIGHT if i == 0 else C_SLOT, outline=C_GOLD if i == 0 else C_GOLD_DK)
        kt.text((fx + w // 2, y + kt.s(2)), f, 8, C_ACCENT if i == 0 else C_MUTED, i == 0, "ma")
        fx += w + kt.s(3)
    kt.text((x1 - kt.s(6), y + kt.s(2)), "Ordem: dist", 8, C_MUTED, anchor="ra")
    y += kt.s(19)
    rh = kt.s(22)
    for i, (n, rel, hp) in enumerate(rows):
        if y + rh > y1 - kt.s(3):
            break
        if i == 0:
            kt.d.rectangle((x0 + kt.s(4), y - 1, x1 - kt.s(4), y + rh - 2), outline=C_BAD, width=2)
        ic = sprite(rel)
        if ic:
            kt.img.alpha_composite(ic.resize((kt.s(18), kt.s(18)), Image.NEAREST), (x0 + kt.s(7), y + kt.s(1)))
        kt.text((x0 + kt.s(30), y + kt.s(1)), n, 9, C_TEXT)
        kt.bar((x0 + kt.s(30), y + kt.s(13), x1 - kt.s(8), y + kt.s(18)), hp, C_GOOD if hp > 0.5 else (C_ACCENT if hp > 0.25 else C_BAD))
        y += rh


def ab_size(kt, n=12, sz=None, rows=1, cd_bar=True):
    sz = sz or kt.s(34)
    gap = kt.s(3)
    return n * (sz + gap) + kt.s(10), rows * (sz + gap) + kt.s(10) + (kt.s(16) if cd_bar else 0)


def w_actionbar(kt, x, y, n=12, sz=None, rows=1, cd_bar=True, presets=True, labels=None):
    sz = sz or kt.s(34)
    keys = labels or ["1", "2", "3", "4", "5", "6", "F1", "F2", "F", "R", "X", "Spc"]
    gap = kt.s(3)
    w = n * (sz + gap) + kt.s(10)
    h = rows * (sz + gap) + kt.s(10) + (kt.s(16) if cd_bar else 0)
    kt.frame((x, y, x + w, y + h))
    yy = y + kt.s(5)
    if cd_bar:
        # the cooldown bar: group cooldowns always shown, single spells while cooling down
        for i, (lbl, frac) in enumerate((("Ataque", 0.6), ("Cura", 0.0), ("Suporte", 0.25))):
            bx = x + kt.s(6) + i * kt.s(86)
            kt.d.rectangle((bx, yy, bx + kt.s(80), yy + kt.s(11)), fill=C_SLOT_DARK, outline=C_GOLD_DK)
            kt.d.rectangle((bx + 1, yy + 1, bx + 1 + int(kt.s(78) * (1 - frac)), yy + kt.s(10)), fill=(200, 160, 70, 200) if frac else (90, 200, 100, 200))
            kt.text((bx + kt.s(40), yy), lbl, 7, C_TEXT, True, "ma")
        if presets:
            kt.text((x + w - kt.s(8), yy), "Conjunto 1/3 · Ctrl+J", 8, C_ACCENT, True, "ra")
        yy += kt.s(16)
    for r_ in range(rows):
        for i in range(n):
            j = r_ * n + i
            rel = SPELLS[j % len(SPELLS)] if j % 12 < 6 else ITEMS[(j % 3)] if j % 12 < 8 else ["ui/icon_loot.png", "ui/icon_use.png", "ui/icon_attack.png", "ui/icon_stand.png"][j % 4]
            kt.slot(x + kt.s(5) + i * (sz + gap), yy + r_ * (sz + gap), sz, rel, count=(87 if j == 6 else 41 if j == 7 else None),
                    key=keys[i % len(keys)] if r_ == 0 else ("S" + keys[i % len(keys)]), cd=(0.45 if j == 1 else 0.0))
    return w, h


def w_equipment(kt, r, title=True):
    x0, y0, x1, y1 = r
    y = kt.frame(r, "Equipamento" if title else None)
    sz = kt.s(34)
    cx = (x0 + x1) // 2 - sz // 2
    gap = kt.s(4)
    doll = {"neck": (-1, 0, "items/garnet_amulet.png"), "head": (0, 0, "items/iron_helmet.png"), "backpack": (1, 0, "ui/slot_backpack.png"),
            "weapon": (-1, 1, "items/broadsword.png"), "body": (0, 1, "items/chain_armor.png"), "shield": (1, 1, "items/iron_shield.png"),
            "ring": (-1, 2, "items/copper_ring.png"), "legs": (0, 2, "items/iron_legs.png"), "ammo": (1, 2, "items/arrow.png"),
            "feet": (0, 3, "items/emberstep_boots.png")}
    for k_, (dx, dy, rel) in doll.items():
        kt.slot(cx + dx * (sz + gap), y + kt.s(4) + dy * (sz + gap), sz, rel, count=(212 if k_ == "ammo" else None),
                rare=(140, 90, 220) if k_ == "feet" else None)
    yy = y + kt.s(8) + 4 * (sz + gap)
    for i, (a, b) in enumerate((("Armadura", "17"), ("Defesa", "38"), ("Ouro", "35 210"), ("Banco", "120 500"))):
        xx = x0 + kt.s(8) + (i % 2) * ((x1 - x0) // 2)
        kt.text((xx, yy + (i // 2) * kt.s(14)), a, 8, C_MUTED)
        kt.text((xx + kt.s(52), yy + (i // 2) * kt.s(14)), b, 9, C_ACCENT if i == 2 else C_TEXT, True)


def w_backpack(kt, r, title="Mochila · 22/30", cols=None, search=True, cats=True):
    x0, y0, x1, y1 = r
    y = kt.frame(r, title)
    if search:
        kt.d.rectangle((x0 + kt.s(6), y, x1 - kt.s(60), y + kt.s(15)), fill=C_SLOT_DARK, outline=C_GOLD_DK)
        kt.text((x0 + kt.s(10), y + kt.s(1)), "Buscar item…", 8, C_MUTED)
        kt.d.rectangle((x1 - kt.s(56), y, x1 - kt.s(6), y + kt.s(15)), fill=C_BG_LIGHT, outline=C_GOLD)
        kt.text((x1 - kt.s(31), y + kt.s(1)), "Ordenar", 8, C_TEXT, True, "ma")
        y += kt.s(19)
    if cats:
        cx = x0 + kt.s(6)
        for i, c in enumerate(("Tudo", "Loot", "Supr.", "Equip.")):
            w = kt.s(8 + 6 * len(c))
            kt.d.rectangle((cx, y, cx + w, y + kt.s(13)), fill=C_BG_LIGHT if i == 0 else C_SLOT, outline=C_GOLD if i == 0 else C_GOLD_DK)
            kt.text((cx + w // 2, y + kt.s(1)), c, 7, C_ACCENT if i == 0 else C_MUTED, i == 0, "ma")
            cx += w + kt.s(3)
        y += kt.s(17)
    sz = kt.s(30)
    cols = cols or max(4, (x1 - x0 - kt.s(10)) // (sz + kt.s(2)))
    i = 0
    yy = y
    while yy + sz < y1 - kt.s(4):
        for c in range(cols):
            rel = ITEMS[i % len(ITEMS)] if i < 22 else None
            kt.slot(x0 + kt.s(6) + c * (sz + kt.s(2)), yy, sz, rel, count=({0: 87, 1: 41, 4: 212, 5: 35, 6: 12, 7: 9}.get(i) if rel else None),
                    rare=(90, 160, 255) if i in (9, 13) else None)
            i += 1
        yy += sz + kt.s(2)


def w_analyzer(kt, r, title=True, party=False):
    x0, y0, x1, y1 = r
    y = kt.frame(r, "Analisador de caça" if title else None, tabs=None if title else ["Sessão", "Loot", "Dano", "Party"])
    rows = [("Sessão", "1:12:40"), ("XP/h", "182 400"), ("Loot/h", "41 900"), ("Suprimentos/h", "-18 300"), ("Balanço/h", "+23 600"),
            ("Dano/h", "1,92 mi"), ("Cura/h", "214 000"), ("Dano recebido/h", "388 000"), ("Abates", "612")]
    if y1 - y < kt.s(110):
        # compact: two columns of the key figures, no chart
        for i, (a, b) in enumerate(rows[:6]):
            cx = x0 + kt.s(8) + (i % 3) * ((x1 - x0 - kt.s(16)) // 3)
            yy = y + (i // 3) * kt.s(26)
            kt.text((cx, yy), a, 8, C_MUTED)
            col = C_GOOD if b.startswith("+") else (C_BAD if b.startswith("-") else C_TEXT)
            kt.text((cx, yy + kt.s(11)), b, 10, col, True)
        return
    for i, (a, b) in enumerate(rows):
        yy = y + kt.s(2) + i * kt.s(15)
        if yy > y1 - kt.s(40):
            break
        kt.text((x0 + kt.s(8), yy), a, 9, C_MUTED)
        col = C_GOOD if b.startswith("+") else (C_BAD if b.startswith("-") else C_TEXT)
        kt.text((x1 - kt.s(8), yy), b, 9, col, True, "ra")
    # a small XP/h sparkline (example values)
    gy = y1 - kt.s(32)
    kt.d.rectangle((x0 + kt.s(8), gy, x1 - kt.s(8), y1 - kt.s(8)), fill=C_SLOT_DARK, outline=C_GOLD_DK)
    pts = [0.4, 0.55, 0.5, 0.7, 0.62, 0.8, 0.74, 0.86, 0.82, 0.9]
    W = x1 - x0 - kt.s(20)
    line = [(x0 + kt.s(10) + int(W * i / (len(pts) - 1)), y1 - kt.s(10) - int((kt.s(20)) * v)) for i, v in enumerate(pts)]
    kt.d.line(line, fill=C_XP, width=max(1, kt.s(1.5)))
    kt.text((x0 + kt.s(12), gy + kt.s(1)), "XP/h (exemplo)", 7, C_MUTED)


def w_chat(kt, r, collapsed=False):
    x0, y0, x1, y1 = r
    y = kt.frame(r, None, tabs=["Local", "Party", "Guilda", "Loot", "PM: Lyra"])
    if collapsed:
        return
    lines = [("[Loot]", "Bog Lurker: 41 ouro, Crawler Fang, Health Potion", (160, 255, 160)), ("[P] Lyra:", "puxa mais 3 pela esquerda", (128, 208, 255)),
             ("[PM] Lyra:", "depot depois dessa volta?", (255, 176, 216)), ("Sistema:", "Você avançou para o nível 61.", (232, 216, 160))]
    for i, (a, b, c) in enumerate(lines):
        yy = y + i * kt.s(14)
        if yy > y1 - kt.s(30):
            break
        kt.text((x0 + kt.s(8), yy), a, 9, c, True)
        kt.text((x0 + kt.s(8) + kt.s(6.2 * len(a)) + kt.s(4), yy), b, 9, C_TEXT)
    kt.d.rectangle((x0 + kt.s(6), y1 - kt.s(20), x1 - kt.s(6), y1 - kt.s(5)), fill=C_SLOT_DARK, outline=C_GOLD_DK)
    kt.text((x0 + kt.s(10), y1 - kt.s(19)), "fale… (@Nome para mensagem privada)", 8, C_MUTED)


def w_settings(kt, r):
    x0, y0, x1, y1 = r
    y = kt.frame(r, "Opções")
    secs = ["Interface", "Texto e janelas", "Hotkeys", "Combate", "Loot", "Som", "Efeitos", "Idioma"]
    for i, s_ in enumerate(secs):
        kt.d.rectangle((x0 + kt.s(5), y + i * kt.s(19), x0 + kt.s(98), y + i * kt.s(19) + kt.s(16)), fill=C_BG_LIGHT if i == 0 else C_SLOT, outline=C_GOLD if i == 0 else C_GOLD_DK)
        kt.text((x0 + kt.s(10), y + i * kt.s(19) + kt.s(2)), s_, 9, C_ACCENT if i == 0 else C_TEXT, i == 0)
    cx = x0 + kt.s(108)
    opts = [("Layout", "Clássico · Moderno · Híbrido"), ("Colunas laterais", "1 · 2 · 3"), ("Tamanho da interface", "100%"), ("Barras de vida no mundo", "Ligado"),
            ("Números de dano", "Ligado"), ("Arcos de vida/mana", "Desligado"), ("Fixar janelas", "Ligado"), ("Restaurar layout padrão", "")]
    for i, (a, b) in enumerate(opts):
        yy = y + kt.s(2) + i * kt.s(19)
        if yy > y1 - kt.s(18):
            break
        kt.text((cx, yy), a, 9, C_TEXT)
        if b:
            kt.d.rectangle((x1 - kt.s(150), yy - kt.s(1), x1 - kt.s(8), yy + kt.s(14)), fill=C_SLOT_DARK, outline=C_GOLD_DK)
            kt.text((x1 - kt.s(79), yy), b, 8, C_ACCENT, True, "ma")


def w_outfit(kt, r):
    x0, y0, x1, y1 = r
    y = kt.frame(r, None, tabs=["Outfits", "Cosméticos", "Cores"])
    # preview: four facings of a real outfit sheet, large
    pw = kt.s(150)
    kt.d.rectangle((x0 + kt.s(6), y, x0 + kt.s(6) + pw, y + kt.s(150)), fill=(34, 32, 44, 255), outline=C_GOLD_DK)
    for i, suf in enumerate(("_s", "", "", "_n")):
        sp = sprite("characters/outfit_herald%s.png" % suf)
        if sp:
            big = sp.resize((kt.s(34), kt.s(34)), Image.NEAREST)
            if i == 2:
                big = big.transpose(Image.FLIP_LEFT_RIGHT)
            kt.img.alpha_composite(big, (x0 + kt.s(8) + i * kt.s(36), y + kt.s(54)))
    kt.text((x0 + kt.s(6) + pw // 2, y + kt.s(130)), "Prévia nas 4 direções", 8, C_MUTED, anchor="ma")
    gx = x0 + pw + kt.s(14)
    names = ["archer", "cleric", "mage", "outfit_herald", "outfit_herald_a1", "outfit_herald_a2"]
    sz = kt.s(40)
    for i, n in enumerate(names):
        xx = gx + (i % 3) * (sz + kt.s(6))
        yy = y + (i // 3) * (sz + kt.s(18))
        kt.slot(xx, yy, sz, None, sel=(i == 3))
        sp = sprite("characters/%s_s.png" % n) or sprite("characters/%s.png" % n)
        if sp:
            kt.img.alpha_composite(sp.resize((sz - kt.s(8), sz - kt.s(8)), Image.NEAREST), (xx + kt.s(4), yy + kt.s(4)))
        kt.text((xx + sz // 2, yy + sz + kt.s(1)), ["Arqueiro", "Clérigo", "Mago", "Arauto", "Arauto II", "Arauto III"][i], 7, C_MUTED, anchor="ma")
    yy = y + 2 * (sz + kt.s(18)) + kt.s(4)
    kt.text((gx, yy), "Cosmético (não dá poder): Asas do Arauto", 8, C_ACCENT, True)
    kt.d.rectangle((gx, yy + kt.s(16), gx + kt.s(80), yy + kt.s(32)), fill=C_BG_LIGHT, outline=C_GOLD)
    kt.text((gx + kt.s(40), yy + kt.s(17)), "Confirmar", 9, C_TEXT, True, "ma")


def w_party(kt, r):
    x0, y0, x1, y1 = r
    y = kt.frame(r, "Party · XP compartilhada: ativa")
    for i, (n, v, hp, mp) in enumerate((("Lyra", "characters/cleric_s.png", 0.9, 0.5), ("Oren", "characters/mage_s.png", 0.6, 0.8), ("Ilsa", "characters/archer_s.png", 0.35, 0.7))):
        yy = y + i * kt.s(26)
        if yy > y1 - kt.s(24):
            break
        sp = sprite(v)
        if sp:
            kt.img.alpha_composite(sp.resize((kt.s(20), kt.s(20)), Image.NEAREST), (x0 + kt.s(6), yy))
        kt.text((x0 + kt.s(30), yy - kt.s(1)), n, 9, C_TEXT, True)
        kt.bar((x0 + kt.s(30), yy + kt.s(12), x1 - kt.s(8), yy + kt.s(16)), hp, C_HP)
        kt.bar((x0 + kt.s(30), yy + kt.s(18), x1 - kt.s(8), yy + kt.s(21)), mp, C_MP)


def w_loot_toast(kt, x, y):
    w, h = kt.s(220), kt.s(42)
    kt.frame((x, y, x + w, y + h), glass=True)
    for i, rel in enumerate(("items/gold_mark_many.png", "items/crawler_fang.png", "items/health_potion.png")):
        ic = icon(rel, kt.s(22))
        if ic:
            kt.img.alpha_composite(ic, (x + kt.s(8) + i * kt.s(26), y + kt.s(10)))
    kt.text((x + kt.s(90), y + kt.s(7)), "Loot rápido: Bog Lurker", 9, C_ACCENT, True)
    kt.text((x + kt.s(90), y + kt.s(22)), "→ Loot (41 ouro, 2 itens)", 8, C_TEXT)


def label(kt, xy, t):
    x, y = xy
    tw = kt.s(7 * len(t) + 16)
    kt.d.rectangle((x, y, x + tw, y + kt.s(18)), fill=(251, 242, 54, 235))
    kt.text((x + kt.s(6), y + kt.s(2)), t, 10, (20, 16, 10), True)


def stamp(kt, W, H, name):
    t = "PROPOSTA %s · maquete original do Strings, não é a interface atual" % name
    kt.d.rectangle((0, H - kt.s(20), W, H), fill=(20, 19, 27, 230))
    kt.text((kt.s(8), H - kt.s(17)), t, 9, C_ACCENT, True)


# ---------------------------------------------------------------------------------- layouts
def world(scene, W, H):
    return Image.open(scene).convert("RGBA").resize((W, H), Image.NEAREST) if Image.open(scene).size != (W, H) else Image.open(scene).convert("RGBA")


def layout_A(scene, W, H):
    """Classic: the world in the middle, fixed side columns with every tool, action bar + chat under."""
    img = Image.new("RGBA", (W, H), (14, 12, 18, 255))
    k = 1.0 if W < 1600 else 1.25
    kt = Kit(img, k)
    col = kt.s(232)
    two = W >= 1600
    left = col if two else 0
    bottom = kt.s(170)
    wv = world(scene, W, H).crop((left, 0, W - col, H - bottom))
    img.alpha_composite(wv, (left, 0))
    x = W - col
    w_minimap(kt, (x + 2, 2, W - 2, kt.s(160)), map_id="mirefen_verge")
    w_vitals(kt, (x + 2, kt.s(162), W - 2, kt.s(240)))
    w_equipment(kt, (x + 2, kt.s(242), W - 2, kt.s(452)))
    w_battle(kt, (x + 2, kt.s(454), W - 2, H - kt.s(22)))
    if two:
        w_backpack(kt, (2, 2, left - 2, kt.s(330)))
        w_analyzer(kt, (2, kt.s(332), left - 2, kt.s(530)))
        w_party(kt, (2, kt.s(532), left - 2, H - bottom - 2))
    else:
        w_backpack(kt, (W - col - kt.s(236), 2, W - col - 4, kt.s(250)), cols=6)
    bw, bh = w_actionbar(kt, left + kt.s(6), H - bottom + kt.s(4))
    w_chat(kt, (left + 2, H - bottom + bh + kt.s(8), W - col - 2, H - kt.s(22)))
    if not two:
        w_analyzer(kt, (left + bw + kt.s(12), H - bottom + kt.s(4), W - col - 4, H - bottom + bh + kt.s(4)), title=False)
    stamp(kt, W, H, "A — CLÁSSICA")
    return img


def layout_B(scene, W, H):
    """Modern: the world fills the screen; compact glass panels that collapse; tools by context."""
    k = 1.0 if W < 1600 else 1.3
    img = world(scene, W, H).copy()
    kt = Kit(img, k)
    w_vitals(kt, (kt.s(10), kt.s(10), kt.s(250), kt.s(52)), compact=True)
    w_minimap(kt, (W - kt.s(190), kt.s(10), W - kt.s(10), kt.s(160)), title=False, controls=False)
    # the right rail: one tool open at a time, the others as icons
    rail_x = W - kt.s(44)
    for i, rel in enumerate(("ui/status_battle.png", "ui/menu_bag.png", "items/hunting_bow.png", "ui/menu_party.png", "ui/menu_keys.png", "ui/menu_help.png")):
        yy = kt.s(170) + i * kt.s(38)
        kt.d.rectangle((rail_x, yy, rail_x + kt.s(34), yy + kt.s(34)), fill=C_GLASS, outline=C_ACCENT if i == 0 else C_GOLD_DK, width=2 if i == 0 else 1)
        ic = icon(rel, kt.s(24))
        if ic:
            kt.img.alpha_composite(ic, (rail_x + kt.s(5), yy + kt.s(5)))
    w_battle(kt, (rail_x - kt.s(196), kt.s(170), rail_x - kt.s(6), kt.s(330)))
    bw, bh = ab_size(kt, sz=kt.s(38))
    w_actionbar(kt, (W - bw) // 2, H - bh - kt.s(30), sz=kt.s(38))
    w_chat(kt, (kt.s(10), H - kt.s(150), kt.s(420), H - kt.s(28)))
    w_loot_toast(kt, W // 2 + kt.s(160), H // 2 - kt.s(150))
    kt.frame((kt.s(10), kt.s(60), kt.s(200), kt.s(118)), glass=True)
    kt.text((kt.s(18), kt.s(66)), "Sessão 1:12 · XP/h 182k", 9, C_TEXT, True)
    kt.text((kt.s(18), kt.s(82)), "Balanço/h +23,6k", 9, C_GOOD, True)
    kt.text((kt.s(18), kt.s(98)), "clique para o analisador", 7, C_MUTED)
    stamp(kt, W, H, "B — MODERNA")
    return img


def layout_C(scene, W, H):
    """Hybrid: classic depth (docked columns, everything visible while hunting) with modern
    readability: tabbed columns, a two-row action bar with the cooldown bar, collapsible chat."""
    img = Image.new("RGBA", (W, H), (14, 12, 18, 255))
    k = 1.0 if W < 1600 else 1.25
    kt = Kit(img, k)
    rc = kt.s(230)
    lc = kt.s(214) if W >= 1600 else 0
    bottom = kt.s(124)
    wv = world(scene, W, H).crop((lc, 0, W - rc, H - bottom))
    img.alpha_composite(wv, (lc, 0))
    x = W - rc
    w_minimap(kt, (x + 2, 2, W - 2, kt.s(170)))
    w_vitals(kt, (x + 2, kt.s(172), W - 2, kt.s(250)))
    w_battle(kt, (x + 2, kt.s(252), W - 2, kt.s(452)))
    y = kt.frame((x + 2, kt.s(454), W - 2, H - kt.s(22)), tabs=["Mochila", "Equip.", "Loot"])
    w_backpack(kt, (x + 2, y - kt.s(4), W - 2, H - kt.s(22)), title=None, cats=False)
    if lc:
        w_analyzer(kt, (2, 2, lc - 2, kt.s(250)), title=False)
        w_party(kt, (2, kt.s(252), lc - 2, kt.s(352)))
        w_equipment(kt, (2, kt.s(354), lc - 2, H - bottom - 2))
    bw, bh = w_actionbar(kt, lc + kt.s(6), H - bottom + kt.s(2), n=12, sz=kt.s(30), rows=2)
    w_chat(kt, (lc + bw + kt.s(12), H - bottom + kt.s(2), W - rc - 2, H - kt.s(22)))
    w_loot_toast(kt, lc + kt.s(16), kt.s(12))
    stamp(kt, W, H, "C — HÍBRIDA")
    return img


def components(name, k=1.6):
    """Every component of a proposal on one board, at a readable size."""
    W, H = 1720, 1400
    img = Image.new("RGBA", (W, H), (20, 19, 27, 255))
    kt = Kit(img, k)
    glass = name == "B"
    t = {"A": "A — Clássica", "B": "B — Moderna", "C": "C — Híbrida"}[name]
    kt.text((16, 8), "Componentes da proposta %s (ampliados)" % t, 13, C_ACCENT, True)
    label(kt, (16, 40), "HUD: vida, mana, XP")
    w_vitals(kt, (16, 64, 16 + kt.s(240), 64 + kt.s(78)), compact=glass)
    label(kt, (420, 40), "Minimapa: zoom, andares, marcas, névoa")
    w_minimap(kt, (420, 64, 420 + kt.s(200), 64 + kt.s(160)), fog=True, controls=name != "B")
    label(kt, (790, 40), "Lista de batalha: filtros e ordem")
    w_battle(kt, (790, 64, 790 + kt.s(190), 64 + kt.s(160)))
    label(kt, (1120, 40), "Analisador de caça")
    w_analyzer(kt, (1120, 64, 1120 + kt.s(200), 64 + kt.s(200)), title=name != "C")
    label(kt, (16, 400), "Barra de ações + barra de cooldowns + conjuntos")
    w_actionbar(kt, 16, 424, sz=kt.s(30), rows=2 if name == "C" else 1)
    label(kt, (16, 580), "Equipamento")
    w_equipment(kt, (16, 604, 16 + kt.s(180), 604 + kt.s(250)))
    label(kt, (340, 580), "Mochila: busca, ordenar, categorias")
    w_backpack(kt, (340, 604, 340 + kt.s(230), 604 + kt.s(250)))
    label(kt, (740, 580), "Opções (layout e janelas)")
    w_settings(kt, (740, 604, 740 + kt.s(370), 604 + kt.s(190)))
    label(kt, (740, 930), "Outfits e cosméticos")
    w_outfit(kt, (740, 954, 740 + kt.s(370), 954 + kt.s(220)))
    label(kt, (16, 1020), "Party")
    w_party(kt, (16, 1044, 16 + kt.s(190), 1044 + kt.s(100)))
    label(kt, (340, 1020), "Chat com canais e PM")
    w_chat(kt, (340, 1044, 340 + kt.s(240), 1044 + kt.s(110)))
    if glass:
        label(kt, (1300, 400), "Aviso de loot (contexto)")
        w_loot_toast(kt, 1300, 424)
    return img


def main(s1366, s1920, out):
    os.makedirs(out, exist_ok=True)
    scenes = {"cidade": "cena_cidade.png", "pantano": "cena_pantano.png", "floresta": "cena_floresta.png", "fortaleza": "cena_fortaleza.png"}
    plan = {"A": (layout_A, "pantano"), "B": (layout_B, "floresta"), "C": (layout_C, "fortaleza")}
    for name, (fn, sc) in plan.items():
        d = os.path.join(out, "proposta_" + name)
        os.makedirs(d, exist_ok=True)
        fn(os.path.join(s1366, scenes[sc]), 1366, 768).convert("RGB").save(os.path.join(d, "%s_1366x768.png" % name))
        fn(os.path.join(s1920, scenes[sc]), 1920, 1080).convert("RGB").save(os.path.join(d, "%s_1920x1080.png" % name))
        fn(os.path.join(s1366, scenes["cidade"]), 1366, 768).convert("RGB").save(os.path.join(d, "%s_1366x768_cidade.png" % name))
        components(name).convert("RGB").save(os.path.join(d, "%s_componentes.png" % name))
        print("proposal", name)


if __name__ == "__main__":
    main(*sys.argv[1:4])
