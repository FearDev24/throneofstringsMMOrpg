# Languages (D-069)

The game has two languages: **English** (the text written in the code and the data) and
**Português (Brasil)**.

## For players
- The first run follows the system language (Portuguese on a Portuguese system, else English).
- Change it on the login screen (**Language / Idioma** buttons) or in **Menu > Language**. The choice
  is saved in `ui_prefs.cfg` (`[ui] lang`) and every text on screen changes at once.
- Official names stay in English in both languages, as on the wiki: items, creatures, bosses,
  spells and runes, maps and places, NPCs, quests, hunter ranks and lodge tasks, charms.
- Player chat is never translated.

## How it works
- `shared/util/lang.gd` (`Lang`) is a Godot `Translation`. Godot asks it for every text a Label,
  Button, tooltip or placeholder shows, so the code keeps writing English and needs no changes.
- Catalog: `resources/i18n/pt_BR.json`, `{"strings": {"English": "Português"}}`.
  - **Exact** texts: `"Inventory": "Inventário"`.
  - **Formats**, written exactly as in the code: `"Delivered %d %s (%d / %d)."`. A finished text
    such as `Delivered 3 Wolf Pelt (5 / 8).` is matched and its values go into the Portuguese
    format. This is how server messages are translated: the server keeps sending English.
    `%2$s` picks a value by position (for another word order, or to drop an English plural `%s`).
  - A value that is itself a catalog text is translated too (`enabled` -> `ligada`).
  - Texts glued together in code are split and translated piece by piece: at `·`, line breaks,
    three spaces, `, ` and `; `; decorations such as `> ` or ` ✓`; a number at the end
    (`Sword Fighting 10`).
- Text drawn by hand (`draw_string`: round touch buttons, floating "ACHIEVEMENT!" texts,
  the training bar) and the chat log's game/server lines call `Lang.t(text)`.
- The chat log turns automatic translation off, so player messages stay as typed.
- `Lang.shutdown()` runs when the client exits: a script translation left registered crashes the
  engine's exit.

## Keeping it complete
```bash
PYTHONUTF8=1 python tools/i18n/extract.py            # how many texts are translated
PYTHONUTF8=1 python tools/i18n/extract.py --missing  # writes tools/i18n/missing.json
PYTHONUTF8=1 python tools/i18n/merge.py batch.json   # adds {"strings": {...}, "ignore": [...]}
```
- `extract.py` collects every display text from `client/scripts`, the texts the server sends to
  players (`server/scripts`), and the descriptions, dialogue and quest/achievement/onboarding
  texts of `resources/data`. Internal keys it picks up by mistake go to `tools/i18n/ignore.json`.
- `merge.py` refuses a translation whose values (`%s`, `%d`...) differ from the English text.
- Runtime check: start a client with `--lang=pt_BR --lang-report=<file>` and play. Every text
  shown in English is written to the file; `python tools/i18n/report.py <file>` drops official
  names and lists what is left to translate.
- `tests/unit/test_lang.gd` checks exact texts, server messages, positions, glued pieces, that
  official names keep their name and that every catalog entry keeps its values.
- GM tools (the GM panel and GM chat commands) stay in English.
