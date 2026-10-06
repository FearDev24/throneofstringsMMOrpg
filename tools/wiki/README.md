# Strings wiki generator

`build_wiki.py` builds the player wiki (Brazilian Portuguese) from the game's own files, so it
never goes out of date. In-game names (items, monsters, spells, maps, NPCs) stay exactly as in
the game. The wiki only **reads** game data; it never changes it.

## Rebuild

```bash
python3 tools/wiki/build_wiki.py                # writes wiki/ (commit it after data changes)
python3 tools/wiki/build_wiki.py --out /tmp/w   # anywhere else; screenshots are copied
python3 tools/wiki/test_build_wiki.py           # coverage + broken-link tests (~10 s)
```

Python 3.9+ standard library only: no Pillow, no network. PNGs are decoded and encoded, maps
rendered and GIFs written in pure Python (`imaging.py`, `maprender.py`). A full build takes about
5 seconds. Open `wiki/index.html` straight from disk, or publish the folder.

Re-run it after any change to `resources/data/*.json`, `resources/maps/*.json`, `assets/`,
`docs/lore/`, `docs/DECISIONS.md` or the screenshots: every page is regenerated.

## Inputs

| Source | Used for |
|---|---|
| `resources/data/*.json` | creatures, bosses, items, spells and runes, SQM areas, vocations, NPCs, quests, tiles, configs |
| `resources/maps/*.json` | map renders (real tile art), spawns, NPC places, portals, routes between maps |
| `assets/` | sprites: monster idle/walk GIFs, item/spell icons, NPC and vocation sprites, fields, corpses |
| `server/scripts/...gd` | a few rule constants read from code: bestiary stages and charm points, combo, rune range, field conditions |
| `docs/lore/NN_*.md` | the História section (the owner's text, rendered from Markdown; `README.md` there is skipped). No chapters = an "Em breve" page |
| `docs/DECISIONS.md` + `changelog_pt.json` | the Atualizações page: one player-facing entry per decision (title, text, category tag, optional icon), grouped by the date git first saw it |
| `descriptions_pt.json` | pt-BR translations of the creature and vocation descriptions the game shows in English (the game's text is shown under the translation) |
| `site.json` | public settings: the published address (Open Graph, canonical link) and `play_url`, the official link behind "Jogar agora" |
| git log / tags | changelog dates, new lore chapters, "Dados atualizados em … · Build …" in the footer |
| `docs/art_screens/`, `docs/editor_screens/` | Screenshots gallery (linked in place inside the repo, copied with `--copy-screens` or when building outside it) |

When a new `D-0xx` entry appears in `docs/DECISIONS.md`, add its player summary to
`changelog_pt.json` with a `tag` (`novo`, `conteudo`, `melhoria`, `balanceamento`, `correcao`,
`sistema`); use `null` for internal-only changes. Without a summary the entry is not published
and the build prints a warning. Internal changes and commit messages never appear in the public
wiki; a decision not committed yet takes the build date.

## What players see (and what they do not)

- The menu groups the sections (Jogo, Mundo, Combate, Strings); the page URLs never change.
- The home page opens with the hero ("Jogar agora" uses `site.json → play_url`; while it is
  empty the button leads to `jogar.html`, which says the link is coming).
- Creature pages show HP, XP and class; the three bestiary stages (attributes, elements, loot and
  habitat) sit behind spoilers. Boss mechanics/strategy and quest solutions do too. Spoilers are
  plain `<details>`: no script.
- Development content stays out: maps no player can reach (e.g. the tile showcase), development
  tags (only `v1…` release tags are listed), script names and internal changelog lines.
  `test_build_wiki.py` checks this.

## Output (`wiki/`)

Plain HTML + `css/style.css` + `js/wiki.js` (search, table filters and sorting, map marker toggle,
spell damage calculator) + `js/search-index.js` (a script, not JSON, so search also works from
`file://`). Images are in `img/`. Colours come from `client/scripts/ui/ui_kit.gd` and the rarity
colours from `item_slot.gd`. The only remote resource is Google Fonts (the pages fall back to
system fonts offline). No trackers or analytics.

## Publishing

`.github/workflows/wiki.yml` tests, builds (`--out _site --copy-screens`) and deploys to GitHub
Pages on every push to `main`. It only takes effect after the owner enables Pages
(Settings → Pages → Source: GitHub Actions). It uses no secrets.

## Screenshots

`screenshots.cjs` takes the proof screenshots in `docs/wiki_screens/` (desktop 1366 px and phone
390 px) with Playwright Chromium:

```bash
NODE_PATH=$(npm root -g) node tools/wiki/screenshots.cjs wiki docs/wiki_screens
```

The committed PNGs were then reduced to 256-colour palettes (Pillow `quantize`, no dithering) to keep
the repository light.
