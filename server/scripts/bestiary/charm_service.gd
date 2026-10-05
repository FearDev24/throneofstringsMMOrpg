class_name CharmService
extends RefCounted
## Bestiary charms (D-045, docs/CHARMS.md). A player unlocks a charm with charm points,
## then binds it to ONE creature whose bestiary entry is complete; a creature holds one
## charm. Unbinding costs gold that grows with the level. Every intent is validated here
## and every proc is rolled here; the client only asks and shows the "charm" fx.

var gs: GameServer
var _busy := false   # a proc's own damage/heal must not trigger more procs
var force_procs := false   # dev only (/charmluck): every charm procs, for screenshots and manual tests

func _init(p_gs: GameServer) -> void:
	gs = p_gs

func def(id: String) -> CharmDefs.CharmDefinition:
	return gs.data.charms.get(id)

func remove_cost(p: ServerPlayer) -> int:
	var r := gs.data.charm_rules
	return r.remove_gold_base + r.remove_gold_per_level * p.level

## The charm bound to a creature for this player, or null.
func charm_on(p: ServerPlayer, monster_id: String) -> CharmDefs.CharmDefinition:
	if p.charms.is_empty():
		return null
	for cid in p.charms:
		if p.charms[cid] == monster_id and gs.data.charms.has(cid):
			return def(cid)
	return null

func is_complete(p: ServerPlayer, monster_id: String) -> bool:
	var m: Defs.MonsterDefinition = gs.data.monsters.get(monster_id)
	if m == null:
		return false
	var cl := BestiaryService.class_of(m)
	return BestiaryService.stage_for(int(p.bestiary.get(monster_id, 0)), cl["stages"]) >= 3

# ---- intents -------------------------------------------------------------------------
## Drops intents that arrive faster than the rules allow (on top of the session rate limit).
func _throttled(p: ServerPlayer) -> bool:
	if p.charm_action_at != 0 and gs.now_ms - p.charm_action_at < gs.data.charm_rules.action_cooldown_ms:
		gs.anticheat(p, "charm intent too fast")
		return true
	p.charm_action_at = gs.now_ms
	return false

func unlock(p: ServerPlayer, id: String) -> bool:
	if _throttled(p):
		return false
	var c := def(id)
	if c == null:
		gs.anticheat(p, "unknown charm '%s'" % id.substr(0, 24))
		return _refuse(p, "Unknown charm.")
	if p.charms_unlocked.has(id):
		return _refuse(p, "You already know %s." % c.name)
	if p.charm_points < c.cost:
		return _refuse(p, "%s needs %d charm points (you have %d)." % [c.name, c.cost, p.charm_points])
	p.charm_points -= c.cost
	p.charms_unlocked.append(id)
	gs.notice(p, "Charm unlocked: %s." % c.name, "good")
	gs.log.info("charm", "%s unlocked %s (%d points left)" % [p.name, id, p.charm_points])
	return _done(p)

func assign(p: ServerPlayer, id: String, monster_id: String) -> bool:
	if _throttled(p):
		return false
	var c := def(id)
	if c == null or not p.charms_unlocked.has(id):
		gs.anticheat(p, "assign of a charm not owned '%s'" % id.substr(0, 24))
		return _refuse(p, "You have not unlocked that charm.")
	var m: Defs.MonsterDefinition = gs.data.monsters.get(monster_id)
	if m == null:
		gs.anticheat(p, "charm on unknown creature '%s'" % monster_id.substr(0, 24))
		return _refuse(p, "Unknown creature.")
	if not is_complete(p, monster_id):
		return _refuse(p, "Complete the %s's bestiary entry first." % m.name)
	if p.charms.has(id):
		# moving a charm must go through remove (which costs gold)
		return _refuse(p, "%s is already on the %s. Remove it first." % [c.name, gs.data.monsters[p.charms[id]].name if gs.data.monsters.has(p.charms[id]) else p.charms[id]])
	var other := charm_on(p, monster_id)
	if other != null:
		return _refuse(p, "The %s already holds %s." % [m.name, other.name])
	p.charms[id] = monster_id
	gs.notice(p, "%s now marks the %s." % [c.name, m.name], "good")
	gs.log.info("charm", "%s put %s on %s" % [p.name, id, monster_id])
	return _done(p)

func remove(p: ServerPlayer, id: String) -> bool:
	if _throttled(p):
		return false
	var c := def(id)
	if c == null or not p.charms.has(id):
		return _refuse(p, "That charm is not on any creature.")
	var cost := remove_cost(p)
	if gs.inventory.funds(p) < cost:
		return _refuse(p, "Removing a charm costs %d gold at your level." % cost)
	var why := gs.inventory.pay(p, cost)
	if why != "":
		return _refuse(p, why)
	p.charms.erase(id)
	p.dirty_inv = true
	p.dirty_self = true
	gs.notice(p, "%s removed (%d gold)." % [c.name, cost], "trade")
	gs.log.info("charm", "%s removed %s for %d gold" % [p.name, id, cost])
	return _done(p)

func _refuse(p: ServerPlayer, text: String) -> bool:
	gs.notice(p, text, "error")
	gs.bestiary.send(p)
	return false

func _done(p: ServerPlayer) -> bool:
	gs.bestiary.send(p)
	gs.player_sessions.save_player(p)   # points and gold were spent: never lose that to a crash
	return true

