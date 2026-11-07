# Dungeons: hunts, lures, boxes, puzzles and boss access (D-084)

The **Orc Fortress** (Update 2.0) is the first dungeon built this way and the model for the
next ones. A dungeon is a public map (not instanced) that works at the same time as:
1. a hunt for solo players and groups (routes, lures, boxes, respawn per lap);
2. an adventure (signs, NPC hints, puzzles) on the way to a boss;
3. the boss's lever room, reached the long way the first time and by a shortcut afterwards.

Everything is data: the map JSON (`resources/maps/<id>.json`), `bosses.json`, `quests.json`,
`npcs.json`. The server checks everything (`DungeonService`, `BossService`, `QuestService`).

## Building one
1. **Map**: a script in `tools/maps/` writes the JSON (the Orc Fortress:
   `tools/maps/orc_fortress_map.py`), then re-save it through the editor's writer:
   `godot --headless --path . --script res://tools/resave_maps.gd -- <map ids>`.
   Plan the routes first: a short solo loop, a main loop that runs both ways, a denser team
   route, side paths with the clues. Avoid dead ends; give every sector a landmark.
2. **Art**: `tools/art/<dungeon>_art.py` writes `art_src/**/*.sprite.json` (depth rules of
   docs/ART_STANDARD.md), then `tools/sprite_forge.gd` renders them.
3. **Monsters**: `monsters.json`, `loot_tables.json`, `sprites.json`, a corpse for each.
   Give XP with `tools/xp_sim.py` (add the creature to `INTENDED_LEVEL`).
4. **Check the hunt**: a model like `tools/fortress_sim.py` (lap time, monsters per lap,
   respawn back per lap, XP/h per group size, risk). Tune `count` and `respawn_seconds`.
5. **Tests**: copy the shape of `tests/unit/test_orc_fortress.gd` and `test_lure_box.gd`.
6. **Player guide (always, at the end):** `docs/guides/NN_<dungeon>.md` in pt-BR, published in
   the wiki's Guias section: the access quests step by step, where each clue and mechanism is,
   how to solve each puzzle, how to reach the lever room and earn the shortcut. Rebuild the
   wiki (`python tools/wiki/build_wiki.py`). See docs/guides/README.md.

## Lures (pursuit profile)
A map, a spawn or a creature may carry `"chase"` (the spawn's keys win over the creature's,
the creature's over the map's). Without one, the classic chase is unchanged everywhere else.

| Key | Meaning | Orc Fortress |
|---|---|---|
| `lose_distance` | tiles within which the target counts as "in contact" | 14 |
| `give_up_ms` | after the last contact, how long it keeps chasing | 7000 |
| `max_chase` | tiles from its spawn it may be led (replaces `leash_radius`) | 45 |
| `catch_up` | step time multiplier while the target is more than 2 tiles away | 0.8 |

- An orc walks 320 ms a step; while catching up 256 ms, about a player's 250 ms. A player
  can lead a lure without stopping all the time, and Greater Haste (+70 %) still escapes.
- A target standing where monsters may not go gives no contact: they give up and walk home.
- `"monster_block": [[x0, y0, x1, y1], ...]` closes areas to monsters (entrance halls,
  shortcut rooms). Teleport tiles are always closed to monsters. Lever rooms are PZ.
- Ranged creatures with `"keep_distance": N` step back when a player gets closer than N.

## Boxes
Melee monsters reserve one of the 8 free tiles around their target (Chebyshev 1) for 0.9 s
and path around other creatures, so up to eight close a box, each on its own tile; next to a
wall they take the free sides. They stay still and hit once in place, and re-box where the
tank stops. Ranged ones stay out of the box.

## Abilities
`aoe` (existing), plus `bolt` (a spell at a player in range and sight, preferring one that is
not its target: pressure on the back line) and `heal` (heals the most hurt creature nearby
once one is below 75 %, bosses excluded).

## Dungeon objects (`DungeonService`)
Objects in the map's `objects` take extra keys; `sprite` names their art, `name` their label.

