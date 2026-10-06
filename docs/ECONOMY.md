# Economy check (2026-10-06)

Measured with `tools/economy_sim.gd` (run it again after balance changes):

```
godot --headless --path . --script res://tools/economy_sim.gd
```

**How:** for each hunting creature, a warrior of a fitting level fights 12 of them on the real
server code (TestWorld: real combat formulas, real monster AI). The warrior wears the best
sword and armour that level allows, with sword/shielding = 10 + 0.9 x level.

- Loot is the **expected value** of the creature's loot table: gold, plus the NPC sell value of
  the items, rare gear included.
- Soul threads use `forge.json → threads.per_kill`.

**Assumptions:**
- 6 s per kill to find the next creature, walk there and loot.
- Auto-attacks only (no spells), so this is a floor for damage dealers.
- One creature at a time, so a ceiling for safety: real pulls of 3-4 cost more potions.

## Income per hour (simulated)

| Creature | Lvl | Kill (s) | Kills/h | XP/h | Gold/h | Loot/h | Threads/h | Potions/h | Profit/h |
|---|---|---|---|---|---|---|---|---|---|
| Rat | 4 | 2.6 | 419 | 2,093 | 670 | 502 | 21 | 0 | 1,172 |
| Wolf | 10 | 2.8 | 411 | 8,213 | 0 | 3,203 | 82 | 0 | 3,203 |
| Goblin | 14 | 2.9 | 403 | 11,284 | 2,720 | 3,441 | 81 | 1 | 6,136 |
| Thornling | 14 | 2.4 | 427 | 9,391 | 534 | 2,928 | 85 | 0 | 3,462 |
| Shellback Beetle | 18 | 3.6 | 375 | 11,250 | 1,575 | 3,600 | 75 | 0 | 5,175 |
| Rimewisp | 22 | 1.9 | 454 | 14,521 | 1,361 | 7,508 | 91 | 29 | 7,717 |
| Skeleton | 24 | 2.6 | 419 | 18,837 | 4,709 | 7,681 | 167 | 0 | 12,391 |
| Stonejaw | 28 | 3.6 | 375 | 20,625 | 4,219 | 7,856 | 150 | 0 | 12,075 |
| Orc | 32 | 3.9 | 362 | 27,181 | 7,747 | 12,068 | 145 | 4 | 19,654 |
| Bog Lurker | 34 | 2.8 | 411 | 25,460 | 6,098 | 12,837 | 164 | 0 | 18,935 |
| Sandcoil | 36 | 2.9 | 403 | 23,373 | 4,171 | 10,353 | 161 | 2 | 14,447 |
| Ashen Ghoul | 40 | 1.6 | 474 | 33,158 | 7,674 | 16,413 | 190 | 0 | 24,087 |
| Hollow Wraith | 50 | 4.6 | 340 | 56,038 | 12,099 | 22,809 | 476 | 182 | 27,641 |
| Glacier Brute | 58 | 3.3 | 388 | 73,813 | 14,763 | 25,706 | 544 | 1 | 40,444 |
| Scorchback | 58 | 4.4 | 345 | 62,109 | 12,292 | 33,242 | 483 | 20 | 44,724 |

Kills are fast with the best gear, so the 6 s between kills sets the pace. Real hunts are
slower: about half of these numbers is a fair expectation.

## What things cost, in hours of hunting at their level

| Spending | Cost | Hours at its level |
|---|---|---|
| Shop gear, level 6-8 (chain armor, the level-8 weapons) | 700-1,000 | 0.6-0.85 h |
| Shop gear, level 15-25 (regional uncommon gear) | 580-2,650 | 0.1-0.4 h |
| Potions, runes | 35-120 | minutes |
| Lodge shop (Trapper 12k → Master 150k) | 12,000-150,000 | 1-4 h |
| Fusion, rare item (class 3) | 3,000-9,000 + 100 threads | 0.15-0.4 h |
| Fusion, epic/legendary (class 4), tier 9 → 10 | 60,000 + 100 threads | about 1.5 h at level 58 |
| Transfer | 3x the fusion gold + loom hearts | — |
| Trail / lever travel | 100 / 300 | under a minute |
| Market fee | 2% of the offer | — |
| Loom heart | 1,000 soul threads (60 → 3 knots, 50 knots → 1 heart) | 2-13 h of threads |

## Findings

1. **The soul-thread cap fills fast.** From level 18 on, hunting gives 75-540 threads per hour,
   so the starting cap of 100 is full in 12-80 minutes. After that, kills give nothing until
   the player spends (fusion, knots) or raises the cap. That push to spend is the point of the
   cap, but at level 50+ it is full in about 12 minutes, which feels like loss.
2. **Shop gear of levels 15-25 is cheap** (6-25 minutes of hunting) next to the level-8 gear
   (35-50 minutes). Money piles up in the mid levels with little to buy before the forge and
   the lodge shop.
3. **Potions barely matter** solo. Only the Hollow Wraith costs real supplies (182 potions an
   hour). Group pulls change this; the potion prices can stay.
4. **The lodge shop, the forge and the loom hearts** sit at 1-4 hours of hunting at their
   level. That is a healthy range: worth working for, never out of reach.
5. **Travel fees are symbolic** (100 / 300). That is fine for a convenience perk.

## Proposals

| # | Change | Data | Effect |
|---|---|---|---|
| A (**applied**, D-063) | Soul-thread cap: start 100 → **200**, maximum 225 → **400**; raising it costs `cap - 150` | `forge.json → threads` | the cap fills in 25 min - 2.5 h; buying the last points still costs a lot |
| B (**applied**, D-063) | Shop gear of levels 15-25 costs about **2x** (e.g. Dunestrider Scimitar 2,150 → 4,300) | `items.json → price` | 15-50 minutes of hunting, like the early gear; gold keeps a use in the mid levels |
| C (not applied) | Travel fees grow with the level: trail = 5 x level, lever = 15 x level | `hunting.json → travel` | stays a small fee as income grows |

A and B were approved and applied on 2026-10-06; C stays a proposal.
