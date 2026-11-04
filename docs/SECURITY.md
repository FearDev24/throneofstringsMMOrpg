# Security

## Layer 1: accounts (every server)
- **Reserved names:**
  - No one can register an account called `admin`, `adm…`, `dev`, `gm`, `gm_…`, `god`, `root`,
    `staff`, `support`, `mod`, `owner`, `system`, `tutor`…, nor the name of any GM account.
  - A character's name may not start with a staff title (`GM `, `Adm `, `Admin`, `God `,
    `Game Master`, `Staff `, `Support `, `Tutor `), so nobody can pose as staff.
- **Login lockouts:**
  - Wrong passwords are counted per account and per network address, and the count survives
    reconnecting.
  - 5 failures lock logins for 1 minute, 10 for 5 minutes, 15 for 1 hour.
  - While locked, even the right password is refused.
- **Audit log:** `<data dir>/security/gm_audit.log` records, with time and address:
  - every login to a GM account;
  - every failed login on a GM account;
  - every GM unlock, failed or not;
  - every computer authorized;
  - every GM command.
- **Passwords:** PBKDF2-HMAC-SHA256 with a random salt per account. They are never stored in
  plain text.
- **Website (docs/WEBSITE.md):**
  - Website logins share the lockouts above.
  - Password resets by e-mail go only to a confirmed address and are **never** offered to GM
    or staff accounts. A refused attempt is written to the audit log.

## Deleting a character (D-112)
- **From the character list:** "Excluir" under the list opens a panel in place of "Criar
  personagem". It says what is lost (the character, its items, gold, bank and progress) and what
  stays on the account (Spools, Premium, Store cosmetics). The player types the character's name
  and the **account password**. The password field is emptied as soon as it is sent.
- **The server decides** (`server/scripts/auth/character_deletion.gd`, message
  `C_DELETE_CHAR`). The password is checked like a login, with the same lockouts and failure
  count, and only the account's own characters can be deleted.
- **Refused while** the character is in the game, leads a guild, has market offers, or has market
  deliveries waiting. The player settles those first, so nothing is lost on the way.
- **Cleaned up:** the guild membership and any guild invites to the character. Friend lists show
  a deleted friend as gone, and a bank transfer to it fails as for a name that never existed.
- **Archived for 30 days** (`deleted_characters/<name>`): the name stays held, and the team can
  bring the character back with the GM command `/restorechar <name>` (if the name is still free
  and the account has a free slot). After 30 days the name can be taken again. GM accounts write
  every deletion to the audit log.

## Layer 2: the GM account (Adm Leo)
A GM account's password alone gives **no** power. Powers are unlocked in game with **two
things only the owner has**:
1. **An authorized computer.**
   - The first time, the game makes an RSA-2048 key pair on that computer.
   - The private key never leaves it. It is saved in `user://gm_device.json`, encrypted with
     AES-256 under a key derived from the owner's passphrase (PBKDF2, 60,000 rounds).
   - The server keeps only the **public** key.
   - To unlock, the server sends a random one-time challenge and the computer signs it. Nothing
     secret crosses the network, and a captured unlock cannot be replayed.
2. **The phone code (TOTP, RFC 6238).** A 6-digit code from an authenticator app (Google
   Authenticator, Authy, Microsoft Authenticator…). Each code works **once**.

- **Authorizing a new computer:** needs the phone code, or the **12 recovery words**.
  - The words are 132 bits of randomness from our own list of 2048 words, like a wallet seed.
  - The server keeps only a hash of them.
  - Up to 5 computers.
- **Failed unlocks:** 3 failures lock GM unlocks for 15 minutes, 6 for 1 hour, 9 for 24 hours.
- **Where the secrets live:** `<data dir>/security/gm.json` on the server machine holds the GM
  list, the phone secret, the hash of the words and the public keys. It is never in the
  repository.

### One owner
- **The owner's secrets:** the phone secret and the 12 recovery words belong to the OWNER account
  (`admin`, the owner's Adm Leo) and to no one else. They were made once. **No setup program
  exists on the computer any more.** Nothing can mint GM accounts or secrets.
- **The owner tab** of the GM panel is shown and accepted only for the owner's unlocked session
  (authorized computer + phone code; the server checks every request). There the owner can:
  - **give GM to a character by name**, for 1 hour, 6 hours, 1 day, 7 days or 30 days, with a
    FRESH phone code;
  - see the active GMs and the time left, and revoke them at once;
  - see and remove the authorized computers;
  - **replace the phone key and the 12 words**, with the current code OR the words. The new ones
    are shown once, on screen only. They are never logged or stored in clear.
- **Granted GMs:**
  - They get the usual powers until the time ends, and see their GM button without the secret
    command.
  - They never see or use the owner tab, and cannot grant anyone.
  - Their powers end on their own, checked every 5 seconds.
- **Audit:** every grant, revoke, rotation and refused request goes to the audit log.
- **Wrong codes:** when a code fails only because the phone's clock is off, the audit says so.
- **The limit:** whoever controls the server machine (its files) controls everything. Protect it
  with a Windows password, no shared use, and later a dedicated server. A new server gets the
  owner by copying `security/gm.json` from the old one.

### Hidden GM button
- The GM button and the Menu entry are hidden for everyone, even the GM account, until the owner
  types the secret command in chat.
- The command never goes to the server and never shows in chat. For any other account nothing
  happens.
- The client keeps only its SHA-256. The owner can change it in GM Panel > Poderes; the new one is
  saved as a hash on that computer.
- It only keeps GM things out of players' sight. The protection is still the unlock above.

### Everyday use
1. Type the secret command in chat. The GM button appears.
2. GM → passphrase + phone code → Desbloquear.
3. GM panel → **Dono** tab for the owner tools.

### Tests (Claude)
- Automated tests and in-game checks run on **throw-away** servers started with
  `--gm-insecure-test`. There the accounts in `admin_accounts` are GMs at login, as before.
- The owner's real server never uses that flag.
- Tests use test keys and test secrets only; the real ones never enter the project.
- Test clients are started with `--gm-keyfile=<scratch file>`, so they never touch the
  owner's key file (`user://gm_device.json`).

## Layer 3 (before the server goes public): pending
- Transport encryption (DTLS).
- Stronger password hashing (about 200k rounds).
- Optional 2FA for players.
- New-location login alerts.
- Encrypted backups.
