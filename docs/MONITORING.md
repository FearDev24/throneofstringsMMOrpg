# Server monitoring

`deploy/strings-watchdog.sh` runs on the VM every 5 minutes (`strings-watchdog.timer`, installed
by `strings-update`). It alerts the developer when:

- the game server is down (still down after 1 minute, so the daily save does not alert) or its
  API does not answer;
- `BACKUP FAILED` or `HOURLY BACKUP FAILED` shows up in the server log;
- `SCRIPT ERROR` shows up in the server log;
- the disk is 90 % full or more.

Each kind of alert is sent at most once an hour. Every alert is written to
`/var/log/strings-alerts.log`, and also sent to the places set in `/etc/strings/alert.env`
(root only, never in git):

```bash
STRINGS_ALERT_WEBHOOK=https://discord.com/api/webhooks/...   # a Discord channel's webhook
STRINGS_ALERT_EMAIL=dev@example.com                           # via Brevo (uses /etc/strings/mail.env)
```

Run `sudo strings-watchdog --test` to send a test alert.