| type | keys | what it does |
|---|---|---|
| `sign` | `title`, `text` (paragraphs split by a blank line) | read again any time |
| `altar` | `flag`, `needs: [{id, count}]`, `share`, texts | takes all the items at once, or none, and sets `flag` |
| `mechanism` | `puzzle`, `step`, `steps`, `share`, texts | press in order; a wrong one restarts; the last sets `puzzle` |
| `seal` | `flag`, `requires`, `labels`, `a`, `b` | first pass with the requirements sets `flag`, then a door |
| `gate` | `requires` / `requires_any`, `a`, `b` | a door: moves the player to its other side |
| `portal` | `requires` / `requires_any`, `to_map`, `to_pos`, `no_battle` | teleports (not in battle) |
| `gather` | `item`, `count`, `cooldown_s`, `text`, `empty_text` | picks something growing there; empty for that character for a while |
| `brew` | `needs: [{id, count}]`, `gives: {id, count}`, `text`, `hint_text` | a workstation: all the inputs at once, or nothing |
| `valve` | `group`, `key`, `target`, `last`, `flag`, `share` | one of a set of sluices; the right state with `last` turned last sets `flag` |
| `gauge` | `group`, `target`, `flag`, `levels` | reads how many of the group's valves are right |

Requirements: `flag:<id>`, `quest:<id>` (handed in), `boss:<id>` (Bosstiary kill).
Texts: `denied`, `done_text`, `lit_text`, `ok_text`, `wrong_text`, `solved_text`.
Altars and mechanisms may carry `requires` (a mechanism denied explains itself and does not
restart the sequence); an altar's `need_text` replaces its list of missing items (D-089).

### Progress in a public dungeon
- Every state is a **flag of the character** (`ServerPlayer.flags`, saved with it): one group
  never closes or uses up anything for another. A sequence in progress is saved too.
- **Taking part:** when an altar is lit or a sequence finished, party members within `share`
  tiles, alive and on the map, earn the same flag. Absent members and strangers do not.
- Quest objectives `{"type": "flag", "flag": ..., "label": ...}` follow the flags (tracker).
- The client is told which objects are open for the character (`S_DUNGEON`) and draws embers
  on them; nobody else sees that.

## NPC hints
A topic whose answer is a **list** is a progressive hint: the first ask gives the nudge, the
next a precise clue, the third the clear answer, which then stays. Counted per character.
Players who know the way never need to ask.

## Boss access and the shortcut
- The lever room is in the dungeon (`bosses.json` `lever_map`, `lever`, `slots`, `safe`), with a
  `boss_lever` object in the map. 1 to 5 players, cooldown, room time, loot and the Bosstiary
  are the usual `BossService` rules.
- `victory_flag`: earned by the players who **took part** in a victory: in the room and alive
  when the boss falls, and who damaged a monster there or healed / buffed another player there
  during that fight. Standing in the room is not enough. It opens the shortcut (a side door
  and a portal to the lever room); it never skips the lever or its cooldown.
- Characters who beat the boss before the dungeon existed get the flag once, at login, from
  their Bosstiary (`DungeonService.migrate`).

## Orc Fortress
- **Access:** Captain Brannoc: *Smoke Over the Brambles* (the abandoned war camp in the Ashen
  Dungeon, the gate in the south-west of the Bramble Hills), *War Orders* (3 orders, a drop only
  while the quest is active, read by Chronicler Maelis), *The Iron Horn* (5 Orc Tusks to Hilda).
  Then the **Fortress Gate** opens for good. *The Chief's Seals* follows the puzzles.
