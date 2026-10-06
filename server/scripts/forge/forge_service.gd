class_name ForgeService
extends RefCounted
## Weaver's Anvil: item tiers (docs/FORGE.md, resources/data/forge.json, D-056).
## - Soul threads: a per-character currency from creature kills (capped; the cap can be raised).
## - Fusion: two copies of the same item at the same tier -> the first goes one tier up
##   (chance). On a failure the first is kept and the second loses a tier (destroyed at 0).
##   A loom heart can add success; another can give the second item a chance to be kept.
## - Transfer: the tier of an item (tier >= 2) moves onto a tier-0 item of the same slot and
##   class, one tier lower; the source is consumed. Always succeeds.
## - Convert: threads -> thread knots -> loom heart (tradeable items); raise the thread cap.
## - Tier effects in combat: rend (weapon), sidestep (body), quicken (head), ascend (legs),
##   amplify (feet: the other effects' chances are higher).
## Everything is decided here: the client only says which backpack slots to use.

var gs: GameServer
var cfg := {}

func _init(p_gs: GameServer) -> void:
	gs = p_gs
	cfg = gs.data.forge_cfg

func _near_anvil(p: ServerPlayer, obj_id: int) -> bool:
	var o := gs.world.get_object(obj_id)
	return o != null and o.type == "forge" and o.map_id == p.map_id and GridUtil.dist(o.pos, p.pos) <= gs.data.combat.object_interact_range

func _at_anvil(p: ServerPlayer) -> bool:
	if _near_anvil(p, p.forge_obj_id):
		return true
	gs.notice(p, "Stand next to a Weaver's Anvil.", "error")
	return false

func open(p: ServerPlayer, obj_id: int) -> void:
	if not _near_anvil(p, obj_id):
		gs.notice(p, "Stand next to a Weaver's Anvil.", "error"); return
	p.forge_obj_id = obj_id
	send_state(p)

func send_state(p: ServerPlayer, result := {}) -> void:
	gs.send(p, {"t": Proto.S_FORGE, "threads": int(p.forge.get("threads", 0)), "cap": thread_cap(p),
		"max_cap": int(cfg.get("threads", {}).get("max_cap", 225)), "result": result})

## The cap never sits below the starting cap (a cap raised under older, lower rules counts
## from the new start).
func thread_cap(p: ServerPlayer) -> int:
	var start := int(cfg.get("threads", {}).get("start_cap", 200))
	return maxi(start, int(p.forge.get("cap", start)))

static func tier_of(st) -> int:
	return int(st.get("tier", 0)) if st is Dictionary else 0

# ---- furious creatures --------------------------------------------------------------------
var _next_fury_at := 0

func _fury() -> Dictionary:
	return cfg.get("fury", {})

## Now and then a common creature on a map with players becomes furious; furious ones calm
## down after duration_ms.
func tick() -> void:
	var fc := _fury()
	if fc.is_empty() or gs.now_ms < _next_fury_at:
		return
	_next_fury_at = gs.now_ms + int(fc.get("interval_ms", 60000))
	for m in gs.world.maps.values():
		var count := 0
		var pool: Array = []
		for c in m.creatures.values():
			if not (c is ServerMonster) or not c.is_alive():
				continue
			if c.furious:
				if gs.now_ms >= c.fury_until:
					calm(c)
				else:
					count += 1
			elif not c.def.is_boss and fc.get("classes", []).has(c.def.bestiary_class):
				pool.append(c)
		if m.players.is_empty() or pool.is_empty() or count >= int(fc.get("max_per_map", 2)):
			continue
		make_furious(pool[gs.rng.randi_range(0, pool.size() - 1)])

func make_furious(m: ServerMonster) -> void:
	if m.furious or m.def.is_boss:
		return
	var frac := float(m.hp) / maxf(1.0, float(m.max_hp))
	m.furious = true
	m.fury_until = gs.now_ms + int(_fury().get("duration_ms", 1800000))
	m.max_hp = int(round(m.def.hp * float(_fury().get("hp_mult", 2.0))))
	m.hp = maxi(1, int(round(m.max_hp * frac)))
	gs.world.mark_dirty(m)
	gs.fx(m.map_id, "fury", m.id, m.id)

func calm(m: ServerMonster) -> void:
	var frac := float(m.hp) / maxf(1.0, float(m.max_hp))
	m.furious = false
	m.max_hp = m.def.hp
	m.hp = maxi(1, int(round(m.max_hp * frac)))
	gs.world.mark_dirty(m)

func fury_damage(src: Creature, amount: int) -> int:
	if src is ServerMonster and src.furious:
		return int(round(amount * float(_fury().get("damage_mult", 1.4))))
	return amount

