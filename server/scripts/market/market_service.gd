class_name MarketService
extends RefCounted
## Player market (docs/MARKET.md, D-057), opened at a depot.
## - Sell offers take the items out of the seller's depot when created; buy offers take the
##   gold out of the buyer's purse. A fee (fee_pct of the total, between fee_min and fee_max)
##   is paid on creation and never refunded.
## - Accepting an offer (any part of its amount) trades at the offer's price. Items and the
##   bought items go to the receiver's depot (no slot limit for deliveries); the money of a sale
##   goes to the seller's bank account (D-061); money is paid with the coins carried, then the bank. Characters that
##   are offline get their deliveries when they log in (mail kept in the market document).
## - Offers end after offer_days; what is left goes back to its owner the same way.
## - One market for the whole server, saved in data/market/market.json after every change.
## Every rule is checked here; the client only says which offer and how many.

var gs: GameServer
var doc := {}
var _next_expire_check := 0

const FEE_PCT := 0.02
const FEE_MIN := 20
const FEE_MAX := 1000000
const OFFER_DAYS := 30
const MAX_OFFERS := 100              # active offers per character
const MAX_AMOUNT := 10000
const MAX_PRICE := 100000000
const STATS_DAYS := 30
const HISTORY_KEEP := 200            # trades kept per item for the statistics
const PERSONAL_KEEP := 40            # lines of personal history per character

func _init(p_gs: GameServer) -> void:
	gs = p_gs
	reload()

func reload() -> void:
	var d = gs.persistence.backend.load_doc("market", "market")
	doc = d if d is Dictionary else {}
	for k in ["offers", "mail", "history", "personal"]:
		if not doc.get(k) is Dictionary:
			doc[k] = {}
	doc["next_id"] = int(doc.get("next_id", 1))

func save() -> void:
	if not gs.persistence.backend.save_doc("market", "market", doc):
		gs.log.error("market", "could not save the market")

static func fee_for(total: int) -> int:
	return clampi(int(ceil(total * FEE_PCT)), FEE_MIN, FEE_MAX)

static func key_of(id: String, tier: int) -> String:
	return "%s/%d" % [id, tier]

## Items that can be traded: real items, not quest items, not training gear (charges).
func marketable(id: String) -> bool:
	var d := gs.data.item(id)
	return d != null and d.type != "quest" and d.training == null and not Coins.is_coin(id)   # money is not a ware

func _at_depot(p: ServerPlayer) -> bool:
	var o := gs.world.get_object(p.storage_obj_id)
	if o != null and o.type == "depot" and o.map_id == p.map_id and GridUtil.dist(o.pos, p.pos) <= gs.data.combat.object_interact_range:
		return true
	gs.notice(p, "The market is reached from a depot.", "error")
	return false

# ---- depot helpers ------------------------------------------------------------------------
func depot_count(p: ServerPlayer, id: String, tier: int) -> int:
	var n := 0
	for st in p.storage:
		if str(st["id"]) == id and int(st.get("tier", 0)) == tier and not st.has("charges"):
			n += int(st["count"])
	return n

func _take_from_depot(p: ServerPlayer, id: String, tier: int, amount: int) -> void:
	var left := amount
	for i in range(p.storage.size() - 1, -1, -1):
		var st: Dictionary = p.storage[i]
		if str(st["id"]) != id or int(st.get("tier", 0)) != tier or st.has("charges"):
			continue
		var take := mini(left, int(st["count"]))
		st["count"] = int(st["count"]) - take
		left -= take
		if int(st["count"]) <= 0:
			p.storage.remove_at(i)
		if left <= 0:
			break

## Deliveries ignore the depot's slot limit (like an inbox).
func _put_in_depot(p: ServerPlayer, id: String, tier: int, amount: int) -> void:
	gs.inventory.add_to_list(p.storage, 1 << 30, id, amount, -1, tier)

# ---- deliveries (online now, or kept until the character logs in) -------------------------
func _deliver(name: String, gold: int, id := "", tier := 0, amount := 0) -> void:
	var p := gs.world.find_player_by_name(name)
	if p != null:
		if gold > 0:
			p.bank += gold                   # sales and returned money go to the bank (D-061)
		if amount > 0:
			_put_in_depot(p, id, tier, amount)
		p.dirty_inv = true
		p.dirty_self = true
		if p.storage_obj_id != 0 and gs.world.get_object(p.storage_obj_id) != null:
			gs.storage.send_state(p)
		gs.player_sessions.save_player(p)
		return
	var k := name.to_lower()
	var m: Dictionary = doc["mail"].get(k, {"name": name, "gold": 0, "items": []})
	m["gold"] = int(m.get("gold", 0)) + gold
	if amount > 0:
		m["items"].append({"id": id, "tier": tier, "count": amount})
	doc["mail"][k] = m

