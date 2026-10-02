extends TestCase
## Money as items (docs/MONEY.md, D-060): Gold, Platinum and Crystal Marks in the backpack,
## stacks of 100, paying with change, receiving, the banker, loot and the old-save migration.

var tw: TestWorld

func before_each() -> void:
	tw = TestWorld.make()

func _count(p: ServerPlayer, id: String) -> int:
	return tw.gs.inventory.count_item(p, id)

func _banker() -> WorldEntities.ServerNpc:
	for c in tw.gs.world.entities.values():
		if c is WorldEntities.ServerNpc and c.def.banker:
			return c
	return null

func test_coins_are_items_that_take_slots() -> void:
	var p := tw.spawn_player("Purse", "warrior", "town", Vector2i(-1, -1), 10)
	p.inventory.clear()
	tw.gs.inventory.add_item(p, Coins.GOLD, 250)
	assert_eq(p.inventory.size(), 3, "250 Gold Marks = 3 stacks (100 each)")
	assert_eq(p.gold, 250, "the money is the value of the coins")
	var d := tw.gs.data.item(Coins.CRYSTAL)
	assert_eq(d.max_stack, 100)
	assert_eq(d.icon_for(1), "crystal_mark")
	assert_eq(d.icon_for(5), "crystal_mark_few", "a small pile")
	assert_eq(d.icon_for(60), "crystal_mark_many", "a big pile")

func test_new_characters_start_with_coins() -> void:
	var rec := tw.gs.auth.new_character_record("Fresh", "acc_fresh", "warrior")
	assert_false(rec.has("gold"))
	assert_eq(Coins.total(rec["inventory"]), tw.gs.data.character.start_gold)

func test_paying_takes_small_coins_first_and_gives_change() -> void:
	var p := tw.spawn_player("Payer", "warrior", "town", Vector2i(-1, -1), 10)
	p.inventory.clear()
	tw.gs.inventory.add_item(p, Coins.GOLD, 30)
	tw.gs.inventory.add_item(p, Coins.PLATINUM, 5)
	assert_eq(tw.gs.inventory.pay(p, 150), "")
	assert_eq(p.gold, 530 - 150)
	assert_eq(_count(p, Coins.GOLD), 80, "30 gold + 2 platinum taken, 80 gold back as change")
	assert_eq(_count(p, Coins.PLATINUM), 3)
	assert_ne(tw.gs.inventory.pay(p, 999), "", "not enough money")
	assert_eq(p.gold, 380, "nothing taken")
	# a crystal is broken only when needed
	p.inventory.clear()
	tw.gs.inventory.add_item(p, Coins.CRYSTAL, 1)
	assert_eq(tw.gs.inventory.pay(p, 1), "")
	assert_eq(_count(p, Coins.PLATINUM), 99)
	assert_eq(_count(p, Coins.GOLD), 99)

func test_no_room_for_change_refuses() -> void:
	var p := tw.spawn_player("Full", "warrior", "town", Vector2i(-1, -1), 10)
	p.inventory.clear()
	tw.gs.inventory.add_item(p, Coins.CRYSTAL, 1)
	while p.inventory.size() < tw.gs.inventory.slots(p):
		p.inventory.append({"id": "leather_boots", "count": 1})
	assert_ne(tw.gs.inventory.pay(p, 5), "", "the change does not fit")
	assert_eq(_count(p, Coins.CRYSTAL), 1, "nothing taken")

func test_shop_uses_coins() -> void:
	var p := tw.spawn_player("Shopper", "warrior", "town", Vector2i(-1, -1), 10)
	var npc: WorldEntities.ServerNpc = null
	for c in tw.gs.world.entities.values():
		if c is WorldEntities.ServerNpc and c.def.id == "merchant":
			npc = c
	tw.gs.world.change_map(p, npc.map_id, npc.pos + Vector2i(0, 1))
	p.inventory.clear()
	tw.gs.inventory.add_item(p, Coins.PLATINUM, 1)
	var price := tw.gs.data.item("health_potion").price
	tw.send(p, {"t": Proto.C_SHOP_BUY, "npc": npc.id, "item": "health_potion", "count": 1})
	assert_eq(_count(p, "health_potion"), 1)
	assert_eq(p.gold, 100 - price, "paid with the platinum, change in gold")
	assert_eq(_count(p, Coins.PLATINUM), 0)
	tw.send(p, {"t": Proto.C_SHOP_SELL, "npc": npc.id, "item": "health_potion", "count": 1})

