# Chapter I — The Awakening (D-072)

The first playable chapter of the story. The prologue (`docs/lore/01_origem_do_universo.md`) is
untouched. Story for players: `docs/lore/02_capitulo_1_o_despertar.md` (published in the wiki).
Secrets the game must not reveal: `docs/lore/SEGREDOS_CAPITULO_1.md` (never published).

A new character crosses the Great Portal, wakes beside it in Hollowmere, is welcomed by Guide
Wren, meets the Herald in the sanctuary and follows four story quests. Everything runs on the
existing systems (maps, decor, NPC topics, quests, tutorial).

## What the player sees
1. **The crossing** (`client/scripts/ui/arrival_scene.gd`): a white flash, the void turning, four
   memory fragments, then "You wake beside the Great Portal." About 10 s; a tap speeds it up,
   Skip ends it. Shown once: the server sends `arrival: true` in `enter_ok` only on the first
   entry of a new character (`ServerPlayer.arrival`, saved in the record).
2. **Waking by the Portal:** new characters start at the town's `arrival_point` (16, 24), in
   front of the Great Portal. Guide Wren stands beside them (18, 25). The tutorial (docs/
   ONBOARDING.md) runs as before; its step 2 ("Meet Guide Wren") now points at the Portal.
   Deaths still wake in the temple (`spawn_point`).
3. **The Herald** in the sanctuary (the temple, 17, 11), floating over a rune circle. Its first
   words are the greeting; the player's questions ("Where am I?", "Who brought me here?",
   "Can I go home?") are listed as replies under the text, the other topics as buttons.
4. **The quests** (kind `story`, shown as "Story:" in the log).

## Quests (`resources/data/quests.json`)
| id | Quest | Giver → turn-in | Lvl | Objectives | Rewards |
|---|---|---|---|---|---|
| `awakening` | The Awakening | Guide Wren → the Herald | 0 | ask the Herald the three questions (talk objectives with a `topic`) | 60 XP, 20 gold, 2x Health Potion |
| `unknown_world` | A World Unknown | the Herald | 0 | hear Chronicler Maelis, Warden Elsa and Brom (three beliefs about the Portal) | 160 XP, 40 gold, 2x Mana Potion |
| `echoes_of_corruption` | Echoes of Corruption | the Herald | 1 | reach the silent hollow (Greenwood 32, 10); kill 6 Rat, 2 Wolf | 320 XP, 70 gold, 3x Health Potion |
| `first_threads` | The First Threads | the Herald | 3 | talk to Ranger Tamsin; reach the shimmering seam (Greenwood 66, 36); kill 3 Thornling | 750 XP, 150 gold, 3x Mana Potion |

- New characters get `awakening` already active (`AuthService.new_character_record`). Older
  characters can take it from Guide Wren.
- Each step `requires` the previous one. The last one ends on a hook ("we will follow this
  thread further") and never names the Weaver (checked by `test_chapter_one_runs_in_order`).
- Talk objectives with a `topic` need no `text`: the topic's own answer is the line
  (`GameData.validate`). Talk objectives may carry a `label` for the quest log.

## NPCs (`resources/data/npcs.json`)
| NPC | Where | Role |
|---|---|---|
| The Herald (`herald`) | Hollowmere, the sanctuary (17, 11) | narrative guide; gives the chapter's quests; topics: the three questions, portal, beliefs. Stands still (wander 0). |
| Guide Wren (`guide`) | moved to the Great Portal (18, 25) | welcomes newcomers; new topics portal, memories, herald (the old ones stay); gives `awakening`. |
| Chronicler Maelis | moved within the sanctuary to (14, 13) | unchanged; one of the voices of quest 2. |

## Map changes
- **Hollowmere (`town.json`):** the well at (17, 23) became the **Great Portal**: decor
  `great_portal` on a 7x3 footprint of `o` tiles (13..19, 21..23), `arrival_point` (16, 24), the
  Herald in the temple (now the sanctuary), `floor_marks` with the sanctuary's rune circle.
- **Greenwood (`greenwood.json`):** decor `thread_tear` at (66, 36), east of the river among the
  thornlings.
- Map files were re-saved through the map editor's writer (`tools/resave_maps.gd`), so they stay
  byte for byte as the editor writes them.
- New optional map fields: `arrival_point` and `floor_marks` (`Defs.MapDefinition`).

## Art (`tools/art/chapter1_art.py` → `art_src/` → `tools/sprite_forge.gd`)
- `objects/great_portal` 112x112: stepped stone dais, two pillars with a gold thread spiralling
  down and glyphs, an arch with an inlaid thread and a keystone eye. Its middle is empty: the
  client draws the void (`GreatPortalFlow`: a 16-frame indigo/violet swirl with a bright core and
  a cyan rim, glyphs breathing, motes rising, an arrival flare every 7-11 s).
- `npcs/herald` 8 frames of 48x48 (three times a player): three pairs of wings beating, two
  crossed wheels of gold with eyes riding on them as they turn, a core of light with a great eye
  that blinks, a 1-px float. Timing in `sprites.json` (`herald`).
- `objects/thread_tear` 16x32: a seam of light with a filament to the ground (depth rule);
  `TearFlow` makes it flicker and shed sparks.
- `SanctuaryCircle` (client, drawn): the rune circle under the Herald.

## Tests
- `tests/unit/test_quests.gd`: `test_chapter_one_runs_in_order` (a new record wakes at the
  arrival point with `awakening` active and `arrival` set; the four quests unlock one after
  the other and are played through the real messages; the texts never name the Weaver); the
  generic quest tests now know topic objectives and the `story` kind.
- All unit tests (431) and the integration run pass.
- Screenshots of the real client on a scratch server: the crossing, waking by the Portal with
  Wren, the Herald in the sanctuary, the Herald's dialogue, the quest log.

## Open points
- The Herald's name is "The Herald" on the map (NPC names in the world are not translated);
  its window title is translated ("O Arauto").
- The Herald's greeting is the same on every visit (NPCs have one greeting).
- Players who already exist do not see the crossing (they never had a first entry after this
  change); they can still take *The Awakening* from Guide Wren.
- Chapter II will be written by the owner; `SEGREDOS_CAPITULO_1.md` lists what must stay secret.
