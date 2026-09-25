# Throne of Strings — Running a Local Server

## Start
```powershell
.\tools\run_server.ps1                          # UDP 7878, dev mode
.\tools\run_server.ps1 -Port 7900 -DataDir D:\fe4r_data
.\tools\run_server.ps1 -NoDev                   # disables admin commands
```
or directly:
```bash
godot --headless --path . -- --server [--port=7878] [--data-dir=PATH] [--no-dev] [--no-backup] [--quiet] [--iterations=N]
    [--max-clients=N] [--perf-log=PATH]
```
Settings live in `resources/data/server_config.json` (CLI flags override them).
- `--perf-log=PATH` writes one JSON line per second: tick cost (avg / p95 / max and per step),
  bytes and packets, real ENet wire bytes, players. `tools/load_test.gd` reads it
  (docs/PERFORMANCE.md).
- Area of interest and reconnect window: `aoi_half_w`, `aoi_half_h`, `aoi_margin`,
  `resume_window_ms` (docs/NETWORK_PROTOCOL.md).

- **Data** (accounts, characters): `data_dir` (default `user://server_data`, which on Windows is
  `%APPDATA%\Godot\app_userdata\Throne of Strings\server_data`). One JSON per record, atomic writes, `.bak` copy.
- **Backups**: on every start the data dir is copied to `<data_dir>_backups/<timestamp>/`
  (last `backups_to_keep` kept).
- **Logs**: console + `user://logs/server.log` (connect/disconnect, login, invalid actions
  (`anticheat`), loot of bosses, trades, persistence failures, stats every 5 min).
- The server refuses to start if `GameData.validate()` finds broken data references.

## Connecting clients
- Same PC: `127.0.0.1`. LAN phone: the PC's LAN IP (allow UDP 7878 in the firewall).
  Android emulator: `10.0.2.2`.
- `.\tools\run_client.ps1 -Server 192.168.0.10`
- Two players on one PC: `.\tools\run_two_clients.ps1` (server + two auto-logged windows).

## Admin / dev tools (dev_mode + account in `admin_accounts`: `admin`, `dev`)
Typed in chat:
| Command | Effect |
|---|---|
| `/help` | list |
| `/spawn <monster> [n]` | spawn monsters next to you |
| `/tp <map> [x y]`, `/tpto <player>` | teleport |
| `/give <item> [n]`, `/gold <n>` | items / gold |
| `/xp <n>`, `/level <n>`, `/skill <skill> <level>` | progression |
| `/heal`, `/mana`, `/stamina <min>` | vitals |
| `/resetanalyzer` | reset Hunt Analyzer |
| `/offline <minutes>` | simulate extra offline minutes on the next login (offline training/stamina) |
| `/respawn`, `/spawninfo` | force respawns / inspect spawn slots |
| `/freeze` | toggle monster AI |
| `/net`, `/who` | server diagnostics (sessions, players, monsters, tick cost) |
| `/partytest <player>` | form a party instantly |
Client: **F3** or Menu → Debug overlay (FPS, ping, entities, position, bandwidth).

## Stopping
Close the process (Ctrl+C). Characters are saved on logout, level up, quest completion, death and
every 60 s (`autosave_interval_ms`); a hard kill loses at most the last autosave interval of
progress for characters still online.
