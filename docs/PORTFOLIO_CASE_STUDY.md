# Portfolio case study — Throne of Strings

## Problem

Build a top-down MMORPG vertical slice in Godot with multiplayer state, progression, combat,
inventory, party play and persistence while preventing the client from authoring game truth.

## Requirements and acceptance boundary

- server-authoritative validation for actions and state;
- shared protocol and data definitions for client/server compatibility;
- authentication, character flow, combat, loot, progression, party/shared XP and persistence;
- deterministic unit coverage plus a reproducible real-network path;
- honest separation between local evidence and production claims.

## Agent guidance and alternatives

The documented workflow was to turn each feature into a small slice, inspect the master
specification, implement the server transition, project it in the client and add a test before
moving on. The main alternative was client-authoritative gameplay; it was rejected because it
would weaken anti-cheat guarantees and create divergent state.

## Solution and evidence

The solution is split into `client/`, `server/`, `shared/`, JSON content under `resources/`,
headless test runners under `tests/` and local tools under `tools/`. Evidence includes protocol,
security, combat, progression, party, quest, inventory and UI tests, plus the local server
launcher and integration runner.

## Current validation

On 2026-12-07, the workspace runner executed 367 tests and 28,344 checks: 360 test cases passed.
The 7 failures were isolated to `test_net_robustness.gd`, whose raw ENet client remained
`CONNECTING` in the available Godot runtime. A real two-process integration run was attempted but
did not produce a stable client session. These facts replace an older stale claim of 0 failures.

## Human participation

The portfolio evidence shows specification, prioritization, architecture, acceptance criteria,
test review, security boundaries and documentation decisions. The agent-assisted workflow
accelerated implementation and investigation; it does not replace human ownership of scope,
review and release decisions.

## Limitations and next commit

The next safe increment is to reproduce the network harness on a host with stable local UDP
processes, capture each of the seven cases independently, and then rerun the two-client flow.
Cloud infrastructure, device QA, load capacity and production readiness remain unverified.
