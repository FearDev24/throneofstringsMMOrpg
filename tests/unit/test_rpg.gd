extends TestCase
## Inventory, equipment, shops, quests, storage.

var tw: TestWorld

func before_each() -> void:
	tw = TestWorld.make()
	tw.gs.monster_ai.enabled = false

func _npc(def_id: String) -> WorldEntities.ServerNpc:
	for e in tw.gs.world.entities.values():
		if e is WorldEntities.ServerNpc and e.def.id == def_id:
			return e
	return null

func _obj(type: String) -> WorldEntities.WorldObject:
	for o in tw.gs.world.objects.values():
		if o.type == type:
			return o
	return null

func test_stacking_and_capacity() -> void:
	var p := tw.spawn_player("Bag", "warrior")
	p.inventory.clear()
	assert_eq(tw.gs.inventory.add_item(p, "health_potion", 150), 0)
	assert_eq(p.inventory.size(), 2, "150 potions -> 2 stacks of max 100")
	assert_eq(tw.gs.inventory.count_item(p, "health_potion"), 150)
	assert_eq(tw.gs.inventory.add_item(p, "short_sword", 3), 0)
	assert_eq(p.inventory.size(), 5, "non-stackables take one slot each")
	var slots := tw.gs.inventory.slots(p)
	var left := tw.gs.inventory.add_item(p, "mace", slots)
	assert_eq(left, 5, "overflow reported")
	assert_true(tw.gs.inventory.remove_item(p, "health_potion", 120))
	assert_eq(tw.gs.inventory.count_item(p, "health_potion"), 30)
	assert_false(tw.gs.inventory.remove_item(p, "health_potion", 31), "cannot remove more than owned")

func test_training_items_have_charges() -> void:
	var p := tw.spawn_player("Charges", "warrior")
	tw.gs.inventory.add_item(p, "training_axe", 1)
	var st: Dictionary = p.inventory[p.inventory.size() - 1]
	assert_eq(int(st["charges"]), 300)

func test_equipment_rules() -> void:
	var p := tw.spawn_player("Gear", "warrior")
	tw.gs.inventory.add_item(p, "hunting_bow", 1)
	tw.send(p, {"t": Proto.C_EQUIP, "inv": p.inventory.size() - 1})
	assert_eq(p.equipment["weapon"]["id"], "rusty_sword", "warrior cannot wield bows")
	tw.gs.inventory.add_item(p, "broadsword", 1)
	tw.send(p, {"t": Proto.C_EQUIP, "inv": p.inventory.size() - 1})
	assert_eq(p.equipment["weapon"]["id"], "rusty_sword", "level requirement")
	tw.gs.experience.set_level(p, 8)
	tw.send(p, {"t": Proto.C_EQUIP, "inv": p.inventory.size() - 1})
	assert_eq(p.equipment["weapon"]["id"], "broadsword", "equipped after level up")
	assert_eq(tw.gs.inventory.count_item(p, "rusty_sword"), 1, "old weapon back in bag")
	tw.send(p, {"t": Proto.C_UNEQUIP, "slot": "shield"})
	assert_false(p.equipment.has("shield"))
	assert_eq(tw.gs.inventory.count_item(p, "wooden_shield"), 1)
	var armor0 := tw.gs.combat.total_armor(p)
	tw.gs.inventory.add_item(p, "leather_helmet", 1)
	tw.send(p, {"t": Proto.C_EQUIP, "inv": p.inventory.size() - 1})
	assert_eq(tw.gs.combat.total_armor(p), armor0 + 1, "armor from equipment")

func test_two_handed_bow_removes_shield_and_ammo_equips() -> void:
	var p := tw.spawn_player("Archy", "archer")
	assert_eq(p.equipment["weapon"]["id"], "hunting_bow")
	assert_eq(int(p.equipment["ammo"]["count"]), 50)
	tw.gs.inventory.add_item(p, "arrow", 30)
	var idx := -1
	for i in p.inventory.size():
		if p.inventory[i]["id"] == "arrow": idx = i
	tw.send(p, {"t": Proto.C_EQUIP, "inv": idx})
	assert_true(int(p.equipment["ammo"]["count"]) >= 80, "same ammo merges into the ammo slot")

