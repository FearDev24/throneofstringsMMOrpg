class_name TradeService
extends RefCounted
## Safe trade between two players (lot L6, docs/tibia_reference; the classic two-sided accept).
##   request -> the other player gets an invite (30 s) -> join -> both offer stacks from their
##   backpack (coins too) -> both accept -> the swap happens at once, or not at all.
## Any change to an offer clears both accepts. Before the swap the server checks every offered
## stack again (same item, tier and enough of it) and simulates both backpacks on copies (room
## for what comes in); only then the real backpacks change, the same way, and both characters are
## saved. Walking away (more than RANGE tiles or another map), logging out or cancelling ends it.

const RANGE := 3
const MAX_STACKS := 12
const INVITE_MS := 30000
const CHECK_MS := 500

class Trade:
	var a: int                      # player ids: a asked, b was asked
	var b: int
	var open := false               # false while b has not joined
	var started_ms := 0
	var offers := {}                # player id -> Array of {i, id, tier, n}
	var accepted := {}              # player id -> bool

var gs: GameServer
var _by_player := {}                # player id -> Trade
var _next_check := 0

func _init(p_gs: GameServer) -> void:
	gs = p_gs

func trade_of(p: ServerPlayer) -> Trade:
	return _by_player.get(p.id)

static func tradeable(d: Defs.ItemDefinition) -> bool:
	return d != null and d.type != "quest" and d.training == null

func handle(p: ServerPlayer, m: Dictionary) -> void:
	match Proto.get_str(m, "op", 12):
		"request": request(p, Proto.get_int(m, "id", 0))
		"join": join(p)
		"offer": offer(p, m.get("items", []))
		"accept": accept(p)
		"cancel": cancel_for(p, "%s cancelled the trade." % p.name)
		_: gs.anticheat(p, "trade op")

func _near(p: ServerPlayer, o: ServerPlayer) -> bool:
	return p.map_id == o.map_id and GridUtil.dist(p.pos, o.pos) <= RANGE

func request(p: ServerPlayer, target_id: int) -> void:
	var o: ServerPlayer = gs.world.get_player(target_id)
	if o == null or o == p or not o.has_session():
		gs.notice(p, "There is nobody to trade with.", "error"); return
	if not _near(p, o):
		gs.notice(p, "Stand closer to trade (up to %d tiles)." % RANGE, "error"); return
	if trade_of(p) or trade_of(o) or gs.friends.ignores(o, p):
		gs.notice(p, "%s cannot trade right now." % o.name, "error"); return
	var t := Trade.new()
	t.a = p.id
	t.b = o.id
	t.started_ms = gs.now_ms
	t.offers = {p.id: [], o.id: []}
	t.accepted = {p.id: false, o.id: false}
	_by_player[p.id] = t
	_by_player[o.id] = t
	gs.notice(p, "You asked %s to trade." % o.name, "info")
	_send(t)

func join(p: ServerPlayer) -> void:
	var t := trade_of(p)
	if t == null or t.open or t.b != p.id:
		return
	t.open = true
	_send(t)

func offer(p: ServerPlayer, raw) -> void:
	var t := trade_of(p)
	if t == null or not t.open or not (raw is Array):
		return
	var out: Array = []
	var used := {}
	for e in raw:
		if out.size() >= MAX_STACKS:
			gs.notice(p, "At most %d stacks in one trade." % MAX_STACKS, "error")
			break
		if not (e is Dictionary):
			continue
		var i := int(e.get("i", -1))
		if i < 0 or i >= p.inventory.size() or used.has(i):
			gs.anticheat(p, "trade offer index"); return
		var st: Dictionary = p.inventory[i]
		var d := gs.data.item(str(st["id"]))
		if not tradeable(d):
			gs.notice(p, "%s cannot be traded." % (d.name if d else str(st["id"])), "error")
			continue
		var have := int(st.get("count", 1))
		var n := clampi(int(e.get("n", have)), 1, have)
		used[i] = true
		out.append({"i": i, "id": str(st["id"]), "tier": int(st.get("tier", 0)), "n": n, "charges": int(st.get("charges", -1))})
	t.offers[p.id] = out
	t.accepted[t.a] = false                  # an offer changed: both must look again
	t.accepted[t.b] = false
	_send(t)

func accept(p: ServerPlayer) -> void:
	var t := trade_of(p)
	if t == null or not t.open:
		return
	t.accepted[p.id] = true
	if t.accepted[t.a] and t.accepted[t.b]:
		_execute(t)
	else:
		_send(t)

## The offered stacks are still there, unchanged and with enough of them.
func _still_valid(p: ServerPlayer, offers: Array) -> bool:
	for e in offers:
		var i := int(e["i"])
		if i >= p.inventory.size():
			return false
		var st: Dictionary = p.inventory[i]
		if str(st["id"]) != str(e["id"]) or int(st.get("tier", 0)) != int(e["tier"]) or int(st.get("count", 1)) < int(e["n"]):
			return false
		if int(st.get("charges", -1)) != int(e.get("charges", -1)):
			return false
	return true

