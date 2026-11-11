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
| `GET /api/status` | `{"ok": true, "name", "online", "protocol", "motd"}`; `motd` is a running event's own (D-137). The home page shows the event from `/api/ranking` `event` as a banner with a countdown |
| `GET /api/ranking` | Public. `{"ok", "updated_at", "players", "level", "skills": {"sword", "axe", "club", "distance", "shielding", "magic"}, "bosses", "achievements"}`; each list is the top 50 as `{"rank", "name", "vocation", "vocation_name", "level", "value"}`. GM characters are left out; rebuilt at most every 5 minutes (`server/scripts/network/ranking.gd`). Shown on `ranking.html` and as a top 5 on the home page. `"event"` (D-136): the weekend scoreboard, `{}` when no event is running, ended in the last 7 days or starts in the next 14; else `{"id", "name", "name_pt", "start", "end", "active", "boss", "xp", "first"}`: `xp` = experience earned on the event's maps while it ran, `first` = the moment (unix) of each character's first victory over the event's boss, earliest first. `ranking.html#event` (opens there while an event runs) |
| `POST /api/register` `{"account", "password", "email"}` | `201 {"ok": true, "account"}`. The e-mail is required on the site; accounts made in game have none until added on the site |
| `POST /api/login` `{"account", "password"}` | `{"ok": true, "account", "token"}`. The token lasts 12 h and lives in memory only, so a server restart signs everyone out of the site |
| `GET /api/account` | Needs `Authorization: Bearer <token>`. Returns `{"ok": true, "account", "email", "created_at", "days", "max_characters", "characters": [{"name", "vocation", "vocation_name", "level", "map", "map_name", "created_at", "last_logout_at", "online"}]}` |
| `POST /api/account/email` `{"email", "password"}` | Needs the token and the current password. The new address starts unconfirmed and gets a confirmation e-mail. Returns `{"ok": true, "email", "email_verified"}` |
| `POST /api/account/email/resend` | Needs the token. Sends the confirmation e-mail again |
| `POST /api/logout` | Needs the token. Ends that site session |
| `POST /api/email/confirm` `{"account", "token"}` | The link in the confirmation e-mail. Returns `{"ok": true, "account", "email"}` |
| `POST /api/password/forgot` `{"account"}` | Always `{"ok": true}`. Sends a reset link only if the account has a confirmed e-mail |
| `POST /api/password/reset` `{"account", "token", "password"}` | The link in the reset e-mail. Returns `{"ok": true, "account"}` |
| `GET /api/spools/packs` | Public. `{"ok", "enabled", "packs": [{"id", "name", "spools", "bonus", "price"}]}` (D-106) |
| `POST /api/spools/checkout` `{"pack"}` | Needs the token. Saves a pending order and returns `{"ok", "order", "url"}`: Mercado Pago's payment page |
| `GET /api/spools/order?id=ORDER` | Needs the token. `{"ok", "order": {"id", "name", "spools", "amount", "status", ...}, "spools"}`. A pending order is also looked up on Mercado Pago |
| `POST /api/payments/mp` | Mercado Pago's notification. It only names a payment; the server reads it from Mercado Pago's API |
| `POST /api/payments/fake/approve` `{"order"}` | Dev servers with `--payments=fake` only: pays a pending order |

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

## Buying Spools (D-106)

Spools (Carretéis in Portuguese) are bought on **Minha conta** (`conta.html#carreteis`) and spent
in the PC client's Store. The game's "Buy Spools" button opens that page. Payment goes through
**Mercado Pago Checkout Pro through the Orders API** (`POST /v1/orders`; the older Preferences API
is being retired): Pix or card on Mercado Pago's own page, so the site never sees card data. Code: `server/scripts/shop/spool_payments.gd` (SpoolPayments), the routes in
`WebApi`, and `site/js/account.js`.

**Packs** (`cash_shop.json`, `spool_packs`; prices approved in docs/STORE_PRICING_PROPOSAL.md):