func fury_xp(m: ServerMonster, base: int) -> int:
	return int(round(base * float(_fury().get("xp_mult", 2.0)))) if m.furious else base

## Thread knots (and sometimes a loom heart) in a furious creature's corpse.
func fury_loot(m: ServerMonster, items: Array) -> void:
	if not m.furious:
		return
	for e in _fury().get("loot", []):
		if gs.rng.randf() < float(e.get("chance", 0.0)):
			items.append({"id": str(e["item"]), "count": gs.rng.randi_range(int(e.get("min", 1)), int(e.get("max", 1)))})

# ---- soul threads from kills -------------------------------------------------------------
func on_kill(p: ServerPlayer, m: ServerMonster) -> void:
	if m.furious:
		p.stats["furious_kills"] = int(p.stats.get("furious_kills", 0)) + 1      # achievements
		var tr: Array = _fury().get("threads", [5, 12])
		var got := mini(gs.rng.randi_range(int(tr[0]), int(tr[1])), thread_cap(p) - int(p.forge.get("threads", 0)))
		if got > 0:
			p.forge["threads"] = int(p.forge.get("threads", 0)) + got
			p.dirty_self = true
			gs.notice(p, "The furious %s left %d soul threads." % [m.def.name, got], "info")
		return
	var r: Array = cfg.get("threads", {}).get("per_kill", {}).get(m.def.bestiary_class, [])
	if r.size() < 2 or gs.rng.randf() >= float(r[0]):
		return
	var have := int(p.forge.get("threads", 0))
	var got := mini(int(r[1]), thread_cap(p) - have)
	if got > 0:
		p.forge["threads"] = have + got
		p.dirty_self = true

# ---- fusion -------------------------------------------------------------------------------
func fuse(p: ServerPlayer, a: int, b: int, heart_success: bool, heart_protect: bool) -> void:
	if not _at_anvil(p):
		return
	if a < 0 or b < 0 or a >= p.inventory.size() or b >= p.inventory.size() or a == b:
		gs.anticheat(p, "forge fuse invalid index"); return
	var sa: Dictionary = p.inventory[a]
	var sb: Dictionary = p.inventory[b]
	var d := gs.data.item(str(sa["id"]))
	var tier := tier_of(sa)
	if str(sa["id"]) != str(sb["id"]) or tier != tier_of(sb):
		gs.notice(p, "Fusion needs two copies of the same item at the same tier.", "error"); return
	var top := ForgeRules.max_tier(d, cfg)
	if tier >= top:
		gs.notice(p, "This item cannot reach a higher tier." if top > 0 else "This item cannot hold a tier.", "error"); return
	var f: Dictionary = cfg.get("fusion", {})
	var threads := int(f.get("threads", 100))
	var gold := ForgeRules.fusion_gold(d, tier, cfg)
	var hearts := int(heart_success) + int(heart_protect)
	var why := _pay_check(p, threads, gold, hearts)
	if why != "":
		gs.notice(p, why, "error"); return
	why = _pay(p, threads, gold, hearts)
	if why != "":
		gs.notice(p, why, "error"); return
	var chance := int(f.get("success", 50)) + (int(f.get("heart_success_bonus", 15)) if heart_success else 0)
	var result := {"kind": "fusion", "item": d.id, "from": tier}
	if gs.rng.randi_range(1, 100) <= chance:
		sa["tier"] = tier + 1
		p.stats["max_tier"] = maxi(int(p.stats.get("max_tier", 0)), tier + 1)     # achievements
		_remove_ref(p, sb)
		result["ok"] = true
		result["tier"] = tier + 1
		gs.notice(p, "Fusion succeeded: %s is now tier %d." % [d.name, tier + 1], "info")
	else:
		result["ok"] = false
		if heart_protect and gs.rng.randi_range(1, 100) <= int(f.get("heart_protect_chance", 50)):
			result["lost"] = "kept"
			gs.notice(p, "Fusion failed, but the loom heart kept your second %s whole." % d.name, "info")
		elif tier <= 0:
			_remove_ref(p, sb)
			result["lost"] = "destroyed"
			gs.notice(p, "Fusion failed: your second %s was destroyed." % d.name, "error")
		else:
			_set_tier(sb, tier - 1)
			result["lost"] = "tier"
			gs.notice(p, "Fusion failed: your second %s dropped to tier %d." % [d.name, tier - 1], "error")
	p.dirty_inv = true
	p.dirty_self = true
	gs.log.info("forge", "%s fused %s t%d (hearts %s/%s): %s" % [p.name, d.id, tier, heart_success, heart_protect, result])
	gs.fx(p.map_id, "forge", p.id, p.forge_obj_id, 0, {"ok": result["ok"]})
	send_state(p, result)

