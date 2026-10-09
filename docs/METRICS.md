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
| `death` | dies | `by` (killer) |
| `suspect` | BotWatch flag (docs/ANTICHEAT.md) | `why` |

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