| Pack | Price | Spools |
|---|---|---|
| Punhado | R$ 4,90 | 100 |
| Carretel | R$ 9,90 | 210 (+5%) |
| Novelo | R$ 19,90 | 440 (+10%) |
| Fuso | R$ 49,90 | 1150 (+15%) |
| Tear | R$ 99,90 | 2400 (+20%) |

**Flow:**
1. The signed-in player picks a pack.
2. The server saves a pending order in the account document (`orders`) and creates a Mercado Pago
   order (`type: online`, `processing_mode: manual`):
   - the price comes from the server (`total_amount` and the item, as "9.90");
   - `external_reference` is `<account>-<order>`;
   - `config.online` sends the buyer back to `conta.html?compra=<order>` (`auto_return:
     approved`);
   - `X-Idempotency-Key` is our order id.

   The answer's `id` (`ORD...`) is kept in the order as `mp_order`.
3. The browser goes to the answer's `checkout_url` and pays.
4. Mercado Pago calls `/api/payments/mp` with `type=order` and `data.id`. The webhook is set up
   in Mercado Pago's panel; the Orders API has no `notification_url`. The server reads that
   order (`GET /v1/orders/{id}`) with its access token, then applies it:

   | Mercado Pago order | Ours |
   |---|---|
   | `processed`, BRL, `total_amount` equal to the pack's price and `total_paid_amount` covering it | paid: the Spools are credited **once**, and an online character is told and sees its new balance |
   | `refunded` / `charged_back` of a paid order | the Spools are taken back; already spent ones leave a negative balance until it is settled |
   | `failed` / `canceled` / `expired` | rejected / expired |
   | `created` / `action_required` | still pending (a Pix not paid yet) |

   A Mercado Pago order must be the one saved in our order (`mp_order`): another order pointing
   at the same reference is refused.
5. Back on `conta.html?compra=...`, the page asks `/api/spools/order` until the order settles. A
   pending order is also read from Mercado Pago, at most every 10 s, in case a notification was
   lost.

**Rules:**
- **The server is the only source of truth.** A notification's body is never trusted: only the
  order read back from the API counts. Its amount and currency must match ours.
- **At most 5 open orders per account.** Unpaid orders expire after 3 days. Each account keeps
  its newest 50.
- **The access token never leaves the VM.** It is the `STRINGS_MP_ACCESS_TOKEN` environment
  variable, never a file in the repository.
  - Optionally, `STRINGS_MP_WEBHOOK_SECRET` (the "assinatura secreta" of Mercado Pago's webhooks)
    makes the server check each notification's `x-signature` (HMAC-SHA256) too.
  - Without the token, buying is off and the site says so.
- **Test first:** use the application's test credentials, a test buyer and Mercado Pago's test
  cards (cardholder name APRO approves), then switch to the production credentials.

**Set-up on the VM (the owner does this; nobody else handles the credentials):**

1. In Mercado Pago, **Suas integrações**, create an application for **Checkout Pro** with
   **API de Orders**. Copy the access token: the test one first, the production one later.
2. On the VM:

   ```bash
   sudo install -m 600 -o root /dev/null /etc/strings/payments.env
   sudo nano /etc/strings/payments.env
   ```

   Add the line `STRINGS_MP_ACCESS_TOKEN=...`. Optionally add `STRINGS_MP_WEBHOOK_SECRET=...`.
3. `sudo strings-update`. It installs `deploy/strings-server.service`, which reads that file.
4. **Required:** in the application's **Webhooks**, for the test environment and later for
   production:
   - set the URL `https://stringsmmo.duckdns.org/api/payments/mp`;
   - choose the **Order (Mercado Pago)** event;
   - copy the secret signature into `STRINGS_MP_WEBHOOK_SECRET`.

   Without the webhook, an order is still found when the buyer comes back to the page, but not
   if they close it first.

`server_config.json` has `"payments_provider": "mercadopago"`. Local servers have no token, so
buying stays off there.

**Refunds and chargebacks (D-107):**
- **The page states the rules, and the buyer accepts them.** The rules box says that every refund
  or chargeback takes that purchase's Spools back, even ones already spent (the balance goes
  negative). It also says that with more than 2 of them, buying is locked and the account may be
  blocked.
  - "Comprar" stays off until "Li e concordo com as regras da compra" is ticked.
  - The server refuses a checkout without the current `rules` version
    (`SpoolPayments.RULES_VERSION`) and keeps that version in the order, as proof in a dispute.
  - Raise `RULES_VERSION`, and the `rules` sent by the page, whenever the rules text changes.
