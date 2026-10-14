# Strings — Monster roster

20 creatures (6 original + 14 new), all original designs drawn with `tools/art/monster_art.py`
in the DawnBringer-32 palette (`art_src/palette.json`), matching the anchor mage: 1-px auto
outline, light from the top-left, darker bottom-right, darkest tone on the feet. No ground
shadows, no floating. 16x16 creatures, 32x32 bosses. Decision: D-041.

## Sheets and animation
Sheet order (facing right): `[IDLE][WALK_A][WALK_B][IDLE_B][PASS_1][PASS_2][ATTACK]`
(112x16, bosses 224x32). Frames 0-2 keep the classic 3-frame layout, so older code still works.
- **Idle:** IDLE, then IDLE_B (a 1-px breathing change: a sagging mound, pulsing plates, a tongue flick).
- **Walk:** 4 steps, WALK_A, PASS_1, WALK_B, PASS_2. Only the legs, coils or tail move.
- **Attack:** the ATTACK pose shows during the 2-px attack lunge (`attack_frames` in `resources/data/sprites.json`).

The client reads the frame count from the sheet (`entity_view.gd`: square frames).

## Corpses
Every monster leaves its own corpse, `assets/effects/corpse_<name>.png`, lying in its own
palette over a pool:
- blood for beasts;
- bog water for swamp things;
- meltwater for ice creatures;
- ash for undead.

## Roster
Max hit is the upper bound of `attack`. `rN` means ranged, N tiles. Weak and strong are the
`resistances` modifiers: negative means more damage taken, 1.0 means immune. Every creature
has all 7 elements.

