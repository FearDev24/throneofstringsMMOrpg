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

## Big drops come in the fewest coins (a boss's gold fills one or two slots, not seven).
func test_big_gold_drops_come_as_platinum() -> void:
	var p := tw.spawn_player("Bosser", "warrior", "greenwood", Vector2i(-1, -1), 80)
	var m := tw.spawn_monster("unspooler", "greenwood", p.pos + Vector2i(2, 0))
	m.damage_by_player[p.id] = 10
	var c := tw.gs.loot.create_corpse(m)
	var coins := Coins.total(c.items)
	assert_ge(coins, 300, "the boss drops its gold")
	var slots := 0
	for it in c.items:
		if Coins.is_coin(str(it["id"])):
			slots += 1
			if str(it["id"]) == Coins.GOLD:
				assert_lt(int(it["count"]), 100, "no full stack of Gold Marks: 100 make a Platinum Mark")
	assert_true(slots <= 2, "platinum plus the change, not one slot per hundred (%d slots)" % slots)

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

# ---- bank account and using coins (D-061) -------------------------------------------------
func _at_banker(name: String) -> ServerPlayer:
	var n := _banker()
	var p := tw.spawn_player(name, "warrior", n.map_id, n.pos + Vector2i(0, 1), 10)
	p.inventory.clear()
	return p

func test_deposit_withdraw_and_balance() -> void:
	var n := _banker()
	var p := _at_banker("Saver")
	tw.gs.inventory.add_item(p, Coins.PLATINUM, 3)
	tw.gs.inventory.add_item(p, Coins.GOLD, 50)
	tw.send(p, {"t": Proto.C_BANK, "npc": n.id, "op": "deposit", "amount": 120})
	assert_eq(p.bank, 120)
	assert_eq(p.gold, 230, "coins carried went down by 120 (change given)")
	tw.send(p, {"t": Proto.C_BANK, "npc": n.id, "op": "deposit", "amount": 0})
	assert_eq(p.bank, 350, "deposit all")
	assert_eq(p.gold, 0)
	tw.send(p, {"t": Proto.C_BANK, "npc": n.id, "op": "withdraw", "amount": 999})
	assert_eq(p.bank, 350, "cannot take more than the balance")
	tw.send(p, {"t": Proto.C_BANK, "npc": n.id, "op": "withdraw", "amount": 250})
	assert_eq(p.bank, 100)
	assert_eq(p.gold, 250, "withdrawn as coins")
	assert_eq(_count(p, Coins.PLATINUM), 2)
	var q := ServerPlayer.from_record(p.to_record())
	assert_eq(q.bank, 100, "the balance is saved")
	tw.gs.world.change_map(p, "greenwood", Vector2i(10, 12))
	tw.send(p, {"t": Proto.C_BANK, "npc": n.id, "op": "withdraw", "amount": 50})
	assert_eq(p.bank, 100, "only at a banker")

func test_transfer_to_online_and_offline_characters() -> void:
	var n := _banker()
	var p := _at_banker("Giver")
	p.bank = 1000
	var friend := tw.spawn_player("Friend", "warrior", "town", Vector2i(-1, -1), 10)
	tw.send(p, {"t": Proto.C_BANK, "npc": n.id, "op": "transfer", "amount": 300, "to": "friend"})
	assert_eq(friend.bank, 300, "online: at once")
	assert_eq(p.bank, 700)
	var away := tw.spawn_player("Away", "warrior", "town", Vector2i(-1, -1), 10)
	tw.gs.player_sessions.save_player(away)
	tw.gs.world.remove_player(away)
	tw.send(p, {"t": Proto.C_BANK, "npc": n.id, "op": "transfer", "amount": 200, "to": "Away"})
	assert_eq(int(tw.gs.persistence.load_character("Away")["bank"]), 200, "offline: into the saved character")
	assert_eq(p.bank, 500)
	tw.send(p, {"t": Proto.C_BANK, "npc": n.id, "op": "transfer", "amount": 100, "to": "Nobody Here"})
	tw.send(p, {"t": Proto.C_BANK, "npc": n.id, "op": "transfer", "amount": 100, "to": "Giver"})
	tw.send(p, {"t": Proto.C_BANK, "npc": n.id, "op": "transfer", "amount": 9999, "to": "Friend"})
	assert_eq(p.bank, 500, "unknown name, yourself or too much: refused")

func test_paying_uses_the_bank_when_coins_run_short() -> void:
	var p := tw.spawn_player("Spender", "warrior", "town", Vector2i(-1, -1), 10)
	p.inventory.clear()
	tw.gs.inventory.add_item(p, Coins.GOLD, 30)
	p.bank = 100
	assert_eq(tw.gs.inventory.funds(p), 130)
	assert_eq(tw.gs.inventory.pay(p, 80), "")
	assert_eq(p.gold, 0, "the coins carried first")
	assert_eq(p.bank, 50, "then the bank")
	assert_ne(tw.gs.inventory.pay(p, 51), "", "not enough")
	assert_eq(p.bank, 50)

func test_full_backpack_rewards_go_to_the_bank() -> void:
	var p := tw.spawn_player("Packed", "warrior", "town", Vector2i(-1, -1), 10)
	p.inventory.clear()
	while p.inventory.size() < tw.gs.inventory.slots(p):
		p.inventory.append({"id": "leather_boots", "count": 1})
	tw.gs.inventory.give_money(p, 500)
	assert_eq(p.bank, 500)

func test_using_coins_changes_them() -> void:
	var p := tw.spawn_player("Juggler", "warrior", "town", Vector2i(-1, -1), 10)
	p.inventory.clear()
	tw.gs.inventory.add_item(p, Coins.GOLD, 130)
	tw.send(p, {"t": Proto.C_USE_ITEM, "inv": 0})                 # the stack of 100
	assert_eq(_count(p, Coins.PLATINUM), 1, "100 gold > 1 platinum")
	assert_eq(_count(p, Coins.GOLD), 30)
	var pi := -1
	for i in p.inventory.size():
		if p.inventory[i]["id"] == Coins.PLATINUM: pi = i
	tw.send(p, {"t": Proto.C_USE_ITEM, "inv": pi})
	assert_eq(_count(p, Coins.PLATINUM), 0, "1 platinum > 100 gold")
	assert_eq(_count(p, Coins.GOLD), 130)
	var gi := -1
	for i in p.inventory.size():
		if p.inventory[i]["id"] == Coins.GOLD and int(p.inventory[i]["count"]) < 100: gi = i
	tw.send(p, {"t": Proto.C_USE_ITEM, "inv": gi})
	assert_eq(p.gold, 130, "fewer than 100 Gold Marks: nothing to change")
	tw.gs.inventory.add_item(p, Coins.CRYSTAL, 1)
	tw.send(p, {"t": Proto.C_USE_ITEM, "inv": p.inventory.size() - 1})
	assert_eq(_count(p, Coins.CRYSTAL), 0)
	assert_eq(_count(p, Coins.PLATINUM), 100, "a crystal breaks into 100 platinum")
	assert_eq(p.gold, 10130, "no money made or lost")
