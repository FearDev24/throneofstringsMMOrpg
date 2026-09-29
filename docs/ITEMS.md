# Throne of Strings — Items

Items are where the game shines (D-037): rarity frames, glow, light sweep, icon effects and item
cards. This page covers the gear catalogue, the balance curves it follows, how items drop and sell,
and the item sets. Decision: D-044 (branch `cloud/items`).

## Tiers at a glance
Every vocation finds gear for each weapon family and slot it uses at most 25 levels apart, from level 0
up to 75 or more. Arrows go up to level 65. `test_items.gd` checks this.

| Levels | Where it comes from | Rarity |
|---|---|---|
| 0-12 | Hilda (blacksmith) and Brom (merchant), early drops | common, uncommon |
| 15-25 | Hilda and Brom (the regional shop tier), rarely from biome creatures | uncommon |
| 30-55 | medium and hard creatures of each biome | rare |
| 50-75 | hard creatures, very rarely | epic |
| 75-95 | the three bosses, rarely | legendary |

The level-8 shop gear (broadsword, battle axe, war hammer, long bow, ember wand, sacred rod, chain
armour, garnet amulet, silver ring) and the two shop runes are now **uncommon**. With a 1-100 curve they
are entry gear, and **shops sell only common and uncommon items**. Rare and better items only drop.

## Regions
- **Frost** (Frostfen heights): rimewisp, glacier brute, Hoarfrost Wyrm. Rimeglass, Glacial, Frostpine,
  Rimeguard, Wyrmscale, Hoarfrost.
- **Desert** (Sunscar Wastes): shellback beetle, sandcoil, scorchback. Dunestrider, Sandwind, Scarab,
  Sunscar, Cinderfang, Sunforged, Cinderhorn, Emberstep, Sunstone.
- **Swamp** (Frostfen fen): bog lurker, Mire Matriarch. Bogcleaver, Reedstring, Bogroot, Fenbloom,
  Mirewoven, Bog Opal, Mireheart, Mirequeen, Fenheart, Mirecrown.
