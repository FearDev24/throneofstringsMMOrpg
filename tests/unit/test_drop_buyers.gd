extends TestCase
## Codex review 2026-10-23, item 1: a drop the Hunt Analyzer counts as gold must be something an
## NPC buys, or the trip's profit is a number nobody pays. Supplies (ammo, potions) and quest
## pieces are the exceptions: they are worth what they save, not what they sell for.

const NOT_SOLD := ["frayed_thread"]           # a quest piece (quests.json): never pushed to a shop
const SUPPLY_TYPES := ["ammo", "potion", "rune"]

func _json(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))

func test_every_valued_drop_has_a_buyer() -> void:
	var items := {}
	for it in _json("res://resources/data/items.json")["items"]:
		items[it["id"]] = it
	var bought := {}
	for n in _json("res://resources/data/npcs.json")["npcs"]:
		for iid in n.get("buys", []):
			bought[iid] = true
	var drops := {}
	for t in _json("res://resources/data/loot_tables.json")["loot_tables"]:
		for e in t.get("entries", []):
			drops[str(e.get("item", ""))] = true
	var missing: Array = []
	for iid in drops:
		var it: Dictionary = items.get(iid, {})
		if it.is_empty() or int(it.get("value", 0)) <= 0 or bought.has(iid):
			continue
		if str(it.get("type", "")) in SUPPLY_TYPES or iid in NOT_SOLD:
			continue
		missing.append(iid)
	missing.sort()
	assert_true(missing.is_empty(), "drops worth gold that no NPC buys: %s" % str(missing))

func test_the_swamp_maul_sells_for_its_value() -> void:
	var tw := TestWorld.make()
	var p := tw.spawn_player("Seller", "warrior", "town", Vector2i(-1, -1), 50)
	var buyer = null
	for n in tw.gs.world.get_map("town").creatures.values():
		if n is WorldEntities.ServerNpc and n.def.buys.has("blightroot_maul"):
			buyer = n
	assert_true(buyer != null, "an NPC in town buys the Blightroot Maul")
	if buyer == null:
		return
	p.pos = buyer.pos + Vector2i(1, 0)
	tw.gs.inventory.add_item(p, "blightroot_maul", 1)
	var before := tw.gs.inventory.money(p)
	tw.gs.npcs.sell(p, buyer.id, "blightroot_maul", 1)
	assert_eq(tw.gs.inventory.money(p) - before, 1950, "sold for the value the analyzer showed")
