extends TestCase
## Player market (docs/MARKET.md, D-057): offers made at a depot, escrow, the fee, partial
## trades, deliveries to offline characters, cancel, expiry, statistics, and the checks.

var tw: TestWorld

func before_each() -> void:
	tw = TestWorld.make()

## A character standing at a depot with the depot open.
func _trader(name: String, gold := 100000) -> ServerPlayer:
	var dep: WorldEntities.WorldObject = null
	for o in tw.gs.world.objects.values():
		if o.type == "depot":
			dep = o
			break
	var p := tw.spawn_player(name, "warrior", dep.map_id, dep.pos + Vector2i(0, 1), 30)
	p.gold = gold
	p.storage.clear()
	tw.send(p, {"t": Proto.C_STORAGE_OPEN, "obj": dep.id})
	return p

## Money carried, coins in the depot and the bank balance (sales are paid into the bank, D-061).
func _wealth(p: ServerPlayer) -> int:
	return p.gold + Coins.total(p.storage) + p.bank

func _offer(p: ServerPlayer, kind: String, item: String, amount: int, price: int, tier := 0) -> void:
	tw.send(p, {"t": Proto.C_MARKET_CREATE, "kind": kind, "item": item, "tier": tier, "amount": amount, "price": price})

func _only_offer() -> Dictionary:
	var offers: Array = tw.gs.market.doc["offers"].values()
	return offers[0] if offers.size() == 1 else {}

func test_sell_offer_escrow_fee_and_partial_buy() -> void:
	var s := _trader("Seller")
	var b := _trader("Buyer")
	tw.gs.inventory.add_to_list(s.storage, 999, "wolf_pelt", 30)
	_offer(s, "sell", "wolf_pelt", 20, 100)
	var o := _only_offer()
	assert_eq(int(o["amount"]), 20)
	assert_eq(tw.gs.market.depot_count(s, "wolf_pelt", 0), 10, "20 pelts left the depot")
	assert_eq(s.gold, 100000 - MarketService.fee_for(2000), "fee paid on creation (2%, at least 20)")
	assert_eq(MarketService.fee_for(2000), 40)
	assert_eq(MarketService.fee_for(100), 20, "minimum fee")
	tw.send(b, {"t": Proto.C_MARKET_ACCEPT, "oid": int(o["id"]), "amount": 5})
	assert_eq(tw.gs.market.depot_count(b, "wolf_pelt", 0), 5, "bought pelts are in the buyer's depot")
	assert_eq(b.gold, 100000 - 500)
	assert_eq(_wealth(s), 100000 - 40 + 500, "the seller got the gold (as coins in the depot)")
	assert_eq(int(_only_offer()["amount"]), 15, "the rest stays on offer")
	var st := tw.gs.market.stats("wolf_pelt", 0)
	assert_eq(int(st["sold"]), 5)
	assert_eq(int(st["avg"]), 100)

func test_buy_offer_holds_the_gold_and_a_seller_fills_it() -> void:
	var b := _trader("Collector")
	var s := _trader("Hunter")
	_offer(b, "buy", "orc_tusk", 10, 50)
	assert_eq(b.gold, 100000 - 500 - 20, "offer total and fee taken")
	var o := _only_offer()
	tw.send(s, {"t": Proto.C_MARKET_ACCEPT, "oid": int(o["id"]), "amount": 4})
	assert_eq(int(_only_offer()["amount"]), 10, "no tusks in the depot: nothing sold")
	tw.gs.inventory.add_to_list(s.storage, 999, "orc_tusk", 4)
	tw.send(s, {"t": Proto.C_MARKET_ACCEPT, "oid": int(o["id"]), "amount": 4})
	assert_eq(_wealth(s), 100000 + 200, "the sale is paid into the seller's bank")
	assert_eq(tw.gs.market.depot_count(b, "orc_tusk", 0), 4, "delivered to the buyer's depot")
	assert_eq(int(_only_offer()["amount"]), 6)
	# cancel: the held gold comes back, the fee does not
	tw.send(b, {"t": Proto.C_MARKET_CANCEL, "oid": int(o["id"])})
	assert_true(_only_offer().is_empty())
	assert_eq(_wealth(b), 100000 - 20 - 200, "only the fee and the bought tusks were paid")

func test_offline_owner_gets_deliveries_at_login() -> void:
	var s := _trader("Absent")
	tw.gs.inventory.add_to_list(s.storage, 999, "wolf_pelt", 3)
	_offer(s, "sell", "wolf_pelt", 3, 1000)
	var gold_after_fee := s.gold
	tw.gs.player_sessions.save_player(s)
	tw.gs.world.remove_player(s)                   # the seller goes offline
	var b := _trader("Present")
	tw.send(b, {"t": Proto.C_MARKET_ACCEPT, "oid": int(_only_offer()["id"]), "amount": 3})
	assert_eq(b.gold, 100000 - 3000)
	assert_eq(int(tw.gs.market.doc["mail"]["absent"]["gold"]), 3000, "kept for the offline seller")
	var back := ServerPlayer.from_record(tw.gs.persistence.load_character("Absent"))
	back.voc = tw.gs.data.vocations["warrior"]
	back.id = tw.gs.world.new_id()
	tw.gs.market.on_login(back)
	assert_eq(_wealth(back), gold_after_fee + 3000, "delivered at login (coins in the depot)")
	assert_false(tw.gs.market.doc["mail"].has("absent"))

