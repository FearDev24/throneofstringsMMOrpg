# Strings — Testing

Every check below exercises real code paths. No mocks of game rules; the only substitutes are
an in-memory persistence backend and a controllable clock in unit tests.

## 1. Unit tests (in-process server, fake clock) — `tests/unit/`
```powershell
.\tools\run_tests.ps1              # all      .\tools\run_tests.ps1 -Filter party
```
The full `GameServer` (all services) runs with `tests/test_world.gd`: in-memory persistence,
fixed RNG seed, manual `tick(now_ms)` in 50 ms steps, fake sessions that capture every outgoing
message. Intents are sent through the real router (`handle_message`), exactly like the network.

| File | Covers |
|---|---|
| test_monsters | every monster: sheet of square frames + editable source, animation frames in the sheet, its own corpse, 7-element table, attack element, bestiary class, description, valid fields/abilities, boss flag and size, loot items with icons, at least one spawn, XP/damage curve, every biome map has its creatures, each new creature fights, dies into a named corpse and counts in the bestiary on the real server |
| test_data | data cross-references, content minimums, XP curve, BFS map connectivity (spawns, NPCs, objects, teleports reachable) |
| test_smoke | server boot, initial spawns, player enters |
| test_combat | target validation, PZ, auto-attack rounds by interval, Stand does not chase, Chase reaches, manual input overrides chase, server range + ammo consumption, kill → corpse/XP/skill/loot, loot owner window, monster chase, monsters stay out of PZ, respawn blocked near player and resumes, respawn timer, potions + supply tracking, analyzer math, player death, spells (damage/cooldown/mana/magic level/vocation), AoE, heal counts as party contribution |
| test_spells | every vocation has a kit with unique words, wave cone shape, beam blocked by trees + turns to target, cast by words + heal by name, level-locked words, heal over time, mana ward, Iron Bastion −35 %, taunt radius, conjure arrows, haste, Rally party buff, default spell bar |
| test_progression | exponential skill curve, vocation rates, correct skill trains / wrong one does not, no tries for invalid targets, magic level only from spent mana, shielding from blocking, dummy charges/ticks, cancel on move/spell, charges exhausted, offline rules (<10 min, 12 h cap, counter), full offline cycle, invalid offline requests, stamina multipliers/regen/drain, level-up vitals |
| test_party | invite/accept/decline/leave/kick/pass/disband, leader succession, party channel, 2/3 level rule (exact = valid, below = invalid), 30 vs 31 tiles, 120 s contribution window + automatic reactivation, battle-locked leader cannot enable, vocation bonuses, equal split + individual stamina, bonus threshold, shared kill to all members, damage-based XP without shared, follow (party only, manual cancel, map change), party list payload |
| test_items | every item has an icon (16x16, palette only, outline-only edges), a known rarity/fx and a source (shop, loot, quest, start kit, conjure); shops sell only common/uncommon and rare+ gear drops; balance curves per weapon family and armour slot; bow + arrow vs melee; value by level and rarity; every vocation has gear at most 25 levels apart up to the top; drop chances by rarity (legendaries only from bosses); gold per XP per creature; item sets valid, applying/unapplying on the real server (armor, shielding, speed, distance damage, mana regen, magic level), nothing from carried or refused pieces; item card lists set pieces and tiers |
| test_rpg | stacking/capacity, training charges, equipment rules (vocation, level, two-handed, ammo merge), shop buy/sell validation incl. range, NPC dialog, kill/collect/reach quests, depot storage, boss loot |
| test_audio | every file in resources/data/audio.json exists and loads, every sound id the AudioService uses is cataloged, every map has music + ambient beds (snow/desert overrides), footsteps per ground, unknown ids and missing files are skipped gracefully, anti-spam gap and voice pool, buses route to Master, volume/mute prefs round-trip without touching other prefs |
| test_animation | every spell/rune has an effect whose sheets exist, no vocation with two spells that look alike, element identity and tiers (fx_tint / fx_tier), palette-only effect colours, 8-frame vocation sheets with valid pose frames and no bob, mage frames 0-2 unchanged (hash) |
| test_netperf | area of interest enter/leave with hysteresis, the box follows the walker, snapshot = view + every object, heal target kept outside the box, fx only to who can see them, other maps hear nothing, v2 partial updates vs v1 full states, `null` for a removed field, silent when unchanged, partial `self`, version negotiation, `ClientState` merge, movement prediction (instant step, tick cadence, MAX_AHEAD, confirm, reconcile, rollback, blocked tile), reconnect resumes hunt/cooldowns/buffs/target, resume window expiry, a real logout starts over |
| test_net_robustness | over a REAL ENet connection: oversized packet kicks (and the client gets the reason), garbage / non-Dictionary / object-carrying packets dropped, flood kick after the rate limit, intents before the handshake or without a character, badly typed fields change nothing, deeply nested packet, reconnect after a drop resumes the session |
| test_charms | charms.json valid + every kind and sigil element + 16x16 palette-only icons, unlock spends points / twice / not enough, bind needs unlock + completed creature, one charm per creature and one creature per charm, removal gold by level (refused without gold, frees the charm, no refund), cheating (client-sent cost/points, bad types, huge/unknown ids, made-up messages, burst throttle, before entering the world), sigil damage and element modifier, proc rate over 3000 hits, sigil kill counts once, Fleetfoot, Mirror Ward, Last Breath + its rest, leeches, Scholar XP, Magpie gold, persistence incl. old and tampered saves |
| test_quests | every quest references real, reachable content (givers and targets placed, monsters spawn, items drop or are sold, `reach` spots walkable), balance, main chain is one line of 5-7 steps ending at a boss, a scripted player completes the main chain and every side quest through the real intents (walk_to, npc_talk, accept, kills, quick loot, turn-in), rewards granted once, daily cooldown, locked chain steps, talk range, deliver + restore of lost items, old saves |
| test_onboarding | onboarding data complete (guide, yard spawn, cap, vocation cards), new/old/damaged saves, the whole 7-step tutorial through real intents, steps cannot be faked or done out of order, skip/restart/tips saved, progress kept across logout via the real login flow, straw dummies never walk or start a fight |
| test_onboarding_hud | the real GameHud built in the Mobile (1280x720) and PC (1920x1080) layout: every tutorial/tip hint anchor is on screen in both, Menu and backpack anchors follow the open windows, tips show once and are reported, Skip needs a confirmation, client name rules agree with the server |
| test_security | PBKDF2 test vectors, no plaintext passwords, handshake/version, register→create→enter→logout→reload persistence, cannot enter another account's character, brute-force kick, logout blocked in battle, linger + reconnect, intents before login rejected, fake `deal_damage`/`give_gold` ignored, flood kick, server-controlled speed, admin commands restricted, atomic JSON backend with `.bak` recovery |