- **Dungeon** (Ashen Dungeon, Orc Chief's Lair): ashen ghoul, hollow wraith, Orc Chief. Gravewarden,
  Ossuary, Gravewhisper, Wraithbane, Dawnsplitter, the Wardens' Bulwark and Sabatons.
- **Cave** (Mossy Cave): the Stonejaw Crusher.

## Catalogue (the regional gear)
| Item | Kind | Lvl | Rarity | fx | Stats | Region | Source | Value |
|---|---|---|---|---|---|---|---|---|
| Dunestrider Scimitar | sword | 20 | uncommon | - | atk 21 / def 10 | desert | Hilda (2150 gp); Sandcoil 0.8% | 600 |
| Rimeglass Blade | sword | 40 | rare | frost | atk 29 / def 14 | frost | Rimewisp 0.1%, Glacier Brute 0.5% | 1750 |
| Gravewarden Blade | sword | 65 | epic | holy | atk 40 / def 18 | dungeon | Hollow Wraith 0.15% | 4100 |
| Dawnsplitter | sword | 90 | legendary | holy | atk 51 / def 22 | dungeon | Orc Chief 1% | 8950 |
| Bogcleaver | axe | 22 | uncommon | - | atk 24 / def 6 | swamp | Hilda (2400 gp); Bog Lurker 0.8% | 660 |
| Cinderfang Axe | axe | 45 | rare | embers | atk 34 / def 10 | desert | Scorchback 0.4% | 1950 |
| Ossuary Cleaver | axe | 70 | epic | arcane | atk 44 / def 12 | dungeon | Ashen Ghoul 0.08%, Hollow Wraith 0.12% | 4400 |
| Wyrmsunder | axe | 95 | legendary | frost | atk 54 / def 14 | frost | Hoarfrost Wyrm 1% | 9450 |
| Thornbound Maul | club | 18 | uncommon | - | atk 21 / def 8 | swamp | Hilda (1950 gp); Thornling 0.4% | 540 |
| Stonejaw Crusher | club | 35 | rare | - | atk 28 / def 12 | cave | Stonejaw 0.5% | 1550 |
| Sunforged Hammer | club | 60 | epic | embers | atk 39 / def 15 | desert | Scorchback 0.12% | 3800 |
| Mirequeen's Scepter | club | 85 | legendary | nature | atk 49 / def 18 | swamp | Mire Matriarch 1.2% | 8450 |
| Reedstring Bow | bow | 20 | uncommon | - | atk 9, range 6 | swamp | Hilda (2150 gp); Bog Lurker 0.8% | 600 |
| Sandwind Recurve | bow | 40 | rare | - | atk 14, range 6, hit +5 | desert | Sandcoil 0.3%, Scorchback 0.4% | 1750 |
| Frostpine Warbow | bow | 65 | epic | frost | atk 20, range 7, hit +8 | frost | Glacier Brute 0.12% | 4100 |
| Gloamstring Longbow | bow | 90 | legendary | arcane | atk 26, range 7, hit +10 | frost | Hoarfrost Wyrm 0.8% | 8950 |
| Barbed Arrow | ammo | 15 | uncommon | - | atk +12 | town | Brom (4 gp) | 1 |
| Sunsteel Arrow | ammo | 40 | uncommon | - | atk +17 | desert | Brom (7 gp) | 2 |
| Wyrmbone Arrow | ammo | 65 | rare | frost | atk +23 | frost | Glacier Brute 2%, Hoarfrost Wyrm 30% | 3 |
| Rimefrost Wand | wand | 15 | uncommon | frost | ice 18-31, 5 mana | frost | Hilda (1650 gp) | 460 |
| Stormglass Wand | wand | 25 | uncommon | spark | energy 25-43, 6 mana | desert | Hilda (2650 gp) | 740 |
| Bogroot Wand | wand | 35 | rare | venom | earth 33-56, 8 mana | swamp | Bog Lurker 0.4% | 1550 |
| Sunscar Wand | wand | 50 | rare | embers | fire 44-74, 10 mana | desert | Scorchback 0.3% | 2150 |
| Gravewhisper Wand | wand | 65 | epic | arcane | death 55-93, 13 mana | dungeon | Hollow Wraith 0.15% | 4100 |
| Hoarfrost Scepter | wand | 90 | legendary | frost | ice 74-124, 17 mana | frost | Hoarfrost Wyrm 1% | 8950 |
| Dawnlight Rod | rod | 15 | uncommon | holy | holy 17-29, 5 mana | town | Hilda (1650 gp) | 460 |
| Fenbloom Rod | rod | 25 | uncommon | nature | earth 24-41, 6 mana | swamp | Hilda (2650 gp) | 740 |
| Glacial Rod | rod | 40 | rare | frost | ice 37-62, 9 mana | frost | Rimewisp 0.15%, Glacier Brute 0.3% | 1750 |
| Tempest Rod | rod | 55 | rare | spark | energy 48-80, 11 mana | desert | Scorchback 0.3% | 2350 |
| Wraithbane Rod | rod | 70 | epic | holy | holy 60-99, 13 mana | dungeon | Ashen Ghoul 0.08%, Hollow Wraith 0.12% | 4400 |
| Fenheart Rod | rod | 90 | legendary | nature | earth 72-120, 17 mana | swamp | Mire Matriarch 1.2% | 8950 |
| Fenwood Buckler | shield | 18 | uncommon | - | def 18 | swamp | Hilda (1200 gp) | 330 |
| Scarab Shield | shield | 35 | rare | - | def 23 | desert | Shellback Beetle 0.2%, Scorchback 0.4% | 920 |
| Rimeguard Shield | shield | 55 | epic | frost | def 29 | frost | Glacier Brute 0.12% | 2100 |
| Wardens' Bulwark | shield | 80 | legendary | holy | def 38 | dungeon | Orc Chief 0.8% | 4800 |
| Sandveil Hood | head | 20 | uncommon | - | arm 4 | desert | Hilda (860 gp) | 240 |
| Frostforged Helm | head | 40 | rare | frost | arm 6 | frost | Glacier Brute 0.4% | 700 |
| Cinderhorn Helm | head | 65 | epic | embers | arm 8 | desert | Scorchback 0.1% | 1650 |
| Mirecrown | head | 90 | legendary | nature | arm 10 | swamp | Mire Matriarch 1% | 3600 |
| Dunewalker Mail | body | 25 | uncommon | - | arm 8 | desert | Hilda (1850 gp) | 520 |
| Mirewoven Robe (mage/cleric) | body | 30 | rare | nature | arm 6 | swamp | Bog Lurker 0.4% | 920 |
| Glacier Plate (warrior) | body | 50 | epic | frost | arm 11 | frost | Glacier Brute 0.1% | 2200 |
| Scorchscale Vest | body | 50 | rare | embers | arm 10 | desert | Scorchback 0.2% | 1500 |
| Wyrmscale Armor | body | 75 | legendary | frost | arm 15 | frost | Hoarfrost Wyrm 1% | 5250 |
| Bogiron Greaves | legs | 25 | uncommon | - | arm 4 | swamp | Hilda (1200 gp) | 330 |
| Gravewarden Legs | legs | 50 | rare | - | arm 6 | dungeon | Ashen Ghoul 0.3% | 970 |
| Sunscorched Legplates | legs | 75 | epic | embers | arm 8 | desert | Scorchback 0.1% | 2100 |
| Sandstrider Boots | feet | 15 | uncommon | - | arm 2 | desert | Hilda (580 gp); Shellback Beetle 0.4% | 160 |
| Rimetread Boots | feet | 40 | rare | frost | arm 4 | frost | Rimewisp 0.2% | 610 |
| Emberstep Boots | feet | 65 | epic | embers | arm 6 | desert | Scorchback 0.1% | 1450 |
| Wardens' Sabatons | feet | 85 | legendary | holy | arm 7 | dungeon | Orc Chief 0.8% | 2950 |
| Rime Locket | neck | 30 | rare | frost | arm 3 | frost | Rimewisp 0.15% | 1300 |
| Scarab Amulet | neck | 50 | rare | - | arm 4 | desert | Sandcoil 0.2% | 2150 |
| Mireheart Amulet | neck | 75 | epic | nature | arm 5 | swamp | Mire Matriarch 2.5% | 4700 |
| Bog Opal Ring | ring | 30 | rare | arcane | arm 3 | swamp | Bog Lurker 0.3% | 1300 |
| Sunstone Ring | ring | 55 | epic | embers | arm 4 | desert | Scorchback 0.08% | 3500 |
| Hoarfrost Band | ring | 80 | legendary | frost | arm 6 | frost | Hoarfrost Wyrm 0.8% | 8000 |

## Balance curves
The curves come from the gear that already existed. For example, level-8 melee weapons have 18-20
attack, and the level-8 wand hits 12-22 for 4 mana. `L` = `level_req`. `test_items.gd` enforces the curves.

| Family | Stat | Low | High |
|---|---|---|---|
| sword / axe / club | attack | 6 + 0.35 L | 17 + 0.45 L |
| bow | attack | 1 + 0.1 L | 7 + 0.35 L |
| bow + best arrow at its level | attack | melee low | melee high |
| arrows | attack | 6 + 0.12 L | 10 + 0.2 L |
| wand / rod | max damage (min >= 40% of max) | 8 + 0.8 L | 16 + 1.4 L |
| wand / rod | mana per shot | 1 + L/15 | 3 + L/5 |
| shield | defense | 6 + 0.2 L | 12 + 0.4 L |
| body | armor | 1 | 6 + 0.12 L |
| head, legs | armor | 1 | 3 + 0.08 L |
| feet | armor | 1 | 2 + 0.07 L |
| neck, ring | armor | 1 | 2 + 0.05 L |

From level 15, armour must give at least 45% of the curve's high value, so no new piece is a dead pick.

How the families compare:
- **Axes** hit 3 harder than swords of the same tier and block 4 less. **Clubs** are in between.
- **Rods** sit a little below the mage wands, as the prayer rod did against the apprentice wand.
- **Wands** have fixed damage (`CombatFormula` does not scale it with skill). They grow about 1.25
  damage per level and cost about 2 + L/6 mana, so a mage's wand stays a supplement to spells.
- **A melee hit** is `skill × attack × 0.12 + level × 0.5`. A +1 attack step is worth about the same
  at every tier, so the curve is linear.

## Economy
- **value** is what Hilda pays for an item: about `(40 + 28 L) × slot weight × rarity`.
  - Slot weights: weapon 1, shield 0.6, body 0.7, head 0.4, legs 0.45, feet 0.35, jewellery 1.
  - Rarity: uncommon 1, rare 1.5, epic 2.2, legendary 3.5.
  - Every item stays within 0.1-2x of this.
- **price**: shop items cost about 3.6 x their value, as before. Rare and better items have `price 0`
  because nobody sells them. The Wyrmbone Arrow is the exception: it keeps a price so the Hunt
  Analyzer counts it as a supply when it is used up.
- **Drop chances:**
  - legendaries drop only from bosses, at 2% or less (0.8-1.2% in practice);
  - epics drop at 0.2% or less from creatures;
  - rares drop at 1% or less from creatures.
- **Loot per XP:** the expected loot per kill, in gold, stays at 0.8 gold per XP or less for creatures
  and 1.25 or less for bosses. Before this change the roster was at 0.3-0.73 and 0.7-1.0.
- Hilda buys all the new gear. Brom sells the Barbed and Sunsteel Arrows.

## Item sets
`resources/data/item_sets.json`. Each tier you reach adds its bonus stats. The server works them out
only from the equipment it has validated (`shared/util/item_sets.gd`, added in
`CombatService.stat_bonus`). A piece in the backpack, or one refused for level or vocation, gives nothing.
The item card lists the set, how many pieces you wear, each piece (lit when worn) and each tier (green
when reached).

| Set | Pieces | 2 pieces | 3 pieces |
|---|---|---|---|
| Dunestrider (desert, shop) | Sandveil Hood, Dunewalker Mail, Sandstrider Boots | +5% speed | +5% distance damage |
| Mirewoven Regalia (swamp) | Mirewoven Robe, Bog Opal Ring, Mireheart Amulet | +2 mana regeneration | +2 magic level |
| Rimeguard (frost) | Frostforged Helm, Rimetread Boots, Rimeguard Shield | +2 armor | +3 shielding |

Stats a set can give: armor, speed, melee_skill, shielding_skill, magic_skill, hp_regen,
mana_regen, weapon_damage_pct, distance_damage_pct. These are the timed-buff stats, plus mana_regen.

## Art
Icons are built by `tools/art/item_art.py` → `art_src/items/*.sprite.json` → `tools/sprite_forge.gd` →
`assets/items/`: 16x16, DawnBringer-32 palette, auto outline, light from the top-left.
- **Shop-tier** items use plain family templates (scimitar, cleaver, maul, hood, scale mail, buckler...),
  recoloured per material.
- **Rare and epic** items use *fine* templates: a gem, gold trim and a white glint (`S`).
- **Legendaries** use *legend* templates with a bigger silhouette: a double-bladed greataxe, a greatsword,
  a crowned sceptre, a tower shield, a crown, gilded sabatons, a gem-set band.
- **Contact sheets:** `docs/art_screens/items/icons_new_4x.png` has the new icons,
  `icons_all_4x.png` has every item, and `icons_new_1x_2x.png` shows the new icons at true size.

## Screenshots (`docs/art_screens/items/`)
These are real client runs against a local server, under `xvfb-run` at 1280x720, scripted with the
client's `--say` / `--shot` dev flags. Gear was given with `/give` and equipped by dragging it onto the
paper doll.
- `game_01_inventory_regional_gear.png`: a level-100 mage in the full Mirewoven set with legendary
  gear, and a backpack of new items with their rarity frames.
- `game_02_set_card_mirewoven_3of3.png`: the item card with the set block, all tiers reached.
- `game_03_legendary_card_dawnsplitter.png`: a legendary item card.
- `game_04_hilda_shop_regional_tier.png`: Hilda sells the regional shop tier. A Dunestrider
  Scimitar was just bought for 2,150 gold, and she buys it back for 600.
- `game_05_set_card_rimeguard_2of3.png`: a warrior wearing 2 of the 3 Rimeguard pieces, hovering over
  the third. The 3-piece tier is grey, and the inventory's armour includes the +2 set bonus
  (Armor 15 = 3 + 6 + 4 + 2).
- `game_06_warrior_vs_hoarfrost_wyrm.png`, `game_07_boss_loot_wyrmbone_arrows.png`: a Dawnsplitter
  warrior kills the Hoarfrost Wyrm, which dropped Wyrmbone Arrows. The corpse was opened through
  the real loot pipeline.
- `icons_new_4x.png`, `icons_all_4x.png`, `icons_new_1x_2x.png`: contact sheets.

## Adding an item
1. Add an entry to `items.json` with `rarity`, an optional `fx`, and `level_req` on the curve.
   - value: use the formula above;
   - price: 0 unless a shop sells it.
2. Give it a source: an NPC's `sells` (common or uncommon only) or a loot table entry, with a chance
   that fits its rarity.
3. Add an icon: an `ITEMS` entry in `tools/art/item_art.py`, using a plain template for the shop tier
   and a fine or legend one for rare and above. Then run `python tools/art/item_art.py` and
   `sprite_forge.gd -- all`.
4. Run `tests/run_tests.gd -- test_items`.
