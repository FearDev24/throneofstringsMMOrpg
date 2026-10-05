# Money: Gold, Platinum and Crystal Marks (D-060)

Money is an item, like in the classic MMOs. Code: `shared/util/coins.gd` (coin ids and values),
`server/scripts/inventory/inventory_service.gd` (`money`, `pay`, `add_money`, `give_money`,
`money_to_depot`), the banker in `server/scripts/npc/npc_service.gd` (`change`). Art:
`tools/art/coin_art.py`. Tests: `tests/unit/test_money.gd`.

| Coin | Worth | Look |
|---|---|---|
| **Gold Mark** | 1 gold | gold coin |
| **Platinum Mark** | 100 Gold Marks | silver-white coin |
| **Crystal Mark** | 100 Platinum Marks (10,000 gold) | a cut crystal, glowing (rarity rare + frost sparkles) |

- Coins live in the **backpack**: each stack takes a slot and holds up to **100** coins.
- The icon grows with the stack: one coin, a small pile (2-9), a big pile (10+)
  (`items.json → stack_icons`).
- The "gold" shown in the HUD, the shops and the forge is the value of the coins you carry.
- **Paying** (shops, forge, market, charms, the Hunters' Lodge) takes the smallest coins first and
  breaks a bigger coin only when needed; the change comes back as coins; what the coins do not
  cover comes from the bank balance. If the change does not
  fit in the backpack, the purchase is refused.
- **Receiving:** creatures drop **Gold Marks** in their corpse (loot them like any item). Shops,
  quests and lodge rewards pay in the fewest coins; if the backpack is full, the money goes to the
  **bank account**. Market sales and returned buy offers are paid into the **bank account**.
- **Banker Odile** (Hollowmere, in the depot house, town 42,29) changes coins: 100 Gold → 1
  Platinum, 1 Platinum → 100 Gold, 100 Platinum → 1 Crystal, 1 Crystal → 100 Platinum (x1 or all).
- **Bank account (D-061):** the banker keeps a balance per character: **Deposit** (an amount or
  all coins carried), **Withdraw** (as coins; they must fit), **Transfer** to another character,
  online or offline. When the coins carried are not enough, the balance pays the rest (shops,
  forge, lodge, charms, market). The balance shows in the backpack, the character window, shops,
  the forge and the market.
- **Using a coin (D-061):** select a coin stack in the backpack: a stack of 100 Gold or Platinum
  Marks shows **Change 100 > 1** (one coin of the next value); a Platinum or Crystal Mark shows
  **Break 1 > 100** (100 of the coin below).
- Coins cannot be sold on the market.
- **Old saves:** a character saved with "gold" on it gets that gold as coins when it enters the
  world (backpack, or depot when full).
