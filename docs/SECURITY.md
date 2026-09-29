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
- **One-time secrets:** there is ONE owner (the `admin` account). Their phone secret and 12
  recovery words are made once, by `tools/gm_setup --init`. Running it again refuses while an
  owner exists, so no program can mint GM secrets or accounts.
- **Every GM change needs the owner:** `--rotate` (new secrets), `--grant=<account>` (a new
  GM) and `--revoke-gm` ask for the owner's current phone code or 12 words, typed in the setup
  window.
- **Other GMs:**
  - They authorize their computer and unlock with the **owner's** phone code, so the owner
    approves every session.
  - The 12 words work only for the owner's own account.
- **Wrong codes:** when a code fails only because the phone's clock is off, the audit log says
  so (the code itself is never logged).
- **The limit:** whoever controls the server machine (its files) controls everything. Protect
  that machine: a Windows password, no shared use, and later a dedicated server.

### Hidden GM button
- The GM button and the Menu entry are hidden for everyone, even the GM account, until the owner
  types the secret command in chat.
- The command never goes to the server and never shows in chat. For any other account nothing
  happens.
- The client keeps only its SHA-256. The owner can change it in GM Panel > Poderes; the new one is
  saved as a hash on that computer.
- It only keeps GM things out of players' sight. The protection is still the unlock above.

### Owner's setup (once)
1. On the server machine, run `tools\gm_setup.ps1`, or the desktop shortcut
   "Throne of Strings - Configurar GM".
   - It shows the phone key and the 12 words **once**.
   - In the authenticator app, choose "Enter a setup key" and type the key.
   - Write the 12 words on paper and keep them offline.
2. In the game: log in as Adm Leo → **GM** → "Autorizar este computador":
   - give it a name and a passphrase (10+ characters);
   - enter the phone code.
3. After that, every session: **GM** → passphrase + phone code → powers unlocked.

### Managing computers
Use `tools\gm_setup.ps1` with one of these:
- `-Action list`: see the authorized computers.
- `-Action revoke -Id <id>`: remove one.
- `-Action revoke-all`: remove all of them.
- `-Action init`: new phone secret and new words, for example if the phone is lost.

The server re-reads the file on every GM request, so there is no restart.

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
