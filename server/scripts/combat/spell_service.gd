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
	if s == null and p.gm_on("all"):     # GM: any vocation's words
		s = gs.data.spell_by_words("", raw)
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
	var all := p.gm_on("all")
	if s == null or not (s.vocations.has(p.vocation_id) or all):
		gs.anticheat(p, "cast of unknown/forbidden spell '%s'" % spell_id)
		gs.notice(p, "You cannot use that spell.", "error")
		return
	if not p.is_alive():
		return
	if p.level < s.level_req and not all:
		gs.notice(p, "You need level %d to cast %s." % [s.level_req, s.name], "error"); return
	var now := gs.now_ms
	if not p.gm_on("nocd") and (now < int(p.cooldowns.get(s.id, 0)) or now < int(p.cooldowns.get("g:" + s.group, 0))):
		gs.notice(p, "You are exhausted.", "error"); return
	if p.mana < s.mana and not p.gm_on("god"):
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
		var uses := str(s.conjure.get("uses", ""))
		if uses != "" and gs.inventory.count_item(p, uses) <= 0:
			gs.notice(p, "You need a %s." % gs.data.item(uses).name.to_lower(), "error"); return
		if gs.data.item(it) == null or not gs.inventory.can_fit(p, it, int(s.conjure.get("count", 1))):
			gs.notice(p, "You have no room for that.", "error"); return

	# ---- pay & cooldown ----------------------------------------------------------------
	if not p.gm_on("god"):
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
			if str(s.conjure.get("uses", "")) != "":
				gs.inventory.remove_item(p, str(s.conjure["uses"]), 1)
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
			var bonus := _combo(p, s, now)
			for e in enemies:
				var raw := int(round(_roll(p, s) * bonus))
				var mdef: Defs.MonsterDefinition = e.def if e is ServerMonster else null
				var dmg := raw
				if mdef:
					dmg = int(CombatFormula.vs_monster(gs.rng, mdef, raw, s.element, false, gs.data.combat)["damage"])
				gs.combat.damage_monster(p, e, dmg, s.element, true)

const COMBO_WINDOW_MS := 4000
const COMBO_MAX := 4
const COMBO_STEP := 0.05

## Attack combo: chaining DIFFERENT attack spells (each within 4 s of the previous one)
## grows the combo up to x4, +5% damage per link. The same spell twice, or a pause, resets
## it. Rewards using the whole unlocked kit in rotation. Returns the damage multiplier.
func _combo(p: ServerPlayer, s: Defs.SpellDefinition, now: int) -> float:
	if s.group != "attack":
		return 1.0
	if now <= p.combo_until and p.combo_spell != s.id:
		p.combo_n = mini(COMBO_MAX, p.combo_n + 1)
	else:
		p.combo_n = 1
	p.combo_spell = s.id
	p.combo_until = now + COMBO_WINDOW_MS
	if p.combo_n >= 2:
		gs.fx(p.map_id, "combo", p.id, p.id, p.combo_n, {})
	return 1.0 + COMBO_STEP * (p.combo_n - 1)

## Tiles covered by an area spell cast from `origin` looking at `look` (straight dir).
## Tiles behind walls (no line of sight from the caster) or inside PZ are excluded.
func area_tiles(m: MapInstance, origin: Vector2i, look: Vector2i, s: Defs.SpellDefinition) -> Array:
	if s.area != "":
		return _filter_area(m, origin, shape_tiles(gs.data.areas, s.area, origin, look))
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
	return _filter_area(m, origin, raw)

## Walls, other floors and PZ never take part; nor tiles the centre cannot see.
func _filter_area(m: MapInstance, origin: Vector2i, raw: Array) -> Array:
	var out: Array = []
	for t in raw:
		if out.has(t) or not m.in_bounds(t) or m.blocks_projectile(t) or m.is_pz(t):
			continue
		if t != origin and not m.has_los(origin, t):
			continue
		out.append(t)
	return out