- **Sectors:** A entrance hall (no monsters; side door to the shortcut room), B war yard (two
  solo loops), C west and east barracks (team hunt), north gallery (top of the main loop),
  D ritual chambers (war altar, skull totem, the shamans' book), E guard hall (behind the
  Tribute Gate: needs the altar), F lever room (behind the Chief's Seal: altar + War Chant).
- **Puzzles:** War Altar: 5 Orc Tusks + Shaman's Fetish (orc shamans 22 %) + Brute's Iron
  Collar (orc brutes 25 %). War Chant: horn (west barracks), axe (east barracks), skull (ritual
  chambers), banner (war yard), in that order, from the two halves of a broken tablet.
- **Creatures:** Orc, Orc Archer (keeps 3 tiles away), Orc Guard (heavy armour, every blow
  lands), Orc Shaman (Cinder Bolt, Blood Mend), Orc Brute (Ground Slam).

## Mire Matriarch's Sanctum (Update 3.0, D-089)
- **Access:** the Pearl-Crowned Gate in the south-east of the Rootwood Hollow opens after *The
  Warden's Seal* (Fenwarden Orla), for good. The way out is the gate behind the entrance.
- **Sectors:** entrance (safe; side door -> shortcut room -> Pearl Pool), the Nave (spine of
  every loop: sentries, chanters, toads), Flooded Garden (west: the three springs, the
  wellhead, shell beds and moonreed), Still-House (kiln, mortar, still, the brothers' herbal),
  Sluice Hall (east: three valves, plaques, the rhyme, the gauge; the Flooded Stair north),
  Brood Galleries (north-east, team hunt round a toxic pit: brood keepers, toads, a colossus),
  Heart Chamber (the Brood Cradle, three veins, the mural, the Heart Gate), lever room (safe).
- **Purification:** shell beds and moonreed are `gather` spots (2 shells / 1 reed, back for that
  character after 90 s). Kiln: 3 shells -> Quicklime. Mortar: 2 Spore Sacs + Moonreed -> Sporebane
  Paste. Still: 2 Venom Glands + Moonreed -> Antivenom Draught. Each spring takes only its own
  cure (spawn: Quicklime, fungus: Sporebane, venom: Antivenom; the wrong one is refused and
  kept); the wellhead then needs the three clean springs -> `mire_sanctum.waters`.
- **Sluices:** Moon open, Sun shut, Root open, and the Root turned last -> `mire_sanctum.sluice`
  (the Flooded Stair drains). The gauge reads how many valves are right; reaching the right
  state with another valve last makes the water rush back (turn the Root again).
- **The Heart:** Brood Cradle: 1 Brood Sac + 2 Spawn Jelly -> `mire_sanctum.brood`. Veins Water
  (needs the waters), Stone (needs the sluices), Brood (needs the cradle), in that order ->
  `mire_sanctum.heart_rite`; out of order starts over. Heart Gate (seal) -> `mire_sanctum.heart`
  and the lever room.
- **Objects:** `gather {item, count, cooldown_s}`, `brew {needs, gives}`, `valve {group, key,
  target, last, flag}`, `gauge {group, target, flag, levels}`; see the table above.
- **Guide:** docs/guides (pt-BR), spoiler-free and with the solutions.

## The Sunken Forge (the Ashfall Peaks, part 3, D-128)
- **Access:** Ranger Tamsin: *The Forgemark* (level 55, after *Glass Guardians*: 4 Basalt Cores +
  3 Magma Glands). Then the **Forge Gate** in the east of the Magma Depths opens for good.
  *The Sunken Forge* (cross the Foundry, 10 forge thralls, 8 ember wraiths) and *The Heart Seal*
  follow; *The Heart of the Mountain* is the Forgelord.
- **Sectors** (`tools/maps/sunken_forge_map.py`, the Orc Fortress's ring): A entrance hall (no
  monsters; side door -> shortcut room -> Forge Portal to the lever room), B Foundry (two furnace
  blocks, a solo loop round each, lava under grates between them), C west and east bellows
  galleries (team hunt), upper gallery (top of the main loop), D Quench Hall (the altar), E Heart
  Hall (behind the Heart Gate: needs the rite), F lever room (behind the Heart Seal: rite + song).
- **Puzzles:** the Bellows Song: Foundry, west gallery, east gallery, Quench Hall bellows, in that
  order, from the two halves of the smiths' ledger (entrance, Quench Hall). The Quenching Rite:
  3 Slag Ingots (forge thralls 25 %) + 3 Ember Essences (ember wraiths 25 %) + 2 Basalt Cores.
- **Creatures:** Forge Thrall (armoured, Hammerquake), Ember Wraith (keeps 3 tiles away, Ember
  Lance), with obsidian sentinels and magma salamanders.
- **The Forgelord** (`forgelord_lair`): Hammerfall (front), Slag Hurl (splash marks round the two
  farthest players, molten slag left on the floor: `"look": "slag"` draws it orange), Firebreak
  (cross), Heart Pulse (ring, slows), the forge's help at 65 % and 30 %.
- **Guide:** docs/guides/03_forja_afundada.md (pt-BR).
