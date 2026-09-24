class_name SpellService
extends RefCounted
## Spells: validation (vocation, level, mana, cooldowns, range, LOS, PZ) and effects.
## Mana is spent server-side and feeds Magic Level progression.
## Area shapes: wave/front (widths per step in the look direction), beam (straight line),
## circle (round area around the caster). Spells can also be cast by typing their words.

var gs: GameServer

func _init(p_gs: GameServer) -> void:
	gs = p_gs

## Chat hook: returns true when `text` was a spell incantation (it is then cast, and
## the words are said aloud). Optional target: `vaen sio "Name` heals that player.
func try_words(p: ServerPlayer, text: String) -> bool:
	var raw := text.strip_edges()
	var arg := ""
	var q := raw.find("\"")
	if q >= 0:
		arg = raw.substr(q + 1).strip_edges().trim_suffix("\"")
		raw = raw.substr(0, q).strip_edges()
	var s := gs.data.spell_by_words(p.vocation_id, raw)
	if s == null:
		return false
	var tid := 0
	if arg != "":
		var f := gs.world.find_player_by_name(arg)
		if f == null:
			gs.notice(p, "A player with this name is not online.", "error")
			return true
		tid = f.id
	cast(p, s.id, tid)
	return true

func cast(p: ServerPlayer, spell_id: String, target_id: int) -> void:
	var s: Defs.SpellDefinition = gs.data.spells.get(spell_id)
	if s == null or not s.vocations.has(p.vocation_id):
		gs.anticheat(p, "cast of unknown/forbidden spell '%s'" % spell_id)
		gs.notice(p, "You cannot use that spell.", "error")
		return
	if not p.is_alive():
		return
	if p.level < s.level_req:
		gs.notice(p, "You need level %d to cast %s." % [s.level_req, s.name], "error"); return
	var now := gs.now_ms
	if now < int(p.cooldowns.get(s.id, 0)) or now < int(p.cooldowns.get("g:" + s.group, 0)):
		gs.notice(p, "You are exhausted.", "error"); return
	if p.mana < s.mana:
		gs.notice(p, "You do not have enough mana.", "error"); return
	var m := gs.world.get_map(p.map_id)
	if s.aggressive and m.is_pz(p.pos):
		gs.notice(p, "You cannot attack in a protection zone.", "error"); return

	# ---- resolve targets -------------------------------------------------------------
	var enemies: Array = []
	var friends: Array = []
	var tiles: Array = []
	var center := p.pos
	match s.type:
		"target_damage":
			var tid := target_id if target_id != 0 else p.target_id
			var t := gs.world.get_creature(tid)
			if gs.targets.validate(p, t) != "":
				gs.notice(p, "You need a valid target.", "error"); return
			if GridUtil.dist(p.pos, t.pos) > s.range_tiles:
				gs.notice(p, "Target is out of range.", "error"); return
			if not m.has_los(p.pos, t.pos):
				gs.notice(p, "Target is not in sight.", "error"); return
			center = t.pos
			enemies = [t]
			gs.combat.face(p, t.pos)
		"wave", "front", "beam", "circle":
			# Waves/beams follow where the character looks; with a target, turn to it first.
			var t2 := gs.world.get_creature(p.target_id)
			if s.type != "circle" and t2 != null and t2.map_id == p.map_id:
				gs.combat.face(p, t2.pos)
			tiles = area_tiles(m, p.pos, p.look_dir, s)
			enemies = _monsters_on(m, tiles)
		"taunt":
			for c in m.creatures.values():
				if c is ServerMonster and c.is_alive() and GridUtil.dist(c.pos, p.pos) <= s.radius:
					enemies.append(c)
		"self_heal", "buff", "heal_over_time", "conjure":
			friends = [p]
		"target_heal":
			var fid := target_id if target_id != 0 else p.friendly_target_id
			var f := gs.world.get_player(fid) if fid != 0 else p
			if f == null or f.map_id != p.map_id or not f.is_alive():
				f = p
			if GridUtil.dist(p.pos, f.pos) > s.range_tiles or not m.has_los(p.pos, f.pos):
				gs.notice(p, "Target is out of range.", "error"); return
			friends = [f]
		"party_heal", "party_buff":
			friends = [p]
			for member in gs.party.online_members(p):
				if member != p and member.map_id == p.map_id and GridUtil.dist(member.pos, p.pos) <= s.radius:
					friends.append(member)
		_:
			gs.notice(p, "That spell cannot be cast.", "error"); return
	if s.type == "conjure":
		var it := str(s.conjure.get("item", ""))
		if gs.data.item(it) == null or not gs.inventory.can_fit(p, it, int(s.conjure.get("count", 1))):
			gs.notice(p, "You have no room for that.", "error"); return

	# ---- pay & cooldown ----------------------------------------------------------------
	p.mana -= s.mana
	gs.skills.add_mana_spent(p, s.mana)
	p.cooldowns[s.id] = now + s.cooldown_ms
	p.cooldowns["g:" + s.group] = now + s.group_cooldown_ms
	p.dirty_self = true
	gs.training.cancel(p, "spell")
	var extra := {"spell": s.id, "x": center.x, "y": center.y, "r": s.radius, "el": s.element}
	if not tiles.is_empty():
		var flat: Array = []
		for tl in tiles:
			flat.append_array([tl.x, tl.y])
		extra["tiles"] = flat
	gs.fx(p.map_id, "spell", p.id, target_id, 0, extra)
	if s.words != "":
		gs.chat.say_spell(p, s.words)

	# ---- effects ---------------------------------------------------------------------
	match s.type:
		"taunt":
			gs.combat.mark_battle(p)
			for e in enemies:
				gs.monster_ai.taunt(e, p)
		"conjure":
			gs.inventory.add_item(p, str(s.conjure["item"]), int(s.conjure.get("count", 1)))
			p.dirty_inv = true
		"buff", "party_buff":
			for f in friends:
				f.buffs[str(s.buff.get("stat", ""))] = {"amount": float(s.buff.get("amount", 0)), "until": now + int(s.buff.get("duration_ms", 10000))}
				f.dirty_self = true
				gs.fx(f.map_id, "buff", p.id, f.id, 0, {"spell": s.id})
		"heal_over_time":
			var r := _range(p, s)
			p.hots = p.hots.filter(func(h): return str(h["spell"]) != s.id)
			p.hots.append({"spell": s.id, "min": r.x, "max": r.y, "interval": s.tick_ms,
				"next_at": now + s.tick_ms, "until": now + s.duration_ms})
			gs.fx(p.map_id, "buff", p.id, p.id, 0, {"spell": s.id})
		"self_heal", "target_heal", "party_heal":
			for f in friends:
				gs.combat.heal(p, f, _roll(p, s))
		_:
			gs.combat.mark_battle(p)
			p.last_party_contribution_at = now
			for e in enemies:
				var raw := _roll(p, s)
				var mdef: Defs.MonsterDefinition = e.def if e is ServerMonster else null
				var dmg := raw
				if mdef:
					dmg = int(CombatFormula.vs_monster(gs.rng, mdef, raw, s.element, false, gs.data.combat)["damage"])
				gs.combat.damage_monster(p, e, dmg, s.element, true)