## 2. End-to-end integration (real processes, real network) — `tests/integration/`
```powershell
.\tools\run_integration.ps1                      # ~6 min
.\tools\run_integration.ps1 -External 127.0.0.1:7878
```
Starts the **real server executable** as a separate OS process (ENet/UDP, JSON files on disk),
then two headless clients built from the real `ClientNet` + `ClientState` play the master spec's
vertical slice: register, create characters with vocations, enter the city, move (verified from
the other client's view), talk to an NPC, buy supplies, equip, accept a quest, enter a hunt,
battle-list data, Stand/Chase, target, auto-attack rounds, spells, monster chase, damage taken,
potions, kills, XP, skill progress, corpse, quick loot, Hunt Analyzer (XP/h, supplies, balance),
respawn of a zone monster, quest completion, selling loot, depot storage, training dummy
(charges, skill, cancellation), offline training → logout → login → server-computed progress,
second client, party invite/accept/list, Shared XP enable → ACTIVE → **equal split verified**,
follow, Party Hunt Analyzer, cave, dungeon, 32×32 boss fight and loot, disconnect-while-in-battle
+ reconnection, charm unlock + bind, logout after battle lock, **server process restart** and persistence of level,
skills, gold, inventory, quests and charms.

Admin chat commands are used only for travel and levelling speed-ups; every result (damage,
XP, loot, skills, state) comes from the server and is observed by the clients.

## 2b. Real-client end-to-end scenarios — `tests/e2e/`
```powershell
godot --path . -- --client --windowed --pc --port=N --auto=dev:pw:Bram --e2e=res://tests/e2e/sanctum_e2e.gd --e2e-out=<dir> --e2e-phase=chain1
```
The real windowed client (`main` scene, `GameHud`) against a real server process on a scratch
data copy. A scenario (`E2EDriver`, debug builds only) plays through the HUD's own tap path
(`hud.on_tile_tapped`, what a mouse or finger tap calls), clicks window buttons with real mouse
events at their screen position (Accept, Turn in, Quests, Take all, Invite, Logout...) and waits
on what the server sends (quests, inventory, notices, read windows, lit objects), never on fixed
timers. It writes `result.json`, `e2e.log` and screenshots; exit code 0 = all checks passed.
GM chat commands are only for travel (`/goto`) and setups each scenario declares (`/level` on
old test saves, `/give` for a full backpack or the Fortress offerings); never quests, flags or
puzzle state.

`sanctum_e2e.gd` (Update 3.1.1) phases: `chain1` (Old Hesk to the Sanctum, failing cases, two
springs, one valve, Logout), `chain2` (new process: saved state is back, the rest of the three
puzzles, turn-in), `fullbag`, `party_lead` + `party_member` (two clients together) and
`fortress` (the Orc Fortress objects, regression).
`outfit_e2e.gd`: every outfit reached with the Set Outfit window's own arrows, worn through
Apply and confirmed in the net state (`of`); screenshots of the window and of the character walking
(declared setup: `/outfit all`).

## 3. Visual / device checks
- Real client window against the real server, with screenshots saved by the client itself:
  `godot --path . -- --client --port=7878 --auto=acc:pw:Name:mage --register --shot=out.png@5,quit@6`
- Scripted UI sessions: `--say="line@sec|line@sec"` sends chat lines at set times, including admin
  commands. Lines starting with `!` are dev actions:
  - `!inventory`, `!spellbook`: toggle a window;
  - `!target`: target the nearest monster;
  - `!tap x,y`: click at a point;
  - `!drag x1,y1>x2,y2`: a real mouse drag through Godot's input pipeline, which moves the OS cursor.
  All coordinates are window pixels, the same as in the `--shot` screenshots.
  Example: `--say="!inventory@3|!drag 346,238>640,318@4" --shot=a.png@5,quit@6`.
- Android: debug APK in the emulator with `dev_autologin.cfg` (see docs/ANDROID_BUILD.md) and
  `adb exec-out screencap`.

- Audio proof (Linux, xvfb, Dummy audio driver): `python3 tools/audio/audio_proof.py` plays a scripted session and
  writes the log of every sound played to `docs/audio/session_audio.log` (docs/AUDIO.md).
- Animation proof (Linux, xvfb): `python3 tools/anim_proof.py` records scripted real runs and writes
  frame strips + GIFs to `docs/art_screens/animations/` (docs/ANIMATION.md §6).
- Onboarding proof (Linux, xvfb): `python3 tools/onboarding_proof.py` — a brand-new account creates
  its character and plays the whole tutorial in the Mobile HUD and in the PC HUD, plus the first-time
  tips; screenshots in `docs/art_screens/onboarding/` (docs/ONBOARDING.md §7). Extra dev actions:
  `!tile x,y` / `!tile <anchor>`, `!type text`, `!gotit`; `!tap`, `!key`, `!type` also work before
  entering the game.
- The unit runner starts the tests on its first frame, so a test can build and lay out real UI.

## 4. Load test (docs/PERFORMANCE.md)
```bash
tools/load_test.sh after 30                    # 10 / 50 / 100 bots + crowd of 100, rendering client under xvfb
godot --headless --path . --script res://tools/load_test.gd -- --bots=50 --secs=30 [--client] [--spread=10]
python3 tools/perf_table.py before after
xvfb-run godot --path . --script res://tools/check_border_batch.gd   # batched borders are pixel-identical
```

## 5. Tools
- `tools/check_scripts.gd`: compiles every script (catches parse errors in files tests do not load).
- `tools/asset_report.gd`: regenerates docs/ASSET_TODO.md.