func test_shop_buy_and_sell_validated() -> void:
	var p := tw.spawn_player("Buyer", "warrior", "town", Vector2i(30, 13))
	var brom := _npc("merchant")
	p.gold = 100
	var n0 := tw.gs.inventory.count_item(p, "health_potion")
	tw.send(p, {"t": Proto.C_SHOP_BUY, "npc": brom.id, "item": "health_potion", "count": 2})
	assert_eq(p.gold, 20)
	assert_eq(tw.gs.inventory.count_item(p, "health_potion"), n0 + 2)
	tw.send(p, {"t": Proto.C_SHOP_BUY, "npc": brom.id, "item": "health_potion", "count": 1})
	assert_eq(p.gold, 20, "not enough gold")
	tw.send(p, {"t": Proto.C_SHOP_BUY, "npc": brom.id, "item": "broadsword", "count": 1})
	assert_eq(tw.gs.inventory.count_item(p, "broadsword"), 0, "npc does not sell that")
	tw.gs.inventory.add_item(p, "wolf_pelt", 4)
	tw.send(p, {"t": Proto.C_SHOP_SELL, "npc": brom.id, "item": "wolf_pelt", "count": 4})
	assert_eq(p.gold, 20 + 60, "sold loot at value")
	assert_eq(tw.gs.inventory.count_item(p, "wolf_pelt"), 0)
	tw.send(p, {"t": Proto.C_SHOP_SELL, "npc": brom.id, "item": "wolf_pelt", "count": 4})
	assert_eq(p.gold, 80, "cannot sell what you do not have")
	# too far from NPC
	var far := tw.spawn_player("Faraway", "warrior", "town", Vector2i(17, 12))
	far.gold = 1000
	tw.send(far, {"t": Proto.C_SHOP_BUY, "npc": brom.id, "item": "health_potion", "count": 1})
	assert_eq(far.gold, 1000, "range validated")

func test_npc_dialog_topics_and_shop_payload() -> void:
	var p := tw.spawn_player("Talker", "warrior", "town", Vector2i(30, 13))
	var brom := _npc("merchant")
	tw.send(p, {"t": Proto.C_NPC_TALK, "npc": brom.id, "topic": ""})
	var m = tw.last(p, Proto.S_NPC)
	assert_true(m["text"].begins_with("Welcome"), "greeting")
	tw.send(p, {"t": Proto.C_NPC_TALK, "npc": brom.id, "topic": "trade"})
	m = tw.last(p, Proto.S_NPC)
	assert_true(m.has("shop") and m["shop"]["sells"].size() > 0, "shop list")

func test_kill_quest_full_flow() -> void:
	var p := tw.spawn_player("Quester", "warrior", "town", Vector2i(31, 21), 30)
	var elsa := _npc("warden")
	tw.send(p, {"t": Proto.C_QUEST_ACCEPT, "npc": elsa.id, "quest": "rat_problem"})
	assert_eq(tw.gs.quests.state_of(p, "rat_problem"), "active")
	for i in 8:
		tw.gs.quests.on_kill(p, "rat")
	tw.gs.quests.on_kill(p, "rat")
	assert_eq(int(p.quests["rat_problem"]["progress"]["0"]), 8, "progress capped")
	var xp0 := p.xp
	var gold0 := p.gold
	var pots := tw.gs.inventory.count_item(p, "health_potion")
	tw.send(p, {"t": Proto.C_QUEST_TURN_IN, "npc": elsa.id, "quest": "rat_problem"})
	assert_eq(tw.gs.quests.state_of(p, "rat_problem"), "done")
	assert_eq(p.xp - xp0, int(tw.gs.data.quests["rat_problem"].rewards["xp"]), "the quest's XP reward")
	assert_eq(p.gold - gold0, 60)
	assert_eq(tw.gs.inventory.count_item(p, "health_potion"), pots + 5)
	tw.send(p, {"t": Proto.C_QUEST_ACCEPT, "npc": elsa.id, "quest": "rat_problem"})
	assert_eq(tw.gs.quests.state_of(p, "rat_problem"), "done", "not repeatable")

