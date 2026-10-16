extends TestCase
## Safe trade (lot L6, docs/tibia_reference): invite, both offer, both accept, the swap is atomic;
## any change clears the accepts; nothing is ever created or lost.

var tw: TestWorld

func before_each() -> void:
	tw = TestWorld.make()

func _pair() -> Array:
	var a := tw.spawn_player("Ana", "warrior", "town", Vector2i(30, 30))
	var b := tw.spawn_player("Beto", "warrior", "town", Vector2i(31, 30))
	a.inventory.clear()
	b.inventory.clear()
	a.inventory.append({"id": "health_potion", "count": 10})
	b.inventory.append({"id": "crawler_fang", "count": 3})
	return [a, b]

func _t(p: ServerPlayer, m: Dictionary) -> void:
	m["t"] = Proto.C_TRADE
	tw.send(p, m)

func _count(p: ServerPlayer, id: String) -> int:
	var n := 0
	for st in p.inventory:
		if str(st["id"]) == id:
			n += int(st.get("count", 1))
	return n

func _open(a: ServerPlayer, b: ServerPlayer) -> void:
	_t(a, {"op": "request", "id": b.id})
	_t(b, {"op": "join"})

func _last_state(p: ServerPlayer) -> String:
	var m = tw.last(p, Proto.S_TRADE)
	return str(m["state"]) if m != null else ""

func test_a_full_trade_swaps_and_conserves_everything() -> void:
	var ab := _pair()
	var a: ServerPlayer = ab[0]
	var b: ServerPlayer = ab[1]
	_t(a, {"op": "request", "id": b.id})
	assert_eq(_last_state(b), "invite", "b is invited")
	_t(b, {"op": "join"})
	assert_eq(_last_state(a), "open")
	_t(a, {"op": "offer", "items": [{"i": 0, "n": 7}]})
	_t(b, {"op": "offer", "items": [{"i": 0}]})
	var seen = tw.last(b, Proto.S_TRADE)
	assert_eq(seen["theirs"]["items"][0]["n"], 7, "b sees a's offer")
	_t(a, {"op": "accept"})
	assert_eq(_count(a, "crawler_fang"), 0, "one accept is not enough")
	_t(b, {"op": "accept"})
	assert_eq(_count(a, "health_potion"), 3)
	assert_eq(_count(a, "crawler_fang"), 3)
	assert_eq(_count(b, "health_potion"), 7)
	assert_eq(_count(b, "crawler_fang"), 0)
	assert_eq(_last_state(a), "done")
	assert_true(tw.gs.trade.trade_of(a) == null and tw.gs.trade.trade_of(b) == null, "the trade is over")

func test_changing_an_offer_clears_both_accepts() -> void:
	var ab := _pair()
	var a: ServerPlayer = ab[0]
	var b: ServerPlayer = ab[1]
	_open(a, b)
	_t(a, {"op": "offer", "items": [{"i": 0, "n": 5}]})
	_t(b, {"op": "offer", "items": [{"i": 0}]})
	_t(a, {"op": "accept"})
	_t(b, {"op": "offer", "items": [{"i": 0, "n": 1}]})      # b lowers the offer after a accepted
	assert_false(tw.last(a, Proto.S_TRADE)["mine"]["accepted"], "a's accept was cleared")
	_t(b, {"op": "accept"})
	assert_eq(_count(a, "crawler_fang"), 0, "no swap on b's accept alone")
	_t(a, {"op": "accept"})
	assert_eq(_count(a, "crawler_fang"), 1, "the swap uses the new offer")

func test_an_item_changed_after_the_offer_cancels_without_moving_anything() -> void:
	var ab := _pair()
	var a: ServerPlayer = ab[0]
	var b: ServerPlayer = ab[1]
	_open(a, b)
	_t(a, {"op": "offer", "items": [{"i": 0, "n": 10}]})
	_t(b, {"op": "offer", "items": [{"i": 0}]})
	a.inventory[0]["count"] = 4                            # used 6 potions meanwhile
	_t(a, {"op": "accept"})
	_t(b, {"op": "accept"})
	assert_eq(_count(a, "health_potion"), 4)
	assert_eq(_count(b, "crawler_fang"), 3, "nothing moved")
	assert_eq(_last_state(a), "closed")
	assert_true(str(tw.last(a, Proto.S_TRADE)["reason"]).contains("changed"))

func test_no_room_cancels_and_keeps_both_backpacks() -> void:
	var ab := _pair()
	var a: ServerPlayer = ab[0]
	var b: ServerPlayer = ab[1]
	for i in tw.gs.inventory.slots(b) - 1:
		b.inventory.append({"id": "blank_rune", "count": 1})
	_open(a, b)
	_t(a, {"op": "offer", "items": [{"i": 0, "n": 10}]})    # b's backpack is full and gives nothing
	_t(a, {"op": "accept"})
	_t(b, {"op": "accept"})
	assert_eq(_count(a, "health_potion"), 10)
	assert_eq(_count(b, "health_potion"), 0)
	assert_true(str(tw.last(b, Proto.S_TRADE)["reason"]).contains("no room"))

func test_walking_away_leaving_and_expired_invites_end_it() -> void:
	var ab := _pair()
	var a: ServerPlayer = ab[0]
	var b: ServerPlayer = ab[1]
	_open(a, b)
	tw.gs.world.get_map("town").move_creature(b, Vector2i(38, 30))
	tw.advance(600)
	assert_eq(_last_state(a), "closed", "too far apart")
	tw.gs.world.get_map("town").move_creature(b, Vector2i(31, 30))
	_t(a, {"op": "request", "id": b.id})
	tw.advance(TradeService.INVITE_MS + 600)
	assert_true(str(tw.last(a, Proto.S_TRADE)["reason"]).contains("expired"))
	_open(a, b)
	tw.gs.player_sessions.logout(b, "logout")
	assert_true(str(tw.last(a, Proto.S_TRADE)["reason"]).contains("left"))

func test_refusals() -> void:
	var ab := _pair()
	var a: ServerPlayer = ab[0]
	var b: ServerPlayer = ab[1]
	var c := tw.spawn_player("Caio", "warrior", "town", Vector2i(30, 31))
	_open(a, b)
	tw.clear_msgs()
	_t(c, {"op": "request", "id": a.id})
	assert_eq(str(tw.last(c, Proto.S_NOTICE)["text"]), "Ana cannot trade right now.", "already trading")
	a.inventory.append({"id": QUEST_ITEM, "count": 1})
	tw.send(c, {"t": Proto.C_FRIENDS, "op": "ignore", "name": "Beto"})
	tw.gs.trade.cancel_for(a, "test")
	_t(b, {"op": "request", "id": c.id})
	assert_eq(str(tw.last(b, Proto.S_NOTICE)["text"]), "Caio cannot trade right now.", "ignored")
	_open(a, b)
	_t(a, {"op": "offer", "items": [{"i": a.inventory.size() - 1}]})
	assert_eq(tw.last(b, Proto.S_TRADE)["theirs"]["items"].size(), 0, "quest items are not offered")
	_t(a, {"op": "offer", "items": [{"i": 0, "n": 999}]})
	assert_eq(tw.last(b, Proto.S_TRADE)["theirs"]["items"][0]["n"], 10, "more than the stack: capped")

const QUEST_ITEM := "orc_war_orders"
