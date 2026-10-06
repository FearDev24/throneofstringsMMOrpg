# Website

The public site (Brazilian Portuguese) lives in `site/`. It offers:

- the client downloads;
- account sign-up, with an e-mail address;
- a **Minha conta** page (`conta.html`): sign in, then a dashboard with the account name,
  e-mail (confirmed or not; it can be changed), account age in days, and each character's
  vocation, level, map, online state and last visit;
- e-mail confirmation and **Esqueci minha senha** (`senha.html`), through an e-mail service
  (see "E-mail" below);
- the server status;
- links to the wiki and the community.

The background art is a real map of the game, rendered by `tools/render_site_backdrop.gd`. To
make another one (it needs a window; on Linux use `xvfb-run`):

```bash
xvfb-run -a godot --rendering-driver opengl3 --path . --script res://tools/render_site_backdrop.gd -- \
    --map=greenwood --size=1536x864 --out=res://site/img/bg_greenwood.png
```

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
| `POST /api/register` `{"account", "password", "email"}` | `201 {"ok": true, "account"}`. The e-mail is required on the site; accounts made in game have none until added on the site |
| `POST /api/login` `{"account", "password"}` | `{"ok": true, "account", "token"}`. The token lasts 12 h and lives in memory only, so a server restart signs everyone out of the site |
| `GET /api/account` | Needs `Authorization: Bearer <token>`. Returns `{"ok": true, "account", "email", "created_at", "days", "max_characters", "characters": [{"name", "vocation", "vocation_name", "level", "map", "map_name", "created_at", "last_logout_at", "online"}]}` |
| `POST /api/account/email` `{"email", "password"}` | Needs the token and the current password. The new address starts unconfirmed and gets a confirmation e-mail. Returns `{"ok": true, "email", "email_verified"}` |
| `POST /api/account/email/resend` | Needs the token. Sends the confirmation e-mail again |
| `POST /api/logout` | Needs the token. Ends that site session |
| `POST /api/email/confirm` `{"account", "token"}` | The link in the confirmation e-mail. Returns `{"ok": true, "account", "email"}` |
| `POST /api/password/forgot` `{"account"}` | Always `{"ok": true}`. Sends a reset link only if the account has a confirmed e-mail |
| `POST /api/password/reset` `{"account", "token", "password"}` | The link in the reset e-mail. Returns `{"ok": true, "account"}` |

`GET /api/account` also returns `email_verified`.

Errors are `{"ok": false, "code", "text"}`. Codes are the in-game ones (`bad_account`,
`bad_password`, `account_taken`, `bad_login`, `server`) plus `bad_email`, `locked`, `auth`
(missing or expired token), `bad_token` (e-mail link invalid, used or expired),
`bad_password_check` (wrong current password), `already_confirmed`, `wait` (with `retry_in`
seconds), `rate_limited` and `bad_request`.

### Protections

- **Same rules as the game.** Both paths call `AuthService.create_account`: the same name
  rules, reserved staff names (docs/SECURITY.md) and PBKDF2 password hashing.
- **Same login lockouts as the game:** failures count per account and per address, and the
  count is shared between the game and the site. A GM account signing in on the site is
  written to the audit log. The dashboard is read-only and gives no GM powers.
- **Nothing secret in answers:** the dashboard never returns password data. E-mails are shown
  only to the signed-in owner.
- **Sign-up limit:** 3 accounts per network address per hour (`web_signups_per_hour`).
- **Request limit:** 30 requests per minute per address.
- **Honeypot:** the form has a hidden `website` field. A request that fills it in is refused.
- **Size and timeout:** requests are limited to 8 KB. The server keeps at most 32 connections
  open and drops any that take longer than 5 s.
- **Trusted address:** `X-Forwarded-For` is read only when the connection comes from this
  machine, which means the proxy. The last entry is used. A remote client cannot fake its
  address.
