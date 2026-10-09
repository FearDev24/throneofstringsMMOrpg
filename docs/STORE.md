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
- **Free rewards ("sponsor break"):** the player watches a 15-second break and then picks one
  reward. The limit is 5 a day in total, plus a limit for each reward:

  | Reward | Per day |
  |---|---|
  | 30 hours of Premium | 1 |
  | Woven training weapon | 2 |
  | 10 Spools | 2 |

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
