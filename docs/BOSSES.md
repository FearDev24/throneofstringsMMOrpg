# Bosses: levers, rooms and the Bosstiary

Data: `resources/data/bosses.json`. Server: `server/scripts/bosses/boss_service.gd`. Window:
`client/scripts/ui/bosstiary_window.gd`.

## Entering a boss room (the only way in)
- **Lever and plates:** every boss has a **lever** and **5 numbered plates** in front of it, drawn
  on the floor.
- **Pulling:** the player on **plate 1** (next to the lever) pulls it. Use the lever like any
  object: USE, or a tap / click on it.
- **The group goes in:** everyone standing on the plates is teleported into the room together. The
  room is cleared, so nothing is left from a previous group, and the boss spawns.
- **No other way in:** no portal leads into a boss room, and bosses never respawn by themselves.
  The room's exit portal leads back to the lever.
- **20-hour cooldown:** each player who goes in waits **20 hours** (`cooldown_hours`) before
  pulling that boss's lever again. If anyone on the plates is still waiting, nobody goes in, and
  everyone is told who is waiting and for how long.
- **One group at a time:** the lever refuses while players are inside.
- **Time limit:** after **30 minutes** (`room_minutes`) whoever is still inside is taken back to
  the lever.
- **Movement:**
  - While someone fights the boss, it follows them inside its closed room, as in the classic
    boss rooms.
  - When nobody is left to fight (the players left, died or hid), it walks back to its spot and
    heals.
  - Idle, it stays within 2 tiles of its spot.

| Boss | Room | Lever |
|---|---|---|
| Orc Chief | Orc Chief's Lair | Orc Fortress lever room (Update 2.0, docs/DUNGEONS.md; the old lever in the Ashen Dungeon is gone) |
| Hoarfrost Wyrm | Hoarfrost Wyrm Lair (new) | Frostfen Reach, north-east, where it used to roam |
| Mire Matriarch | Mire Matriarch's Bog (new) | Frostfen Reach, south-east, where it used to roam |
| Unspooler | The Unspooler's Loom | Frayed Ruins, the boss-floor court at the east end (D-068) |

## Boss mechanics (Update 2.1, D-087)
Data: `bosses.json` `mechanics`. Server: `server/scripts/bosses/boss_mechanics.gd` (BossMechanics).
Client: `client/scripts/world/boss_fx.gd`. Only the Orc Chief has them for now.

- **Marked skills:** the server picks the skill, fixes its tiles and its direction and sends them
  (fx `tg`). The client paints exactly those tiles; when the wind-up ends the server hits
  whoever is on them (`tg_hit`). A blow that will not land (the boss died, the room was cleared)
  removes its marks (`tg_end`). Moving out of the red is always enough.
- **Danger tiles:** while marked, the tiles are in `map.danger`. A player's automatic walking
  (chase, follow, click-to-walk) never steps into them; keys still can.
- **Phases:** each threshold triggers once per fight, with a banner and a roar. Leaving the room
  empty (or the lever's next group) resets the fight.
- **Group scaling (no level scaling):** HP +60% per player beyond the first; one extra reinforcement
  per two extra players. Taken when the group enters.

| Phase | HP | Skills | On entering |
|---|---|---|---|
| Warlord | 100-71% | Executioner's Strike, Brutal Charge | - |
| Call of the Horde | 70-36% | + Earth Rupture, Dominating Roar | Call of War: 2 orc guards + 1 orc archer |
| Last Stand | 35-0% | same (Rupture alternates cross / diagonals) | Last Call: 1 guard + 1 archer; fury: attacks 20% faster, cooldowns x0.75, red aura |

| Skill | Area | Wind-up | Cooldown | Damage | Notes |
|---|---|---|---|---|---|
| Executioner's Strike | 3 tiles in front (8 directions) | 1.3 s | 9 s | 80-140 physical | only with the target adjacent |
| Brutal Charge | a band up to 7 tiles in a straight line | 1.2 s | 15 s | 55-95 physical | stops at walls and at the first player it meets; slow 35% for 2 s (its own "slow" buff: a haste stays); target 3+ tiles away and on one of the 8 lines |
| Earth Rupture | cross (or diagonals) 6 tiles each arm | 1.5 s | 12 s | 50-85 earth | the boss's own tile is safe |
| Dominating Roar | radius 9 | instant | 20 s | - | allies alive: +30% damage for 10 s, no stacking; the boss +15% |
| Call of War / Last Call | free tiles near the boss | 1.5 s | once | - | at most 4 alive; no XP, loot, Bosstiary, tasks or quests; removed when the boss dies or the room empties |

First special 4 s after the fight starts; at least 2.2 s between specials.

Fairness rules (Update 2.1.1, D-088):
- **Always a way out:** a marked skill does not start while a player it would mark has no free
  tile outside the marks next to them (walls, reinforcements); the boss tries again a second later.
- **Phase openers queue:** crossing two thresholds with one blow still brings both calls.
- **Only the encounter in the arena:** the lair has no regular monster spawns; every creature
  besides the boss is one of its reinforcements.
- Phase notices use a translatable text ("%s enters a new phase: %s!").
- Marks also draw their corners above the creatures, so a tile under the boss's sprite or a name
  tag still reads as marked.
- Validation: `tests/unit/test_orc_chief_validation.gd` (whole fights from the lever with
  reference characters, late reactions, clean-up, rewards).

GM: `/bossskill <skill>` makes the nearest mechanics boss cast that skill on you, `/bosshp <pct>`
sets its HP (testing phases).

## Bosstiary
- **The window** (PC "Bosses" button, or Menu > Bosstiary) lists every boss:
  - **met:** a boss whose room you went into, or that you helped kill. It shows its name, your
    kills, the loot bonus, the next stage and where its lever is;
  - **never met:** "???" with a dark silhouette and only the region of its lever;
  - **cooldown:** "Lever: ready", or the time left.
- **Loot bonus:** kills of a boss raise the item chances of **that boss's** corpse for its
  owner, by stages:

| Kills | Loot bonus |
|---|---|
| 1 | +5% |
| 3 | +10% |
| 10 | +20% |
| 25 | +30% |

- **Who gets the kill:** every player who damaged the boss.
- **Saving:** the Bosstiary and the cooldowns are saved with the character.
- **GM testing:** `/bosscd` clears your own lever cooldowns, and the GM panel's teleport lists
  each boss lever (plate 1).