## Charm part of S_BESTIARY (extra field; older clients ignore it).
func payload(p: ServerPlayer) -> Dictionary:
	var unlocked: Array = []
	for cid in p.charms_unlocked:
		if gs.data.charms.has(cid):
			unlocked.append(cid)
	var assigned := {}
	for cid in p.charms:
		if gs.data.charms.has(cid) and gs.data.monsters.has(p.charms[cid]):
			assigned[cid] = p.charms[cid]
	return {"unlocked": unlocked, "assigned": assigned, "remove_cost": remove_cost(p)}

# ---- procs (called by CombatService, ExperienceService, LootService) ------------------
func _ready_now(p: ServerPlayer, c: CharmDefs.CharmDefinition) -> bool:
	if c.cooldown_ms > 0 and gs.now_ms < int(p.charm_ready.get(c.id, 0)):
		return false
	if gs.rng.randf() >= c.chance and not force_procs:
		return false
	if c.cooldown_ms > 0:
		p.charm_ready[c.id] = gs.now_ms + c.cooldown_ms
	return true

func _show(p: ServerPlayer, c: CharmDefs.CharmDefinition, dst: int, amount: int) -> void:
	gs.fx(p.map_id, "charm", p.id, dst, amount, {"charm": c.id, "el": c.element})

## After a player damaged a creature: leeches, then a sigil roll on the survivor.
func after_player_hit(p: ServerPlayer, m: ServerMonster, amount: int) -> void:
	if _busy or amount <= 0 or not p.is_alive():
		return
	var c := charm_on(p, m.def.id)
	if c == null:
		return
	_busy = true
	match c.kind:
		"mana_leech":
			var mp := mini(int(round(amount * c.pct)), p.max_mana - p.mana)
			if mp > 0:
				p.mana += mp
				p.dirty_self = true
				gs.fx(p.map_id, "mana", p.id, p.id, mp)
		"life_leech":
			var hp := int(round(amount * c.pct))
			if hp > 0:
				gs.combat.heal(p, p, hp)
		"sigil":
			if m.is_alive() and _ready_now(p, c):
				var dmg := int(round(m.def.hp * c.pct * (1.0 - m.def.resistance(c.element))))
				if dmg > 0:
					_show(p, c, m.id, dmg)
					gs.combat.damage_monster(p, m, dmg, c.element, false)
	_busy = false

## Before a creature's hit lands on a player. True = dodged (the hit is cancelled).
func try_dodge(p: ServerPlayer, src: Creature, amount: int) -> bool:
	var sm := src as ServerMonster
	if _busy or amount <= 0 or sm == null:
		return false
	var c := charm_on(p, sm.def.id)
	if c == null or c.kind != "dodge" or not _ready_now(p, c):
		return false
	_show(p, c, p.id, 0)
	return true

## After a creature's hit landed on a (still living) player: mirror and last breath.
func after_player_hurt(p: ServerPlayer, src: Creature, amount: int, element: String) -> void:
	var sm := src as ServerMonster
	if _busy or amount <= 0 or sm == null or not p.is_alive():
		return
	var c := charm_on(p, sm.def.id)
	if c == null:
		return
	_busy = true
	match c.kind:
		"mirror":
			if sm.is_alive() and _ready_now(p, c):
				var back := int(round(amount * (1.0 - sm.def.resistance(element))))
				if back > 0:
					_show(p, c, sm.id, back)
					gs.combat.damage_monster(p, sm, back, element, false)
		"last_breath":
			if p.hp < int(p.max_hp * c.hp_below) and _ready_now(p, c):
				_show(p, c, p.id, 0)
				gs.combat.heal(p, p, int(round(p.max_hp * c.pct)))
	_busy = false

## XP multiplier for this player's share of a creature's XP.
func xp_multiplier(p: ServerPlayer, monster_id: String) -> float:
	var c := charm_on(p, monster_id)
	return 1.0 + c.pct if c != null and c.kind == "scholar" else 1.0

## Magpie on the corpse owner: {gold_mult, item_mult}.
func loot_bonus(p: ServerPlayer, monster_id: String) -> Dictionary:
	var c := charm_on(p, monster_id) if p != null else null
	if c == null or c.kind != "magpie":
		return {"gold_mult": 1.0, "item_mult": 1.0}
	return {"gold_mult": 1.0 + c.pct, "item_mult": c.item_mult}

# ---- admin (dev only; AdminService checks the rights) ---------------------------------
func admin(p: ServerPlayer, cmd: String, a: PackedStringArray) -> String:
	if cmd == "charmluck":
		force_procs = not force_procs
		return "Charms always proc: %s" % ("on" if force_procs else "off")
	if cmd == "charmpts":
		p.charm_points = clampi(int(a[0]) if a.size() > 0 and a[0].is_valid_int() else 500, 0, 100000)
		gs.bestiary.send(p)
		return "Charm points: %d" % p.charm_points
	# /bestiary <monster|all>: completes the entry (kills = the class's last stage)
	var ids: Array = gs.data.monsters.keys() if a.size() > 0 and a[0] == "all" else ([a[0]] if a.size() > 0 and gs.data.monsters.has(a[0]) else [])
	if ids.is_empty():
		return "Usage: /bestiary <monster|all>"
	for mid in ids:
		var st: Array = BestiaryService.class_of(gs.data.monsters[mid])["stages"]
		p.bestiary[mid] = maxi(int(p.bestiary.get(mid, 0)), int(st[st.size() - 1]))
	gs.bestiary.send(p)
	return "Bestiary completed: %s" % ", ".join(PackedStringArray(ids))