## Tiles covered by an area spell cast from `origin` looking at `look` (straight dir).
## Tiles behind walls (no line of sight from the caster) or inside PZ are excluded.
func area_tiles(m: MapInstance, origin: Vector2i, look: Vector2i, s: Defs.SpellDefinition) -> Array:
	var raw: Array = []
	if look == Vector2i.ZERO or (look.x != 0 and look.y != 0):
		look = Vector2i(look.x, 0) if look.x != 0 else Vector2i(0, 1)
	var side := Vector2i(-look.y, look.x)
	match s.type:
		"circle":
			for dy in range(-s.radius, s.radius + 1):
				for dx in range(-s.radius, s.radius + 1):
					if dx * dx + dy * dy <= s.radius * s.radius + s.radius:
						raw.append(origin + Vector2i(dx, dy))
		"beam":
			for i in range(1, s.length + 1):
				raw.append(origin + look * i)
		_:  # wave / front
			for i in s.widths.size():
				var half := (int(s.widths[i]) - 1) / 2
				for k in range(-half, half + 1):
					raw.append(origin + look * (i + 1) + side * k)
	var out: Array = []
	for t in raw:
		if not m.in_bounds(t) or m.blocks_projectile(t) or m.is_pz(t):
			continue
		if t != origin and not m.has_los(origin, t):
			continue
		out.append(t)
	return out

func _monsters_on(m: MapInstance, tiles: Array) -> Array:
	var out: Array = []
	for c in m.creatures.values():
		if c is ServerMonster and c.is_alive() and tiles.has(c.pos):
			out.append(c)
	return out

func _range(p: ServerPlayer, s: Defs.SpellDefinition) -> Vector2i:
	var skill_value := 0.0
	if s.formula == "weapon":
		var w := gs.combat.weapon_def(p)
		var atk := w.weapon.attack if w else 4
		var cat := w.weapon.category if w else "club"
		if cat == "distance":
			var ammo_st = p.equipment.get("ammo")
			var ad: Defs.ItemDefinition = gs.data.item(str(ammo_st["id"])) if ammo_st else null
			if ad: atk += int(ad.ammo.get("attack", 0))
		skill_value = gs.combat.effective_skill(p, w.weapon.skill_id() if w else "club") * atk / 20.0
	else:
		skill_value = float(gs.combat.effective_skill(p, "magic"))
	return CombatFormula.spell_range(s, p.level, skill_value)

func _roll(p: ServerPlayer, s: Defs.SpellDefinition) -> int:
	var r := _range(p, s)
	return gs.rng.randi_range(r.x, r.y)