## At login: what was bought, sold or returned while the character was away.
func on_login(p: ServerPlayer) -> void:
	var k := p.name.to_lower()
	if not doc["mail"].has(k):
		return
	var m: Dictionary = doc["mail"][k]
	doc["mail"].erase(k)
	if int(m.get("gold", 0)) > 0:
		p.bank += int(m["gold"])
	p.stats["market_sold"] = int(p.stats.get("market_sold", 0)) + int(m.get("sales", 0))
	for it in m.get("items", []):
		_put_in_depot(p, str(it["id"]), int(it.get("tier", 0)), int(it["count"]))
	p.dirty_inv = true
	p.dirty_self = true
	save()
	gs.player_sessions.save_player(p)
	gs.system_msg(p, "Market: deliveries arrived while you were away (gold in your bank account, items in your depot).")

# ---- requests -----------------------------------------------------------------------------
func open(p: ServerPlayer) -> void:
	if _at_depot(p):
		send_summary(p)
	else:
		gs.send(p, {"t": Proto.S_MARKET, "away": true})      # the window explains (UI audit 2026-10-21)

func create(p: ServerPlayer, kind: String, id: String, tier: int, amount: int, price: int) -> void:
	if not _at_depot(p):
		return
	if kind != "sell" and kind != "buy":
		gs.anticheat(p, "market kind"); return
	if not marketable(id):
		gs.notice(p, "That item cannot be traded on the market.", "error"); return
	if tier < 0 or tier > ForgeRules.max_tier(gs.data.item(id), gs.data.forge_cfg):
		gs.anticheat(p, "market tier"); return
	if amount < 1 or amount > MAX_AMOUNT or price < 1 or price > MAX_PRICE:
		gs.notice(p, "Amount 1-%d, price 1-%d gold." % [MAX_AMOUNT, MAX_PRICE], "error"); return
	if _offers_of(p.name).size() >= MAX_OFFERS:
		gs.notice(p, "You already have %d offers on the market." % MAX_OFFERS, "error"); return
	var total := amount * price
	var fee := fee_for(total)
	if kind == "sell":
		if depot_count(p, id, tier) < amount:
			gs.notice(p, "You do not have that many in your depot.", "error"); return
		if gs.inventory.funds(p) < fee:
			gs.notice(p, "The market fee is %d gold." % fee, "error"); return
		var why := gs.inventory.pay(p, fee)
		if why != "":
			gs.notice(p, why, "error"); return
		_take_from_depot(p, id, tier, amount)
	else:
		if gs.inventory.funds(p) < total + fee:
			gs.notice(p, "You need %d gold (offer %d + fee %d)." % [total + fee, total, fee], "error"); return
		var why2 := gs.inventory.pay(p, total + fee)
		if why2 != "":
			gs.notice(p, why2, "error"); return
	var oid := int(doc["next_id"])
	doc["next_id"] = oid + 1
	doc["offers"][str(oid)] = {"id": oid, "kind": kind, "item": id, "tier": tier, "amount": amount, "price": price,
		"owner": p.name, "account": p.account, "created": gs.unix_time(), "expires": gs.unix_time() + OFFER_DAYS * 86400}
	p.dirty_inv = true
	p.dirty_self = true
	save()
	gs.player_sessions.save_player(p)
	_personal(p.name, "%s offer: %dx %s for %s gold each (fee %d)" % [kind.capitalize(), amount, _item_label(id, tier), UiKitless.num(price), fee])
	gs.log.info("market", "%s created %s offer #%d %dx %s @%d (fee %d)" % [p.name, kind, oid, amount, key_of(id, tier), price, fee])
	gs.notice(p, "Offer created.", "info")
	gs.storage.send_state(p)
	send_item(p, id, tier)
	send_summary(p)

