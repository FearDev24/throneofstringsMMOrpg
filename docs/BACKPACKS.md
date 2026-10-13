# Inventory, backpacks and the loot list (D-074)

Asked for by the owner (2026-10-12), after the classic MMO quick-loot lists and containers.

## Inventory and backpack
- **Inventory:** comes with the character, 30 slots. The Hunters' Lodge sells **+5 inventory
  slots** for 10 lodge points, up to +20 (50 slots). Saved as `extra_slots`.
- **Backpack:** a separate store, worn in the backpack cell of the paper doll. Its size is fixed by
  the item: **Leather Backpack** (Brom, 500 gold) 15 slots; **Woven Pack** (Hunters' Lodge,
  25 lodge points) 30 slots. Saved as `bag {id, items}`.
- Wear: select it and press **Wear**, use it, or drag it onto the backpack cell. A worn one (empty)
  goes back to the inventory. **Take off**: only when empty.
- Moving: **To backpack** / **To inventory**, or drag between the two grids. **Discard** works in both.
- Loot and rewards fill the inventory first, then the backpack. Coins stay in the inventory.
- Server: `InventoryService` (`wear_bag`, `remove_bag`, `put_in_bag`, `take_from_bag`,
  `discard_from_bag`); protocol `bag {op: wear|remove|put|take|discard, inv, index, count}`;
  `inv` carries `bag` and `bag_slots`.

## Lodge points
The rank counts every point ever earned (titles and perks never go down). Spending lowers only
the points left to spend (`hunting.spent`). Offers in `hunting.json` `point_shop`; bought in the
Lodge window, tab **Shop**, next to a Huntmaster.

## Loot list
Menu > **Loot list**, or select an item in the inventory > **Never loot this**.
- **Everything** (list kept, not used), **Skip listed** (listed items stay in the corpse), **Only
  listed** (only those are picked up). Up to 100 items.
- Applies to **Take all** and **Quick loot**. Money is always looted. Taking one stack by hand
  ignores the list.
- Server: `LootService.wanted` / `handle_filter`; protocol `loot_filter {op: get|add|remove|mode|clear}`
  → `loot_filter_s {mode, items, max}`.

## What's new
`resources/data/whats_new.json` (newest first, both languages). The client shows it once after
entering the world when the newest entry was not seen on that device; Menu > **What's new**.
Add an entry for each update.

Tests: `tests/unit/test_backpacks.gd`, `tests/unit/test_xp_table.gd`.
