#!/usr/bin/env python3
"""Builds the Strings player wiki (pt-BR) from the game's own data.

    python3 tools/wiki/build_wiki.py            # -> wiki/
    python3 tools/wiki/build_wiki.py --out DIR  # anywhere else (screenshots are copied)

Reads resources/data/*.json, resources/maps/*.json, assets/ sprites, docs/ (lore,
decisions, screenshots) and git history. Writes a static site (HTML + CSS + a small JS
search index) that works from disk and on GitHub Pages. No network, no dependencies
beyond the Python 3 standard library. Never writes outside the output directory.
"""
from __future__ import annotations

import argparse
import html
import json
import os
import re
import shutil
import datetime
import subprocess
import sys
from collections import OrderedDict, deque

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

from imaging import Image, read_png, write_gif, write_png  # noqa: E402
from maprender import TS, Art, render_map  # noqa: E402

REPO = os.path.abspath(os.path.join(HERE, "..", ".."))
R = "@@/"  # root marker, replaced by the page's relative prefix when written

# ---- vocabulary (pt-BR). In-game names (items, monsters, spells, maps, NPCs) are never translated.
ELEMENTS = OrderedDict([
    ("physical", "Físico"), ("fire", "Fogo"), ("ice", "Gelo"), ("energy", "Energia"),
    ("earth", "Terra"), ("holy", "Sagrado"), ("death", "Morte"),
])
FIELD_OF = {"fire": "fogo", "energy": "energia", "earth": "veneno"}
CLASS_PT = OrderedDict([("harmless", "Inofensiva"), ("easy", "Fácil"), ("medium", "Média"), ("hard", "Difícil"), ("boss", "Chefe")])
AREA_TYPE_PT = {"town": "Cidade", "hunt": "Área de caça", "cave": "Caverna", "dungeon": "Masmorra", "boss": "Covil de chefe"}
ITEM_TYPE_PT = OrderedDict([
    ("weapon", "Arma"), ("shield", "Escudo"), ("armor", "Equipamento"), ("ammo", "Munição"), ("potion", "Poção"),
    ("rune", "Runa"), ("training", "Treino"), ("loot", "Espólio"), ("quest", "Item de missão"), ("money", "Moeda"),
])
SLOT_PT = OrderedDict([
    ("weapon", "Arma"), ("shield", "Escudo"), ("head", "Cabeça"), ("body", "Corpo"), ("legs", "Pernas"),
    ("feet", "Pés"), ("neck", "Pescoço"), ("ring", "Anel"), ("ammo", "Munição"),
])
RARITY_PT = OrderedDict([("common", "Comum"), ("uncommon", "Incomum"), ("rare", "Raro"), ("epic", "Épico"), ("legendary", "Lendário")])
WEAPON_CAT_PT = {"sword": "Espada", "axe": "Machado", "club": "Clava", "distance": "Distância (arco)", "wand": "Varinha / cetro"}
SPELL_TYPE_PT = {
    "target_damage": "Dano em um alvo", "wave": "Onda", "front": "Golpe frontal", "beam": "Raio", "circle": "Área ao redor",
    "self_heal": "Cura própria", "target_heal": "Cura em aliado", "party_heal": "Cura do grupo",
    "heal_over_time": "Cura contínua", "buff": "Reforço", "party_buff": "Reforço de grupo", "taunt": "Provocação",
    "conjure": "Conjurar runa", "cross": "Área em cruz", "bomb": "Bomba de campos", "wall": "Muralha de campos",
    "paralyze": "Paralisia", "barrier": "Barreira",
}
GROUP_PT = {"attack": "Ataque", "heal": "Cura", "support": "Suporte", "conjure": "Conjuração"}
BUFF_PT = {
    "speed": "Velocidade", "damage_taken_pct": "Dano recebido", "weapon_damage_pct": "Dano de arma",
    "distance_damage_pct": "Dano à distância", "mana_shield": "Escudo de mana (dano sai da mana)",
    "melee_skill": "Habilidades de combate corpo a corpo", "shielding_skill": "Shielding", "magic_skill": "Magic Level",
    "hp_regen": "Regeneração de vida",
}
RATE_PT = [(1.1, "rápida"), (1.4, "média"), (2.0, "lenta"), (3.0, "muito lenta")]
SECTIONS = [
    ("index.html", "Início"), ("historia/index.html", "História"), ("atualizacoes.html", "Atualizações"),
    ("vocacoes/index.html", "Vocações"), ("magias/index.html", "Magias e Runas"), ("criaturas/index.html", "Criaturas"),
    ("chefes/index.html", "Chefes"), ("itens/index.html", "Itens"), ("mapas/index.html", "Mapas"),
    ("npcs/index.html", "NPCs"), ("missoes/index.html", "Missões"), ("sistemas/index.html", "Sistemas"), ("mecanicas/index.html", "Mecânicas"),
    ("screenshots.html", "Galeria"), ("jogar.html", "Jogar"),
]
# The menu groups the sections by theme; the page URLs stay the same (only the menu changed).
NAV = [
    ("Jogo", [("index.html#comecar", "Começando"), ("vocacoes/index.html", "Vocações"), ("mecanicas/index.html", "Mecânicas"),
              ("sistemas/index.html", "Sistemas")]),
    ("Mundo", [("historia/index.html", "História"), ("mapas/index.html", "Mapas"), ("npcs/index.html", "NPCs"), ("missoes/index.html", "Missões"),
               ("guias/index.html", "Guias")]),
    ("Combate", [("criaturas/index.html", "Criaturas"), ("chefes/index.html", "Chefes"), ("magias/index.html", "Magias e Runas"),
                 ("itens/index.html", "Itens")]),
    ("Strings", [("atualizacoes.html", "Atualizações"), ("screenshots.html", "Galeria"), ("jogar.html", "Jogar")]),
]
# Public settings of the site (tools/wiki/site.json): the address of the published wiki (for
# Open Graph) and the official link to play. An empty play_url keeps the "Jogar" page saying the
# link is coming, instead of inventing one.
def load_site_config() -> dict:
    cfg = {"site_url": "", "home_url": "", "play_url": "", "play_label": "Jogar agora"}
    try:
        with open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "site.json"), encoding="utf-8") as f:
            cfg.update({k: v for k, v in json.load(f).items() if not k.startswith("_")})
    except (OSError, ValueError):
        pass
    cfg["site_url"] = str(cfg.get("site_url") or "").rstrip("/")
    # the official site the wiki belongs to (the header's way back); by default the wiki's own
    # address without its /wiki folder, as Caddy serves them (deploy/Caddyfile)
    home = str(cfg.get("home_url") or "")
    if not home and cfg["site_url"].endswith("/wiki"):
        home = cfg["site_url"][:-len("/wiki")] + "/"
    cfg["home_url"] = home
    return cfg


MONTHS_PT = ["JAN", "FEV", "MAR", "ABR", "MAI", "JUN", "JUL", "AGO", "SET", "OUT", "NOV", "DEZ"]
# changelog categories: tag -> (label, default icon)
CHANGE_TAGS = OrderedDict([
    ("novo", ("Novo", "✨")), ("conteudo", ("Conteúdo", "🗺️")), ("melhoria", ("Melhoria", "🔧")),
    ("balanceamento", ("Balanceamento", "⚖️")), ("correcao", ("Correção", "🩹")), ("sistema", ("Sistema", "⚙️")),
])
MAP_ORDER = {"town": 0, "hunt": 1, "cave": 2, "dungeon": 3, "boss": 4}


# ---- formatting ----------------------------------------------------------------------
def plural(n: int, one: str, many: str) -> str:
    """"1 criatura", "3 criaturas": never "criatura(s)" (launch review 2026-10-22)."""
    return f"{n} {one if n == 1 else many}"


def esc(s) -> str:
    return html.escape(str(s), quote=True)


def fnum(x, nd: int = 2) -> str:
    """Number in pt-BR: 1.400 / 1,5 / 0,25."""
    if isinstance(x, float) and not x.is_integer():
        s = f"{x:.{nd}f}".rstrip("0").rstrip(".")
        ip, _, fp = s.partition(".")
        ip = f"{int(ip):,}".replace(",", ".") if ip not in ("-0", "") else ip
        return ip + ("," + fp if fp else "")
    return f"{int(x):,}".replace(",", ".")


def fpct(frac: float, signed: bool = False) -> str:
    p = frac * 100
    if abs(p) >= 10 or float(p).is_integer():
        s = f"{p:.0f}"
    elif abs(p) >= 1:
        s = f"{p:.1f}".rstrip("0").rstrip(".")
    else:
        s = f"{p:.2f}".rstrip("0").rstrip(".")
    s = s.replace(".", ",")
    if signed and p > 0:
        s = "+" + s
    return s + "%"


