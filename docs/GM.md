# Game Master (GM) account

GM accounts are protected by docs/SECURITY.md: the password alone gives nothing. Powers are
unlocked in game with an authorized computer + the phone code (GM button). Throw-away test
servers (`--gm-insecure-test`) keep the old behaviour for the accounts in `admin_accounts`. The owner's character **Adm Leo** is on the
`admin` account. The model is the classic GM/God account: the character is unblocked for testing,
and every power is checked on the server. A normal player's flags, even forged ones, do nothing.

## Powers (on by default when a GM logs in)
| Power | Command | What it does |
|---|---|---|
| God | `/god [on\|off]` | Takes no damage. HP and mana stay full. Spells cost no mana. |
| All spells | `/allspells [on\|off]` | Every vocation's spells and runes, with no level, magic level or vocation limit. The spellbook and the hotbar list them all. |
| No cooldowns | `/nocd [on\|off]` | No cooldowns and no exhaust. **Off** by default, so combos and cooldowns can be tested. |
| Ghost | `/ghost [on\|off]` | Monsters ignore you. **Off** by default. |
| Speed | `/speed <0.25-4>` | Walking speed multiplier. |

## GM panel
Open it with the **GM** button (PC menu grid) or with Menu > GM Panel. It has four tabs:
- **Poderes:** toggle the powers, set the speed, refill HP/mana, go to the temple, save, kill the
  target or everything around you, clean corpses, freeze the AI, respawn, show your position.
- **Teleporte:** every map. For each one: the entrance, each creature spawn (bosses in red),
  the NPCs and the portals. One click teleports you there. The list is built from the game data,
  so new maps and spawns appear without code.
- **Criar:** give any item (+1 or a stack) or summon any creature (x1 or x5), with a filter.
- **Comandos:** every chat command with a description. ▶ runs a command that takes no
  arguments; ✎ writes it in the chat for you to complete.

## Commands (also listed by `/help`)
- **Movement:**
  - `/tp <map> [x y]`: go to a map, or to a position on it.
  - `/goto <x y [map]|player>`: go to a position or to a player.
  - `/tpto <player>`: go to a player.
  - `/a <n>`: jump n tiles forward, through walls.
  - `/t`: go to the temple.
  - `/c <player>`: bring a player to you.
- **World:**
  - `/spawn <monster> [n]`: summon creatures next to you.
  - `/kill [radius]`: kill the target, or everything in the radius (gives XP and loot).
  - `/clean`: remove the corpses on the map.
  - `/respawn`: respawn the map's creatures now.
  - `/freeze`: freeze or unfreeze the monster AI.
  - `/spawninfo`: show the map's spawns.
- **Character:**
  - `/give <item> [n]`, `/gold <n>`, `/xp <n>`, `/level <n>`.
  - `/skill <skill> <level>`.
  - `/heal`, `/mana`, `/full`.
  - `/stamina <min>`, `/offline <min>`.
- **Content:**
  - `/quest <id> [done|reset]`: complete or reset a quest.
  - `/bestiary <monster|all>`: complete a bestiary entry.
  - `/charmpts <n>`: give charm points.
  - `/charmluck`: make charms always trigger.
  - `/partytest <player>`: form a party at once.
  - `/resetanalyzer`: reset the hunt analyzer.
- **Server:**
  - `/who`: list online players.
  - `/bc <text>`: broadcast to everyone.
  - `/kick <player>`: disconnect a player.
  - `/save`: save everyone now.
  - `/net`: show network statistics.
  - `/pos`: show your position.

## Tests
- `tests/unit/test_gm.gd` covers:
  - god mode;
  - casting another vocation's spells at level 1, at no cost;
  - no cooldowns;
  - ghost;
  - the movement and kill commands;
  - that a normal player gets none of it.
- In-game checks use a **copy** of Adm Leo on a separate test server (a throw-away data folder,
  account `dev`), so tests never touch the real save.
