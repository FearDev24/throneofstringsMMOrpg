# Backups

| Kind | When | Where | Kept |
|---|---|---|---|
| Start-up | every time the server starts, so once a day with the daily server save (docs/RESTART.md) | `<data dir>_backups/<timestamp>/` | `backups_to_keep` (14 days) |
| Hourly | every `hourly_backup_minutes` (60) while running; everyone is saved first | `<data dir>_backups/hourly/<timestamp>/` | `hourly_backups_to_keep` (48 = 2 days) |

On the VM the data is in `/var/lib/strings`, so the backups are in `/var/lib/strings_backups/`.
Each backup is a full copy of the JSON data (accounts, characters, market, guilds, tickets,
security). A copy that could not be written completely is removed and logged as
`BACKUP FAILED` or `HOURLY BACKUP FAILED`. `--no-backup` turns off both kinds (tests,
scratch servers).

To restore one: stop the server (`sudo systemctl stop strings-server`), move
`/var/lib/strings` aside, copy the chosen backup folder to `/var/lib/strings`, run
`chown -R strings:strings /var/lib/strings`, then start the server.

Code: `server/scripts/persistence/backup_service.gd` and `PersistenceService.backup_dir`.
Tests: `tests/unit/test_backups.gd`.
