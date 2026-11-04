# Store, Premium Time and sponsor rewards

Data: `resources/data/cash_shop.json`. Server: `server/scripts/shop/cash_shop_service.gd`.
Client: `client/scripts/ui/cash_shop_window.gd` (gold **Store** button, and Menu > Store & Premium).
Tests: `tests/unit/test_cash_shop.gd`.

## What Tibia does (the reference we looked at)

- **Tibia Coins** are bought with real money and spent in the in-game **Store**. Tibia also has
  transferable coins, which players trade for gold in the Market. That is how gold and money mix.
- **Premium Time** is a subscription. Free accounts are locked out of most of the game: whole
  islands and cities, promotion, many spells, the Market, houses, guild leadership, faster
  regeneration, more depot space and stamina bonus XP.
- **Store** categories include: Premium Time, XP boosts, prey wildcards, charm expansion,
  exercise (training) weapons with charges, mounts, outfits, house decorations, character
  services (name change, sex change, world transfer), instant reward access and blessings.
- XP boosts, blessings and charm expansion turn money into power. The free-versus-premium
  wall makes the free game feel like a demo.

**What we keep:** one store currency, Premium Time as a stackable timer, training weapons with
charges, cosmetics and character services.

**What we do not copy:** paywalled areas, vocations or spells; selling XP boosts, power or
better loot; trading money for gold. Strings stays fully playable for free.

## How it works now (beta)

- **Spools** (pt-BR "Carretéis") are the store currency. They belong to the account and are
  saved in the account document (`spools`, `premium_until`, `ads`).
- **Premium Time** stacks: buying more adds to the time left. While it lasts, the character
  gets:
  - +40 depot slots (`storage_bonus`);
  - a gold ★ before the name, seen by everyone (`prm` in the player state).

  It gives no extra XP, damage or loot.
