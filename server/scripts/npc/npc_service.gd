class_name NpcService
extends RefCounted
## NPC dialog (keyword topics) and shops. Prices come from item data; gold and
## inventory changes are validated here.

var gs: GameServer

func _init(p_gs: GameServer) -> void:
	gs = p_gs

## NPC life: short random strolls around the spawn tile (inside `wander_radius`, never onto
## teleports, never leaving their protection zone), pausing and turning to face any player
## within 2 tiles so a conversation never walks away.
func tick() -> void:
	var now := gs.now_ms
	for c in gs.world.entities.values():
		if not (c is WorldEntities.ServerNpc):
			continue
		var npc: WorldEntities.ServerNpc = c
		if now < npc.next_wander_at or now < npc.next_move_at:
			continue
		var m := gs.world.get_map(npc.map_id)
		if m == null:
			continue
		var near: ServerPlayer = null
		for p in m.players_within(npc.pos, 2):
			if near == null or GridUtil.dist(p.pos, npc.pos) < GridUtil.dist(near.pos, npc.pos):
				near = p
		if near:
			if near.pos.x != npc.pos.x and npc.facing_left != (near.pos.x < npc.pos.x):
				npc.facing_left = near.pos.x < npc.pos.x
				gs.world.mark_dirty(npc)
			npc.next_wander_at = now + 1000
			continue
		npc.next_wander_at = now + gs.rng.randi_range(3000, 7000)
		if npc.def.wander_radius <= 0:
			continue
		var d := gs.rng.randi_range(1, 4)
		var to := npc.pos + Fe4rConst.dir_vec(d)
		if GridUtil.dist(to, npc.home) > npc.def.wander_radius or m.teleports.has(to) or m.is_pz(to) != m.is_pz(npc.home):
			continue
		gs.world.try_step(npc, d)

func _npc_near(p: ServerPlayer, npc_id: int) -> WorldEntities.ServerNpc:
	var n = gs.world.get_creature(npc_id)
	if not (n is WorldEntities.ServerNpc) or n.map_id != p.map_id:
		return null
	if GridUtil.dist(n.pos, p.pos) > n.def.talk_range:
		return null
	return n

## `say` overrides the reply (quest accept / turn-in lines from quests.json).
func talk(p: ServerPlayer, npc_id: int, topic: String, say := "") -> void:
	var n := _npc_near(p, npc_id)
	if n == null:
		gs.notice(p, "You are too far away to talk.", "error")
		return
	var d := n.def
	gs.tutorial.on_npc_talk(p, d.id)
	var text := d.greeting
	var t := topic.strip_edges().to_lower()
	if t == "bye":
		gs.send(p, {"t": Proto.S_NPC, "npc": npc_id, "close": true})
		return
	if d.topics.has(t):
		text = hint(p, d, t)
	elif t == "trade" and (not d.sells.is_empty() or not d.buys.is_empty()):
		text = "Take a look at my offers."
	elif t == "quest":
		text = "Here is what I need." if not d.quests.is_empty() else "I have no tasks for you."
	if t != "trade":
		var said := gs.quests.on_talk(p, d.id, t)
		if said != "":
			text = said
	if say != "":
		text = say
	var msg := {"t": Proto.S_NPC, "npc": npc_id, "name": d.name, "text": text, "topics": d.topics.keys(),
		"has_shop": not (d.sells.is_empty() and d.buys.is_empty()), "quests": gs.quests.npc_quest_list(p, d), "hunt": d.hunt_tasks, "bank": d.banker}
	if t == "trade":
		msg["shop"] = shop_dict(p, d)
	# a story quest finished by talking to the one who takes it is handed in at once, the answer
	# kept above the closing words (first-hour review 2026-11-09: The Awakening stuck at 3/8)
	if t != "trade":
		var qid := gs.quests.auto_turn_in(p, d.id)
		if qid != "":
			gs.quests.turn_in(p, npc_id, qid, text)
			return
	gs.send(p, msg)