def fms(ms) -> str:
    ms = int(ms)
    if ms >= 3600000 and ms % 3600000 == 0:
        h = ms // 3600000
        return f"{h} hora" + ("s" if h > 1 else "")
    if ms >= 120000:
        m = ms / 60000
        return fnum(float(m) if not m.is_integer() else int(m), 1) + " min"
    return fnum(ms / 1000 if ms % 1000 else ms // 1000, 1) + " s"


def frange(a, b) -> str:
    return fnum(a) if a == b else f"{fnum(a)}–{fnum(b)}"


def slugify(s: str) -> str:
    s = re.sub(r"[^a-zA-Z0-9]+", "-", s.lower()).strip("-")
    return s or "pagina"


# ---- data -----------------------------------------------------------------------------
class Data:
    def __init__(self, root: str):
        self.root = root

        def load(name):
            with open(os.path.join(root, "resources", "data", name), encoding="utf-8") as f:
                return json.load(f)

        self.items = OrderedDict((i["id"], i) for i in load("items.json")["items"])
        self.monsters = OrderedDict((m["id"], m) for m in load("monsters.json")["monsters"])
        self.loot = {t["id"]: t for t in load("loot_tables.json")["loot_tables"]}
        self.spells = OrderedDict((s["id"], s) for s in load("spells.json")["spells"])
        self.areas = load("areas.json")["areas"]
        voc = load("vocations.json")
        self.vocations = OrderedDict((v["id"], v) for v in voc["vocations"])
        self.npcs = OrderedDict((n["id"], n) for n in load("npcs.json")["npcs"])
        self.quests = OrderedDict((q["id"], q) for q in load("quests.json")["quests"])
        try:
            self.bosses_cfg = load("bosses.json")          # boss levers and rooms (docs/BOSSES.md)
        except (OSError, ValueError):
            self.bosses_cfg = {}
        self.boss_of = {b["id"]: b for b in self.bosses_cfg.get("bosses", [])}
        for attr, fn in (("forge", "forge.json"), ("hunting", "hunting.json"), ("daily", "daily.json"), ("achievements", "achievements.json"),
                         ("outfits", "outfits.json")):
            try:
                setattr(self, attr, load(fn))
            except (OSError, ValueError):
                setattr(self, attr, {})
        self.tiles = load("tiles.json")["tiles"]
        self.skills = OrderedDict((s["id"], s) for s in load("skills.json")["skills"])
        self.sprites = load("sprites.json")
        self.combat = load("config_combat.json")
        self.party = load("config_party.json")
        self.stamina = load("config_stamina.json")
        self.training = load("config_training.json")
        self.character = load("config_character.json")
        maps = []
        mdir = os.path.join(root, "resources", "maps")
        for fn in sorted(os.listdir(mdir)):
            if fn.endswith(".json"):
                with open(os.path.join(mdir, fn), encoding="utf-8") as f:
                    maps.append(json.load(f))
        home = self.character.get("home_map", "town")
        maps.sort(key=lambda m: (m["id"] != home, MAP_ORDER.get(m.get("area_type"), 9), m["name"]))
        # Only maps a player can reach are public: walking through portals from the home town,
        # plus the boss rooms behind their levers. Development maps (e.g. the tile showcase)
        # stay out of the wiki.
        by_id = {m["id"]: m for m in maps}
        seen, todo = {home}, [home]
        while todo:
            here = by_id.get(todo.pop(), {})
            # dungeon portals (D-084: the Orc Fortress gate) lead to maps like teleports do
            gates = [o for o in here.get("objects", []) if o.get("type") == "portal" and o.get("to_map")]
            for t in here.get("teleports", []) + gates:
                if t.get("to_map") in by_id and t["to_map"] not in seen:
                    seen.add(t["to_map"])
                    todo.append(t["to_map"])
        seen |= {b.get("room_map") for b in self.bosses_cfg.get("bosses", [])}
        self.private_maps = sorted(m["id"] for m in maps if m["id"] not in seen)
        self.maps = OrderedDict((m["id"], m) for m in maps if m["id"] in seen)
        self._index()

    def _index(self):
        self.spawns = {m: [] for m in self.monsters}          # monster -> [(map_id, spawn)]
        self.map_monsters = {m: [] for m in self.maps}        # map -> [monster ids]
        for mid, m in self.maps.items():
            for sp in m.get("spawns", []):
                self.spawns.setdefault(sp["monster"], []).append((mid, sp))
                if sp["monster"] not in self.map_monsters[mid]:
                    self.map_monsters[mid].append(sp["monster"])
        for b in self.bosses_cfg.get("bosses", []):           # bosses wait in their lever room
            self.spawns.setdefault(b["id"], []).append((b["room_map"], {"center": b["boss_pos"], "count": 1, "radius": 0, "lever": b}))
            if b["id"] not in self.map_monsters.get(b["room_map"], []):
                self.map_monsters.setdefault(b["room_map"], []).append(b["id"])
        self.drops = {i: [] for i in self.items}               # item -> [(monster, entry)]
        for mid, mon in self.monsters.items():
            lt = self.loot.get(mon.get("loot_table", ""))
            for e in (lt or {}).get("entries", []):
                self.drops.setdefault(e["item"], []).append((mid, e))
        self.sellers = {i: [] for i in self.items}
        self.buyers = {i: [] for i in self.items}
        for nid, n in self.npcs.items():
            for i in n.get("sells", []):
                self.sellers.setdefault(i, []).append(nid)
            for i in n.get("buys", []):
                self.buyers.setdefault(i, []).append(nid)
        self.rewards = {i: [] for i in self.items}             # item -> [(quest, count)]
        self.needed_by = {i: [] for i in self.items}           # item -> [quest] (collect objectives)
        for qid, q in self.quests.items():
            for r in q.get("rewards", {}).get("items", []):
                self.rewards.setdefault(r["id"], []).append((qid, r.get("count", 1)))
            for o in q.get("objectives", []):
                if o.get("type") == "collect":
                    self.needed_by.setdefault(o.get("item"), []).append(qid)
        self.start_gear = {i: [] for i in self.items}          # item -> [(vocation, count|slot)]
        for vid, v in self.vocations.items():
            for slot, i in v.get("start_equipment", {}).items():
                self.start_gear.setdefault(i, []).append((vid, SLOT_PT.get(slot, slot)))
            for st in v.get("start_items", []):
                self.start_gear.setdefault(st["id"], []).append((vid, f"{st.get('count', 1)}x"))
        self.rune_item = {}                                     # rune spell -> item
        for iid, it in self.items.items():
            if isinstance(it.get("rune"), str):
                self.rune_item[it["rune"]] = iid
        self.conjurers = {}                                     # item -> [conjure spells]
        for sid, s in self.spells.items():
            if s.get("type") == "conjure":
                self.conjurers.setdefault(s["conjure"]["item"], []).append(sid)
        self.npc_at = {n: [] for n in self.npcs}               # npc -> [(map, pos)]
        for mid, m in self.maps.items():
            for n in m.get("npcs", []):
                self.npc_at.setdefault(n["def"], []).append((mid, n["pos"]))
        self.npc_quests = {n: [] for n in self.npcs}
        for qid, q in self.quests.items():
            self.npc_quests.setdefault(q.get("giver", ""), []).append(qid)
        for nid, n in self.npcs.items():
            for qid in n.get("quests", []):
                if qid in self.quests and qid not in self.npc_quests[nid]:
                    self.npc_quests[nid].append(qid)
        try:                                                    # pt-BR descriptions (wiki only)
            with open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "descriptions_pt.json"), encoding="utf-8") as f:
                self.desc_pt = json.load(f)
        except (OSError, ValueError):
            self.desc_pt = {}
        self.links = {m: [] for m in self.maps}                # map -> [(from_pos, to_map, to_pos)]
        for mid, m in self.maps.items():
            for t in m.get("teleports", []):
                self.links[mid].append((t["pos"], t["to_map"], t.get("to_pos")))

    # -- derived rules --
    def spell_users(self, s) -> list:
        """Vocations that can use a spell or rune (empty = everyone)."""
        if s.get("rune"):
            it = self.items.get(self.rune_item.get(s["id"], ""), {})
            return list(it.get("vocations", []))
        return list(s.get("vocations", []))

    def item_users(self, it) -> list:
        if it.get("vocations"):
            return list(it["vocations"])
        if it.get("type") == "weapon":
            cat = it.get("weapon", {}).get("category")
            return [v for v, d in self.vocations.items() if cat in d.get("weapon_categories", [])]
        if it.get("type") == "shield":
            return [v for v, d in self.vocations.items() if d.get("can_use_shield")]
        return []

    def voc_spells(self, vid) -> list:
        out = [s for s in self.spells.values() if not s.get("rune") and vid in s.get("vocations", [])]
        return sorted(out, key=lambda s: (s.get("level_req", 0), s["name"]))

    def route(self, start: str, goal: str) -> list:
        """Shortest chain of maps through portals (BFS)."""
        if start not in self.maps or goal not in self.maps:
            return []
        prev = {start: None}
        q = deque([start])
        while q:
            cur = q.popleft()
            if cur == goal:
                break
            for _, to, _ in self.links.get(cur, []):
                if to in self.maps and to not in prev:
                    prev[to] = cur
                    q.append(to)
        if goal not in prev:
            return []
        path, n = [], goal
        while n is not None:
            path.append(n)
            n = prev[n]
        return path[::-1]

    def xp_for_level(self, level: int) -> int:
        if level <= 1:
            return 0
        if self.combat.get("xp_curve") == "tibia":
            return 50 * ((level ** 3 - 6 * level ** 2 + 17 * level - 12) // 3)
        return int(self.combat["xp_curve_base"] * (level - 1) ** self.combat["xp_curve_exponent"])

    def loot_value(self, mid: str) -> float:
        lt = self.loot.get(self.monsters[mid].get("loot_table", ""), {})
        v = lt.get("gold_chance", 0) * sum(lt.get("gold", [0, 0])) / 2
        for e in lt.get("entries", []):
            it = self.items.get(e["item"], {})
            v += e.get("chance", 0) * (e.get("min", 1) + e.get("max", 1)) / 2 * it.get("value", 0)
        return v


def read_gd_const(path: str, name: str):
    """Reads a simple `const NAME := <literal>` from a GDScript file (int/float/dict of lists)."""
    try:
        with open(path, encoding="utf-8") as f:
            src = f.read()
    except OSError:
        return None
    m = re.search(r"const\s+" + name + r"\s*:?=\s*", src)
    if not m:
        return None
    rest = src[m.end():]
    if rest[:1] == "{":
        depth, i = 0, 0
        for i, ch in enumerate(rest):
            depth += ch == "{"
            depth -= ch == "}"
            if depth == 0:
                break
        body = rest[:i + 1]
        body = re.sub(r"#.*", "", body)
        body = re.sub(r",\s*}", "}", body)
        try:
            return json.loads(body)
        except ValueError:
            return None
    m2 = re.match(r"-?[0-9.]+", rest)
    return float(m2.group()) if m2 and "." in m2.group() else (int(m2.group()) if m2 else None)


# ---- tiny Markdown (for the owner's lore) -------------------------------------------------
def md_inline(s: str) -> str:
    s = esc(s)
    s = re.sub(r"`([^`]+)`", r"<code>\1</code>", s)
    s = re.sub(r"\*\*(.+?)\*\*", r"<strong>\1</strong>", s)
    s = re.sub(r"__(.+?)__", r"<strong>\1</strong>", s)
    s = re.sub(r"(?<![*\w])\*(?!\s)(.+?)(?<!\s)\*(?!\*)", r"<em>\1</em>", s)
    s = re.sub(r"(?<![\w])_(?!\s)(.+?)(?<!\s)_(?![\w])", r"<em>\1</em>", s)
    s = re.sub(r"\[([^\]]+)\]\((https?://[^)\s]+)\)", r'<a href="\2" rel="noopener">\1</a>', s)
    # links to other wiki pages (guides, docs/guides/): [text](@@/mapas/orc_fortress.html)
    s = re.sub(r"\[([^\]]+)\]\(@@/([a-z0-9_/#.-]+)\)", lambda m: f'<a href="{R}{m.group(2)}">{m.group(1)}</a>', s)
    return s


def markdown(text: str) -> str:
    out, para, lst, tbl = [], [], None, []

    def cells(row):
        return [c.strip() for c in row.strip().strip("|").split("|")]

    def flush():
        nonlocal para, lst, tbl
        if tbl:
            # a pipe table (the guides' level and schedule tables): header, then a --- row, then rows
            head = cells(tbl[0])
            rows = [cells(r) for r in tbl[1:] if not re.match(r"^\|?\s*:?-{3,}", r.strip())]
            th = "".join(f"<th>{md_inline(c)}</th>" for c in head)
            body = "".join("<tr>" + "".join(f"<td>{md_inline(c)}</td>" for c in r) + "</tr>" for r in rows)
            out.append(f'<div class="table-wrap"><table class="data"><thead><tr>{th}</tr></thead><tbody>{body}</tbody></table></div>')
            tbl = []
        if para:
            out.append("<p>" + md_inline(" ".join(para)) + "</p>")
            para = []
        if lst:
            tag, items = lst
            out.append(f"<{tag}>" + "".join(f"<li>{md_inline(i)}</li>" for i in items) + f"</{tag}>")
            lst = None

    for raw in text.splitlines():
        line = raw.rstrip()
        st = line.strip()
        if not st:
            flush()
            continue
        if st.startswith("|") and st.endswith("|"):
            if para or lst:
                flush()
            tbl.append(st)
            continue
        if tbl:
            flush()
        m = re.match(r"^!\[([^\]]*)\]\(([a-z0-9_/.-]+\.(?:png|webp|jpg))\)$", st)
        if m:                                       # a guide picture (docs/guides/img/...): a captioned figure
            flush()
            out.append(f'<figure class="shot"><a href="{R}img/guias/{m.group(2)}"><img src="{R}img/guias/{m.group(2)}" alt="{esc(m.group(1))}" loading="lazy"></a>'
                       f'<figcaption>{md_inline(m.group(1))}</figcaption></figure>')
            continue
        m = re.match(r"^(#{1,6})\s+(.*)$", st)
        if m:
            flush()
            n = len(m.group(1))
            out.append(f"<h{min(n + 1, 6)}>{md_inline(m.group(2))}</h{min(n + 1, 6)}>")
            continue
        if re.match(r"^(-{3,}|\*{3,}|_{3,})$", st):
            flush()
            out.append("<hr>")
            continue
        m = re.match(r"^([-*+])\s+(.*)$", st) or re.match(r"^(\d+)[.)]\s+(.*)$", st)
        if m:
            if para:
                flush()
            tag = "ol" if m.group(1).isdigit() else "ul"
            if lst and lst[0] != tag:
                flush()
            if not lst:
                lst = (tag, [])
            lst[1].append(m.group(2))
            continue
        if st.startswith(">"):
            flush()
            out.append("<blockquote>" + md_inline(st.lstrip("> ")) + "</blockquote>")
            continue
        if lst:
            flush()
        para.append(st)
    flush()
    return "\n".join(out)


# ---- site -------------------------------------------------------------------------------
class Site:
    def __init__(self, root: str, out: str, quiet: bool = False, copy_screens: bool = False):
        self.root, self.out, self.quiet = os.path.abspath(root), os.path.abspath(out), quiet
        self.d = Data(self.root)
        self.art = Art(os.path.join(self.root, "assets"))
        self.pages: "OrderedDict[str, tuple]" = OrderedDict()
        self.search: list = []
        self.warnings: list = []
        self.images: set = set()
        self.git = self._git_info()
        self.cfg = load_site_config()
        for mid in self.d.private_maps:
            self.log(f"mapa interno fora da wiki: {mid}")
        # The gallery's pictures (about 4 MB) are always copied: the game's own site serves wiki/
        # alone, so links back into docs/ would break there (2026-10-14).
        self.inside_repo = False

    def log(self, msg: str):
        if not self.quiet:
            print(msg)

    def warn(self, msg: str):
        self.warnings.append(msg)
        print("AVISO:", msg, file=sys.stderr)

    # -- git (optional: the wiki still builds without it) --
    def _git(self, *args) -> str:
        try:
            r = subprocess.run(["git", "-C", self.root, *args], capture_output=True, text=True, timeout=60)
            return r.stdout if r.returncode == 0 else ""
        except (OSError, subprocess.SubprocessError):
            return ""

    def _git_info(self) -> dict:
        info = {"commits": [], "decision_dates": {}, "tags": [], "head": "", "head_date": ""}
        log = self._git("log", "--no-merges", "--date=short", "--format=%h%x09%ad%x09%s")
        for line in log.splitlines():
            parts = line.split("\t", 2)
            if len(parts) == 3:
                info["commits"].append(tuple(parts))
        head = self._git("log", "-1", "--date=short", "--format=%h%x09%ad").strip().split("\t")
        if len(head) == 2:
            info["head"], info["head_date"] = head
        # first commit where each decision heading appeared
        patch = self._git("log", "--reverse", "--date=short", "--format=@@COMMIT %ad", "-p", "--diff-merges=first-parent", "--no-color",
                          "--", "docs/DECISIONS.md")
        date = ""
        for line in patch.splitlines():
            if line.startswith("@@COMMIT "):
                date = line[9:].strip()
            elif line.startswith("+## D-"):
                m = re.match(r"\+## (D-\d+)", line)
                if m and m.group(1) not in info["decision_dates"]:
                    info["decision_dates"][m.group(1)] = date
        info["lore_dates"] = {}
        added = self._git("log", "--reverse", "--diff-filter=A", "--date=short", "--format=@@COMMIT %ad", "--name-only", "--", "docs/lore")
        for line in added.splitlines():
            if line.startswith("@@COMMIT "):
                date = line[9:].strip()
            elif line.strip().startswith("docs/lore/"):
                info["lore_dates"].setdefault(os.path.basename(line.strip()), date)
        tags = self._git("tag", "-l", "--sort=-creatordate", "--format=%(refname:short)%09%(creatordate:short)%09%(subject)")
        for line in tags.splitlines():
            p = line.split("\t", 2)
            if len(p) >= 2:
                info["tags"].append((p[0], p[1], p[2] if len(p) > 2 else ""))
        return info

    # -- links and images --
    def a_monster(self, mid, icon=True) -> str:
        m = self.d.monsters.get(mid)
        if not m:
            return esc(mid)
        img = f'<img class="px" src="{R}img/criaturas/{mid}.png" width="32" height="32" alt="">' if icon else ""
        return f'<a class="inl" href="{R}criaturas/{mid}.html">{img}{esc(m["name"])}</a>'

    def a_item(self, iid, icon=True) -> str:
        it = self.d.items.get(iid)
        if not it:
            return esc(iid)
        rar = it.get("rarity", "common")
        img = f'<img class="px" src="{R}img/itens/{iid}.png" width="32" height="32" alt="">' if icon else ""
        return f'<a class="inl rn-{rar}" href="{R}itens/{iid}.html">{img}{esc(it["name"])}</a>'

    def a_spell(self, sid, icon=True) -> str:
        s = self.d.spells.get(sid)
        if not s:
            return esc(sid)
        img = f'<img class="px" src="{R}img/magias/{sid}.png" width="32" height="32" alt="">' if icon else ""
        return f'<a class="inl" href="{R}magias/{sid}.html">{img}{esc(s["name"])}</a>'

    def a_map(self, mid) -> str:
        m = self.d.maps.get(mid)
        return f'<a href="{R}mapas/{mid}.html">{esc(m["name"])}</a>' if m else esc(mid)

    def a_npc(self, nid, icon=True) -> str:
        n = self.d.npcs.get(nid)
        if not n:
            return esc(nid)
        img = f'<img class="px" src="{R}img/npcs/{nid}.png" width="32" height="32" alt="">' if icon else ""
        return f'<a class="inl" href="{R}npcs/{nid}.html">{img}{esc(n["name"])}</a>'

    def a_voc(self, vid) -> str:
        v = self.d.vocations.get(vid)
        return f'<a href="{R}vocacoes/{vid}.html">{esc(v["name"])}</a>' if v else esc(vid)

    def a_quest(self, qid) -> str:
        q = self.d.quests.get(qid)
        return f'<a href="{R}missoes/{qid}.html">{esc(q["name"])}</a>' if q else esc(qid)

    def vocs(self, lst) -> str:
        if not lst:
            return "Todas as vocações"
        return ", ".join(self.a_voc(v) for v in lst)

    def el(self, e) -> str:
        return f'<span class="el el-{esc(e)}">{esc(ELEMENTS.get(e, e))}</span>' if e else "—"

    def save_img(self, img: Image, rel: str):
        path = os.path.join(self.out, rel)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        write_png(img, path)
        self.images.add(rel)

    def save_gif(self, frames, delays, rel: str):
        path = os.path.join(self.out, rel)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        write_gif(frames, delays, path)
        self.images.add(rel)

    def copy_file(self, src: str, rel: str):
        path = os.path.join(self.out, rel)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        shutil.copyfile(src, path)
        self.images.add(rel)

    # -- pages --
    def add(self, path, title, body, section, kind=None, extra="", desc=""):
        if path in self.pages:
            raise ValueError(f"duplicate page {path}")
        self.pages[path] = (title, body, section, desc)
        if kind:
            self.search.append([title, path, kind, extra])

    def layout(self, path, title, body, section, desc) -> str:
        depth = path.count("/")
        prefix = "../" * depth
        nav = self.nav_html(section)
        sec_title = dict(SECTIONS).get(section, "")
        if path == "index.html":
            full_title = "Strings Wiki — MMORPG 2D"
        elif path == section or not sec_title:
            full_title = f"{title} | Strings Wiki"
        else:
            full_title = f"{title} — {sec_title} | Strings Wiki"
        if not desc or len(desc) < 25:
            desc = (f"{title}: {sec_title.lower()} de Strings, MMORPG 2D em pixel art. Dados tirados do próprio jogo."
                    if sec_title and path != section else f"{title} — wiki oficial de Strings, MMORPG 2D em pixel art.")
        site = self.cfg["site_url"]
        og_img = f"{site}/img/ui/og.png" if site else f"{R}img/ui/og.png"
        og = (f'<meta property="og:type" content="{"website" if path == "index.html" else "article"}">\n'
              f'<meta property="og:site_name" content="Strings Wiki">\n'
              f'<meta property="og:title" content="{esc(full_title)}">\n'
              f'<meta property="og:description" content="{esc(desc)}">\n'
              f'<meta property="og:image" content="{og_img}">\n'
              f'<meta name="twitter:card" content="summary_large_image">')
        if site:
            url = site + "/" + ("" if path == "index.html" else path)
            og += f'\n<meta property="og:url" content="{url}">\n<link rel="canonical" href="{url}">'
        crumbs = ""
        if path != "index.html":
            crumbs = f'<div class="crumbs"><a href="{R}index.html">Início</a>'
            if section != path and section != "index.html":
                crumbs += f' › <a href="{R}{section}">{esc(sec_title)}</a>'
            crumbs += f" › {esc(title)}</div>"
        home = self.cfg["home_url"] or f"{R}../index.html"
        to_site = f'<a class="to-site" href="{esc(home)}">← Voltar ao site</a>'
        foot_site = f'<p><a href="{esc(home)}">Site oficial de Strings</a></p>'
        ver = ""
        if self.git["head"]:
            ver = f' · Dados atualizados em {esc(self.data_date())} · Build {esc(self.git["head"])}'
        page = f"""<!doctype html>
<html lang="pt-BR" data-root="{prefix}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{esc(full_title)}</title>
<meta name="description" content="{esc(desc)}">
{og}
<script>document.documentElement.classList.add("js")</script>
<link rel="icon" href="{R}img/ui/icon.png">
<link rel="preconnect" href="https://fonts.googleapis.com">
<link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Alegreya+Sans:ital,wght@0,400;0,500;0,700;1,400&family=Pixelify+Sans:wght@400;500;600&display=swap">
<link rel="stylesheet" href="{R}css/style.css">
</head>
<body>
<header class="top"><div class="top-inner">
<a class="brand" href="{R}index.html"><img class="px" src="{R}img/ui/icon.png" alt="" width="32" height="32"><span>Strings <small>Wiki</small></span></a>
<div class="search"><input id="q" type="search" placeholder="Buscar criatura, item, magia, mapa…" autocomplete="off" aria-label="Buscar na wiki"><div id="q-results" class="search-results"></div></div>
{to_site}</div>
{nav}
</header>
<main>
{crumbs}
{body}
</main>
<footer><p>Strings Wiki{ver}</p>{foot_site}
<p class="small">Nomes de itens, criaturas, magias, mapas e NPCs aparecem exatamente como no jogo.</p></footer>
<script src="{R}js/search-index.js"></script>
<script src="{R}js/wiki.js"></script>
</body>
</html>
"""
        return page.replace(R, prefix)

    # ================================================================ build
    def build(self) -> dict:
        if os.path.isdir(self.out):
            # only clear what we generate (never delete unrelated files)
            for sub in ("css", "js", "img", "historia", "vocacoes", "magias", "criaturas", "chefes", "itens",
                        "mapas", "npcs", "missoes", "sistemas", "mecanicas", "screens"):
                shutil.rmtree(os.path.join(self.out, sub), ignore_errors=True)
            for fn in os.listdir(self.out):
                if fn.endswith(".html"):
                    os.remove(os.path.join(self.out, fn))
        os.makedirs(self.out, exist_ok=True)
        self.copy_file(os.path.join(HERE, "static", "style.css"), "css/style.css")
        self.copy_file(os.path.join(HERE, "static", "wiki.js"), "js/wiki.js")
        self.copy_file(os.path.join(self.root, "assets", "ui", "icon.png"), "img/ui/icon.png")
        self.copy_file(os.path.join(self.root, "assets", "ui", "login_bg.png"), "img/ui/og.png")
        self.log("imagens…")
        self.make_images()
        self.log("páginas…")
        self.page_monsters()
        self.page_bosses()
        self.page_items()
        self.page_spells()
        self.page_vocations()
        self.page_maps()
        self.page_npcs()
        self.page_quests()
        self.page_systems()
        self.page_mechanics()
        self.page_lore()
        self.page_guides()
        self.page_changelog()
        self.page_screens()
        self.page_play()
        self.page_home()
        for path, (title, body, section, desc) in self.pages.items():
            full = os.path.join(self.out, path)
            os.makedirs(os.path.dirname(full), exist_ok=True)
            with open(full, "w", encoding="utf-8", newline="\n") as f:
                f.write(self.layout(path, title, body, section, desc))
        with open(os.path.join(self.out, "js", "search-index.js"), "w", encoding="utf-8", newline="\n") as f:
            f.write("window.WIKI_INDEX = " + json.dumps(self.search, ensure_ascii=False, separators=(",", ":")) + ";\n")
        for marker in (".nojekyll", ".gdignore"):          # Pages: no Jekyll; Godot: do not import the wiki's PNGs
            with open(os.path.join(self.out, marker), "w") as f:
                f.write("")
        stats = {
            "pages": len(self.pages), "monsters": len(self.d.monsters), "items": len(self.d.items),
            "spells": len(self.d.spells), "maps": len(self.d.maps), "npcs": len(self.d.npcs),
            "quests": len(self.d.quests), "vocations": len(self.d.vocations), "images": len(self.images),
            "warnings": len(self.warnings),
        }
        self.log("pronto: " + ", ".join(f"{k}={v}" for k, v in stats.items()))
        return stats

    # ================================================================ images
    def sheet_frames(self, sheet: Image) -> list:
        n = max(1, sheet.w // sheet.h)
        return [sheet.crop(i * sheet.h, 0, sheet.h, sheet.h) for i in range(n)]

    def anim(self, frames: list, seq: list, frame_ms: int, scale: int, rel: str):
        seq = [f for f in seq if f < len(frames)] or [0]
        # merge repeated frames into longer delays
        out, delays = [], []
        for f in seq:
            if out and out[-1] is frames[f]:
                delays[-1] += frame_ms
            else:
                out.append(frames[f])
                delays.append(frame_ms)
        self.save_gif([fr.scaled(scale) for fr in out], delays, rel)

    def make_images(self):
        d, art = self.d, self.art
        spr = d.sprites.get("sprites", {})
        default = d.sprites.get("default", {})
        for mid, m in d.monsters.items():
            sheet = art.get("monsters", m.get("sprite", mid))
            if not sheet:
                self.warn(f"criatura {mid} sem sprite em assets/monsters")
                sheet = Image(16, 16, fill=(120, 40, 120, 255))
            fr = self.sheet_frames(sheet)
            t = spr.get(m.get("sprite", mid), default)
            scale = 4 if sheet.h <= 16 else 3
            self.save_img(fr[0], f"img/criaturas/{mid}.png")
            self.anim(fr, t.get("idle_frames", [0]), int(t.get("frame_ms", 150)), scale, f"img/criaturas/{mid}_idle.gif")
            self.anim(fr, t.get("walk_frames", [1, 2]), int(t.get("frame_ms", 150)), scale, f"img/criaturas/{mid}_walk.gif")
            if len(fr) > 6:
                self.save_img(fr[6].scaled(scale), f"img/criaturas/{mid}_attack.png")
            corpse = art.get("effects", f"corpse_{mid}")
            if corpse:
                self.save_img(corpse.scaled(scale if corpse.h <= 16 else 3), f"img/criaturas/{mid}_corpse.png")
        for iid, it in d.items.items():
            icon = art.get("items", iid)
            if not icon:
                self.warn(f"item {iid} sem ícone em assets/items")
                icon = Image(16, 16, fill=(120, 40, 120, 255))
            self.save_img(icon, f"img/itens/{iid}.png")
            for pile in it.get("stack_icons", {}).values():       # coin piles (D-060)
                pic = art.get("items", pile)
                if pic:
                    self.save_img(pic, f"img/itens/{pile}.png")
        for sid, s in d.spells.items():
            icon = art.get("skills", sid)
            if not icon and s.get("rune"):
                icon = art.get("items", d.rune_item.get(sid, ""))
            if not icon and s.get("type") == "conjure":
                icon = art.get("items", s["conjure"]["item"])
            if not icon:
                self.warn(f"magia {sid} sem ícone em assets/skills")
                icon = Image(16, 16, fill=(120, 40, 120, 255))
            self.save_img(icon, f"img/magias/{sid}.png")
        for nid, n in d.npcs.items():
            sheet = art.get("npcs", n.get("sprite", nid))
            if not sheet:
                self.warn(f"NPC {nid} sem sprite")
                continue
            fr = self.sheet_frames(sheet)
            self.save_img(fr[0], f"img/npcs/{nid}.png")
            self.anim(fr, [1, 0, 2, 0], 150, 4, f"img/npcs/{nid}_walk.gif")
        for vid, v in d.vocations.items():
            sheet = art.get("characters", v.get("sprite", vid))
            if not sheet:
                continue
            fr = self.sheet_frames(sheet)
            t = spr.get(v.get("sprite", vid), default)
            self.save_img(fr[0], f"img/vocacoes/{vid}.png")
            self.save_img(fr[0].scaled(4), f"img/vocacoes/{vid}_4x.png")
            self.anim(fr, t.get("walk_frames", [1, 2]), int(t.get("frame_ms", 150)), 4, f"img/vocacoes/{vid}_walk.gif")
            if len(fr) >= 8:
                self.anim(fr, [0] + t.get("attack_frames", [4, 5]) + [0], int(t.get("pose_ms", 80)) * 2, 4,
                          f"img/vocacoes/{vid}_attack.gif")
                self.anim(fr, [0] + t.get("cast_frames", [6, 7]) + [0], int(t.get("pose_ms", 80)) * 2, 4,
                          f"img/vocacoes/{vid}_cast.gif")
        for o in d.outfits.get("outfits", []):            # outfits (D-071; one complete look each, D-091)
            for suffix in ("",):
                sid = o["sprite"] + suffix
                sheet = art.get("characters", sid)
                if not sheet:
                    continue
                fr = self.sheet_frames(sheet)
                t = spr.get(sid, spr.get("warrior", default))
                self.anim(fr, t.get("walk_frames", [1, 2]), int(t.get("frame_ms", 150)), 4, f"img/outfits/{o['id']}{suffix}_walk.gif")
        for f in ("field_fire", "field_energy", "field_venom"):
            sheet = art.get("effects", f)
            if sheet:
                self.save_img(sheet.crop(0, 0, sheet.h, sheet.h).scaled(3), f"img/campos/{f}.png")
        for f in ("arcane_barrier", "bramble_growth", "training_dummy", "training_statue", "depot"):
            o = art.get("objects", f)
            if o:
                self.save_img(o.scaled(2), f"img/objetos/{f}.png")
        npc_defs = dict(d.npcs)
        self.map_px = {}
        for mid, m in d.maps.items():
            img = render_map(m, d.tiles, art, npc_defs)
            self.map_px[mid] = (img.w, img.h)
            self.save_img(img, f"img/mapas/{mid}.png")
        bg = os.path.join(self.root, "assets", "ui", "login_bg.png")
        if os.path.isfile(bg):
            self.copy_file(bg, "img/ui/login_bg.png")

    # ================================================================ widgets
    def crop(self, mid, cx, cy, radius=None, cw=20, ch=13, caption="") -> str:
        """Mini map: a window of the map render with the spot marked (no extra image files)."""
        m = self.d.maps[mid]
        W, H = int(m["width"]) * TS, int(m["height"]) * TS
        w, h = min(cw * TS, W), min(ch * TS, H)
        px, py = cx * TS + TS // 2, cy * TS + TS // 2
        left = max(0, min(px - w // 2, W - w))
        top = max(0, min(py - h // 2, H - h))
        mark = ""
        if radius is not None:
            rr = radius * TS + TS // 2
            mark = (f'<span class="ring" style="left:{px - left - rr}px;top:{py - top - rr}px;'
                    f'width:{2 * rr}px;height:{2 * rr}px"></span>')
        mark += f'<span class="dot" style="left:{px - left}px;top:{py - top}px"></span>'
        style = (f"width:{w}px;height:{h}px;background-image:url('{R}img/mapas/{mid}.png');"
                 f"background-position:-{left}px -{top}px")
        cap = f"<figcaption>{caption}</figcaption>" if caption else ""
        return f'<figure><div class="crop" style="{style}" role="img" aria-label="Mini mapa">{mark}</div>{cap}</figure>'

    def area_grid(self, name, element="", show_caster=True) -> str:
        a = self.d.areas.get(name)
        if not a:
            return ""
        grid = a["grid"]
        front = a.get("front", False)
        rows = [list(r) for r in grid]
        cols = max(len(r) for r in rows)
        if front and show_caster:
            anchor_c = next((c for r in rows for c, v in enumerate(r) if v == 3), cols // 2)
            if name.startswith("DIAG_"):
                rows = [r + [0] for r in rows] + [[0] * (cols + 1)]
                rows[-1][cols] = 4
                cols += 1
            else:
                rows.append([4 if c == anchor_c else 0 for c in range(cols)])
        cells = []
        for r in rows:
            for c in range(cols):
                v = r[c] if c < len(r) else 0
                cls = {0: "", 1: "hit", 3: "hit anchor" if front else "hit target", 4: "caster"}.get(v, "")
                cells.append(f'<span class="{cls}"></span>' if cls else "<span></span>")
        return (f'<div class="area el-{esc(element)}" style="grid-template-columns:repeat({cols},auto)" '
                f'role="img" aria-label="Área {esc(name)}">{"".join(cells)}</div>')

    def square_area(self, radius, element="") -> str:
        n = 2 * radius + 1
        cells = "".join('<span class="hit target"></span>' if (x == radius and y == radius) else '<span class="hit"></span>'
                        for y in range(n) for x in range(n))
        return f'<div class="area el-{esc(element)}" style="grid-template-columns:repeat({n},auto)">{cells}</div>'

    def elbars(self, res: dict) -> str:
        rows = []
        for e, name in ELEMENTS.items():
            v = float(res.get(e, 0.0))
            if v >= 1.0:
                fill, cls, txt = '<i class="fill imm"></i>', "imm", "Imune"
            elif v < 0:
                fill = f'<i class="fill weak" style="width:{min(50, -v * 50):.1f}%"></i>'
                cls, txt = "weak", f"Fraqueza · recebe {fpct(1 - v)}"
            elif v > 0:
                fill = f'<i class="fill res" style="width:{min(50, v * 50):.1f}%"></i>'
                cls, txt = "res", f"Resiste · recebe {fpct(1 - v)}"
            else:
                fill, cls, txt = "", "neutral", "Normal · 100%"
            rows.append(f'<span class="lab">{self.el(e)}</span><span class="track">{fill}</span>'
                        f'<span class="val {cls}">{txt}</span>')
        legend = ('<div class="legend"><span><i style="background:#d9442e"></i>fraqueza (mais dano)</span>'
                  '<span><i style="background:#4f9ad9"></i>resistência (menos dano)</span>'
                  '<span><i style="background:#f2b84d"></i>imune (nenhum dano)</span></div>')
        return f'<div class="elbars">{"".join(rows)}</div>{legend}'

    def table(self, head: list, rows: list, tid="", cls="data") -> str:
        th = "".join(h if h.startswith("<th") else f"<th>{h}</th>" for h in head)
        body = "".join(r if r.startswith("<tr") else f"<tr>{r}</tr>" for r in rows)
        idattr = f' id="{tid}"' if tid else ""
        return f'<div class="table-wrap"><table class="{cls}"{idattr}><thead><tr>{th}</tr></thead><tbody>{body}</tbody></table></div>'

    def kv(self, pairs) -> str:
        rows = "".join(f"<tr><th>{k}</th><td>{v}</td></tr>" for k, v in pairs if v not in (None, ""))
        return f'<table class="kv">{rows}</table>' if rows else ""

    def select(self, key, label, options) -> str:
        opts = '<option value="">Todos</option>' + "".join(f'<option value="{esc(v)}">{esc(t)}</option>' for v, t in options)
        return f'<label>{esc(label)}<select data-key="{esc(key)}">{opts}</select></label>'

    def ingame(self, text, label="Texto no jogo") -> str:
        return f'<blockquote class="ingame" data-label="{esc(label)}" lang="en">{esc(text)}</blockquote>'

    def described(self, kind, oid, text, label) -> str:
        """An in-game description: the pt-BR translation (descriptions_pt.json) with the game's own
        English text under it. Without a translation (or an outdated one) the game's text is shown."""
        if not text:
            return ""
        tr = self.d.desc_pt.get(kind, {}).get(oid)
        if not tr:
            return self.ingame(text, label)
        if tr[0] != text:
            self.warn(f"tradução desatualizada em descriptions_pt.json: {kind}/{oid}")
            return self.ingame(text, label)
        return (f'<blockquote class="ingame" data-label="{esc(label)}" lang="pt-BR">{esc(tr[1])}'
                f'<span class="orig" lang="en">No jogo: {esc(text)}</span></blockquote>')

    def spoiler(self, what, body, hint="") -> str:
        """Spoiler block (no script): closed by default, opens with a click or tap."""
        h = f'<span class="sp-hint">{esc(hint)}</span>' if hint else ""
        return (f'<details class="spoiler"><summary><span class="sp-badge">⚠ Spoiler</span> '
                f'<span class="sp-what">Mostrar {esc(what)}</span>{h}</summary><div class="sp-body">{body}</div></details>')

    def nav_html(self, section) -> str:
        groups = []
        for gname, links in NAV:
            li = "".join(f'<li><a href="{R}{p}"{" class=cur" if p == section else ""}>{esc(t)}</a></li>' for p, t in links)
            groups.append(f'<div class="ng"><span class="ng-t">{esc(gname)}</span><ul>{li}</ul></div>')
        return ('<nav class="sections" aria-label="Seções"><div class="nav-inner">'
                '<button class="nav-toggle" type="button" aria-expanded="false" aria-controls="nav-groups">☰ Menu</button>'
                f'<div class="ngroups" id="nav-groups">{"".join(groups)}</div></div></nav>')

    def data_date(self) -> str:
        d = self.git.get("head_date") or ""
        return "/".join(reversed(d.split("-"))) if d else ""

    # ================================================================ creatures
    def fields_walked(self, m) -> tuple:
        res = m.get("resistances", {})
        walks = set(m.get("walks_on_fields", []))
        yes, no = [], []
        for e, fname in FIELD_OF.items():
            if e in walks or float(res.get(e, 0)) >= 1.0:
                yes.append((e, fname, "imune" if float(res.get(e, 0)) >= 1.0 else "atravessa"))
            else:
                no.append((e, fname))
        return yes, no

    def bestiary_classes(self) -> dict:
        c = read_gd_const(os.path.join(self.root, "server", "scripts", "bestiary", "bestiary_service.gd"), "CLASSES")
        if not isinstance(c, dict):
            self.warn("não consegui ler BestiaryService.CLASSES; usando valores padrão")
            c = {"harmless": {"stages": [5, 25, 50], "charms": 1}, "easy": {"stages": [10, 50, 150], "charms": 5},
                 "medium": {"stages": [10, 75, 250], "charms": 15}, "hard": {"stages": [25, 150, 500], "charms": 25},
                 "boss": {"stages": [1, 3, 5], "charms": 50}}
        return c

    def monster_class(self, m) -> str:
        return m.get("bestiary_class") or ("boss" if m.get("is_boss") else "easy")

    def loot_table_html(self, mid) -> str:
        d = self.d
        lt = d.loot.get(d.monsters[mid].get("loot_table", ""), {})
        rows = []
        g = lt.get("gold", [0, 0])
        if lt.get("gold_chance", 0) > 0 and g[1] > 0:
            rows.append(f'<td>Moedas de ouro</td><td class="num" data-v="{lt["gold_chance"]}">{fpct(lt["gold_chance"])}</td>'
                        f'<td class="num">{frange(g[0], g[1])}</td><td class="num">—</td>')
        for e in sorted(lt.get("entries", []), key=lambda e: -e.get("chance", 0)):
            it = d.items.get(e["item"], {})
            rows.append(f'<td>{self.a_item(e["item"])}</td><td class="num" data-v="{e.get("chance", 0)}">{fpct(e.get("chance", 0))}</td>'
                        f'<td class="num">{frange(e.get("min", 1), e.get("max", 1))}</td><td class="num">{fnum(it.get("value", 0))}</td>')
        if not rows:
            return '<p class="muted">Esta criatura não deixa espólio.</p>'
        t = self.table(['<th data-sort="text">Item</th>', '<th class="num" data-sort="num">Chance</th>',
                        '<th class="num">Quantidade</th>', '<th class="num" data-sort="num">Valor (NPC paga)</th>'], rows)
        return t + f'<p class="small muted">Valor médio por abate (ouro + itens vendidos a NPCs): <strong>{fnum(round(d.loot_value(mid)))}</strong> de ouro.</p>'

    def spawn_html(self, mid) -> str:
        d = self.d
        by_map = OrderedDict()
        for map_id, sp in d.spawns.get(mid, []):
            by_map.setdefault(map_id, []).append(sp)
        if not by_map:
            return '<p class="muted">Esta criatura não aparece em nenhum mapa por enquanto.</p>'
        out = []
        for map_id, sps in by_map.items():
            total = sum(int(s.get("count", 1)) for s in sps)
            out.append(f'<h3>{self.a_map(map_id)} <span class="small muted">· {plural(len(sps), "ponto", "pontos")}, {plural(total, "criatura", "criaturas")}</span></h3>')
            crops = []
            for s in sps:
                cx, cy = s["center"]
                if s.get("lever") and s["lever"].get("closed"):
                    out.append('<p class="note">Em breve: este chefe aguarda a sua própria masmorra, com missões, enigmas e uma nova '
                               'sala da alavanca (como a Fortaleza Orc). Por enquanto não há como enfrentá-lo.</p>')
                    continue
                if s.get("lever"):
                    b = s["lever"]
                    lx, ly = b["lever"]
                    cfg = d.bosses_cfg
                    out.append(f'<p>Só se entra pela <strong>alavanca</strong> em {self.a_map(b["lever_map"])} ({lx}, {ly}): '
                               f'até 5 jogadores sobem nas placas numeradas e quem está na placa 1 puxa. Todos entram juntos e o chefe '
                               f'aparece. Depois de entrar, cada jogador espera {cfg.get("cooldown_hours", 20)} h para puxar essa alavanca de novo; '
                               f'a sala recebe um grupo por vez, por até {cfg.get("room_minutes", 30)} minutos.</p>')
                    crops.append(self.crop(b["lever_map"], lx, ly, 3, caption="A alavanca e as 5 placas"))
                    continue
                cap = (f'{s.get("count", 1)}× em ({cx}, {cy}), raio {s.get("radius", 0)} · '
                       f'renasce em {fms(int(s.get("respawn_seconds", 0)) * 1000)}')
                crops.append(self.crop(map_id, cx, cy, int(s.get("radius", 0)), caption=cap))
            out.append(f'<div class="crops">{"".join(crops)}</div>')
        return "".join(out)

    def page_monsters(self):
        d = self.d
        classes = self.bestiary_classes()
        pstep = d.combat.get("player_step_ms", 250)
        for mid, m in d.monsters.items():
            cls = self.monster_class(m)
            bc = classes.get(cls, classes.get("easy"))
            atk = m.get("attack", [0, 0])
            rng = int(m.get("attack_range", 1))
            speed = 1000 / max(1, m.get("step_ms", 400))
            show = [f'<figure><img class="px" src="{R}img/criaturas/{mid}_idle.gif" alt="{esc(m["name"])} parado"><figcaption>parado</figcaption></figure>',
                    f'<figure><img class="px" src="{R}img/criaturas/{mid}_walk.gif" alt="{esc(m["name"])} andando"><figcaption>andando</figcaption></figure>']
            if f"img/criaturas/{mid}_attack.png" in self.images:
                show.append(f'<figure><img class="px" src="{R}img/criaturas/{mid}_attack.png" alt=""><figcaption>atacando</figcaption></figure>')
            if f"img/criaturas/{mid}_corpse.png" in self.images:
                show.append(f'<figure><img class="px" src="{R}img/criaturas/{mid}_corpse.png" alt=""><figcaption>corpo</figcaption></figure>')
            basic = [
                ("Vida (HP)", f'<strong>{fnum(m["hp"])}</strong>'),
                ("Experiência", f'<strong>{fnum(m["xp"])}</strong> <span class="muted small">({fnum(m["xp"] / max(1, m["hp"]), 2)} XP por ponto de vida)</span>'),
                ("Classe no bestiário", CLASS_PT.get(cls, cls)),
            ]
            stats = [
                ("Velocidade", f'{fnum(round(speed, 2), 2)} SQM/s <span class="muted small">(um passo a cada {fms(m.get("step_ms", 0))}; jogador: {fnum(round(1000 / pstep, 2), 2)} SQM/s)</span>'),
                ("Ataque", f'{frange(atk[0], atk[1])} de dano {self.el(m.get("attack_element", "physical"))} '
                           f'{"corpo a corpo" if rng <= 1 else f"à distância ({rng} SQM)"}, a cada {fms(m.get("attack_interval_ms", 2000))}'),
                ("Defesa / Armadura", f'{m.get("defense", 0)} / {m.get("armor", 0)} <span class="muted small">(reduzem só dano físico)</span>'),
                ("Percepção", f'nota você a {m.get("aggro_radius", 0)} SQM e desiste a {m.get("leash_radius", 0)} SQM do ponto de origem'),
                ("Tamanho", f'{m.get("size", 16)}×{m.get("size", 16)} pixels (ocupa 1 SQM)'),
            ]
            abil = ""
            if m.get("abilities"):
                items = []
                for a in m["abilities"]:
                    items.append(f'<div class="cols"><div><h3>{esc(a.get("name", a.get("type")))}</h3>'
                                 f'<p>Ataque em área ao redor de si: {frange(*a.get("damage", [0, 0]))} de dano {self.el(a.get("element", "physical"))} '
                                 f'em todos os jogadores a até {a.get("radius", 1)} SQM, a cada {fms(a.get("interval_ms", 0))}. '
                                 f'Quem está numa zona de proteção não é atingido.</p></div>'
                                 f'<div>{self.square_area(int(a.get("radius", 1)), a.get("element", "physical"))}</div></div>')
                abil = '<h3>Habilidades</h3>' + "".join(items)
            yes, no = self.fields_walked(m)
            fields = "<p>"
            if yes:
                fields += "Entra em campos de " + ", ".join(f'<strong>{f}</strong> ({why})' for _, f, why in yes) + ". "
            if no:
                fields += "Desvia de campos de " + ", ".join(f for _, f in no) + " (a menos que esteja preso e sendo atacado)."
            fields += f' <a href="{R}mecanicas/index.html#campos">Regras dos campos</a></p>'
            stage_rows = [f'<td>Estágio {i + 1}</td><td class="num">{fnum(k)}</td><td>{t}</td>'
                          for i, (k, t) in enumerate(zip(bc["stages"], ["atributos", "elementos (fraquezas e resistências)", "espólio e onde vive"]))]
            best = (f'{self.table(["Estágio", "<th class=num>Abates</th>", "Revela"], stage_rows)}'
                    f'<p>Completar o bestiário desta criatura dá <strong>{bc["charms"]}</strong> pontos de charm.</p>')
            boss_link = ""
            if m.get("is_boss"):
                boss_link = f'<p class="note">Este é um chefe. Veja a <a href="{R}chefes/{mid}.html">página do chefe</a> com mecânicas e estratégia.</p>'
            maps = sorted({mp for mp, _ in d.spawns.get(mid, [])}, key=list(d.maps).index)
            stg = bc["stages"]
            sp_stats = self.spoiler("atributos", f'{self.kv(stats)}{abil}', f'estágio 1 do bestiário · {fnum(stg[0])} abates')
            sp_elem = self.spoiler("elementos e resistências",
                                   '<p class="small muted">Quanto dano cada elemento causa nesta criatura. O dano final é multiplicado pelo valor mostrado.</p>'
                                   f'{self.elbars(m.get("resistances", {}))}<h3>Campos</h3>{fields}', f'estágio 2 · {fnum(stg[1])} abates')
            sp_loot = self.spoiler("loot e habitat", f'<h3>Espólio</h3>{self.loot_table_html(mid)}<h3>Onde encontrar</h3>{self.spawn_html(mid)}',
                                   f'estágio 3 · {fnum(stg[2])} abates')
            body = f"""<h1>{esc(m['name'])} {'<span class="tag boss">Chefe</span>' if m.get('is_boss') else ''}<span class="tag">{esc(CLASS_PT.get(cls, cls))}</span></h1>
{boss_link}
<div class="cols side"><div><div class="showcase">{''.join(show)}</div>{self.described('monsters', mid, m.get('description', ''), 'Texto do bestiário')}</div>
<section class="frame"><h2>Informações básicas</h2>{self.kv(basic)}</section></div>
<section class="frame spoilers"><h2>Spoiler — Bestiário</h2>
<p class="small muted">No jogo, o Bestiário revela estes dados aos poucos, conforme você abate a criatura. Aqui eles estão todos disponíveis: abra só o que quiser ver.</p>
{sp_stats}{sp_elem}{sp_loot}</section>
<section class="frame"><h2>Bestiário</h2>{best}</section>"""
            weak = " ".join(e for e, v in m.get("resistances", {}).items() if float(v) < 0)
            self.add(f"criaturas/{mid}.html", m["name"], body, "criaturas/index.html", "Criatura",
                     " ".join([CLASS_PT.get(cls, ""), " ".join(d.maps[x]["name"] for x in maps)]),
                     f'{m["name"]}: {m["hp"]} HP, {m["xp"]} XP.')
        # index
        rows = []
        for mid, m in d.monsters.items():
            cls = self.monster_class(m)
            res = m.get("resistances", {})
            weak = [e for e in ELEMENTS if float(res.get(e, 0)) < 0]
            maps = []
            for mp, _ in d.spawns.get(mid, []):
                if mp not in maps:
                    maps.append(mp)
            best_weak = sorted(weak, key=lambda e: float(res.get(e, 0)))
            rows.append(
                f'<tr data-map="{" ".join(maps)}" data-class="{cls}" data-weak="{" ".join(weak)}" data-hp="{m["hp"]}" data-xp="{m["xp"]}">'
                f'<td>{self.a_monster(mid)}</td><td data-v="{list(CLASS_PT).index(cls) if cls in CLASS_PT else 9}">{esc(CLASS_PT.get(cls, cls))}</td>'
                f'<td class="num">{fnum(m["hp"])}</td><td class="num">{fnum(m["xp"])}</td>'
                f'<td>{" ".join(self.el(e) for e in best_weak[:3]) or "—"}</td>'
                f'<td>{", ".join(self.a_map(x) for x in maps) or "—"}</td></tr>')
        filt = ('<div class="filters" data-for="tbl-criaturas">'
                + self.select("map", "Mapa", [(k, v["name"]) for k, v in d.maps.items() if d.map_monsters.get(k)])
                + self.select("class", "Classe", list(CLASS_PT.items()))
                + self.select("weak", "Fraca contra", list(ELEMENTS.items()))
                + '<label>HP mín.<input type="number" data-min="hp" min="0"></label><label>HP máx.<input type="number" data-max="hp" min="0"></label>'
                + '<label>XP mín.<input type="number" data-min="xp" min="0"></label><label>XP máx.<input type="number" data-max="xp" min="0"></label>'
                + '<label>Nome<input type="search" data-text="1"></label><button type="reset">Limpar</button><span class="count"></span></div>')
        head = ['<th data-sort="text">Criatura</th>', '<th data-sort="num">Classe</th>', '<th class="num" data-sort="num">HP</th>',
                '<th class="num" data-sort="num">XP</th>', "Fraquezas", "Onde"]
        body = (f'<h1>Criaturas</h1><p class="lead">O bestiário completo: {len(d.monsters)} criaturas, com atributos, elementos, espólio e locais. '
                f'Clique no cabeçalho de uma coluna para ordenar. As criaturas não têm nível: use a vida (HP) e a experiência (XP) para comparar a dificuldade.</p>'
                f'{filt}{self.table(head, rows, "tbl-criaturas")}')
        self.add("criaturas/index.html", "Criaturas", body, "criaturas/index.html", desc="Bestiário de Strings.")

    def boss_rules_html(self) -> str:
        cfg = self.d.bosses_cfg
        return (f'<ul><li><strong>Só pela alavanca:</strong> cada chefe tem uma alavanca com <strong>5 placas numeradas</strong> no chão, '
                f'numa área segura (zona de proteção, sem monstros). Até 5 jogadores sobem nas placas e quem está na <strong>placa 1</strong>, '
                f'ao lado da alavanca, a puxa. Todos entram juntos e o chefe aparece.</li>'
                f'<li><strong>Uma vez a cada {cfg.get("cooldown_hours", 20)} horas:</strong> quem entra espera {cfg.get("cooldown_hours", 20)} h para puxar a alavanca daquele chefe de novo. '
                f'Se alguém nas placas ainda estiver esperando, ninguém entra.</li>'
                f'<li><strong>Um grupo por vez:</strong> com alguém lá dentro a alavanca não funciona. A sala dura até {cfg.get("room_minutes", 30)} minutos; '
                f'depois o grupo volta para a alavanca. O portal da sala também leva de volta.</li>'
                f'<li><strong>Na sala:</strong> o chefe segue quem luta com ele. Se ninguém mais lutar (todos saírem ou morrerem), ele volta ao seu lugar e recupera a vida.</li></ul>')

    def bosstiary_html(self) -> str:
        st = self.d.bosses_cfg.get("stages", [])
        rows = ["<tr><td class=num>%d</td><td class=num>+%d%%</td></tr>" % (int(k), int(b)) for k, b in st]
        return ('<p>O <strong>Bosstiary</strong> (botão <em>Bosses</em> no PC ou Menu → Bosstiary) mostra os chefes que você já viu e matou, '
                'quantas vezes, o bônus de espólio e quanto falta para poder puxar a alavanca de novo. Chefes que você nunca enfrentou aparecem como '
                '“???”, só com a região da alavanca. Cada vitória contra um chefe aumenta a chance de drop dos itens <strong>desse</strong> chefe:</p>'
                + self.table(['Vitórias', 'Bônus de drop'], rows))

    def page_bosses(self):
        d = self.d
        bosses = [mid for mid, m in d.monsters.items() if m.get("is_boss")]
        cards = []
        for mid in bosses:
            m = d.monsters[mid]
            res = m.get("resistances", {})
            weak = sorted([e for e in ELEMENTS if float(res.get(e, 0)) < 0], key=lambda e: float(res.get(e, 0)))
            strong = [e for e in ELEMENTS if float(res.get(e, 0)) > 0]
            abil = m.get("abilities", [])
            atk = m.get("attack", [0, 0])
            spells_vs = []
            for e in weak[:2]:
                ss = [s for s in d.spells.values() if s.get("element") == e and s.get("group") == "attack"]
                if ss:
                    spells_vs.append(f'<li>{self.el(e)} ({fpct(-float(res[e]), True)} de dano): '
                                     + ", ".join(self.a_spell(s["id"], icon=False) for s in ss[:8]) + "</li>")
            mech = [f'<li><strong>Ataque básico</strong>: até {fnum(atk[1])} de dano {self.el(m.get("attack_element", "physical"))} '
                    f'{"corpo a corpo" if int(m.get("attack_range", 1)) <= 1 else "à distância"}, a cada {fms(m.get("attack_interval_ms", 2000))}.</li>']
            for a in abil:
                mech.append(f'<li><strong>{esc(a.get("name", "Área"))}</strong>: {frange(*a.get("damage", [0, 0]))} de dano '
                            f'{self.el(a.get("element", "physical"))} em todos a até {a.get("radius", 1)} SQM, a cada {fms(a.get("interval_ms", 0))}. '
                            f'Afaste-se {int(a.get("radius", 1)) + 1} SQM ou mais para escapar.</li>')
            yes, _ = self.fields_walked(m)
            if yes:
                mech.append("<li><strong>Campos</strong>: entra em campos de " + ", ".join(f for _, f, _ in yes) + ", então esses campos não o prendem.</li>")
            quests = [q for q, qq in d.quests.items() if any(
                (o.get("type") == "kill" and o.get("monster") == mid) or
                (o.get("type") == "collect" and any(x == mid for x, _ in d.drops.get(o.get("item"), [])))
                for o in qq.get("objectives", []))]
            lair = sorted({mp for mp, _ in d.spawns.get(mid, [])}, key=list(d.maps).index)
            route = ""
            if lair:
                dest = d.boss_of[mid]["lever_map"] if mid in d.boss_of else lair[0]
                path = d.route(d.character.get("home_map", "town"), dest)
                if path:
                    route = "<p>Caminho a partir da cidade: " + " → ".join(self.a_map(p) for p in path) + ".</p>"
            mech_html = ("<ul>" + "".join(mech) + "</ul>" + "".join(
                f'<p class="small muted">Área de {esc(a.get("name", ""))}:</p>' + self.square_area(int(a.get("radius", 1)), a.get("element", "physical")) for a in abil))
            weak_txt = " ".join(f'{self.el(e)} recebe {fpct(1 - float(res[e]))}' for e in weak) or "nenhuma"
            strong_txt = " ".join(f'{self.el(e)} {"imune" if float(res[e]) >= 1 else "recebe " + fpct(1 - float(res[e]))}' for e in strong) or "nenhuma"
            fight_html = (f"<ul><li>Fraquezas: {weak_txt}.</li><li>Resistências: {strong_txt}.</li>{''.join(spells_vs)}</ul>{route}"
                          '<p class="small muted">Dicas geradas a partir dos dados da criatura (elementos e habilidades), não de uma estratégia oficial.</p>')
            body = f"""<h1>{esc(m['name'])} <span class="tag boss">Chefe</span></h1>
<div class="cols side"><div class="showcase"><figure><img class="px" src="{R}img/criaturas/{mid}_idle.gif" alt=""><figcaption>parado</figcaption></figure>
<figure><img class="px" src="{R}img/criaturas/{mid}_walk.gif" alt=""><figcaption>andando</figcaption></figure></div>
<section class="frame"><h2>Resumo</h2>{self.kv([("Vida", f"<strong>{fnum(m['hp'])}</strong>"), ("Experiência", fnum(m['xp'])),
    ("Covil", ", ".join(self.a_map(x) for x in lair) or "—"),
    ("Missões", ", ".join(self.a_quest(q) for q in quests) or "—"),
    ("Ficha completa", f'<a href="{R}criaturas/{mid}.html">bestiário de {esc(m["name"])}</a>')])}</section></div>
{self.described('monsters', mid, m.get('description', ''), 'Texto do bestiário')}
<section class="frame spoilers"><h2>Spoiler — Mecânicas e estratégia</h2>
{self.spoiler("as mecânicas", mech_html, "ataques e habilidades do chefe")}
{self.spoiler("como enfrentar", fight_html, "fraquezas, magias e caminho")}</section>
<section class="frame"><h2>Espólio</h2>{self.loot_table_html(mid)}</section>
<section class="frame"><h2>Onde fica e como entrar</h2>{self.spawn_html(mid)}</section>
<section class="frame"><h2>Regras da sala</h2>{self.boss_rules_html()}</section>
<section class="frame"><h2>Bosstiary</h2>{self.bosstiary_html()}</section>"""
            self.add(f"chefes/{mid}.html", m["name"], body, "chefes/index.html", "Chefe", "boss chefe")
            cards.append(f'<a class="card" href="{R}chefes/{mid}.html"><span class="slot"><img class="px" src="{R}img/criaturas/{mid}.png" width="64" height="64" alt=""></span>'
                         f'<span><span class="t">{esc(m["name"])}</span><br><span class="d">{fnum(m["hp"])} HP · {fnum(m["xp"])} XP · '
                         f'{", ".join(d.maps[x]["name"] for x in lair) or "—"}'
                         + ((' · em breve: aguarda a sua masmorra' if d.boss_of[mid].get("closed") else
                             f' · alavanca em {esc(d.maps[d.boss_of[mid]["lever_map"]]["name"])}') if mid in d.boss_of else '')
                         + '</span></span></a>')
        body = (f'<h1>Chefes</h1><p class="lead">Criaturas únicas e muito mais fortes, com ataques em área e espólio raro. '
                f'Cada uma tem uma página com mecânicas, fraquezas e drops.</p><div class="grid wide">{"".join(cards)}</div>'
                f'<section class="frame"><h2>Como enfrentar um chefe</h2>{self.boss_rules_html()}</section>'
                f'<section class="frame"><h2>Bosstiary</h2>{self.bosstiary_html()}</section>')
        self.add("chefes/index.html", "Chefes", body, "chefes/index.html")

    # ================================================================ items
    def item_stats(self, it) -> list:
        out = []
        w = it.get("weapon")
        if w:
            out.append(("Categoria", esc(WEAPON_CAT_PT.get(w.get("category"), w.get("category")))))
            if w.get("category") == "wand":
                out.append(("Dano", f'{frange(*w.get("damage", [0, 0]))} {self.el(w.get("element"))} por disparo'))
                out.append(("Custo de mana", f'{w.get("mana_cost", 0)} por disparo'))
            else:
                out.append(("Ataque", f'<strong>{w.get("attack", 0)}</strong>'))
            if w.get("defense"):
                out.append(("Defesa", str(w["defense"])))
            out.append(("Alcance", f'{w.get("range_tiles", 1)} SQM'))
            if w.get("two_handed"):
                out.append(("Mãos", "Duas mãos (sem escudo)"))
            if w.get("ammo_type"):
                ammo = [i for i, x in self.d.items.items() if x.get("ammo", {}).get("type") == w["ammo_type"]]
                out.append(("Munição", ", ".join(self.a_item(a) for a in ammo) or esc(w["ammo_type"])))
            if w.get("hit_chance_bonus"):
                out.append(("Chance de acerto", f'+{w["hit_chance_bonus"]}%'))
        a = it.get("armor")
        if a:
            out.append(("Espaço", esc(SLOT_PT.get(a.get("slot"), a.get("slot")))))
            if a.get("armor"):
                out.append(("Armadura", f'<strong>{a["armor"]}</strong>'))
            if a.get("defense"):
                out.append(("Defesa", f'<strong>{a["defense"]}</strong>'))
        c = it.get("consumable")
        if c:
            if c.get("heal_hp"):
                out.append(("Recupera vida", f'{frange(*c["heal_hp"])} HP'))
            if c.get("heal_mana"):
                out.append(("Recupera mana", f'{frange(*c["heal_mana"])} de mana'))
            out.append(("Recarga", fms(self.d.combat.get("potion_cooldown_ms", 1000))))
        am = it.get("ammo")
        if am:
            out.append(("Ataque da munição", f'+{am.get("attack", 0)}'))
        t = it.get("training")
        if t:
            sk = self.d.skills.get(t.get("training_skill"), {})
            out.append(("Treina", esc(sk.get("name", t.get("training_skill")))))
            out.append(("Cargas", fnum(t.get("charges", 0))))
            out.append(("Ritmo", f'uma carga a cada {fms(t.get("tick_interval_ms", 2000))}, alcance {t.get("range_tiles", 1)} SQM'))
        if isinstance(it.get("rune"), str):
            out.append(("Magia da runa", self.a_spell(it["rune"])))
        if it.get("stackable"):
            out.append(("Empilhável", f'sim (até {it.get("max_stack", 100)})'))
        return out

    def item_slot(self, it) -> str:
        if it.get("armor"):
            return it["armor"].get("slot", "")
        if it.get("type") == "weapon":
            return "weapon"
        if it.get("type") == "ammo":
            return "ammo"
        return ""

    def page_items(self):
        d = self.d
        for iid, it in d.items.items():
            rar = it.get("rarity", "common")
            users = d.item_users(it)
            reqs = [("Nível", f'{it["level_req"]}+' if it.get("level_req") else "qualquer"),
                    ("Vocações", self.vocs(users))]
            if isinstance(it.get("rune"), str):
                s = d.spells.get(it["rune"], {})
                if s.get("ml_req"):
                    reqs.append(("Magic Level", f'{s["ml_req"]}+'))
            econ = []
            if d.sellers.get(iid):
                econ.append(("Comprar de NPC", f'<strong>{fnum(it.get("price", 0))}</strong> de ouro · ' + ", ".join(self.a_npc(n) for n in d.sellers[iid])))
            if d.buyers.get(iid):
                econ.append(("Vender a NPC", f'<strong>{fnum(it.get("value", 0))}</strong> de ouro · ' + ", ".join(self.a_npc(n) for n in d.buyers[iid])))
            if not econ:
                econ.append(("Valor", f'{fnum(it.get("value", 0))} de ouro (nenhum NPC compra ou vende por enquanto)'))
            sources = []
            if d.drops.get(iid):
                rows = [f'<td>{self.a_monster(mid)}</td><td class="num" data-v="{e.get("chance", 0)}">{fpct(e.get("chance", 0))}</td>'
                        f'<td class="num">{frange(e.get("min", 1), e.get("max", 1))}</td>'
                        for mid, e in sorted(d.drops[iid], key=lambda x: -x[1].get("chance", 0))]
                sources.append("<h3>Cai de</h3>" + self.table(['<th data-sort="text">Criatura</th>', '<th class="num" data-sort="num">Chance</th>',
                                                               '<th class="num">Quantidade</th>'], rows))
            if d.rewards.get(iid):
                sources.append("<h3>Recompensa de missão</h3><ul>" + "".join(
                    f"<li>{self.a_quest(q)} ({c}x)</li>" for q, c in d.rewards[iid]) + "</ul>")
            if d.conjurers.get(iid):
                sources.append("<h3>Conjurada com</h3><ul>" + "".join(
                    f'<li>{self.a_spell(s)}</li>' for s in d.conjurers[iid]) + "</ul>")
            if d.start_gear.get(iid):
                sources.append("<h3>Equipamento inicial</h3><ul>" + "".join(
                    f"<li>{self.a_voc(v)} ({esc(x)})</li>" for v, x in d.start_gear[iid]) + "</ul>")
            if d.needed_by.get(iid):
                sources.append("<h3>Pedido em missões</h3><ul>" + "".join(f"<li>{self.a_quest(q)}</li>" for q in d.needed_by[iid]) + "</ul>")
            if not sources:
                sources.append('<p class="muted">Nenhuma fonte conhecida nos dados do jogo por enquanto.</p>')
            fx_pt = {"embers": "brasas", "frost": "geada", "spark": "faíscas", "venom": "veneno", "nature": "natureza",
                     "holy": "luz sagrada", "arcane": "arcano", "bubbles": "bolhas"}
            fx = f' <span class="tag">efeito: {esc(fx_pt.get(it["fx"], it["fx"]))}</span>' if it.get("fx") else ""
            desc = self.ingame(it["description"], "Descrição no jogo") if it.get("description") else ""
            body = f"""<h1 class="rn-{rar}">{esc(it['name'])}</h1>
<p><span class="tag rn-{rar}">{esc(RARITY_PT.get(rar, rar))}</span><span class="tag">{esc(ITEM_TYPE_PT.get(it.get('type'), it.get('type')))}</span>{fx}</p>
<div class="cols side"><div><div class="showcase"><span class="slot r-{rar}"><img class="px" src="{R}img/itens/{iid}.png" width="128" height="128" alt="{esc(it['name'])}"></span></div>{desc}</div>
<div><section class="frame"><h2>Atributos</h2>{self.kv(self.item_stats(it)) or '<p class="muted">Sem atributos de combate.</p>'}</section>
<section class="frame"><h2>Requisitos</h2>{self.kv(reqs)}</section>
<section class="frame"><h2>Preço</h2>{self.kv(econ)}</section></div></div>
<section class="frame"><h2>Como conseguir</h2>{''.join(sources)}</section>"""
            self.add(f"itens/{iid}.html", it["name"], body, "itens/index.html", "Item",
                     f'{ITEM_TYPE_PT.get(it.get("type"), "")} {RARITY_PT.get(rar, "")}')
        rows = []
        for iid, it in d.items.items():
            rar = it.get("rarity", "common")
            slot = self.item_slot(it)
            users = d.item_users(it) or list(d.vocations)
            w, a = it.get("weapon", {}), it.get("armor", {})
            main = ""
            if w:
                main = (f'{frange(*w.get("damage", [0, 0]))} {ELEMENTS.get(w.get("element"), "")}' if w.get("category") == "wand"
                        else f'Atq {w.get("attack", 0)}' + (f' · Def {w["defense"]}' if w.get("defense") else ""))
            elif a:
                main = " · ".join(x for x in [f'Arm {a["armor"]}' if a.get("armor") else "", f'Def {a["defense"]}' if a.get("defense") else ""] if x)
            elif it.get("consumable"):
                c = it["consumable"]
                main = f'+{frange(*c["heal_hp"])} HP' if c.get("heal_hp") else f'+{frange(*c.get("heal_mana", [0, 0]))} mana'
            elif it.get("ammo"):
                main = f'Atq +{it["ammo"].get("attack", 0)}'
            rows.append(
                f'<tr data-type="{it.get("type", "")}" data-slot="{slot}" data-voc="{" ".join(users)}" data-rarity="{rar}" data-level="{it.get("level_req", 0)}">'
                f'<td data-v="{esc(it["name"])}">{self.a_item(iid)}</td><td>{esc(ITEM_TYPE_PT.get(it.get("type"), it.get("type")))}</td>'
                f'<td>{esc(SLOT_PT.get(slot, "—")) if slot else "—"}</td><td data-v="{list(RARITY_PT).index(rar) if rar in RARITY_PT else 0}" class="rn-{rar}">{esc(RARITY_PT.get(rar, rar))}</td>'
                f'<td class="num">{it.get("level_req", 0) or "—"}</td><td>{esc(main) or "—"}</td>'
                f'<td class="num" data-v="{it.get("price", 0) if d.sellers.get(iid) else 0}">{fnum(it.get("price", 0)) if d.sellers.get(iid) else "—"}</td>'
                f'<td class="num">{fnum(it.get("value", 0))}</td></tr>')
        types = [(k, v) for k, v in ITEM_TYPE_PT.items() if any(x.get("type") == k for x in d.items.values())]
        slots = [(k, v) for k, v in SLOT_PT.items() if any(self.item_slot(x) == k for x in d.items.values())]
        filt = ('<div class="filters" data-for="tbl-itens">' + self.select("type", "Tipo", types) + self.select("slot", "Espaço", slots)
                + self.select("voc", "Vocação", [(k, v["name"]) for k, v in d.vocations.items()])
                + self.select("rarity", "Raridade", list(RARITY_PT.items()))
                + '<label>Nível mín.<input type="number" data-min="level" min="0"></label><label>Nível máx.<input type="number" data-max="level" min="0"></label>'
                + '<label>Nome<input type="search" data-text="1"></label><button type="reset">Limpar</button><span class="count"></span></div>')
        head = ['<th data-sort="text">Item</th>', '<th data-sort="text">Tipo</th>', '<th data-sort="text">Espaço</th>', '<th data-sort="num">Raridade</th>',
                '<th class="num" data-sort="num">Nível</th>', "Principal", '<th class="num" data-sort="num">Compra</th>', '<th class="num" data-sort="num">Venda</th>']
        body = (f'<h1>Itens</h1><p class="lead">Todos os {len(d.items)} itens do jogo. <strong>Compra</strong> é o que você paga a um NPC; '
                f'<strong>Venda</strong> é o que um NPC paga por ele. A cor do nome indica a raridade.</p>{filt}{self.table(head, rows, "tbl-itens")}')
        self.add("itens/index.html", "Itens", body, "itens/index.html")

    # ================================================================ spells
    def spell_kind(self, s) -> str:
        if s.get("rune"):
            return "runa"
        if s.get("type") == "conjure":
            return "conjuracao"
        return "magia"

    def formula_html(self, s) -> str:
        if "base" not in s or "skill_factor" not in s:
            return ""
        lf, sf, b = s.get("level_factor", 0.2), s["skill_factor"], s["base"]
        heal = s.get("group") == "heal"
        what = "Cura" if heal else "Dano"
        if s.get("formula") == "weapon":
            f = (f"<p>{what} = nível × {fnum(lf)} + (habilidade da arma × ataque ÷ 20) × [{fnum(sf[0])} a {fnum(sf[1])}] + [{fnum(b[0])} a {fnum(b[1])}]</p>")
            calc = (f'<form class="calc" data-formula="weapon" data-lf="{lf}" data-s0="{sf[0]}" data-s1="{sf[1]}" data-b0="{b[0]}" data-b1="{b[1]}" onsubmit="return false">'
                    f'<label>Nível<input name="level" type="number" min="1" value="{max(s.get("level_req", 1), 20)}"></label>'
                    f'<label>Habilidade da arma<input name="skill" type="number" min="0" value="50"></label>'
                    f'<label>Ataque da arma<input name="attack" type="number" min="0" value="20"></label>'
                    f'<label>{what}<output>—</output></label></form>')
        else:
            f = f"<p>{what} = nível × {fnum(lf)} + Magic Level × [{fnum(sf[0])} a {fnum(sf[1])}] + [{fnum(b[0])} a {fnum(b[1])}]</p>"
            calc = (f'<form class="calc" data-formula="magic" data-lf="{lf}" data-s0="{sf[0]}" data-s1="{sf[1]}" data-b0="{b[0]}" data-b1="{b[1]}" onsubmit="return false">'
                    f'<label>Nível<input name="level" type="number" min="1" value="{max(s.get("level_req", 1), 20)}"></label>'
                    f'<label>Magic Level<input name="skill" type="number" min="0" value="{max(s.get("ml_req", 0), 10)}"></label>'
                    f'<label>{what}<output>—</output></label></form>')
        extra = ""
        if s.get("type") == "heal_over_time":
            extra = f'<p class="small">Cura a cada {fms(s.get("tick_ms", 1000))} durante {fms(s.get("duration_ms", 0))}.</p>'
        if not heal and s.get("aggressive") and s.get("type") not in ("paralyze", "barrier"):
            extra += (f'<p class="small muted">Depois vem o elemento: o dano é multiplicado pela tabela elemental da criatura. '
                      f'<a href="{R}mecanicas/index.html#combo">Combo</a> de magias diferentes soma até +15%.</p>')
        return f'<section class="frame"><h2>Fórmula</h2>{f}{calc}{extra}</section>'

    def page_spells(self):
        d = self.d
        for sid, s in d.spells.items():
            kind = self.spell_kind(s)
            users = d.spell_users(s)
            info = []
            if kind == "runa":
                it = d.rune_item.get(sid)
                info.append(("Item", self.a_item(it) if it else "—"))
                info.append(("Como usar", "o item da runa (barra de atalhos)"))
            else:
                info.append(("Como usar", "barra de atalhos (hotkey) ou livro de magias"))
            info.append(("Tipo", esc(SPELL_TYPE_PT.get(s.get("type"), s.get("type")))))
            info.append(("Grupo", esc(GROUP_PT.get(s.get("group"), s.get("group")))))
            info.append(("Nível", f'{s.get("level_req", 0)}+'))
            if s.get("ml_req"):
                info.append(("Magic Level", f'{s["ml_req"]}+'))
            if kind != "runa":
                info.append(("Mana", fnum(s.get("mana", 0))))
            info.append(("Recarga", fms(s.get("cooldown_ms", 0)) + f' <span class="muted small">(bloqueia o grupo {esc(GROUP_PT.get(s.get("group"), ""))} por {fms(s.get("group_cooldown_ms", 0))})</span>'))
            if s.get("element"):
                info.append(("Elemento", self.el(s["element"])))
            if s.get("range_tiles"):
                info.append(("Alcance", f'{s["range_tiles"]} SQM'))
            if s.get("radius") and not s.get("area"):
                info.append(("Raio", f'{s["radius"]} SQM'))
            info.append(("Quem pode usar", self.vocs(users)))
            b = s.get("buff")
            if b:
                amt = b.get("amount", 0)
                if b.get("stat", "").endswith("_pct") or b.get("stat") == "speed":
                    val = fpct(float(amt), True)
                elif b.get("stat") == "mana_shield":
                    val = "ativo"
                else:
                    val = f"+{fnum(amt)}"
                info.append(("Efeito", f'{esc(BUFF_PT.get(b.get("stat"), b.get("stat")))} {val} por {fms(b.get("duration_ms", 0))}'
                             + (" em você e no grupo por perto" if s.get("type") == "party_buff" else "")))
            if s.get("slow"):
                info.append(("Efeito", f'a criatura anda {fnum(s["slow"]["factor"])}× mais devagar por {fms(s["slow"]["duration_ms"])}'))
            if s.get("barrier"):
                bb = s["barrier"]
                info.append(("Efeito", f'cria um obstáculo num quadrado livre por {fms(bb.get("duration_ms", 0))}: bloqueia a passagem'
                             + (" e projéteis" if bb.get("blocks_projectiles") else " (projéteis passam)")))
            if s.get("field"):
                fl = s["field"]
                info.append(("Campos", f'{frange(*fl.get("damage", [0, 0]))} de dano a cada {fms(fl.get("tick_ms", 2000))}, duram {fms(fl.get("duration_ms", 0))}'))
            if s.get("type") == "taunt":
                info.append(("Efeito", "atrai para você as criaturas ao redor"))
            if s.get("type") == "conjure":
                c = s["conjure"]
                info.append(("Cria", f'{c.get("count", 1)}× {self.a_item(c["item"])}'))
                if c.get("uses"):
                    info.append(("Consome", f'1× {self.a_item(c["uses"])}'))
            # area
            area = ""
            if s.get("area"):
                a = d.areas.get(s["area"], {})
                legend = ('<div class="legend"><span><i style="background:#d9442e"></i>atingido</span>'
                          + ('<span><i style="background:#ff9b3a"></i>primeiro quadrado (à frente)</span><span><i style="background:#386bf2;border-radius:50%"></i>você</span>'
                             if a.get("front") else '<span><i style="outline:2px solid #fbf236"></i>centro (você ou o quadrado alvo da runa)</span>') + "</div>")
                n_hit = sum(1 for r in a.get("grid", []) for v in r if v)
                diag = ""
                if a.get("diag"):
                    diag = f'<div><p class="small muted">Na diagonal ({esc(a["diag"])}):</p>{self.area_grid(a["diag"], s.get("element", ""))}</div>'
                area = (f'<section class="frame"><h2>Área ({esc(s["area"])}, {n_hit} SQM)</h2>'
                        f'<div class="crops"><div>{self.area_grid(s["area"], s.get("element", ""))}</div>{diag}</div>{legend}'
                        + ('<p class="small muted">Ondas e raios saem na direção em que você está olhando.</p>' if a.get("front") else "")
                        + ("<p class='small muted'>A muralha é perpendicular à direção do arremesso.</p>" if a.get("wall") else "")
                        + "</section>")
            # how to get
            get = []
            if kind == "runa":
                it = d.rune_item.get(sid)
                if it:
                    if d.sellers.get(it):
                        get.append(f'<li>Comprar: {self.a_item(it)} por {fnum(d.items[it].get("price", 0))} de ouro com ' + ", ".join(self.a_npc(n) for n in d.sellers[it]) + ".</li>")
                    for c in d.conjurers.get(it, []):
                        cs = d.spells[c]
                        get.append(f'<li>Conjurar: {self.a_spell(c, False)}, '
                                   f'nível {cs.get("level_req", 0)}, {fnum(cs.get("mana", 0))} de mana, {self.vocs(cs.get("vocations", []))}; '
                                   f'gera {cs["conjure"].get("count", 1)} runas por pedra em branco.</li>')
                get.append(f'<li>Usar: pelo atalho de item ou pela mochila. Alcance de 7 SQM com linha de visão, nunca dentro de zona de proteção. '
                           f'<a href="{R}mecanicas/index.html#runas">Regras das runas</a>.</li>')
            else:
                get.append(f'<li>Aprendida automaticamente ao chegar ao nível {s.get("level_req", 0)} por: {self.vocs(users)}. '
                           f'Não é preciso comprar magias.</li>')
                get.append('<li>Lançar: coloque a magia na barra de atalhos (hotkey) e use o atalho ou o botão.</li>')
            body = f"""<h1>{esc(s['name'])}</h1>
<p><span class="tag">{'Runa' if kind == 'runa' else ('Conjuração' if kind == 'conjuracao' else 'Magia')}</span><span class="tag">{esc(GROUP_PT.get(s.get('group'), ''))}</span>{' ' + self.el(s['element']) if s.get('element') else ''}</p>
<div class="cols side"><div class="showcase"><span class="slot"><img class="px" src="{R}img/magias/{sid}.png" width="128" height="128" alt="{esc(s['name'])}"></span></div>
<section class="frame"><h2>Detalhes</h2>{self.kv(info)}</section></div>
{area}{self.formula_html(s)}
<section class="frame"><h2>Como conseguir e usar</h2><ul>{''.join(get)}</ul></section>"""
            self.add(f"magias/{sid}.html", s["name"], body, "magias/index.html",
                     "Runa" if kind == "runa" else "Magia", f'{ELEMENTS.get(s.get("element"), "")}')
        # index
        rows = []
        for sid, s in d.spells.items():
            kind = self.spell_kind(s)
            users = d.spell_users(s) or list(d.vocations)
            rows.append(
                f'<tr data-voc="{" ".join(users)}" data-group="{s.get("group", "")}" data-element="{s.get("element", "")}" data-kind="{kind}" data-level="{s.get("level_req", 0)}">'
                f'<td data-v="{esc(s["name"])}">{self.a_spell(sid)}</td>'
                f'<td class="num">{s.get("level_req", 0)}</td><td class="num">{s.get("ml_req", 0) or "—"}</td>'
                f'<td class="num">{fnum(s.get("mana", 0)) if kind != "runa" else "—"}</td>'
                f'<td class="num" data-v="{s.get("cooldown_ms", 0)}">{fms(s.get("cooldown_ms", 0))}</td>'
                f'<td>{self.el(s.get("element")) if s.get("element") else "—"}</td>'
                f'<td>{esc(GROUP_PT.get(s.get("group"), ""))}</td>'
                f'<td>{", ".join(d.vocations[v]["name"] for v in (d.spell_users(s)) if v in d.vocations) or "Todas"}</td></tr>')
        filt = ('<div class="filters" data-for="tbl-magias">'
                + self.select("kind", "Tipo", [("magia", "Magias"), ("runa", "Runas"), ("conjuracao", "Conjurações de runas")])
                + self.select("voc", "Vocação", [(k, v["name"]) for k, v in d.vocations.items()])
                + self.select("group", "Grupo", list(GROUP_PT.items()))
                + self.select("element", "Elemento", list(ELEMENTS.items()))
                + '<label>Nível mín.<input type="number" data-min="level" min="0"></label><label>Nível máx.<input type="number" data-max="level" min="0"></label>'
                + '<label>Nome<input type="search" data-text="1"></label><button type="reset">Limpar</button><span class="count"></span></div>')
        head = ['<th data-sort="text">Nome</th>', '<th class="num" data-sort="num">Nível</th>',
                '<th class="num" data-sort="num">ML</th>', '<th class="num" data-sort="num">Mana</th>', '<th class="num" data-sort="num">Recarga</th>',
                '<th data-sort="text">Elemento</th>', '<th data-sort="text">Grupo</th>', "Vocações"]
        n_runes = sum(1 for s in d.spells.values() if s.get("rune"))
        n_conj = sum(1 for s in d.spells.values() if s.get("type") == "conjure")
        body = (f'<h1>Magias e Runas</h1><p class="lead">{len(d.spells) - n_runes - n_conj} magias, {n_runes} runas e {n_conj} magias de conjurar runas. '
                f'Magias são aprendidas sozinhas ao atingir o nível; runas são itens que qualquer vocação com nível e Magic Level suficientes pode usar.</p>'
                f'<p>Magias são lançadas pela barra de atalhos (hotkeys) ou pelo livro de magias: arraste a magia para um espaço da barra e use a tecla ou o botão.</p>'
                f'{filt}{self.table(head, rows, "tbl-magias")}')
        self.add("magias/index.html", "Magias e Runas", body, "magias/index.html")

    # ================================================================ vocations
    def rate_word(self, r) -> str:
        best = min(RATE_PT, key=lambda x: abs(x[0] - float(r)))
        return best[1]

    def page_vocations(self):
        d = self.d
        cards = []
        vs = list(d.vocations.values())

        def rank(key, vid):
            order = sorted(vs, key=lambda v: -float(v.get(key, 0)))
            return [v["id"] for v in order].index(vid)

        for vid, v in d.vocations.items():
            strengths = []
            if rank("hp_per_level", vid) == 0:
                strengths.append(f'mais vida por nível (+{v["hp_per_level"]})')
            if rank("mana_per_level", vid) == 0:
                strengths.append(f'mais mana por nível (+{v["mana_per_level"]})')
            if rank("mana_regen", vid) == 0:
                strengths.append("maior regeneração de mana")
            if rank("hp_regen", vid) == 0:
                strengths.append("maior regeneração de vida")
            fast = [d.skills[s]["name"] for s, r in v.get("skill_rates", {}).items() if float(r) <= 1.15 and s in d.skills]
            if fast:
                strengths.append("evolui rápido em " + ", ".join(fast))
            spells = d.voc_spells(vid)
            elements = sorted({s.get("element") for s in spells if s.get("group") == "attack" and s.get("element")}, key=list(ELEMENTS).index)
            if any(s.get("type") in ("party_heal", "target_heal") for s in spells):
                strengths.append("cura aliados")
            if v.get("can_use_shield"):
                strengths.append("pode usar escudo")
            lv = [1, 10, 25, 50, 100]
            growth = self.table(["Nível"] + [f'<th class="num">{x}</th>' for x in lv],
                                ['<td>Vida</td>' + "".join(f'<td class="num">{fnum(v["base_hp"] + v["hp_per_level"] * (x - 1))}</td>' for x in lv),
                                 '<td>Mana</td>' + "".join(f'<td class="num">{fnum(v["base_mana"] + v["mana_per_level"] * (x - 1))}</td>' for x in lv)])
            skills = self.table(["Habilidade", "Evolução", '<th class="num">Multiplicador</th>'],
                                [f'<td>{esc(d.skills.get(s, {}).get("name", s))}</td><td>{self.rate_word(r)}</td><td class="num">×{fnum(float(r))}</td>'
                                 for s, r in sorted(v.get("skill_rates", {}).items(), key=lambda x: float(x[1]))])
            srows = []
            for s in spells:
                srows.append(f'<td class="num">{s.get("level_req", 0)}</td><td>{self.a_spell(s["id"])}</td>'
                             f'<td class="num">{fnum(s.get("mana", 0))}</td><td>{esc(GROUP_PT.get(s.get("group"), ""))}</td>'
                             f'<td>{self.el(s.get("element")) if s.get("element") else "—"}</td>')
            runes = [s for s in d.spells.values() if s.get("rune") and (not d.spell_users(s) or vid in d.spell_users(s))]
            start = [f'{esc(SLOT_PT.get(k, k))}: {self.a_item(i)}' for k, i in v.get("start_equipment", {}).items()]
            start += [f'{st.get("count", 1)}× {self.a_item(st["id"])}' for st in v.get("start_items", [])]
            show = [f'<figure><img class="px" src="{R}img/vocacoes/{vid}_walk.gif" alt="{esc(v["name"])} andando"><figcaption>andando</figcaption></figure>']
            for pose, cap in (("attack", "atacando"), ("cast", "conjurando")):
                if f"img/vocacoes/{vid}_{pose}.gif" in self.images:
                    show.append(f'<figure><img class="px" src="{R}img/vocacoes/{vid}_{pose}.gif" alt=""><figcaption>{cap}</figcaption></figure>')
            body = f"""<h1>{esc(v['name'])}</h1>
<div class="cols side"><div><div class="showcase">{''.join(show)}</div>{self.described('vocations', vid, v.get('description', ''), 'Descrição')}</div>
<section class="frame"><h2>Pontos fortes</h2><ul>{''.join(f'<li>{esc(x)}</li>' for x in strengths)}</ul>
{self.kv([("Armas", ", ".join(esc(WEAPON_CAT_PT.get(c, c)) for c in v.get("weapon_categories", []))),
          ("Escudo", "sim" if v.get("can_use_shield") else "não"),
          ("Elementos de ataque", " ".join(self.el(e) for e in elements) or "—"),
          ("Regeneração", f'{v.get("hp_regen", 0)} de vida e {v.get("mana_regen", 0)} de mana a cada {fms(d.combat.get("regen_interval_ms", 2000))}'),
          ("Treino offline", f'eficiência de {fpct(float(v.get("offline_efficiency", 0)))}; ao treinar arma, {fpct(float(v.get("offline_shielding_share", 0)))} vai para Shielding'),
          ("Começa com", "<br>".join(start))])}</section></div>
<div class="cols"><section class="frame"><h2>Vida e mana</h2><p>Vida: {v['base_hp']} + {v['hp_per_level']} por nível. Mana: {v['base_mana']} + {v['mana_per_level']} por nível.</p>{growth}</section>
<section class="frame"><h2>Habilidades</h2><p class="small muted">Quanto menor o multiplicador, menos treino cada nível de habilidade exige.</p>{skills}</section></div>
<section class="frame"><h2>Magias por nível ({len(spells)})</h2>{self.table(['<th class="num">Nível</th>', "Magia", '<th class="num">Mana</th>', "Grupo", "Elemento"], srows)}</section>
<section class="frame"><h2>Runas que pode usar ({len(runes)})</h2><p>{', '.join(self.a_spell(s['id']) for s in runes)}</p></section>"""
            self.add(f"vocacoes/{vid}.html", v["name"], body, "vocacoes/index.html", "Vocação")
            cards.append(f'<a class="card" href="{R}vocacoes/{vid}.html"><span class="slot"><img class="px" src="{R}img/vocacoes/{vid}.png" width="64" height="64" alt=""></span>'
                         f'<span><span class="t">{esc(v["name"])}</span><br><span class="d">{esc(", ".join(strengths[:3]))}</span></span></a>')
        self.voc_cards = cards
        comp = self.table(["Vocação", '<th class="num">Vida/nível</th>', '<th class="num">Mana/nível</th>', "Armas", "Escudo", '<th class="num">Magias</th>'],
                          [f'<td>{self.a_voc(vid)}</td><td class="num">{v["hp_per_level"]}</td><td class="num">{v["mana_per_level"]}</td>'
                           f'<td>{", ".join(esc(WEAPON_CAT_PT.get(c, c)) for c in v.get("weapon_categories", []))}</td>'
                           f'<td>{"sim" if v.get("can_use_shield") else "não"}</td><td class="num">{len(d.voc_spells(vid))}</td>' for vid, v in d.vocations.items()])
        body = f'<h1>Vocações</h1><p class="lead">Escolha sua vocação ao criar o personagem. Cada uma tem papel, armas e magias próprias.</p><div class="grid wide">{"".join(cards)}</div><section class="frame"><h2>Comparação</h2>{comp}</section>'
        self.add("vocacoes/index.html", "Vocações", body, "vocacoes/index.html")

    # ================================================================ maps
    def page_maps(self):
        d = self.d
        classes = self.bestiary_classes()
        cards = []
        home = d.character.get("home_map", "town")
        for mid, m in d.maps.items():
            W, H = int(m["width"]), int(m["height"])
            marks = []

            def pct(x, y):
                return f"left:{(x + 0.5) / W * 100:.3f}%;top:{(y + 0.5) / H * 100:.3f}%"
            for s in m.get("spawns", []):
                cx, cy = s["center"]
                r = int(s.get("radius", 0)) + 0.5
                mon = d.monsters.get(s["monster"], {})
                boss = " boss" if mon.get("is_boss") else ""
                marks.append(f'<a class="mk spawn{boss}" href="{R}criaturas/{s["monster"]}.html" title="{esc(mon.get("name", s["monster"]))} ×{s.get("count", 1)}" '
                             f'style="left:{(cx + 0.5 - r) / W * 100:.3f}%;top:{(cy + 0.5 - r) / H * 100:.3f}%;width:{2 * r / W * 100:.3f}%;height:{2 * r / H * 100:.3f}%"></a>'
                             f'<span class="lbl" style="{pct(cx, cy + r)}">{esc(mon.get("name", ""))} ×{s.get("count", 1)}</span>')
            for n in m.get("npcs", []):
                nd = d.npcs.get(n["def"], {})
                x, y = n["pos"]
                marks.append(f'<a class="mk pin npc" href="{R}npcs/{n["def"]}.html" title="{esc(nd.get("name", n["def"]))}" style="{pct(x, y)}"></a>'
                             f'<span class="lbl" style="{pct(x, y)}">{esc(nd.get("name", ""))}</span>')
            for pos, to, _ in d.links[mid]:
                x, y = pos
                name = d.maps[to]["name"] if to in d.maps else to
                href = f'{R}mapas/{to}.html' if to in d.maps else "#"
                marks.append(f'<a class="mk pin portal" href="{href}" title="Para {esc(name)}" style="{pct(x, y)}"></a>'
                             f'<span class="lbl" style="{pct(x, y)}">→ {esc(name)}</span>')
            sp = m.get("spawn_point")
            if sp:
                marks.append(f'<span class="mk pin start" title="Chegada" style="{pct(sp[0], sp[1])}"></span>')
            view = (f'<div class="mapview" id="mv-{mid}"><img class="px" src="{R}img/mapas/{mid}.png" width="{W * TS}" height="{H * TS}" '
                    f'alt="Mapa de {esc(m["name"])}" loading="lazy">{"".join(marks)}</div>')
            legend = ('<div class="legend"><label><input type="checkbox" checked data-marks="mv-%s"> mostrar marcadores</label>'
                      '<span><i style="border:2px solid #ff5a46;border-radius:50%%"></i>criaturas</span><span><i style="background:#fbf236"></i>NPC</span>'
                      '<span><i style="background:#b060ff"></i>portal</span><span><i style="background:#6f6"></i>chegada</span>'
                      '<a href="%simg/mapas/%s.png">abrir imagem em tamanho real</a></div>') % (mid, R, mid)
            mons = d.map_monsters.get(mid, [])
            counts = {}
            for s in m.get("spawns", []):
                counts[s["monster"]] = counts.get(s["monster"], 0) + int(s.get("count", 1))
            mrows = [f'<td>{self.a_monster(x)}</td><td>{esc(CLASS_PT.get(self.monster_class(d.monsters[x]), ""))}</td>'
                     f'<td class="num">{fnum(d.monsters[x]["hp"])}</td><td class="num">{fnum(d.monsters[x]["xp"])}</td><td class="num">{counts.get(x, 0)}</td>'
                     for x in sorted(mons, key=lambda x: d.monsters[x]["xp"]) if x in d.monsters]
            diff = ""
            if mons:
                cl = sorted({self.monster_class(d.monsters[x]) for x in mons if x in d.monsters}, key=lambda c: list(CLASS_PT).index(c) if c in CLASS_PT else 9)
                hp = [d.monsters[x]["hp"] for x in mons if x in d.monsters]
                xp = [d.monsters[x]["xp"] for x in mons if x in d.monsters]
                diff = (f'{" → ".join(CLASS_PT.get(c, c) for c in cl)} <span class="muted small">(criaturas de {frange(min(hp), max(hp))} HP, '
                        f'{frange(min(xp), max(xp))} XP)</span>')
            objs = {}
            for o in m.get("objects", []):
                objs[o["type"]] = objs.get(o["type"], 0) + 1
            obj_pt = {"training_dummy": "Bonecos de treino", "training_statue": "Estátua de treino offline", "depot": "Depósitos"}
            conns = [f'<li>Portal em ({p[0]}, {p[1]}) → {self.a_map(to)}</li>' for p, to, _ in d.links[mid]]
            incoming = [f'<li>{self.a_map(o)} → aqui</li>' for o in d.maps if o != mid and any(t == mid for _, t, _ in d.links[o]) and not any(t == o for _, t, _ in d.links[mid])]
            route = d.route(home, mid)
            route_html = (" → ".join(self.a_map(x) for x in route)) if len(route) > 1 else ("você começa aqui" if mid == home else "sem portal de acesso (mapa de demonstração)")
            pz = sum(1 for row in m["rows"] for ch in row if any(t["symbol"] == ch and t.get("pz") for t in d.tiles))
            info = [("Tipo", esc(AREA_TYPE_PT.get(m.get("area_type"), m.get("area_type")))),
                    ("Tamanho", f'{W} × {H} SQM'),
                    ("Dificuldade", diff or "sem criaturas"),
                    ("Como chegar", route_html),
                    ("Zona de proteção", f'{fnum(pz)} SQM protegidos' if pz else "nenhuma"),
                    ("NPCs", ", ".join(self.a_npc(n["def"]) for n in m.get("npcs", [])) or "—"),
                    ("Serviços", ", ".join(f'{obj_pt.get(k, k)} ({v})' for k, v in objs.items()) or "—")]
            body = f"""<h1>{esc(m['name'])}</h1>
<p><span class="tag">{esc(AREA_TYPE_PT.get(m.get('area_type'), ''))}</span></p>
{view}{legend}
<div class="cols"><section class="frame"><h2>Informações</h2>{self.kv(info)}</section>
<section class="frame"><h2>Conexões</h2><ul>{''.join(conns + incoming) or '<li class="muted">Nenhuma</li>'}</ul></section></div>
<section class="frame"><h2>Criaturas ({len(mrows)})</h2>{self.table(['<th data-sort="text">Criatura</th>', "Classe", '<th class="num" data-sort="num">HP</th>', '<th class="num" data-sort="num">XP</th>', '<th class="num" data-sort="num">Quantidade</th>'], mrows) if mrows else '<p class="muted">Nenhuma criatura neste mapa.</p>'}</section>"""
            self.add(f"mapas/{mid}.html", m["name"], body, "mapas/index.html", "Mapa", AREA_TYPE_PT.get(m.get("area_type"), ""))
            cards.append(f'<a class="card" href="{R}mapas/{mid}.html" style="flex-direction:column;align-items:stretch">'
                         f'<span style="display:block;height:140px;background:#000 url(\'{R}img/mapas/{mid}.png\') center/cover no-repeat;image-rendering:pixelated;border:1px solid #000"></span>'
                         f'<span class="t">{esc(m["name"])}</span><span class="d">{esc(AREA_TYPE_PT.get(m.get("area_type"), ""))} · {W}×{H} · '
                         f'{plural(len(mons), "criatura", "criaturas")} · {plural(len(m.get("npcs", [])), "NPC", "NPCs")}</span></a>')
        # world graph as a list
        edges = []
        for mid in d.maps:
            for _, to, _ in d.links[mid]:
                if to in d.maps and (to, mid) not in edges and (mid, to) not in edges:
                    edges.append((mid, to))
        conn = "<ul>" + "".join(f"<li>{self.a_map(a)} ⇄ {self.a_map(b)}</li>" for a, b in edges) + "</ul>"
        body = f'<h1>Mapas e Regiões</h1><p class="lead">{len(d.maps)} mapas, desenhados com a arte real do jogo. Cada página mostra criaturas, NPCs e portais sobre o mapa.</p><div class="grid">{"".join(cards)}</div><section class="frame"><h2>Ligações entre mapas</h2>{conn}</section>'
        self.add("mapas/index.html", "Mapas e Regiões", body, "mapas/index.html")

    # ================================================================ NPCs
    def page_npcs(self):
        d = self.d
        cards = []
        for nid, n in d.npcs.items():
            loc = d.npc_at.get(nid, [])
            loc_html = "".join(self.crop(mp, p[0], p[1], int(n.get("wander_radius", 0)), caption=f'{self.a_map(mp)} ({p[0]}, {p[1]})') for mp, p in loc)
            sells = [f'<td>{self.a_item(i)}</td><td class="num" data-v="{d.items.get(i, {}).get("price", 0)}">{fnum(d.items.get(i, {}).get("price", 0))}</td>'
                     for i in n.get("sells", []) if i in d.items]
            buys = [f'<td>{self.a_item(i)}</td><td class="num" data-v="{d.items.get(i, {}).get("value", 0)}">{fnum(d.items.get(i, {}).get("value", 0))}</td>'
                    for i in n.get("buys", []) if i in d.items]
            topics = "".join(f'<dt><span class="words">{esc(k)}</span></dt><dd>{self.ingame(v, "Resposta no jogo")}</dd>' for k, v in n.get("topics", {}).items())
            qs = d.npc_quests.get(nid, [])
            body = f"""<h1>{esc(n['name'])}</h1>
<div class="cols side"><div><div class="showcase"><figure><img class="px" src="{R}img/npcs/{nid}_walk.gif" alt="{esc(n['name'])}"><figcaption>{esc(n['name'])}</figcaption></figure></div>
{self.ingame(n.get('greeting', ''), 'Saudação no jogo')}</div>
<section class="frame"><h2>Onde fica</h2>{('<div class="crops">' + loc_html + '</div>') if loc else '<p class="muted">Não aparece em nenhum mapa.</p>'}
<p class="small muted">Passeia até {n.get('wander_radius', 0)} SQM do seu posto; para quando alguém chega perto para conversar. Fale a até {n.get('talk_range', d.combat.get('npc_interact_range', 3))} SQM.</p></section></div>
{f'<section class="frame"><h2>Assuntos</h2><p class="small muted">Diga a palavra-chave perto do NPC.</p><dl>{topics}</dl></section>' if topics else ''}
<div class="cols">{f'<section class="frame"><h2>Vende ({len(sells)})</h2>' + self.table(['<th data-sort="text">Item</th>', '<th class="num" data-sort="num">Preço</th>'], sells) + '</section>' if sells else ''}
{f'<section class="frame"><h2>Compra ({len(buys)})</h2>' + self.table(['<th data-sort="text">Item</th>', '<th class="num" data-sort="num">Paga</th>'], buys) + '</section>' if buys else ''}</div>
{f'<section class="frame"><h2>Missões</h2><ul>' + ''.join(f'<li>{self.a_quest(q)} (nível {d.quests[q].get("level_req", 0)}+)</li>' for q in qs) + '</ul></section>' if qs else ''}"""
            self.add(f"npcs/{nid}.html", n["name"], body, "npcs/index.html", "NPC",
                     " ".join(d.maps[mp]["name"] for mp, _ in loc if mp in d.maps))
            role = []
            if n.get("sells"):
                role.append(f'vende {len(n["sells"])} itens')
            if n.get("buys"):
                role.append(f'compra {len(n["buys"])}')
            if qs:
                role.append(f'{len(qs)} missão(ões)')
            if n.get("hunt_tasks"):
                role.append("tarefas de caça")
            where = ", ".join(d.maps[mp]["name"] for mp, _ in loc if mp in d.maps)
            cards.append(f'<a class="card" href="{R}npcs/{nid}.html"><span class="slot"><img class="px" src="{R}img/npcs/{nid}.png" width="64" height="64" alt=""></span>'
                         f'<span><span class="t">{esc(n["name"])}</span><br><span class="d">{esc(where)} · {esc(", ".join(role) or "conversa")}</span></span></a>')
        body = f'<h1>NPCs</h1><p class="lead">Moradores com quem você pode conversar, negociar e pegar missões.</p><div class="grid wide">{"".join(cards)}</div>'
        self.add("npcs/index.html", "NPCs", body, "npcs/index.html")

    # ================================================================ quests
    def lore_chapters(self) -> list:
        ldir = os.path.join(self.root, "docs", "lore")
        out = []
        if os.path.isdir(ldir):
            for fn in sorted(os.listdir(ldir)):
                if fn.endswith(".md") and fn.upper() != "README.MD" and re.match(r"^\d+", fn):
                    out.append(fn)
        return out

    def page_quests(self):
        d = self.d
        chapters = {os.path.splitext(fn)[0]: fn for fn in self.lore_chapters()}
        rows = []
        for qid, q in d.quests.items():
            objs, sol = [], []
            for o in q.get("objectives", []):
                t = o.get("type")
                if t == "kill":
                    objs.append(f'<li>Derrotar {o.get("count", 1)}× {self.a_monster(o.get("monster"))}</li>')
                    maps = OrderedDict()
                    for mp, sp in d.spawns.get(o.get("monster"), []):
                        maps[mp] = maps.get(mp, 0) + int(sp.get("count", 1))
                    if maps:
                        sol.append(f'<li>{esc(d.monsters.get(o.get("monster"), {}).get("name", ""))} aparece em: '
                                   + ", ".join(f"{self.a_map(mp)} ({c})" for mp, c in maps.items()) + ".</li>")
                elif t == "collect":
                    objs.append(f'<li>Entregar {o.get("count", 1)}× {self.a_item(o.get("item"))}</li>')
                    drops = sorted(d.drops.get(o.get("item"), []), key=lambda x: -x[1].get("chance", 0))
                    if drops:
                        sol.append("<li>Cai de: " + ", ".join(f'{self.a_monster(m, False)} ({fpct(e.get("chance", 0))})' for m, e in drops) + ".</li>")
                        for m, _ in drops[:1]:
                            mp = [x for x, _ in d.spawns.get(m, [])]
                            if mp:
                                route = d.route(d.character.get("home_map", "town"), mp[0])
                                if len(route) > 1:
                                    sol.append("<li>Caminho: " + " → ".join(self.a_map(x) for x in route) + ".</li>")
                    if d.sellers.get(o.get("item")):
                        sol.append("<li>Também é vendido por " + ", ".join(self.a_npc(n, False) for n in d.sellers[o.get("item")]) + ".</li>")
                elif t == "reach":
                    objs.append(f'<li>Chegar a {self.a_map(o.get("map"))}</li>')
                    route = d.route(d.character.get("home_map", "town"), o.get("map"))
                    if route:
                        sol.append("<li>Caminho: " + " → ".join(self.a_map(x) for x in route) + ".</li>")
                else:
                    objs.append(f"<li>{esc(json.dumps(o, ensure_ascii=False))}</li>")
            rw = q.get("rewards", {})
            rew = []
            if rw.get("xp"):
                rew.append(f'<li>{fnum(rw["xp"])} de experiência</li>')
            if rw.get("gold"):
                rew.append(f'<li>{fnum(rw["gold"])} de ouro</li>')
            rew += [f'<li>{r.get("count", 1)}× {self.a_item(r["id"])}</li>' for r in rw.get("items", [])]
            ch = q.get("lore") or q.get("chapter")
            if ch and os.path.splitext(str(ch))[0] in chapters:
                slug = os.path.splitext(str(ch))[0]
                chap = f'<a href="{R}historia/{slugify(slug)}.html">{esc(self.chapter_title(chapters[slug]))}</a>'
            else:
                chap = '<span class="muted">Ainda não ligada a um capítulo da história.</span>'
            giver = q.get("giver", "")
            sol_html = self.spoiler("a solução", "<ul>" + ("".join(sol) or "<li>Sem dicas extras: os objetivos já dizem tudo.</li>") + "</ul>"
                                    '<p class="small muted">Gerada a partir dos dados do jogo (onde as criaturas aparecem, quem deixa cair o item e os portais entre mapas).</p>',
                                    "onde achar cada objetivo")
            paused = ('<p class="note">Em breve: esta missão está pausada até o chefe dela ganhar a sua masmorra. '
                      'Quem já a tinha ativa mantém o progresso.</p>') if q.get("paused") else ""
            body = f"""<h1>{esc(q['name'])}</h1>{paused}
<div class="cols"><section class="frame"><h2>Missão</h2>{self.ingame(q.get('description', ''), 'Descrição no jogo')}
{self.kv([("Quem dá", self.a_npc(giver) if giver in d.npcs else esc(giver)),
          ("Onde", ", ".join(self.a_map(mp) for mp, _ in d.npc_at.get(giver, []))),
          ("Nível mínimo", str(q.get("level_req", 0)) if q.get("level_req") else "nenhum"),
          ("Repetível", "sim" if q.get("repeatable") else "não"),
          ("Capítulo da história", chap)])}</section>
<section class="frame"><h2>Objetivos</h2><ul>{''.join(objs)}</ul><h2>Recompensas</h2><ul>{''.join(rew) or '<li class="muted">nenhuma</li>'}</ul></section></div>
{sol_html}"""
            self.add(f"missoes/{qid}.html", q["name"], body, "missoes/index.html", "Missão", d.npcs.get(giver, {}).get("name", ""))
            rows.append(f'<td>{self.a_quest(qid)}</td><td>{self.a_npc(giver) if giver in d.npcs else esc(giver)}</td>'
                        f'<td class="num">{q.get("level_req", 0)}</td><td class="num">{fnum(rw.get("xp", 0))}</td><td class="num">{fnum(rw.get("gold", 0))}</td>'
                        f'<td>{", ".join(self.a_item(r["id"], False) for r in rw.get("items", [])) or "—"}</td>')
        head = ['<th data-sort="text">Missão</th>', '<th data-sort="text">Quem dá</th>', '<th class="num" data-sort="num">Nível</th>',
                '<th class="num" data-sort="num">XP</th>', '<th class="num" data-sort="num">Ouro</th>', "Itens"]
        body = (f'<h1>Missões</h1><p class="lead">{len(d.quests)} missões. Fale com o NPC (ele mostra um <strong>!</strong> sobre o nome quando tem missão para você). '
                f'Cada página tem a solução escondida atrás de um aviso de spoiler.</p>{self.table(head, rows)}')
        self.add("missoes/index.html", "Missões", body, "missoes/index.html")

    # ================================================================ mechanics
    def page_mechanics(self):
        d = self.d
        c = d.combat
        spell_gd = os.path.join(self.root, "server", "scripts", "combat", "spell_service.gd")
        combo_max = read_gd_const(spell_gd, "COMBO_MAX") or 4
        combo_step = read_gd_const(spell_gd, "COMBO_STEP") or 0.05
        combo_win = read_gd_const(spell_gd, "COMBO_WINDOW_MS") or 4000
        rune_range = read_gd_const(spell_gd, "RUNE_RANGE") or 7
        conds = read_gd_const(spell_gd, "FIELD_CONDITIONS") or {}
        classes = self.bestiary_classes()
        toc = [("personagem", "Níveis e experiência"), ("movimento", "Movimento"), ("combate", "Combate básico"),
               ("magias", "Fórmula das magias"), ("recargas", "Recargas"), ("combo", "Combo"), ("elementos", "Elementos"),
               ("runas", "Runas"), ("campos", "Campos"), ("bestiario", "Bestiário e charms"), ("chefes", "Chefes e Bosstiary"), ("grupo", "Grupo e XP compartilhada"),
               ("stamina", "Stamina"), ("treino", "Treino"), ("habilidades", "Habilidades"), ("espolio", "Espólio"), ("morte", "Morte e zona de proteção")]
        sec = []
        lv = [2, 5, 10, 20, 30, 50, 100, 200, 500]
        sec.append(("personagem", f"""<p>A experiência total para chegar ao nível N é <code>50 × (N³ − 6N² + 17N − 12) ÷ 3</code> (a tabela clássica); de um nível para o seguinte são <code>50 × (N² − 3N + 4)</code>. <strong>Não há nível máximo.</strong></p>
{self.table(["Nível"] + [f'<th class="num">{x}</th>' for x in lv], ['<td>XP total</td>' + ''.join(f'<td class="num">{fnum(d.xp_for_level(x))}</td>' for x in lv)])}
<p>Todo personagem começa em {self.a_map(d.character.get('start_map', 'town'))} com {fnum(d.character.get('start_gold', 0))} de ouro. Vida e mana crescem a cada nível conforme a <a href="{R}vocacoes/index.html">vocação</a>. Uma conta pode ter até {d.character.get('max_characters_per_account', 5)} personagens; nomes têm de {d.character.get('name_min', 3)} a {d.character.get('name_max', 16)} letras.</p>"""))
        step = c.get("player_step_ms", 250)
        sec.append(("movimento", f"""<p>O mundo é feito de quadrados (SQM). Um passo leva {fms(step)} ({fnum(round(1000 / step, 2), 2)} SQM por segundo); na diagonal leva {fnum(c.get('diagonal_step_multiplier', 1.4))}× mais. Magias de velocidade encurtam o passo (nunca abaixo de 70 ms). Monstros, NPCs e objetos bloqueiam a passagem; jogadores não bloqueiam outros jogadores.</p>"""))
        sec.append(("combate", f"""<ul>
<li>O ataque básico acontece a cada {fms(c['basic_attack_interval_ms'])} enquanto você tem um alvo.</li>
<li><strong>Corpo a corpo e arco:</strong> dano máximo = habilidade × ataque da arma × {fnum(c['melee_attack_factor'])} + nível × {fnum(c['level_damage_factor'])}. Cada golpe sorteia entre {fpct(c['min_damage_ratio'])} e 100% desse máximo. Arcos somam o ataque da flecha.</li>
<li><strong>Chance de acerto à distância:</strong> {fnum(c['distance_base_hit'])}% + {fnum(c['distance_hit_per_skill'])}% por nível de Distance Fighting (máximo {fnum(c['distance_max_hit'])}%).</li>
<li><strong>Varinhas e cetros</strong> gastam mana a cada disparo e causam dano do seu elemento; ignoram defesa e armadura, mas respeitam a tabela elemental.</li>
<li><strong>Contra criaturas:</strong> dano físico é reduzido por um sorteio entre 0 e a defesa (só em golpes corpo a corpo e flechas) e entre 0 e a armadura. Depois vem o <a href="#elementos">elemento</a>.</li>
<li><strong>Seu escudo:</strong> bloqueio efetivo = defesa do escudo × {fnum(c['shield_defense_factor'])} × Shielding ÷ (Shielding + {fnum(c['shielding_half_point'])}); o sorteio fica entre {fpct(c['block_roll_min'])} e 100%. Quanto maior o Shielding, menor o ganho de cada ponto.</li>
<li>Atacar ou ser atacado deixa você <strong>em combate</strong> por {fms(c['battle_lock_ms'])}: não dá para sair do jogo nesse tempo.</li>
<li>Poções têm recarga de {fms(c['potion_cooldown_ms'])}. PvP: {'ativado' if c.get('pvp_enabled') else 'desativado'}.</li></ul>"""))
        sec.append(("magias", f"""<p>Todas as magias e runas de dano e cura usam a mesma regra:</p>
<p><code>resultado = nível × fator_de_nível + habilidade × fator + base</code></p>
<p>O fator de nível é quase sempre 0,2 (ou seja, <strong>nível ÷ 5</strong>). A habilidade é o <strong>Magic Level</strong> nas magias mágicas; nas magias de arma do Warrior e do Archer é <code>habilidade da arma × ataque ÷ 20</code>. Fator e base vêm em pares (mínimo e máximo), e o resultado é sorteado entre os dois. Cada página de magia tem uma calculadora.</p>"""))
        atk = {}
        for s in d.spells.values():
            if s.get("group") == "attack" and not s.get("rune") and s.get("type") != "conjure":
                atk.setdefault(int(s.get("cooldown_ms", 0)), []).append(s)
        tiers = self.table(['<th class="num">Recarga</th>', "Magias de ataque"],
                           [f'<td class="num">{fms(k)}</td><td>{", ".join(self.a_spell(s["id"], False) for s in sorted(v, key=lambda s: s.get("level_req", 0)))}</td>'
                            for k, v in sorted(atk.items())])
        groups = {}
        for s in d.spells.values():
            groups.setdefault(s.get("group"), set()).add(int(s.get("group_cooldown_ms", 0)))
        sec.append(("recargas", f"""<p>Cada magia tem sua própria recarga e também bloqueia o seu <strong>grupo</strong> por um instante: {', '.join(f'{GROUP_PT.get(g, g)} {"/".join(fms(x) for x in sorted(v))}' for g, v in groups.items())}. As magias de ataque seguem faixas de recarga, para que cada vocação tenha uma rotação:</p>{tiers}"""))
        sec.append(("combo", f"""<p>Lançar uma magia de ataque <strong>diferente</strong> da anterior em até {fms(combo_win)} aumenta o combo em um elo: +{fpct(combo_step)} de dano por elo, até ×{combo_max} (+{fpct(combo_step * (combo_max - 1))}). Repetir a mesma magia ou fazer uma pausa zera o combo. O jogo mostra "COMBO xN".</p>"""))
        erows = []
        for e in ELEMENTS:
            weak = [mid for mid, m in d.monsters.items() if float(m.get("resistances", {}).get(e, 0)) < 0]
            imm = [mid for mid, m in d.monsters.items() if float(m.get("resistances", {}).get(e, 0)) >= 1]
            erows.append(f'<td>{self.el(e)}</td><td>{", ".join(self.a_monster(x, False) for x in weak) or "—"}</td><td>{", ".join(self.a_monster(x, False) for x in imm) or "—"}</td>')
        sec.append(("elementos", f"""<p>Há 7 elementos. Cada criatura tem um valor para cada um: negativo é fraqueza (−0,5 = recebe 150%), positivo é resistência (0,3 = recebe 70%) e 1,0 é imunidade. O dano é multiplicado por <code>1 − valor</code>.</p>
{self.table(["Elemento", "Criaturas fracas", "Criaturas imunes"], erows)}"""))
        sec.append(("runas", f"""<ul><li>Use a runa pelo atalho de item ou pela mochila. Runas de ataque e a Binding Rune voam até o seu alvo; sem alvo (e sempre para muralhas e barreiras), o próximo clique no mapa escolhe o quadrado.</li>
<li>Alcance de {rune_range} SQM, com linha de visão, e nunca dentro de uma zona de proteção.</li>
<li>Runas dividem com as magias o bloqueio de {fms(2000)} do grupo.</li>
<li>Para usar é preciso o nível e o Magic Level da runa. Mages e Clerics podem conjurar runas a partir de uma {self.a_item('blank_rune', False)} com mana; Brom vende todas prontas.</li></ul>
<p><a href="{R}magias/index.html">Lista de runas</a>.</p>"""))
        crow = []
        fname = {"fire": "Fogo (queimando)", "energy": "Energia (eletrificado)", "earth": "Veneno (envenenado)"}
        for e, cd in conds.items():
            if "ticks" in cd:
                total = cd.get("first", 0) + sum(cd["ticks"])
                desc = f'{cd.get("first", 0)} ao entrar, depois {len(cd["ticks"])}× {cd["ticks"][0]} (total {total})'
            elif "poison" in cd:
                desc = f'{cd.get("first", 0)} ao entrar, depois começa em {cd["poison"][0]} e cai até 1 (cerca de {cd["poison"][1]} no total)'
            else:
                desc = "—"
            crow.append(f'<td>{esc(fname.get(e, e))}</td><td>{desc}</td><td>a cada {fms(cd.get("interval", 4000))}</td>')
        walkers = []
        for mid, m in d.monsters.items():
            yes, _ = self.fields_walked(m)
            if yes:
                walkers.append(f'<li>{self.a_monster(mid, False)}: ' + ", ".join(f"{f} ({why})" for _, f, why in yes) + "</li>")
        dur = max((s.get("field", {}).get("duration_ms", 0) for s in d.spells.values()), default=0)
        sec.append(("campos", f"""<p>Bombas e muralhas criam campos de fogo, energia ou veneno que duram {fms(dur)}. Entrar num campo (ou ser atingido quando ele aparece) inicia uma condição que continua depois que você sai; entrar de novo a renova.</p>
{self.table(["Campo", "Dano", "Ritmo"], crow) if crow else ''}
<p><strong>Quem pisa em campos:</strong> uma criatura só entra num campo se for imune ao elemento, se costuma andar sobre aquele tipo de campo, ou se estiver presa sem conseguir chegar ao alvo e for atingida — aí ela força a passagem até a condição acabar. As outras dão a volta ou esperam.</p>
<ul>{''.join(walkers)}</ul>"""))
        brow = [f'<td>{esc(CLASS_PT.get(k, k))}</td><td class="num">{" / ".join(fnum(x) for x in v["stages"])}</td><td class="num">{v["charms"]}</td>'
                f'<td>{", ".join(self.a_monster(m, False) for m, mm in d.monsters.items() if self.monster_class(mm) == k) or "—"}</td>' for k, v in classes.items()]
        sec.append(("bestiario", f"""<p>Cada criatura derrotada conta no bestiário de todos que causaram dano a ela. Em três estágios você descobre os atributos, depois os elementos e, por fim, o espólio e onde ela vive. Completar uma criatura dá pontos de charm. (Os charms em si ainda não existem no jogo; os pontos já são guardados.)</p>
{self.table(["Classe", '<th class="num">Abates por estágio</th>', '<th class="num">Pontos de charm</th>', "Criaturas"], brow)}"""))
        p = d.party
        sec.append(("grupo", f"""<ul><li>Um grupo tem até {p['max_members']} membros; convites expiram em {fms(p['invite_timeout_ms'])}.</li>
<li><strong>XP compartilhada</strong> fica ativa quando todos estão online e vivos, no mesmo mapa e a até {p['shared_max_distance_tiles']} SQM do líder, com nível de pelo menos {p['shared_level_ratio_num']}/{p['shared_level_ratio_den']} do maior nível do grupo, e todos ajudaram (atacando ou curando) nos últimos {fms(p['shared_contribution_window_ms'])}.</li>
<li>A experiência de uma criatura é dividida pelo dano causado. A parte do grupo é multiplicada pelo bônus de vocações diferentes (se a criatura der pelo menos {p['shared_xp_min_monster_xp']} XP) e dividida igualmente:
 1 vocação ×{fnum(p['shared_bonus_1_vocation'])}, 2 vocações ×{fnum(p['shared_bonus_2_vocations'])}, 3 vocações ×{fnum(p['shared_bonus_3_vocations'])}, 4 ou mais ×{fnum(p['shared_bonus_4_plus_vocations'])}.</li>
<li>A stamina de cada membro vale só para a própria parte.</li>
<li>O espólio de uma criatura fica reservado por {fms(c['loot_owner_window_ms'])} para quem causou mais dano e para o grupo dele.</li></ul>"""))
        s = d.stamina
        sec.append(("stamina", f"""<p>A stamina vai até {fnum(s['max_stamina_minutes'] // 60)} horas e gasta {fnum(s['drain_per_minute_hunting'])} minuto por minuto em combate.</p>
<ul><li>Acima de {fnum(s['rested_threshold_minutes'] // 60)} h (descansado, as {fnum((s['max_stamina_minutes'] - s['rested_threshold_minutes']) // 60)} primeiras horas): XP ×{fnum(s['rested_xp_multiplier'])}{' para contas Premium; sem Premium, XP normal' if s.get('rested_premium_only') else ''}.</li>
<li>Normal: XP ×{fnum(s['normal_xp_multiplier'])}.</li>
<li>Abaixo de {fnum(s['low_threshold_minutes'] // 60)} h: XP ×{fnum(s['low_xp_multiplier'])}. Sem stamina: XP ×{fnum(s['zero_xp_multiplier'])}.</li>
<li>Ela volta enquanto você está offline, depois de {s['regen_start_after_offline_minutes']} minutos: 1 minuto a cada {fnum(s['regen_offline_minutes_per_point_normal'])} minutos offline (a cada {fnum(s['regen_offline_minutes_per_point_rested'])} na faixa descansada).</li></ul>"""))
        t = d.training
        trainers = [n for n, nn in d.npcs.items() if any(d.items.get(i, {}).get("type") == "training" for i in nn.get("sells", []))]
        sec.append(("treino", f"""<ul><li><strong>Bonecos de treino:</strong> compre uma arma de treino ({', '.join(self.a_item(i, False) for i, x in d.items.items() if x.get('type') == 'training')}) com {', '.join(self.a_npc(n, False) for n in trainers) or 'o treinador'}, fique ao lado de um boneco e use-a. Cada golpe gasta uma carga e dá {fnum(t['dummy_tries_per_tick'])} tentativa de habilidade; o treino de magia gasta {fnum(t['dummy_magic_mana_per_tick'])} de mana por golpe.</li>
<li><strong>Treino offline{' (Premium)' if t.get('offline_premium_only') else ''}:</strong> toque na estátua de treino, escolha uma habilidade e saia do jogo. Conta de {t['offline_min_minutes']} minutos até {fnum(t['offline_max_minutes'] // 60)} horas, com a eficiência da sua <a href="{R}vocacoes/index.html">vocação</a>{f' e {fnum(t.get("offline_premium_bonus", 0) * 100)}% a mais de progresso para o Premium' if t.get('offline_premium_bonus') else ''}.</li></ul>"""))
        rt = [f'<td>{esc(sk["name"])}</td><td class="num">{sk["start_level"]}</td><td class="num">{fnum(sk["base_tries"])}</td>'
              + "".join(f'<td class="num">×{fnum(float(v.get("skill_rates", {}).get(sid, 0)))}</td>' for v in d.vocations.values())
              for sid, sk in d.skills.items()]
        sec.append(("habilidades", f"""<p>Habilidades sobem com o uso: cada golpe, bloqueio ou mana gasta conta uma tentativa. Para passar do nível L exige-se <code>tentativas_base × multiplicador<sup>(L − nível_base)</sup></code>; o multiplicador depende da vocação (1,1 rápido, 1,4 médio, 2,0 lento, 3,0 muito lento).</p>
{self.table(["Habilidade", '<th class="num">Começa em</th>', '<th class="num">Tentativas base</th>'] + [f'<th class="num">{esc(v["name"])}</th>' for v in d.vocations.values()], rt)}"""))
        sec.append(("espolio", f"""<ul><li>O corpo de uma criatura fica no chão por {fms(c['corpse_lifetime_ms'])}.</li>
<li>Nos primeiros {fms(c['loot_owner_window_ms'])}, só quem causou mais dano (e o grupo dele) pode saquear.</li>
<li>O botão LOOT (tecla F) saqueia os corpos a até {c['quick_loot_range']} SQM.</li>
<li>Cada item tem sua própria chance, mostrada nas páginas das criaturas.</li>
<li>A mochila tem {c['player_inventory_slots']} espaços e o depósito {c['storage_slots']}.</li></ul>"""))
        pz_tiles = [x["id"] for x in d.tiles if x.get("pz")]
        sec.append(("morte", f"""<ul><li>Ao morrer você perde {fpct(c['death_xp_loss_ratio'])} da sua experiência total, mas nunca mais que {fpct(c.get('death_xp_max_level_share', 1))} da experiência do seu nível atual (pode cair de nível) e volta em {self.a_map(d.character.get('home_map', 'town'))} com vida e mana cheias. Reforços ativos acabam. Você não perde itens.</li>
<li><strong>Zona de proteção (PZ):</strong> a cidade, o templo, os jardins e as casas são protegidos. Criaturas não entram, ataques em área não atingem quem está lá e runas não podem ser usadas dentro.</li>
<li>Se você cair em combate, o personagem fica no mundo até o combate acabar ({fms(c['logout_linger_ms'])}); entrar de novo retoma o mesmo personagem.</li></ul>
<p class="small muted">Pisos protegidos no jogo: {len(pz_tiles)} tipos de chão (pedras da cidade, templo, madeira, jardins, escadas, grades e escadas do esgoto).</p>"""))
        nav = "<ol>" + "".join(f'<li><a href="#{a}">{esc(t)}</a></li>' for a, t in toc) + "</ol>"
        titles = dict(toc)
        sec.append(("chefes", self.boss_rules_html() + self.bosstiary_html() + f'<p>Veja cada chefe em <a href="{R}chefes/index.html">Chefes</a>.</p>'))
        body = (f'<h1>Mecânicas</h1><p class="lead">Como o jogo funciona por dentro, explicado para jogadores. Todos os números vêm dos arquivos de configuração e do código do servidor.</p>'
                f'<section class="frame toc"><h2>Índice</h2>{nav}</section>'
                + "".join(f'<section class="frame" id="{a}"><h2>{esc(titles[a])}</h2>{h}</section>' for a, h in sec))
        self.add("mecanicas/index.html", "Mecânicas", body, "mecanicas/index.html", "Mecânicas",
                 " ".join(t for _, t in toc))

    # ================================================================ systems
    ## Weaver's Anvil (item tiers), the player market and the Hunters' Lodge
    ## (docs/FORGE.md, docs/MARKET.md, docs/HUNTING.md). Numbers come from forge.json,
    ## hunting.json and market_service.gd.
    def page_systems(self):
        d = self.d
        f = d.forge
        h = d.hunting
        mk = os.path.join(self.root, "server", "scripts", "market", "market_service.gd")
        fee_pct = read_gd_const(mk, "FEE_PCT") or 0.02
        fee_min = read_gd_const(mk, "FEE_MIN") or 20
        fee_max = read_gd_const(mk, "FEE_MAX") or 1000000
        days = read_gd_const(mk, "OFFER_DAYS") or 30
        max_offers = read_gd_const(mk, "MAX_OFFERS") or 100
        slot_pt = {"weapon": "Arma", "body": "Armadura", "head": "Capacete", "legs": "Calças", "feet": "Botas"}
        eff_pt = {"rend": "Rasgo", "sidestep": "Esquiva", "quicken": "Aceleração", "ascend": "Ascensão", "amplify": "Amplificação"}
        what_pt = {
            "rend": "chance de causar 60% a mais de dano (ataques e magias)",
            "sidestep": "chance de evitar por completo o golpe de uma criatura",
            "quicken": "a cada 2 s em combate, chance de reduzir em 2 s todas as recargas de magias",
            "ascend": "chance, ao acertar, de ascender por 7 s: +15% de dano causado e −15% de dano recebido",
            "amplify": "aumenta a chance dos outros efeitos de tier",
        }
        rar_pt = {"common": "Comum", "uncommon": "Incomum", "rare": "Raro", "epic": "Épico", "legendary": "Lendário"}
        # ---- forge
        effects = f.get("effects", {})
        rows = []
        for eid, e in effects.items():
            ch = e.get("chance", [])
            rows.append(f'<td>{esc(slot_pt.get(e.get("slot"), e.get("slot")))}</td><td><strong>{esc(e.get("name", eid))}</strong> ({esc(eff_pt.get(eid, eid))})</td>'
                        f'<td>{esc(what_pt.get(eid, ""))}</td>' + "".join(f'<td class="num">{fnum(x)}%</td>' for x in ((ch[0], ch[4], ch[9]) if len(ch) >= 10 else ())))
        caps = f.get("class_by_rarity", {})
        cap_rows = [f'<td>{esc(rar_pt.get(r, r))}</td><td class="num">{c}</td><td class="num">{f.get("max_tier_by_class", {}).get(str(c), 0)}</td>' for r, c in caps.items()]
        th = f.get("threads", {})
        fu = f.get("fusion", {})
        tr = f.get("transfer", {})
        cv = f.get("convert", {})
        pk = th.get("per_kill", {})
        cls_pt = {"harmless": "inofensivas", "easy": "fáceis", "medium": "médias", "hard": "difíceis", "boss": "chefes"}
        kill_li = "".join(f'<li>Criaturas {cls_pt.get(k, k)}: {fnum(v[0] * 100)}% de chance de {v[1]} fio{"s" if v[1] != 1 else ""}</li>' for k, v in pk.items())
        gold_li = ", ".join(f'classe {k}: {fnum(v)}' for k, v in fu.get("gold_by_class", {}).items())
        knot = f.get("items", {}).get("knot", "thread_knot")
        heart = f.get("items", {}).get("heart", "loom_heart")
        t2k = cv.get("threads_to_knots", [60, 3])
        k2h = cv.get("knots_to_heart", [50, 1])
        forge = f"""<h1>Bigorna do Tecelão (tiers de itens)</h1>
<p class="lead">Na ferraria de {self.a_map('town')}, ao lado de {self.a_npc('blacksmith')}, fica a <strong>Weaver's Anvil</strong> (Bigorna do Tecelão). Nela os itens ganham <strong>tiers</strong> de 1 a 10, e cada tier dá um efeito em combate.</p>
<section class="frame"><h2>Quais itens têm tier</h2>
{self.table(['<th>Espaço</th>', '<th>Efeito</th>', '<th>O que faz</th>', '<th class="num">Tier 1</th>', '<th class="num">Tier 5</th>', '<th class="num">Tier 10</th>'], rows)}
<p class="small muted">Escudos, amuletos, anéis, munição e itens de treino não têm tier. As botas (Amplificação) multiplicam as chances dos outros efeitos: Rasgo tier 10 (11%) com botas tier 10 (+71%) chega a 18,8%.</p></section>
<section class="frame"><h2>Até qual tier</h2><p>A raridade do item define a sua classe, e a classe define o tier máximo.</p>
{self.table(['<th>Raridade</th>', '<th class="num">Classe</th>', '<th class="num">Tier máximo</th>'], cap_rows)}</section>
<section class="frame"><h2>Fios de alma</h2><p>Os <strong>fios de alma</strong> (soul threads) são uma moeda do personagem, ganha ao matar criaturas:</p><ul>{kill_li}</ul>
<p>Você guarda até o seu limite ({th.get('start_cap', 100)} no começo). Subir o limite em 1 custa (limite − {cv.get('raise_cap_base', 75)}) fios, até {th.get('max_cap', 225)}.</p>
<p>Na bigorna: {t2k[0]} fios viram {t2k[1]} {self.a_item(knot)}, e {k2h[0]} nós viram 1 {self.a_item(heart)}. Nós e corações são itens: podem ser vendidos no <a href="{R}sistemas/mercado.html">Mercado</a>.</p></section>
<section class="frame"><h2>Criaturas enfurecidas</h2><ul>
<li>De tempos em tempos, uma criatura comum de um mapa com jogadores fica <strong>enfurecida</strong>: o <strong style="color:#ff3a33">nome fica vermelho</strong> e ela ganha um tom avermelhado.</li>
<li>Ela tem {fnum(f.get('fury', {}).get('hp_mult', 2))}× a vida, bate {fnum((f.get('fury', {}).get('damage_mult', 1.4) - 1) * 100)}% mais forte e dá {fnum(f.get('fury', {}).get('xp_mult', 2))}× a experiência.</li>
<li>Ao morrer, todos que causaram dano ganham {f.get('fury', {}).get('threads', [5, 12])[0]}–{f.get('fury', {}).get('threads', [5, 12])[1]} fios de alma, e o corpo traz {self.a_item(knot)} (às vezes um {self.a_item(heart)}).</li>
<li>Até {f.get('fury', {}).get('max_per_map', 2)} por mapa; a fúria passa depois de {fms(f.get('fury', {}).get('duration_ms', 1800000))}. Chefes e criaturas inofensivas nunca ficam enfurecidos.</li></ul></section>
<section class="frame"><h2>Fusão</h2><ul>
<li>Junte <strong>dois itens iguais com o mesmo tier</strong> na mochila.</li>
<li>Custa {fu.get('threads', 100)} fios de alma e ouro ({gold_li}), vezes o tier + 1.</li>
<li><strong>{fu.get('success', 50)}% de chance:</strong> o primeiro item sobe um tier e o segundo é consumido.</li>
<li><strong>Se falhar:</strong> o primeiro fica como estava e o segundo perde um tier (no tier 0 ele é destruído).</li>
<li>Loom Heart opcional: +{fu.get('heart_success_bonus', 15)}% de chance; outro coração dá {fu.get('heart_protect_chance', 50)}% de chance de salvar o segundo item se falhar.</li></ul></section>
<section class="frame"><h2>Transferência</h2><ul>
<li>Passa o tier de um item (tier 2 ou mais) para outro item <strong>do mesmo espaço e da mesma classe</strong>, com tier 0.</li>
<li>O item novo fica com <strong>um tier a menos</strong> e o antigo é consumido. Sempre dá certo.</li>
<li>Custa {tr.get('threads', 100)} fios, Loom Hearts (classe 2: 1, classe 3: 2, classe 4: 3) e {tr.get('gold_mult', 3)}× o ouro da fusão do tier novo.</li></ul></section>
<p class="small muted">Os itens com tier mostram um losango rosa com o número no canto; o cartão do item mostra o tier e o efeito.</p>"""
        self.add("sistemas/forja.html", "Bigorna do Tecelão", forge, "sistemas/index.html", "Sistema", "tier tiers forja fusão transferência fios de alma")
        # ---- market
        market = f"""<h1>Mercado</h1>
<p class="lead">Compre e venda itens com outros jogadores. Abra um <strong>depósito</strong> e aperte <strong>Market</strong>.</p>
<section class="frame"><h2>Como funciona</h2><ul>
<li><strong>Navegar:</strong> veja o que está à venda (menor preço) e o que estão procurando (maior oferta), os itens do seu depósito, e busque qualquer item. Abra um item para ver as ofertas e as estatísticas dos últimos 30 dias (quantidade, média, menor e maior preço).</li>
<li><strong>Oferta de venda:</strong> os itens saem do seu depósito na hora em que a oferta é criada.</li>
<li><strong>Oferta de compra:</strong> o valor da oferta inteira é pago na hora com as moedas da mochila.</li>
<li><strong>Aceitar:</strong> escolha uma quantidade (pode ser só uma parte) ou "All". O preço é o da oferta. O preço é pago com as <a href="{R}sistemas/moedas.html">moedas</a> da mochila. O que você compra chega no seu depósito; o dinheiro de uma venda vai para a conta no banco do vendedor.</li>
<li><strong>Taxa:</strong> {fnum(fee_pct * 100)}% do total da oferta (mínimo {fnum(fee_min)}, máximo {fnum(fee_max)} de ouro), paga ao criar. Não é devolvida.</li>
<li><strong>Cancelar</strong> (My offers): o que sobrou volta (itens para o depósito, dinheiro para o banco).</li>
<li>As ofertas duram <strong>{days} dias</strong>; depois o que sobrou volta do mesmo jeito.</li>
<li>Se a outra pessoa estiver offline, ela recebe o ouro ou os itens quando entrar no jogo.</li>
<li>Itens com <a href="{R}sistemas/forja.html">tier</a> são vendidos separados por tier, e o tier vai junto.</li></ul></section>
<section class="frame"><h2>Limites</h2><ul><li>Até {max_offers} ofertas ativas por personagem.</li><li>Itens de missão e itens de treino (com cargas) não podem ser negociados.</li><li>Você não pode aceitar ofertas da sua própria conta.</li></ul></section>"""
        self.add("sistemas/mercado.html", "Mercado", market, "sistemas/index.html", "Sistema", "mercado market ofertas compra venda depósito")
        # ---- hunters' lodge
        hm = next((nid for nid, n in d.npcs.items() if n.get("hunt_tasks")), "")
        trows = []
        for t in h.get("tasks", []):
            lv = t.get("level", [1, 0])
            lvl = f"{lv[0]}+" if int(lv[1]) <= 0 else f"{lv[0]}–{lv[1]}"
            mons = ", ".join(self.a_monster(m, icon=False) for m in t["monsters"] if m in d.monsters)
            if t.get("furious"):
                mons = "qualquer criatura <strong>enfurecida</strong> (nome vermelho)"
            extra = "".join(f', {it.get("count", 1)} {self.a_item(it["id"], icon=False)}' for it in t.get("items", []))
            elite = '<strong class="elite">Elite</strong> ' if t.get("elite") else ""
            trows.append(f'<td>{elite}{esc(t["name"])}{extra and "<br><span class=small>+" + extra[2:] + "</span>"}</td><td>{mons}</td>'
                         f'<td class="num">{t["kills"]}</td><td class="num">{lvl}</td><td class="num">{t["points"]}</td><td class="num">{fnum(t["xp"])}</td><td class="num">{fnum(t["gold"])}</td>')
        rank_pt = {"trapper": "Armadilheiro", "tracker": "Rastreador", "beastbreaker": "Quebra-Feras", "trophy_warden": "Guardião de Troféus", "huntmaster": "Mestre da Caçada"}
        ranks = h.get("ranks", [])
        rrows = [f'<td class="num">{r["points"]}</td><td><strong>{esc(r["name"])}</strong> ({esc(rank_pt.get(r["id"], ""))})</td>' for r in ranks]
        srows = []
        for e in h.get("shop", []):
            rk = ranks[int(e["rank"]) - 1]["name"] if 1 <= int(e["rank"]) <= len(ranks) else "?"
            srows.append(f'<td>{self.a_item(e["item"])}</td><td>{esc(rk)}</td><td class="num">{fnum(e["price"])}</td>')
        perk_pt = {"Hunter's title": ("Título de caçador", "Seu rank aparece no seu personagem e quando outros jogadores olham para você."),
                   "Rank shop": ("Loja do rank", "A Huntmaster vende equipamentos só para caçadores do seu rank."),
                   "Trail shortcut": ("Atalho das trilhas", "Na aba Travel da Huntmaster: viajar até a entrada de uma área de caça que você já alcançou (100 de ouro)."),
                   "Lever shortcut": ("Atalho das alavancas", "Na aba Travel: viajar até a alavanca de um chefe que você já enfrentou (300 de ouro)."),
                   "Quick report": ("Relatório rápido", "Entregar tarefas terminadas de qualquer lugar (Menu → Hunters' Lodge), sem voltar à cabana."),
                   "Elite hunts": ("Caçadas de elite", "Tarefas de elite contra criaturas enfurecidas, as feras mais fortes e os chefes, com Loom Hearts e Thread Knots de recompensa.")}
        prows = []
        for p in h.get("perks", []):
            nm, tx = perk_pt.get(p["name"], (p["name"], p["text"]))
            rk = ranks[int(p["rank"]) - 1]["name"] if 1 <= int(p["rank"]) <= len(ranks) else "?"
            prows.append(f'<td>{esc(rk)}</td><td><strong>{esc(nm)}</strong></td><td>{esc(tx)}</td><td>{"Em breve" if p.get("soon") else "Ativo"}</td>')
        who = self.a_npc(hm) if hm else "a Huntmaster"
        lodge = f"""<h1>Cabana dos Caçadores</h1>
<p class="lead">Tarefas de caça, pontos e títulos de caçador. Fale com {who} em {self.a_map('town')}, no jardim leste, e aperte <strong>Hunting tasks</strong>.</p>
<section class="frame"><h2>Como funciona</h2><ul>
<li>Pegue até <strong>{h.get('max_active', 3)} tarefas</strong> ao mesmo tempo. Cada tarefa pede um número de abates de certas criaturas e tem uma faixa de nível.</li>
<li>Todo abate em que você causou dano conta (como nas missões).</li>
<li>Ao completar, volte à Huntmaster: você ganha <strong>pontos da cabana</strong>, experiência e ouro. As tarefas podem ser repetidas.</li>
<li>Desistir de uma tarefa perde os abates dela. Acompanhe o progresso de qualquer lugar em Menu → Hunters' Lodge.</li>
<li>As viagens (aba <strong>Travel</strong>) saem da Huntmaster, nunca durante uma luta, e a taxa é paga com as moedas (depois com o banco).</li>
<li>O XP de uma tarefa é 25% do XP que os próprios abates já deram: o jogo ainda não tem conteúdo para subir de nível rápido.</li></ul></section>
<section class="frame"><h2>Quadro semanal</h2><ul>
<li>Toda segunda-feira, um quadro novo na aba <strong>Weekly</strong>, feito para o seu nível: <strong>4 tarefas de abate</strong> e <strong>2 de entrega</strong> (produtos das criaturas, levados à Huntmaster).</li>
<li>Cada tarefa feita: +1 ponto da cabana, +15 fios de alma e 40 de ouro por nível. <strong>Sem experiência.</strong></li>
<li>Fez todas? Abra o <strong>baú semanal</strong> na Huntmaster: +3 pontos, 1 Loom Heart e 5 Thread Knots.</li></ul></section>
<section class="frame"><h2>Tarefas</h2>{self.table(['<th data-sort="text">Tarefa</th>', '<th>Criaturas</th>', '<th class="num" data-sort="num">Abates</th>', '<th class="num">Nível</th>', '<th class="num" data-sort="num">Pontos</th>', '<th class="num" data-sort="num">XP</th>', '<th class="num" data-sort="num">Ouro</th>'], trows)}</section>
<div class="cols"><section class="frame"><h2>Ranks (títulos)</h2>{self.table(['<th class="num">Pontos</th>', '<th>Rank</th>'], rrows)}<p class="small muted">O rank é o seu título: aparece na janela do personagem e quando alguém olha para você.</p></section>
<section class="frame"><h2>Loja do rank</h2>{self.table(['<th>Item</th>', '<th>Rank</th>', '<th class="num">Ouro</th>'], srows)}<p class="small muted">As cinco peças formam o conjunto Huntsman's Regalia.</p></section></div>
<section class="frame"><h2>Vantagens</h2>{self.table(['<th>Rank</th>', '<th>Vantagem</th>', '<th>O que faz</th>', '<th>Situação</th>'], prows)}<p class="small muted">Todas as vantagens estão ativas.</p></section>"""
        self.add("sistemas/cacadores.html", "Cabana dos Caçadores", lodge, "sistemas/index.html", "Sistema", "tarefas task caçador rank título cabana")
        # ---- outfits (D-071)
        def quest_line(qid):
            q = d.quests.get(qid)
            if not q:
                return "—"
            lvl = f' · nível {q["level_req"]}+' if q.get("level_req") else ""
            return f'{self.a_quest(qid)} com {self.a_npc(q.get("giver", ""), False)}{lvl}'
        orow = []
        for o in d.outfits.get("outfits", []):
            if o.get("hidden"):                           # not released yet: never advertised
                continue
            pics = "".join(f'<img class="px" src="{R}img/outfits/{o["id"]}{s}_walk.gif" width="64" height="64" alt="{esc(o["name"])}">'
                           for s in ("",) if f'img/outfits/{o["id"]}{s}_walk.gif' in self.images)
            how = "Todo personagem já tem" if o.get("base") else quest_line(o.get("quest", ""))
            orow.append(f'<td><span class="inl">{pics}</span></td><td><strong>{esc(o["name"])}</strong></td><td>{how}</td>')
        cols = ", ".join(esc(c["name"]) for c in d.outfits.get("colors", []))
        outfits = f"""<h1>Outfits</h1>
<p class="lead">A aparência do seu personagem, independente da vocação: um guerreiro pode se vestir de Ranger, um mago de Warden. Abra em <strong>Menu → Outfit</strong>.</p>
<section class="frame"><h2>Como funciona</h2><ul>
<li>Os quatro outfits básicos (Warrior, Archer, Mage e Cleric) já vêm com todo personagem.</li>
<li>Os outros são <strong>recompensas de missões</strong>. Cada outfit é um visual completo, sem peças avulsas: os addons foram aposentados, e as missões que davam addons agora dão outfits novos. Quem já tinha addons não perde nada.</li>
<li>Escolha a <strong>cor principal</strong> e a <strong>cor secundária</strong> entre {len(d.outfits.get("colors", []))} cores ({cols}) ou deixe as cores originais. Todo mundo vê o seu visual.</li>
<li>Outfits são só aparência: não mudam atributos nem dão experiência. As missões de outfit não dão XP.</li></ul></section>
<section class="frame"><h2>Todos os outfits</h2>{self.table(['<th>Visual</th>', '<th>Outfit</th>', '<th>Como conseguir</th>'], orow)}</section>"""
        self.add("sistemas/outfits.html", "Outfits", outfits, "sistemas/index.html", "Sistema", "outfit roupa visual cores aparência",
                 "Outfits de Strings: aparências completas para qualquer vocação, com duas cores, conquistadas em missões.")
        # ---- daily chest, achievements, guilds (D-064 .. D-066)
        dd = d.daily.get("days", [])
        def rw(r):
            k = r.get("kind")
            if k == "gold":
                return f'{fnum(r["amount"])} de ouro'
            if k == "threads":
                return f'{r["amount"]} fios de alma'
            if k == "training":     # D-114: the weapon of the character's highest skill
                return "uma arma de treino tecida (1500 cargas)" if r.get("woven") else "uma arma de treino (300 cargas)"
            return f'{r.get("count", 1)} {self.a_item(r["id"], icon=False)}'
        drows = [f'<td class="num">{e["day"]}</td><td>{", ".join(rw(r) for r in e.get("rewards", []))}</td>' for e in dd]
        daily = f"""<h1>Baú diário</h1>
<p class="lead">Entre no jogo todo dia: cada dia seguido abre um baú melhor.</p>
<section class="frame"><h2>Recompensas da semana</h2>{self.table(['<th class="num">Dia</th>', '<th>Recompensa</th>'], drows)}</section>
<section class="frame"><h2>Como funciona</h2><ul>
<li>Um baú por dia (dia do servidor). A janela abre sozinha quando você entra e o baú de hoje está esperando; também fica no botão <strong>Daily</strong> e no Menu.</li>
<li>Abrir no dia seguinte mantém a sequência; <strong>pular um dia volta ao dia 1</strong>. Depois do dia 7 a semana recomeça.</li>
<li>O ouro vai para a mochila (ou para o banco se ela estiver cheia); os itens vão para a mochila (ou para o depósito).</li>
<li>O baú não dá experiência.</li></ul></section>"""
        self.add("sistemas/diario.html", "Baú diário", daily, "sistemas/index.html", "Sistema", "baú diário recompensa login sequência")
        kind_pt = {"kills_total": "abates (todas as criaturas)", "kills": "abates de uma criatura", "level": "nível",
                   "bosses": "chefes diferentes derrotados", "boss_kills": "vitórias contra um chefe", "hunter_rank": "rank de caçador",
                   "max_tier": "maior tier feito na forja", "market_sold": "vendas no mercado", "furious_kills": "criaturas enfurecidas",
                   "daily_best": "maior sequência do baú diário", "quests_done": "missões concluídas", "charms": "charms liberados", "bank": "saldo no banco"}
        arows = [f'<td><strong>{esc(a["name"])}</strong></td><td>{esc(a.get("text", ""))}</td><td>{esc(kind_pt.get(a["kind"], a["kind"]))}</td><td class="num">{a.get("points", 0)}</td>'
                 for a in d.achievements.get("achievements", [])]
        total = sum(int(a.get("points", 0)) for a in d.achievements.get("achievements", []))
        ach = f"""<h1>Conquistas</h1>
<p class="lead">Metas com pontos, alcançadas jogando. Abra pelo botão <strong>Awards</strong> ou Menu → Achievements.</p>
<section class="frame"><h2>Todas as conquistas ({len(arows)}, {total} pontos)</h2>{self.table(['<th data-sort="text">Conquista</th>', '<th>Meta</th>', '<th>Conta</th>', '<th class="num" data-sort="num">Pontos</th>'], arows)}</section>
<section class="frame"><h2>Como funciona</h2><ul><li>O servidor confere seu progresso sozinho; ao alcançar uma meta aparece "ACHIEVEMENT!" em dourado e a data fica registrada.</li>
<li>A janela mostra a barra de progresso de cada uma (abas All / To do / Reached).</li><li>Conquistas dão só pontos: nada de experiência ou itens.</li></ul></section>"""
        self.add("sistemas/conquistas.html", "Conquistas", ach, "sistemas/index.html", "Sistema", "conquistas achievements pontos metas")
        guild = """<h1>Guildas</h1>
<p class="lead">Junte seus amigos numa guilda com nome, cargos e chat próprio. Abra pelo botão <strong>Guild</strong> ou Menu → Guild.</p>
<section class="frame"><h2>Fundar e convidar</h2><ul>
<li>Fundar custa <strong>5.000 de ouro</strong> e pede nível 8. O nome tem de 3 a 24 letras (pode ter espaço e apóstrofo) e não pode repetir.</li>
<li>O líder e os vices convidam qualquer personagem sem guilda, mesmo offline. O convidado aceita (<em>Join</em>) ou recusa na janela da guilda.</li></ul></section>
<section class="frame"><h2>Cargos</h2><ul>
<li><strong>Líder</strong>: faz tudo; promove a vice, rebaixa, passa a liderança e pode desfazer a guilda.</li>
<li><strong>Vice</strong>: convida, expulsa membros e escreve a mensagem do dia.</li>
<li><strong>Membro</strong>: conversa no chat da guilda e pode sair quando quiser.</li>
<li>O líder só sai depois de passar a liderança (ou se estiver sozinho).</li></ul></section>
<section class="frame"><h2>No jogo</h2><ul>
<li>O nome da guilda aparece em roxo <strong>acima do nome</strong> do personagem, no "olhar" e na janela do personagem.</li>
<li>O botão de canal do chat alterna Local → Party → Guild; as mensagens da guilda aparecem com [G] em roxo.</li>
<li>A mensagem do dia aparece para os membros quando entram no jogo.</li></ul></section>"""
        self.add("sistemas/guildas.html", "Guildas", guild, "sistemas/index.html", "Sistema", "guilda guild clã cargos chat")
        # ---- money (D-060)
        bk = next((nid for nid, n in d.npcs.items() if n.get("banker")), "")
        crows = [f'<td>{self.a_item(c)}</td><td class="num">{fnum(v)}</td><td>{esc(t)}</td>' for c, v, t in (
            ("gold_mark", 1, "Cai das criaturas; é a moeda do dia a dia."),
            ("platinum_mark", 100, "100 Gold Marks."),
            ("crystal_mark", 10000, "100 Platinum Marks. Brilha diferente das outras."))]
        imgs = "".join(f'<figure><img class="px" src="{R}img/itens/{i}.png" width="64" height="64" alt=""><figcaption>{c}</figcaption></figure>'
                       for i, c in (("gold_mark", "1 moeda"), ("gold_mark_few", "2 a 9"), ("gold_mark_many", "10 ou mais")))
        who = self.a_npc(bk) if bk else "O banqueiro"
        money = f"""<h1>Moedas</h1>
<p class="lead">O dinheiro do Strings são moedas que você carrega na mochila, como num MMORPG clássico.</p>
<section class="frame"><h2>As três moedas</h2>{self.table(['<th>Moeda</th>', '<th class="num">Vale (ouro)</th>', '<th>Observação</th>'], crows)}
<div class="showcase">{imgs}</div><p class="small muted">A pilha cresce no desenho conforme a quantidade.</p></section>
<section class="frame"><h2>Como funciona</h2><ul>
<li>Cada pilha ocupa um espaço da mochila e guarda até <strong>100 moedas</strong>.</li>
<li>As criaturas deixam <strong>Gold Marks</strong> no corpo: saqueie como qualquer item (se a mochila estiver cheia, as moedas ficam no corpo).</li>
<li>Ao <strong>pagar</strong> (lojas, forja, mercado, cabana), o jogo usa primeiro as moedas menores e troca uma moeda maior só se precisar; o troco volta em moedas. Sem espaço para o troco, a compra não acontece.</li>
<li>Recompensas pagam com o menor número de moedas; com a mochila cheia, o dinheiro vai para a sua conta no banco.</li>
<li><strong>Trocar sem o banqueiro:</strong> toque numa pilha de moedas na mochila. Uma pilha de 100 Gold ou Platinum mostra <em>Change 100 &gt; 1</em>; uma Platinum ou Crystal mostra <em>Break 1 &gt; 100</em>.</li>
<li>O "gold" mostrado no jogo é o valor das moedas que você carrega.</li></ul></section>
<section class="frame"><h2>Banqueiro</h2><p>{who}, na casa do depósito de {self.a_map('town')}, troca as moedas: 100 Gold → 1 Platinum, 1 Platinum → 100 Gold, 100 Platinum → 1 Crystal e 1 Crystal → 100 Platinum. Fale com ele e aperte <strong>Change money</strong>.</p>
<h3>Conta no banco</h3><ul>
<li><strong>Depositar</strong> uma quantia (ou tudo o que você carrega) e <strong>sacar</strong> em moedas (precisa caber na mochila).</li>
<li><strong>Transferir</strong> para outro personagem, mesmo que ele esteja offline.</li>
<li>Quando as moedas da mochila não bastam, lojas, forja, cabana e mercado completam com o saldo do banco.</li>
<li>O dinheiro das vendas no mercado vai para o banco. O saldo aparece na mochila, na janela do personagem, nas lojas, na forja e no mercado.</li></ul></section>"""
        self.add("sistemas/moedas.html", "Moedas", money, "sistemas/index.html", "Sistema", "moedas dinheiro gold platinum crystal banqueiro")
        cards = [("moedas", "Moedas", "Gold, Platinum e Crystal Mark; banco e troca no banqueiro.", 'img/itens/crystal_mark_many.png'),
                 ("diario", "Baú diário", "Um baú por dia, com sequência de 7 dias.", f'img/itens/{heart}.png'),
                 ("conquistas", "Conquistas", "Metas com pontos, alcançadas jogando.", 'img/itens/huntmasters_fang.png'),
                 ("guildas", "Guildas", "Guildas com cargos, convites e chat próprio.", 'img/npcs/banker.png'),
                 ("outfits", "Outfits", "Aparências completas e cores, conquistadas em missões.", 'img/vocacoes/warrior.png'),
                 ("forja", "Bigorna do Tecelão", "Tiers de itens: fusão, transferência e fios de alma.", f'img/itens/{heart}.png'),
                 ("mercado", "Mercado", "Ofertas de compra e venda entre jogadores, no depósito.", f'img/itens/{knot}.png'),
                 ("cacadores", "Cabana dos Caçadores", "Tarefas de caça, ranks, títulos e loja exclusiva.", f'img/npcs/{hm}.png' if hm else '')]
        grid = "".join(f'<a class="card" href="{R}sistemas/{slug}.html"><span class="slot"><img class="px" src="{R}{img}" width="64" height="64" alt=""></span>'
                       f'<span><span class="t">{esc(t)}</span><br><span class="d">{esc(desc)}</span></span></a>' for slug, t, desc, img in cards)
        self.add("sistemas/index.html", "Sistemas", f'<h1>Sistemas</h1><p class="lead">Moedas, baú diário, conquistas, guildas, forja de tiers, mercado entre jogadores e a Cabana dos Caçadores.</p><div class="grid wide">{grid}</div>', "sistemas/index.html")

    # ================================================================ lore
    def chapter_title(self, fn) -> str:
        path = os.path.join(self.root, "docs", "lore", fn)
        try:
            with open(path, encoding="utf-8") as f:
                for line in f:
                    if line.startswith("#"):
                        return line.lstrip("#").strip()
        except OSError:
            pass
        return os.path.splitext(fn)[0]

    ## The History banner: a Weaver writing the world with his strings (art supplied by the
    ## owner, tools/wiki/static/img/historia_tecelao.webp). Shown on top of every History page.
    def lore_banner(self) -> str:
        src = os.path.join(HERE, "static", "img", "historia_tecelao.webp")
        if not os.path.isfile(src):
            return ""
        self.copy_file(src, "img/historia/tecelao.webp")
        return (f'<figure class="lore-banner"><img src="{R}img/historia/tecelao.webp" width="1983" height="793" '
                f'alt="O Tecelão, encapuzado, tece com fios dourados e vermelhos os fragmentos do mundo — a cidade, a floresta, o gelo, o deserto e as masmorras — diante do Trono das Cordas"></figure>')

    def page_lore(self):
        chs = self.lore_chapters()
        banner = self.lore_banner()
        items = []
        for i, fn in enumerate(chs):
            slug = slugify(os.path.splitext(fn)[0])
            title = self.chapter_title(fn)
            with open(os.path.join(self.root, "docs", "lore", fn), encoding="utf-8") as f:
                text = f.read()
            nav = '<p class="crumbs">'
            if i > 0:
                nav += f'<a href="{R}historia/{slugify(os.path.splitext(chs[i - 1])[0])}.html">← capítulo anterior</a> · '
            nav += f'<a href="{R}historia/index.html">todos os capítulos</a>'
            if i + 1 < len(chs):
                nav += f' · <a href="{R}historia/{slugify(os.path.splitext(chs[i + 1])[0])}.html">próximo capítulo →</a>'
            nav += "</p>"
            body = f'{banner}<article class="lore frame">{markdown(text)}</article>{nav}'
            self.add(f"historia/{slug}.html", title, body, "historia/index.html", "História")
            items.append(f'<li><a href="{R}historia/{slug}.html">{esc(title)}</a></li>')
        if not items:
            self.add("historia/em-breve.html", "Em breve", '<h1>Em breve</h1><p class="lead">A história de Strings está sendo escrita pelo criador do jogo e aparecerá aqui.</p>',
                     "historia/index.html", "História")
            items.append(f'<li><a href="{R}historia/em-breve.html">Em breve</a></li>')
        body = (f'{banner}<h1>História</h1><p class="lead">A história do mundo, escrita pelo criador do jogo. Os capítulos aparecem aqui assim que são publicados; nada nesta seção é inventado pela wiki.</p>'
                f'<section class="frame"><h2>Capítulos</h2><ol>{"".join(items)}</ol>'
                f'<p class="muted">Próximos capítulos: em breve.</p></section>')
        self.add("historia/index.html", "História", body, "historia/index.html")

    # ================================================================ guides
    ## Step-by-step guides for players (docs/guides/NN_*.md, pt-BR): how to finish a dungeon's
    ## quests and puzzles and reach its boss. One is written with every new dungeon
    ## (docs/DUNGEONS.md). Rendered like the History chapters; README.md is skipped.
    def guide_files(self) -> list:
        gdir = os.path.join(self.root, "docs", "guides")
        if not os.path.isdir(gdir):
            return []
        return [fn for fn in sorted(os.listdir(gdir)) if fn.endswith(".md") and fn.upper() != "README.MD" and re.match(r"^\d+", fn)]

    def page_guides(self):
        items = []
        for fn in self.guide_files():
            with open(os.path.join(self.root, "docs", "guides", fn), encoding="utf-8") as f:
                text = f.read()
            # its pictures (docs/guides/img/...) go to img/guias/ in the site
            for pic in re.findall(r"^!\[[^\]]*\]\(([a-z0-9_/.-]+\.(?:png|webp|jpg))\)\s*$", text, re.M):
                src = os.path.join(self.root, "docs", "guides", pic)
                if os.path.isfile(src):
                    self.copy_file(src, "img/guias/" + pic)
                else:
                    self.warn(f"guia {fn}: imagem {pic} não encontrada")
            lines = text.splitlines()
            title = next((ln.lstrip("#").strip() for ln in lines if ln.startswith("#")), os.path.splitext(fn)[0])
            lead = next((ln.strip() for ln in lines if ln.strip() and not ln.startswith("#")), "")
            slug = slugify(re.sub(r"^\d+_", "", os.path.splitext(fn)[0]))
            body = (f'<p class="crumbs"><a href="{R}guias/index.html">← todos os guias</a></p>'
                    f'<article class="guide frame">{markdown(text)}</article>')
            self.add(f"guias/{slug}.html", title, body, "guias/index.html", "Guia", "guia passo a passo masmorra dungeon")
            items.append(f'<li><a href="{R}guias/{slug}.html">{esc(title)}</a><br><span class="muted">{md_inline(lead)}</span></li>')
        if not items:
            items.append('<li class="muted">Nenhum guia ainda.</li>')
        body = ('<h1>Guias</h1><p class="lead">Passo a passo das masmorras: as missões de acesso, os enigmas lá dentro e '
                f'como chegar à sala do chefe.</p><section class="frame"><ul>{"".join(items)}</ul></section>')
        self.add("guias/index.html", "Guias", body, "guias/index.html")

    # ================================================================ changelog
    def changelog_entries(self) -> list:
        """Player-facing changes: each docs/DECISIONS.md entry with a summary in changelog_pt.json.
        Internal entries (null) and entries without a summary are never public. A decision not
        committed yet ships with this build, so it takes the build date (never "sem data")."""
        path = os.path.join(self.root, "docs", "DECISIONS.md")
        try:
            with open(path, encoding="utf-8") as f:
                text = f.read()
        except OSError:
            return []
        with open(os.path.join(HERE, "changelog_pt.json"), encoding="utf-8") as f:
            curated = json.load(f)
        today = datetime.date.today().isoformat()
        out = []
        for m in re.finditer(r"^## (D-\d+)\s*[—-]?\s*(.*)$", text, re.M):
            did = m.group(1)
            c = curated.get(did, "missing")
            if c == "missing":
                self.warn(f"{did} sem resumo em tools/wiki/changelog_pt.json (não publicado)")
                continue
            if not c or not c.get("text"):
                continue                                   # internal change: never public
            tag = c.get("tag") if c.get("tag") in CHANGE_TAGS else "melhoria"
            out.append({"id": did, "title": c["title"], "text": c["text"], "tag": tag,
                        "icon": c.get("icon") or CHANGE_TAGS[tag][1],
                        "date": self.git["decision_dates"].get(did) or today})
        return out

    @staticmethod
    def date_pt(iso: str) -> tuple:
        y, mo, dd = iso.split("-")
        return dd, f"{MONTHS_PT[int(mo) - 1]} {y}"

    def change_item(self, e) -> str:
        label = CHANGE_TAGS[e["tag"]][0]
        txt = f'<a href="{e["href"]}">{esc(e["text"])}</a>' if e.get("href") else esc(e["text"])
        return (f'<li class="cl-item"><div class="cl-top"><span class="cl-ico" aria-hidden="true">{e["icon"]}</span>'
                f'<strong class="cl-name">{esc(e["title"])}</strong><span class="badge b-{e["tag"]}">{esc(label)}</span></div>'
                f'<p>{txt}</p></li>')

    def page_changelog(self):
        entries = self.changelog_entries()
        for fn in self.lore_chapters():
            dt = self.git.get("lore_dates", {}).get(fn)
            if dt:
                slug = slugify(os.path.splitext(fn)[0])
                entries.append({"id": "lore-" + slug, "date": dt, "title": "Novo capítulo da História", "tag": "conteudo", "icon": "📖",
                                "text": self.chapter_title(fn), "href": f"{R}historia/{slug}.html"})
        by_date = OrderedDict()
        for e in sorted(entries, key=lambda e: (e["date"], e["id"]), reverse=True):
            by_date.setdefault(e["date"], []).append(e)
        order = list(CHANGE_TAGS)
        blocks = []
        for dt, es in by_date.items():
            es.sort(key=lambda e: (order.index(e["tag"]), e["id"]))
            heads = [re.sub(r"\s*\(.*?\)", "", e["title"]) for e in es[:2]]
            headline = " & ".join(heads) + (f" e mais {len(es) - 2}" if len(es) > 2 else "")
            dd, my = self.date_pt(dt)
            blocks.append(f'<section class="cl-day frame" id="d-{dt}"><header class="cl-head"><time class="cl-date" datetime="{dt}">'
                          f'<span class="cl-dd">{dd}</span><span class="cl-my">{my}</span></time><h2 class="cl-title">{esc(headline)}</h2></header>'
                          f'<ul class="cl-list">{"".join(self.change_item(e) for e in es)}</ul></section>')
        # only real releases (v1, v1.2...) are public; development tags are not
        rel = [t for t in self.git["tags"] if re.match(r"^v\d", t[0])]
        tags = ""
        if rel:
            tags = '<section class="frame"><h2>Versões</h2><ul>' + "".join(f'<li><strong>{esc(t)}</strong> ({esc(dt)}) {esc(s)}</li>' for t, dt, s in rel) + "</ul></section>"
        legend = "".join(f'<span class="badge b-{k}">{esc(v[0])}</span>' for k, v in CHANGE_TAGS.items())
        body = (f'<h1>Atualizações</h1><p class="lead">O que mudou no jogo, do mais novo para o mais antigo.</p>'
                f'<p class="cl-legend small muted">Categorias: {legend}</p>{tags}{"".join(blocks)}')
        self.add("atualizacoes.html", "Atualizações", body, "atualizacoes.html", "Página", "changelog novidades",
                 "As atualizações de Strings: novidades, conteúdo, melhorias e balanceamento, do mais novo para o mais antigo.")
        self.latest = [e for es in by_date.values() for e in es][:6]

    # ================================================================ screenshots
    # The public gallery shows the game as players see it: no development proofs (tile
    # contact sheets, before/after, animation strips), no internal tools (map editor).
    # (folder, fnmatch pattern, title), in the order shown.
    PUBLIC_GALLERY = [
        ("docs/art_screens/pc", "*.png", "O jogo no PC"),
        ("docs/art_screens/integration/spells", "*.gif", "Magias em ação"),
    ]
    # never public: tools, contact sheets and crops made while developing
    GALLERY_SKIP = ("editor", "contact", "icons_", "roster", "_strip", "_zoom", "closeup")

    def page_screens(self):
        import fnmatch
        blocks, n = [], 0
        for i, (g, pattern, title) in enumerate(self.PUBLIC_GALLERY):
            top = os.path.join(self.root, g)
            if not os.path.isdir(top):
                continue
            files = sorted(f for f in os.listdir(top) if fnmatch.fnmatch(f, pattern) and os.path.isfile(os.path.join(top, f))
                           and not any(k in f.lower() for k in self.GALLERY_SKIP))
            figs = []
            for fn in files:
                src_rel = f"{g}/{fn}"
                if self.inside_repo:
                    url = R + os.path.relpath(os.path.join(self.root, src_rel), self.out).replace(os.sep, "/")
                else:
                    self.copy_file(os.path.join(self.root, src_rel), f"screens/{src_rel}")
                    url = f"{R}screens/{src_rel}"
                cap = os.path.splitext(fn)[0].lstrip("0123456789_").replace("game_", "").replace("_", " ").capitalize()
                figs.append(f'<figure><a href="{esc(url)}"><img src="{esc(url)}" loading="lazy" alt="{esc(cap)}"></a><figcaption>{esc(cap)}</figcaption></figure>')
                n += 1
            if figs:
                blocks.append(f'<details{" open" if i == 0 else ""}><summary>{esc(title)} ({len(figs)})</summary><div class="gallery">{"".join(figs)}</div></details>')
        body = (f'<h1>Galeria</h1><p class="lead">{n} capturas reais do jogo. '
                f'Clique numa imagem para vê-la em tamanho real.</p>{"".join(blocks)}')
        self.add("screenshots.html", "Galeria", body, "screenshots.html", "Página", "imagens galeria screenshots",
                 "Galeria de Strings: capturas reais do jogo no PC e magias em ação.")

    # ================================================================ home
    def play_link(self) -> tuple:
        """(href, attributes) of the "Jogar agora" button: the official link from site.json, or
        the Jogar page while there is none."""
        url = self.cfg.get("play_url")
        if url:
            return esc(url), ' target="_blank" rel="noopener"'
        return f"{R}jogar.html", ""

    def page_play(self):
        url = self.cfg.get("play_url")
        if url:
            box = (f'<p class="lead">Baixe ou abra o Strings pelo link oficial:</p>'
                   f'<p class="cta"><a class="btn btn-play" href="{esc(url)}" target="_blank" rel="noopener">{esc(self.cfg.get("play_label") or "Jogar agora")}</a></p>')
        else:
            box = ('<p class="lead">O link oficial para jogar o Strings ainda não foi publicado. Assim que estiver disponível, ele aparece nesta página '
                   'e no botão <strong>Jogar agora</strong> da página inicial.</p>')
        body = (f'<h1>Jogar Strings</h1><section class="frame play-box">{box}</section>'
                f'<section class="frame"><h2>Enquanto isso</h2><ul>'
                f'<li><a href="{R}index.html#comecar">Como começar</a>: os primeiros passos de um personagem novo.</li>'
                f'<li><a href="{R}vocacoes/index.html">Vocações</a>: escolha entre {", ".join(esc(v["name"]) for v in self.d.vocations.values())}.</li>'
                f'<li><a href="{R}historia/index.html">História</a>: o universo das Cordas.</li>'
                f'<li><a href="{R}atualizacoes.html">Atualizações</a>: o que mudou no jogo.</li></ul></section>')
        self.add("jogar.html", "Jogar", body, "jogar.html", "Página", "jogar baixar download play",
                 "Como jogar Strings, MMORPG 2D em pixel art para PC e celular.")

    def page_home(self):
        d = self.d
        first = [q for q in d.quests.values() if not q.get("level_req")]
        starters = sorted(d.monsters.values(), key=lambda m: m["xp"])[:3]
        latest = "".join(self.change_item(e) for e in getattr(self, "latest", []))
        counts = [("criaturas/index.html", "Criaturas", len(d.monsters)), ("chefes/index.html", "Chefes", sum(1 for m in d.monsters.values() if m.get("is_boss"))),
                  ("itens/index.html", "Itens", len(d.items)), ("magias/index.html", "Magias e runas", len(d.spells)),
                  ("mapas/index.html", "Mapas", len(d.maps)), ("npcs/index.html", "NPCs", len(d.npcs)), ("missoes/index.html", "Missões", len(d.quests))]
        count_cards = "".join(f'<a class="card" href="{R}{p}"><span><span class="t">{n}</span><br><span class="d">{esc(t)}</span></span></a>' for p, t, n in counts)
        hero_img = f'<img class="shot px" src="{R}img/ui/login_bg.png" width="960" height="540" alt="Hollowmere, a cidade inicial de Strings">' if "img/ui/login_bg.png" in self.images else ""
        bg = f' style="background-image:url({R}img/historia/tecelao.webp)"' if "img/historia/tecelao.webp" in self.images else ""
        home = d.character.get("home_map", "town")
        hunts = [mid for mid in d.maps if any(t == mid for _, t, _ in d.links.get(home, [])) and d.map_monsters.get(mid)]
        play_href, play_attr = self.play_link()

        def pic(rel, alt=""):
            return f'<img class="px" src="{R}{rel}" width="48" height="48" alt="{esc(alt)}">' if rel in self.images else ""

        boss = next((mid for mid, m in d.monsters.items() if m.get("is_boss")), "")
        feats = [("Explore", "Cidades, cavernas, florestas, desertos, pântanos e masmorras.", "mapas/index.html", pic("img/criaturas/wolf.png")),
                 ("Evolua", "Suas habilidades evoluem conforme você realmente as utiliza.", "mecanicas/index.html",
                  pic(f"img/vocacoes/{next(iter(d.vocations), '')}.png")),
                 ("Jogue junto", "Parties, guildas, chefes, mercado e progressão compartilhada.", "sistemas/index.html", pic(f"img/criaturas/{boss}.png"))]
        feat_html = "".join(f'<a class="feat" href="{R}{href}"><span class="feat-ic">{img}</span><span><span class="feat-t">{esc(t)}</span>'
                            f'<span class="feat-d">{esc(dsc)}</span></span></a>' for t, dsc, href, img in feats)
        body = f"""<section class="hero2"{bg}><div class="hero2-in">
<p class="hero-kicker">MMORPG 2D · pixel art · PC e celular</p>
<h1 class="hero-title">Strings</h1>
<p class="hero-tag">“Um MMORPG 2D onde cada mundo é apenas um fio de uma realidade maior.”</p>
<p class="hero-desc">Explore um mundo persistente, evolua suas habilidades através do uso, enfrente criaturas, descubra segredos e construa sua história em um universo conectado pelas Cordas.</p>
<p class="cta"><a class="btn btn-play" href="{play_href}"{play_attr}>{esc(self.cfg.get("play_label") or "Jogar agora")}</a>
<a class="btn btn-ghost" href="#conhecer">Conhecer o mundo</a></p></div></section>
<div class="feats">{feat_html}</div>
<div class="hero" id="conhecer"><div><h2>O mundo de Strings</h2>
<p class="lead">Um MMORPG 2D em pixel art, visto de cima, para celular (Android) e PC. Você caça criaturas em tempo real, evolui habilidades pelo uso, forma grupos com experiência compartilhada e explora um mundo costurado a partir de fragmentos de outras realidades.</p>
<p>O servidor decide tudo o que acontece no mundo (o jogo só envia suas intenções), então todos veem a mesma coisa e ninguém trapaceia na velocidade ou no dano.</p>
<p><a href="{R}historia/index.html">Leia a história do universo →</a></p></div><div>{hero_img}</div></div>
<section class="frame" id="comecar"><h2>Como começar</h2><ol>
<li>Crie uma conta e um personagem e escolha uma <a href="{R}vocacoes/index.html">vocação</a>.</li>
<li>Você começa em {self.a_map(d.character.get('start_map', 'town'))} com {fnum(d.character.get('start_gold', 0))} de ouro e o equipamento da sua vocação.</li>
<li>Converse com os <a href="{R}npcs/index.html">NPCs</a> da cidade: {', '.join(self.a_npc(n, False) for n in d.npcs)}. Quem tem missão mostra um <strong>!</strong> sobre o nome.</li>
{('<li>Primeira missão: ' + ', '.join(self.a_quest(q['id']) + ' com ' + self.a_npc(q.get('giver', ''), False) for q in first) + '.</li>') if first else ''}
<li>Saia pelos portões para caçar em {', '.join(self.a_map(m) for m in hunts) or 'áreas próximas'}. Criaturas mais fáceis: {', '.join(self.a_monster(m['id'], False) for m in starters)}.</li>
<li>Compre poções com {self.a_npc('merchant', False) if 'merchant' in d.npcs else 'o mercador'} e venda o espólio das caçadas. Veja também as <a href="{R}mecanicas/index.html">mecânicas</a>.</li></ol>
<p class="small muted">Controles: joystick ou WASD/setas para andar (Q, E, Z, C na diagonal), ATK ou Espaço para atacar, 1–6 para magias, F1/F2 para poções, F para saquear.</p></section>
<section class="frame"><h2>Vocações</h2><div class="grid wide">{''.join(getattr(self, 'voc_cards', []))}</div></section>
<div class="cols"><section class="frame"><h2>Últimas atualizações</h2><ul class="cl-list">{latest}</ul><p><a href="{R}atualizacoes.html">Todas as atualizações →</a></p></section>
<section class="frame"><h2>Nesta wiki</h2><div class="grid">{count_cards}</div></section></div>"""
        self.add("index.html", "Início", body, "index.html", "Página", "inicio home",
                 "Strings é um MMORPG 2D em pixel art para PC e celular. Wiki oficial com vocações, criaturas, itens, mapas, missões e atualizações.")


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description="Gera a wiki de Strings a partir dos dados do jogo.")
    ap.add_argument("--root", default=REPO, help="raiz do repositório do jogo (padrão: detectada)")
    ap.add_argument("--out", default=None, help="pasta de saída (padrão: <root>/wiki)")
    ap.add_argument("--copy-screens", action="store_true",
                    help="copia as screenshots de docs/ para a saída (para publicar só a pasta gerada, ex.: GitHub Pages)")
    ap.add_argument("--quiet", action="store_true")
    a = ap.parse_args(argv)
    out = a.out or os.path.join(a.root, "wiki")
    Site(a.root, out, a.quiet, a.copy_screens).build()
    return 0


if __name__ == "__main__":
    sys.exit(main())
