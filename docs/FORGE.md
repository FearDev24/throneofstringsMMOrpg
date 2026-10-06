# Weaver's Anvil — item tiers (D-056)

Strings' version of an exaltation forge. Data: `resources/data/forge.json`. Server:
`server/scripts/forge/forge_service.gd`. Shared rules: `shared/util/forge_rules.gd`. Client:
`client/scripts/ui/forge_window.gd`, the tier badge in `item_slot.gd`, the tier lines on the
item card in `item_tooltip.gd`. Tests: `tests/unit/test_forge.gd`.

## Where
The **Weaver's Anvil** stands in the smithy of Hollowmere (town 42,13), in front of Hilda. Stand
next to it and use it (or tap it) to open the window.

## Which items hold a tier
| Slot | Effect | What it does |
|---|---|---|
| Weapon | **Rend** | chance to deal 60% more damage (attacks and spells) |
| Body armor | **Sidestep** | chance to avoid a creature's hit completely |
| Helmet | **Quicken** | every 2 s in battle, a chance to cut all running spell cooldowns by 2 s |
| Legs | **Ascend** | chance on a hit to ascend for 7 s: +15% damage dealt, -15% damage taken |
| Boots | **Amplify** | the other tier effects' chances are higher |

Shields, amulets, rings, ammunition and training gear hold no tier.

The **class** of an item comes from its rarity and caps its tier:

| Rarity | Class | Max tier |
|---|---|---|
| Common | 1 | 1 |
| Uncommon | 2 | 2 |
| Rare | 3 | 3 |
| Epic, Legendary | 4 | 10 |

Chance per tier (percent, tiers 1 to 10) — `forge.json` → `effects.*.chance`:
- Rend and Sidestep: 0.5, 1.2, 2.0, 2.9, 3.9, 5.0, 6.2, 7.6, 9.2, 11.0
- Quicken: 2.0, 4.5, 7.0, 9.8, 12.8, 16.0, 19.4, 23.0, 26.8, 30.8
- Ascend: 0.15, 0.3, 0.5, 0.7, 0.95, 1.2, 1.5, 1.85, 2.25, 2.7
- Amplify (bonus to the others): 2.5, 5.5, 9, 13, 18, 24, 31, 40, 53, 71

Example: Rend tier 10 (11%) with Amplify tier 10 (+71%) = 18.8%.

## Soul threads
- A per-character currency (not an item). Killing creatures gives threads by bestiary
  class: harmless 5%, easy 20%, medium 40% for 1 thread; hard 70% for 2; a boss always 10.
- Kept up to the **cap** (200 at the start). Raising the cap by 1 costs `cap - 150` threads, up
  to 400 (D-063). A cap raised under the older rules (start 100) counts from 200.
- **Conversions:** 60 threads → 3 **Thread Knots**; 50 Thread Knots → 1 **Loom Heart**. Knots and
  hearts are items and can be traded.

## Furious creatures
- Every minute, on each map with players, a common creature (easy, medium or hard; never a
  boss or a harmless one) may become **furious**, up to 2 per map. It stays furious for 30 minutes.
- A furious creature has a **red name** and a red flush. It has twice the health, hits 40% harder and
  gives twice the experience.
- Killing it gives 5-12 soul threads to everyone who hurt it, and its corpse holds 1-3 **Thread
  Knots** (3% chance of a **Loom Heart**). Data: `forge.json → fury`.
- GM (test servers): `/fury` makes your target furious.

## Fusion
- Two copies of the **same item at the same tier**, in the backpack.
- Cost: 100 threads + gold (class 1: 300, class 2: 1,200, class 3: 3,000, class 4: 6,000, times
  the tier + 1).
- **50%**: the first item goes one tier up and the second is used.
- **Failure**: the first item stays as it was; the second loses one tier (at tier 0 it is
  destroyed).
- Optional **Loom Hearts**: one for +15% success; one more for a 50% chance that the second item
  is kept whole on a failure.

## Transfer
- Moves the tier of an item (tier **2 or more**) onto a **tier-0** item of the same slot and
  class. The new item gets **one tier less**; the old item is used up. Always succeeds.
- Cost: 100 threads + Loom Hearts by class (2: 1, 3: 2, 4: 3) + 3x the fusion gold of the new tier.

## Safety
- The client only says which backpack slots to use. The server checks the anvil distance,
  the items, the tiers, the class, the payment and rolls the chance.
- Every fusion and transfer is logged (`forge` channel).
- Tiers persist in the backpack, the equipment and the depot (`ServerPlayer._int_stack`,
  `InventoryService.add_to_list(…, tier)`).

## GM (test servers)
- `/give <item> [n] [tier]` creates items with a tier.
- `/threads <n>` sets your soul threads.
