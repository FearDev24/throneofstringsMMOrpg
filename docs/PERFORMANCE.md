# Strings — Performance

How the game is measured under load, and what was changed to keep it smooth with many
players and on weak phones (branch `cloud/netperf`, D-043).

## 1. How it is measured — `tools/load_test.gd`
```bash
tools/load_test.sh before|after [secs]      # 10, 50 and 100 bots + a rendering client (xvfb)
godot --headless --path . --script res://tools/load_test.gd -- --bots=50 --secs=30 [--client] [--out=x.json]
python3 tools/perf_table.py before after     # the tables below
```
- The coordinator writes N level-30 characters (all four vocations) straight into a throw-away
  data dir, spread over **Greenwood** (96×64, the largest hunting map), plus an `Observer` in the
  middle. Then it starts the **real server process** with `--perf-log` and `--max-clients`.
- **Bots** are the integration test's `TestBot` (real `ClientNet` + `ClientState` over ENet). They
  run in worker processes of 25 bots each, because one GDScript process cannot decode the traffic
  of 100 clients. Each bot acts every 0.4–1.2 s:
  - 45 %: walks in bursts (8 directions);
  - 27 %: targets the nearest monster within 8 tiles (Chase mode);
  - 18 %: casts a random spell of its vocation;
  - 10 %: tap-to-walk up to 8 tiles away;
  - it also pings every 2 s.
  The server validates every intent as in production.
- **Observer**: with `--client`, a real rendering client (`--perf-log`, 1280×720, Mesa llvmpipe
  under xvfb) logs in as the Observer and stands among the bots.
- **Window**: after login and a warm-up, 30 s are measured. The server samples every tick
  (`server/scripts/core/perf_monitor.gd`), the client every frame (`client/scripts/debug/perf_probe.gd`),
  and the bots count what they receive (`ClientNet.bytes_by_type`).
- **Machine**: everything runs on one 4-core cloud VM with software rendering, so the client FPS
  numbers are only good for comparing runs with each other. Wire bytes are what ENet really sent,
  after range-coder compression. Payload bytes are the `var_to_bytes` size before compression.

Raw results: `docs/performance/<before|after>_<N>.json`.

## 2. Before (cloud/integration, protocol v1)
The first measurement, committed before any change (commit `7db90fe`).
| metric | before 10 | before 50 | before 100 |
|---|---|---|---|
| server tick avg (ms) | 2.1 | 8.7 | 26.0 |
| server tick p95 (ms) | 5.8 | 17.9 | 44.3 |
| server tick max (ms) | 12.2 | 26.3 | 64.6 |
| server out, real ENet wire (KB/s) | 72.8 | 763 | 2824 |
| per client in, payload (KB/s) | 17.1 | 41.0 | 78.0 |
| entities known per client | 42.8 | 92.4 | 142 |
| RTT median / p95 (ms) | 10.0 / 18.0 | 15.0 / 21.0 | 17.0 / 40.0 |
| client FPS avg / min | 23.5 / 19.0 | 17.7 / 14.9 | 13.2 / 10.5 |
| client worst frame (ms) | 61.9 | 128 | 143 |
| client entity views | 45.8 | 87.3 | 139 |
| client FX nodes | 11.0 | 18.8 | 34.4 |

- With 100 players on one map, the 50 ms tick budget is exceeded: the p95 is 44 ms and the worst
  tick is 65 ms.
- `ent_upd` is 84 % of what a client receives (66 of 78 KB/s). Every step of every creature
  resends its full state (name, sprite, level, vocation...) to every player on the map.
- Traffic grows with the square of the players on a map: 2.8 MB/s of real wire traffic at 100.

## 3. After (cloud/netperf, protocol v2)
Same tool, same map, same seed, 30 s windows. `crowd100` = 100 bots all within 10 tiles of the
observer, where everyone sees everyone. Its "before" was measured on commit `7db90fe` in a
worktree.

