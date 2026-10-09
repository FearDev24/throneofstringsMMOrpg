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

## Restoring

```bash
sudo strings-restore --list                # the backups, newest first
sudo strings-restore /var/lib/strings_backups/hourly/2026-10-09T01-59-55
```

`deploy/strings-restore.sh` stops the server, moves the current data aside to
`/var/lib/strings.before-restore-<time>` (nothing is deleted), copies the backup in, fixes the
owner and starts the server. To undo a restore, restore that `before-restore` folder.
Anything played after the backup was made is lost, so prefer the newest backup taken before
the problem.

**Drill (2026-10-09, on the VM, on a copy):**

1. Copied the newest hourly backup to `/tmp/strings-drill`.
2. Deleted a character from a "damaged" copy.
3. Ran the restore with `DATA` and `SERVICE=` pointing at the copy. The character came back,
   the damaged data was kept aside, and all JSON files parsed.
4. Started a second server on other ports with the restored data. It loaded the 14 maps and
   answered `/api/status`.

The real server was not touched. Repeat this drill after big changes to the save format.

Code: `server/scripts/persistence/backup_service.gd` and `PersistenceService.backup_dir`.
Tests: `tests/unit/test_backups.gd`.