# ---- transfer -----------------------------------------------------------------------------
func transfer(p: ServerPlayer, src: int, dst: int) -> void:
	if not _at_anvil(p):
		return
	if src < 0 or dst < 0 or src >= p.inventory.size() or dst >= p.inventory.size() or src == dst:
		gs.anticheat(p, "forge transfer invalid index"); return
	var ss: Dictionary = p.inventory[src]
	var sd: Dictionary = p.inventory[dst]
	var ds := gs.data.item(str(ss["id"]))
	var dd := gs.data.item(str(sd["id"]))
	var tier := tier_of(ss)
	if tier < 2:
		gs.notice(p, "Only an item of tier 2 or higher can give its tier away.", "error"); return
	if tier_of(sd) != 0:
		gs.notice(p, "The item that receives the tier must be tier 0.", "error"); return
	if ForgeRules.effect_for(dd, cfg) == "" or dd.equip_slot() != ds.equip_slot() or ForgeRules.item_class(dd, cfg) != ForgeRules.item_class(ds, cfg):
		gs.notice(p, "The tier can only go to an item of the same kind and class.", "error"); return
	var new_tier := mini(tier - 1, ForgeRules.max_tier(dd, cfg))
	var threads := int(cfg.get("transfer", {}).get("threads", 100))
	var gold := ForgeRules.transfer_gold(dd, new_tier, cfg)
	var hearts := ForgeRules.transfer_hearts(dd, cfg)
	var why := _pay_check(p, threads, gold, hearts)
	if why != "":
		gs.notice(p, why, "error"); return
	why = _pay(p, threads, gold, hearts)
	if why != "":
		gs.notice(p, why, "error"); return
	_set_tier(sd, new_tier)
	p.stats["max_tier"] = maxi(int(p.stats.get("max_tier", 0)), new_tier)
	_remove_ref(p, ss)
	p.dirty_inv = true
	p.dirty_self = true
	gs.notice(p, "Transfer done: %s is now tier %d." % [dd.name, new_tier], "info")
	gs.log.info("forge", "%s transferred t%d %s -> %s (t%d)" % [p.name, tier, ds.id, dd.id, new_tier])
	gs.fx(p.map_id, "forge", p.id, p.forge_obj_id, 0, {"ok": true})
	send_state(p, {"kind": "transfer", "ok": true, "item": dd.id, "tier": new_tier})

# ---- conversion ---------------------------------------------------------------------------
func convert(p: ServerPlayer, kind: String) -> void:
	if not _at_anvil(p):
		return
	var c: Dictionary = cfg.get("convert", {})
	var knot := str(cfg.get("items", {}).get("knot", "thread_knot"))
	var heart := str(cfg.get("items", {}).get("heart", "loom_heart"))
	var threads := int(p.forge.get("threads", 0))
	match kind:
		"knots":
			var r: Array = c.get("threads_to_knots", [60, 3])
			if threads < int(r[0]):
				gs.notice(p, "You need %d soul threads." % int(r[0]), "error"); return
			if not gs.inventory.can_fit(p, knot, int(r[1])):
				gs.notice(p, "Your inventory is full.", "error"); return
			p.forge["threads"] = threads - int(r[0])
			gs.inventory.add_item(p, knot, int(r[1]))
		"heart":
			var r2: Array = c.get("knots_to_heart", [50, 1])
			if gs.inventory.count_item(p, knot) < int(r2[0]):
				gs.notice(p, "You need %d thread knots." % int(r2[0]), "error"); return
			gs.inventory.remove_item(p, knot, int(r2[0]))
			if not gs.inventory.can_fit(p, heart, int(r2[1])):
				gs.inventory.add_item(p, knot, int(r2[0]))
				gs.notice(p, "Your inventory is full.", "error"); return
			gs.inventory.add_item(p, heart, int(r2[1]))
		"cap":
			var cap := thread_cap(p)
			var cost := cap - int(c.get("raise_cap_base", 75))
			if cap >= int(cfg.get("threads", {}).get("max_cap", 225)):
				gs.notice(p, "Your thread cap is already at its highest.", "error"); return
			if threads < cost:
				gs.notice(p, "You need %d soul threads to raise the cap." % cost, "error"); return
			p.forge["threads"] = threads - cost
			p.forge["cap"] = cap + 1
		_:
			gs.anticheat(p, "forge convert kind"); return
	p.dirty_inv = true
	p.dirty_self = true
	send_state(p, {"kind": "convert", "ok": true, "what": kind})