| metric | before 10 | after 10 | before 50 | after 50 | before 100 | after 100 | before crowd100 | after crowd100 |
|---|---|---|---|---|---|---|---|---|
| server tick avg (ms) | 2.1 | 1.7 | 8.7 | 3.9 | 26.0 | 8.8 | 29.6 | 9.8 |
| server tick p95 (ms) | 5.8 | 4.2 | 17.9 | 8.0 | 44.3 | 14.8 | 56.4 | 16.9 |
| server tick max (ms) | 12.2 | 8.7 | 26.3 | 14.0 | 64.6 | 21.9 | 352 | 22.6 |
| server out, real ENet wire (KB/s) | 72.8 | 24.1 | 763 | 183 | 2824 | 511 | 3127 | 751 |
| per client in, payload (KB/s) | 17.1 | 4.8 | 41.0 | 8.2 | 78.0 | 12.7 | 83.1 | 19.7 |
| entities known per client | 42.8 | 32.6 | 92.4 | 53.0 | 142 | 73.8 | 138 | 104 |
| RTT median / p95 (ms) | 10.0 / 18.0 | 10.0 / 17.0 | 15.0 / 21.0 | 10.0 / 18.0 | 17.0 / 40.0 | 17.0 / 26.0 | 18.0 / 66.0 | 15.0 / 30.0 |
| client FPS avg / min | 23.5 / 19.0 | 26.1 / 24.0 | 17.7 / 14.9 | 24.0 / 19.2 | 13.2 / 10.5 | 20.4 / 16.9 | 10.2 / 8.8 | 18.2 / 15.4 |
| client worst frame (ms) | 61.9 | 68.3 | 128 | 77.4 | 143 | 140 | 149 | 91.4 |
| client entity views | 45.8 | 43.1 | 87.3 | 77.8 | 139 | 123 | 136 | 133 |
| client FX nodes | 11.0 | 7.9 | 18.8 | 9.9 | 34.4 | 14.6 | 47.4 | 35.7 |

- **Server**: at 100 players the average tick fell from 26 to 8.8 ms, and the worst tick from 65 to
  22 ms. The worst tick is now well inside the 50 ms budget, where before even the p95 nearly filled
  it. In the crowd, a 352 ms stall before becomes 23 ms after.
- **Bandwidth**: a client receives 12.7 KB/s instead of 78 (–84 %). The server sends 0.5 MB/s
  of real wire traffic instead of 2.8 at 100 players, and 0.75 instead of 3.1 in the crowd.
- **Client**: +55 % FPS with 100 players around (13.2 → 20.4), +78 % in the crowd (10.2 → 18.2),
  and the minimum FPS goes up as much. Draw calls on Greenwood: ~776 → ~198 per frame.
- Profile of a 100-player tick after the change (`server_tick_steps_us` in `after_100.json`):
  replication ~6 ms, players (movement / pathfinding) ~1 ms, monster AI ~0.2–0.9 ms, combat ~0.6 ms.

## 4. What changed
### Server
| change | where | effect |
|---|---|---|
| Area of interest: a box of 37×28 tiles around each character (screen + largest minimap), grid-snapped, with a 3-tile hysteresis margin; target / follow / heal target always sent; fx only to who can see them | `server/scripts/world/interest_service.gd` | fewer entities and effects per client |
| Protocol v2: only changed fields in `ent_upd` and `self` (v1 still served) | same, `shared/protocol/proto.gd` | ent_upd 66 → ~9 KB/s per client |
| One delta per entity and tick for every client (shared "last broadcast" base, per-client exceptions only after snapshots) | same | no per-client copies |
| Packets queued on the ENet peer and flushed after each poll / tick (was one datagram per `put_packet`, ~15× slower); fx encoded once | `server/scripts/network/server_net.gd` | replication 18 → 6 ms at 100 players |
| Skill summary of `self` cached until the skills change | `skill_progression_service.gd` | `self` payloads cheaper |
| Monster AI builds the occupied-tile list only when it recomputes a path (same list, same paths) | `monster_ai_service.gd`, `world_service.step_toward` | AI cost in crowds |
| Per-step tick profile and per-second perf log (`--perf-log`), `--max-clients` | `perf_monitor.gd`, `server_main.gd` | measurement |

