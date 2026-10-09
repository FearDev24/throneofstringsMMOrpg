# Strings — Quests (D-046)

25 quests: the 4 originals plus 21 built on the lore (`docs/lore/`). The story is told in **hints** only
(docs/lore/README.md): no NPC explains the world's origin. Invented connective details are listed for the
owner in `docs/lore/QUEST_NOTES.md`. Data: `resources/data/quests.json` (format: docs/DATA_FORMATS.md).

## Chapter I: The Awakening
The story quests (kind `story`): The Awakening, A World Unknown, Echoes of Corruption, The First Threads.
See docs/CHAPTER_1.md.

## Main chain: Loose Threads
Warden Elsa's odd tracks lead to walking bushes nobody has heard of, then to chronicles that disagree about
Hollowmere's own founding, then to the same carved stone (the *Woven Stone*) in a cave, a desert and a frozen
marsh. Old Hesk the hermit follows it to the Hoarfrost Wyrm, which sleeps beside the last stone on a thread of
golden light. Each step unlocks the next (`requires`); level requirements only go up.

| id | Quest | Giver → turn-in | Lvl | Objectives | Rewards |
|---|---|---|---|---|---|
| `loose_threads_1` | Tracks That End | Warden Elsa | 2 | talk to Ranger Tamsin; kill 6 Thornling | 400 XP, 120 gold, 3x Health Potion |
| `loose_threads_2` | Two Chronicles | Chronicler Maelis | 3 | talk to Brom; talk to Master Oren | 500 XP, 150 gold, 3x Mana Potion |
| `loose_threads_3` | The Woven Stone | Chronicler Maelis | 5 | reach the Woven Stone (Mossy Cave); kill 4 Stonejaw | 900 XP, 250 gold |
| `loose_threads_4` | A Rubbing for Hesk | Chronicler Maelis → Old Hesk | 6 | bring Stone Rubbing to Old Hesk | 1000 XP, 250 gold, 5x Health Potion |
| `loose_threads_5` | What the Ash Remembers | Old Hesk | 8 | kill 6 Ashen Ghoul; collect 4 Grave Dust | 2200 XP, 500 gold |
| `loose_threads_6` | The Stone in the Sand | Old Hesk | 11 | reach the Woven Stone (Sunscar Wastes); kill 3 Scorchback | 3200 XP, 800 gold |
| `loose_threads_7` | The Thread in the Ice | Old Hesk | 14 | reach the Woven Stone (Frostfen Reach); kill 1 Hoarfrost Wyrm | 6000 XP, 2000 gold, 1x Gilded Strand |

## Side quests
| id | Quest | Giver → turn-in | Lvl | Objectives | Rewards |
|---|---|---|---|---|---|
| `rat_problem` | The Rat Problem | Warden Elsa | 0 | kill 8 Rat | 150 XP, 60 gold, 5x Health Potion |
| `wolf_pelts` | Pelts for Winter | Brom | 2 | collect 3 Wolf Pelt | 350 XP, 150 gold |
| `into_the_dark` | Into the Dark | Warden Elsa | 3 | reach Mossy Cave | 250 XP, 100 gold, 3x Mana Potion |
| `orc_chief` | Crown of Ash | Warden Elsa | 8 | collect 1 Chief's Signet | 3000 XP, 1000 gold, 1x Chain Armor |
| `sewer_wings` | Wings Below | Captain Brannoc | 1 | kill 6 Gloomwing | 120 XP, 40 gold |
| `orders_for_tamsin` | Orders for the Forest Edge | Captain Brannoc → Ranger Tamsin | 1 | bring Sealed Orders to Ranger Tamsin | 100 XP, 40 gold |
| `wolf_cull` | Too Many Wolves | Ranger Tamsin | 3 | kill 8 Wolf | 450 XP, 120 gold |
| `thorn_bundles` | Tangled Paths | Ranger Tamsin | 3 | collect 4 Thorn Bundle | 300 XP, 100 gold |
| `stonejaw_fangs` | Teeth Harder Than Steel | Hilda | 5 | collect 4 Crawler Fang | 700 XP, 200 gold |
| `beetle_shells` | Shell Plating | Hilda | 4 | collect 5 Beetle Shell | 500 XP, 150 gold |
| `goblin_raiders` | Raiders in the Hills | Captain Brannoc | 4 | kill 10 Goblin | 650 XP, 180 gold, 5x Health Potion |
| `old_guard` | The Nameless Guard | Chronicler Maelis | 7 | reach Ashen Dungeon; kill 8 Skeleton | 1100 XP, 300 gold |
| `blue_fire` | Fuel for a Blue Fire | Old Hesk | 6 | collect 6 Bog Slime | 650 XP, 160 gold |
| `mire_mother` | Mother of the Mire | Old Hesk | 13 | kill 1 Mire Matriarch | 3500 XP, 1200 gold, 5x Strong Health Potion |
| `pell_returns` | Word of Pell | Pell the Peddler | 1 | talk to Brom; talk to Hilda | 80 XP, 30 gold |
| `coil_venom_run` | Venom for the Road | Pell the Peddler | 9 | collect 5 Coil Venom | 1300 XP, 350 gold |

