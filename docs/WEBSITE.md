# Website

The public site (Brazilian Portuguese) lives in `site/`. It offers:

- the client downloads;
- account sign-up;
- the server status;
- links to the wiki and the community.

It is static HTML/CSS/JS with no build step. Accounts are created by the game server itself
through a small HTTP API (`server/scripts/network/web_api.gd`). The site and the game use the
same rules, reserved names and persistence.

```
player's browser ──HTTPS──> Caddy (443) ──> /           site/             (static)
                                        ├─> /wiki/      wiki/             (static, build_wiki.py)
                                        └─> /api/*      127.0.0.1:8787    (WebApi in the game server)
game client ──────UDP 7878──────────────────────────────> game server (ENet)
```

## Website API (WebApi)

The API is off unless a port is given: `--http-port=8787`. The bind address defaults to
`127.0.0.1`; change it with `--http-bind=ADDR`. Settings live in `server_config.json`:
`http_port`, `http_bind`, `http_cors_origin` and `web_signups_per_hour`.

| Request | Answer |
|---|---|
| `GET /api/status` | `{"ok": true, "name", "online", "protocol", "motd"}` |
| `POST /api/register` `{"account", "password"}` | `201 {"ok": true, "account"}`, or `{"ok": false, "code", "text"}` with the in-game codes (`bad_account`, `bad_password`, `account_taken`, `server`) plus `rate_limited` and `bad_request` |

### Protections

- **Same rules as the game.** Both paths call `AuthService.create_account`: the same name
  rules, reserved staff names (docs/SECURITY.md) and PBKDF2 password hashing.
- **Sign-up limit:** 3 accounts per network address per hour (`web_signups_per_hour`).
- **Request limit:** 30 requests per minute per address.
- **Honeypot:** the form has a hidden `website` field. A request that fills it in is refused.
- **Size and timeout:** requests are limited to 8 KB. The server keeps at most 32 connections
  open and drops any that take longer than 5 s.
- **Trusted address:** `X-Forwarded-For` is read only when the connection comes from this
  machine, which means the proxy. The last entry is used. A remote client cannot fake its
  address.
- **HTTPS:** the API speaks plain HTTP. Keep it on `127.0.0.1` and let Caddy add HTTPS.
  Passwords must never cross the internet without TLS.

## Site settings (`site/config.js`)

- `serverAddress`: the address players type in the **Server** field of the login screen.
- `apiBase`: `/api` when Caddy serves the site and the API together.
- `downloads`: the client builds to offer.
- `wikiUrl`: where the wiki is published.
- `links`: community links (Discord, YouTube, Instagram). An empty link is hidden.

If a download file is missing, its button reads **"Em breve"**.

To host the site somewhere else (GitHub Pages, Netlify):

1. Set `apiBase` to the full API URL, for example `https://jogue.exemplo.com/api`.
2. Set `http_cors_origin` on the server to the site's origin.

## Client builds

Put the builds in `site/downloads/`. They are not committed; see the README there.

- **Android:** export the Android preset as a **signed release APK**. The "Android Release"
  preset exports an `.aab`, which is meant for the Play Store and cannot be installed directly.
  Save it as `strings-android.apk`.
- **Windows:** export "Windows Desktop", then zip the `.exe` and `.pck` together as
  `strings-windows.zip`.

The client's **Server** field defaults to `127.0.0.1`. Players type the public address shown on
the site.

## Deploying on a VPS (for example Oracle Cloud Always Free)

The examples use Ubuntu.

1. **Godot:** install Godot 4.7.1 for Linux in `/opt/godot/godot`. On ARM VMs, use the
   `linux.arm64` build.
2. **Code and data:**
   1. Clone the repository to `/opt/strings`.
   2. Run `godot --headless --path /opt/strings --import` once.
   3. Create the `strings` user and `/var/lib/strings` (the data directory), owned by
      `strings`.
3. **Server:**
   1. `sudo cp deploy/strings-server.service /etc/systemd/system/`
   2. `sudo systemctl enable --now strings-server`
   3. Change `server_name` and `motd` in `resources/data/server_config.json`.
   4. Never run a public server without `--no-dev`.
4. **Domain:** point a domain at the VM. A free DuckDNS subdomain works.
5. **Caddy:**
   1. Install Caddy.
   2. Copy `deploy/Caddyfile` to `/etc/caddy/Caddyfile`.
   3. Set `DOMAIN=jogue.exemplo.com` in `/etc/default/caddy`, or write the domain into the
      file.
   4. Run `sudo systemctl reload caddy`. HTTPS certificates are automatic.
6. **Firewall:** open **UDP 7878** (the game), **TCP 80 and 443** (the site) and TCP 22.
   - Open them both in the cloud's rules (on Oracle Cloud, the Security List) and on the VM
     (`iptables` or `ufw`).
   - Never expose 8787.
7. **Site:** edit `site/config.js` and upload the client builds to `site/downloads/`.

### Updating

1. `git pull`
2. `godot --headless --path /opt/strings --import`
3. `sudo systemctl restart strings-server`

The server does not save on SIGTERM yet; it relies on the 60 s autosave. Restart when nobody is
online, or right after an autosave.

To regenerate the wiki after data changes, run `python3 tools/wiki/build_wiki.py`.

## Tests

`tests/unit/test_web_api.gd` covers:

- sign-up, including logging in to the game with an account made on the site;
- the same rules as in game;
- both rate limits and the honeypot;
- HTTP parsing and the trusted-proxy address;
- one real request over TCP.
