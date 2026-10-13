# Friends list

Asked for in a player's ticket (2026-10-10). Server: `server/scripts/social/friend_service.gd`
(`GameServer.friends`). Client: `client/scripts/ui/friends_window.gd` (PC menu **Friends**, mobile
Menu > Friends).

- **Kept with the account** (`"friends"` in the account document): every character of the account
  sees the same list. Up to 30 names.
- **Adding:** type a character's name. The server checks the name exists and is not your own
  character; the list keeps the character's own spelling. No duplicates.
- **What it shows:** online / offline, level and vocation (from the live character when online,
  from the save when offline). **Never where a friend is** (privacy). A character that no longer
  exists is shown as such.
- **Presence:** when a friend enters or leaves the world, everyone who lists them gets a notice
  ("Brina is online.") and a fresh list.
- **Removing:** the × beside the name.
- Protocol: `friends {op: get | add | remove, name}` → `friends_s {list: [{name, online, level,
  voc, gone?}], max}`.
- Tests: `tests/unit/test_friends.gd` (validation, saving, privacy, presence notices).

## Throwing items away
Asked for in a player's ticket (2026-10-11). In the backpack, select an item and press
**Discard**: the buttons are replaced by a confirmation (**Discard 1**, **Discard all (n)**, **Keep**)
because the items are destroyed. There are no items lying on the ground in Strings.
Server: `InventoryService.discard` (`inv_discard {inv, count}`, count 0 = the whole stack);
logged. Test: `test_friends.gd::test_discard_destroys_part_or_all_of_a_stack`.

## Completed quests out of the way
Asked for in a player's ticket (2026-10-12). The quest window separates **Quests**, **Hunting
tasks** and **Completed** (the mission tracker pass, docs/HUD_POLISH.md), so turned-in quests no
longer fill the active list.
