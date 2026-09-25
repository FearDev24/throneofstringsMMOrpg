# Throne of Strings — Performance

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
