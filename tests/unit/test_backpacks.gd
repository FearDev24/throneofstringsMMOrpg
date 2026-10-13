extends TestCase
## Backpacks, extra inventory slots bought with lodge points and the loot list (D-074,
## docs/BACKPACKS.md).

var tw: TestWorld

func before_each() -> void:
	tw = TestWorld.make()

func _corpse(p: ServerPlayer, items: Array) -> WorldEntities.Corpse:
	var c := WorldEntities.Corpse.new()
	c.id = tw.gs.world.new_id()
	c.map_id = p.map_id
	c.pos = p.pos
	c.monster_id = "rat"
	c.monster_name = "Rat"
	c.expire_at = tw.gs.now_ms + 60000
	c.owner_until = tw.gs.now_ms + 60000
	c.owners = [p.id]
	c.items = items
	tw.gs.world.add_corpse(c)
	return c

func _huntmaster() -> WorldEntities.ServerNpc:
	for c in tw.gs.world.entities.values():
		if c is WorldEntities.ServerNpc and c.def.hunt_tasks:
			return c
	return null

# ---- the loot list ---------------------------------------------------------------------
func test_loot_list_skip_and_only() -> void:
	var p := tw.spawn_player("Picky")
	p.inventory.clear()
	tw.send(p, {"t": Proto.C_LOOT_FILTER, "op": "add", "item": "rat_tail"})
	tw.send(p, {"t": Proto.C_LOOT_FILTER, "op": "mode", "mode": "skip"})
	var c := _corpse(p, [{"id": "gold_mark", "count": 7}, {"id": "rat_tail", "count": 2}, {"id": "wolf_pelt", "count": 1}])
	tw.send(p, {"t": Proto.C_QUICK_LOOT})
	assert_eq(tw.gs.inventory.count_item(p, "rat_tail"), 0, "a skipped item stays in the corpse")
	assert_eq(tw.gs.inventory.count_item(p, "wolf_pelt"), 1)
	assert_eq(tw.gs.inventory.count_item(p, "gold_mark"), 7, "money is always looted")
	assert_eq(c.items.size(), 1, "the rat tails are left")
	tw.send(p, {"t": Proto.C_CORPSE_TAKE, "id": c.id, "index": 0})
	assert_eq(tw.gs.inventory.count_item(p, "rat_tail"), 2, "taken by hand: the list does not apply")
	tw.send(p, {"t": Proto.C_LOOT_FILTER, "op": "mode", "mode": "only"})
	var c2 := _corpse(p, [{"id": "rat_tail", "count": 1}, {"id": "bat_wing", "count": 1}])
	tw.send(p, {"t": Proto.C_CORPSE_TAKE, "id": c2.id, "index": -1})
	assert_eq(tw.gs.inventory.count_item(p, "rat_tail"), 3, "only the listed item")
	assert_eq(tw.gs.inventory.count_item(p, "bat_wing"), 0)
	var m = tw.last(p, Proto.S_LOOT_FILTER)
	assert_eq(str(m["mode"]), "only")
	assert_eq(m["items"], ["rat_tail"])

func test_loot_list_refuses_bad_input_and_is_saved() -> void:
	var p := tw.spawn_player("Listy")
	tw.send(p, {"t": Proto.C_LOOT_FILTER, "op": "add", "item": "no_such_item"})
	tw.send(p, {"t": Proto.C_LOOT_FILTER, "op": "add", "item": "gold_mark"})
	tw.send(p, {"t": Proto.C_LOOT_FILTER, "op": "mode", "mode": "everything!"})
	assert_eq(p.loot_filter["items"].size(), 0, "unknown items and money are refused")
	assert_eq(str(p.loot_filter["mode"]), "off")
	tw.send(p, {"t": Proto.C_LOOT_FILTER, "op": "add", "item": "wolf_pelt"})
	tw.send(p, {"t": Proto.C_LOOT_FILTER, "op": "mode", "mode": "skip"})
	var back := ServerPlayer.from_record(p.to_record())
	assert_eq(back.loot_filter, {"mode": "skip", "items": ["wolf_pelt"]}, "kept with the character")

