extends TestCase
## Paper doll slots (neck/ring), backpack reordering (drag & drop) and depositing by
## dropping an item on a depot in the world.

var tw: TestWorld

func before_each() -> void:
	tw = TestWorld.make()

func _obj(type: String) -> WorldEntities.WorldObject:
	for o in tw.gs.world.objects.values():
		if o.type == type:
			return o
	return null

func _idx(p: ServerPlayer, id: String) -> int:
	for i in p.inventory.size():
		if p.inventory[i]["id"] == id:
			return i
	return -1

func test_neck_and_ring_slots_add_armor() -> void:
	var p := tw.spawn_player("Jeweler", "mage", "town", Vector2i(-1, -1), 12)
	tw.gs.inventory.add_item(p, "bronze_amulet", 1)
	tw.gs.inventory.add_item(p, "silver_ring", 1)
	var a0 := tw.gs.combat.total_armor(p)
	tw.send(p, {"t": Proto.C_EQUIP, "inv": _idx(p, "bronze_amulet")})
	tw.send(p, {"t": Proto.C_EQUIP, "inv": _idx(p, "silver_ring")})
	assert_eq(str(p.equipment.get("neck", {}).get("id", "")), "bronze_amulet")
	assert_eq(str(p.equipment.get("ring", {}).get("id", "")), "silver_ring")
	assert_eq(tw.gs.combat.total_armor(p), a0 + 3, "amulet +1, ring +2")
	tw.send(p, {"t": Proto.C_UNEQUIP, "slot": "ring"})
	assert_false(p.equipment.has("ring"))
	assert_true(_idx(p, "silver_ring") >= 0, "back in the backpack")

func test_ring_level_requirement() -> void:
	var p := tw.spawn_player("Newbie", "mage", "town", Vector2i(-1, -1), 1)
	tw.gs.inventory.add_item(p, "silver_ring", 1)
	tw.send(p, {"t": Proto.C_EQUIP, "inv": _idx(p, "silver_ring")})
	assert_false(p.equipment.has("ring"), "level 12 ring refused at level 1")

func test_backpack_reorder_and_merge() -> void:
	var p := tw.spawn_player("Sorter", "warrior", "town", Vector2i(-1, -1))
	p.inventory.clear()
	tw.gs.inventory.add_item(p, "rat_tail", 3)
	tw.gs.inventory.add_item(p, "mace", 1)
	p.inventory.append({"id": "rat_tail", "count": 2})
	# move the mace to the front
	tw.send(p, {"t": Proto.C_INV_MOVE, "from": 1, "to": 0})
	assert_eq(str(p.inventory[0]["id"]), "mace")
	# drop the loose stack of 2 tails on the stack of 3 -> merged
	tw.send(p, {"t": Proto.C_INV_MOVE, "from": 2, "to": 1})
	assert_eq(p.inventory.size(), 2, "stacks merged")
	assert_eq(int(p.inventory[1]["count"]), 5)
	# invalid index is refused (anti-cheat), nothing changes
	tw.send(p, {"t": Proto.C_INV_MOVE, "from": 9, "to": 0})
	assert_eq(p.inventory.size(), 2)

func test_drop_on_depot_in_world_deposits() -> void:
	var depot := _obj("depot")
	var p := tw.spawn_player("Dropper", "warrior", "town", depot.pos + Vector2i(0, 1))
	tw.gs.inventory.add_item(p, "wolf_pelt", 4)
	var i := _idx(p, "wolf_pelt")
	tw.send(p, {"t": Proto.C_STORAGE_DEPOSIT, "inv": i, "count": 0, "obj": depot.id})
	assert_eq(p.storage.size(), 1, "stored without opening the depot first")
	assert_eq(int(p.storage[0]["count"]), 4)
	assert_eq(_idx(p, "wolf_pelt"), -1)

func test_drop_on_far_depot_is_refused() -> void:
	var depot := _obj("depot")
	var p := tw.spawn_player("FarAway", "warrior", "town", depot.pos + Vector2i(0, 5))
	tw.gs.inventory.add_item(p, "wolf_pelt", 4)
	tw.send(p, {"t": Proto.C_STORAGE_DEPOSIT, "inv": _idx(p, "wolf_pelt"), "count": 0, "obj": depot.id})
	assert_eq(p.storage.size(), 0, "must stand next to the depot")

func test_backpack_sort_groups_by_type_and_merges() -> void:
	var p := tw.spawn_player("Tidy", "warrior", "town", Vector2i(-1, -1))
	p.inventory.clear()
	p.inventory.append({"id": "rat_tail", "count": 2})
	p.inventory.append({"id": "mace", "count": 1})
	p.inventory.append({"id": "health_potion", "count": 1})
	p.inventory.append({"id": "rat_tail", "count": 3})
	tw.send(p, {"t": Proto.C_INV_SORT})
	var ids: Array = p.inventory.map(func(s): return str(s["id"]))
	assert_eq(ids, ["health_potion", "mace", "rat_tail"], "potions, then weapons, then loot")
	assert_eq(int(p.inventory[2]["count"]), 5, "loose stacks merged")

func test_party_loot_split_evens_profit() -> void:
	var members := [
		{"name": "A", "stats": {"balance": 900}},
		{"name": "B", "stats": {"balance": 100}},
		{"name": "C", "stats": {"balance": -100}},
	]
	var r := Windows.AnalyzerWindow.split_transfers(members)
	assert_eq(int(r["share"]), 300, "total 900 / 3")
	assert_eq(r["transfers"], [["A", "B", 200], ["A", "C", 400]], "A pays the others up to the share")

func test_item_rarity_and_fx_are_known() -> void:
	# the inventory draws a frame per rarity and an effect per fx: an unknown name would
	# silently fall back to plain, so every item must use a known one
	var fxs := ["", "embers", "frost", "spark", "venom", "nature", "holy", "arcane", "bubbles"]
	for d in tw.gs.data.items.values():
		assert_true(ItemSlot.RARITY.has(d.rarity), "%s rarity %s" % [d.id, d.rarity])
		assert_true(fxs.has(d.fx) and (d.fx == "" or ItemSlot.FX_COL.has(d.fx)), "%s fx %s" % [d.id, d.fx])
	assert_eq(tw.gs.data.item("chief_signet").rarity, "legendary")
	assert_eq(tw.gs.data.item("rusty_sword").rarity, "common", "basic gear stays plain")