## A topic's answer. A list of answers is a progressive hint (D-084): the first time a
## character asks, the vague one; asking again gives the next, more precise one, and the last
## stays (nobody stays lost). Counted per character and topic (ServerPlayer.flags).
func hint(p: ServerPlayer, d: Defs.NpcDefinition, t: String) -> String:
	var v = d.topics[t]
	if not (v is Array):
		return str(v)
	if v.is_empty():
		return ""
	var key := "hint.%s.%s" % [d.id, t]
	var n := int(p.flags.get(key, 0))
	p.flags[key] = mini(n + 1, v.size() - 1)
	return str(v[mini(n, v.size() - 1)])

func shop_dict(p: ServerPlayer, d: Defs.NpcDefinition) -> Dictionary:
	var sells: Array = []
	for iid in d.sells:
		var it := gs.data.item(str(iid))
		sells.append({"id": it.id, "name": it.name, "price": it.price, "level": it.level_req})
	var buys: Array = []
	for iid in d.buys:
		var it2 := gs.data.item(str(iid))
		buys.append({"id": it2.id, "name": it2.name, "value": it2.value, "have": gs.inventory.count_item(p, it2.id)})
	return {"sells": sells, "buys": buys, "gold": p.gold}      # gold = value of the coins carried

func buy(p: ServerPlayer, npc_id: int, item_id: String, count: int) -> void:
	var n := _npc_near(p, npc_id)
	if n == null:
		gs.notice(p, "You are too far away.", "error"); return
	if not n.def.sells.has(item_id):
		gs.anticheat(p, "buy item not sold by npc: %s" % item_id)
		gs.notice(p, "That is not for sale here.", "error"); return
	var it := gs.data.item(item_id)
	if it.type == "training" and not it.allowed_for(p.vocation_id):
		gs.notice(p, "Your vocation cannot train with the %s." % it.name, "error"); return
	count = clampi(count, 1, 100)
	var total := it.price * count
	if gs.inventory.funds(p) < total:
		gs.notice(p, "You do not have enough gold.", "error"); return
	if not gs.inventory.can_fit(p, item_id, count):
		gs.notice(p, "You do not have enough room.", "error"); return
	var why := gs.inventory.pay(p, total)
	if why != "":
		gs.notice(p, why, "error"); return
	var left := gs.inventory.add_item(p, item_id, count)
	if left > 0:                                          # the change took the room: undo
		if count - left > 0:
			gs.inventory.remove_item(p, item_id, count - left)
		gs.inventory.give_money(p, total)
		gs.notice(p, "You do not have enough room.", "error"); return
	p.dirty_inv = true
	p.dirty_self = true
	gs.log.info("trade", "%s bought %dx %s for %d gold" % [p.name, count, item_id, total])
	gs.notice(p, "Bought %dx %s for %d gold." % [count, it.name, total], "trade")
	talk(p, npc_id, "trade")

## Banker (D-060): up = 100 coins into 1 of the next coin, down = 1 coin into 100 of the one
## below. `count` = coins to get (up) or to break (down); 0 = as many as possible.
func change(p: ServerPlayer, npc_id: int, coin: String, up: bool, count: int) -> void:
	var n := _npc_near(p, npc_id)
	if n == null or not n.def.banker:
		gs.notice(p, "Talk to a banker to change money.", "error"); return
	var i := Coins.IDS.find(coin)
	if i < 0 or (up and i >= Coins.IDS.size() - 1) or (not up and i == 0):
		gs.anticheat(p, "bank change %s %s" % [coin, up]); return
	var have := gs.inventory.count_item(p, coin)
	var to: String = Coins.IDS[i + 1] if up else Coins.IDS[i - 1]
	var most := have / 100 if up else have
	count = most if count <= 0 else mini(count, most)
	if count <= 0:
		gs.notice(p, "You need %s." % ("100 %ss" % gs.data.item(coin).name if up else "a " + gs.data.item(coin).name), "error"); return
	var give := count if up else count * 100
	var take := count * 100 if up else count
	# simulated first: the new coins must fit (removing a stack can free the slot they need)
	var sim: Array = p.inventory.duplicate(true)
	gs.inventory.remove_from_list(sim, coin, take)
	if gs.inventory.add_to_list(sim, gs.inventory.slots(p), to, give) > 0:
		gs.notice(p, "You have no room for the coins.", "error"); return
	gs.inventory.remove_from_list(p.inventory, coin, take)
	gs.inventory.add_to_list(p.inventory, gs.inventory.slots(p), to, give)
	p.dirty_inv = true
	p.dirty_self = true
	gs.notice(p, "Changed %d %s into %d %s." % [take, gs.data.item(coin).name + ("s" if take != 1 else ""), give, gs.data.item(to).name + ("s" if give != 1 else "")], "trade")
	talk(p, npc_id, "change")

