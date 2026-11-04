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

## Off-VM copies (D-115)

The backups above all live on the VM. Once a day two more copies leave it:

| Copy | How | Where | Kept |
|---|---|---|---|
| Bucket | `strings-offsite.timer` (07:10 UTC) runs `strings-offsite`: the newest hourly backup, packed, **encrypted** (AES-256, key in `/etc/strings/backup.key`), checked to open again, then uploaded | Oracle Object Storage bucket (S3-compatible API, settings in `/etc/strings/offsite.env`) | a lifecycle rule on the bucket (30 days) |
| VM folder | the same archive | `/var/lib/strings_offsite/` (`last.json` = the last run) | 14 |
| Owner's PC | `tools\pull_offsite_backup.ps1`, a scheduled task (`tools\register_offsite_pull.ps1`) at 09:00 and at logon; checks the SHA-256 | `%USERPROFILE%\Documents\StringsBackups` | 30 |

- **The key exists in two places only:** `/etc/strings/backup.key` (root) and the owner's
  password manager. `sudo strings-offsite --init-key` creates it once and shows it once. Nobody
  else ever sees it, and it never goes in the repository, a chat or a ticket.
- **The bucket credentials** (a customer secret key) are written by the owner in
  `/etc/strings/offsite.env` (root, 600). The script hands the secret to curl on stdin, never on
  a command line.
- **Alerts:** the watchdog (docs/MONITORING.md) sends at most one alert a day when the copy is not
  set up, failed, was not uploaded, or did not run for 26 hours.
- **Restoring from a copy:**
  1. Put the archive on a machine with the key.
  2. Run `sudo strings-offsite --decrypt <archive> /tmp/restore [key file]`.
  3. Run `sudo strings-restore /tmp/restore/<backup>`.
- **Set-up (owner, once):**
  1. In the Oracle console, create the bucket (private) in the VM's region and note its
     namespace.
  2. Add a lifecycle rule that deletes objects after 30 days. Optionally, add a retention rule so
     nothing can be deleted for 14 days.
  3. Generate a customer secret key: Profile > Customer secret keys.
  4. On the VM, run `sudo strings-offsite --init-key`, then save the key.
  5. Write `/etc/strings/offsite.env`.
  6. Run `sudo strings-offsite --test`, then `sudo strings-offsite`.
  7. On the PC, run `.\tools\register_offsite_pull.ps1`.
- **Done 2026-11-04:** bucket `strings-backups` (namespace `gr0grcyi7sfm`, sa-saopaulo-1),
  lifecycle delete after 30 days, retention 14 days. The retention rule refuses to overwrite an
  object, so `--test` writes a new test object each time, a second run in the same hour does not
  upload again, and a refused upload prints Oracle's reason (e.g. `RetentionRuleViolation`). A
  new customer secret key took about 15 minutes to be accepted everywhere.
- **Tests:** `bash tools/test_offsite.sh` runs 16 checks in a scratch folder with a stand-in S3
  API (key, encryption, wrong key, the signed upload, a failed upload, the retention rule,
  keeping 14).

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