### Client
| change | where |
|---|---|
| Terrain borders packed into one atlas per map, cut into 16×16-tile culled blocks: pixel-identical (`tools/check_border_batch.gd`), ~580 fewer draw calls | `client/scripts/world/border_batch.gd` |
| Remote movement glides over the cadence the server really steps at (whole ticks; measured gap for monsters) and keeps its speed when a step comes early, instead of walking and stopping on every tile | `entity_view.gd` |
| Optional local prediction for the own character, reconciled with every server position (max 2 steps ahead, rollback, no jitter while blocked) | `move_predictor.gd`, `world_view.gd` |
| Views far off screen stop animating. Effects that start off screen create no nodes. At most 8 short effect lights. Footstep dust drawn by one node, only on screen | `world_view.gd`, `entity_view.gd` |
| Partial updates merged into the state mirror; fallback to v1 on an old server | `client_state.gd`, `game_client.gd` |

### Robustness
- **Reconnect**: after a network drop, the Hunt Analyzer, cooldowns, buffs, heals over time and
  target come back if the character enters again within 2 minutes (`resume_service.gd`). The client
  resends the direction still held.
- **Kicks**: a kicked client receives the reason (its connection closes 150 ms after the kick).
- **Tests**: `tests/unit/test_net_robustness.gd` sends oversized, undecodable, non-Dictionary,
  object-carrying, flooded, pre-handshake, badly typed and deeply nested packets over a real
  ENet connection. The rate limits and validation hold.

## 5. Proof of smooth movement
`docs/performance/shots/`: 16 real screenshots, 100 ms apart, of the rendering client standing
among 12 bots under xvfb (`tools/load_test.gd --bots=12 --spread=6 --client --shots=...`). The
strip and the GIF (`smooth_walk_strip.png`, `smooth_walk.gif`, made with `tools/anim_strip.py`)
show the bots gliding tile to tile at an even pace.

## 6. Launch check (2026-10-22): 100 players, with and without DTLS
Same tool, 100 bots on the Greenwood, 30 s window, on the development PC (faster than the
ARM VM). Command: `tools/load_test.gd -- --bots=100 --secs=30 [--dtls]`.
Results: `docs/performance/launch_100_plain.json` and `launch_100_dtls.json`.

| | plain port | DTLS (D-096) |
|---|---|---|
| server tick, average | 6.1 ms | 6.3 ms |
| server tick, p95 | 9.8 ms | 9.8 ms |
| server tick, worst | 23 ms | 18 ms |
| network poll, average | 0.92 ms | 1.34 ms |
| server wire out | 538 kbps | 554 kbps (+3 %) |
| per client in | 13.4 kbps | 13.9 kbps |
| round trip, p95 | 35 ms | 34 ms |

- Encryption costs about 0.4 ms per poll and 3 % of the traffic at 100 players: far inside the
  50 ms tick.
- **Fix found by this check:** the load test's bots could no longer log in once
  `require_email_confirmation` became the default. Its server now runs with
  `--no-email-confirmation`, as the integration test already did.

## 7. Limits and risks
- One VM, software rendering: the FPS numbers are relative. A phone GPU gains most from the draw
  call reduction, which these numbers barely show.
- The area of interest is as big as the largest minimap, so nothing visible changes. On small maps
  it filters little. A smaller box (`aoi_half_w`/`aoi_half_h`) would save more, but the minimap
  would then show fewer dots.
- Prediction shows the own character up to 2 steps ahead of the server. A step the server refuses
  (a monster the client does not know about yet) glides back. HUD distances still use the server
  position.
- Replication is still GDScript work per client and per change (~2.6 µs each). Far beyond ~150
  players on one map, a spatial grid of clients would be the next step.