const BANK_MAX := 2000000000             # no single amount above this (and no overflow)

## Bank account at a banker (D-061): deposit coins carried (amount 0 = all), withdraw as coins
## (they must fit in the backpack), or transfer to another character (online or not).
func bank(p: ServerPlayer, npc_id: int, op: String, amount: int, to := "") -> void:
	var n := _npc_near(p, npc_id)
	if n == null or not n.def.banker:
		gs.notice(p, "Talk to a banker for that.", "error"); return
	if amount < 0 or amount > BANK_MAX:
		gs.anticheat(p, "bank amount %d" % amount); return
	match op:
		"deposit":
			var carried := gs.inventory.money(p)
			var v := carried if amount == 0 else amount
			if v <= 0 or v > carried:
				gs.notice(p, "You do not carry that much.", "error"); return
			var why := gs.inventory.pay_coins(p, v)
			if why != "":
				gs.notice(p, why, "error"); return
			p.bank += v
			gs.notice(p, "Deposited %d gold. Balance: %d gold." % [v, p.bank], "trade")
		"withdraw":
			var w := p.bank if amount == 0 else amount
			if w <= 0 or w > p.bank:
				gs.notice(p, "Your balance is %d gold." % p.bank, "error"); return
			if gs.inventory.add_money(p, w) > 0:
				gs.notice(p, "You have no room for the coins.", "error"); return
			p.bank -= w
			gs.notice(p, "Withdrew %d gold. Balance: %d gold." % [w, p.bank], "trade")
		"transfer":
			var name := to.strip_edges()
			if amount <= 0 or amount > p.bank:
				gs.notice(p, "Your balance is %d gold." % p.bank, "error"); return
			if name.to_lower() == p.name.to_lower():
				gs.notice(p, "You cannot transfer to yourself.", "error"); return
			var other := gs.world.find_player_by_name(name)
			if other:
				other.bank += amount
				other.dirty_self = true
				gs.notice(other, "%s transferred %d gold to your bank account." % [p.name, amount], "trade")
				gs.player_sessions.save_player(other)
				name = other.name
			else:
				var rec = gs.persistence.load_character(name)
				if not rec is Dictionary:
					gs.notice(p, "There is no character called %s." % name, "error"); return
				rec["bank"] = int(rec.get("bank", 0)) + amount
				gs.persistence.save_character(str(rec["name"]), rec)
				name = str(rec["name"])
			p.bank -= amount
			gs.notice(p, "Transferred %d gold to %s. Balance: %d gold." % [amount, name, p.bank], "trade")
		_:
			gs.anticheat(p, "bank op"); return
	gs.log.info("trade", "bank %s %s %d %s (balance %d)" % [p.name, op, amount, to, p.bank])
	p.dirty_inv = true
	p.dirty_self = true
	gs.player_sessions.save_player(p)

func sell(p: ServerPlayer, npc_id: int, item_id: String, count: int) -> void:
	var n := _npc_near(p, npc_id)
	if n == null:
		gs.notice(p, "You are too far away.", "error"); return
	if not n.def.buys.has(item_id):
		gs.anticheat(p, "sell item not bought by npc: %s" % item_id)
		gs.notice(p, "I do not buy that.", "error"); return
	var it := gs.data.item(item_id)
	var have := gs.inventory.count_item(p, item_id)
	count = clampi(count, 1, have) if count > 0 else have
	if have <= 0 or count <= 0:
		gs.notice(p, "You do not have that item.", "error"); return
	gs.inventory.remove_item(p, item_id, count)
	var total := it.value * count
	if gs.inventory.add_money(p, total) > 0:              # no room for the coins: undo
		gs.inventory.add_item(p, item_id, count)
		gs.notice(p, "You have no room for the coins.", "error"); return
	p.dirty_inv = true
	p.dirty_self = true
	gs.log.info("trade", "%s sold %dx %s for %d gold" % [p.name, count, item_id, total])
	gs.notice(p, "Sold %dx %s for %d gold." % [count, it.name, total], "trade")
	talk(p, npc_id, "trade")
