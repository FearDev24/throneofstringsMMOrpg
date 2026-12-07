# AI-assisted development

## Project-specific workflow

The agent workflow for this MMORPG is constrained by the server-authoritative design:

1. read the master document and implementation status;
2. model a player action as a network intent;
3. implement or review the server-side validation and state transition;
4. keep client rendering and input as projections of server state;
5. add protocol, unit or integration coverage before calling the slice complete;
6. record limitations separately from passing evidence.

The useful engineering pattern here is not “generate a large feature”. It is short feedback loops around a real server process, two clients, persistence and reconnect behavior.

## Verified evidence — 2026-12-07

- tools/run_tests.ps1: 367 tests, 28,353 checks, 0 failed.
- tools/run_integration.ps1: 64 checks, 0 failed, with a real server process and two network clients.
- The integration path exercised movement sync, combat, loot, quests, party shared XP, dungeon/boss flow, reconnect, logout, server restart and persistence.
- The Godot process emitted 13 leaked ObjectDB objects and 3 resources in use at shutdown; this did not change the zero failed-check result and remains a cleanup item.

## Boundaries

The repository does not claim a hosted service, mobile-device validation, load capacity or production security review. Those require separate infrastructure and evidence.