static func _take(list: Array, offers: Array) -> void:
	var sorted := offers.duplicate()
	sorted.sort_custom(func(x, y): return int(x["i"]) > int(y["i"]))      # from the end: indices stay right
	for e in sorted:
		var st: Dictionary = list[int(e["i"])]
		st["count"] = int(st.get("count", 1)) - int(e["n"])
		if int(st["count"]) <= 0:
			list.remove_at(int(e["i"]))

func _give(list: Array, cap: int, offers: Array) -> int:
	var left := 0
	for e in offers:
		left += gs.inventory.add_to_list(list, cap, str(e["id"]), int(e["n"]), int(e.get("charges", -1)), int(e["tier"]))
	return left

func _execute(t: Trade) -> void:
	var pa: ServerPlayer = gs.world.get_player(t.a)
	var pb: ServerPlayer = gs.world.get_player(t.b)
	if pa == null or pb == null or not _near(pa, pb):
		_close(t, "The trade was cancelled: you are too far apart.")
		return
	var oa: Array = t.offers[t.a]
	var ob: Array = t.offers[t.b]
	if not _still_valid(pa, oa) or not _still_valid(pb, ob):
		_close(t, "The trade was cancelled: an offered item changed.")
		return
	# both backpacks on copies first: what goes out, then what comes in must fit
	var ca := pa.inventory.duplicate(true)
	var cb := pb.inventory.duplicate(true)
	_take(ca, oa)
	_take(cb, ob)
	if _give(ca, gs.inventory.slots(pa), ob) > 0:
		_close(t, "The trade was cancelled: %s has no room." % pa.name)
		return
	if _give(cb, gs.inventory.slots(pb), oa) > 0:
		_close(t, "The trade was cancelled: %s has no room." % pb.name)
		return
	# the same steps on the real backpacks (they fit: the copies proved it)
	_take(pa.inventory, oa)
	_take(pb.inventory, ob)
	_give(pa.inventory, gs.inventory.slots(pa), ob)
	_give(pb.inventory, gs.inventory.slots(pb), oa)
	pa.dirty_inv = true
	pb.dirty_inv = true
	gs.log.info("trade", "%s <-> %s: %s | %s" % [pa.name, pb.name, _desc(oa), _desc(ob)])
	var tokens := 0
	for e in oa + ob:
		var d := gs.data.item(str(e["id"]))
		if d != null and d.type == "pet_token":
			tokens += int(e["n"])
	gs.metrics.event("trade", pa, {"stacks": oa.size() + ob.size(), "pet_tokens": tokens})
	for p in [pa, pb]:
		gs.send(p, gs.inv_payload(p))
		gs.player_sessions.save_player(p)
	_close(t, "Trade complete.", "done")

static func _desc(offers: Array) -> String:
	return ", ".join(offers.map(func(e): return "%dx %s" % [int(e["n"]), str(e["id"])])) if not offers.is_empty() else "nothing"

func cancel_for(p: ServerPlayer, why: String) -> void:
	var t := trade_of(p)
	if t:
		_close(t, why)

func _close(t: Trade, why: String, state := "closed") -> void:
	_by_player.erase(t.a)
	_by_player.erase(t.b)
	for id in [t.a, t.b]:
		var p: ServerPlayer = gs.world.get_player(id)
		if p and p.has_session():
			gs.send(p, {"t": Proto.S_TRADE, "state": state, "reason": why})

func _offer_view(offers: Array) -> Array:
	return offers.map(func(e): return {"id": e["id"], "n": e["n"], "tier": e["tier"]})

func _send(t: Trade) -> void:
	for id in [t.a, t.b]:
		var p: ServerPlayer = gs.world.get_player(id)
		if p == null or not p.has_session():
			continue
		var other_id := t.b if id == t.a else t.a
		var o: ServerPlayer = gs.world.get_player(other_id)
		var st := "open" if t.open else ("invite" if id == t.b else "waiting")
		gs.send(p, {"t": Proto.S_TRADE, "state": st, "partner": o.name if o else "", "partner_id": other_id,
			"mine": {"items": _offer_view(t.offers[id]), "slots": t.offers[id].map(func(e): return e["i"]), "accepted": t.accepted[id]},
			"theirs": {"items": _offer_view(t.offers[other_id]), "accepted": t.accepted[other_id]}})

## Every CHECK_MS: invites expire, trades end when the two walk apart, leave or log out.
func tick() -> void:
	if gs.now_ms < _next_check or _by_player.is_empty():
		return
	_next_check = gs.now_ms + CHECK_MS
	var seen := {}
	for t in _by_player.values():
		if seen.has(t):
			continue
		seen[t] = true
		var pa: ServerPlayer = gs.world.get_player(t.a)
		var pb: ServerPlayer = gs.world.get_player(t.b)
		if pa == null or pb == null or not pa.has_session() or not pb.has_session():
			_close(t, "The trade was cancelled: the other player left.")
		elif not _near(pa, pb):
			_close(t, "The trade was cancelled: you are too far apart.")
		elif not t.open and gs.now_ms - t.started_ms > INVITE_MS:
			_close(t, "The trade invitation expired.")
