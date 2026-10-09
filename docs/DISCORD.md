# Discord

- **Invite:** `Fe4rConst.DISCORD_URL`. It is the button on the login and lobby screens, and on
  the website (`site/config.js` `links.discord`).
- **Alerts for the developer:** a private channel's webhook in `/etc/strings/alert.env`
  (docs/MONITORING.md).
- **Announcements for players:** a public channel's webhook in `/etc/strings/announce.env`.

## Announcements (`server/scripts/core/announce_service.gd`)

```bash
# on the VM, root only:  /etc/strings/announce.env
STRINGS_ANNOUNCE_WEBHOOK=https://discord.com/api/webhooks/...
```

The server posts:

| When | Post |
|---|---|
| it starts with a new client release (remembered in `security/announce.json`) | ":thread: **Strings versão N** está no ar! Baixe…" |
| an update restart is announced (the daily server save is not posted) | ":warning: O servidor vai reiniciar em **N min**…" |
| a boss is defeated (the same boss at most every 30 min) | ":crossed_swords: **A**, **B** derrotaram **Boss**!" |
| a player reaches a level in `announce_levels` (25, 50, 75, 100) | ":star: **Name** (Voc) alcançou o **nível N**!" |
| a GM types `/discord <text>` | ":scroll: **GM:** text" |

Mentions are switched off (`allowed_mentions`), so no post can ping @everyone. Without the
webhook, posts only go to the server log. The server must be restarted after the file
changes (`sudo systemctl restart strings-server`, or the next update).

Tests: `tests/unit/test_announce.gd`. A real HTTP test against a fake webhook received all
three kinds of post.