func test_banker_changes_coins() -> void:
	var n := _banker()
	assert_true(n != null, "a banker stands in town")
	var p := tw.spawn_player("Changer", "warrior", n.map_id, n.pos + Vector2i(0, 1), 10)
	p.inventory.clear()
	tw.gs.inventory.add_item(p, Coins.GOLD, 250)
	tw.send(p, {"t": Proto.C_BANK_CHANGE, "npc": n.id, "coin": Coins.GOLD, "up": true, "count": 0})
	assert_eq(_count(p, Coins.PLATINUM), 2, "all: 200 gold into 2 platinum")
	assert_eq(_count(p, Coins.GOLD), 50)
	tw.send(p, {"t": Proto.C_BANK_CHANGE, "npc": n.id, "coin": Coins.PLATINUM, "up": false, "count": 1})
	assert_eq(_count(p, Coins.PLATINUM), 1)
	assert_eq(_count(p, Coins.GOLD), 150)
	tw.gs.inventory.add_item(p, Coins.PLATINUM, 99)
	tw.send(p, {"t": Proto.C_BANK_CHANGE, "npc": n.id, "coin": Coins.PLATINUM, "up": true, "count": 1})
	assert_eq(_count(p, Coins.CRYSTAL), 1, "100 platinum into a crystal")
	tw.send(p, {"t": Proto.C_BANK_CHANGE, "npc": n.id, "coin": Coins.CRYSTAL, "up": true, "count": 1})
	assert_eq(_count(p, Coins.CRYSTAL), 1, "a crystal cannot go up")
	assert_eq(p.gold, 150 + 10000, "no money is made or lost by changing")
	# away from the banker nothing happens
	tw.gs.world.change_map(p, "town", tw.gs.data.maps["town"].spawn_point)
	tw.send(p, {"t": Proto.C_BANK_CHANGE, "npc": n.id, "coin": Coins.CRYSTAL, "up": false, "count": 1})
	assert_eq(_count(p, Coins.CRYSTAL), 1)

func test_loot_gold_is_gold_marks() -> void:
	var p := tw.spawn_player("Looter", "warrior", "greenwood", Vector2i(-1, -1), 30)
	var m := tw.spawn_monster("orc", "greenwood", p.pos + Vector2i(1, 0))
	m.damage_by_player[p.id] = 10
	var c := tw.gs.loot.create_corpse(m)
	var coins := Coins.total(c.items)
	for it in c.items:
		if Coins.is_coin(str(it["id"])):
			assert_eq(str(it["id"]), Coins.GOLD, "creatures drop Gold Marks")
	var before := p.gold
	tw.gs.loot.take(p, c.id, -2)
	assert_eq(p.gold - before, coins, "the coins went to the backpack")

## A save from before coins ("gold" on the character) logs in: the gold becomes coins.
func test_old_saves_turn_gold_into_coins() -> void:
	var sid := 900
	tw.gs.on_connect(sid, "test")
	tw.gs.handle_message(sid, {"t": Proto.C_HELLO, "v": Proto.VERSION})
	tw.gs.handle_message(sid, {"t": Proto.C_REGISTER, "account": "elder", "password": "secret123"})
	tw.gs.handle_message(sid, {"t": Proto.C_LOGIN, "account": "elder", "password": "secret123"})
	tw.gs.handle_message(sid, {"t": Proto.C_CREATE_CHAR, "name": "Old Elder", "vocation": "warrior"})
	var rec: Dictionary = tw.gs.persistence.load_character("Old Elder")
	rec["inventory"] = rec["inventory"].filter(func(st): return not Coins.is_coin(str(st["id"])))
	rec["gold"] = 12345                    # the old format
	tw.gs.persistence.save_character("Old Elder", rec)
	tw.gs.handle_message(sid, {"t": Proto.C_ENTER, "name": "Old Elder"})
	var p: ServerPlayer = tw.gs.sessions[sid].player
	assert_true(p != null, "entered")
	assert_eq(p.gold, 12345, "the old gold is now coins in the backpack")
	assert_eq(_count(p, Coins.CRYSTAL), 1)
	assert_eq(_count(p, Coins.PLATINUM), 23)
	assert_eq(_count(p, Coins.GOLD), 45)
	var saved: Dictionary = tw.gs.persistence.load_character("Old Elder")
	assert_false(saved.has("gold"), "saved without gold on the character")
	assert_eq(Coins.total(saved["inventory"]), 12345)