func accept(p: ServerPlayer, oid: int, amount: int) -> void:
	if not _at_depot(p):
		return
	var o: Dictionary = doc["offers"].get(str(oid), {})
	if o.is_empty():
		gs.notice(p, "That offer is no longer there.", "error"); return
	if str(o["account"]) == p.account:
		gs.notice(p, "You cannot accept your own offers.", "error"); return
	if amount < 1 or amount > int(o["amount"]):
		gs.notice(p, "Choose an amount between 1 and %d." % int(o["amount"]), "error"); return
	var id := str(o["item"])
	var tier := int(o["tier"])
	var total := amount * int(o["price"])
	if str(o["kind"]) == "sell":
		# the player buys from a seller
		if gs.inventory.funds(p) < total:
			gs.notice(p, "You need %d gold." % total, "error"); return
		var why3 := gs.inventory.pay(p, total)
		if why3 != "":
			gs.notice(p, why3, "error"); return
		_put_in_depot(p, id, tier, amount)
		_deliver(str(o["owner"]), total)
		_personal(p.name, "Bought %dx %s for %s gold" % [amount, _item_label(id, tier), UiKitless.num(total)])
		_personal(str(o["owner"]), "Sold %dx %s for %s gold" % [amount, _item_label(id, tier), UiKitless.num(total)])
		_count_sale(str(o["owner"]))
	else:
		# the player sells to a buyer (the gold is already held by the offer)
		if depot_count(p, id, tier) < amount:
			gs.notice(p, "You do not have that many in your depot.", "error"); return
		_take_from_depot(p, id, tier, amount)
		p.bank += total                          # the sale's money goes to the bank (D-061)
		p.dirty_self = true
		_deliver(str(o["owner"]), 0, id, tier, amount)
		_personal(p.name, "Sold %dx %s for %s gold" % [amount, _item_label(id, tier), UiKitless.num(total)])
		_count_sale(p.name)
		_personal(str(o["owner"]), "Bought %dx %s for %s gold" % [amount, _item_label(id, tier), UiKitless.num(total)])
	o["amount"] = int(o["amount"]) - amount
	if int(o["amount"]) <= 0:
		doc["offers"].erase(str(oid))
	_record(id, tier, int(o["price"]), amount)
	p.dirty_inv = true
	p.dirty_self = true
	save()
	gs.player_sessions.save_player(p)
	gs.log.info("market", "%s accepted %s offer #%d of %s: %dx %s @%d" % [p.name, o["kind"], oid, o["owner"], amount, key_of(id, tier), int(o["price"])])
	gs.notice(p, "Trade done.", "info")
	var sold := gs.data.item(id)
	gs.metrics.event("market_sale", p, {"item": id, "n": amount, "price": int(o["price"]), "pet_token": sold != null and sold.type == "pet_token"})
	gs.storage.send_state(p)
	send_item(p, id, tier)
	send_summary(p)

func cancel(p: ServerPlayer, oid: int) -> void:
	if not _at_depot(p):
		return
	var o: Dictionary = doc["offers"].get(str(oid), {})
	if o.is_empty() or str(o["owner"]).to_lower() != p.name.to_lower():
		gs.notice(p, "That offer is no longer there.", "error"); return
	_end_offer(o, "Cancelled")
	save()
	gs.notice(p, "Offer cancelled. The fee is not returned.", "info")
	gs.storage.send_state(p)
	send_summary(p)

## Gives back what is left of an offer to its owner (items to the depot, gold to the purse).
func _end_offer(o: Dictionary, why: String) -> void:
	doc["offers"].erase(str(o["id"]))
	var left := int(o["amount"])
	if left > 0:
		if str(o["kind"]) == "sell":
			_deliver(str(o["owner"]), 0, str(o["item"]), int(o["tier"]), left)
		else:
			_deliver(str(o["owner"]), left * int(o["price"]))
	_personal(str(o["owner"]), "%s %s offer: %dx %s returned" % [why, o["kind"], left, _item_label(str(o["item"]), int(o["tier"]))])
	gs.log.info("market", "%s offer #%d of %s (%d left)" % [why.to_lower(), int(o["id"]), o["owner"], left])

func tick() -> void:
	if gs.now_ms < _next_expire_check:
		return
	_next_expire_check = gs.now_ms + 60000
	var now := gs.unix_time()
	var any := false
	for o in doc["offers"].values().duplicate():
		if int(o["expires"]) <= now:
			_end_offer(o, "Expired")
			any = true
	if any:
		save()

# ---- statistics and history ---------------------------------------------------------------
## One more market sale for the seller (achievements); an offline seller gets it at login
## through the mail ("sales").
func _count_sale(name: String) -> void:
	var p := gs.world.find_player_by_name(name)
	if p:
		p.stats["market_sold"] = int(p.stats.get("market_sold", 0)) + 1
		return
	var k := name.to_lower()
	var m: Dictionary = doc["mail"].get(k, {"name": name, "gold": 0, "items": []})
	m["sales"] = int(m.get("sales", 0)) + 1
	doc["mail"][k] = m
