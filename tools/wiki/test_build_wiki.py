#!/usr/bin/env python3
"""Tests for the wiki generator: builds into a temp dir and checks coverage and links.

    python3 tools/wiki/test_build_wiki.py        (or: python3 -m unittest tools/wiki/test_build_wiki.py)
"""
import html as htmllib
import json
import os
import re
import shutil
import sys
import tempfile
import unittest
from html.parser import HTMLParser
from urllib.parse import unquote, urlsplit

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import build_wiki  # noqa: E402

ROOT = build_wiki.REPO


class Links(HTMLParser):
    def __init__(self):
        super().__init__()
        self.refs, self.ids = [], set()

    def handle_starttag(self, tag, attrs):
        a = dict(attrs)
        if "id" in a:
            self.ids.add(a["id"])
        for k in ("href", "src"):
            if a.get(k):
                self.refs.append(a[k])
        style = a.get("style") or ""
        for m in re.finditer(r"url\('([^']+)'\)", style):
            self.refs.append(m.group(1))


def load(name):
    with open(os.path.join(ROOT, "resources", "data", name), encoding="utf-8") as f:
        return json.load(f)


class WikiTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.mkdtemp(prefix="wiki_test_")
        cls.out = os.path.join(cls.tmp, "site")
        cls.stats = build_wiki.Site(ROOT, cls.out, quiet=True).build()

    @classmethod
    def tearDownClass(cls):
        shutil.rmtree(cls.tmp, ignore_errors=True)

    def page(self, rel):
        path = os.path.join(self.out, rel)
        self.assertTrue(os.path.isfile(path), f"missing page {rel}")
        with open(path, encoding="utf-8") as f:
            return f.read()

    def test_every_monster_has_a_page(self):
        for m in load("monsters.json")["monsters"]:
            html = self.page(f"criaturas/{m['id']}.html")
            self.assertIn(htmllib.escape(m["name"]), html)
            if m.get("is_boss"):
                self.page(f"chefes/{m['id']}.html")

    def test_every_item_has_a_page(self):
        for it in load("items.json")["items"]:
            self.assertIn(htmllib.escape(it["name"]), self.page(f"itens/{it['id']}.html"))

    def test_every_spell_has_a_page(self):
        for s in load("spells.json")["spells"]:
            html = self.page(f"magias/{s['id']}.html")
            self.assertIn(htmllib.escape(s["name"]), html)
            if s.get("words"):
                self.assertIn(s["words"], html)

    def test_every_map_has_a_page_and_render(self):
        private = set(build_wiki.Data(ROOT).private_maps)
        for fn in os.listdir(os.path.join(ROOT, "resources", "maps")):
            if fn.endswith(".json"):
                mid = fn[:-5]
                if mid in private:            # development maps no player can reach stay out
                    self.assertFalse(os.path.exists(os.path.join(self.out, "mapas", mid + ".html")), mid)
                    continue
                self.page(f"mapas/{mid}.html")
                self.assertTrue(os.path.getsize(os.path.join(self.out, "img", "mapas", mid + ".png")) > 1000)

    def test_every_npc_quest_and_vocation_has_a_page(self):
        for n in load("npcs.json")["npcs"]:
            self.assertIn(htmllib.escape(n["name"]), self.page(f"npcs/{n['id']}.html"))
        for q in load("quests.json")["quests"]:
            html = self.page(f"missoes/{q['id']}.html")
            self.assertIn(htmllib.escape(q["name"]), html)
            self.assertIn('class="spoiler"', html)
        for v in load("vocations.json")["vocations"]:
            self.page(f"vocacoes/{v['id']}.html")

    def test_sections_exist(self):
        for rel, _ in build_wiki.SECTIONS:
            self.page(rel)
        self.assertTrue(os.path.isfile(os.path.join(self.out, "js", "search-index.js")))

    def test_lore_is_the_owners_text(self):
        ldir = os.path.join(ROOT, "docs", "lore")
        chapters = [f for f in sorted(os.listdir(ldir)) if re.match(r"^\d+.*\.md$", f)] if os.path.isdir(ldir) else []
        if not chapters:
            self.page("historia/em-breve.html")
            return
        for fn in chapters:
            html = self.page(f"historia/{build_wiki.slugify(fn[:-3])}.html")
            with open(os.path.join(ldir, fn), encoding="utf-8") as f:
                first_para = next(line.strip() for line in f if line.strip() and not line.startswith("#"))
            self.assertIn(build_wiki.md_inline(first_para), html)

    def test_no_broken_internal_links(self):
        ids = {}
        refs = []
        for dirpath, _, files in os.walk(self.out):
            for fn in files:
                if not fn.endswith(".html"):
                    continue
                path = os.path.join(dirpath, fn)
                p = Links()
                with open(path, encoding="utf-8") as f:
                    p.feed(f.read())
                ids[os.path.normpath(path)] = p.ids
                refs += [(path, r) for r in p.refs]
        self.assertGreater(len(refs), 1000)
        broken = []
        for page, ref in refs:
            u = urlsplit(ref)
            if u.scheme in ("http", "https", "mailto", "data") or ref.startswith("//"):
                continue
            target = os.path.normpath(os.path.join(os.path.dirname(page), unquote(u.path))) if u.path else os.path.normpath(page)
            if not os.path.exists(target):
                broken.append(f"{os.path.relpath(page, self.out)} -> {ref}")
            elif u.fragment and target.endswith(".html") and u.fragment not in ids.get(target, set()):
                broken.append(f"{os.path.relpath(page, self.out)} -> {ref} (anchor)")
        self.assertEqual(broken, [], "broken links:\n" + "\n".join(broken[:50]))

    def test_only_allowed_remote_resources(self):
        for dirpath, _, files in os.walk(self.out):
            for fn in files:
                if fn.endswith((".html", ".js", ".css")):
                    with open(os.path.join(dirpath, fn), encoding="utf-8") as f:
                        text = f.read()
                    for m in re.finditer(r"""(?:src|href)=["'](https?://[^"']+)""", text):
                        host = urlsplit(m.group(1)).netloc
                        if host.endswith(("fonts.googleapis.com", "fonts.gstatic.com")):
                            continue
                        # plain outgoing links (<a>, the canonical address) are fine; scripts/styles from elsewhere are not
                        if re.search(r'<link rel="canonical"[^>]*$', text[max(0, m.start() - 40):m.start()]):
                            continue
                        self.assertNotRegex(text[max(0, m.start() - 40):m.start()], r"<(script|link)[^>]*$", m.group(1))

    def test_public_pages_hide_internal_development_notes(self):
        bad = ["tools/wiki", "build_wiki", "v-pre-cloud", "cloud agents", "sem data", "melhoria(s) interna(s)", "kit_showcase"]
        for dirpath, _, files in os.walk(self.out):
            for fn in files:
                if fn.endswith((".html", ".js")):
                    with open(os.path.join(dirpath, fn), encoding="utf-8") as f:
                        text = f.read()
                    for b in bad:
                        self.assertNotIn(b, text, f"{fn}: {b}")

    def test_changelog_is_for_players(self):
        html = self.page("atualizacoes.html")
        self.assertIn('class="cl-day', html)
        self.assertIn('class="badge b-', html)
        self.assertNotIn("Ajustes e correções", html)
        self.assertRegex(html, r'<span class="cl-dd">\d\d</span><span class="cl-my">[A-Z]{3} \d{4}</span>')

    def test_names_are_not_doubled(self):
        for fn, key in (("items.json", "items"), ("monsters.json", "monsters"), ("spells.json", "spells")):
            for x in load(fn)[key]:
                self.assertNotRegex(x["name"], r"\b(\w+) \1\b", x["id"])

    def test_creatures_hide_the_bestiary_behind_spoilers(self):
        for m in load("monsters.json")["monsters"]:
            html = self.page(f"criaturas/{m['id']}.html")
            self.assertEqual(html.count('<details class="spoiler">'), 3, m["id"])
            self.assertIn("Informações básicas", html)
            if m.get("is_boss"):
                self.assertIn('<details class="spoiler">', self.page(f"chefes/{m['id']}.html"))

    def test_seo_and_menu(self):
        home = self.page("index.html")
        self.assertIn("<title>Strings Wiki — MMORPG 2D</title>", home)
        self.assertIn('class="btn btn-play"', home)
        self.assertIn('id="comecar"', home)
        self.assertIn("<title>Wolf — Criaturas | Strings Wiki</title>", self.page("criaturas/wolf.html"))
        self.assertIn("<title>Warrior — Vocações | Strings Wiki</title>", self.page("vocacoes/warrior.html"))
        for rel in ("index.html", "criaturas/wolf.html", "itens/broadsword.html"):
            html = self.page(rel)
            self.assertIn('property="og:title"', html)
            self.assertIn('name="description"', html)
            self.assertEqual(html.count("<h1"), 1, rel)
            for group in ("Jogo", "Mundo", "Combate", "Strings"):
                self.assertIn(f'<span class="ng-t">{group}</span>', html)

    def test_rebuild_is_deterministic(self):
        out2 = os.path.join(self.tmp, "site2")
        build_wiki.Site(ROOT, out2, quiet=True).build()
        for rel in ("criaturas/wolf.html", "itens/index.html", "mecanicas/index.html", "img/mapas/town.png",
                    "img/criaturas/wolf_walk.gif", "js/search-index.js"):
            with open(os.path.join(self.out, rel), "rb") as a, open(os.path.join(out2, rel), "rb") as b:
                self.assertEqual(a.read(), b.read(), rel)


if __name__ == "__main__":
    unittest.main(verbosity=2)
