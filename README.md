# Strings

> **Original project developed with Vibe Coding.** The project has an online demonstrator at
> **[stringsmmo.duckdns.org](https://stringsmmo.duckdns.org/)**, a [public wiki](https://github.com/FearDev24/throneofstringsMMOrpg/wiki),
> and a documented [update history](CHANGELOG.md). It targets Android and Windows distribution.
> The architecture is client-server with an authoritative server: clients send intents and the
> server owns validation, combat, loot, party state and persistence. Development is assisted by
> Claude Code, OpenAI Codex and ChatGPT.

Mobile top-down MMORPG (Android, landscape) built with **Godot 4.7 / GDScript**.
Target-based combat in rounds, continuous hunts, skills that grow by use, training dummies,
offline training, stamina, parties with Shared Experience, a Hunt Analyzer, and an
**authoritative server**. The client only sends intents.

Public demo reference: [stringsmmo.duckdns.org](https://stringsmmo.duckdns.org/). The current
portfolio audit records the link as a public reference; it does not claim a live infrastructure
verification or production ownership.

> Master spec: `Fe4r_Codex_Documento_Mestre_v1_2.md`. Progress: `docs/IMPLEMENTATION_STATUS.md`.

## Requirements
- Godot **4.7.1** (console build for server/tests). Scripts look for it at
  `%USERPROFILE%\Desktop\godot\Godot_v4.7.1-stable_win64_console.exe`, or set `FE4R_GODOT`.
- For Android: Godot export templates 4.7.1, Android SDK and a JDK configured in Godot's editor settings (already set up on the dev machine).

## Quick start (Windows PowerShell, repository root)
```powershell
.\tools\run_server.ps1                 # authoritative server on UDP 7878
.\tools\run_client.ps1                 # client window: register / login / create character
.\tools\run_two_clients.ps1            # server + two auto-logged clients side by side
```
Manual equivalents:
```bash
godot --headless --path . -- --server --port=7878
godot --path . -- --client --host=127.0.0.1 --port=7878
```
Dev accounts `admin` and `dev` get admin chat commands in dev mode (`/help`).

**Map editor (PC):** `godot --path . res://editor/map_editor.tscn`, or the **Map Editor** button on the
login screen. Paint tiles, place portals, spawns, NPCs, decor and roofs, and test in game. See `docs/MAP_EDITOR.md`.

## Controls
| Action | Touch | Keyboard (desktop) |
|---|---|---|
| Move (8 directions; diagonals are 1.4× slower) | joystick bottom-left | WASD / arrows / numpad 8-4-6-2 |
| Move diagonally | joystick | **Q** ↖ **E** ↗ **Z** ↙ **C** ↘ / numpad 7-9-1-3 |
| Target nearest / next monster | **ATK** | Space / Tab |
| Target a creature, talk, loot, use | tap it or use the Battle List | — |
| Spells (6-slot bar) | purple buttons; empty "+" slot opens the Spellbook | 1–6 |
| Spellbook (all class spells, SET a slot) | MENU → Spellbook | B |
| Cast by incantation | type the words in chat (`ist pyra`, `vaen sio "Name`) | Enter, type, Enter |
| Health / mana potion | HP / MP | F1 / F2 |
| Quick loot nearby corpses | LOOT | F |
| Contextual use (talk/depot/train/rest/open) | USE | R |
| Stand / Chase | CHASE button | X |
| Stop attacking / following | STOP | Esc |
| Windows | MENU | I, K, J, H, P, M; F3 debug |
| Help & Codex (controls, spells, runes, elements, bestiary, tutorial) | MENU → Help & Codex | G, or the Help button |

New characters start with a short guided tutorial in Hollowmere (skippable) and get first-time
tips; see `docs/ONBOARDING.md`.

## Tests
```powershell
.\tools\run_tests.ps1          # 367 tests / 28,344 checks (7 network-harness failures)
.\tools\run_integration.ps1    # real server process + 2 network clients (requires a working Godot/UDP runtime)
```
See `docs/TESTING.md`.

The completed audit run recorded **367 tests / 28,353 checks** and **64 two-client integration
checks**, all passing in that controlled local run. A later constrained workspace rerun recorded
28,344 checks with 7 failures isolated to the raw ENet robustness harness, and could not establish
a stable two-process session. Both results are local evidence only; neither is a production, load,
device or hosted-service test. The earlier shutdown also recorded 13 leaked ObjectDB objects and
3 resources in use; resource cleanup remains a documented follow-up.

## Android
```powershell
.\tools\build_android.ps1      # -> build\android\fe4r-debug.apk (signed with the debug keystore)
```
See `docs/ANDROID_BUILD.md` (emulator: server address `10.0.2.2`).

## Layout
```
client/   rendering, input, UI, network client (sends intents only)
server/   authoritative simulation: services (combat, party, loot, ...), persistence, ENet
shared/   definitions, configs, protocol, grid utils (used by both)
resources/data/*.json   all content & balance      resources/maps/*.json   maps (ASCII + metadata)
assets/   art (final art in assets/<category>/, generated placeholders in assets/placeholders/)
tests/    unit + integration        tools/   dev tools & scripts        docs/   documentation
```
Docs: ARCHITECTURE · SERVER_ARCHITECTURE · DEPLOYMENT · CLOUD_INFRASTRUCTURE · NETWORK_PROTOCOL · NETWORK_TEST_PROCEDURE · DATA_FORMATS · CHARMS · MAP_EDITOR · TESTING · LOCAL_SERVER · ANDROID_BUILD · ART_STANDARD · ASSET_GUIDE · ASSET_TODO · DECISIONS · IMPLEMENTATION_STATUS · ONBOARDING · PORTFOLIO_CASE_STUDY.

## AI-assisted development — Vibe Coding

This repository is an individualized agent-assisted engineering case. The workflow turns the master specification into small, testable slices while preserving the authoritative-server boundary: the client sends intents and the server owns validation, combat, loot, party state and persistence.

The 2026-12-07 audit is recorded in `docs/AI_DEVELOPMENT.md`. The current workspace run executed 367 tests and 28,344 checks: 360 test cases passed and the 7 failures are isolated to the raw in-process ENet robustness harness, which remains `CONNECTING` under the available Godot 4.7.1 runtime. A separate two-process integration run was attempted but could not establish a stable client session in the current sandbox. These results do not claim device performance, production readiness or a published multiplayer service.