| Creature | Class | Size | HP / XP | Max hit | Weak to | Strong vs | Ability (aoe) | Hunting grounds |
|---|---|---|---|---|---|---|---|---|
| Rat | harmless | 16 | 20 / 5 | 6 physical | fire -10% | - | - | Greenwood, Hollowmere Sewers, Mossy Cave |
| Wolf | easy | 16 | 45 / 20 | 9 physical | fire -10%, death -5% | - | - | Bramble Hills, Greenwood |
| Goblin | easy | 16 | 60 / 28 | 9 physical r3 | ice -10%, energy -10% | - | - | Bramble Hills, Mossy Cave |
| Skeleton | medium | 16 | 90 / 45 | 16 physical | fire -10%, holy -50% | ice +30%, immune death | - | Ashen Dungeon, Mossy Cave |
| Orc | medium | 16 | 150 / 75 | 25 physical | energy -10%, death -10% | - | - | Ashen Dungeon, Orc Fortress, Orc Chief's Lair |
| Orc Archer | medium | 16 | 115 / 70 | 22 physical r4 (keeps 3 tiles away) | energy -10%, death -10% | - | - | Orc Fortress |
| Orc Guard | medium | 16 | 230 / 95 | 26 physical (6 minimum) | energy -15%, death -10% | physical +15% | - | Orc Fortress |
| Orc Shaman | hard | 16 | 150 / 95 | 20 fire r4 (keeps 3 tiles away) | physical -10%, holy -20% | fire +30%, energy +20% | Cinder Bolt (fire bolt r5), Blood Mend (heals kin) | Orc Fortress |
| Orc Brute | hard | 16 | 360 / 130 | 42 physical | ice -15%, death -10% | physical +10% | Ground Slam (physical r1) | Orc Fortress |
| Orc Chief | boss | 32 | 4200 / 1000 | 55 physical | ice -10%, energy -10% | - | three phases and marked skills (docs/BOSSES.md, D-087) | Orc Chief's Lair |
| Gloomwing | harmless | 16 | 18 / 6 | 5 physical | fire -10%, energy -10% | - | - | Hollowmere Sewers, Mossy Cave |
| Mire Toad | harmless | 16 | 28 / 8 | 6 physical | ice -15%, energy -20% | earth +30% | - | Frostfen Reach (fen) |
| Thornling | easy | 16 | 50 / 22 | 9 earth | fire -30% | earth +50% | - | Bramble Hills, Greenwood |
| Shellback Beetle | easy | 16 | 70 / 30 | 10 physical | ice -20%, energy -15% | - | - | Bramble Hills, Sunscar Wastes |
| Rimewisp | easy | 16 | 55 / 32 | 11 ice r3 | fire -30%, holy -10% | immune ice | - | Frostfen Reach (snow) |
| Bog Lurker | medium | 16 | 130 / 62 | 20 physical | ice -15%, energy -25% | earth +40% | Mud Spray (earth r1) | Frostfen Reach (fen) |
| Stonejaw | medium | 16 | 110 / 55 | 18 physical | fire -10%, ice -10%, energy -15% | earth +30% | - | Mossy Cave |
| Ashen Ghoul | medium | 16 | 140 / 70 | 18 death | fire -20%, holy -40% | immune death | - | Ashen Dungeon |
| Sandcoil | medium | 16 | 120 / 58 | 18 earth | ice -20%, energy -5% | fire +30%, earth +40% | - | Sunscar Wastes |
| Glacier Brute | hard | 16 | 320 / 190 | 38 physical | fire -25% | ice +60% | Frost Slam (ice r1) | Frostfen Reach (snow) |
| Hollow Wraith | hard | 16 | 260 / 165 | 28 death r3 | energy -10%, holy -50% | physical +30%, ice +30%, earth +50%, immune death | - | Ashen Dungeon |
| Scorchback | hard | 16 | 300 / 180 | 34 fire | ice -30% | fire +80% | Cinder Breath (fire r1) | Sunscar Wastes |
| Mire Matriarch | boss | 32 | 7200 / 11000 | 95 physical | ice -20%, energy -30% | earth +80% | three phases, marked skills, poisoned ground (docs/BOSSES.md, D-089) | Mire Matriarch's Bog |
| Spawnling | easy | 16 | 95 / 45 | 16 physical | ice -15%, energy -15% | fire +10%, earth +30% | - | Mirefen Verge, Sanctum |
| Fen Spitter | medium | 16 | 115 / 70 | 15 earth r4 | physical -5%, ice -20%, energy -10% | fire +10%, earth +50% | Venom Spit | Mirefen Verge |
| Sporecap | medium | 16 | 170 / 90 | 14 earth r3 | fire -35%, holy -10% | physical +10%, earth +60%, death +20% | Spore Mend, Spore Burst | Rootwood Hollow, Sanctum |
| Rootbound Shambler | hard | 16 | 360 / 115 | 30 physical | fire -30% | physical +20%, ice +10%, earth +50% | Root Grasp | Rootwood Hollow, Sanctum |
| Peat Crawler | medium | 16 | 280 / 100 | 30 physical | fire -20%, energy -10% | physical +15%, earth +30% | - | Peat Grottos, Sanctum |
| Mirelight Wisp | medium | 16 | 180 / 105 | 24 energy r4 | earth -25%, holy -20% | physical +35%, immune energy, death +10% | Marsh Flare | Peat Grottos, Sanctum |
| Venomtongue Toad | hard | 16 | 330 / 125 | 30 earth | ice -25%, energy -20% | physical +5%, fire +10%, earth +70% | Toxic Belch (poisonous bite) | Peat Depths, Drowned Crypts, Sunken Galleries, Sanctum |
| Brood Keeper | hard | 16 | 620 / 195 | 32 earth | ice -20%, energy -25% | physical +10%, fire +10%, earth +70% | Brood Call, Bog Slam | Peat Depths, Sanctum |
| Drowned Sentry | hard | 16 | 540 / 160 | 38 physical | energy -25%, holy -20% | physical +25%, fire +10%, ice +20%, earth +20%, death +10% | Shield Bash | Sunken Galleries, Drowned Crypts, Sanctum |
| Drowned Chanter | hard | 16 | 300 / 155 | 26 death r4 | holy -35% | physical +10%, ice +10%, earth +20%, death +60% | Drowned Hymn, Brackish Curse | Sunken Galleries, Blighted Ruins, Sanctum |
| Blightroot Colossus | hard | 32 | 1500 / 440 | 52 physical | fire -35% | physical +20%, ice +10%, energy +10%, earth +60%, death +20% | Root Eruption, Strangling Roots | Blighted Ruins, Sanctum |
| Hoarfrost Wyrm | boss | 32 | 2400 / 1800 | 60 physical | fire -30% | immune ice | Frost Breath (ice r2) | Frostfen Reach (snow) |
| Spindle Hound | hard | 16 | 380 / 230 | 36 physical (fast, 280 ms a step) | earth -20% | death +20% | - | Frayed Ruins |
| Loomstalker | hard | 16 | 500 / 300 | 40 earth | fire -30% | earth +60% | Web Burst (earth r1) | Frayed Ruins |
| Threadbound Sentinel | hard | 16 | 680 / 390 | 48 physical | energy -30% | physical +30%, earth +40% | Maul Quake (physical r1) | Frayed Ruins |
| Frayed Revenant | hard | 16 | 460 / 295 | 34 energy r3 | holy -40% | physical +30%, energy +80%, death +50% | - | Frayed Ruins |
| Unspooler | boss | 32 | 5200 / 4000 | 72 physical | holy -30% | death +50%, energy +30% | Unravel (death r2), Snapping Threads (energy r1) | The Unspooler's Loom (lever in the Frayed Ruins) |
| Straw Dummy | harmless | 16 | 12 / 4 | 3 physical (only strikes back; stationary, not aggressive) | fire -50% | death +30% | - | Hollowmere practice yard (D-047, docs/ONBOARDING.md) |