func _record(id: String, tier: int, price: int, amount: int) -> void:
	var k := key_of(id, tier)
	var h: Array = doc["history"].get(k, [])
	h.append([gs.unix_time(), price, amount])
	while h.size() > HISTORY_KEEP:
		h.pop_front()
	doc["history"][k] = h

func stats(id: String, tier: int) -> Dictionary:
	var since := gs.unix_time() - STATS_DAYS * 86400
	var n := 0
	var sum := 0
	var lo := 0
	var hi := 0
	for e in doc["history"].get(key_of(id, tier), []):
		if int(e[0]) < since:
			continue
		var pr := int(e[1])
		n += int(e[2])
		sum += pr * int(e[2])
		lo = pr if lo == 0 else mini(lo, pr)
		hi = maxi(hi, pr)
	return {"sold": n, "avg": sum / n if n > 0 else 0, "min": lo, "max": hi}

func _personal(name: String, line: String) -> void:
	var k := name.to_lower()
	var a: Array = doc["personal"].get(k, [])
	a.append([gs.unix_time(), line])
	while a.size() > PERSONAL_KEEP:
		a.pop_front()
	doc["personal"][k] = a

func _item_label(id: String, tier: int) -> String:
	var d := gs.data.item(id)
	return (d.name if d else id) + (" (tier %d)" % tier if tier > 0 else "")

func _offers_of(name: String) -> Array:
	var out: Array = []
	for o in doc["offers"].values():
		if str(o["owner"]).to_lower() == name.to_lower():
			out.append(o)
	return out

static func _public(o: Dictionary) -> Dictionary:
	return {"oid": int(o["id"]), "kind": o["kind"], "item": o["item"], "tier": int(o["tier"]), "amount": int(o["amount"]),
		"price": int(o["price"]), "owner": o["owner"], "expires": int(o["expires"])}

# ---- replies ------------------------------------------------------------------------------
## Everything on the market (one line per item and tier), the player's offers, depot and history.
func send_summary(p: ServerPlayer) -> void:
	var listed := {}
	for o in doc["offers"].values():
		var k := key_of(str(o["item"]), int(o["tier"]))
		var e: Dictionary = listed.get(k, {"item": o["item"], "tier": int(o["tier"]), "sells": 0, "buys": 0, "low_sell": 0, "high_buy": 0})
		if str(o["kind"]) == "sell":
			e["sells"] = int(e["sells"]) + int(o["amount"])
			e["low_sell"] = int(o["price"]) if int(e["low_sell"]) == 0 else mini(int(e["low_sell"]), int(o["price"]))
		else:
			e["buys"] = int(e["buys"]) + int(o["amount"])
			e["high_buy"] = maxi(int(e["high_buy"]), int(o["price"]))
		listed[k] = e
	var depot := {}
	for st in p.storage:
		if marketable(str(st["id"])) and not st.has("charges"):
			var k2 := key_of(str(st["id"]), int(st.get("tier", 0)))
			depot[k2] = int(depot.get(k2, 0)) + int(st["count"])
	gs.send(p, {"t": Proto.S_MARKET, "gold": p.gold, "listed": listed.values(), "depot": depot,
		"mine": _offers_of(p.name).map(func(o): return _public(o)),
		"history": doc["personal"].get(p.name.to_lower(), []).duplicate(),
		"fee": [FEE_PCT, FEE_MIN, FEE_MAX], "days": OFFER_DAYS})

## The offers and statistics of one item (and tier).
func send_item(p: ServerPlayer, id: String, tier: int) -> void:
	if not marketable(id):
		return
	var sells: Array = []
	var buys: Array = []
	for o in doc["offers"].values():
		if str(o["item"]) == id and int(o["tier"]) == tier:
			(sells if str(o["kind"]) == "sell" else buys).append(_public(o))
	sells.sort_custom(func(a, b): return int(a["price"]) < int(b["price"]))
	buys.sort_custom(func(a, b): return int(a["price"]) > int(b["price"]))
	gs.send(p, {"t": Proto.S_MARKET_ITEM, "item": id, "tier": tier, "sells": sells, "buys": buys,
		"stats": stats(id, tier), "depot": depot_count(p, id, tier)})

func item_request(p: ServerPlayer, id: String, tier: int) -> void:
	if _at_depot(p):
		send_item(p, id, tier)

class UiKitless:
	## 12345 -> "12,345" (server-side text).
	static func num(n: int) -> String:
		var s := str(absi(n))
		var out := ""
		while s.length() > 3:
			out = "," + s.right(3) + out
			s = s.left(s.length() - 3)
		return ("-" if n < 0 else "") + s + out