func test_tiered_items_trade_as_their_own_listing() -> void:
	var s := _trader("Forger")
	var b := _trader("Knight")
	tw.gs.inventory.add_to_list(s.storage, 999, "rimeglass_blade", 1, -1, 2)
	tw.gs.inventory.add_to_list(s.storage, 999, "rimeglass_blade", 1)
	_offer(s, "sell", "rimeglass_blade", 2, 5000, 2)
	assert_true(_only_offer().is_empty(), "only one tier-2 blade in the depot")
	_offer(s, "sell", "rimeglass_blade", 1, 5000, 2)
	assert_eq(int(_only_offer()["tier"]), 2)
	assert_eq(tw.gs.market.depot_count(s, "rimeglass_blade", 0), 1, "the tier-0 blade stays")
	tw.send(b, {"t": Proto.C_MARKET_ACCEPT, "oid": int(_only_offer()["id"]), "amount": 1})
	assert_eq(tw.gs.market.depot_count(b, "rimeglass_blade", 2), 1, "the buyer gets it with its tier")

func test_rules_are_enforced() -> void:
	var s := _trader("Rogue")
	tw.gs.inventory.add_to_list(s.storage, 999, "wolf_pelt", 5)
	_offer(s, "sell", "wolf_pelt", 5, 0)
	_offer(s, "sell", "wolf_pelt", 0, 10)
	_offer(s, "sell", "wolf_pelt", 6, 10)
	_offer(s, "sell", "training_sword", 1, 10)
	_offer(s, "sell", "nonexistent", 1, 10)
	_offer(s, "bid", "wolf_pelt", 1, 10)
	_offer(s, "buy", "wolf_pelt", 1, 10000000)
	assert_eq(tw.gs.market.doc["offers"].size(), 0, "bad prices, amounts, items, kinds and no money: refused")
	_offer(s, "sell", "wolf_pelt", 5, 10)
	tw.send(s, {"t": Proto.C_MARKET_ACCEPT, "oid": int(_only_offer()["id"]), "amount": 1})
	assert_eq(int(_only_offer()["amount"]), 5, "nobody buys from himself")
	var other := _trader("Other")
	tw.send(other, {"t": Proto.C_MARKET_CANCEL, "oid": int(_only_offer()["id"])})
	assert_false(_only_offer().is_empty(), "only the owner cancels")
	tw.send(other, {"t": Proto.C_MARKET_ACCEPT, "oid": int(_only_offer()["id"]), "amount": 9})
	assert_eq(int(_only_offer()["amount"]), 5, "cannot take more than offered")
	# away from a depot nothing works
	tw.gs.world.change_map(other, "town", tw.gs.data.maps["town"].spawn_point)
	tw.send(other, {"t": Proto.C_MARKET_ACCEPT, "oid": int(_only_offer()["id"]), "amount": 1})
	assert_eq(int(_only_offer()["amount"]), 5, "the market is reached from a depot")

func test_offers_expire_and_go_back() -> void:
	var s := _trader("Patient")
	tw.gs.inventory.add_to_list(s.storage, 999, "wolf_pelt", 4)
	_offer(s, "sell", "wolf_pelt", 4, 10)
	assert_eq(tw.gs.market.depot_count(s, "wolf_pelt", 0), 0)
	tw.gs.unix_offset += MarketService.OFFER_DAYS * 86400 + 1
	tw.advance(61000, 1000)
	assert_true(_only_offer().is_empty(), "expired")
	assert_eq(tw.gs.market.depot_count(s, "wolf_pelt", 0), 4, "back in the depot")

func test_the_market_is_saved() -> void:
	var s := _trader("Keeper")
	tw.gs.inventory.add_to_list(s.storage, 999, "wolf_pelt", 2)
	_offer(s, "sell", "wolf_pelt", 2, 10)
	tw.gs.market.doc = {}
	tw.gs.market.reload()
	assert_eq(int(_only_offer()["amount"]), 2, "offers come back from the saved document")

func test_summary_and_item_view() -> void:
	var s := _trader("Lister")
	tw.gs.inventory.add_to_list(s.storage, 999, "wolf_pelt", 6)
	_offer(s, "sell", "wolf_pelt", 3, 12)
	_offer(s, "sell", "wolf_pelt", 2, 10)
	tw.send(s, {"t": Proto.C_MARKET_OPEN})
	var m = tw.last(s, Proto.S_MARKET)
	assert_eq(m["listed"].size(), 1)
	assert_eq(int(m["listed"][0]["sells"]), 5)
	assert_eq(int(m["listed"][0]["low_sell"]), 10)
	assert_eq(m["mine"].size(), 2)
	assert_eq(int(m["depot"]["wolf_pelt/0"]), 1)
	tw.send(s, {"t": Proto.C_MARKET_ITEM, "item": "wolf_pelt", "tier": 0})
	var it = tw.last(s, Proto.S_MARKET_ITEM)
	assert_eq(int(it["sells"][0]["price"]), 10, "cheapest first")