`walks_on_fields` is set where it fits the creature:
- skeleton, bog lurker, ashen ghoul, mire toad, thornling, sandcoil and mire matriarch cross earth fields;
- scorchback and the Orc Chief cross fire fields;
- the hollow wraith crosses fire and earth fields;
- the Hoarfrost Wyrm crosses energy fields.

## Biomes and maps
| Biome | Map | Creatures |
|---|---|---|
| Forest | Greenwood | rat, wolf, thornling |
| Hills | Bramble Hills | goblin, wolf, thornling, shellback beetle |
| Sewers | Hollowmere Sewers | rat, gloomwing |
| Cave | Mossy Cave | rat, goblin, skeleton, gloomwing, stonejaw |
| Dungeon | Ashen Dungeon | skeleton, orc, ashen ghoul, hollow wraith |
| Boss lair | Orc Chief's Lair | orc, Orc Chief |
| Snow | Frostfen Reach, heights (portal on Bramble Hills' west edge) | rimewisp, glacier brute, Hoarfrost Wyrm |
| Swamp | Frostfen Reach, fen | mire toad, bog lurker, Mire Matriarch |
| Desert | Sunscar Wastes (portal on Bramble Hills' east edge) | shellback beetle, sandcoil, scorchback |
| Ruins (levels 60-100) | Frayed Ruins (portal on Sunscar Wastes' east edge) | spindle hound, loomstalker, threadbound sentinel, frayed revenant, Unspooler |

## Creature products (loot)
Item icons come from `tools/art/item_art.py`. Brom buys all of them.
| Item | Rarity | From |
|---|---|---|
| bat_wing | common | gloomwing |
| bog_slime | common | mire toad, bog lurker, Mire Matriarch |
| thorn_bundle | common | thornling |
| beetle_shell | common | shellback beetle |
| crawler_fang | common | stonejaw |
| frost_essence | uncommon | rimewisp, glacier brute, Hoarfrost Wyrm |
| grave_dust | uncommon | ashen ghoul, hollow wraith |
| coil_venom | uncommon | sandcoil |
| ember_scale | rare | scorchback |
| frayed_thread | uncommon | spindle hound, loomstalker, threadbound sentinel, frayed revenant, Unspooler |
| loom_silk | uncommon | loomstalker |
| frayed_essence | uncommon | frayed revenant |
| sentinel_core | rare | threadbound sentinel, Unspooler |
| unwound_spindle | epic | Unspooler |
| wyrm_scale | rare | Hoarfrost Wyrm |
| mire_pearl | epic | Mire Matriarch |

Creatures and bosses also drop the regional gear (rare to legendary), listed in docs/ITEMS.md.

## Adding a creature
1. Draw it in `tools/art/monster_art.py` (a function per pose, `sprite(...)`, plus `corpse(...)`).
   Preview it with `python tools/art/monster_art.py <id> corpse_<id> --preview out.png`.
   Write it with `python tools/art/monster_art.py`.
2. Export it: `godot --headless --path . --script res://tools/sprite_forge.gd -- all`.
3. Add data: an entry in `monsters.json` (full 7-element `resistances`, `attack_element`,
   `bestiary_class`, `description`), a loot table, timing in `sprites.json`, and a spawn in a map.
4. `tests/unit/test_monsters.gd` checks the result:
   - art, frames and corpse;
   - the elemental table, bestiary class, loot items and icons;
   - at least one spawn;
   - XP/HP and max hit on the curve;
   - a real fight on the server.

## Screenshots
Real client against a local server, under `xvfb-run`, level 40 mage, AI frozen with `/freeze`
so the creatures pose next to the player. Files are in `docs/art_screens/monsters/`:
- `01_greenwood.png` … `08_sunscar_wastes.png`: one per hunting area;
- `hunting_areas_contact.png`: close-ups of all areas;
- `roster_16px.png`, `roster_bosses_32px.png`: every frame of every creature.
