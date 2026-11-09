# Play statistics

The public server writes one JSON line per event to `<data dir>/metrics/<day>.jsonl`
(`server/scripts/core/metrics_service.gd`). The goal is to see where new players stop playing.

**Anonymous:** accounts and characters appear only as 12-character hashes
(`MetricsService.anon`), and no names or e-mails are stored.

| Event | When | Extra fields |
|---|---|---|
| `char_created` | a character is made | `voc` |
| `enter` | enters the world | `first` (never logged out before) |
| `leave` | leaves the world | `min` (minutes this session), `why` |
| `level` | each level gained | |
| `death` | dies | `by` (killer), `map` (where it happened; before D-094 always the town) |
| `suspect` | BotWatch flag (docs/ANTICHEAT.md) | `why` |
| `boss_kill` | a boss dies (each player who hurt it) | `boss`, `group` |
| `quest_done` | a quest is turned in | `quest` |
| `hunt_task` | a hunting task is reported | `task` |
| `daily` | the daily chest is opened | `day` |
| `pass_mission` | a battle pass mission is completed (D-094) | `mission` |
| `pass_claim` | a pass reward is claimed | `reward`, `choice` |
| `cosmetic_unlock` | a cosmetic is unlocked from a token | `cosmetic`, `how` |
| `pet_unlock` | a pet is unlocked | `pet`, `how` (token, bestiary) |
| `market_sale` | a market offer is accepted | `item`, `n`, `price`, `pet_token` |
| `trade` | a player trade completes | `stacks`, `pet_tokens` |

Every event also carries `t` (unix time), `a`, `c`, `lvl`, `voc` and `map`.

## Report

```powershell
.\tools\collect_metrics.ps1
```

It downloads the folder read-only and writes `build\metrics\<date>\report.md`, which covers:

- new characters per day;
- median first-session length;
- how many come back;
- the level funnel (2, 5, 10, 20, 30, 50);
- where the players who never came back stopped (map and level);
- what kills most;
- bot alerts.

## Dashboard

`tools/metrics_dashboard.py <metrics folder> <out folder>` writes small CSV tables of totals only (no hashes): daily activity, the level funnel, the new systems per day, pass missions completed, pets and deaths by map. `tools/collect_metrics.ps1` runs it after the report (`build/metrics/<date>/dashboard/`); the tables feed the private dashboard artifact.

## Hunts per map (D-132)
`hunt`: one line per stay on a map where the character killed something: `map`, `min`, `kills`, `xp` (what the kills really gave) and `events` (the world events running). The report lists them per map, with and without an event, as XP per hour per character.
