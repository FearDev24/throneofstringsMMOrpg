# Throne of Strings — Architecture

## Overview
```
 ┌─────────────── CLIENT (Godot, Android/desktop) ───────────────┐
 │ GameClient ─ ClientNet (ENet) ─ ClientState (mirror)           │
 │   WorldView (TileMapLayer, EntityViews, FX, camera)            │
 │   GameHud (joystick, action buttons, Battle List, Party List,  │
 │            chat, minimap, windows)                             │
 └───────────────▲──────────────────────────┬─────────────────────┘
       state/events (Dictionaries)      intents only
 ┌───────────────┴──────────────────────────▼─────────────────────┐
 │ SERVER (Godot headless)                                        │
 │ ServerHost (Node: config, log, backups, fixed 50 ms tick)      │
 │   ServerNet (ENet packets <-> GameServer)                      │
 │   GameServer (RefCounted: services + intent routing + tick)    │
 │     World · Targets · Combat · Spells · MonsterAI · Spawns     │
 │     Loot · Inventory · Equipment · Storage · Npcs/Shops · Quests│
 │     Skills · Experience · Stamina · Training · OfflineTraining │
 │     Party · SharedExperience · HuntSession · Chat · Admin      │
 │     PlayerSessions · Auth ── PersistenceService ─ Backend      │
 └────────────────────────────────────────────────────────────────┘
 SHARED: GameData (typed definitions from JSON), Configs, Proto, GridUtil, Fe4rConst
```

## Entry point
`main.tscn` → `main.gd`: `-- --server` (or headless without `--client`) loads
`server/scripts/server_main.gd` (`ServerHost`); otherwise `client/scripts/game_client.gd`.
Server code is loaded with `load()` so client exports exclude `server/`.

## Server
- **GameServer** (`server/scripts/core/game_server.gd`) owns the services, the session table and
  the route table (`message type -> required session state -> handler`). It enforces the
  handshake, session state (connected / authenticated / in game) and per-session rate limits.
- **Tick** (`GameServer.tick(now_ms)`, 50 ms): player movement (manual / follow / chase) →
  monster AI → auto-attacks & regeneration → training → stamina → spawns → corpse expiry →
  party evaluation → session linger/autosave → **replication flush** (per-map batched
  `ent_upd` / `ent_rm`, dirty `self` / `inv`).
- **Movement**: tile-based, 4 directions, speed enforced by per-creature step timers.
  Pathfinding: `AStarGrid2D` per map (players / monsters with PZ solid), greedy side-step for
  dynamic blockers, path cache with a re-path interval.
- **Combat**: `CombatFormula` (pure math) + `CombatService` (rounds, damage application, deaths),
  `TargetService` (validation), `SpellService` (mana, cooldowns, groups, range, LOS, AoE, heals,
  buffs), `MonsterAIService` (IDLE → ACQUIRE_TARGET → CHASE ↔ ATTACK → RETURN; only maps
  with players are simulated), `SpawnService` (slots, respawn timer, block radius).
- **Progression**: `SkillProgressionService` (the only place the skill curve lives),
  `ExperienceService` (level curve, XP distribution by damage / shared units), `StaminaService`.
- **Training**: `TrainingService` (dummy ticks, charges, cancellation), `OfflineTrainingService`
  (wall-clock maths on login, counter regeneration).
- **Party**: `PartyService` (membership keyed by name, channel, list, offline members),
  `SharedExperienceService` (rules, OFF/ENABLED_INACTIVE/ENABLED_ACTIVE, distribution),
  `HuntSessionService` (personal + party analyzer).
- **Persistence**: `PersistenceService` → `JsonFileBackend` (atomic writes + `.bak`, backups at
  start) / `MemoryBackend` (tests). Saved on login, logout, level up, quest completion, death,
  every `autosave_interval_ms`, and on shutdown.
- **Security**: see docs/NETWORK_PROTOCOL.md §Security.

## Client
- **ClientNet**: ENet client, `send(intent)`, emits decoded messages, RTT pings.
- **ClientState**: mirror of the server state; emits `changed(what)` + entity signals.
- **WorldView**: builds the TileSet at runtime from per-tile textures (AssetRegistry), draws
  entities (y-sorted), FX (damage numbers, projectiles, rings), pixel-perfect follow camera.
- **EntityView**: 3-frame sheet animation, pixel interpolation over the server step time,
  `flip_h` for LEFT, UP/DOWN keep the last horizontal facing.
- **GameHud**: layout for 640×360 landscape (integer-scaled), multi-touch `Fe4rJoystick` and
  `TouchButton`s, Battle List, Party List, chat, minimap, windows (`Windows.*`).
- **AudioService** (D-043, docs/AUDIO.md): client-only sound layer fed by ClientState signals
  (effects, footsteps, area music and ambient beds, boss theme); buses and volumes in the UI prefs.
- **AssetRegistry**: final art → placeholder → generic placeholder → magenta (never crashes).

## Data flow of an attack
`target {id}` → `TargetService.validate` → every tick `CombatService._auto_attack` checks range/LOS
and the round timer → `CombatFormula` → `damage_monster` (contribution, battle lock, analyzer) →
`fx` broadcast + `ent_upd` (HP%) → on death: XP distribution, quest progress, corpse + loot
roll, spawn slot timer, targets cleared.

## Performance notes
- Monster AI runs only on maps with players; think interval 150 ms; path cache.
- Replication only for dirty entities, batched once per tick per map; compression on.
- Client: no per-frame allocations in hot paths; Battle List refresh at 3 Hz, minimap at 4 Hz,
  entity views redraw only on change; TileMapLayer for the ground.
- Known limit: no area-of-interest culling inside a map (maps are small: ≤ 96×64).
