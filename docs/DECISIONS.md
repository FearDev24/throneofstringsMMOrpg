# Strings — Architecture Decision Log

Each entry: context → decision → consequence. Newest at the bottom.

## D-001 Single Godot project with CLIENT / SERVER / SHARED folders
- **Context:** Master spec asks for Godot + GDScript for both client and headless server, with clear separation.
- **Decision:** One Godot 4.7 project. `main.tscn` starts the **server** when run with `-- --server` (or headless without `--client`), otherwise the **client**. Server code is loaded dynamically (`load()`), so Android exports exclude `server/` and `tests/`.
- **Consequence:** Shared definitions/protocol are literally the same files on both sides; no duplication.

## D-002 Raw ENet packets instead of scene RPCs
- **Decision:** `ENetMultiplayerPeer` used as a plain packet peer. Each packet = `var_to_bytes(Dictionary)`; `bytes_to_var` never decodes Objects. Range-coder compression enabled.
- **Why:** No node-path coupling, trivially testable, multiple bot clients in one process, explicit protocol (docs/NETWORK_PROTOCOL.md).

## D-003 Simulation core independent of networking (`GameServer`)
- **Decision:** `GameServer` is a `RefCounted` fed with `handle_message(session_id, msg)` and `tick(now_ms)`; outgoing messages go through an `outbox` callable. `ServerHost` (Node) + `ServerNet` only adapt ENet and real time.
- **Consequence:** Unit tests run the full rules with a fake clock and in-memory persistence (`tests/test_world.gd`), deterministic RNG seed.

## D-004 Tile-based authoritative movement (4 directions)
- **Decision:** Positions are integer tiles. The client only sends the desired direction (`move {d}`), the server steps the creature when its step timer allows (`player_step_ms`). Speed hacks are impossible by construction. Client interpolates pixel-by-pixel between tiles.
- **Range metric:** Chebyshev distance (diagonal counts as adjacent). Pathfinding: `AStarGrid2D` per map (4-dir), separate grid for monsters (PZ solid). Dynamic blockers handled by a greedy side-step.

## D-005 Blocking rules
- Monsters and NPCs block everyone; players block monsters but not other players (avoids body-blocking grief in towns). Objects (dummies, statues, depots) block.
- All creatures occupy one logical tile; 32×32 bosses are rendered larger but occupy one tile (simplifies pathing).

## D-006 Data format: JSON + typed definition classes
- **Decision:** Content lives in `resources/data/*.json` and `resources/maps/*.json`; loaded into typed classes (`Defs.*`, `Configs.*`) by `GameData` with a generic filler (`DefUtil.fill`). `GameData.validate()` cross-checks references; server refuses to start on invalid data; a unit test enforces it.
- The master spec's `CharacterDefinition` is implemented as character-creation rules (`config_character.json`).

## D-007 Maps authored as ASCII rows
- Maps are JSON with ASCII rows mapped through `tiles.json` symbols + metadata (spawns, NPCs, objects, teleports). `tools/build_maps.gd` generated the initial layouts; the JSON is the source of truth and can be hand-edited. `test_maps_connected` BFS-checks reachability.

## D-008 Persistence: JSON documents behind a backend interface
- **Decision:** `PersistenceService` + `JsonFileBackend` (one document per account/character, atomic tmp+rename, `.bak` fallback, startup backups) and `MemoryBackend` for tests. SQLite would need a GDExtension download; the interface allows swapping later.
- Passwords: PBKDF2-HMAC-SHA256, 16-byte random salt, 20k iterations (configurable), constant-time compare. Verified against the published test vector.

## D-009 Balance numbers (provisional)
- XP curve `xp_for_level(L) = 50 * (L-1)^2`. Skill curve `base_tries * rate^(level-base)`, rate tiers fast 1.1 / medium 1.4 / slow 2.0 / very slow 3.0.
- Melee max = `skill * attack * 0.12 + level * 0.5`; roll between 30% and 100% of max. Monster defense roll `0..defense`, armor `50%..100%`. Player shield: `shield_def * shielding * 0.1`, roll 50–100%.
- All values in `config_combat.json`; tune freely.
- Initially monster defense and armor both used a 50–100% roll. Tests showed mid-level melee barely damaged orcs, so monster defense now rolls 0–100% (`monster_defense_roll_min`) and the orc family's defense was lowered.

## D-010 Magic weapons
- Wands/rods (mage, cleric) are basic-attack weapons that spend mana per shot (feeds Magic Level) and deal elemental damage that ignores defense/armor but respects resistances. Bows need ammo in the ammo slot; arrows are consumed and tracked as supplies.

## D-011 Party membership keyed by character name
- Entity ids change each login, so parties store lowercase names. Offline members stay (shown offline, Shared XP inactive) until `offline_member_timeout_ms`, then are removed. Party sessions are not persisted across server restarts (as allowed by the spec).

## D-012 Shared Experience evaluation
- Evaluated every `evaluate_interval_ms` (1 s) and again at kill time. Membership rules: all members online, alive, level ≥ ceil(highest·2/3), same map and ≤30 tiles from the leader, contribution within 120 s. Floors are not implemented (single-layer maps); `shared_max_floor_diff` is kept in config for later.
- Monster XP is split by damage between "units": a party with ACTIVE shared XP is one unit; its share is multiplied by the vocation bonus (if monster XP ≥ 20) and divided equally; stamina multiplies each member's own portion.

## D-013 Logout, linger and reconnection
- Logout is refused while battle-locked. On connection loss during battle lock the character lingers until the lock expires (it can still be attacked); logging in again re-attaches the same live character (basic reconnection). The client auto-reconnects with in-memory credentials.

## D-014 Offline training & stamina use wall-clock time
- Computed on login from `last_logout_at`/`started_at` (unix time). Admin `/offline N` adds simulated minutes for testing (dev mode only).

## D-015 Camera/scale (user direction)
- Virtual resolution 640×360, zoom 1 (≈40 tiles across), `canvas_items` stretch with **integer** scaling (2× on 1280×720, 3× on 1080p phones) so the 16×16 characters stay pixel-perfect and small, as in the user's reference. Movement is interpolated per pixel and walk frames use a fixed, data-driven frame time for fluid micro-animation (`resources/data/sprites.json`).

## D-016 First final art: user-supplied mage
- `teste de personagem.gif` (16×16, 2 frames, 100 ms) was converted into the standard 48×16 sheet at `assets/characters/mage.png` (IDLE = f0, WALK_A = f1, WALK_B = f0); the original is kept in `assets/source/`. Its idle uses both frames at 100 ms (`sprites.json`).

## D-017 Chat commands for admin tools
- Dev/admin tools are chat commands (`/spawn`, `/tp`, `/give`, `/level`, `/skill`, `/offline`, `/net`, ...) gated by `dev_mode` **and** `admin_accounts`. Arguments are parsed as data; nothing is evaluated as code.

## D-018 Shield defense with diminishing returns
- Integration testing showed 118 of 118 wolf attacks fully blocked: linear `shield_def * shielding` scaling (plus Shielding growing from each block) made early warriors invulnerable.
- Now `effective = shield_def * 1.5 * s / (s + 20)`, and armor rolls 0–100%. Rats hit for 0–6. Values in `config_combat.json`.

## D-019 Tap-to-walk / tap-to-interact (mobile)
- The device test showed that tapping a distant NPC was correctly refused by the server ("too far"), but that is poor UX on a phone. New intent `walk_to {x, y, r}`: the server pathfinds (validated: same map, ≤ 30 tiles). The client walks to the NPC, object or corpse and interacts on arrival. Joystick input always cancels it (manual priority).

## D-020 Dev autologin for devices (debug builds only)
- `user://dev_autologin.cfg` lets the APK log in unattended on emulators/phones for testing. It is ignored by release builds, and passwords are never persisted by the normal client (only host/port/account).

## D-021 Diagonal movement (user request)
- Players move in 8 directions. Keyboard: Q/E/Z/C (and numpad 7/9/1/3) for diagonals, like classic tile MMOs; the joystick uses 45° sectors. A diagonal step takes `diagonal_step_multiplier` (1.4) × the straight step time (`config_combat.json`). Corner-cutting is allowed (only the destination tile must be free). Potion keys moved to F1/F2 and Stand/Chase to X. Monster/chase pathfinding is still 4-directional.

## D-022 Monsters surround targets instead of queueing
- Reported by the user: melee monsters lined up behind each other. Now each melee monster chooses a free tile adjacent to its target (8 slots, closest first, reserved for 900 ms) and paths around other creatures (they are temporary A* obstacles). Proven by `tests/unit/test_surround.gd`: with the old logic 4 wolves ended in a line (1 adjacent); with the new logic all 4 wolves and 6 of 6 rats close the box.
- The 1-px idle/walk bob was turned off on request (it made characters look like they were floating). `idle_bob_ms` / `walk_bob_px` stay in `sprites.json` (0 = off).

## D-023 Class spells: classic mechanics, Strings names (user request)
- The user asked for class spells "identical to Tibia". Research source: TibiaVault spell list (tibiavault.com/spells) and TibiaMobile. The **mechanics** mirror the classic kits: the same spell kinds, area shapes (waves 1-3-3 / 1-3-3-5-5, beams 5/7, circles r1-r4, front sweep), level requirements, mana costs, cooldowns and attack/heal/support group cooldowns. Knight→Warrior, Paladin→Archer, Sorcerer→Mage, Druid→Cleric.
- **Names and incantations are Strings's own** (master document: own identity, no proprietary names). They use a small conlang: vaen = heal, ist = lance, unda = wave, radi = beam, tempes = storm, kor = blow, vas = around, velo = speed, aeg = ward, tul = party, dur = greater, mor = supreme, min = minor; the elements are pyra, gel, vol, terr, sanc, nekr and fer.
- Rune spells, the Monk vocation and utility spells (light, levitate, invisibility, cures, summons) are out of scope for this round.
- Waves and beams follow the character's look direction. Attacking or casting at a target turns the character toward it, which makes them usable on a phone. Area tiles need line of sight from the caster and skip PZ.
- Typing a spell's words in local chat casts it through the same server validation as the button. The words are said aloud (chat channel `spell`, shown above the caster).
- The 6-slot bar is a client preference saved per character (`user://spellbar.cfg`). Without one, it shows the newest attacks, heals and support spells for the current level.

## D-024 Spell icons and element effects
- The icons are generated from data (`tools/art/spell_art.py`) so all 63 stay consistent: DawnBringer-32 ramps, top-left light, dark outline, and a frame ring coloured by spell group. Supreme spells get a gold ring, and tiers get pips.
- The effects are frame-animated sheets played by `WorldView._anim`:
  - area spells animate on every covered tile, staggered outward from the caster;
  - projectiles use rotated `bolt_<element>` sprites (bows use an arrow);
  - damage shows an elemental impact;
  - heals, buffs and mana-ward hits have their own sparkles.
- Every effect falls back to the old drawn shapes when a sheet has no final art (`AssetRegistry.has_final`).

## D-025 Walls you can climb without a floor system
- The user asked for city walls with towers the player can climb. Real multi-floor maps (Tibia z-levels) would touch every system: pathfinding, LOS, rendering and spawns. Instead the ramparts are **geometry on the same floor**. The city wall is three tiles thick: an outer battlement row (solid, but arrows and spells pass), a walkway, and the inner wall. The walkway is enclosed on both sides and reached only by stair tiles inside the town (verified by `test_town.gd`), so it reads and plays as being "on the wall". Walkways are not PZ, so archers can defend from them.
- 2.5D look: walls with `autoface` show their front (`<id>_face` art) where the tile below is not a wall. Battlements use `<id>_vert` art on north-south runs.
- Roofs and decor are client-only map layers. A roof hides the interior until the player steps inside the house (including its door row). The fountain is a big y-sorted sprite over `o` collision tiles.
- The Hollowmere sewers are a new low-level rat area under the town, entered by a street grate and left by a ladder (plain teleports).

## D-026 HUD look and item art
- Every HUD element uses one frame (`UiKit.draw_frame`: dark fill, black outline, gold bevel) and one bar style (`UiKit.draw_bar`), and windows use a matching panel. Action buttons carry pixel icons (`assets/ui/icon_*`) instead of text, which reads better on a phone. Status icons reuse the spell icons of the active buffs.
- Item icons come from hand-drawn family templates recoloured per material (`tools/art/item_art.py`), so weapons, armour, potions and loot stay consistent. Sprite Forge also accepts non-square art (`width`/`height`) for large decor such as the fountain.

## D-027 Terrain borders and big decor ("Tibia Pocket" look)
- Tiles have `border` priorities (water 1 < stone floors 10 < sand 20 < dirt 25 < grass 30). For each cell, the client overlays the ragged edge of every higher-priority neighbour: N/E/S/W edges, outer corners for diagonal-only contacts, rounded inner corners where two edges meet. It adds a darkened rim and a soft contact shadow. Pieces are generated at runtime from the terrain's own texture (cached), so a new biome only needs its base tile art plus a priority.
- Tiles can show a big sprite (`decor`, one variant per cell, y-sorted) over a `ground` tile. `art` reuses another tile's texture (e.g. PZ garden grass looks like grass). This is the reusable kit for new maps and biomes.
- The HUD pieces are generated at their exact pixel size (`UiArt`, `BronzeStyleBox`), so they stay crisp on phones and PC without per-resolution assets.

