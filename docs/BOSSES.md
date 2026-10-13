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