- **Every refund or chargeback is recorded** in the account (`refunds`: order, kind, Spools,
  amount, time):

  | Refunds on record | What happens |
  |---|---|
  | 2nd | a warning in game and on the page, and an entry in the GM audit log |
  | 3rd | buying Spools is locked (`buy_locked`); the checkout answers `buy_locked`; the GM audit log asks for a review |

  Blocking the account itself stays a team decision (the usual `/ban`).
- **GM `/buyunlock <account>`** lets the account buy again. The history stays, so the next refund
  locks it again.
- The page shows the refunds on record and the lock (`/api/account`: `refunds`, `buy_locked`,
  `rules_version`).
- **More protections (D-108):**
  - **Cosmetics held on a debt.** A refund that leaves the balance negative moves the Store
    cosmetics bought since that purchase was paid into `cosmetics_held`. Online characters lose
    them at once (`CosmeticService.apply`).
    - They come back when the balance is 0 or more (`SpoolPayments.restore_held`, from any gain
      of Spools).
    - A gain pays the debt off and never erases it. `CashShopService.add_spools` no longer clamps
      a negative balance to 0.
  - **First card purchase held for 2 hours.** The first card purchase of an account (any card
    type in `transactions.payments[].payment_method.type`) is `holding` with a `release_at`.
    - It is released while the player is online (`SpoolPayments.tick`, every 30 s, from
      WebApi.poll), or when the site asks (`/api/account`, `/api/spools/order`).
    - Pix and later card purchases arrive at once.
    - A refund of a held order gives nothing back but still counts.
  - **Staff alert.** Every refund or chargeback goes to `AnnounceService.post_staff`: the server
    log and the private Discord channel in `STRINGS_STAFF_WEBHOOK` (in
    `/etc/strings/announce.env`, never the players' channel).
  - **Terms of Use** (`site/termos.html`, version 2): account, conduct, beta, Spools, purchases,
    the 7-day withdrawal, refunds, privacy and contact. They are linked from every footer and
    from "Li e concordo", and `RULES_VERSION` is 2. **To be reviewed by a lawyer or
    accountant.**
- `conta.html` loads its CSS and JS with a version (`?v=...`). Raise it whenever they change, so
  a browser never mixes a new page with old scripts.

**Beta purchases and the launch bonus (D-109):**
- **Every purchase is recorded apart from the accounts,** in the `purchases` collection
  (`/var/lib/strings/purchases/<account>.json`):
  - the account name and its confirmed e-mail;
  - each paid order, with its Spools, amount, status, time and whether it was a test.

  `SpoolPayments.sync_ledger` runs on every order change. Entries are never removed; a refund
  only changes their status.
- **The launch bonus is +50%** (`LAUNCH_BONUS`) of the Spools bought with real money and kept.
  Refunded, charged-back and test purchases (`ORDTST`, or the fake provider) do not count.
- **The bonus is shown clearly:**
  - on Minha conta: a gold "Bônus de lançamento" box, "+N no lançamento" on every pack, and the
    account's own total ("você já comprou X: seu bônus será de +Y");
  - in the rules (version 3) and in the Terms (section 3, version 3);
  - in the game's Store, next to "Buy Spools".
- **At the official launch,** after the reset, run the GM command `/launchbonus grant`:
  - each ledger pays its bonus once (`bonus_given_at`), to the account with that name **and the
    same confirmed e-mail**;
  - accounts not made again yet, or taken by someone else, are listed;
  - run it again later for them.
  - `/purchases` (or `/launchbonus` with no argument) shows the totals first.
- **The launch reset must keep `purchases/`,** along with `security/`.

**Receipts by e-mail (D-111):**
- An approved purchase e-mails a receipt (`MailText.receipt_*`) to the account's **confirmed**
  e-mail, once per order (`receipt_at`): pack, Spools, amount, Pix or card, Brasília date and
  time, our order id, Mercado Pago's order id, and the version of the rules accepted with when.
  A first card purchase gets it on approval, with the 2-hour note; its release sends none.
- A refund or chargeback e-mails what was taken back, the balance and the refund count (with the
  warning at 2 and the lock at 3).
- Proof for the buyer, and for the team in a dispute. An unconfirmed e-mail gets nothing.
  Preview: `docs/decisoes/comprovante_email.jpg`.

**Testing locally:** start a dev server with `--payments=fake --http-port=8797`. Without
`--no-dev` the page shows "Aprovar pagamento de teste" after "Comprar", and nothing is charged.
`fake` is refused on a server started with `--no-dev`, as the public one is. Unit tests:
`tests/unit/test_spool_payments.gd`.

## Accounts need a confirmed e-mail

With `"require_email_confirmation": true` in `server_config.json` (the public server), an account
is only usable after its e-mail is confirmed:

- **Sign-up in the game or on the website (D-096).** The game asks for an e-mail too and sends
  the same confirmation link. Without the website API (no mailer), the game answers
  `register_on_site` with the site's address.
- **Game login** is refused with `email_unconfirmed` until the e-mail is confirmed.
- **Website login** of an unconfirmed account answers `403 email_unconfirmed`, with the masked
  address. With the right password it also sends the link again (once every 2 minutes), and
  gives no session.
- **Accounts with no e-mail at all** (made in game before the rule) may still sign in on the
  website to add one. They cannot play until it is confirmed.

The setting is off by default, so local and test servers keep in-game sign-up.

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

The builds are not committed (`build\` is ignored by git).

1. **Raise `Fe4rConst.CLIENT_BUILD` by one** (`shared/constants/fe4r_const.gd`) and commit it.
2. **Build:** `.\tools\build_release.ps1`. It exports "Android Debug" as
   `build\downloads\strings-android.apk` and "Windows Desktop" as `strings-windows.zip`
   (`Strings.exe` + `Strings.pck`). The "Android Release" preset exports an `.aab`, which is
   meant for the Play Store and cannot be installed directly.
3. **Upload:** `.\tools\upload_builds.ps1` copies both files to `/opt/strings/site/downloads/`.
4. **Then update the server** (`sudo strings-update`), so it starts announcing the new build.

Exported builds offer `Fe4rConst.PUBLIC_HOST` on the login screen; running from the editor
offers `127.0.0.1`.

### New version notice

Downloads also ask `/api/status` as soon as they open (build 7 on), so the notice shows before anyone logs in. Each client sends its release number (`CLIENT_BUILD`) in `hello`; clients without one are
build 1, the first public download. The server answers with the newest build it knows
(`hello_ok.build`, also in `/api/status` as `client_build`):

- **Older client:** the login and character screens show "A new version of Strings is available"
  with a **Download new version** button (`Fe4rConst.DOWNLOAD_URL`). Playing still works.
- **Public server:** `--require-latest-client` (in `deploy/strings-server.service`) refuses every client older than the server's own `CLIENT_BUILD`, so players must update to log in.
- **Too old to play:** a client below `min_client_build` (`server_config.json`, or
  `--min-client-build=N`; default 1) is refused with `error {code: "update"}` and only sees the
  download button. Raise it when a release changes the client in a way older ones cannot follow,
  such as new maps, items or messages. Older clients that do not know this code still show the
  server's text, which includes the link.

Upload the builds before updating the server. Otherwise players are told about a download that
is not there yet.

## Deploying on a VPS (for example Oracle Cloud Always Free)

`deploy/cloud-init.yaml` sets up an Ubuntu 22.04/24.04 VM. It works on Oracle's ARM Ampere A1
and on the AMD E2.1.Micro.

1. **Create the instance:**
   - Image: Ubuntu.
   - SSH: generate a key pair and download the private key.
   - Under *Advanced options → Management → Initialization script*, paste
     `deploy/cloud-init.yaml`.
   - On first boot it installs:
     - Caddy, git, and Godot 4.7.1 for the VM's CPU;
     - 2 GB of swap on machines with less than 2 GB of RAM;
     - the `strings` user and `/var/lib/strings` (game data);
     - the VM firewall rules (Oracle's Ubuntu images block everything but SSH);
     - a read-only GitHub deploy key in `/etc/strings/deploy_key`;
     - the `strings-install` and `strings-update` commands.
2. **Open the ports in the cloud's rules:** on Oracle Cloud, *Subnet → Default Security List →
   Add Ingress Rules*, source `0.0.0.0/0`: **UDP 7878 and 7879** (the game; 7879 is the
   encrypted login, D-096) and **TCP 80, 443** (the site
   and its certificate). Never expose 8787.
3. **Point the domain at the VM:** on DuckDNS, set the subdomain's IP to the VM's public IP.
   Also add that IP to Brevo's authorized IPs (see "E-mail").
4. **Finish the install:** SSH in (`ssh -i key.key ubuntu@<ip>`) and run `sudo strings-install`.
   It asks for:
   1. **GitHub access:** it prints the deploy key. Add it under *Repository → Settings → Deploy
      keys*, with write access **off**.
   2. **The branch** to deploy (`main` by default).
   3. **The domain.** It writes `/etc/caddy/Caddyfile` with it. Caddy's service does not read
      `/etc/default/caddy`, so the domain goes into the file itself.
   4. **The Brevo API key.** Typing is hidden, and the key is stored in `/etc/strings/mail.env`
      (mode 600).

   Then it imports the project, installs `deploy/strings-server.service` and starts everything.
   You can run it again at any time.
5. **Settings live in the repository:**
   - `resources/data/server_config.json`: `server_name`, `motd`, `site_url`, `mail_*`.
   - `site/config.js`: the address shown to players, downloads and links.
   - Change them, push, then update the VM.
6. **Client builds:** `.\tools\upload_builds.ps1` copies them to `/opt/strings/site/downloads/`
   (see "Client builds").

The service runs with `--no-dev`. Never run a public server without it.

Useful commands:

```bash
journalctl -u strings-server -f        # server log (logins, e-mails, errors)
sudo systemctl restart strings-server
sudo journalctl -u caddy -n 50         # HTTPS certificate problems
tail -f /var/log/cloud-init-output.log # first-boot set-up progress
```

### Encrypted login (DTLS, D-096)

The game also listens over DTLS on **UDP 7879** (the game port + 1). Logins and sign-ups go
there. On its first start the server makes its key and certificate in
`/var/lib/strings/security/dtls.key` and `dtls.crt`. The key never leaves the VM: no copies,
no backups elsewhere. The certificate is public, and the client pins it.

Turning it on is the owner's call, in this order:

1. **Open UDP 7879:**
   - on the VM: `sudo iptables -I INPUT -p udp --dport 7879 -j ACCEPT`, then save the rules
     as the other ports are saved;
   - in Oracle's Security List: the same ingress rule as 7878.
2. **Deploy the server** (`sudo strings-update`). The log shows
   `listening on UDP port 7878 and 7879 (DTLS)`.
3. **Bring the certificate into the repository** (public, safe to commit):
   `scp ubuntu@<ip>:/var/lib/strings/security/dtls.crt resources/security/public_server.crt`.
   The `strings` user owns it; copy it with `sudo cat` if the file mode blocks the copy.
4. **Raise `CLIENT_BUILD`**, build with `.\tools\build_release.ps1` (it refuses to build
   without that file), and upload with `.\tools\upload_builds.ps1`.
5. **Add `--require-secure-login`** to `ExecStart` in `deploy/strings-server.service` and update
   the VM. Older clients then only see "download the new version" (they already get it from
   `--require-latest-client`).

Never regenerate the key on its own. Deleting `dtls.key` makes a new one that the published
clients do not trust, and they cannot connect until a new release.

### Updating

Run `sudo strings-update`. It pulls the deployed branch, re-imports the project and restarts
the server and Caddy.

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