## D-028 Depth rule for objects (user feedback: "characters must walk behind objects")
- Every tall object separates its **footprint** (solid tiles: the base only) from its **sprite**, which is centered on the footprint and may rise above it over walkable tiles. Drawing is y-sorted by the footprint's base row, so a character standing behind a tree canopy, the fountain jet or any future decor is hidden by it, and one standing in front is drawn over it.
- Applies to map `decor` entries (x, y, w, h = footprint) and to per-tile decor (trees, bushes, boulders: 1-tile footprint, 32 px sprite). New objects only need a footprint and art taller than it.
- The fountain was redrawn at 80x96, centered on the plaza's stone cross. Only the front of the basin is solid (rows 24-26, front corners open). The row under the far rim (23) is walkable, and the rim, pillar and jet cover whoever stands there, so players can walk right behind the basin. Rule of thumb for new objects: the solid footprint is the front or base, and the back part of the art hangs over walkable tiles.
- Houses follow the same rule. The roof rises `lift` tiles (default 1, per-roof in the map's `roofs`) above the back wall and is y-sorted with creatures by the facade's base line. A character walking behind a house is hidden by the roof, and one in front is drawn over the facade. When the roof hides your own character it turns 72% opaque so you never lose sight of yourself. Inside the house it fades out completely.
- Walls and trees follow it too:
  - **Walls:** tiles with `height_px` (stone/wood/dungeon walls and battlements 8 px, cave walls 6 px) draw their front row as a y-sorted sprite that rises above its tile whenever there is walkable ground behind it. The art is stretched by repeating a middle band, so brick courses and merlons stay crisp. Characters behind the city walls, behind battlements on the ramparts and behind house walls are partly hidden.
  - **Trees and decor:** they already stand on their base. Every decor object now has an occlusion zone, and while your own character stands in it the object turns 60% opaque (see-through), like the roofs.
- NPCs, creatures and objects follow the rule too. Creatures stand 3 px above the tile bottom (a ground shadow was tried and removed at the user's request), so the one in front overlaps the feet of the one behind. Interactive objects (depot, training dummy, statue) were redrawn at 32x32 on a 1-tile base and fade while they hide you.
- **Standard for new assets:** docs/ART_STANDARD.md "Depth" is mandatory before creating any asset, and `tests/unit/test_depth_rules.gd` fails the suite when a wall lacks `height_px`, when decor lacks a ground tile or art taller than its footprint, or when an object does not rise above its tile.

## D-029 Animated portals and reusable rock
- Portals are floor-level animated effects: the `portal` tile has `floor_anim: portal_anim` (an 8-frame, 24x24 transparent void vortex from `tools/art/portal_art.py`, played at 9 fps) and `ground: "auto"`. Its ground is the most common walkable neighbour (road, grass or cave floor), so only the swirling circle shows, with no square background. Walkable floor effects are drawn under creatures, and the tall-object depth rule does not apply to them.
- `rock` is again a cliff tile (seamless Voronoi stone mass with 3 variants, a `rock_face` front and `height_px` 6, from `tools/art/terrain_art.py`). Per-tile boulders are a separate `boulder` tile (`O`) for isolated rocks, so large outcrops no longer look like a grid of boulders.

## D-030 The game is now "Strings"
- Renamed on the user's request (2026-09-24), together with moving to the GitHub repository https://github.com/FearDev24/throneofstringsMMOrpg.
- Changed: everything the player sees (window/app name, Android app name, package `com.throneofstrings.game`, server name and MOTD) and the docs.
- Kept on purpose: internal code identifiers (`Fe4rConst`, `Fe4rJoystick`, `fe4r_const.gd`) and the original master spec file name. Renaming them changes nothing for players and risks breaking references.
- The Godot user-data folder follows the project name. The local server's accounts and characters were copied from `app_userdata/Fe4r` to `app_userdata/Strings`; the old folder was left untouched.

## D-031 NPC life
- The server (`NpcService.tick`) moves NPCs: every 3-7 s they take a step around their spawn tile, within `wander_radius` from npcs.json (traders 1, others 2). They never step onto teleports or out of their protection zone, and never through walls or objects. Their step is 400 ms, calmer than players.
- With a player within 2 tiles they stop and face that player (server-side facing, so everyone sees it), so a conversation or a purchase never walks away. Talk range is still 3.
- The client shows markers above NPC names: a gold "!" (a quest the player can take), a "?" (a quest ready to turn in) and a coin bag (traders). Tests: `tests/unit/test_npc_life.gd`.

## D-032 Two HUD layouts: mobile overlay and PC panels (player's choice)
- **Mobile**: the HUD overlays the full-screen map (joystick, round action cluster, floating windows).
- **PC**:
  - The map renders into its own 640x360 SubViewport frame with nothing drawn over it except transient feedback.
  - The virtual screen is the window divided by an integer factor (2 on 1080p), so it stays pixel-perfect.
  - A right sidebar holds vitals, minimap, menu, target, battle list and a column where windows dock and stack (inventory, analyzer, quests, character, party, spellbook).
  - A bottom strip holds the chat and a square hotbar labelled with its keys.
  - The joystick is hidden.
- **Manual only (user feedback):**
  - An automatic mode that switched on window size was removed: after maximizing, clicks went wrong.
  - The player switches in Menu > "HUD: … (switch)". The choice is saved in `user://ui_prefs.cfg`.
  - Resizing or maximizing never changes the HUD; the PC layout only recomputes its scale.
- **Opening suggestion:** on entering the game, if the detected device (PC / mobile) differs from the chosen HUD, a dialog offers Switch / Keep / Don't ask again (once per session).
- **Click-through fix:** a switch applies the new scale, waits one frame, rebuilds the HUD, and then swallows clicks for 0.35 s. Before this, the click that triggered the switch landed on whatever control appeared under the pointer; tests showed a spell slot opening the spellbook.

## D-033 — PC HUD fills the screen; the map never stretches
The PC layout scales the UI by a whole number (window / f) and draws the 640x360 map in a SubViewport at a whole-number zoom (`map_zoom`, the largest that still leaves one 310 px window column and the chat). Every other pixel belongs to filled panels, Tibia-style: HP/mana bars on top, a right column (portrait, minimap, menu buttons, target, battle list, docked windows), a left window column when two columns fit, and the hotbar and chat under the map (the chat takes the leftover height). Docked windows can be minimized to their title bar. The window size is polled every frame, because fullscreen transitions report the final size late.
Stretch: the project uses `scale_mode="fractional"`, and the client applies a whole-number scale itself (`content_scale_size` = window, `content_scale_factor` = f) on every window size change. Godot's `integer` mode worked out the on-screen area at the moment of resizing and kept black margins: a maximized 1920x1009 window showed a 1370x720 picture. This was tested with real screen captures after a Windows maximize, and reproduced in an empty project.
Update: the PC interface keeps its 1x scale up to about 1280x700 per scale step (1x on 1080p, 2x on 1440p and up). The map sits in the center between two window columns. The player sets the map size with the Map -/+ buttons (under the map) or Ctrl + mouse wheel, in 0.25 steps from 1x up to the largest size that still leaves a window column and the chat. The choice is saved in `ui_prefs.cfg` (`map_zoom`, 0 = automatic: the largest whole zoom). When the map is too wide for two columns, the left-column windows move to the right column.

## D-034 — Light pass for dark areas
Maps with `area_type` cave, dungeon or boss use a darker ambient (a `CanvasModulate` of about 0.45 to 0.55). The player carries a warm `PointLight2D`. Its texture is a radial gradient with constant interpolation, so the light falls off in a few pixel-art bands rather than a smooth blur.

Wall torches are hung automatically, with no map data. A torch goes on a flat stretch of wall front (wall on both sides, floor in front, solid behind), at least 6 tiles apart, filtered by a cell hash. Each torch is a y-sorted 3-frame sprite with its own flickering light. Only lights within about 22x14 tiles of the player are enabled. A map can still set its own `ambient` (the sewers use 0.5/0.52/0.47).

## D-035 — Damage scaling, cooldown tiers and the attack combo
Spell damage already follows the classic rule: `roll = level x 0.2 (+1 per 5 levels) + skill x factor + base`, where the skill is the magic level (magic spells) or weapon skill x attack / 20 (weapon spells). Level adds a steady flat amount. The skill multiplies, so it gives the bigger jumps.

Attack cooldowns follow tiers, so every kit forms a rotation: basic strike 2 s, small area 4 s, big area and strong strike 8 s, supreme strike 24 s, area ultimate 40 s, all behind the 2 s attack exhaust. A unit test enforces the tiers.

Attack combo: an attack spell that is DIFFERENT from the previous one, cast within 4 s of it, adds a link (+5% damage each, up to x4 = +15%). Repeating a spell or pausing resets it. The client shows "COMBO xN".

## D-036 — Elemental tables, runes and the bestiary
- **Elements:** every creature has modifiers for all 7 elements (negative = weakness, 1.0 = immune). `test_creature_elements.gd` rejects a creature without the full table.
- **Runes (docs/RUNES.md):** only the area runes plus paralyse, bombs, magic wall and wild growth, with original names. A rune is an item pointing to a rune spell (`rune: true`, cast only via `C_USE_RUNE`), validated on the server: level, magic level, vocation, 7-tile range, line of sight, no PZ, shared 2 s exhaust.
  - Bombs and walls create fields that burn monsters every 2 s (credited to the thrower). Monsters path around fields.
  - Barriers block walking (and missiles, for the arcane barrier) and expire by themselves.
  - Runes are sold by Brom or conjured from a blank rune (mage/cleric).
- **Bestiary:** a kill counts for everyone who damaged the creature. Three stages per creature class (`bestiary_class` in monsters.json) unlock its stats, then its elements, then its loot and where it lives. Completing a creature gives charm points (charms themselves come later). The bestiary is saved with the character.

## D-037 — Items are where the game shines
The world art stays simple. The items a player carries carry the visual charm instead.
- **Rarity:** each item has a `rarity` in items.json (common by default). Basic gear stays common and plain. Better gear gets:
  - a coloured frame with corner gems and a soft glow;
  - from rare up, a breathing glow and a band of light sweeping the icon (a pixel-snapped shader);
  - from epic up, sparkles.
- **Icon effects** (`fx`): embers on fire wands and fire runes, bubbles in potions, frost twinkles, sparks, venom drops, nature and holy motes, arcane stars. They are drawn in texels of the icon, so they keep the pixel grid.
- **Art:** rare and epic weapons and armour use "fine" templates in `tools/art/item_art.py` (gems, gold bands, a glint).
- **Feel:**
  - a new item in the backpack or equipment flashes (reordering does not);
  - hover highlights the cell in its rarity colour;
  - the selection pulses;
  - hovering shows an item card with the 2x icon, the name in the rarity colour, the stats, the requirements and the value;
  - the equipment window sits on a lit display case.
- Rarity and fx are client-side looks only. The server ignores them.

## D-038 — Map editor (PC dev tool)
The owner builds and edits maps himself in `editor/map_editor.tscn`. The editor is also reachable from the login screen (PC only). Guide: docs/MAP_EDITOR.md.
- **Same look as the game:** it renders with `WorldView` and `EntityView` themselves, not a copy. Borders, variants, wall faces, decor, roofs, torches and the ambient tint match the game by construction.
- **Same format, no new fields:** it writes exactly what `tools/build_maps.gd` writes (same key order, integers stay integers, no trailing newline). Every existing map re-saves byte for byte (`test_map_editor.gd`). The server and client loaders are unchanged.
  - Per-cell PZ and hand-placed lights would have needed new fields. Instead, the PZ brush swaps tiles for their PZ twins found from tiles.json, and lighting stays driven by the area type and the optional `ambient`.
- **Safety:** it only writes `resources/maps/<id>.json`, with ids limited to `[a-z0-9_]+`. Saving is refused while validation has errors, because the server refuses broken maps at start. Validation covers what the server relies on: spawn point, portal targets and destinations, global spawn ids, monsters, NPCs and bounds.
- **Test in game** runs a separate dev server (port 7979, own data dir) and an auto-logged admin client that `/tp`s to the map. It never touches the normal server data.

## D-039 — Terrain kit v2: richer ground, wall fronts, props and living water
- **Generators are the source of truth.** The core grounds that were hand-edited JSON (grass, dark grass, flowers, dirt, sand, town stone, cave and dungeon floors and walls, water) now come from `tools/art/ground_art.py`. Snow, ice, mud, leaf litter and swamp water stay in `biome_art.py`, which now reuses its noise. Props are in `prop_art.py`; new nature decor is in `nature_art.py`. `tools/art/tile_sheet.py` renders review sheets, picking variants with the client's own cell hash.
- **Variants join each other, not only themselves.** The tone noise pins its tile-edge lattice points near the middle value, and details stay 1 px inside the tile. So any variant can sit next to any other, and no 16 px grid shows. Big grounds have 8 variants (base + `_v1`..`_v7`). One or two of them carry a rare detail: daisies, a pebble, clover, cracks, stones, shells, a starfish, moss, a missing cobble, puddles, rubble, chipped slabs, twigs or tracks.
- **Same style:** 16x16, DawnBringer-32 names only, light from the top-left (raised details lit top-left and shaded bottom-right; grooves the other way round), clustered tones, no dithering, calm bases so characters stay readable.
- **Walls:** cave and dungeon walls get real `_face` art (3 variants each: lit lip, strata or brick courses, shaded base; moss and crack variants). Stone and wood fronts get a third variant (moss plus a cracked brick; a mid rail with iron nails). Cave wall tops have 3 variants.
- **Borders with depth** (`world_view.gd`, generic for every terrain): the spilled edge is a lip lit from the top-left. Its bottom/right rim is dark (the lip's thickness), with a second shaded row on south edges. The cast shadow falls to the bottom-right. Where solid ground meets a liquid (non-walkable tile with a `border`), the shadow becomes a foam line with broken spray.
- **Water:** deep water (`water_deep`, `V`, border 1; shallow water is now border 2, so it spills onto deep water). The `water_anim` crest overlay (24 frames) uses the existing `floor_anim`. Each cell starts at its own frame (a phase from the cell hash), and animations on non-walkable tiles are drawn under the borders so the shore covers them.
- **New decor with depth** (32x32 art on a 1-tile footprint, `test_depth_rules` passes): `U` stump, `l` log, `p` small rocks, `a` crate, `z` barrel, `F` fence, `I` lamppost, `J` signpost and `G` well. They all use `ground: auto`. `%` bushes now pick from bush / bush_2 / bush_flower, and `O` from boulder / boulder_2.
- **Placement** (planned and mirrored, never scattered on paths):
  - Hollowmere (`town_layout.py`): lampposts on the plaza corners and at both gates, barrels at the shop, crates at the forge, a well on the temple axis.
  - Greenwood: signposts at both road ends, rocks flanking the bridge, stumps and logs mirrored across the road, a deep channel down the middle of the river.
  - Kit showcase: a deep sea, a camp, and props in the forest and on the plains.
- Walkability of paths, spawns and every tested cell is unchanged; all unit tests pass. Screenshots and contact sheets are in `docs/art_screens/tiles/`.

## D-040 — Terrain kit v3: calm biomes, murky water, more decor
- **Audit result:** the biome grounds (snow, ice, mud, leaf litter, swamp and sewer water) were the noisiest tiles. Thresholded noise made hard white blocks on snow, loud repeated cracks on ice and dithered specks on water. They are redrawn in `tools/art/biome_art.py` with the same rules as `ground_art.py`: edge-pinned seams, details 1 px inside the tile, light from the top-left. Tone patches are now scattered hand-shaped blobs, which stay round at 16 px. Snow gets wind drifts (a white crest with a steel lee). Ice is a calm sheet with a rare glint, crack or bubbles. Mud has wet hollows, lit clods, a puddle and boot prints. Leaf litter has a few lit leaves, a twig, acorns and a fern sprout. Rare details stay in 1-2 variants out of 8.
- **Murky water:** swamp and sewer water share `effects/murk_anim` (a bubble rises, pops and leaves a ring that fades; phase per cell). Lily pads, a flowering pad, algae and sewer debris are rare variants.
- **Shore colour per liquid:** new optional tile field `foam` (hex). Ground spilling onto a liquid draws its shore line in that colour: moss scum for swamps, grime for sewers. Liquids without it keep the white surf and broken spray of D-039, so old data renders as before.
- **More variants:** dark grass and flowers go to 8 variants. `boss_floor` (was 1 flat tile) and `sewer_floor` (5 px courses that did not divide 16, so a seam showed) are now flagstones from the dungeon slab generator, with their own palettes: umber slabs with rare glowing fissures for the lair, damp stone with moss in the joints for the sewers. The dungeon wall top gains moss and crack variants. The wood wall front and top lose their random dark dots (plank grain streaks and knots instead).
- **Walls read darker than floors:** the cave wall top used the floor's stone tone, so rock and floor blurred together. It is now charcoal rock with facets lit top-left and night cracks.
- **New decor with depth** (32x32 on a 1-tile base, `test_depth_rules` passes): `A` snow_rock (ground snow; replaces grass-grounded boulders on snowfields), `E` fern, `K` stalagmite and `h` woodpile. They are placed as planned pairs: stalagmites against the Mossy Cave chamber walls (a flood fill proves every walkable cell stays reachable and no spawn centre, teleport or spawn point is covered), ferns at the foot of Greenwood tree clumps, woodpiles by the Greenwood stumps, at the Hollowmere forge and on both sides of the showcase camp well.
- **Ownership:** `town_art.py` no longer writes `sewer_floor`/`sewer_water` (`ground_art.py` and `biome_art.py` do), so rerunning a generator never overwrites another one's art. `docs/.gdignore` stops Godot from importing (and exporting) the review screenshots.
- No ids, symbols or protocol changed; all unit tests pass. Screenshots, zoom crops, before/after and contact sheets are in `docs/art_screens/terrain_v3/`.

## D-041 — Monster roster: 7-frame sheets, biomes and a curve for the numbers
- **Roster:** the 6 original monsters were redrawn, and 14 original creatures were added across every tier and biome (docs/MONSTERS.md):
  - forest, swamp, cave, snow, desert and dungeon;
  - two new 32x32 bosses: the Mire Matriarch and the Hoarfrost Wyrm.
  All are drawn in `tools/art/monster_art.py` on a small canvas toolkit (lit ellipses and polygons shaded from the top-left) and exported through the usual `art_src` → `sprite_forge.gd` → `assets` pipeline.
- **Sheets:** `[IDLE][WALK_A][WALK_B][IDLE_B][PASS_1][PASS_2][ATTACK]`. The first three frames are the old layout, so anything that knows only 3 frames still works. The client takes the frame count from the square frames of a monster sheet and shows `attack_frames` during the attack lunge. No bob and no ground shadow: motion lives in the pixels.
- **Corpses:** every creature leaves its own corpse; swamp things, ice creatures and undead leave bog water, meltwater and ash instead of blood.
- **Data:** every monster has an explicit `attack_element`, the full 7-element table with thematic weaknesses (fire kills plants and ice, ice slows the desert, holy breaks the undead), a `bestiary_class`, a description, and `walks_on_fields` where it fits. Abilities use only the existing `aoe` type.
- **New hunting maps:**
  - Frostfen Reach: snow heights above a thawing fen, reached through a portal on Bramble Hills' west edge;
  - Sunscar Wastes: a desert with an oasis and a sun-baked rocky shelf, reached through a portal on Bramble Hills' east edge.
- **Loot:** creature products get their own icons and rarity (common skins up to the epic Mire Pearl). Brom buys them.
- **Balance rule** (enforced by `test_monsters.gd`):
  - XP/HP stays at 0.25–0.65 for creatures and 0.6–0.85 for bosses;
  - max hit stays between 0.8·√HP and 2.4·√HP;
  - each tier's weakest creature gives more XP than the tier below.
  This is the curve the original six already followed.

## D-042 — Animations are data-driven, light and pixel-true
Richer motion without changing the game's visual language (full spec: docs/ANIMATION.md).
- **Characters:** the vocation sheets grow from 3 to 8 frames: blink, attack and cast poses.
  - Timing lives in `sprites.json`. Old 3-frame sheets keep working.
  - The walk follows the pixels walked (`stride_px`).
  - No bob or floating: `idle_bob_ms` and `walk_bob_px` stay 0.
  - The mage's original frames 0-2 never change (a test checks their hash).
- **Spells:** a spell's look is derived from its data: type, element, and the roots and power words of its incantation (`min` / `dur` / `mor`). So every spell and rune looks distinct, and new spells need no code. A test checks every sheet exists and no two different incantations look the same.
- **Area spells** light their classic SQM tiles in sequence, outward from the caster or from the rune's tile.
- **Colours:** every effect and damage colour is a DawnBringer-32 palette colour (checked by a test).
- **Scenery:** grass, water, chimney smoke, torch embers, leaves and fireflies.
  - Fixed pools, drawn only near the camera, no nodes per particle.
  - Built for mobile.
- **Protocol:** no change. Everything reads the existing `fx` messages. The server ignores all of it.
- **Proof:** `tools/anim_proof.py` records real client + server runs under xvfb. `tools/anim_strip.py` turns the timed screenshots into strips and GIFs in `docs/art_screens/animations/`.

## D-043 — Smooth with many players and on weak phones (branch `cloud/netperf`)
Speed and robustness only: no rule, number, id or piece of art changed. Numbers and method are in
docs/PERFORMANCE.md.
- **Measure first.** `tools/load_test.gd` drives N real bots (the integration test's `TestBot`)
  against the real server process, and a rendering client under xvfb. The "before" numbers were
  committed before any optimisation. The server's `--perf-log` also profiles every tick step:
  replication was 87 % of a 100-player tick, and three quarters of the client's draw calls were
  terrain borders.
- **Area of interest sized so nothing visible changes.** The box (37 × 28 tiles) covers the screen
  and the largest minimap view, so every dot and name a player could see before is still there.
  The effect is largest when players spread out and on the big maps. It snaps to a 4-tile grid,
  so the full scan runs every few steps instead of on every step. The own character, its target,
  follow target and heal target are always sent. Static objects stay in every snapshot.
- **Protocol v2, negotiated.** v1 clients keep getting full states from the same server. A v2
  client falls back to v1 on an old server. Partial `ent_upd` entries use `null` for a field that
  disappears, so no stale key survives a merge. Only the fields that already existed are used; no
  message or field was renamed.
- **One delta for everyone.** The server does not copy every state per client. It keeps the last
  broadcast state per entity and notes the few clients that hold something else (fresh snapshots).
  The common case costs no per-client write.
- **Queued ENet sends.** `ENetMultiplayerPeer.put_packet` costs about 15× `ENetPacketPeer.send` and
  sends a datagram per call. The server now queues packets on the peer, on the channel
  `put_packet` uses (the client sees byte-identical packets on the same channel). It flushes
  after each poll and after the ticks. Kicked connections close 150 ms after the kick, because
  ENet drops queued packets on disconnect and the client would never learn why.
- **Exactness first.** Every optimisation keeps the same result:
  - the monster AI builds its occupied-tile list only when it actually recomputes a path, and it
    is the same list;
  - the skill summary is cached until the skills change;
  - the border atlas is pixel-identical on all 10 maps (`tools/check_border_batch.gd`).
- **Client smoothing.** Creatures glide over the cadence the server really steps at (whole ticks,
  and the slower monster think clock), so walking no longer stops for a moment on every tile.
- **Prediction is optional** (default on; `ui_prefs.cfg [net] predict=false` or `--no-predict`). It
  only moves the own sprite, never more than 2 steps ahead. Every server position confirms it or
  replaces it. After a rollback it waits for the server, so a rooted character does not jitter.
  The server still validates every step.
- **Weak GPUs.**
  - Effects that start off screen create no nodes.
  - At most 8 short effect lights live at once (each light is another render pass).
  - Footstep dust is one node.
  - Entity views far off screen stop animating.
  Under normal load all of this looks exactly as before.
- **Reconnect keeps the session.** A dropped connection outside a battle still removes the character
  from the world, as before. Its unsaved runtime state (hunt, cooldowns, buffs, heals over time,
  target) is restored if it comes back within 2 minutes. That also closes "relog to reset
  cooldowns". A real logout starts over, as before.

## D-044 — Gear for levels 1-100: regional items, curves and small sets (branch `cloud/items`)
Items carry the game's charm (D-037), so every level range and region now has gear to chase (docs/ITEMS.md).
- **Catalogue:** 57 original items, levels 15-95:
  - swords, axes, clubs, bows and arrows;
  - a mage wand and a cleric rod per element;
  - shields, helmets, body armour, legs, boots, amulets and rings.
  Each has a region (frost, desert, swamp, dungeon, cave), a rarity and an `fx` where it fits.
- **Coverage:** every vocation has gear for each weapon family and slot it uses at most 25 levels apart, up to level 75 or more (arrows: 65).
- **Where items come from:**
  - Shops sell only common and uncommon: the 15-25 regional shop tier, from Hilda and Brom.
  - Rare items drop from biome creatures (1% or less), epic items very rarely (0.2% or less).
  - Legendaries drop only from the three bosses (0.8-1.2%).
- **Re-tiered gear:** the level-8 shop gear and the two shop runes change from rare/epic to uncommon. They are entry gear on a 1-100 curve, and shops must not sell rare+. Their fine icons stay. No id, field or protocol message changes.
- **Balance:** linear curves fitted to the existing gear, per weapon family and armour slot, enforced by `tests/unit/test_items.gd`:
  - bow + best arrow ≈ melee attack of the same level;
  - wands stay fixed-damage supplements to spells;
  - value ≈ `(40 + 28 L) × slot weight × rarity`;
  - expected loot per kill stays at 0.8 gold per XP or less for creatures and 1.25 or less for bosses, near the roster's old 0.3-1.0.
- **Art:** new templates in `tools/art/item_art.py`, 16x16, palette only:
  - plain families for the shop tier;
  - *fine* versions (gem, gold trim, glint) for rare and epic;
  - *legend* versions (bigger silhouette, several gems) for legendaries.
- **Sets (optional feature):** three 3-piece sets in the new `item_sets.json`: Dunestrider, Mirewoven Regalia and Rimeguard.
  - Each item's set comes from that file, so `items.json` gets no new field.
  - Bonuses use the existing buff stats, plus mana_regen. The server computes them only from the worn equipment it validated (`ItemSets.bonuses`, through `CombatService.stat_bonus`). Carried or refused pieces give nothing.
  - The item card shows the pieces worn and the tiers reached. The client keeps the worn equipment only to draw the card.

## D-045 — Charms finish the bestiary (branch `cloud/charms`)
Charm points (D-036) now buy charms. Full spec: docs/CHARMS.md.
- **Unlock and bind:** 13 original charms in `resources/data/charms.json`:
  - six elemental sigils;
  - Fleetfoot (dodge) and Mirror Ward (throws a hit back);
  - Last Breath (heal when low);
  - Wellspring and Bloodthread (mana and life leech);
  - Magpie (gold and loot) and Scholar (XP).

  A charm is unlocked with points, then bound to one creature whose bestiary entry is complete. A creature holds one charm. Unbinding costs `100 + 20 × level` gold and keeps the charm unlocked. Moving a charm always goes through a paid removal.
- **Server only:** `CharmService` validates `charm_unlock`, `charm_assign` and `charm_remove`, with typed readers, a 250 ms throttle and anticheat logging.
  - It rolls every proc inside the existing combat, XP and loot code paths.
  - A proc never chains into another proc.
  - Changes are saved at once.
- **Compatible:** the three new intents are additive. `S_BESTIARY` gains an optional `charms` field, and a new `fx` type `charm` is ignored by older clients. Saves without charms load unchanged.
- **Merge-friendly:**
  - New code lives in new files: `charm_defs.gd`, `charm_service.gd`, `charms_panel.gd`, `charm_fx.gd`, `charm_art.py`.
  - The shared hot files get a few lines each: one match case in `world_view.gd`, a tab row in `BestiaryWindow`, and hook lines in the combat, XP and loot services.
- **Art:** 16x16 bronze medallions from `tools/art/charm_art.py`, DawnBringer-32 only, lit from the top-left, with a recessed face for depth.
- **Feedback:** the charm's name floats in its element colour, its medallion flashes beside the creature, and sigils add element sparks. Nothing bobs or drifts.

## D-046 — Quests give the world a story and a reason to explore (branch `cloud/quests`)
Content built on the owner's lore (`docs/lore/`), with the story told in hints only: impossible ruins, creatures
nobody's grandmother knew, chronicles that disagree, an object of unknown origin. Nobody explains the cosmology.
Full list: docs/QUESTS.md. Connective details not in the lore yet: docs/lore/QUEST_NOTES.md (for the owner to review).
- **Content:** 21 new quests (4 before): the main chain *Loose Threads* (7 steps, Hollowmere → Greenwood → Mossy
  Cave → Frostfen Reach → Ashen Dungeon → Sunscar Wastes → the Hoarfrost Wyrm), 12 side quests covering every
  region, 2 daily tasks. 5 new NPCs (Chronicler Maelis, Captain Brannoc, Pell the Peddler, Ranger Tamsin, Old Hesk),
  3 new items, and the *Woven Stone* landmark (a new decor tile `&`) placed in three regions.
- **New objective types** (server-side, validated): `talk` (talk to an NPC in range, optional keyword) and
  `deliver` (hand an item to an NPC; the item is removed). `reach` may name a `pos` + `radius`, checked on each step.
- **Quest fields** (all optional, old data keeps working): `requires` (chain steps stay hidden until unlocked),
  `turn_in` (another NPC takes it back), `start_items` (handed over on accept, given again if lost),
  `repeat_hours` (daily cooldown on the wall clock, so it survives restarts), `kind` (main/side/daily),
  `accept_text` / `complete_text` (the NPC's lines).
- **Rewards once:** turn-in flips the state to `done` before anything else can be granted; a second turn-in, a forged
  accept of a locked step, or an accept during a cooldown is refused (the locked one is logged as anticheat).
- **Protocol:** no new messages. `quests` entries gain `kind` and `ready_in`; objectives aimed at an NPC carry `npc`;
  `npc` quest lists gain `kind` and `ready_in`. Clients that ignore them keep working. Saves gain `done_at` and `times`
  per finished quest; old saves load unchanged.
- **Client:** small edits only. The NPC marker logic moved into `WorldView._quest_marker` ("!" respects `requires`,
  "?" also marks the turn-in NPC and talk/deliver targets). The quest log prefixes Main:/Daily:.
- **Balance** (checked by `test_quests.gd`): XP within 1.5× of three levels from the quest's level (the original
  *Crown of Ash* sits at 1.2×), gold never above XP, level requirements rise along the chain.
- **Dev:** admin `/quest <id> [done|reset]` for testing and screenshots.

## D-047 — Onboarding: a server-checked guided start, first-time tips and a codex (branch `cloud/onboarding`)
Goal: a new player (phone or PC) understands the game in the first 10 minutes. Full spec: docs/ONBOARDING.md.
- **The server owns the tutorial.** `TutorialService` checks each of the 7 steps against the real character (moved 3 tiles, talked to Guide Wren, beat a straw dummy, holds and then wears the Recruit Cap, started a potion or spell cooldown, opened the bestiary). A client can only skip, restart or mark a tip as read; no message completes a step. Progress (`tutorial {step, skipped, tips}`) is saved with the character; saves from before this change load as finished with every tip read, so existing players never see it.
- **Real game, not a sandbox.** Every step uses the normal intents, windows and buttons. The fight happens in a practice yard outside the east gate with a new harmless, **stationary** (new monster flag), non-aggressive creature, the Straw Dummy, on the same XP/damage curve as the roster. A tutorial player without the cap always finds one on the dummy, so no step depends on luck.
- **Hints point at the real controls** of the layout in use (`HintAnchors`): mobile buttons, PC hotkey slots and menu-grid buttons, open windows, items in the backpack, creatures on the map, with a compass arrow when the target is off screen. A test builds the real HUD in both layouts and checks every anchor is on screen. Markers only change brightness (no floating, no bob).
- **Tips** (level-up, death, rune, party invite, low health) are shown once per character; the server stores which ones were read.
- **Help & Codex** window (UiKit style): controls per layout, spells, runes, elements, bestiary and charm points, tutorial replay. It never reveals more than the Bestiary does.
- **Character creation**: vocation cards with the real walking sprite, role, strengths and 2-3 signature spells; the name rules are shown live, unchanged and still validated by the server.
- **Small fixes found while playing it:** a map tap checks the exact tile before its neighbours (tapping remains next to a monster opens them), quick loot refreshes an open loot window. The unit runner starts on its first frame so tests can lay out real UI.
- **Protocol:** new `tutorial` intent and message only; nothing renamed or removed. HUD switching stays manual.
- **Proof:** `tools/onboarding_proof.py` plays a brand-new account through the whole tutorial on the real server and client, in the Mobile HUD and the PC HUD, plus the tips (`docs/art_screens/onboarding/`).

## D-048 — Audio: generated retro sounds, heard through the events the client already has (branch `cloud/audio`)
- **Original and generated.** Every sound is produced by our own scripts in `tools/audio/`:
  - `sfx_gen.py`: 72 sfxr-style effects;
  - `music_gen.py`: a small chiptune tracker for 6 loopable tracks, plus 6 ambient beds.

  Nothing is sampled, nothing comes from another game or a sound pack. Seeds come from the sound names, so reruns write the same PCM data.
- **Client only.** `AudioService` is a node owned by `GameClient`; the server never loads it and the protocol is unchanged. It listens to the existing `ClientState` signals (fx, entity updates, self/inv/npc changes, map enter). That is the same information `world_view.gd` and the HUD use, so they need no audio code.
  - Code outside the new files: 10 lines across `game_client.gd`, `ui_kit.gd`, `game_window.gd`, `windows.gd` and `game_hud.gd`.
- **Data-driven.** `resources/data/audio.json` holds:
  - ids, files, buses, gains and anti-spam gaps;
  - music and ambient beds per area; `map_areas` overrides a map's `area_type` for biomes (snow, desert), so the map format is unchanged;
  - footsteps per ground tile, hit sounds per weapon category, creature sizes per bestiary class.

  Missing ids or files are warned once and skipped.
- **Mobile budget.**
  - Voices: 8 positional voices and 4 flat voices, with voice stealing. Each id has a minimum gap (per entity for footsteps and hurts), and nothing is played beyond 22 tiles.
  - Sizes: SFX are short 22 kHz mono WAVs that Godot imports as QOA (~0.23 MB in an export). Music and beds are 22 kHz mono OGG (~1.25 MB).
- **Settings.** Buses Master / Music / SFX / Ambient / UI are created at runtime. Volumes and mute are saved in the UI prefs file (`[audio]`). Menu > Sound uses large −/+ buttons (touch friendly), in the UiKit style.
- **Music.** Crossfaded by area. The boss theme plays while a boss is on screen (plus 5 s). A water bed swells near water and the fountain. A heartbeat plays below 25 % health.
- Proof, tests and sizes: docs/AUDIO.md, `tests/unit/test_audio.gd`, `docs/audio/`.

## D-049 — Player wiki generated from the game data (branch `cloud/wiki`)
- **What:** a player wiki in Brazilian Portuguese, in `wiki/`, built by `tools/wiki/build_wiki.py` from the game's own files. Nobody edits the pages by hand, so the wiki never drifts from the game. In-game names stay exactly as in the game, and in-game texts (descriptions, NPC lines) are quoted in English as the game shows them.
- **Sections:** Início, História, Atualizações, Vocações, Magias e Runas, Criaturas, Chefes, Itens, Mapas, NPCs, Missões, Mecânicas, Screenshots. There is one page per creature, boss, item, spell/rune, vocation, map, NPC, quest and lore chapter, and every page cross-links to the others.
- **Data-driven:**
  - map overviews render the real tile art with the client's variant hash, wall faces, decor, roofs and NPCs;
  - creature pages have idle/walk GIFs from the sheets, a coloured elemental chart, fields, bestiary stages, loot with chances and mini maps of the spawns;
  - spell pages draw their SQM area from `areas.json` and have a damage calculator;
  - quest pages hold a spoiler-hidden solution built from spawns, drops and a portal route.
  - A few rules live only in code (bestiary stages, combo, rune range, field conditions). The generator reads those constants from the `.gd` files.
- **Story:** the História section renders the owner's `docs/lore/NN_*.md` and nothing else. With no chapters it shows an "Em breve" page. The wiki never invents lore.
- **Changelog:** built from this file. `tools/wiki/changelog_pt.json` holds one short player-facing line per entry (`null` = internal only). Dates, new lore chapters and the per-day commit log come from git.
- **No dependencies:** only the Python standard library. PNG, GIF and map rendering are in pure Python, and a full build takes about 5 s. The site works from disk and on GitHub Pages. The only remote resource is Google Fonts, and there are no trackers.
- **Godot:** the generator writes `wiki/.gdignore`, so Godot never imports the wiki images.
- **Publishing:** `.github/workflows/wiki.yml` tests, builds and deploys to GitHub Pages on pushes to `main`. It only runs once the owner enables Pages.
- **Tests:** `tools/wiki/test_build_wiki.py` builds into a temp dir and checks:
  - every monster, item, spell, map, NPC, quest and vocation has a page;
  - no internal link or anchor is broken;
  - the lore is the owner's text;
  - no remote scripts or styles are loaded other than Google Fonts;
  - rebuilding gives identical files.
- **Screenshots:** desktop and phone screenshots are in `docs/wiki_screens/` (`tools/wiki/screenshots.cjs`).

## D-050 — GM account for testing (Adm Leo)
- **Classic GM/God model:** admin accounts on a dev server get powers the server checks itself:
  - god (no damage; HP and mana never run out; free spells);
  - every vocation's spells and runes with no level limit;
  - optional no cooldowns;
  - ghost (monsters ignore you);
  - a speed multiplier.
- **GM commands:** `/goto`, `/a`, `/t`, `/c`, `/kill`, `/clean`, `/bc`, `/kick`, `/save`, `/pos`, `/full`.
- **GM panel:**
  - toggles for every power;
  - teleport to every map, spawn, boss, NPC and portal (built from the data);
  - item and creature creation;
  - a reference of every command.
- **Test copy:** in-game tests use a copy of Adm Leo on a throw-away test server, never the real
  save. See docs/GM.md.

## D-051 — GM accounts are locked by an authorized computer + a phone code
- **Unlock:**
  - A GM account's password gives no power.
  - Powers need a signature from an authorized computer (its RSA private key never leaves it
    and is encrypted with the owner's passphrase) plus a one-time TOTP code from the owner's
    phone.
  - A new computer needs the phone code or the 12 recovery words.
- **Where the secrets live:** only in the server's data folder (managed in the GM panel's owner tab).
- **Layer 1:**
  - reserved account and staff names;
  - lockouts per account and address;
  - an audit log of every GM action.
- **Test servers:** throw-away test servers opt out with `--gm-insecure-test`.
- See docs/SECURITY.md.

## D-052 — The owner manages GM in game; no setup program
- **Removed:** the setup program and its shortcut.
- **The owner account's secrets:** the phone secret and the 12 words are the owner account's
  alone.
- **The owner tab** (only the owner's unlocked session, fresh phone code):
  - time-limited GM for a character (1 h to 30 days);
  - revoke;
  - authorized computers;
  - replacing the phone key and the words.
- **Granted GMs:** never see or use the owner tab, and their powers end on their own.
- See docs/SECURITY.md.

## D-053 — Turn in place and a facing arrow
- **Turn in place:** Shift + a straight direction (WASD or the arrows) turns the character
  without moving, as in the classic client (`C_TURN`, server-validated). Waves and beams go
  where the character faces.
- **With a target:** the character still turns to the target first.
- **Facing arrow:** the own character shows a small gold chevron on the side it faces (beside
  the body, under the feet or above the name), because the sprites only have a left and a
  right side.

## D-054 — The game is called Strings
- **Why:** the world is one of the God of Strings' strings, not his throne. The "Throne of Strings"
  (Trono das Cordas) stays inside the story, as the god's throne.
- **Display names:** the Godot project, the window, the server name, the MOTD, the map editor,
  the authenticator issuer, the desktop shortcuts, the wiki and the docs now say "Strings".
- **Kept:** internal identifiers stay as they were, so nothing breaks:
  - the Android package id `com.throneofstrings.game`;
  - the GM unlock signature prefix;
  - the repository name.
- **Data:** the user data folder follows the project name, so it was copied from
  `app_userdata/Throne of Strings` to `app_userdata/Strings`. The old folder is kept as a backup.

## D-055 — Boss levers, boss rooms and the Bosstiary
- **Levers:** bosses are reached only through a lever with 5 plates. The player on plate 1 pulls,
  everyone on the plates enters together, the room is reset and the boss spawns.
- **Rules:** 20 h per-player cooldown, one group at a time, 30-minute rooms.
- **Frostfen bosses:** they moved from the open map into rooms of their own.
- **Bosstiary:** bosses met and killed, with a per-boss loot bonus (+5/10/20/30% at 1/3/10/25
  kills) and the cooldowns.
- See docs/BOSSES.md.

## D-056 — Weaver's Anvil: item tiers
- **What:** an exaltation-forge mechanic with Strings names. Items get tiers 1-10 by fusion,
  tiers move by transfer, and soul threads, thread knots and loom hearts pay for it.
- **Effects:** Rend (weapon), Sidestep (body), Quicken (helmet), Ascend (legs) and Amplify
  (boots).
- **Caps:** rarity sets the class and the maximum tier (common 1, uncommon 2, rare 3,
  epic/legendary 10).
- **Where:** an anvil in the Hollowmere smithy. Server-authoritative; the tier is a key of the
  item stack (`tier`), saved with it.
- See docs/FORGE.md.

## D-057 — Player market at the depot
- **What:** a classic market: sell and buy offers made at a depot, kept in escrow (items or
  gold), accepted in any amount, at the offer's price.
- **Rules:** 2% fee (20 to 1,000,000), never refunded; offers last 30 days.
- **Delivery:** items arrive in the depot, gold in the purse; offline characters get theirs at
  login.
- **Storage:** one server-wide document (`market/market.json`). Tiered items are their own
  listings.
- See docs/MARKET.md.

## D-058 — Hunters' Lodge: hunting tasks and hunter ranks
- **What:** a kill-task society with Strings names. Huntmaster Corra (Hollowmere, east garden)
  gives up to 3 tasks at once, each with a level range; reporting a task gives lodge points,
  experience and gold. Tasks can be repeated.
- **Ranks:** points give ranks (Trapper 10, Tracker 20, Beastbreaker 40, Trophy Warden 70,
  Master of the Hunt 100). The rank is the character's title.
- **Rank shop:** the Huntsman's Regalia set (5 pieces), each piece locked to a rank.
- **Perks:** data-driven. Future shortcuts (trail and lever travel, quick report, elite hunts)
  are listed as "coming soon", so they can be switched on in later updates.
- See docs/HUNTING.md.

## D-059 — Furious creatures
- **What:** Strings' version of fiendish creatures. Now and then a common creature on a map with
  players becomes furious, up to 2 per map, for 30 minutes.
- **Look:** a red name and a red flush.
- **Strength:** 2x health, 40% stronger hits, 2x experience.
- **Reward:** killing it gives 5-12 soul threads to everyone who hurt it, and its corpse holds
  thread knots (sometimes a loom heart).
- See docs/FORGE.md.

## D-060 — Money is coins in the backpack
- **What:** gold is no longer a number on the character. It is coins in the backpack: Gold Mark,
  Platinum Mark (100 gold) and Crystal Mark (100 platinum).
- **Slots:** stacks of up to 100 coins, each taking a slot. The icons show one coin, a small pile
  or a big pile.
- **Banker:** Banker Odile changes the coins.
- **Paying and receiving:** paying gives change; creatures drop Gold Marks; market money is
  delivered to the depot.
- **Old saves:** the old gold becomes coins at login.
- See docs/MONEY.md.

## D-061 — Bank account and using coins
- **Account:** the banker keeps a per-character balance. Deposit coins (amount or all), withdraw
  them as coins, and transfer to another character (online or offline).
- **Paying:** shops, the forge, the lodge, charms and the market pay with the coins carried first,
  then with the balance.
- **Receiving:** market sales go to the bank, and rewards that do not fit in the backpack go there
  too.
- **Using a coin:** 100 Gold or 100 Platinum change into 1 coin of the next value; a single
  Platinum or Crystal Mark breaks into 100 of the coin below.
- See docs/MONEY.md.

## D-062 — Hunters' Lodge perks are live
- **Trail shortcut** (Tracker): travel from the Huntmaster to the entrance of a hunting ground
  already reached, for 100 gold.
- **Lever shortcut** (Beastbreaker): travel to the lever of a boss already faced, for 300 gold.
- **Quick report** (Trophy Warden): report finished tasks from anywhere.
- **Elite hunts** (Master of the Hunt): elite tasks against furious creatures, apex beasts and
  the lair lords, rewarding loom hearts and thread knots.
- **Rules:** never during a fight; fees are paid with coins, then the bank.
- See docs/HUNTING.md.

## D-063 — Economy pass: soul-thread cap and mid-level shop prices
- **Source:** docs/ECONOMY.md (measured with tools/economy_sim.gd).
- **Soul-thread cap:** starts at 200 (was 100), with a maximum of 400 (was 225). Raising it costs
  `cap - 150` threads. From level 18 on, the old cap filled in 12-80 minutes of hunting; now it
  takes 25 minutes to 2.5 hours. A cap raised under the old rules counts from the new start.
- **Shop prices:** shop gear of levels 15-25 costs twice as much (13 items, e.g. Dunestrider
  Scimitar 2,150 to 4,300). It was 6-25 minutes of hunting, against 35-50 minutes for the level-8
  gear, so gold had little use in the mid levels.
- **Unchanged:** sell values (what NPCs pay) stay the same.

## D-064 — Daily chest
- **Rule:** one chest per server day, with a 7-day streak. Rewards are gold, soul threads,
  thread knots and, on day 7, a loom heart. A missed day starts again at day 1.
- **No experience**, so levelling is not sped up.
- See docs/DAILY.md.

## D-065 — Achievements
- **What:** 26 achievements with points, read from what the character already records (kills,
  level, bosses, lodge rank, forge tier, market sales, furious kills, daily streak, quests,
  charms, bank).
- **Saved** with their date. Points only, no experience.
- See docs/ACHIEVEMENTS.md.

## D-066 — Guilds
- **What:** found a guild (level 8, 5,000 gold), invite (online or offline characters), ranks
  (leader, vice, member), kick, pass the leadership, disband, message of the day, guild chat.
- **Display:** the guild name shows above the character's name.
- **Storage:** one server-wide document.
- See docs/GUILDS.md.

## D-067 — Weekly board, and less experience from lodge tasks
- **Why:** the owner asked for Tibia-like weekly tasks without speeding up levelling, because
  there is not enough content yet.
- **Weekly board:** 4 kill tasks and 2 delivery tasks every Monday, made for the character's
  level. Each task done gives lodge points, soul threads and coins, never experience. Finishing
  all of them opens a weekly chest (loom heart, thread knots, points).
- **Lodge tasks:** their experience bonus is now 25% of the experience of their own kills.
- See docs/HUNTING.md.

## D-068 — Frayed Ruins: content for levels 60-100
- **Why:** the strongest hunting creatures were around level 40-50 and the top gear (level
  75-100) only came from three bosses; there was nothing to hunt at high level.
- **Area:** the Frayed Ruins (dungeon, 64x44, mirrored top/bottom), the Weaver's old loom-halls
  where the world's threads come loose. Portal on the Sunscar Wastes' east edge.
- **Creatures (hard):** Spindle Hound (fast), Loomstalker (earth, Web Burst), Threadbound
  Sentinel (armoured, Maul Quake), Frayed Revenant (energy from range). XP/HP 0.57-0.64.
- **Boss:** the Unspooler (32 px, 5,200 HP, 4,000 XP), lever with 5 plates in the ruins' east
  court, room "The Unspooler's Loom", Bosstiary.
- **Items:** 5 creature products, rare/epic gear for levels 65-80 and four legendaries (levels
  95-100) that only the Unspooler drops. All on the balance curves of docs/ITEMS.md.
- **Lodge:** 4 new tasks (XP = 25% of the kills, D-067); the boss counts for the lair tasks.
- **Coins in corpses:** gold drops now come in the fewest coins (a boss's 650 gold is 6
  Platinum Marks and 50 Gold Marks, not 7 slots of Gold Marks).
- **Tests:** a test file that fails to parse now fails the run instead of being skipped.

## D-069 — English and Portuguese
- **Why:** the owner asked for the game in two languages, English and Portuguese.
- **How:** a Godot `Translation` (`shared/util/lang.gd`) answers every text the interface shows,
  so the code keeps its English text. The pt-BR catalog (`resources/i18n/pt_BR.json`) holds exact
  texts and format texts; finished server messages are matched against the formats, so the server
  and the network messages did not change.
- **Names:** items, creatures, spells, maps, NPCs, quests, ranks, tasks and charms keep their
  official English names in both languages (the same rule as the wiki).
- **Choice:** login screen and Menu > Language; the first run follows the system language.
- See docs/LANGUAGES.md.

## D-070 — Bigger map on PC, camera at the edges, bosses notice the group
- **PC map area:** the map's view grows down to fill the screen above a compact hotbar and chat
  (`GameClient.PC_BOTTOM_MIN`), at the same whole-number zoom: it shows more rows (up to ~31; the
  server already sends 56) instead of stretching pixels. The chat keeps whatever height is left.
- **Camera:** it stops at the map's edges (`WorldView.clamp_camera`), so the screen is never half
  black next to a border. A map smaller than the view (boss rooms) stays centred.
- **Lever bosses:** in their room they notice the group anywhere (`ServerMonster.aggro_override`
  = the room size), so the fight starts as soon as the group walks in, even from the far corner.

## D-071 — Outfits
- **Why:** the owner asked for Tibia's outfit system, with new outfits earned through quests.
- **Like Tibia:** looks any vocation can wear, base outfits for everyone, quest outfits with two
  addons each (each addon its own quest, mostly item deliveries), and colours to pick.
- **Different from Tibia:** two colour parts (primary, secondary) instead of four, because the
  sprites are 16 px; 12 colour choices drawn from the game's palette.
- **Content:** Huntsman (Hunters' Lodge), Ranger (Tamsin), Warden (Captain Brannoc), Thread
  Weaver (Hesk, after the main chain). Outfit quests give no experience (D-067 spirit).
- **Server-checked:** owned outfit, owned addons, known colour; saved with the character.
- See docs/OUTFITS.md.

## D-072 — Chapter I: The Awakening
- **Why:** the owner's brief for the first playable chapter of the story.
- **Reuse, not new systems:** the Great Portal is map decor with a client effect, the Herald an NPC
  with topics, the dialogue the NPC window (questions as replies), the quests the quest system
  (new kind `story`, talk objectives by topic), the arrival one flag on the character.
- **Where:** the well in Hollowmere became the Great Portal; the temple became the Herald's
  sanctuary; new characters wake in front of the Portal (deaths still wake in the temple).
- **Story rules:** the Corrupted Weaver is never named; no central mystery gets an answer.
- See docs/CHAPTER_1.md and docs/lore/.

## D-073 — The classic experience table
- **Why:** players levelled too fast on `50·(L−1)²` (a level-99 character had the experience of
  a level 32 on the classic table). The owner asked for Tibia's table.
- **Table:** `xp(L) = 50/3 · (L³ − 6L² + 17L − 12)` (level 8 = 4,200, 20 = 98,800, 50 = 1,847,300,
  100 = 15,694,800). `config_combat.json` `"xp_curve": "tibia"`; `"power"` keeps the old curve.
- **Moving characters:** experience is kept, the level becomes the one it reaches. Done once at
  server start for every saved character (`PlayerSessionService.migrate_saved_levels`) and again
  at login for any record whose `xp_table` differs. Vitals follow the new level at login.
- **Consequence:** content gated by level (items 60–100, the Frayed Ruins, high tasks, bosses) is
  now much further away. Monster experience and level requirements need a balance pass.

## D-074 — Backpacks, lodge-point slots, the loot list, What's new
- **Inventory and backpack are separate stores.** The inventory comes with the character
  (30 slots); lodge points add +5 per 10 points, up to +20. A backpack is an item (`type
  "container"`, `slots`) worn in the doll's backpack cell: its items live inside it
  (`p.bag = {id, items}`). Leather Backpack: 15 slots, Brom, 500 gold. Woven Pack: 30 slots,
  25 lodge points. A backpack comes off only when empty.
- New items fill the inventory, then the backpack (coins stay in the inventory: they pay).
  Counting and paying with items (quests, deliveries) look in both.
- **Lodge points:** the rank keeps every point earned; spending only lowers `points − spent`.
- **Loot list:** off / skip listed / only listed (up to 100 items), saved on the character. It
  applies to Take all and Quick loot; money is always taken; one stack taken by hand ignores it.
- **What's new:** `resources/data/whats_new.json`, shown once per new entry after entering the
  world (ui_prefs `[news] seen`); Menu > What's new.
- The Herald outfit is hidden (`"hidden": true`) until the beta pass; its quests are parked in
  docs/parked/.
- See docs/BACKPACKS.md.

## D-075 — Update 1: experience rebalance, no level cap, death penalty
- **No maximum level.** `max_level` is gone (config, ExperienceService, GameData). The table is
  computed for any level; the only ceiling is the 64-bit integer holding the experience
  (`GameData.TABLE_MAX_LEVEL` = 821,009, about 9.2 x 10^18 XP), where it saturates instead of
  wrapping. Saves are JSON: experience is exact up to 2^53 (about level 81,000).
- **Step formula:** XP from L to L+1 = `50 * (L^2 - 3L + 4)` (`GameData.xp_to_next`).
- **Monsters:** calibrated by `tools/xp_sim.py`: target hours per level at each monster's
  intended level x the modelled seconds per kill (all combat stats, rest and walking), kept within
  +-30% of the old value and within the creatures' design rules (0.25-0.65 XP per HP, at most
  0.8 gold of loot per XP). Written by `tools/xp_rebalance.py` (old values in
  docs/xp_update01_before.json).
- **Bosses:** half a level at the boss's intended level (Orc Chief 25, Matriarch 32, Wyrm 42,
  Unspooler 75). Stats, abilities and the 20 h cooldown unchanged.
- **Quests:** the same share of the three levels from the quest's level as before (the
  test_quests rule). **Hunting tasks:** 25% of the XP of their kills.
- **Death:** `min(5% of the total XP, 50% of the current level's XP)` (`death_xp_max_level_share`).
  Same as before below about level 30; above it a death costs at most half a level.
- Report: STRINGS_UPDATE_01_XP_REPORT.md. Simulation: `python tools/xp_sim.py --markdown`.

## D-076 — Update 1.1: boss experience by time and risk, party bonus threshold, test exit
- **Bosses:** XP = XP/h of a regular solo hunter at the boss's intended level x (10 min to get
  there + the fight of a solo warrior + P(death) x a death's cost in hunting time), where
  P(death) = the boss's worst round / a warrior's HP at that level (5%-50%). Orc Chief 6,400,
  Mire Matriarch 8,800, Hoarfrost Wyrm 12,500, Unspooler 29,400 (Update 1 had half a level:
  13,800 / 23,300 / 41,000 / 135,100, which gave a level-10 character 2 to 12 levels per kill).
  `tools/xp_analysis_11.py`.
- **Model fixes** (`tools/xp_sim.py`): skills now follow the game's training rules from the hours
  hunted (not guesses); the weapon is the best one against the creature (wand elements); the
  spell rotation keeps the better of two orders. Creature XP was recalibrated with it (still
  within +-30% of the values before Update 1 and the creatures' design rules).
- **Party:** `shared_xp_min_monster_xp` 20 -> 5. A member's share of a kill with the bonus is at
  most 0.65 of it (bonus / members), so a group never earns more per kill than a solo player;
  the threshold only kept new players' parties (wolves 14 XP, thornlings 16) out of the bonus.
  Training dummies (3 XP) stay below it.
- **Recommended boss levels (proposed, NOT enforced):** Orc Chief 20, Mire Matriarch 25,
  Hoarfrost Wyrm 35, Unspooler 60. No lever blocks anyone.
- **Tests:** tests/run_tests.gd calls after_each and unhooks the Lang translation before quitting
  (the 0xC0000005 at exit came from a script Translation left registered).

## D-077 — No typed spells: hotkeys only
- **Why:** the owner's decision: the game does not need casting by typing incantations in chat.
- **Removed:** `SpellService.try_words`, the chat hook that called it, `ChatService.say_spell` and
  the `spell` chat channel (no incantation is said or shown), `GameData.spell_by_words`, the
  `words` field of spells.json and SpellDefinition, the words shown in the spell book, codex,
  vocation cards, hotkey tooltips and the wiki, and the "Say a spell" controls lines.
- **Kept:** every spell, cast by id with `cast {spell, target}` from the hotkey bar and the spell
  book (`GameHud._cast_spell`); runes from their item hotkey (`use_rune`). Mana, cooldowns,
  range, line of sight, targets, areas and effects are unchanged.
- **Looks unchanged:** what the words decided visually (effect colour of spells without an
  element, lesser/greater/supreme) is now explicit: `fx_tint` and `fx_tier` in spells.json. All
  91 spells keep the same tier and tint (checked against the values before the change).
- **Tests:** `tests/unit/test_spell_hotkeys.gd` casts every spell of every vocation through the
  hotkey message (mana, cooldown, what a nearby player sees), runes through theirs, and checks
  that typed words are plain chat. Integration check 17 is now the hotkey cast (17-17d: cast,
  mana, cooldown, range, typed words are chat) and 48d checks another player's hotkey spell is
  synced.

## D-078 — Readability: text size setting, PC text floor, opaque windows
- **Why:** players found the text hard to read. On PC the interface runs at 1x on 1366x768 and
  1080p, so the "detail" size used by tooltips, descriptions and requirements landed at 10 px.
- **PC floor:** `UiKit.tsz`: PC text is at least 12 px (body 13); `text_boost` 3 -> 4.
- **Text size setting** (Menu > Interface > Text size: Normal / Large / Larger), saved in
  ui_prefs `[ui] text_size`, `--text-size=N` for tests. PC +2 px a step, mobile +1 design px a
  step (the mobile screen is scaled 2-3x). Changing it rebuilds the HUD (`GameClient.set_text_size`).
- **Windows grow with the text on PC** (`UiKit.layout_k`, capped to the screen); text in fixed
  HUD boxes (bar values, hotkey labels, stack counts, battle/party rows, the player frame) uses
  `UiKit.tsz_hud`: its designed size, +1 px a step on PC, unchanged on mobile.
- **Line spacing** for wrapped labels (theme `line_spacing`), **window fill 0.97** (was 0.92: the
  map showed through dialogue), quest descriptions in body size and full contrast, the selected
  item's details one fact per line (`InventoryWindow.describe_lines`), rarity names translated.
- Report: STRINGS_UI_READABILITY_REPORT.md. Test: tests/unit/test_readability.gd.

## D-079 — Button rows wrap; windows can be resized
- **Why:** a player's report: the action buttons of a selected item (To backpack, Train, Discard,
  Never loot this) were one row wider than the docked Backpack, so the whole side column
  stretched. Players also wanted to see a window's content without scrolling.
- **Button rows wrap** (`GameWindow.flow`, an HFlowContainer): item actions and the discard
  confirmation, NPC topics, tabs (quests, bestiary, achievements, store, forge, lodge, market),
  the loot-list modes and the party buttons fit the window's width, on as many lines as needed.
- **Resize corner** on every window (`GameWindow.ResizeGrip`): floating windows grow in both
  directions, windows docked in a PC side column grow in height (the column sets the width).
  Bounded by the screen and by a small minimum; the text rewraps when the drag ends. Saved per
  window in ui_prefs `[win_size]` (`<id>` or `<id>:docked`) and applied when it opens again.

## D-080 — Update 1.2.1: dialogue windows fit their content, windows stay on screen, bigger side panels
- **Dialogues** (`NpcWindow`, `GameWindow.auto_height` / `fit_to_content`): as tall as the
  conversation (no large empty area), never taller than the screen (then it scrolls), unless the
  player resized it. Three parts that never mix: the NPC's words; "Your answer" with the
  questions and "Ask about <subject>" lines; a rule, then the actions (Trade, Quests, Change
  money, Hunting tasks, Bye; "Back to the conversation" inside a tab).
- **Windows stay on screen** (`_clamp_to_screen`, after docking is known; `_chrome` measures the
  real title bar/footer height, which grows with the text size): a 1600x720 phone no longer
  shows windows past the bottom edge; centring never goes above the top.
- **Side panels on 1080p:** `text_boost` follows the usable screen height (4 below 860 px, 5 up
  to 999, 6 from 1000): 14 px floor and 15 px body on 1920x1080. Docked windows' scroll areas
  follow the column width (bigger text made them wider than the column).
- **Stats as label | value lines** (`GameWindow.stats`): the Hunt Analyzer; the backpack's gold,
  bank, armour and defence in a 2x2 grid.
- **Opaque windows** (fill alpha 1.0). Item names stay English by design (official names, see
  docs/LANGUAGES.md); rarity and type words are translated.
- Fixed: reading a window size that was never saved printed an engine error each time.
- Integration 17c is deterministic (a creature past Crushing Blow's reach is made when none is
  in view).

## D-081 — Dialogue windows appear at their size
- The NPC window measured its height two frames after opening, so it flashed at the default size
  and shrank. Auto-height windows stay invisible until the first fit (or 0.3 s), then appear
  at their final size, centred on it.

## D-082 — Account creation hardening
- **Why:** a player's report: an account "aaaaaaaaaaa" with the password "aaaaaaaaaa" could be
  made, and nothing limited how many accounts a script could create (each one costs a PBKDF2
  hash, a file and, on the website, a confirmation e-mail).
- **Names** (`AuthService.account_problem`): 3-20 letters/digits/_, at least one letter, not
  one character repeated.
- **Passwords** (`AuthService.password_problem`, sign-up and password reset): 8-64 characters,
  at least two kinds among letters, digits and symbols, not one character repeated, not a
  well-known password, not containing the account name. Existing accounts keep their passwords.
- **Limits, game and website counted together** (`signup_limited` / `signup_done`): 3 new
  accounts per address per hour (`web_signups_per_hour`), 20 from all addresses per 10 minutes
  (`signups_per_10min`), and in game one sign-up attempt per connection every 2 s
  (`register_interval_ms`). Refusals are logged.
- The public server already closes in-game sign-up (`require_email_confirmation`): accounts are
  made on the website, which also has a honeypot field and asks for an e-mail.
- **Open (proposed):** remove accounts whose e-mail was never confirmed and that have no
  characters after N days.

## D-083 — Update 1.4A: one direction for newcomers, story tracker, NPC windows, first layout
- **Why:** the first-30-minutes audit (STRINGS_UPDATE_1_3_NEW_PLAYER_AUDIT.md): Wren sent new
  players north to the Herald while the tutorial card sent them east to the practice yard;
  the active story quest was invisible; NPC windows stayed open over the map after walking
  away and jumped at each answer; the PC layout opened an empty Hunt Analyzer.
- **Tutorial order:** a new step "Meet the Herald" between Wren and the yard (8 steps). It is
  done when The Awakening (`onboarding.json` `story_quest`) is handed in; talking to the
  Herald also completes "Meet Guide Wren". Steps carry a `goal` spot (the yard or {map, x, y})
  for the compass. Saves at a later step are unaffected; a save at "herald" whose quest is
  already done passes it at once. No NPC line, quest, reward or XP changed.
- **Story tracker** (`MissionTracking.follow_story`): decided once per character on its first
  quest log: follow the story if its first story quest is not handed in and it never saved
  tracking choices. Each active story quest is then tracked and the tracker shown; untracking
  a quest stops it. Saved choices are never overwritten.
- **NPC windows:** close once the player has moved and the NPC is beyond its `talk_range` (or
  out of sight); an NPC wandering while the player stands still keeps it. Dialogue windows
  are centred once, then keep their top; the speech keeps the height of the longest line of
  the conversation, so answers never move up under the pointer.
- **Newcomer layout (PC):** no Hunt Analyzer until the first story quest is handed in; the map
  takes the biggest size that leaves a window column, only if the client never chose one
  (saved like Ctrl + wheel). Others: analyzer as before (decided on the first quest log, 3 s
  fallback). Phone: the tracker ends above the joystick.

## D-084 — Update 2.0: Orc Fortress, lures and boxes, dungeon puzzles, Orc Chief lever moved
- **What:** a public dungeon (map `orc_fortress`) that is a hunt (solo yard loops, a main loop
  that runs both ways, a denser team route), an adventure (signs, progressive NPC hints, the
  War Altar, the War Chant totems, the Chief's Seal) and the Orc Chief's new lever room, with a
  shortcut earned by a real victory. Model for the next dungeons: docs/DUNGEONS.md.
- **Lures:** pursuit profile (`chase`: lose_distance, give_up_ms, max_chase, catch_up) per map,
  spawn or creature; `monster_block` areas and teleport tiles closed to monsters. Monsters
  without a profile chase exactly as before (other maps unchanged).
- **Boxes:** the existing slot reservation holds (tests with 3, 5 and 8, walls, a moving tank,
  two groups); ranged creatures keep their distance (`keep_distance`). New abilities `bolt`
  and `heal`.
- **State:** lasting per-character flags (`ServerPlayer.flags`, saved); shared only with party
  members who were there. Quest objective type `flag`. Loot entries with `quest` drop only
  while that quest is active.
- **Boss:** the Orc Chief's lever moved from the Ashen Dungeon (58,38) to the fortress lever room;
  the Ashen Dungeon keeps an "abandoned war camp" sign there. `victory_flag` for participants
  (damage, healing or support in the room, alive at the end); earlier Bosstiary kills
  recognised once at login. Cooldown, room time, rewards, XP and the Bosstiary unchanged.
- **Balance (model, tools/fortress_sim.py):** XP/h about 1.1-1.2x the level-25 target on the
  solo yard loop and 1.2-1.6x on the lure routes (risk and coordination premium), against
  0.8-0.9x for the best single-monster hunt outside; to be confirmed with in-game metrics and
  tuned through spawn counts and respawn_seconds only.

## D-085 — Bosses without a dungeon wait for it
- **What:** the Hoarfrost Wyrm, the Mire Matriarch and the Unspooler lose their levers until each
  gets its own dungeon (the Orc Fortress standard, docs/DUNGEONS.md). bosses.json marks them
  `closed`: no lever object on the map, no plates, no safe zone, not in the GM lever list.
- **Quests paused** (`"paused": true`): loose_threads_7 (main chain, kill the Hoarfrost Wyrm),
  mire_mother, addon_thread_weaver_1 (Loom Heart). Not offered and no "!" marker; a character
  that already has one active keeps its progress. They come back with their bosses' dungeons.
- **Kept:** the boss monsters, their lairs, the Bosstiary entries, kills and cooldowns.

## D-086 — One wiki: the game site's own
- **Why:** the wiki existed twice (the game site's /wiki/ and a Netlify copy); the Netlify one was
  what link previews and search engines pointed to (canonical and Open Graph links), and the two
  could drift apart.
- **What:** the official wiki is https://stringsmmo.duckdns.org/wiki/, served by Caddy on the
  game's VM from the repository's `wiki/` folder; it goes out with every server update at no
  extra cost. `tools/wiki/site.json` `site_url` points there. The wiki now always copies its
  gallery pictures (about 4 MB), so it no longer depends on `docs/` (the gallery was broken on the
  site). The Netlify site only redirects (301) every path to the same page of the official wiki;
  the GitHub Pages workflow runs by hand only.

## D-087 — Orc Chief: phases and marked skills (Update 2.1)
- **Why:** the chief was a damage sponge with one stomp (about 7 damage per second against about
  57 healing per second; a solo level-20 kill in about 35 s). The dungeon deserved a real fight
  that rewards positioning without punishing a vocation.
- **What:** BossMechanics (server, data in `bosses.json` `mechanics`): three phases (70% and 35%),
  four marked skills (Executioner's Strike, Brutal Charge, Earth Rupture, Dominating Roar) and
  two reinforcement calls. The server fixes the tiles and the direction when the mark appears and
  hits only those tiles; the client paints exactly them (docs/BOSSES.md). Players' automatic
  walking avoids marked tiles. HP 1400 -> 4200, +60% per extra player; one extra reinforcement per
  two extra players; no level scaling or requirement. War Stomp removed.
- **Kept:** the lever, 5 plates, 20-hour cooldown, 30-minute room, loot, XP, the Bosstiary and the
  victory flag. Reinforcements give nothing and leave with the boss.
- **Balance (bot that dodges, tests/unit/test_orc_chief_mechanics.gd):** at level 20 a warrior wins
  solo in about 3 minutes, a cleric in about 2, an archer in about 4 with many potions; a mage
  needs level 25 or a partner. Groups of 2, 3 and 5 win in about 2-2.5 minutes. Standing in the
  marks costs about 1400 extra damage over a solo fight.
- **GM:** `/bossskill <skill>`, `/bosshp <pct>`.

## D-088 — Orc Chief validation and polish (Update 2.1.1)
- **Validated:** whole fights started at the lever with reference characters (tools/xp_sim.py gear
  and skills) at levels 20, 25 and 35, solo and in groups of 2, 3 and 5, with a bot that reacts
  450 ms or 700 ms after a mark appears (and misses one mark in four); everything wins; a level 80
  wins alone in about 25 s. The 2.1 matrix gave the mage magic level 24 (the reference is 50), a
  fire wand (the chief resists fire 20%), no Mana Ward or healing spells, and respawned the dead
  inside the arena: its "mage cannot win at 20" was the model, not the game.
- **Fixed:** the charge's slow erased an active haste (now its own "slow" buff, with its own
  icon); two phases crossed by one blow lost the second reinforcement call; a marked skill could
  box in a player surrounded by reinforcements (now it waits); the charge could run into empty
  floor towards a player off its lines (now only on-line victims); two regular orcs respawned in
  the arena mid-fight among the reinforcements (spawns removed from the lair); the phase notice
  was English-only; /bossskill said "uses" when the skill could not start.
- **Unchanged:** numbers in bosses.json (no human data yet that shows an imbalance).

## D-089 — The Corrupted Swamp and the Mire Matriarch's Sanctum (Update 3.0)
- **Why:** the Mire Matriarch was a plain boss roaming a corner of Frostfen with one untelegraphed
  blast and no world around it. Boss updates now expand the world: a region of public hunts, a
  quest chain, a dungeon with puzzles and a fight that is read, not tanked.
- **World:** seven maps south of Frostfen Reach (tools/maps/swamp_maps.py): Mirefen Verge (the
  wardens' camp, 18-26), Rootwood Hollow (24-32), Peat Grottos and Peat Depths (28-38), Sunken
  Galleries and Drowned Crypts (36-48), Blighted Ruins (45-60). Levels are guidance only: no
  hunt is locked by level or quest. Every hunt has a solo loop and a main loop both ways; team
  rooms take boxes of eight.
- **Creatures:** eleven (spawnling, fen spitter, sporecap, rootbound shambler, peat crawler,
  mirelight wisp, venomtongue toad, brood keeper, drowned sentry, drowned chanter, blightroot
  colossus) with their own art, corpses and loot. New monster abilities: `snare` (Root Grasp: a
  slow that keeps a stronger one and a haste), `summon` (Brood Call: capped, no XP / loot /
  corpse, released when the keeper dies or goes home), poison on bolts, areas and bites. Player
  poison is a condition: classic decreasing ticks, never stacked (a weaker one is ignored, a
  stronger one replaces what is left), cleared on death, shown on the HUD, a GM in god mode is
  immune. XP / h and loot were modelled with tools/swamp_sim.py (routes at 1.0-1.65x the target
  XP / h for their level; Verge and Galleries are XP hunts, Grottos and Crypts profit hunts).
- **Quests:** Old Hesk -> Fenwarden Orla: Whispers in the Fen, Signs of the Corruption, The
  Drowned Abbey (Aldren's journal, a quest-only drop), The Warden's Seal (opens the Sanctum
  Gate for good), The Heart of the Mire (three dungeon flags). Orla's topics are progressive
  hints (nudge, clue, answer). The Matriarch's old quest (mire_mother) is open again after The
  Warden's Seal; characters who had it keep their progress.
- **Sanctum** (tools/maps/sanctum_map.py, docs/DUNGEONS.md): new object types `gather`, `brew`,
  `valve`, `gauge`; mechanisms may carry `requires` (a dead step explains itself and does not
  reset); an altar's `need_text` hides what it wants. Three puzzles, all per character and
  shared only with party members close by: purification (match each sick spring with the
  remedy brewed from what grows there), sluices (Moon open, Sun shut, Root last; the gauge
  shows how close you are; a wrong state costs nothing), the Heart (an offering, then three
  veins in the mural's order, each awake only once its task is done). Valve states are saved
  as one numeric flag per valve (`<group>.valve.<key>`): flags only hold numbers.
- **Boss access:** the Matriarch's lever moved into the Sanctum (behind the Heart Gate): 5 plates,
  20-hour cooldown, 30-minute room, safe lever room. Nothing was left in Frostfen. Victory
  (taking part) earns `matriarch_sanctum.shortcut`: the side door and the Pearl Pool go
  straight to the lever room; never past the lever or its cooldown. The migration of earlier
  victories now marks each victory flag on its own (`migrated.<flag>`), so characters already
  migrated for the Orc Chief (`migrated.d084`) still get the Matriarch's shortcut from a real
  Bosstiary kill, once.
- **The fight** (docs/BOSSES.md): BossMechanics gained `splash` (a "+" round each of the two
  farthest players: one diagonal step always leaves it), `ring` (step in or out), on-hit poison
  and roots, and contaminated ground: pools that stay a while, hurt and poison on a beat, are
  shown, capped (40 tiles), never at the way in, never the safe step of a later mark, and dry
  up when the fight resets or she dies. Three phases (65% and 30%) with her brood. HP 1800 ->
  7200 (+60% per extra player), no level scaling; the plain Bog Belch is gone (every special is
  marked first).
- **Balance (bots, tests/unit/test_mire_matriarch.gd):** four level-48 characters who read the
  ground win in about 2.2 minutes; a level 60 alone wins too, but standing in marks and pools
  roughly doubles the potions. These bots dodge perfectly: human data may ask for more.

## D-090 — Art Pass 3.1: the same style, finished with more care
- **Why:** the graphic audit (2026-10-14, C:\Projetos\STRINGS_GRAPHIC_STYLE_AUDIT.md) found a
  technical scaling defect and places where the art lagged behind its own rules: fractional map
  zoom, a bright brick "chequerboard" in the Orc Fortress, wall tops that repeated the floor, a
  weak fortress entrance, flat puzzle objects, five orcs sharing one body, regions telling apart
  only by colour, grey creatures on grey floors, uniform light.
- **Rendering:** the PC map zoom is a whole number (1x, 2x, 3x); a bigger whole zoom than the
  automatic one shows fewer tiles (at least 30 x 15) instead of stretching; fractional prefs
  round. 1366x768 can choose 2x (about 33 x 18 tiles). Poisoned pools draw corner brackets above
  the creatures so the Matriarch's body never hides them (visual only).
- **Orc Fortress:** one floor per sector (tools/art/fort_ground_art.py: trodden earth yard,
  barracks boards, ashlar gallery, dark ritual stone) and irregular wall tops darker than every
  floor; a gatehouse with a cliff, a back wall over an inner bailey, towers, a palisade
  forecourt and a trail that faces the gate; puzzle objects with volume and drawn `_lit` states;
  occupation props in compositions at the room edges; the Orc Chief arena with its decor on the
  walls (playable floor unchanged).
- **Swamp and Sanctum:** the Rootwood's own dark forest floor, irregular drowned flagstones and
  abbey wall tops, peat clods instead of brick tops, calmer blight, the Sanctum's pearl light as
  an accent; the Matriarch's bog edge (blocking tiles only) shows clutches, fungus, bones and a
  warden's lamp.
- **Creatures:** orc ranks by silhouette (horned common orc, hooded archer with a tall bow,
  visored guard behind a tower shield, feather-crowned robed shaman, broad bald brute); Ashen
  Ghoul, Drowned Chanter and Venomtongue Toad one value step off their floor (measured).
- **Light:** braziers, campfires, cauldrons and lamps cast banded light coloured by what burns
  and shed embers within the existing particle budget.
- **Kept:** DB32, 16 px, the 1 px outline, top-left light, chibi proportions, collisions,
  spawns, routes, puzzles and boss mechanics. 127 lone cliff tiles in Bramble Hills became
  boulders (same collision).
- **Checked:** BFS on every changed map, fortress / boss / swamp / depth / map-editor tests,
  real before/after captures at 1366x768 and 1920x1080, a before/after performance route (60 fps
  held, draw calls within 10%). Not checked on a phone (no device here).
- **Rules:** docs/ART_STANDARD.md "Art Pass 3.1 rules" and docs/TILE_KIT.md.

## D-091 — Outfits are complete looks; addons are being retired (Update 3.1.5)
- **Why:** the owner's decision after the outfit review (2026-10-15): addon pieces of 1-7 pixels
  barely showed at 16 px, some combinations cluttered the sprite, and a player who earns an
  outfit should get its final look at once.
- **Rule:** every outfit is one complete design (headgear, clothes, cloak, shoulders,
  accessories and ornaments drawn in) with its own silhouette, front / side / back views and the
  eight poses; no addon versions, no sprite layers or modular parts; no recolours sold as new
  outfits. DB32 only. Dye stays independent but never touches a material outside its channels
  (wood, metal, skin...). Nothing reaches production without the owner's visual approval
  (docs/OUTFIT_STUDIO.md).
- **Now (proposal stage):** definitive designs of the five outfits with addons in
  `tools/art/outfit_proposals.py` -> `design/outfit_proposals/`, isolated from the game; a
  migration plan in docs/OUTFIT_ADDON_RETIREMENT.md that deletes nothing a player earned. The
  production outfits and the addon system are unchanged until the owner approves the designs
  and authorises the migration. Replaces the addon part of D-071.
- **Cosmetic effects are not addons (2026-10-15):** the "no layers" rule is about the outfit's
  own sprites (no pieces, no modular clothing, no layered armour). An independent cosmetic
  effect (an aura, wings of light, a spirit that manifests) drawn in a separate VFX layer is
  allowed: it never modifies the body, the equipment, the base animation or the collision, and
  never covers dangers. Proposals only, in docs/COSMETIC_FX.md (lab and package
  `design/cosmetic_fx/`); nothing is integrated until the owner approves.

## D-092 — Cosmetic selection: one independent visual effect, two behaviours
- **Why:** the owner wants players to wear auras, wings and spirit manifestations on top of
  complete outfits (D-091), without visual clutter in hunts and fights (2026-10-15).
- **Rule:** a cosmetic is an independent visual effect, chosen in Menu > Outfit > Cosmetics; it
  is never an addon.
  - **Identity and data:** one per character; unique id; its own save fields (`cosmetics`,
    `cosmetic`) and net field (`cfx`). The addon fields are never read or written.
  - **Server:** checks every choice (well-formed id, approved, owned) and never trusts the id
    the client sends.
  - **No gameplay effect:** no stats, no collision, no picking, no change to the hitbox.
  - **Category and behaviour are separate.**
    - `continuous`: always on, combat included.
    - `periodic_out_of_combat`: one manifestation every 10 s, only out of combat (the real
      battle lock, net `bt`). Combat cuts it at once, nothing queues, and leaving combat
      restarts the count.
  - **Limits:** at most 3 manifestations play on screen at once.
  - **Drawing:** depth-sorted just behind its owner, fading over dangers, creatures and loot.
- **Production:** only entries with `approved: true` in `resources/data/cosmetics.json`. None
  are approved yet, so the section shows None and an empty state.
- **Prototypes:** the design prototypes exist only in the isolated lab mode (`--cosmetics-lab`
  on a test server, source checkout only).
- **Docs:** docs/STRINGS_COSMETIC_SELECTION_SYSTEM.md.

## D-093 — Tibia-reference lots L1-L7: map, chat, action bar, backpack, trade, analyser
- **Why:** the reference audit (docs/tibia_reference, 2026-10-16) found these as the highest-value
  gaps; the owner approved implementing them ("pode implementar"). L8 (configurable layout) waits
  for the owner's choice of interface direction (A, B or C).
- **What:**
  - **L1+L2:** minimap fog of unexplored areas and marks (`client/scripts/ui/map_memory.gd`,
    client-only, per character and map; Hollowmere starts revealed; the fog can be switched off in
    Menu > Interface), wheel zoom; a World map window (N, Menu, double-click on the minimap).
  - **L3:** private messages ("@Name message", server-decided, 20 a minute) and an ignore list
    kept with the account (it mutes private and local chat and never tells the sender). The UI
    lives in the player menu, the Friends window and the chat hint.
  - **L4:**
    - three action-bar presets per character (Ctrl+J, the "1/3" next to the bar, or the hotkey
      window); preset 1 is the existing bar;
    - group cooldown bars (attack, healing, support) beside the bar on PC.
  - **L5:**
    - backpack search and Loot / Supplies / Gear filters;
    - Split a stack (and Shift-drop moves one): `C_INV_MOVE` takes an optional count;
    - a 1-100 quantity box at NPC shops.
  - **L6:** safe trade (`server/scripts/social/trade_service.gd`). Invite, both offer, both
    accept. Changing an offer clears both accepts. Every offer is checked again and both
    backpacks are simulated on copies before the swap, and both characters are saved. The trade
    ends on distance over 3 tiles, logout or cancel.
  - **L7:** Hunt Analyzer damage and healing per minute with the best minute, valuable drops
    (300+ gold each) and an NPC / market price switch.
- **Tests:**
  - unit: test_private_messages, test_inventory_split, test_trade and test_hunt_analyzer_l7;
    full suite 623 / 0;
  - integration: 70 / 0;
  - real-client E2E: proto_e2e (mm, mm2, wm, pre, pm) and lots_e2e (inv, trade_a+b, an), all
    passing.

## D-094 — Beta battle pass, pets, bestiary miniatures and game metrics
- **Why:** the owner asked for game metrics, a cosmetic pet, bestiary miniatures and a battle
  pass with beta-test cosmetics (2026-10-18). Owner choices:
  - only battle-pass items are tradeable;
  - one free track for everyone;
  - a private metrics dashboard;
  - (2026-10-21) the pass is missions, not XP: complete the two current dungeons and win 30 boss
    fights (15 Orc Chief + 15 Mire Matriarch) by the end of the beta (~2 months); the rewards are
    one of the six pets and a choice between angel and demon wings.
- **What:**
  - **Battle pass** (`server/scripts/pass/battle_pass_service.gd`, `resources/data/battle_pass.json`):
    - season "beta1", ends 2026-12-21 (UTC), four missions:
      - complete the Orc Fortress and the Matriarch's Sanctum (their victory flags, any time);
      - defeat the Orc Chief 15 times and the Mire Matriarch 15 times during the season.
    - **Fair victories:** a boss win counts for a valid victor (BossService.victors) who did at
      least 5% of the damage, or healed at least 5% of the boss's health in that fight.
      BossService now sums the healing done in the room (`_heals`).
    - **Rewards** (`C_PASS_CLAIM {reward, choice}`): the dungeons give a pet of your choice (one
      of six); the 30 victories give angel or demon wings. The choice is final.
    - A new season id starts it over.
    - **Why 30:** with the 20-hour boss cooldown, 60 days allow about 72 wins per boss. 30 is about
      20% of that: about two wins a week on each boss from the start, still possible for someone
      who starts a month late.
  - **Pets** (`server/scripts/outfits/pet_service.gd`, `shared/util/pet_catalog.gd`): a slot of
    their own beside the cosmetic effect (save `pets`/`pet`, net field "pet").
    - Purely visual: the pet trails behind its owner (`client/scripts/world/pet_follower.gd`).
    - Six battle-pass pets (`resources/data/pets.json`, art by `tools/art/pet_art.py`, Strings
      creatures repainted).
  - **Tradeable only from the pass:** the pass gives *token* items: `pet_token` (a pet) and
    `cosmetic_token` (wings). Tokens can be sold on the market and traded. Using one (Unlock pet /
    Unlock cosmetic) consumes it and binds the reward to the character. Pets, wings, miniatures
    and every other cosmetic are never traded themselves.
  - **Wings** (`assets/cosmetics/pass_wings_angel|demon*`, `resources/data/cosmetics.json`):
    - Angel = the Herald's silhouette proposal p2;
    - Demon = a new membrane wing on the same skeleton, projection and timing
      (`asas_demoniacas` in `tools/art/cosmetic_fx_v2.py`);
    - `tools/art/pass_wings_art.py` copies both to production and draws their tokens.
  - **Bestiary miniatures:** completing a creature's bestiary unlocks `mini_<monster>` (its own
    sheet, smaller), always bound. Older saves get the ones they have earned at login.
  - **Windows:** Battle Pass and Pets, reached from the PC grid ("Pass", "Pets") and the Menu.
  - **Metrics:**
    - new events: `boss_kill`, `quest_done`, `hunt_task`, `daily`, `pass_mission`, `pass_claim`,
      `pet_unlock`, `cosmetic_unlock`, `market_sale` (with `pet_token`) and `trade` (with
      `pet_tokens`);
    - a death is now recorded on the map where it happened (it was recorded after the respawn,
      so always in town);
    - `tools/metrics_dashboard.py` turns the events into anonymous total tables for the private
      dashboard artifact (`tools/collect_metrics.ps1` runs it).
  - **GM (test servers):** `/passboss <boss> <n>`, `/passdone`; `/bestiary <monster>` also
    grants the miniature.
- **Tests:**
  - unit: test_pets_pass (11 tests);
  - real-client E2E: pets_pass_e2e phase pp, 23 / 0:
    - the pass window, picking and claiming;
    - both tokens unlocked from the backpack;
    - the demon wings in each facing and the angel wings, with the pet following.

## D-095 — Moderation: ban, mute, name filter
- **Why:** the launch review (`docs/launch/2026-10-22_launch_review.md`, blocker 2) found the
  GMs had only `/kick` and no name filter. Private messages, trade and the market are now live,
  which is not enough to get through a launch day.
- **What** (`server/scripts/admin/moderation_service.gd`):
  - **GM commands:**
    - `/ban <player> <hours|perm> [reason]` and `/unban <player>`;
    - `/mute <player> <minutes|perm> [reason]` and `/unmute <player>`.
    - The name runs up to the first number or "perm", so names with spaces work.
    - The player can be online or offline. GM accounts and the GM's own account are not
      moderated from here.
    - Every command is in the GM audit log and the server log.
  - **Stored in the account file:** `ban` / `mute` = {until (0 = permanent), reason, by, at},
    so both hold across logins and restarts.
    - A banned account is refused at login, with the end date and the reason. If it is
      online, it is sent off at once.
    - A muted account cannot speak in local, party or guild chat, nor send private messages.
  - **Character names:** names are checked against `resources/data/name_blocklist.json`
    (pt-BR and English).
    - A word of 6 or more letters counts anywhere in the name.
    - A shorter word counts only where a part of the name starts with it, so "Computador" and
      "Deputado" pass.
- **Not in this entry:** transport encryption (DTLS) and renaming a character. Both need the
  owner's decision: DTLS needs a certificate on the server and a deploy.
- **Tests:**
  - unit: test_moderation (7);
  - real client: a banned account sees the refusal on the login screen.

## D-096 — Encrypted login (DTLS) and sign-up in the game with an e-mail
- **Why:** the launch review (`docs/launch/2026-10-22_launch_review.md`) found the password
  crossing the network in plain text (ENet over UDP, no encryption). The owner chose DTLS and
  in-game sign-up with an e-mail (2026-10-22).
- **Transport** (`shared/security/net_security.gd`, `server/scripts/network/server_net.gd`):
  - The server listens on two UDP ports: the game port (7878) as before, and the same game over
    **DTLS on the next port (7879)**.
  - Session ids are now the server's own numbers, mapped to (link, ENet peer). Every session
    knows whether it is encrypted (`Session.secure`).
  - **Key:** the server makes an RSA 2048 key and a self-signed certificate (CN
    `strings-server`, 20 years) in `<data dir>/security/dtls.key|crt` on its first start. The
    key never leaves the machine (owner-only file mode on Linux).
  - **Pinning:** the client trusts exactly one certificate per server:
    - the public server's ships in the client, as `resources/security/public_server.crt`
      (public);
    - a server on the same computer leaves its certificate in
      `user://dtls_trust/<secure port>.crt`, for local play and test servers.
    - A server with another key never completes the handshake.
    - An unknown server (no pinned certificate) is reached on the plain port, as before.
  - **`require_secure_login`** (`--require-secure-login`): sign-up and login only over DTLS.
    The plain port then answers `update` (download the new version) to older clients; the
    game protocol is otherwise unchanged.
  - **Release guard:** `tools/build_release.ps1` refuses to build without
    `public_server.crt` (`-AllowPlainLogin` to override). `export_presets.cfg` exports
    `resources/security/*.crt`.
- **Sign-up in the game** (`auth_service.handle_register`, `screens.gd` LoginScreen):
  - "Register" opens the confirm-password and e-mail fields.
  - On a server that needs a confirmed e-mail, the game now takes the sign-up: the same rules
    and limits as the website (D-082), and the website's confirmation link
    (`WebApi.send_confirmation` through `GameServer.email_confirm`).
  - The client shows "Conta criada! Enviamos um link de confirmação para m***a@…", keeps no
    password and goes back to signing in.
  - Without the website API (no mailer), it still answers `register_on_site`.
- **Tests:**
  - unit: test_secure_login (5, real ENet + DTLS in-process), test_scripts_parse;
  - real client: `tests/e2e/signup_e2e.gd` (sign-up, mismatch, created, waiting for the link,
    all over DTLS on a server with `--require-secure-login`), and a play session over DTLS.
- **Deploy:** owner's command only. Steps in `docs/WEBSITE.md`, "Encrypted login".

## D-097 — Quests for levels 12 to 19, and the story goes on past the Wyrm's pause
- **Why:** the launch review (suggestion 6) found no new quest between The Stone in the Sand
  (level 11) and the Orc Fortress (20). The main story stopped at the paused Wyrm step (D-085).
- **What** (`resources/data/quests.json`, givers in `npcs.json`):
  - **The Watcher on the Ice** (main, level 14, Old Hesk): look at the last Woven Stone without
    waking the Wyrm, and clear 8 rimewisps. Its end points at Captain Brannoc and the orcs who
    left the Ashen Dungeon, so the story leads on to Smoke Over the Brambles (20).
    The paused Wyrm step now follows it, and the chain stays one line (8 steps).
  - **The Hollow Ones** (12, Chronicler Maelis): 6 hollow wraiths and 4 grave dust.
  - **Scales for the Forge** (13, Hilda): 5 ember scales from the scorchbacks, to line her new
    hearth.
  - **Frost and Stone** (16, Huntmaster Corra): 6 glacier brutes and 6 frost essence.
  - **The Caravan Road** (18, Ranger Tamsin): 6 scorchbacks and 10 sandcoils.
  - **Whispers in the Fen** opens at 18, where the Mirefen Verge starts (D-089); it was 22.
- **Rewards:** about 70% of a level for a side quest and about a level and a half for the story
  step, at the quest's level, plus potions.
- **Tests:**
  - unit: test_quest_gap (every level of 12-19 has a quest; the story's next step; givers
    and targets exist);
  - real client: `tests/e2e/quest_gap_e2e.gd`.

## D-098 — Client error reports
- **Why:** the launch review (suggestion 10) found no way to know about errors on players'
  machines.
- **What:**
  - **Client:** `ErrorReporter` (`client/scripts/debug/error_reporter.gd`, a Godot `Logger`)
    keeps engine and script errors (not warnings), each distinct one once a session, at most
    20. The client sends them after the server's hello: message, script place, client build,
    operating system. Nothing else leaves the machine.
  - **Server:** `ClientErrorService` (`server/scripts/core/client_error_service.gd`) takes
    reports only from a greeted connection, at most 20 a connection, cut to 300 / 160
    characters. They go to `<data dir>/client_errors.jsonl` (one line each, with the account;
    kept under 2 MB, plus one `.old` file) and are counted since start.
  - **GM command:** `/errors` lists the most frequent client errors since the server started.
- **Tests:**
  - unit: test_client_errors (5; on a scratch data folder);
  - real client: `tests/e2e/client_errors_e2e.gd` (an error on the client is listed by
    `/errors`).

## D-099 — Password hashing off the game loop; 200 000 rounds
- **Why:** the launch review (quick win 7) and `docs/SECURITY.md` ask for about 200 000 PBKDF2
  rounds; the server used 20 000. Hashing runs in GDScript and takes about 0.6 s at 200 000.
  On the main thread, every login or sign-up would have frozen the world for everyone.
- **What:**
  - **`HashJobs`** (`server/scripts/auth/hash_jobs.gd`): password work runs on the
    `WorkerThreadPool`. The caller's next step runs on the main thread when the work is done
    (polled every tick). Below 50 000 rounds (tests, tools) it runs at once, by the same path.
  - **Game:** login and sign-up use it. The rest of each step runs when the answer is ready:
    - one check at a time per connection;
    - a player who left meanwhile is simply forgotten;
    - an unknown account costs the same work as a wrong password, so timing does not tell
      whether a name exists;
    - the name is checked again before saving.
  - **Website:** login, e-mail change and password reset use it; the HTTP connection waits
    for its answer.
  - **Rounds:** `password_iterations` is 200 000. A right password stored with fewer rounds
    is hashed again and saved at login. Older hashes keep working until then.
- **Tests:**
  - unit: test_async_hash (5: login and sign-up return at once, refusals look alike, an old
    hash is raised, a player leaving mid-check, a website request answering later);
  - the full suite and integration (70/70);
  - real client: sign-up and login at 200 000 rounds over DTLS; the server log shows
    `password hash raised to 200000 rounds`.

## D-100 — Codex game-advisor review: five fixes to what exists
- **Why:** the Codex `game-advisor` agent (`.codex/agents/game-advisor.toml`) reviewed the game
  on 2026-10-23 (`docs/codex_review/2026-10-23_codex_sugestoes.md`). Each finding was checked in
  the code before it was implemented.
- **What changed:**
  1. **Drops worth gold have a buyer.** Swamp and Frayed Ruins equipment (18 items) joined the
     arms dealer's buy list; six loot materials joined the loot buyer's. The Hunt Analyzer no
     longer counts gold nobody pays. Supplies (ammo, potions) and the quest piece
     `frayed_thread` stay unsold.
  2. **Quick loot says why things stayed behind.** One line for the whole action, for example
     "Looted: 39 gold. Left by your loot filter: 6." or "Nothing looted: your loot filter
     left 2.". There is no "Looted: nothing" when the filter took over, and no "inventory full"
     per corpse.
  3. **A stalled auto-attack warns once.** Out of ammo or mana, the attack keeps retrying every
     second as before, but the warning and its sound come once. They come again for a new target,
     and the stall clears when an attack lands (`ServerPlayer.attack_block`).
  4. **Camera shake setting.** Menu > Interface > Camera shake (bosses): Normal 100%,
     Reduced 35%, Off. It is saved in ui_prefs `[fx] shake`. Only the camera offset changes;
     danger marks, sounds and timings stay.
  5. **Healers get the kill.** `CombatService.kill_credit`: the players who hit the creature,
     plus party members alive on the map, within 10 tiles, who healed a party member in the
     last 15 s. They count for quests, hunting tasks, the bestiary, the weekly board and the
     hunt log. Being in the party is not enough. The Bosstiary counts kill credit plus the boss
     room's valid victors, each once.
- **Tests:**
  - unit: `test_drop_buyers` (2) and `test_codex_review_fixes` (9);
  - the full suite: 687 tests, 0 failures;
  - real client: `tests/e2e/codex_fixes_e2e.gd`. The camera shake choice is saved, and quick
    loot over 3 orcs with an "only" filter shows "Saqueado: 39 de ouro. Deixados pelo
    filtro: 6.".

## D-101 — The world plan of new hunts: caves with floors, mountains and the desert
- **Why:** the world review of 2026-10-25 (`docs/world/2026-10-25_novas_cacadas.md`) found the
  outer regions flat and the caves single square rooms. It proposed 8 underground and mountain
  hunts; rounds A21 to A29 built all of them, with the visual issues the owner raised.
- **What changed:**
  1. **Regions polished (A21–A24):** Bramble, Frostfen, Mirefen (relayout A22) and the Sunscar
     (rounded mesas, A23) redrawn; the city wall in limestone; cave mouths as one drawn object.
  2. **Caves with floors (A25, A26):** Mossy Cave redrawn with a stair to Mossy Depths and
     Crystal Hollow; under the sewer, Old Galleries and Drowned Cistern.
  3. **Mountains (A27, A28):** Split Ridge (terraces climbed by ramps) and the Wyrm's Spine;
     Frostfen's Rimefall Grotto and Rimefall Deep.
  4. **A29:** Goblin Warren (two floors, a new boss-like monster, the Goblin Warchief, who
     calls goblins below 70% HP), Sand Burrows and the Frayed Approach (a stair into the Frayed
     Ruins), and the High Mesas.
  5. **Quests:** 13 new hunting quests from Brannoc, the Huntmaster, Corra, Hesk and Tamsin.
- **Tests:** the full suite (687, 0 failures); real-client E2E per round (`regions_e2e`,
  `caves_e2e`, `deep_caves_e2e`, `sewer_floors_e2e`, `mountain_e2e`, `frost_e2e`,
  `a29_hunts_e2e`): every entrance and stair used.

## D-102 — D-091 phase 1: the outfit migration (addons retired, eight new outfits)
- **Why:** on 2026-10-29 the owner approved the Outfit Studio round two and gave the go to
  migrate. The real-client board is `docs/decisoes/outfits_migrados_cliente_real.png`.
- **What changed:**
  1. **Art:** `tools/art/outfit_final_art.py` turns the approved designs into the production
     sheets: 13 outfits x 3 views, pixel-identical to the approved board. The 45 addon sheets are
     gone, and `outfit_art.py` no longer writes sheets.
  2. **Refined outfits:** Huntsman, Ranger, Warden, Thread Weaver and Herald are redrawn as
     complete looks. The Herald stays hidden.
  3. **Eight new outfits:** Tunnel Delver, Frostfen Wyrmslayer, Sunscar Nomad, Grove Keeper,
     Tusk Raider, Ashen Exorcist, Needlebearer and Portal Chronicler, one per former addon quest.
     Those quests keep their ids, objectives, requirements and levels, so active progress is
     kept; they get new names and texts.
  4. **Server:**
     - the sprite has no `_aN` suffix, and `look.a` is always 0;
     - `C_OUTFIT_SET` ignores an `a` sent by an older client;
     - the addon bits in saves stay untouched (phase 3 archives them);
     - `/outfit` no longer sets addon bits.
  5. **Client:** the Set Outfit window loses the addon checkboxes, and `OutfitLook.sheet` returns
     the outfit's own sheet.
- **Tests:**
  - `test_outfits`: 9 tests. They include an old save with addon bits 3, an `a` sent by an old
    client, and every addon quest giving a different new outfit.
  - Real client: `outfit_e2e` passed 37 checks, with all 17 outfits worn through the window's own
    arrows and Apply.

## D-103 — The PC Store sells the six cosmetics; Spools bought on the website
- **Owner, 2026-10-29:**
  - all six released cosmetics are sold in the Store, at the approved prices
    (docs/STORE_PRICING_PROPOSAL.md: 100 Spools = R$ 4,90; cosmetics 300 to 600 Spools; the
    Collection 2200);
  - the Store is on the PC client only;
  - Spools are bought on the website through Mercado Pago (not built yet), on a personal account;
  - the sponsor break pays 1 Spool a day.
- **What changed:**
  - **Art and data:** six cosmetics (`tools/art/store_cosmetics_art.py`, `source: store`) and
    seven products (`cosmetic`, `cosmetic_set`).
  - **Ownership:** account-level (`account_doc.cosmetics`, checked by `CosmeticService.owns`
    through `CashShopService.owns_cosmetic`).
  - **Login fix:** the cosmetic worn is now checked after the session is attached, so an
    account cosmetic is not dropped at login.
  - **Window:** a Cosmetics tab and Preview; the phone shows no store.
- **Tests:** `test_cash_shop` (9 tests) and `store_e2e`. The e2e passed 38 checks, with two
  phases in the real client: buying, preview, wearing and the world on PC; then a relog showing
  the phone version.

## D-104 — Premium as in Tibia: rested experience and offline training
- **Owner, 2026-10-29:** Premium gives:
  1. +50% experience in the first 2 hours of stamina, as in Tibia;
  2. 5% more offline training;
  3. the right to leave the character training at the statue.
- **What changed:**
  - **Stamina:**
    - the rested zone is now the first 2 hours (above 2400 of 2520 minutes; it was above 2340);
    - its x1.5 is Premium-only, and free accounts get x1.0 there;
    - the HUD stamina bar is green above 2400.
  - **Offline training:** only Premium starts it at the statue, and it trains 5% more. The flag
    is kept from the start, so Premium running out while the character is away does not take
    the bonus back.
  - **Texts:** the Store's Premium tab lists the benefits. The statue window says it is a
    Premium benefit and fits its content. "Premium never gives more experience" became "never
    gives more damage, defence or loot".
- **Tests:** unit tests (progression, party and store); the integration test; and the real-client
  `premium_e2e`, 10 checks.

## D-105 — The sponsor break gives no Premium
- **Owner, 2026-10-29:** take Premium out of the ads. The break gave 30 hours of Premium once a
  day, which made Premium (and its D-104 benefits) free for good, and on PC the ads earn nothing.
- **What changed:** the `premium_30h` reward and the "Get free Premium" button are gone. The
  break now offers the woven training weapon (2 a day) and 1 Spool (1 a day), 3 a day in total.
  Premium comes only from the Store.

## D-106 — Buying Spools on the website (Mercado Pago Checkout Pro)
- **Owner, 2026-10-29:**
  - Spools are bought only on the game's website, through a personal Mercado Pago account, at
    the approved pack prices (D-103, docs/STORE_PRICING_PROPOSAL.md);
  - "pode começar a página de comprar carretéis no site".
- **What changed:**
  - **Server:** `SpoolPayments` with these endpoints:
    - `/api/spools/packs`;
    - `/api/spools/checkout`, which saves the order in the account and creates Mercado Pago's
      order (Orders API, `POST /v1/orders`; the owner chose it on 2026-10-30, since the
      Preferences API is being retired);
    - `/api/payments/mp`, the webhook (`type=order`): the order is read back from the API, and
      its amount, amount paid and currency are checked;
    - `/api/spools/order`, which also looks the payment up when a notification was lost.

    Spools are credited once per order. Refunds and chargebacks take them back. An online
    character is told and sees the balance at once.
  - **Website:** a Carretéis section on Minha conta:
    - the balance and the five packs;
    - a "Comprar" button that goes to Mercado Pago;
    - the return page, which checks the payment;
    - the purchase list and the rules.

    It also has a new pixel spool icon, `site/img/spool.png`. The game's "Buy Spools" button
    opens `conta.html#carreteis`.
  - **Credentials:** the access token lives only on the VM, in `/etc/strings/payments.env`, as
    `STRINGS_MP_ACCESS_TOKEN`. The webhook secret is optional. Without the token, buying is off.
  - **Dev servers:** `--payments=fake` adds a test approve button. It is refused with `--no-dev`.
- **Tests:**
  - `test_spool_payments`: 12 tests, with Mercado Pago's API stubbed;
  - `test_web_api`;
  - the page in the browser against a scratch server (fake provider): buying, the return,
    approval, the balance and the list, on desktop and mobile.
- **Pending (owner):**
  - the Mercado Pago credentials on the VM;
  - a sandbox test with Mercado Pago's test users;
  - a review of the refund text (the 7-day rule) by an accountant or lawyer.

## D-107 — Refund rules on the website and protection against refund abuse
- **Owner, 2026-10-30:** "deixe claro para os jogadores que sempre que tiver reembolso será
  deduzido o valor de Carretéis da conta e que se for feito mais de 2x pode ocorrer bloqueio da
  conta"; "me ajude com soluções de proteção anti abuso de reembolso".
- **What changed:**
  - **Rules shown and accepted:** the purchase rules on `conta.html` state both points. "Comprar"
    needs "Li e concordo". The server requires the rules version and keeps it in the order.
  - **Refunds recorded:** each refund or chargeback is kept in the account and takes its Spools
    back, as before.
    - The 2nd one warns the player, in game and on the page, and writes to the GM audit log.
    - The 3rd one locks buying Spools and asks for a review in the audit log. Blocking the account
      is the team's decision.
    - GM `/buyunlock <account>` lets the account buy again; the history stays.
  - **Cache-busting:** `conta.html` loads its CSS and JS with a version.
- **Tests:**
  - `test_spool_payments`: 15 tests, with the rules required and the warn, lock and unlock
    cycle;
  - the page in the browser: "Comprar" is off until the box is ticked
    (`docs/decisoes/regras_reembolso_site.jpg`).
- **Proposed, waiting for the owner:**
  - remove the Store cosmetics bought with refunded Spools while the balance is negative;
  - hold Spools from a first card purchase for a few hours;
  - a limit per account per day;
  - alert the team on Discord about chargebacks;
  - a terms page.

## D-108 — More protection against refund abuse; Terms of Use
- **Owner, 2026-10-30:** chose proposals 1, 2, 4 and 5 of D-107.
- **What changed:**
  1. **Cosmetics held on a debt:**
     - a refund that leaves the balance negative holds the Store cosmetics bought since that
       purchase, and they are taken off at once;
     - they come back when the balance is settled;
     - gains pay a debt off and never erase it. This also fixes `add_spools`, which clamped a
       negative balance to 0.
  2. **First card purchase held for 2 hours:**
     - it is released while playing (every 30 s) or when the site asks;
     - Pix and later card purchases arrive at once;
     - a held order that is refunded gives nothing back and still counts.
  4. **Staff alert:** every refund or chargeback is posted to `STRINGS_STAFF_WEBHOOK`, the private
     Discord channel of the team, and logged.
  5. **Terms of Use:** `site/termos.html`, linked from every footer and from "Li e concordo".
     `RULES_VERSION` is 2, and the page shows the new rules.
- **Tests:**
  - `test_spool_payments`: 18 tests, adding the card hold, a held order refunded, cosmetics held
    and restored, the debt paid off and the staff alert;
  - the page in the browser.
- **Pending (owner):**
  - create the staff Discord webhook and put it on the VM;
  - have the Terms reviewed;
  - decide what happens to bought Spools at the launch reset (the Terms promise a notice).

## D-109 — Beta purchases recorded; +50% of them as a launch bonus
- **Owner, 2026-10-30:** record every account that bought Spools; at the launch, add +50% of the
  Spools the players bought, and make it very clear in the Store.
- **What changed:**
  - **The ledger:** a `purchases` collection, apart from the accounts, that survives the launch
    reset. It keeps the account, its confirmed e-mail and every paid order (real or test,
    refunded or not).
  - **The bonus:** +50% of the Spools bought with real money and kept.
    - GM `/purchases` shows the totals.
    - GM `/launchbonus grant`, at the launch, pays each account once, only to the same name with
      the same confirmed e-mail.
  - **Shown clearly:**
    - a gold banner on Minha conta and "+N no lançamento" on each pack;
    - the account's own total and bonus;
    - the rules and the Terms (version 3);
    - a line in the game's Store (pt-BR: "Bônus do beta").
- **Tests:** `test_spool_payments`, 21 tests:
  - the ledger, with refunds and test payments excluded;
  - surviving the account's deletion;
  - another e-mail refused;
  - paid once.
- **Note:** the in-game Store line needs a new client build.

## D-110 — L8: interface layout C (Hybrid with two columns)
- **Owner, 2026-10-29:** direction C Hybrid, with a window column on each side and the game scene
  centred between them (board `docs/decisoes/interface_A_B_C.png`); "faça o ajuste de
  interface da opção C" (2026-10-30).
- **What changed (PC client):**
  - **Two columns.** The columns are alike, `GameHud.col_w`: 17% of the width, 216 to 330
    virtual px. The map's whole-number zoom leaves room for both (`GameHud.pc_reserve`), and the
    map sits centred between them. `MAP_VIEW_MIN` is 27 x 15 tiles, so 2x still fits on
    1366x768.
  - **Right column:**
    1. the minimap across the top;
    2. the vitals, with the group cooldowns beside them, and the target;
    3. an icon menu (the names are tooltips; it adapts its columns, so nothing is cut);
    4. the battle list;
    5. the column's tabs.
  - **Tabs.** The docked windows are tabs of their column, and one shows at a time.
    - Opening a window shows its tab; its menu button brings a hidden tab to the front.
    - Closing a tab shows the next one.
    - Dragging a window, or "<>", moves it to the other column.
  - **Default columns.** The left column holds the equipment, the analyzer, the quests, the
    tracker, the party and the character; the right one the backpack, the spells, the bestiary
    and the bosstiary. So the equipment and the backpack are in view together.
    - The layout-C choices are saved apart (`ui_prefs [ui] dock_sides_c`).
  - **Action bar: two rows of 12** (`PC_SLOTS` 24), with the chat beside it and the preset and
    the map zoom next to it. The second row starts empty, with the keys 7, 8, 9, 0, F4 to F10
    and V; a default key that is already in use stays free.
- **Tests:**
  - unit: the interface tests and `test_spells` (two rows, distinct default keys);
  - real client: `tests/e2e/layout_c_e2e.gd`, 20 checks at 1366x768 and 20 at 1920x1080
    (`docs/decisoes/layout_c_1366.png`, `layout_c_1920.png`).
- **Also fixed:** the menu buttons were cut at the right edge in pt-BR.

## D-111 — Purchase receipts by e-mail
- **Owner, 2026-11-04:** suggestion 1, "comprovante por e-mail".
- **What changed (server):** every approved Spools purchase e-mails a receipt to the account's
  confirmed e-mail (pack, Spools, amount, Pix or card, date in Brasília time, order ids, rules
  version accepted and when), once per order; a refund or chargeback e-mails what was taken back
  and the refund count. The account e-mails now declare UTF-8. The site's purchase rules mention
  the receipt (informative; the rules version stays 3).
- **Tests:** `test_spool_payments` (receipt once, never to an unconfirmed e-mail, card hold, no
  second receipt on release, refund e-mail, Brasília time); preview
  `docs/decisoes/comprovante_email.jpg`. Details: docs/WEBSITE.md "Receipts by e-mail".

## D-112 — Players delete characters they no longer want
- **Owner, 2026-11-04:** "implemente a opção de deletar personagens que usuários não querem mais
  usar".
- **What changed:** "Excluir" on the character list, confirmed with the character's name and the
  account password. It is refused while the character is in the game, leads a guild, or has market
  offers or deliveries. The guild membership and invites are removed. The character is archived
  for 30 days (name held; GM `/restorechar <name>`), then the name is free again. Spools, Premium
  and Store cosmetics stay on the account. Details: docs/SECURITY.md "Deleting a character".
- **Tests:**
  - unit: `test_character_deletion` (6 tests);
  - real client: `tests/e2e/delete_char_e2e.gd`, 13/0 (wrong password refused, then deleted);
  - captures: `docs/decisoes/excluir_personagem_painel.png`, `excluir_personagem_feito.png`.

## D-113 — Character name change for Spools
- **Owner, 2026-11-04:** suggestion 1, "trocar o nome do personagem" (250 Spools, 30-day wait,
  old name held 30 days, PC only).
- **What changed:** "Trocar nome" on the character list. Details: docs/STORE.md "Name change".
  - The creation rules and the rename share one check, `AuthService.new_name`.
  - The login and the logout tell the client the account's Spools and the price.
- **Also fixed:** going back to the character list with the mission tracker open raised a client
  error (the tracker refreshed after the HUD was gone).
- **Tests:**
  - unit: `test_character_rename` (5 tests);
  - real client: `tests/e2e/rename_char_e2e.gd`, 16/0 (Spools by GM, a taken name refused,
    renamed, plays under the new name).

## D-114 — Launch review quick wins: readable vitals, the second bar row, training weapons for gold
- **Owner, 2026-11-04:** items 3, 4 and 5 of the launch review (`docs/launch/2026-11-04_launch_review.md`).
  For 5: "a arma de treino deve ser um prêmio de login diário e deve ser vendida na loja de NPC,
  porém com mais cargas e valor maior em gold, igual ao Tibia".
- **What changed:**
  1. **HP / mana on big PC screens.** The vitals panel takes the column's width beside the
     cooldowns (`Vitals.fit`). Everything in it grows with the width: the portrait at a whole
     scale, bars, numbers, level, XP, stamina and buff icons. At 1920x1080 it is 244x102 (was
     154x58); at 1366 it keeps its design size. Before / after:
     `docs/decisoes/vitais_1920_antes_depois.png`.
  2. **The second row of the action bar.** A bar never saved with two rows fills its second row
     with the level's spells that are not on the first one (conjures last). Changing a slot saves
     all 24. Empty second-row slots are dimmed. Before / after:
     `docs/decisoes/barra_segunda_linha_antes_depois.png`.
  3. **Training weapons:**
     - Master Oren sells the woven ones (1500 charges, 25% faster) for 60,000 gold;
     - the daily chest gives a plain one on day 3 and a woven one on day 7, of the character's
       highest skill;
     - the Store keeps selling them for 25 Spools.
     - Details: docs/STORE.md and docs/DAILY.md.
     - Captures: `docs/decisoes/bau_diario_treino.png`, `oren_arma_tecida.png`.
- **Tests:**
  - unit: `test_daily` (training weapons in the chest, Oren's prices);
  - real client:
    - `layout_c_e2e.gd` at 1366 and 1920 (vitals width, filled and dimmed second row);
    - `training_rewards_e2e.gd`, 7/0 (the chest shows the weapons, one woven sword bought for
      60,000 gold).
- **Rule kept, one exception:** NPC shops sell only common and uncommon items; the woven training
  weapons (rare) are the one exception, as training gear, not combat gear (`test_items`).
- **Seen, not changed:** at 1366x768 the group cooldown strip has no room beside the vitals
  (69 px for 74) and stays hidden, as before.

## D-115 — Off-VM backup copies (bucket + the owner's PC)
- **Owner, 2026-11-04:** launch review blocker B1. The copy goes to an Oracle Object Storage
  bucket and to the owner's PC ("Oracle + meu PC").
- **What changed:**
  - `deploy/strings-offsite.sh`, with its service and daily timer, installed by `strings-update`;
  - an off-VM check in the watchdog;
  - `tools/pull_offsite_backup.ps1` and `tools/register_offsite_pull.ps1`.
- **Security:**
  - The archives are encrypted with a key that only the VM and the owner's password manager hold.
  - The bucket secret stays in `/etc/strings/offsite.env`, written by the owner.
  - Neither ever passes through the repository or this assistant.
- **Details:** docs/BACKUPS.md "Off-VM copies".
- **Tests:** `tools/test_offsite.sh` (14/14); the PC script against the VM, which has no copy yet.

## D-116 — The launch reset and the account's Mail
- **Owner, 2026-11-05:** paid Spools stay and free ones go; the beta battle pass cosmetics stay
  with the accounts that earned them, claimed from an in-game Mail; only beta accounts; no
  duplication; everything recorded and checked before the reset; delivered once even through a
  failure or a reconnection.
- **What changed:**
  - **`BetaReset`** (`server/scripts/admin/beta_reset.gd`, `--beta-reset=dry|apply`, run by
    `sudo strings-reset` with the server stopped, after an archive of the whole data folder):
    records every beta pass reward a character earned (claimed, or missions done; deleted
    characters still kept count) in `beta_reset/beta1`, writes them to the Mail, reads every
    message back, and only then caps Spools at what was bought and kept and wipes characters,
    market, guilds, tickets, deleted characters and held names. A failure stops it before the
    wipe; a second run writes the same message ids.
  - **`AccountMail`** (`account_mail` collection, `C_MAIL_GET`, `C_MAIL_CLAIM`, `S_MAIL_BOX`):
    messages per account, tied to the account's creation time. A claim is one write (the
    choice in the message); every character of the account then owns the pet or cosmetic
    (applied at login), bound. No item, so nothing to trade or duplicate.
  - **The beta pass closes** at the reset (`BattlePassService.retired`): nothing counts or can be
    claimed, so new characters cannot earn the beta rewards again.
  - **Client:** `MailWindow` (menu entry with a mailbox icon, shown when the account has a
    message), a notice at login, the pass window says the season moved to the Mail.
- **Tests:** `test_beta_reset` (10 tests, 72 checks); `tools/test_reset.sh` (11); the real client
  `tests/e2e/mail_e2e.gd` (17/0) on a test data copy reset by the real server.
- **Plan and runbook:** docs/launch/RESET_PLAN.md.

## D-117 — Find a group (the group board)
- **Owner, 2026-11-05:** suggestion 4 of the launch round ("LFG"): players alone should find
  others for bosses, hunts and quests.
- **What changed:**
  - **`LfgService`** (`server/scripts/party/lfg_service.gd`, `C_LFG`, `S_LFG`, `S_LFG_ASK`): a
    player alone, or leading a party with room, posts a goal (anything, hunting, quests,
    dungeons, or one boss) and a note of up to 60 characters (cleaned like chat; muted players
    cannot post). Others ask to join; the poster accepts and the server does the invite and the
    accept at once. Requests last 60 s; listings go when the player leaves, the party is full,
    after 30 minutes, or when removed. Posting and asking have short cooldowns. Memory only.
  - **Client:** `LfgWindow`, opened from Party > Find a group (gold button), refreshed every
    8 s; requests show with Accept and Decline; pt-BR texts. The four vocations now have
    pt-BR names (Guerreiro, Arqueiro, Mago, Clérigo).
- **Tests:** `test_lfg` (6 tests, 23 checks); two real clients at once `tests/e2e/lfg_e2e.gd`
  (Ilsa posts, Oren asks, Ilsa accepts: 6/0 and 5/0).

## D-118 — Season 1 of the battle pass, with a premium track
- **Owner, 2026-11-05:** a paid pass, once per character, 500 Spools, with exclusive cosmetics.
- **What changed:**
  - **Seasons:** the beta season (`battle_pass.json`) runs until the launch reset closes it; then
    `battle_pass_next.json` (season `s1`, "Season 1: Ashes") starts by itself, its start is
    recorded (`pass_seasons`) and it lasts 60 days.
  - **Missions for every level:** creatures defeated, quests completed, levels gained and boss
    victories, counted from a baseline taken when the character first opens the season.
  - **Free track:** strong potions (x10), a training weapon, a woven training weapon.
  - **Premium track:** bought per character for 500 Spools (`C_PASS_BUY`, PC client, the Store's
    rules); its reward, the **Ashen Wings** (new art: the demon wings' skeleton in cooled lava,
    a glowing scalloped edge and rising embers, `tools/art/cosmetic_fx_v2.py` + `pass_wings_art.py`),
    is unlocked bound on the character, with no tradeable token.
  - The pass state saves the baseline and the premium flag (a relog no longer loses them; found
    by the real-client test).
- **Tests:** `test_pass_season1` (6 tests); `test_beta_reset` updated (the next season starts);
  the real client `tests/e2e/pass_premium_e2e.gd` (10/0): unlock premium, claim the potions and
  the wings, wear them.

## D-119 — The Ashfall Peaks, part 1: the volcano (levels 35-45)
- **Owner, 2026-11-05:** suggestion 3 of the launch round: content for levels 35-60, a volcanic
  region. Built in three parts: this one (the mountain), the magma caverns (45-55), the boss lair
  and its lord (55-60).
- **What changed:**
  - **The map** `ashfall_peaks` (96x64, `tools/art/mountain_layout.py`): ash at the foot, a lava
    crust on the slopes with molten pools, an obsidian plateau with four camps round a loop for
    parties, and a crater of hot rock and lava with a sign of what waits below. Reached from a new
    exit on the High Mesas' north edge (Sunscar -> High Mesas -> Ashfall Peaks).
  - **Art** (`tools/art/volcano_art.py`, lit top-left): ash, ash shadow, lava crust, obsidian,
    hot rock, a cinder path, basalt cliffs (top, face, ledge) and lava, which has a high border
    priority so a one-tile pool spills its glow on the crust instead of being covered.
  - **Monsters** (`tools/art/volcano_monsters.py`, with corpses): Ash Hound (650 HP, packs, fast),
    Cinder Imp (600 HP, ranged, keeps its distance), Basalt Golem (1400 HP, armoured, slow).
    Loot: new materials Cinder Dust and Basalt Core (bought by the alchemist), potions, and the
    ember gear of levels 45-65 at the usual rarity caps.
  - **Quests** from Tamsin: The Ashfall Peaks (level 35) and Cinders in the Wind (level 38).
- **Tests:** the data, item, monster, quest and translation tests; the real client
  `tests/e2e/volcano_e2e.gd` (15/0: the way up from the Mesas, every terrace with its monsters,
  lava in view, an ash hound fought and killed).

## D-120 — The Ashfall Peaks, part 2: the Magma Caverns (levels 45-55)
- **What changed:**
  - **The way down:** a basalt cave mouth in the crater (decor `basalt_mouth`, its arch glowing
    like a forge) opens onto two floors built by `tools/art/cave_layout.py`:
    - `magma_caverns` (64x44): a loop of small halls for one or two, lava welling up in the
      middle hall (levels 45-50);
    - `magma_depths` (80x56): six halls in a ring round a lake of fire, for a party that keeps
      moving (levels 50-55), ending at a sealed forge gate (the way to part 3).
  - **Art:** magma cave wall, wall face and floor (the cave tiles recoloured: basalt, warm dark
    cracks), the basalt mouth; monsters Magma Salamander (1100 HP, fire breath round it) and
    Obsidian Sentinel (2000 HP, armoured, glass shards from afar), with corpses; a new material,
    the Magma Gland.
  - **Quests** from Tamsin: Into the Mountain (level 45) and Glass Guardians (level 50).
  - `test_quests` raises its helper to each side quest's level (the volcano's go up to 50).
- **Tests:** data, items, monsters, quests, translations; the real client
  `tests/e2e/magma_e2e.gd` (16/0: down through the crater mouth, every hall and its monsters,
  the stair to the depths, the lake of fire, the sealed gate, a salamander fought and killed).

## D-121 — The volcano's review before it goes live
- **Owner, 2026-11-05:** a full inspection of the new maps: effects, animation, tiles, walls
  against floors, creatures that must not melt into the ground.
- **Found and fixed:**
  - **Contrast** (the 15 L rule, `tools/art/contrast_check.py`): the ash hound melted into the
    crust (12.6) and the trail (5.7), the obsidian sentinel into the hot rock (7.5), and the trail
    sat right in the middle of every monster's brightness. The hound's coat is now slate lit
    stone, the sentinel's glass catches a white sheen, the ash is paler, the cinder path darker.
    All 17 creature/floor pairs pass (worst 15.5) and 15 of them are now in `test_art_contrast`.
  - **The cliff shadow** at the foot of the basalt cliffs was lighter than the ash round it (the
    old ash's grey): it now darkens toward the cliff.
  - **The cave wall face** variant with moss showed green and teal in the magma caves: its moss is
    now glowing seams.
  - **The lake of fire** showed its tile repeating: two more lava variants.
- **Added:**
  - the lava moves: blisters swell and burst on it (`effects/lava_anim`, a floor_anim like the
    water's, its phase per cell);
  - embers rise from the lava (AmbientFx, their own budget beside the torches');
  - in the caves the lava lights the halls (a warm light per 3x3 block of lava, breathing with
    the other decor lights);
  - a charred signpost beside the High Mesas' north exit, naming the Ashfall Peaks (level 35+).
- **Tests:** `test_art_contrast` (51 checks); the real-client review
  `tests/e2e/volcano_review_e2e.gd` (20/0): 18 close views of every join, the lava animated
  (about 20,000 pixels change between two shots of the lake), the lake's lights in place.

## D-122 — Mountains read as mountains (depth on every terrace)
- **Owner, 2026-11-06:** on the Ashfall Peaks "you cannot see that the character is on top of a
  mountain"; fix it, then check the game's other mountains.
- **Why it was flat:** a terrace's cliff front was one tile tall and read as a low wall; the
  cell above it showed the same rock facets as the ground on top; the higher and the lower ground
  had the same weight.
- **What changed (all four mountains: Split Ridge, Wyrm's Spine, High Mesas, Ashfall Peaks):**
  - **Two-tile cliff fronts** (`tools/art/depth_art.py`, `mountain_layout.py add_drops`): the
    cliff-top cell above every front shows the face's upper half (the terrace's lip catching the
    light, the rock columns), the front its lower half (darker toward the foot). New tiles
    `cliff_drop`, `snow_cliff_drop`, `mesa_cliff_drop`, `basalt_cliff_drop`; nothing walkable
    changed (checked cell by cell). Run `depth_art.py` after `cliff_art.py` / `volcano_art.py`.
  - **Heights in the map** (`heights`: one digit per cell, the terrace it stands on; written by
    `mountain_layout.py`, injected into the built maps with `--heights` without touching their rows).
  - **The client draws the depth** (`WorldView._build_height_shade`, one overlay per map, over the
    floor and under the creatures): lower terraces lie darker (12% per level below the top); a
    terrace's edge facing north or west is lit; its edge facing east is dark; the ground east and
    south of a higher terrace lies in its shadow, fading away from it (light from the top-left).
- **Tests:** the map, editor, parse and contrast tests; the real client
  `tests/e2e/mountain_depth_e2e.gd` (28/0: the owner's spot and 13 views across the four
  mountains, the overlay present on each, also after travelling inside the same map).
- **Review, same day (owner: "these edges are wrong, check every mountain"):**
  - **Ramps:** where a trail runs on from one terrace to another without rock between, the
    overlay drew a lit rim, a dark edge and a shadow, straight lines along the trail. Now edges
    and shadows are drawn only where one side is drop rock (cliff, front, ledge, rim; a tree or a
    boulder on a border is not), and across a ramp the darkness fades from one level to the other
    in 2 px steps. All 42 ramps of the four mountains were looked at in the real client
    (`tests/e2e/mountain_ramps_e2e.gd`, 42/0).
  - **Rock on the wrong level:** the terraces' ellipses left 5 cliff and ledge cells one level
    below the ground they hold up (the Ashfall crater's cave mouth, the Split Ridge's and the
    Wyrm's Spine's north ledges), so their shadow and rim came out the wrong way round. Rock now
    takes the level of the highest open ground beside it (`mountain_layout.py settle_rock`).
  - **Kept checked:** `tools/art/check_mountain_edges.py` and `tests/unit/test_mountain_edges.gd`:
    every terrace edge of every map with heights is a drop or a ramp (0 errors on the four).

## D-123 — The world sweep, quick fixes (items 1, 6, 7, 8, 9, 10)
- **Owner, 2026-11-06:** do every item of the sweep (docs/art_review/2026-11-06_varredura.md),
  the quick ones first.
- **1. Contrast on the real floor:** `tools/art/contrast_fixes.py`. The Split Ridge's meadow is a
  darker dry heath and the mountain has its own darker trail (`ridge_path`), so the orcs keep
  their look elsewhere; Fenwarden a brighter moss coat; Rootbound pale dead bark (it walks on five
  floors); Loomstalker pale silk-grey; Scorchback a darker hide; Hollow Wraith a shroud of shadow
  (its floors run from 86 to 125 L). `test_art_contrast` now also checks every spawn of every map
  against the floors inside its radius: 0 failures.
- **6. Red caves:** the sand caves' walls are cold plum and night rock (36 L) over the warm sand
  floor (71 L) (`ice_cave_art.py`).
- **7. Black holes:** the fortress and sanctum wall tops (24 and 4 L) read as holes in the dark;
  readable stone now (37 and 28 L), still darker than their floors (`fort_ground_art.py`, `swamp_art.py`).
- **8. Purple masses:** in the Ashen Dungeon and the Sewers brick stays only as a one-cell lining,
  deeper in rock (`tools/art/wall_fill.py`; 1,857 cells, all walls before and after).
- **9. Hot rock** in the magma caves only round the lava (`cave_layout.py moss_near`).
- **10. Eaten cells:** `tools/art/fix_lone_cells.py` (22 cells, same walkability; one lone toxic
  puddle became ground); the Split Ridge generator no longer scatters lone bare cells.
- **Tests:** contrast, mountain edges, data, map editor, monsters, quests, parse; the world
  screenshot pass again (105/0), before and after compared.

## D-124 — Natural caves read as natural (world sweep item 2)
- **Owner, 2026-11-06:** do every item of the sweep. Item 2: the natural caves' wall fronts
  were brick courses and every cave had the same row of wall torches.
- **Rock front:** `ground_art.cave_face` now draws natural rock (a jagged lit lip, boulders of
  different sizes split by irregular cracks, lit top-left, the base in shadow); the ice, sand and
  magma fronts derive from it (`tools/art/cave_rock_art.py`). Built walls keep their brick.
- **The cave's own light** instead of torches: the map's `torch` block now picks the sprite,
  colour, energy, radius, pace (`fps`), spacing, the walls it hangs on (`walls`) and whether it
  throws embers (only fire does). Glowing crystals in Crystal Hollow and the Rimefall, amethyst
  in the Sand Burrows and the Frayed Approach (amber read as flames), glowing shelf fungi in the
  Mossy caves and the Peat grottos, a lava vein in the Magma caves. The goblins, the sewers and
  the dungeons keep the torch: someone lives there or built them.
- **Tests:** `cave_light_e2e` 39/0 (each cave lit by its own light, embers only from fire,
  screenshots), map editor round-trip, suite 758/0.

## D-125 — Boss arenas dressed (world sweep item 4)
- **Owner, 2026-11-06:** do every item of the sweep. Item 4: the arenas were huge bare floors.
- `tools/art/arena_dress.py` dresses the Orc Lair (a war circle of ritual stone round the chief,
  a raised dais with the war altar behind him, broken pillars and bone piles by the walls), the
  Unspooler's Lair (broken pillars, rubble and bones by the walls, the tear it pulls the threads
  from behind it between woven stones) and the Wyrm's Lair (a frozen pool under the wyrm, rocks
  by the pines, its nest of bones behind it). The Matriarch's lair was already dressed.
- **Rules it checks:** nothing blocks inside the fight circle (6 tiles round the boss), on the
  entry, or on the boss's row or column (the Orc Chief's charge runs straight to the wall; the
  first try put the altar in its way and `test_orc_chief_mechanics` caught it); every walkable
  cell stays reachable from the entry. Floor marks that read as boxes (a ring of bare flagstones,
  scree drifts) were dropped after the screenshots.
- **Tests:** `arena_dress_e2e` 12/0 with screenshots, boss, orc and matriarch tests green.

## D-126 — Sunscar buttes, Frostfen edges, mountain ramps (world sweep items 3 and 5)
- **Item 3, Sunscar Wastes:** the free-standing outcrops were boxes of grey rock. Each one is now
  one drawn sandstone butte (`tools/art/sunscar_outcrops.py`, `sand_butte_0..6`): rounded blocks
  lit top-left, a south face, sand on the crown, loose stones at the foot, the footprint an
  ellipse blocked by the new invisible `rock_prop` tile (the ground drawn under it). A first try
  with the Mesas' cliff tiles still read as stepped boxes and was dropped. The border wall's
  one-tile teeth now jut in and out in runs of a few tiles. Nothing walkable is cut off.
- **Item 5, Frostfen Reach:** the snow, grass, road and mud borders follow 2D noise
  (`tools/art/frostfen_edges.py`): snow lingers on the grass, puddles in the low grass, and the
  road wanders a tile up and down as one connected strip. All walkable, no collision change. The
  snow/grass edge keeps some square corners: that is the tiles' transition art, not the map.
- **Mountain ramps (owner's screenshot, the Ashfall crater trail):** where a trail climbs through
  a cliff it ran flat between fronts cut off at different heights and looked like a gap in a wall.
  `tools/art/ramp_steps.py` turns those cells into steps on the Ashfall Peaks, the Split Ridge and
  the Wyrm Spine (`cinder_steps`, `ridge_steps`, `frost_steps`). The owner then saw that the
  stair stripes read as walls ("esses tiles estão parecendo paredes"), the Mesas' `mesa_steps`
  too: every step tile is now the trail's own ground with two broken, low-contrast step edges.
- **Tests:** `region_edges_e2e` 7/0, `ramp_steps_e2e` 12/0 (with screenshots), map editor,
  data, contrast, mountain edges; suite 758/0 before the step redraw.

## D-127 — Murky dungeons lighter, monster packs without name towers (world sweep items 11 and 12)
- **Item 11:** the Sunken Galleries and the Drowned Crypts were so dark the floor, the water and
  the monsters blurred together. Their ambient is raised (0.60 → 0.72 and 0.52 → 0.66, still
  murky green) and the swamp lanterns hang every 5 tiles instead of 6, brighter and further
  (`tools/art/murky_light.py`).
- **Item 12:** on the PC HUD every monster's name was drawn and a pack stacked them into an
  unreadable tower. Names are now placed in order: yours, your target and the monster under the
  mouse, then players, NPCs and bosses (these keep stacking), then plain monsters; a plain
  monster's name that would touch one already shown is left out instead of being lifted. The
  mobile HUD already showed no monster names.
- **Tests:** `nameplates_e2e` 13/0 in the real client (three packs, the target shown when its
  name was hidden, the two dungeons' light), with screenshots.

## D-128 — The Ashfall Peaks, part 3: the Sunken Forge and the Forgelord (levels 55-60)
- **Owner, 2026-11-07:** "faça a parte 3 do vulcão": the boss lair behind the Magma Depths'
  sealed forge gate, boss levels 55-60, with its wiki guide.
- **Access:** Ranger Tamsin: *The Forgemark* (level 55, after *Glass Guardians*: 4 Basalt Cores +
  3 Magma Glands) opens the **Forge Gate** in the east of the Magma Depths for good (a portal that,
  like the other dungeon gates, does not open in the heat of a fight). Then *The Sunken Forge*
  (the middle of the Foundry, 10 thralls, 8 wraiths), *The Heart Seal* (the three flags) and *The
  Heart of the Mountain* (the Forgelord). Tamsin's topics *bellows* and *quench* are progressive hints.
- **The dungeon** `sunken_forge` (80x56, `tools/maps/sunken_forge_map.py`): the Orc Fortress's
  ring: a safe entrance with a side door and a shortcut room, the Foundry (two furnace blocks with
  a solo loop each, lava under iron grates between them), two bellows galleries (team hunts), an
  upper gallery closing the main loop both ways, the Quench Hall, the Heart Hall behind the Heart
  Gate and the lever room behind the Heart Seal. Everything reachable, no prop on a passage or spawn.
- **Puzzles:** the Bellows Song (four bellows in the order of the smiths' torn ledger: Foundry,
  west, east, Quench; a wrong one starts it over) and the Quenching Rite (3 Slag Ingots + 3 Ember
  Essences + 2 Basalt Cores, all at once). Per character, shared with present party members.
- **Creatures:** Forge Thrall (2300 HP, armoured, Hammerquake; drops Slag Ingots) and Ember Wraith
  (1500 HP, keeps its distance, Ember Lance; drops Ember Essences), with corpses; their XP stays
  under a tenth of the weakest boss's (test_xp_update01).
- **The Forgelord** (`forgelord_lair`, 9800 HP, 18500 XP): Hammerfall (front), Slag Hurl (splash
  marks round the two farthest players; the molten slag stays and burns), Firebreak (cross),
  Heart Pulse (ring, slows); the forge's help at 65 % and 30 % (thralls, salamanders, wraiths).
  A boss's mechanics may carry `"look": "slag"`: its splash marks and pools are drawn molten
  orange instead of venom green (BossFx, sent by BossMechanics). Loot: the Forge Heartstone,
  ingots, the volcano's gear, and three uniques (Forgelord's Hammer, Heartfire Staff, Forgeheart
  Amulet). The victory opens the side door and the Forge Portal.
- **Art** (`tools/art/forge_art.py`): forge wall, floor, grate and dais (the dais redrawn as flat
  paler flagstones: the fortress dais's carved marks read as a grid of boxes), the gate, Heart
  Gate, Heart Seal, Quench Altar, side door, portal, plaques, ledger, anvil (recoloured from the
  fortress family), bellows and furnaces (new), the three creatures, their corpses and six icons.
- **pt-BR:** every new text, the boss's phase and skill names.
- **Tests:** `test_sunken_forge` (15), the data, item, monster, quest, contrast, buyer and map
  tests; the real client `tests/e2e/forge_e2e.gd` 31/0 (the gate shut then open, every hall, the
  song with a wrong order, the rite, the seal, the lever, the hall, the molten slag, a phase).
- **Guide:** docs/guides/03_forja_afundada.md with eight annotated screenshots.

## D-129 — Feedback pack after patch-gg/pixelfx (hit weight, falls and respawns, rewards)
- **Owner, 2026-11-07:** analyse the PixelFX repository for what it can improve in the game, then
  "faça o pacote 1 + 4 + 5". Its effects are not imported (24x38 px scale, free colours, CPU
  rendering in the Godot port); its method is: phases with a white hero frame, lines and sparks,
  the freeze on contact. Credit and the analysis: docs/art_review/2026-11-07_pixelfx.md (MIT).
- **1, hit weight (client):** every hit rocks the target back a pixel; a heavy blow of yours
  flashes it white-hot, freezes it and you for 70 ms (your own movement never stops) and nudges
  the camera a pixel; a blow of 15% of your health or more rocks you back 2 px. The hit-stop
  follows Menu > Interface > Camera shake (off: none).
- **4, falls and respawns:** a creature falls in a white pop and a ring of dust (`fx_poof`); a
  fallen player wakes in the temple in a column of light (`fx_respawn`, a server fx everyone near sees).
- **5, rewards:** a corpse holding a rare, epic or legendary item glints for its owners only, in
  its best rarity's colour (`fx_rare_drop`; nobody else is told); the daily chest opens and throws
  coins (`fx_chest`); an achievement stamps a gold star (`fx_achievement`) under its word.
- **Art:** `tools/art/pixelfx_pack.py` (32x32 sheets, DawnBringer-32, seeded).
- **Tests:** `test_pixelfx_pack` 3/0; the real client `tests/e2e/pixelfx_e2e.gd` 9/0 (a real fight
  for the recoil, the hit-stop, the dust and the glint), board docs/art_review/2026-11-07_pixelfx_pack.png.

## D-130 — The forge in the game's systems, a hunters' marker and timed world events
- **Owner, 2026-11-07:** "faça sua sugestão": the marker, the achievements and the weekend event
  before the deploy, so they go out together.
- **Hunters' marker** beside the crater mouth on the Ashfall Peaks: below are the caverns and the
  depths, at the bottom an iron gate with a smith's mark, Ranger Tamsin knows how it opens, level
  55 and up, go in a group (`tools/maps/sunken_forge_map.py` `crater_marker`).
- **Achievements:** a `flag` kind (a dungeon flag of the character); Bellows Singer, Quencher,
  Heart of the Mountain (the Forgelord once), Forgebreaker (ten times), Thrallbreaker (500
  thralls). The Forgelord joins the Lair Lords and Elite Lair Lords hunts. "Defeat all three lair
  bosses" stays true: three bosses are open (the Orc Chief, the Matriarch, the Forgelord).
- **Timed world events** (`resources/data/events.json`, `EventService`): between `start` and `end`
  (UTC) an event multiplies the experience and the loot of the creatures on its maps and shortens
  the lever wait of the bosses it names; whoever enters the world is told. A GM lists them with
  /event and switches one by hand with /event <id> on|off|auto (not saved). The first: **The
  Forge Awakens**, Friday 13 November 18:00 to Sunday 15 November 23:59 (Brasília): +50% XP and
  +25% loot on the Ashfall Peaks, the Magma Caverns and Depths and the Sunken Forge, and the
  Forgelord's lever waits 10 hours instead of 20.
- **Tests:** `test_events` (7: the dates, the maps, the boss, the arrival notice, the GM switch,
  the achievements, the hunts and the marker); the real client `forge_extras_e2e` 4/0.

## D-131 — XP of the forge band, and conditions shown on the body
- **Owner, 2026-11-08:** "faça" (suggestions 2 and 1 before the Forge Awakens event).
- **XP 45-60:** `tools/xp_sim.py` puts the volcano at about twice its target XP/h already; the one
  outlier was the Forge Thrall (level 58, armoured), held below the level-50 sentinel's XP per
  second by a world-wide cap (a boss worth ten times the strongest creature anywhere: the Orc
  Chief capped everything at 639). The rule is now per region: a boss is worth ten times the
  strongest creature of its own dungeon (`test_xp_update01`). Forge Thrall 635 -> 800, Ember
  Wraith 590 -> 640: the forge yields about 10-15% more XP/h than the Magma Depths at 56-60
  (model), fair for a gated, deeper hunt.
- **Conditions on the body:** the server sends `cnd` in a player's state (1 poisoned, 2 slowed:
  a boss's charge, the swamp's roots), only when it changes (CombatService `_conditions`). The
  client plays a loop on the body while it lasts: green bubbles rising (`fx_cond_poison`), roots
  coiling round the feet with a dark rim so they read on dirt (`fx_cond_slow`), so the group sees
  who needs a cure, not only a word that fades. Bound creatures keep their blue tint.
- **Tests:** `test_pixelfx_pack` (4: the state comes and clears), XP, monster, item, combat,
  swamp and Matriarch tests; the real client `conditions_e2e` 4/0 (real toads, spitters and a
  shambler), screenshot docs/art_review/2026-11-08_conditions.png.

## D-132 — Event metrics, an event calendar, the map wipe and critters
- **Owner, 2026-11-08:** "faça o sugerido" (2 metrics, 3 calendar, 4 map transition, 5 critters).
- **Hunt metrics:** a `hunt` line per stay on a map where the character killed something (the
  map, the minutes, the kills, the experience they really gave, the world events running),
  written when it leaves the map or the world (MetricsService `hunt_xp`/`hunt_end`). The report
  (`tools/metrics_report.py`) gains "Caçadas por mapa (com e sem evento)" with the real XP per
  hour, and "Vitórias sobre chefes". Counted for the damage dealers of each kill.
- **Calendar** (`resources/data/events.json`): The Forge Awakens (13-15 Nov), The Mire Tide (20-22
  Nov, the swamp, the Matriarch at 10 h), The Orc Muster (27-29 Nov, the Bramble Hills to the
  fortress, the Orc Chief at 10 h), Caravan Season (4-6 Dec, the desert and the northern
  mountains): Friday 18:00 to Sunday 23:59 (Brasília), +50% XP, +25% loot. A test keeps them well
  formed (maps and open bosses exist, no overlap). Announcement texts in docs/announcements.
- **Map wipe:** on a map change the new map opens behind a pixel diamond wipe from the middle of
  the view in 0.4 s (whole 8-px cells, no blur), instead of a jump cut.
- **Critters** (AmbientFx): butterflies with 2-px wings over open grass by day, a bird crossing
  the sky of open land now and then, bats with mauve wings fluttering off cave walls, fish
  shadows gliding in water. Few at a time, near the camera only; none move a character.
- **Tests:** `test_events` (9, with the hunt line and the calendar); the real client
  `critters_e2e` 9/0 (the wipe, butterflies, a bird, fish, bats, none underground).

## D-133 — Event reminders, weather, the newcomer's first hour, a beginner's guide
- **Owner, 2026-11-09:** "faça 1,2,3,4,5" (the deploy, reminders, weather, a first-hour review
  with fixes, a "start here" guide).
- **Event reminders** (EventService.tick, once a minute): everyone online is told a day before an
  event, an hour before and when it begins; a restart never repeats a reminder already passed.
  Who enters during an event sees the time left; in the two days before, when it starts.
- **Weather** (AmbientFx, open land only): ash over the Ashfall Peaks (dark flakes, an ember now
  and then), snow on Frostfen Reach, the Wyrm Spine and the Split Ridge (some 2-px flakes), a
  fine slanted rain over the Mirefen Verge, the Rootwood and the Blighted Ruins.
- **First-hour review** (docs/launch/2026-11-09_primeira_hora.md, by the launch advisor in the
  real client). Fixed:
  - The Awakening is handed in with the Herald's third answer (a talk-only story quest whose
    turn-in NPC is the one answering; the answer stays above the closing words); the tutorial
    card says so.
  - Crown of Ash (the Orc Chief) asks for level 20 and says "with a group" (it was level 8).
  - An NPC's name tag goes through the catalog, so the Herald's tag reads like its window.
  - The daily chest, held back during the tutorial, opens when the tutorial ends or is skipped;
    on day 1 it says "Open today's chest to start your streak".
  - The offline-training dummies by the arrival point at the free straw dummies in the yard.
  - Greenwood: rats 11 -> 17, thornlings 7 -> 11, respawn 25/35 s, block radius 1 (newcomers
    stand among them).
  - The HUD's black fade on a map change is gone: the world's pixel wipe (D-132) is the one
    transition.
  Not done (owner's call): the Tracks That End / The First Threads overlap (making one require the
  other breaks the main chain's rules), moving the straw-dummy yard to the square, the thorn
  bundle for every damager, the Quests window on short screens.
- **Guide:** docs/guides/00_comece_aqui.md (vocations, the first hour, where to hunt to 25,
  surviving, every day, playing together).
- **Tests:** `test_events` (10, reminders), `test_onboarding` (+2: the hand-in and its rewards),
  `test_quests` (talk-only story quests may hand in on their own); the real client
  `weather_e2e` 10/0, `first_hour_e2e` 5/0.
- **Also (owner "faça", same day):** a click walks a player as far as 60 tiles (path up to 120;
  the yard is 45 tiles from the arrival and the old 30 ignored the click); the forge's daily task
  *Cold Iron* (Tamsin, level 55, after The Sunken Forge: 5 Slag Ingots, 60,000 XP, 2,500 gold, every
  20 h). The two Tamsin quests of the first hour stay as they are: one talk and the same
  thornlings count for both, so they go together, not two ways.

## D-134 — The owner's knight, to test in the game
- **Owner, 2026-11-09:** "existe uma pasta chamada sprite test ... essa sprite q fiz para cavaleiro,
  implemente no jogo para eu poder testar".
- `tools/art/knight_outfit.py` turns the owner's 16x16 frames (`sprite test/`) into the outfit's
  four 8-frame sheets, colours exactly as drawn: the side view facing right, the back, the front,
  and a sheet facing left (`_w`), drawn by the owner with the plume on the near side. The client
  now uses a `<sprite>_w` sheet, when one exists, instead of mirroring the side view. The drawings
  have no attack or cast frames yet: those reuse the walk and idle frames.
- Outfit `knight` ("test": true): no quest gives it and the data check lets it through; a GM
  unlocks it with /outfit knight. Unlocked on Adm Leo in the local save (backup beside it).
- **Tests:** outfit, animation and data tests; the real client `knight_e2e` (worn; right, left,
  back and front each on its own sheet, the left one not mirrored), screenshot
  `sprite test/knight_ingame.png`.
- **The walk (owner, same day: "tem que ajustar o tempo entre as passadas ... os laterais são 2
  frames somente"):** the classic side walk [1, 0, 2, 0] put the idle frame between the knight's
  two steps (a hitch at every step) and the back/front walk skipped one of its four. A sprite may
  now set `dir_walk_frames`, `dir_stride_px` and `dir_blink_frame` for its back and front sheets
  (sprites.json). The knight: side [1, 2] at 8 px a frame, back/front [0, 1, 2, 3] at 4 px a
  frame, no blink there: one cycle per tile in every direction. Seen in the real client:
  side 1, 2, 1, 2...; back/front 1, 2, 3, 0... (`knight_e2e`).
- **New models on the knight (owner, same day: "crie novas artes usando essa como âncora"):**
  `tools/art/knight_family.py` keeps the knight's body, arms, legs, walk and bob in every frame and
  view, and gives each model its own head and materials drawn to the knight's rules: Patrol Ranger
  (a green hood over a face, leather and moss), Thread Mage (a pointed hat with a gold band, a white
  beard, violet), Veiled Cleric (a white veil with folds and a gold circlet, pale steel and gold).
  Test outfits `kranger`, `kmage`, `kcleric` (GM /outfit), unlocked on Adm Leo (backup beside it);
  `knight_family_e2e` 16/0 (each worn, each view on its own sheet), boards in `sprite test/`.
- **Royal Knight (owner's reference image, same day):** `kroyal` on the knight: a closed great
  helm in polished steel (lit top-left, shaded right, a visor slit, breathing holes, a gold ridge
  and gorget), silver plate with gold trim, pale gauntlets and greaves, and a red velvet cape with a
  gold hem and gold shoulder clasps: over the back from behind, trailing behind the body on the
  sides, draped from the shoulders from the front. Unlocked on Adm Leo; `knight_family_e2e` 21/0.
- **Starweave Sorceress (owner's reference image, same day):** `kwitch` on the knight: a wide-brimmed
  pointed violet hat with a gold band, long silver hair, cyan eyes, a long violet robe with a gold
  hem over the legs (only the feet step under it), and a forked wooden staff with a glowing cyan
  stone in the hand in front. Unlocked on Adm Leo; `knight_family_e2e` 26/0.
- **Greenwood Archer (owner's reference image, same day):** `karcher`: a slanted green felt cap with
  a gold band and a red feather, brown hair, a green capelet with a gold-embroidered edge, brown
  trousers and tall boots. Unlocked on Adm Leo; `knight_family_e2e` 31/0.
- **Grove Druid (owner's reference image, same day):** `kdruid`: a green hood with antler branches
  and leaves and the face in its shadow, a cream fur mantle with a wooden medallion, a cream tabard,
  brown trousers and boots, a ragged green cape. Unlocked on Adm Leo; `knight_family_e2e` 36/0.
- **Subtler side steps (owner, same day: "melhorar os pés ... somente os passos das laterais"):**
  the drawn side walk moved the front foot 3-4 px at once and dropped the body a pixel.
  `tools/art/knight_side_steps.py` keeps the head and torso still (the idle frame) and redraws only
  the legs in four beats (a short stride, feet together, the passing step, feet together), mirrored
  under the owner's own left-facing body; the side walks [1, 0, 2, 0] at 4 px a frame, like the
  back and front, which are unchanged. Applied to the knight and the six models; the owner's
  drawings in `sprite test/` are untouched. Board `sprite test/passos_laterais.png`;
  `knight_e2e` (side 1, 0, 2, 0...) and `knight_family_e2e` 36/0.
- **Wildgrove Druid (owner's reference image, 2026-11-10):** `ksylvan`, the Grove Druid without the
  hood: long curly brown hair framing the face, a crown of leaves on a twig band with a wooden
  medallion, green eyes; the same fur mantle, tabard and ragged cape. Unlocked on Adm Leo;
  `knight_family_e2e` 41/0.
- **Polished heads (owner, 2026-11-10: "a cabeça está muito redonda parecendo um capacete"):** the
  models' heads had the knight's helmet footprint (11 px, a near circle). Every model's head is
  redrawn narrower (7-8 px), the top shaped by its hat, hood, veil or hair, the jaw tapering to the
  chin over a neck, the skin shaded on the far side; the Royal Knight's great helm is a flat-topped
  barrel. The owner's own knight keeps its helmet. `knight_family_e2e` 41/0; board
  `sprite test/cabecas_ingame.png`.

## D-135 — Mobile audit fixes (and the knight's walk on the older outfits, tried and undone)
- **Owner, 2026-11-10:** tried the knight's walk and empty hands on the 17 older outfits
  (`tools/art/legacy_walk.py`, commit 1f216ce6) and did not like it: reverted the same day, the older
  outfits are as they were.
- **Mobile audit 2026-11-09 (`docs/ui_polish/2026-11-09_mobile_audit.md`), items 1, 2, 3, 4, 6, 9:**
  the event notice wraps to three lines between the vitals and the minimap and stays 3 s + 1 s per
  40 characters; the event text reaches the chat once (a non-error notice already is its chat
  line); the phone Battle List ends above USE and shows "+N" for the rest (no sort button there);
  the phone quest tracker may shrink to 60 px so it ends above TURN; the Mail is as tall as its
  content; the Daily Chest on day 1 says only "open today's chest to start your streak".
- Art-test outfits (`"test": true`, D-134) are never listed under "To earn".
- **Tests:** events, hud, daily, mail, ui, outfits; the real client `mobile_ui_audit_e2e` (tracker
  and Mail cover no HUD control, the event line once), board
  `docs/ui_polish/img/1110_mobile_correcoes.png`; full suite 790/0.

## D-136 — The Forge Awakens: dress rehearsal, event guide, weekend scoreboard
- **Owner, 2026-11-10:** "faça 3, 1, 2" (the rehearsal, the guide, the scoreboard), before the
  event opens on 13/11 at 18:00 (Brasília).
- **Rehearsal:** `/event clock <id> day|hour|start|inside|end` and `/event clock reset` move the
  server clock to just after that moment of an event (the reminder due then is sent on the next
  check); only on throw-away test servers (`--gm-insecure-test`), a live server answers "Only on a
  test server". `tests/e2e/event_e2e.gd` in the real client: the reminders a day before, an hour
  before and at the start, each once in the chat; with the event on, three ash hounds give 1,260
  experience against 840 with it off (1.5x); a login mid-event is told once, with the time left.
- **Guide:** `docs/guides/04_evento_forja_desperta.md` (wiki `guias/evento-forja-desperta.html`):
  when (Brasília), the four maps with levels and how to get there, the experience per kill, the
  Forgelord's 10-hour lever (the boss room is outside the event's maps: its loot is the usual),
  tips, the next three events; pictures from the rehearsal. The wiki's Markdown now renders pipe
  tables (the Start Here and Sanctum guides had them as plain text).
- **Scoreboard:** each character keeps `events.<id> = {xp, kills, boss, first_boss}`: the
  experience and kills on an active event's maps (`EventService.record_hunt`, from the XP
  split) and the victories over the boss whose lever the event shortens (`record_boss`, the first
  one's moment kept). `GET /api/ranking` gains `event` (docs/WEBSITE.md); `ranking.html` an
  **Evento** tab: the event's name and state (starts / running, ends / ended), "Experiência" and
  "Primeiras vitórias sobre o Forgelord", with the vocation filter; the page opens on it while an
  event runs. GM characters are left out as everywhere in the ranking.
- **Tests:** events (the test clock, the scoreboard, saved with the character, the ranking's
  board) and ranking units; `event_e2e` in the real client; the site page against a scratch
  server with sample characters (both views, the GM left out).

## D-137 — Event prizes, the event's message of the day, a countdown on the site
- **Owner, 2026-11-11:** "faça 1, 2, 3" (the site banner and the announcement, the message of the
  day, a prize for the scoreboard).
- **Prizes, as achievements (no new art, nothing bought is given away):** hunting on an active
  event's maps sets `event.<id>.joined`; when the event ends, `EventService.award_ended()`
  (each minute) gives the 3 characters with the most experience on its maps
  `event.<id>.champion` and the first to beat its boss `event.<id>.first`, online or saved,
  GM characters left out, once (kept in the `events_state/awards` document, so a server down
  at the end awards it when it is back, within 7 days). Everyone online is told the names.
  Achievements of kind flag: The Forge Awakened (5), Forge Champion (30), First at the Forge
  (30). `/event award <id>` on test servers only.
- **Message of the day:** an event's own `motd` (events.json) while it runs: the login line in the
  chat ("Welcome to Strings! The Forge Awakens is on until Sunday night: see the weekend
  scoreboard and the event guide on the website.") and `GET /api/status`; the server's own
  otherwise. In Portuguese in the client.
- **Site:** a banner on the home page with the event, a countdown ("Começa em 2 dias 7 h",
  "Acontecendo agora · termina em ...", "Encerrado · veja os campeões"), the guide and the
  scoreboard; `docs/launch/2026-11-11_anuncio_forja_desperta.md` has the Discord, reminder,
  short post and results texts.
- **Tests:** events (awarded only after the end, top 3 and the earliest victory, online and saved,
  GM left out, once; the took-part achievement; the message of the day; Portuguese), achievements,
  ranking, lang; the home page against a scratch server, desktop and phone width.