## Daily tasks
Repeatable, 20 hours after each turn-in (wall clock, survives server restarts).

| id | Quest | Giver → turn-in | Lvl | Objectives | Rewards |
|---|---|---|---|---|---|
| `daily_rat_patrol` | Rat Patrol | Captain Brannoc | 1 | kill 12 Rat | 150 XP, 80 gold |
| `daily_curios` | Curios for Pell | Pell the Peddler | 7 | collect 5 Bone Shard | 500 XP, 220 gold |

## New NPCs
| NPC | Where | Role | Keywords |
|---|---|---|---|
| Chronicler Maelis | Hollowmere, the temple, now the sanctuary (14, 13) | main chain steps 2-4, side quest | chronicles, hollowmere, stones |
| Captain Brannoc | Hollowmere, east side of the south gate (36, 34) | side quests, daily Rat Patrol; stands at his post (wander 0) | watch, goblins, sewers |
| Pell the Peddler | Hollowmere, west side of the south gate (26, 34), mirrored with the Captain | traveling merchant: potions, arrows, blank runes; buys rare creature products; side quests, daily | roads, curios |
| Ranger Tamsin | Greenwood, by the road from town (6, 32) | side quests; talk/deliver target | forest, thornlings, wolves |
| Old Hesk | Frostfen Reach, beside the entrance, with a woodpile (6, 21) | main chain steps 5-7, side quests | ice, wyrm, stones |

Art: `tools/art/quest_art.py` → `art_src/npcs/*.sprite.json` → `tools/sprite_forge.gd` (16x16, 3 frames, same
layout as the warden). Item icons: Stone Rubbing, Sealed Orders, Gilded Strand. Decor: `woven_stone` (32x32 on a
1-tile base, tile `&`), at Mossy Cave (54, 9), Sunscar Wastes (31, 16) and Frostfen Reach (60, 10).

## How objectives work (server)
- `kill`: every player who damaged the creature gets credit (party-friendly for bosses).
- `collect`: counts the backpack; the items are taken on turn-in.
- `reach`: entering the map, or with `pos`, standing within `radius` tiles (checked on each step).
- `talk`: talking to that NPC within its talk range (any topic but trade, or the given `topic`); the NPC answers with the objective's `text`.
- `deliver`: talking to that NPC while carrying the item; it is handed over. Items from `start_items` that the player lost are given again by the giver.
- Turn-in happens at `turn_in` (default the giver). Rewards are granted once: the state becomes `done` first.

## Testing and screenshots
`tests/unit/test_quests.gd` (docs/TESTING.md). Admin `/quest <id> [done|reset]` jumps along the chain.
Screenshots (`docs/art_screens/quests/`, real client against a local server under xvfb, driven by `--say`
taps and the USE key; admin commands only for travel, levels and `/quest`):
- 01-06: the south gate (Captain and Pell with "!"), the Captain's quests, accepting the orders ("You receive
  Sealed Orders"), the log objective, Tamsin's line on delivery and the Turn in button at her (not the giver).
- 07-10: the Chronicler in the temple after step 1, accepting *Two Chronicles*, Brom's version of the founding,
  the quest log with Main: entries and "Talk to Brom 1/1".
- 11-15: the Woven Stone in the Mossy Cave, by the Sunscar oasis and on the Frostfen ice beside the Hoarfrost
  Wyrm; Old Hesk's camp; Ranger Tamsin by the Greenwood road.
- 16-18: the last step from Hesk, "Quest objective reached" at the stone, the log.
- 19-21: the stone close up, the new NPC sheets and item icons (8x), the map editor on Frostfen Reach.