- **Store products:**

  | Product | Price |
  |---|---|
  | Premium 7 days | 70 Spools |
  | Premium 30 days | 250 Spools |
  | Woven training weapon | 25 Spools |

  The woven training weapon has 1500 charges and trains 25% faster than a plain one. It comes
  as a sword, axe, club, bow or wand, but only in the skills the vocation can use. The server
  checks `allowed_for`.
  - **Also for gold (D-114, like Tibia's exercise weapons):** Master Oren sells the same woven
    weapons for **60,000 gold** (`items.json` price; never sold back), a gold sink for players who
    make a lot of gold (3 to 6 hours of hunting at levels 40 to 58, docs/ECONOMY.md). The plain
    ones stay at 250 gold. The daily chest gives one each week (docs/DAILY.md).
- **Free rewards ("sponsor break"):** the player watches a 15-second break and then picks one
  reward. The limit is 3 a day in total, plus a limit for each reward:

  | Reward | Per day |
  |---|---|
  | Woven training weapon | 2 |
  | 1 Spool | 1 |

  The server hands out a one-time token and pays only when the break really lasted (15 s
  minus 1.5 s of network slack). Finishing early is reported to anticheat. The day changes at
  00:00 UTC.
- In the beta the break shows our own message: a thank-you, the Discord invite and the Ideas
  button. **No real ad network yet.**
- **GM commands:**
  - `/spools <n> [player]` adds Spools (a negative number takes them away).
  - `/premium <hours> [player]` adds Premium Time.

## Open decisions (for the owner)

1. **What Premium should give.** Today it is only depot slots and the star. Ideas that keep it
   comfort, not power:
   - more market offers;
   - a second outfit colour set;
   - a shorter wait on the "logout block" after a fight;
   - more hunt-tracker history;
   - a free name change a year;
   - a premium-only cosmetic mount when mounts exist.
2. **Prices** in Spools (placeholders now), and how many Spools one real (R$) buys.
3. **Real-money purchase.** This needs a payment provider on the owner's account, for example
   Mercado Pago (Pix) or Stripe, plus Google Play Billing for the Android app (Play requires
   it for digital goods). The provider's webhook must credit Spools on the server; the
   client never credits them.
4. **A real ad network.** For example AdMob rewarded ads on Android. This needs the owner's
   AdMob account and a Godot Android plugin. On PC, keep the sponsor break.
5. **The currency name.** It is "Spools" / "Carretéis", a nod to the Weaver.
6. **The beta wipe at launch.** Should Spools from the beta carry over (e.g. as a thank-you
   bonus), or be reset with everything else?

## Store cosmetics (D-103, 2026-10-29)

- **PC client only.** The phone app opens the same window as "Premium & rewards": Premium and the
  free rewards, with no Store tab, no Cosmetics tab and no link to buy Spools (store rules).
  Cosmetics bought on PC work on the phone too.
- **The six** (prices approved by the owner, `cash_shop.json`, kind `cosmetic`):

  | Cosmetic | Spools |
  |---|---|
  | Ancestral Wolf (Lobo Ancestral) | 300 |
  | Forest Spirit (Espírito da Floresta) | 300 |
  | Phantom Sentinel (Sentinela Fantasma) | 350 |
  | Herald's Wings (Asas do Arauto, the large v1) | 450 |
  | Crimson Avatar (Avatar Carmesim, B) | 500 |
  | Guardian of the Strings (Guardião das Cordas, B) | 600 |
  | Cosmetic Collection (all six, kind `cosmetic_set`) | 2200 |

- The Collection costs its price or the sum of the singles still missing, whichever is less: no
  one pays twice for a cosmetic.
- **They belong to the account:** `cosmetics` {id: unix time} in the account document. Every
  character of the account owns them. Character rewards (pass wings) stay in the character save.
- **Window:**
  - a Cosmetics tab with a thumbnail, the price (or "Owned") and **Preview**, which opens the
    Outfit window's live preview on that cosmetic, even one not bought;
  - **Buy Spools** opens the account page of the website (`Fe4rConst.ACCOUNT_URL`).
- **Art:** `tools/art/store_cosmetics_art.py` copies the approved designs from
  `design/cosmetic_fx_v2` to `assets/cosmetics/` and writes their `cosmetics.json` entries
  (`source: store`).
- **Tests:**
  - `tests/unit/test_cash_shop.gd`;
  - in the real client, `tests/e2e/store_e2e.gd`. The `phone` phase shows the phone version
    with `CashShopWindow.phone_test`.

## Premium benefits (D-104, 2026-10-29)

The owner chose to follow Tibia's Premium here: **D-104 replaces the line above that excluded
XP boosts**, for Premium Time only. The Store still sells no damage, defence or loot.

| Benefit | Rule | Where |
|---|---|---|
| **+50% experience in the first 2 hours of a full stamina** | Stamina above 40 h (2400 of 2520 minutes) gives x1.5 only to Premium accounts. Free accounts get x1.0 there. The low (x0.5) and empty (x0) stamina rules apply to everyone. | `config_stamina.json`: `rested_threshold_minutes` 2400, `rested_premium_only`; `StaminaService.xp_multiplier` |
| **Offline training at the Training Statue** | Only Premium accounts may start it. | `config_training.json`: `offline_premium_only`; `OfflineTrainingService.start` |
| **+5% offline training progress** | It is kept with the training as `premium`, the Premium status when the training started, and counted at the next login. | `offline_premium_bonus` 0.05 |
| +40 depot slots, a gold star by the name | unchanged | |

**Tests:**
- `test_progression`:
  - the rested bonus with and without Premium, and its 2-hour edge;
  - the statue refusing a free account;
  - +5% total tries, measured.
- `test_party`: the rested share with Premium.
- The integration test grants `/premium 24` before training at the statue.
- `tests/e2e/premium_e2e.gd` in the real client, three phases:
  - **free:** the window and the refusal;
  - **prem:** logging out to train;
  - **back:** the training report.

## Buying Spools (D-106)

Spools are bought on the website's account page (`conta.html#carreteis`) through Mercado Pago
Checkout Pro. See docs/WEBSITE.md, "Buying Spools".

## Name change (D-113)
- **Where:** "Trocar nome" on the character list (PC client only, like the Store). It costs
  **250 Spools** from the account, set in `cash_shop.json` "rename" {price, cooldown_days}.
  A negative balance never pays.
- **Rules (server, `server/scripts/auth/character_rename.gd`):**
  - the new name follows the creation rules (length, letters, reserved staff names, blocked
    words, names taken or held);
  - one change every 30 days per character;
  - refused while the character is in the game (or can still resume its session), or has market
    offers or deliveries waiting.
- **What follows the character:** its record and account, its guild membership (rank kept) and
  the invites it sent or got, its market history, every account's friends and ignore lists (a
  rename never escapes an ignore), and a GM grant.
- **The old name** is held for 30 days, and only the same account can take it back. Every old
  name is kept in the record (`old_names`) and in `renamed_names/<name>`, for the team.
- Captures: `docs/decisoes/trocar_nome_painel.png`, `trocar_nome_feito.png`.