# ---- backpacks -------------------------------------------------------------------------
func test_wear_fill_and_take_off_a_backpack() -> void:
	var p := tw.spawn_player("Packer")
	p.inventory.clear()
	tw.gs.inventory.add_item(p, "leather_backpack", 1)
	tw.send(p, {"t": Proto.C_BAG, "op": "wear", "inv": 0})
	assert_eq(str(p.bag.get("id", "")), "leather_backpack")
	assert_eq(tw.gs.inventory.bag_slots(p), 15)
	assert_eq(p.inventory.size(), 0, "worn, out of the inventory")
	# the inventory fills first, then the backpack
	var cap := tw.gs.inventory.slots(p)
	for i in cap:
		p.inventory.append({"id": "wooden_club" if tw.gs.data.items.has("wooden_club") else "rat_tail", "count": 1 if tw.gs.data.items.has("wooden_club") else 100})
	assert_eq(tw.gs.inventory.add_item(p, "wolf_pelt", 3), 0, "into the backpack")
	assert_eq(p.bag["items"].size(), 1)
	assert_eq(tw.gs.inventory.count_item(p, "wolf_pelt"), 3, "counted with the inventory")
	assert_true(tw.gs.inventory.remove_item(p, "wolf_pelt", 2), "taken from the backpack too")
	assert_eq(tw.gs.inventory.count_item(p, "wolf_pelt"), 1)
	assert_eq(tw.gs.inventory.add_money(p, 0), 0)
	tw.send(p, {"t": Proto.C_BAG, "op": "remove"})
	assert_false(p.bag.is_empty(), "not while it holds something")
	p.inventory.pop_back()
	tw.send(p, {"t": Proto.C_BAG, "op": "take", "index": 0, "count": 0})
	assert_eq(p.bag["items"].size(), 0, "moved to the inventory")
	tw.send(p, {"t": Proto.C_BAG, "op": "remove"})
	assert_false(p.bag.is_empty(), "the inventory is full again")
	p.inventory.pop_back()
	tw.send(p, {"t": Proto.C_BAG, "op": "remove"})
	assert_true(p.bag.is_empty(), "taken off")
	assert_eq(tw.gs.inventory.count_item(p, "leather_backpack"), 1)

func test_put_discard_and_save_the_backpack() -> void:
	var p := tw.spawn_player("Hauler")
	p.inventory.clear()
	tw.gs.inventory.add_item(p, "leather_backpack", 1)
	tw.gs.inventory.use_index(p, 0)                          # "Use" wears it
	tw.gs.inventory.add_item(p, "health_potion", 10)
	tw.send(p, {"t": Proto.C_BAG, "op": "put", "inv": 0, "count": 4})
	assert_eq(int(p.bag["items"][0]["count"]), 4)
	assert_eq(int(p.inventory[0]["count"]), 6)
	tw.send(p, {"t": Proto.C_BAG, "op": "discard", "index": 0, "count": 1})
	assert_eq(int(p.bag["items"][0]["count"]), 3, "thrown away from the backpack")
	tw.send(p, {"t": Proto.C_BAG, "op": "take", "index": 9, "count": 0})
	tw.send(p, {"t": Proto.C_BAG, "op": "put", "inv": -3, "count": 0})
	assert_eq(int(p.bag["items"][0]["count"]), 3, "bad indexes change nothing")
	var back := ServerPlayer.from_record(p.to_record())
	assert_eq(str(back.bag["id"]), "leather_backpack", "saved with the character")
	assert_eq(int(back.bag["items"][0]["count"]), 3)
	var inv: Dictionary = tw.gs.inv_payload(p)
	assert_eq(int(inv["bag_slots"]), 15, "the client is told its size")

func test_the_shop_sells_the_leather_backpack() -> void:
	var npc: Defs.NpcDefinition = tw.gs.data.npcs["merchant"]
	assert_true(npc.sells.has("leather_backpack"), "Brom sells it")
	var d := tw.gs.data.item("leather_backpack")
	assert_eq(d.type, "container")
	assert_eq(d.slots, 15)
	assert_eq(tw.gs.data.item("woven_backpack").slots, 30)

# ---- lodge points ----------------------------------------------------------------------
func test_lodge_points_buy_slots_and_the_woven_pack_without_lowering_the_rank() -> void:
	var n := _huntmaster()
	var p := tw.spawn_player("Hunter", "warrior", n.map_id, n.pos + Vector2i(1, 0), 30)
	p.inventory.clear()
	p.hunting["points"] = 40
	var rank0 := tw.gs.hunting.rank_of(tw.gs.hunting.points(p))
	var base := tw.gs.inventory.slots(p)
	tw.send(p, {"t": Proto.C_HUNT_BUY, "npc": n.id, "item": "slots"})
	assert_eq(tw.gs.inventory.slots(p), base + 5, "+5 slots")
	assert_eq(tw.gs.hunting.spendable(p), 30)
	assert_eq(tw.gs.hunting.rank_of(tw.gs.hunting.points(p)), rank0, "the rank keeps every point")
	tw.send(p, {"t": Proto.C_HUNT_BUY, "npc": n.id, "item": "woven_backpack"})
	assert_eq(tw.gs.inventory.count_item(p, "woven_backpack"), 1)
	assert_eq(tw.gs.hunting.spendable(p), 5)
	tw.send(p, {"t": Proto.C_HUNT_BUY, "npc": n.id, "item": "slots"})
	assert_eq(tw.gs.inventory.slots(p), base + 5, "not enough points left")
	p.hunting["points"] = 1000
	for i in 6:
		tw.send(p, {"t": Proto.C_HUNT_BUY, "npc": n.id, "item": "slots"})
	assert_eq(tw.gs.inventory.slots(p), base + InventoryService.MAX_EXTRA_SLOTS, "up to +20")
	assert_eq(ServerPlayer.from_record(p.to_record()).extra_slots, 20, "saved")
	var far := tw.spawn_player("Faraway", "warrior", "town", Vector2i(-1, -1), 30)
	far.hunting["points"] = 100
	tw.send(far, {"t": Proto.C_HUNT_BUY, "npc": n.id, "item": "slots"})
	assert_eq(far.extra_slots, 0, "only next to the Huntmaster")