## Tiles of a classic area shape (areas.json). Directional shapes ("front") are anchored on
## the tile in front of `origin`, rotated to `look`; a diagonal look uses the shape's
## diagonal grid when it has one (else the dominant straight direction). Wall shapes are
## centred on `origin` and run across `look`. Others are centred on `origin`.
static func shape_tiles(areas: Dictionary, name: String, origin: Vector2i, look: Vector2i) -> Array:
	var a: Dictionary = areas.get(name, {})
	if a.is_empty():
		return [origin]
	var diag := look.x != 0 and look.y != 0
	if diag and a.has("diag"):
		a = areas.get(str(a["diag"]), a)
	elif diag:
		look = Vector2i(look.x, 0)           # no diagonal version: dominant axis
	if look == Vector2i.ZERO:
		look = Vector2i.DOWN
	var grid: Array = a["grid"]
	var anchor := Vector2i.ZERO
	for r in grid.size():
		for c in grid[r].size():
			if int(grid[r][c]) == 3:
				anchor = Vector2i(c, r)
	var front: bool = a.get("front", false)
	var wall: bool = a.get("wall", false)
	var base := origin + look if front and not diag else (origin + look if front else origin)
	var out: Array = []
	for r in grid.size():
		for c in grid[r].size():
			if int(grid[r][c]) == 0:
				continue
			var o := Vector2i(c, r) - anchor          # grid space: north-facing (or north-west)
			var d := o
			if diag and (front or wall):
				# diagonal grids face north-west: mirror for the other diagonals
				d = Vector2i(o.x * (-1 if look.x > 0 else 1), o.y * (-1 if look.y > 0 else 1))
			elif front or wall:
				if look == Vector2i.DOWN: d = Vector2i(-o.x, -o.y)
				elif look == Vector2i.RIGHT: d = Vector2i(-o.y, o.x)
				elif look == Vector2i.LEFT: d = Vector2i(o.y, -o.x)
			out.append(base + d)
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


# ---- runes (docs/RUNES.md) ---------------------------------------------------------------
const RUNE_RANGE := 7

## Throws a rune item at a creature (`target_id`) or a tile. Everything is validated here:
## the item, level and magic level, vocation, exhaust, range, line of sight and PZ.
func use_rune(p: ServerPlayer, item_id: String, target_id: int, tile: Vector2i) -> void:
	var it := gs.data.item(item_id)
	if it == null or it.rune == "":
		gs.anticheat(p, "use_rune with a non-rune item '%s'" % item_id); return
	var s: Defs.SpellDefinition = gs.data.spells.get(it.rune)
	if s == null or not s.rune or not p.is_alive():
		return
	if gs.inventory.count_item(p, item_id) <= 0:
		gs.notice(p, "You have no %s." % it.name, "error"); return
	var all := p.gm_on("all")
	if not it.allowed_for(p.vocation_id) and not all:
		gs.notice(p, "Your vocation cannot use the %s." % it.name, "error"); return
	if p.level < s.level_req and not all:
		gs.notice(p, "You need level %d to use the %s." % [s.level_req, it.name], "error"); return
	if gs.combat.effective_skill(p, "magic") < s.ml_req and not all:
		gs.notice(p, "You need magic level %d to use the %s." % [s.ml_req, it.name], "error"); return
	var now := gs.now_ms
	if not p.gm_on("nocd") and (now < int(p.cooldowns.get(s.id, 0)) or now < int(p.cooldowns.get("g:" + s.group, 0))):
		gs.notice(p, "You are exhausted.", "error"); return
	var m := gs.world.get_map(p.map_id)
	var target: Creature = null
	if target_id != 0:
		target = gs.world.get_creature(target_id)
		if target == null or target.map_id != p.map_id or not target.is_alive():
			gs.notice(p, "You need a valid target.", "error"); return
		tile = target.pos
	if not m.in_bounds(tile):
		gs.notice(p, "Throw it at a tile or a creature.", "error"); return
	if GridUtil.dist(p.pos, tile) > RUNE_RANGE:
		gs.notice(p, "That is too far away.", "error"); return
	if tile != p.pos and not m.has_los(p.pos, tile):
		gs.notice(p, "You cannot throw there.", "error"); return
	if m.is_pz(p.pos) or m.is_pz(tile):
		gs.notice(p, "You cannot use runes in a protection zone.", "error"); return
	match s.type:
		"paralyze":
			if target == null:
				for c in m.creatures_at(tile):
					if c is ServerMonster and c.is_alive():
						target = c
			if not (target is ServerMonster):
				gs.notice(p, "You need a creature to bind.", "error"); return
		"barrier":
			if not m.is_walkable(tile) or not m.creatures_at(tile).is_empty() or m.fields_at.has(tile):
				gs.notice(p, "There is not enough room.", "error"); return

	# ---- consume and exhaust -------------------------------------------------------------
	gs.inventory.remove_item(p, item_id, 1)
	p.dirty_inv = true
	p.cooldowns[s.id] = now + s.cooldown_ms
	p.cooldowns["g:" + s.group] = now + s.group_cooldown_ms
	gs.training.cancel(p, "rune")
	var extra := {"spell": s.id, "x": tile.x, "y": tile.y, "r": s.radius, "el": s.element, "rune": true}
	var tiles: Array = []
	if s.type in ["circle", "cross", "bomb", "wall"]:
		tiles = shape_tiles(gs.data.areas, s.area, tile, throw_dir(p.pos, tile))
		if s.type in ["circle", "cross"]:
			tiles = _filter_area(m, tile, tiles)
	if s.type in ["circle", "cross"]:
		var flat: Array = []
		for q in tiles:
			flat.append_array([q.x, q.y])
		extra["tiles"] = flat
	gs.fx(p.map_id, "spell", p.id, target.id if target else 0, 0, extra)

	# ---- effects -------------------------------------------------------------------------
	match s.type:
		"circle", "cross":
			gs.combat.mark_battle(p)
			for e in _monsters_on(m, tiles):
				var dmg := int(CombatFormula.vs_monster(gs.rng, e.def, _roll(p, s), s.element, false, gs.data.combat)["damage"])
				gs.combat.damage_monster(p, e, dmg, s.element, true)
		"bomb", "wall":
			gs.combat.mark_battle(p)
			for q in tiles:
				if m.in_bounds(q) and m.is_walkable(q) and not m.is_pz(q):
					_place_field(m, p, s, q)
		"paralyze":
			gs.combat.mark_battle(p)
			target.slow_until = now + int(s.slow.get("duration_ms", 10000))
			target.slow_factor = float(s.slow.get("factor", 2.5))
			if not _slowed.has(target):
				_slowed.append(target)
			m.net_dirty[target.id] = true
			gs.monster_ai.on_attacked(target, p)
			gs.fx(p.map_id, "paralyze", p.id, target.id, 0, {})
		"barrier":
			_place_field(m, p, s, tile)