- **E-mail links:**
  - Each link carries a random 256-bit secret. The account keeps only its SHA-256, so a
    leaked data folder gives no working link.
  - Links work once. A newer link replaces the older one.
  - Confirmation links last 48 h, reset links 1 h.
  - The site removes the secret from the address bar as soon as it reads it.
- **Esqueci minha senha:**
  - The answer is always the same, so nobody can learn which accounts exist or have an e-mail.
  - Only a **confirmed** e-mail gets a link.
  - GM and staff accounts never get one; the refusal goes to the GM audit log. Their owner
    resets them on the server.
  - Limits: 5 requests per address per hour, and 1 e-mail per account every 2 minutes.
- **After a reset:** every site session of the account ends and its game connection is kicked.
- **Changing the e-mail** needs the current password, so a stolen site session cannot redirect
  password resets to another inbox. Each change waits 2 minutes after the last e-mail.
- **HTTPS:** the API speaks plain HTTP. Keep it on `127.0.0.1` and let Caddy add HTTPS.
  Passwords must never cross the internet without TLS.

## E-mail

Account e-mails are sent by `Mailer` (`server/scripts/network/mailer.gd`) through an e-mail
service's HTTP API, without blocking the game. The texts are in
`server/scripts/network/mail_text.gd`.

| `server_config.json` | Meaning |
|---|---|
| `mail_provider` | `log` (default), `brevo` or `resend` |
| `mail_from` | sender address, for example `no-reply@jogue.exemplo.com` |
| `mail_from_name` | sender name, `Strings` by default |
| `site_url` | public site address, used in the links (or `--site-url=` on the command line) |

- **The API key** goes in the `STRINGS_MAIL_API_KEY` environment variable, never in the
  repository. On the VPS, put `STRINGS_MAIL_API_KEY=...` in `/etc/strings/mail.env` (mode
  600, owned by root). The systemd unit reads that file.
- **`log` provider:** sends nothing. It writes each message, link included, to the server log.
  Use it for tests and local servers, and to try the flow before you have an e-mail service.
  A provider without a key or sender also falls back to `log`, with a warning in the log.

### Choosing a service (both have free plans)

- **Brevo** (`brevo`): 300 e-mails a day. Works **without your own domain**: you verify a
  single sender address (it can be a Gmail) under *Senders & IP*. Then create an API key under
  *SMTP & API → API keys*.
  - E-mails sent "from" a Gmail address through another service often land in spam. With your
    own domain, also authenticate it in Brevo (DKIM/DMARC records).
  - **Authorized IPs:** Brevo refuses API calls from unknown addresses (`401 unauthorized`,
    "unrecognised IP address"). Add the VM's public IP under
    <https://app.brevo.com/security/authorised_ips> (Settings → Security → Authorized IPs).
    Otherwise no e-mail leaves the server; the reason shows in `journalctl -u strings-server`.
  - Never paste the key in chats or screenshots. If it leaks, delete it in Brevo and make a
    new one.
- **Resend** (`resend`): 100 e-mails a day. Needs **a domain you control**, verified with DNS
  records (SPF/DKIM). A DuckDNS subdomain cannot take those records.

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
8. **E-mail:**
   1. Choose a service ("E-mail" above).
   2. Set `mail_provider`, `mail_from` and `site_url` in `resources/data/server_config.json`.
   3. Write the key to `/etc/strings/mail.env`:
      ```bash
      sudo mkdir -p /etc/strings
      echo 'STRINGS_MAIL_API_KEY=xkeysib-...' | sudo tee /etc/strings/mail.env
      sudo chmod 600 /etc/strings/mail.env
      ```
   4. Run `sudo systemctl restart strings-server`.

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
- one real request over TCP;
- login, the dashboard, token expiry and the shared lockouts;
- e-mail confirmation (links, expiry, resend, replacing an older link);
- changing the e-mail (password needed, new confirmation);
- password reset (confirmed e-mail only, same answer for every account, single-use and
  expiring links, sign-out everywhere, never for GM accounts);
- the HTTP requests built for Brevo and Resend.
