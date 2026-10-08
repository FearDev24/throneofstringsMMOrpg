# Announced restarts

Updating the public server must never cost players their progress. So a restart is announced
first, players see a countdown, and the server saves everyone before it stops.

## What players see

- A banner at the top of the game view: **"The Weaver is coming to stitch the world"**, with the
  time left and a reminder to log out. It shows for a few seconds at the start, then again at
  2 minutes, 1 minute, 30 seconds and 10 seconds. It is never a window, so it never covers the
  fight and never takes clicks.
- The Weaver's golden threads weave across the whole interface (panels, bars, chat), and a
  stitched seam frames the game view. The view itself stays clear. The threads brighten at the
  reminders and stay bright in the last 10 seconds. On mobile, where the world fills the screen,
  they only run along the edges.
- A countdown box ("Restart in 2:59") at the corner of the map. It turns red and pulses in the
  last 30 seconds.
- Chat reminders, and a notice when the countdown starts. Older clients still get these.
- At zero: "The server is restarting for an update. Your progress was saved: come back in a
  minute." The player is taken back to the login screen; there is no reconnect loop.

## What the server does

`server/scripts/core/restart_service.gd` (`RestartService`):

1. `start(seconds)` sends `restart {left, reason}` to everyone in the world, and again to anyone
   who enters during the countdown.
2. At zero it saves every character (`save_all(true)`), sends everyone off with the message
   above, waits 2 s so the goodbyes reach the players, and then stops the process cleanly
   (`GameServer.quit_cb` → `ServerHost`). The exit code is 0, so systemd does not restart it by
   itself.
3. `cancel()` sends `left: -1`; clients hide the countdown.

It can be started in two ways:

- By a GM in chat: `/restart <minutes>` (default 3) or `/restart cancel`.
- By the update script, which writes `<data dir>/control/restart.json` (`{"seconds": 180}`, or
  `{"cancel": 1}`). The server looks for this file every second and removes it once read.

## The daily server save

Every day at 06:00 Brasília time (09:00 UTC; `--daily-save=09:00` in
`deploy/strings-server.service`), the server announces a 5-minute countdown by itself
(`daily_save_warning_s`). It uses reason `server_save`, so the texts say "Server save" and
"the Weaver stitches the world". At zero everyone is saved and sent off, and the server stops.
systemd starts it again (`Restart=always`), and the start-up backup makes the day's backup
(docs/BACKUPS.md). The daily save runs once a day, and only where `--daily-save` is given, so
local servers never do it.

## Updating the VM

`sudo strings-update` (`deploy/cloud-init.yaml`) pulls the deployed branch, then runs
`deploy/strings-update.sh` from the new code:

- **Players online:** it writes the request file, waits for the server to stop by itself (the
  countdown plus up to 1 minute), then starts the new version.
- **Nobody online:** it restarts right away.
- `--minutes=N` sets a longer countdown (1 to 30). `--now` skips it.

If the running server is a version without announced restarts, the wait times out and the
script restarts it anyway, so check that nobody is online before that first update.

Tests: `tests/unit/test_restart.gd`.