func _place_field(m: MapInstance, p: ServerPlayer, s: Defs.SpellDefinition, q: Vector2i) -> void:
	var old = m.barriers_at.get(q) if s.type == "barrier" else m.fields_at.get(q)
	if old:
		m.remove_field(old)              # a new field replaces the old one on that tile
	var f := WorldEntities.Field.new()
	f.id = gs.world.new_id()
	f.map_id = m.id
	f.pos = q
	f.owner_id = p.id
	f.name = s.name
	if s.type == "barrier":
		f.barrier = true
		f.sprite = str(s.barrier.get("sprite", "arcane_barrier"))
		f.blocks_projectiles = bool(s.barrier.get("blocks_projectiles", false))
		f.until = gs.now_ms + int(s.barrier.get("duration_ms", 20000))
	else:
		f.sprite = str(s.field.get("sprite", "field_fire"))
		f.element = s.element
		f.damage = s.field.get("damage", [5, 10])
		f.tick_ms = int(s.field.get("tick_ms", 2000))
		f.until = gs.now_ms + int(s.field.get("duration_ms", 30000))
	m.add_field(f)
	if not f.barrier:
		for c in m.creatures_at(q):
			if c is ServerMonster:
				on_field_contact(c, f)

## Direction of a throw from `a` to `b`: diagonal when the two axes are close (within 2:1),
## otherwise the dominant straight direction.
static func throw_dir(a: Vector2i, b: Vector2i) -> Vector2i:
	var d := b - a
	if d == Vector2i.ZERO:
		return Vector2i.DOWN
	var ax := absi(d.x)
	var ay := absi(d.y)
	if ax > 0 and ay > 0 and ax <= ay * 2 and ay <= ax * 2:
		return Vector2i(signi(d.x), signi(d.y))
	return Vector2i(signi(d.x), 0) if ax >= ay else Vector2i(0, signi(d.y))