# ---- payment ------------------------------------------------------------------------------
func _pay_check(p: ServerPlayer, threads: int, gold: int, hearts: int) -> String:
	if int(p.forge.get("threads", 0)) < threads:
		return "You need %d soul threads." % threads
	if gs.inventory.funds(p) < gold:
		return "You need %d gold." % gold
	if hearts > 0 and gs.inventory.count_item(p, str(cfg.get("items", {}).get("heart", "loom_heart"))) < hearts:
		return "You need %d loom heart%s." % [hearts, "" if hearts == 1 else "s"]
	return ""

func _pay(p: ServerPlayer, threads: int, gold: int, hearts: int) -> String:
	var why := gs.inventory.pay(p, gold)            # coins first: it is the only part that can fail
	if why != "":
		return why
	p.forge["threads"] = int(p.forge.get("threads", 0)) - threads
	p.dirty_self = true
	if hearts > 0:
		gs.inventory.remove_item(p, str(cfg.get("items", {}).get("heart", "loom_heart")), hearts)
	return ""

## Paying with loom hearts may remove a stack and shift the indexes: remove by identity.
static func _remove_ref(p: ServerPlayer, st: Dictionary) -> void:
	for i in p.inventory.size():
		if is_same(p.inventory[i], st):
			p.inventory.remove_at(i)
			return

static func _set_tier(st: Dictionary, t: int) -> void:
	if t > 0:
		st["tier"] = t
	else:
		st.erase("tier")

# ---- tier effects in combat ---------------------------------------------------------------
## Chance (percent) of a worn tier effect, amplified by the boots' tier.
func effect_chance(p: ServerPlayer, effect: String) -> float:
	var slot := str(cfg.get("effects", {}).get(effect, {}).get("slot", ""))
	var c := ForgeRules.chance(cfg, effect, tier_of(p.equipment.get(slot)))
	if c <= 0.0:
		return 0.0
	if effect != "amplify":
		c *= 1.0 + ForgeRules.chance(cfg, "amplify", tier_of(p.equipment.get("feet"))) / 100.0
	return c

func _roll(p: ServerPlayer, effect: String) -> bool:
	var c := effect_chance(p, effect)
	return c > 0.0 and gs.rng.randf() * 100.0 < c

func _show(p: ServerPlayer, effect: String, dst: int) -> void:
	gs.fx(p.map_id, "tier", p.id, dst, 0, {"fx": effect})

## Outgoing damage from a player: rend and the ascended bonus; a hit may ascend.
func outgoing(att: ServerPlayer, t: Creature, amount: int) -> int:
	if amount <= 0:
		return amount
	var e: Dictionary = cfg.get("effects", {})
	if _roll(att, "rend"):
		amount = int(round(amount * (1.0 + float(e.get("rend", {}).get("power", 0.6)))))
		_show(att, "rend", t.id)
	if att.buff_amount("ascend", gs.now_ms) > 0.0:
		amount = int(round(amount * (1.0 + float(e.get("ascend", {}).get("damage_bonus", 0.15)))))
	elif _roll(att, "ascend"):
		att.buffs["ascend"] = {"amount": 1.0, "until": gs.now_ms + int(e.get("ascend", {}).get("duration_ms", 7000))}
		att.dirty_self = true
		_show(att, "ascend", att.id)
	return amount

## Incoming damage on a player: sidestep (creatures only) and the ascended reduction.
## Returns -1 when the hit is avoided.
func incoming(p: ServerPlayer, src: Creature, amount: int) -> int:
	if amount <= 0:
		return amount
	if src is ServerMonster and _roll(p, "sidestep"):
		_show(p, "sidestep", p.id)
		return -1
	if p.buff_amount("ascend", gs.now_ms) > 0.0:
		amount = maxi(0, int(round(amount * (1.0 + float(cfg.get("effects", {}).get("ascend", {}).get("damage_taken", -0.15))))))
	return amount

## Quicken: every interval in battle, a chance to cut the running spell cooldowns.
func tick_player(p: ServerPlayer) -> void:
	if gs.now_ms < p.quicken_next_at:
		return
	var q: Dictionary = cfg.get("effects", {}).get("quicken", {})
	p.quicken_next_at = gs.now_ms + int(q.get("interval_ms", 2000))
	if not p.is_battle_locked(gs.now_ms) or p.cooldowns.is_empty() or not _roll(p, "quicken"):
		return
	var cut := int(q.get("reduce_ms", 2000))
	var any := false
	for k in p.cooldowns:
		if int(p.cooldowns[k]) > gs.now_ms:
			p.cooldowns[k] = maxi(gs.now_ms, int(p.cooldowns[k]) - cut)
			any = true
	if any:
		p.dirty_self = true
		_show(p, "quicken", p.id)