func test_collect_and_reach_quests() -> void:
	var p := tw.spawn_player("Collector", "warrior", "town", Vector2i(30, 13), 5)
	var brom := _npc("merchant")
	tw.send(p, {"t": Proto.C_QUEST_ACCEPT, "npc": brom.id, "quest": "wolf_pelts"})
	tw.send(p, {"t": Proto.C_QUEST_TURN_IN, "npc": brom.id, "quest": "wolf_pelts"})
	assert_eq(tw.gs.quests.state_of(p, "wolf_pelts"), "active", "incomplete cannot be turned in")
	tw.gs.inventory.add_item(p, "wolf_pelt", 3)
	tw.send(p, {"t": Proto.C_QUEST_TURN_IN, "npc": brom.id, "quest": "wolf_pelts"})
	assert_eq(tw.gs.quests.state_of(p, "wolf_pelts"), "done")
	assert_eq(tw.gs.inventory.count_item(p, "wolf_pelt"), 0, "collect items consumed")
	var elsa := _npc("warden")
	tw.gs.world.get_map("town").move_creature(p, Vector2i(31, 21))
	tw.send(p, {"t": Proto.C_QUEST_ACCEPT, "npc": elsa.id, "quest": "into_the_dark"})
	tw.gs.world.change_map(p, "mossy_cave", Vector2i(6, 22))
	tw.gs.world.change_map(p, "town", Vector2i(31, 21))
	tw.send(p, {"t": Proto.C_QUEST_TURN_IN, "npc": elsa.id, "quest": "into_the_dark"})
	assert_eq(tw.gs.quests.state_of(p, "into_the_dark"), "done", "reach objective")

func test_storage_deposit_withdraw() -> void:
	var depot := _obj("depot")
	var p := tw.spawn_player("Banker", "warrior", "town", depot.pos + Vector2i(0, 1))
	tw.gs.inventory.add_item(p, "orc_tusk", 7)
	var idx := p.inventory.size() - 1
	tw.send(p, {"t": Proto.C_STORAGE_DEPOSIT, "inv": idx, "count": 0})
	assert_eq(p.storage.size(), 0, "must open storage at depot first")
	tw.send(p, {"t": Proto.C_STORAGE_OPEN, "obj": depot.id})
	tw.send(p, {"t": Proto.C_STORAGE_DEPOSIT, "inv": idx, "count": 0})
	assert_eq(tw.gs.inventory.count_item(p, "orc_tusk"), 0)
	assert_eq(int(p.storage[0]["count"]), 7)
	tw.send(p, {"t": Proto.C_STORAGE_WITHDRAW, "index": 0, "count": 3})
	assert_eq(tw.gs.inventory.count_item(p, "orc_tusk"), 3)
	assert_eq(int(p.storage[0]["count"]), 4)
	tw.gs.world.get_map("town").move_creature(p, Vector2i(17, 12))
	tw.send(p, {"t": Proto.C_STORAGE_WITHDRAW, "index": 0, "count": 4})
	assert_eq(int(p.storage[0]["count"]), 4, "away from depot")

func test_boss_has_abilities_and_drops_signet() -> void:
	var lt := tw.gs.loot.roll("orc_chief")
	var has := false
	for it in lt["items"]:
		if it["id"] == "chief_signet": has = true
	assert_true(has, "boss always drops quest item")
	assert_eq(tw.gs.data.monsters["orc_chief"].size, 32, "boss sprite 32x32")