# ---- field conditions (classic): stepping in (or a field landing on you) starts a
# damage-over-time condition that keeps going after you leave; stepping in again renews it.
const FIELD_CONDITIONS := {
	"fire": {"first": 20, "ticks": [10, 10, 10, 10, 10, 10, 10], "interval": 4000},
	"energy": {"first": 30, "ticks": [25], "interval": 4000},
	"earth": {"first": 5, "poison": [5, 100], "interval": 4000},
}
var _conditioned: Array = []        # monsters with a field condition running
var _slowed: Array = []             # monsters under a Binding Rune (to clear the flag when it ends)

## Classic poison list: starts at `start` and goes down to 1, summing to `total`.
static func poison_list(start: int, total: int) -> Array:
	var out: Array = []
	var sum := 0
	for i in range(start, 0, -1):
		var n := start + 1 - i
		var med := float(n * total) / start
		while true:
			sum += i
			out.append(i)
			var x1 := absf(1.0 - (float(sum) + i) / med)
			var x2 := absf(1.0 - float(sum) / med)
			if not (x1 < x2):
				break
	return out

## A monster may step on a field if it is immune to its element, walks over that kind of
## field, or is ignoring field damage (it was hit while it could not reach its target).
static func can_enter_field(c: ServerMonster, f) -> bool:
	if f == null or f.barrier:
		return true
	var el: String = f.element
	return c.def.resistance(el) >= 1.0 or c.def.walks_on_fields.has(el) or c.ignore_field_damage

## A monster entered a field tile (or a field landed on it): immune monsters are unharmed;
## the others take the first hit and a condition that ticks on.
func on_field_contact(c: ServerMonster, f) -> void:
	if f == null or f.barrier or not c.is_alive() or c.def.resistance(f.element) >= 1.0:
		return
	var cfg: Dictionary = FIELD_CONDITIONS.get(f.element, FIELD_CONDITIONS["fire"])
	var ticks: Array = cfg.get("ticks", [])
	if cfg.has("poison"):
		ticks = poison_list(int(cfg["poison"][0]), int(cfg["poison"][1]))
	c.field_condition = {"element": f.element, "ticks": ticks.duplicate(), "interval": int(cfg["interval"]),
		"next_at": gs.now_ms + int(cfg["interval"]), "owner": f.owner_id}
	if not _conditioned.has(c):
		_conditioned.append(c)
	_field_hit(c, f.element, int(cfg["first"]), f.owner_id)

func _field_hit(c: ServerMonster, element: String, raw: int, owner_id: int) -> void:
	var owner: ServerPlayer = gs.world.get_player(owner_id)
	if owner == null or owner.map_id != c.map_id or not owner.is_alive():
		return
	var dmg := int(CombatFormula.vs_monster(gs.rng, c.def, raw, element, false, gs.data.combat)["damage"])
	gs.combat.damage_monster(owner, c, dmg, element, true)

## Called after every creature step (world_service).
func on_creature_moved(c: Creature) -> void:
	if not (c is ServerMonster):
		return
	var m := gs.world.get_map(c.map_id)
	if m and m.fields_at.has(c.pos):
		on_field_contact(c, m.fields_at[c.pos])

## Fields expire; field conditions tick; the Binding Rune ends.
func tick_fields() -> void:
	var now := gs.now_ms
	if not _slowed.is_empty():
		for c in _slowed.duplicate():
			if not is_instance_valid(c) or not c.is_alive() or now >= c.slow_until:
				_slowed.erase(c)
				if is_instance_valid(c) and c.slow_until > 0:
					c.slow_until = 0
					gs.world.mark_dirty(c)
	for c in _conditioned.duplicate():
		if not is_instance_valid(c) or not c.is_alive() or c.field_condition.is_empty():
			_conditioned.erase(c)
			continue
		var fc: Dictionary = c.field_condition
		if now < int(fc["next_at"]):
			continue
		var ticks: Array = fc["ticks"]
		if ticks.is_empty():
			c.field_condition = {}
			c.ignore_field_damage = false        # the condition ended (classic rule)
			_conditioned.erase(c)
			continue
		fc["next_at"] = now + int(fc["interval"])
		_field_hit(c, str(fc["element"]), int(ticks.pop_front()), int(fc["owner"]))
	for m in gs.world.maps.values():
		if m.fields.is_empty():
			continue
		for f in m.fields.values():
			if now >= f.until:
				m.remove_field(f)
