class_name WorldService
extends RefCounted
## Maps, entity registry, authoritative movement (manual / chase / follow), teleports
## and per-map replication batching. Movement speed is enforced here: the client only
## sets a desired direction, the server decides when a step happens.

enum StepResult { MOVED, ARRIVED, BLOCKED, NO_PATH }

var gs: GameServer
var maps := {}                 # id -> MapInstance
var entities := {}             # id -> Creature
var players := {}              # id -> ServerPlayer (in world)
var players_by_name := {}      # lowercase name -> ServerPlayer
var corpses := {}              # id -> Corpse
var objects := {}              # id -> WorldObject
var _next_id := 1

func _init(p_gs: GameServer) -> void:
	gs = p_gs

func setup() -> void:
	for mid in gs.data.maps:
		var mdef: Defs.MapDefinition = gs.data.maps[mid]
		var m := MapInstance.new(mdef, gs.data)
		maps[mid] = m
		for o in mdef.objects:
			var wo := WorldEntities.WorldObject.new()
			wo.id = new_id()
			wo.type = str(o.get("type", ""))
			wo.map_id = mid
			wo.pos = GridUtil.arr_to_v2i(o.get("pos"))
			for k in o:
				if k != "type" and k != "pos":
					wo.props[k] = o[k]           # dungeon objects: key, sprite, name, text... (D-084)
			m.add_object(wo)
			objects[wo.id] = wo
		for n in mdef.npcs:
			var nd: Defs.NpcDefinition = gs.data.npcs.get(str(n.get("def", "")))
			if nd == null:
				continue
			var npc := WorldEntities.ServerNpc.new(nd)
			npc.id = new_id()
			npc.map_id = mid
			npc.pos = GridUtil.arr_to_v2i(n.get("pos"))
			npc.home = npc.pos
			entities[npc.id] = npc
			m.add_creature(npc)
	gs.log.info("world", "loaded %d maps, %d objects" % [maps.size(), objects.size()])

func new_id() -> int:
	_next_id += 1
	return _next_id

func get_map(id: String) -> MapInstance:
	return maps.get(id)

func get_creature(id: int) -> Creature:
	return entities.get(id)

func get_player(id: int) -> ServerPlayer:
	return players.get(id)

func find_player_by_name(name: String) -> ServerPlayer:
	return players_by_name.get(name.to_lower())

func get_object(id: int) -> WorldEntities.WorldObject:
	return objects.get(id)

# ---- entity lifecycle -----------------------------------------------------------
func add_player(p: ServerPlayer) -> void:
	var m := get_map(p.map_id)
	if m == null:
		p.map_id = gs.data.character.home_map
		m = get_map(p.map_id)
		p.pos = m.def.spawn_point
	if not m.is_walkable(p.pos) or m.teleports.has(p.pos):
		p.pos = m.def.spawn_point
	var free := m.find_free_tile_near(p.pos, 3, false, null, p)
	if free.x >= 0:
		p.pos = free
	entities[p.id] = p
	players[p.id] = p
	players_by_name[p.name.to_lower()] = p
	m.add_creature(p)

func remove_player(p: ServerPlayer) -> void:
	var m := get_map(p.map_id)
	if m:
		m.remove_creature(p)
	entities.erase(p.id)
	players.erase(p.id)
	if players_by_name.get(p.name.to_lower()) == p:
		players_by_name.erase(p.name.to_lower())

func add_monster(mon: ServerMonster, map_id: String, pos: Vector2i) -> void:
	mon.id = new_id()
	mon.map_id = map_id
	mon.pos = pos
	entities[mon.id] = mon
	get_map(map_id).add_creature(mon)

func remove_creature(c: Creature) -> void:
	var m := get_map(c.map_id)
	if m:
		m.remove_creature(c)
	entities.erase(c.id)

func add_corpse(c: WorldEntities.Corpse) -> void:
	corpses[c.id] = c
	var m := get_map(c.map_id)
	m.corpses[c.id] = c
	m.net_dirty[c.id] = true

func remove_corpse(c: WorldEntities.Corpse) -> void:
	corpses.erase(c.id)
	var m := get_map(c.map_id)
	if m:
		m.corpses.erase(c.id)
		m.net_dirty.erase(c.id)
		m.net_removed.append(c.id)

func mark_dirty(e) -> void:
	var m := get_map(e.map_id)
	if m:
		m.net_dirty[e.id] = true

# ---- movement ---------------------------------------------------------------------
func set_move_dir(p: ServerPlayer, d: int) -> void:
	if d < 0 or d > Fe4rConst.DIR_MAX:
		gs.anticheat(p, "invalid move dir %d" % d)
		return
	p.move_dir = d
	if d != 0:
		if p.follow_id != 0:
			set_follow(p, 0)
		p.walk_goal = Vector2i(-1, -1)
		p.path.clear()

## Tap-to-walk: the server pathfinds; manual input or a new goal replaces it.
func set_walk_to(p: ServerPlayer, goal: Vector2i, stop_range: int) -> void:
	var m := get_map(p.map_id)
	# a click as far as the edge of a wide screen (first-hour review 2026-11-09: the training yard,
	# 45 tiles from the arrival, was ignored at the old 30)
	if m == null or not m.in_bounds(goal) or GridUtil.dist(goal, p.pos) > 60:
		p.walk_goal = Vector2i(-1, -1)
		return
	if p.follow_id != 0:
		set_follow(p, 0)
	p.walk_goal = goal
	p.walk_range = clampi(stop_range, 0, 3)
	p.walk_fail_since = 0
	p.path.clear()

## Classic "turn in place" (Shift + direction): faces up/right/down/left without stepping,
## so a wave or beam goes that way. Diagonals are not a facing.
func turn(p: ServerPlayer, d: int) -> void:
	if d < 1 or d > 4 or not p.is_alive():
		return
	var v := Fe4rConst.dir_vec(d)
	p.look_dir = v
	if v.x != 0 and p.facing_left != (v.x < 0):
		p.facing_left = v.x < 0
		mark_dirty(p)
	p.dirty_self = true

func step_ms_for(c: Creature) -> int:
	if c is ServerPlayer:
		return gs.combat.player_step_ms(c)
	if c is ServerMonster:
		var base: int = c.def.step_ms
		if c.catching_up:
			# pursuit stride (D-084): a lured monster closes the gap at about walking speed
			base = int(base * float(c.chase.get("catch_up", 1.0)))
		if gs.now_ms < c.slow_until:
			return int(base * c.slow_factor)     # Binding Rune
		return base
	return 400

## One authoritative step. Returns true when the creature moved.
func try_step(c: Creature, d: int) -> bool:
	var m := get_map(c.map_id)
	var v := Fe4rConst.dir_vec(d)
	if m == null or v == Vector2i.ZERO:
		return false
	var was_left := c.facing_left
	if v.x < 0: c.facing_left = true
	elif v.x > 0: c.facing_left = false
	if c is ServerPlayer:
		var lk := Vector2i(v.x, 0) if v.x != 0 else v
		if lk != c.look_dir:
			c.look_dir = lk
			c.dirty_self = true
	var to := c.pos + v
	if m.is_blocked_for(c, to):
		if was_left != c.facing_left:
			m.net_dirty[c.id] = true
		return false
	var ms := step_ms_for(c)
	if Fe4rConst.is_diagonal(d):
		ms = int(round(ms * gs.data.combat.diagonal_step_multiplier))
	m.move_creature(c, to)
	gs.spells.on_creature_moved(c)
	c.last_step_ms = ms
	c.next_move_at = gs.now_ms + ms
	if c is ServerPlayer:
		_on_player_moved(c)
	return true

func _on_player_moved(p: ServerPlayer) -> void:
	gs.training.cancel(p, "moved")
	var m := get_map(p.map_id)
	if p.open_corpse_id != 0:
		var cp = corpses.get(p.open_corpse_id)
		if cp == null or GridUtil.dist(cp.pos, p.pos) > gs.data.combat.loot_range:
			p.open_corpse_id = 0
			gs.send(p, {"t": Proto.S_CORPSE, "id": 0})
	if m.is_pz(p.pos) and p.target_id != 0:
		gs.targets.clear(p, "pz")
	p.dirty_self = true
	gs.quests.on_step(p)
	if m.teleports.has(p.pos):
		var tp: Dictionary = m.teleports[p.pos]
		change_map(p, tp["map"], tp["pos"])

## Path-following toward `goal` until within `stop_range` (Chebyshev). Used by chase,
## follow and monster AI. Recomputes the path when stale; sidesteps dynamic blockers.
## `avoid_fn` (optional) returns more tiles to avoid; it only runs when a path is computed.
func step_toward(c: Creature, goal: Vector2i, stop_range: int, for_monster: bool, avoid: Array = [], avoid_fn := Callable()) -> int:
	if GridUtil.dist(c.pos, goal) <= stop_range:
		return StepResult.ARRIVED
	var m := get_map(c.map_id)
	if c.path.is_empty() or c.path_goal != goal or gs.now_ms - c.path_at > gs.data.combat.chase_repath_ms:
		if avoid_fn.is_valid():
			avoid = avoid + avoid_fn.call()
		if for_monster and c is ServerMonster and not m.fields_at.is_empty():
			var blocked: Array = []
			for q in m.fields_at:
				if not SpellService.can_enter_field(c, m.fields_at[q]):
					blocked.append(q)
			avoid = avoid + blocked                     # walk around the fields it may not enter
		if c is ServerPlayer and not m.danger.is_empty():
			avoid = avoid + m.danger.keys()              # around a boss's marks (D-087)
		c.path = m.find_path(for_monster, c.pos, goal, 120 if c is ServerPlayer else 60, avoid)
		if c is ServerMonster:
			c.no_path = c.path.is_empty()
		c.path_goal = goal
		c.path_at = gs.now_ms
	if c.path.is_empty():
		return _greedy_step(c, goal)
	var nxt: Vector2i = c.path[0]
	if c is ServerPlayer and m.danger.has(nxt):
		c.path.clear()
		return StepResult.BLOCKED                         # waits outside the marks until they land
	var d := Fe4rConst.vec_dir(nxt - c.pos)
	if d == Fe4rConst.Dir.NONE:
		c.path.clear()
		return StepResult.BLOCKED
	if try_step(c, d):
		if not c.path.is_empty():
			c.path.pop_front()
		return StepResult.MOVED
	c.path.clear()
	return _greedy_step(c, goal)

func _greedy_step(c: Creature, goal: Vector2i) -> int:
	var delta := goal - c.pos
	var options: Array[int] = []
	if delta.x != 0 and delta.y != 0:
		options.append(Fe4rConst.vec_dir(Vector2i(signi(delta.x), signi(delta.y))))
	if absi(delta.x) >= absi(delta.y):
		if delta.x != 0: options.append(Fe4rConst.Dir.RIGHT if delta.x > 0 else Fe4rConst.Dir.LEFT)
		if delta.y != 0: options.append(Fe4rConst.Dir.DOWN if delta.y > 0 else Fe4rConst.Dir.UP)
	else:
		if delta.y != 0: options.append(Fe4rConst.Dir.DOWN if delta.y > 0 else Fe4rConst.Dir.UP)
		if delta.x != 0: options.append(Fe4rConst.Dir.RIGHT if delta.x > 0 else Fe4rConst.Dir.LEFT)
	var before := GridUtil.dist(c.pos, goal)
	var m := get_map(c.map_id)
	for d in options:
		var to := c.pos + Fe4rConst.dir_vec(d)
		if c is ServerPlayer and m.danger.has(to):
			continue
		if GridUtil.dist(to, goal) <= before and try_step(c, d):
			return StepResult.MOVED
	return StepResult.BLOCKED

func tick_players() -> void:
	var now := gs.now_ms
	for p in players.values():
		if not p.is_alive() or now < p.next_move_at:
			continue
		if p.move_dir != 0:
			if try_step(p, p.move_dir):
				p.manual_until = now + 400
			else:
				p.next_move_at = now + 100
			continue
		if p.walk_goal.x >= 0:
			var wr := step_toward(p, p.walk_goal, p.walk_range, false)
			if wr == StepResult.ARRIVED:
				p.walk_goal = Vector2i(-1, -1)
			elif wr != StepResult.MOVED:
				p.next_move_at = now + 150
				if p.walk_fail_since == 0:
					p.walk_fail_since = now
				elif now - p.walk_fail_since > 2000:
					p.walk_goal = Vector2i(-1, -1)
			else:
				p.walk_fail_since = 0
		elif p.follow_id != 0:
			_follow_step(p)
		elif p.target_id != 0 and p.fight_mode == "chase" and now >= p.manual_until and p.training.is_empty():
			var t := get_creature(p.target_id)
			if t and t.map_id == p.map_id and t.is_alive():
				var rng_tiles := gs.combat.attack_range(p)
				var m := get_map(p.map_id)
				var in_range := GridUtil.dist(p.pos, t.pos) <= rng_tiles and (rng_tiles <= 1 or m.has_los(p.pos, t.pos))
				if not in_range:
					var r := step_toward(p, t.pos, rng_tiles if rng_tiles <= 1 else 1, false)
					if r == StepResult.BLOCKED or r == StepResult.NO_PATH:
						p.next_move_at = now + 150

# ---- follow -------------------------------------------------------------------------
func set_follow(p: ServerPlayer, target_id: int) -> void:
	if target_id == 0:
		if p.follow_id != 0:
			p.follow_id = 0
			gs.send(p, {"t": Proto.S_FOLLOW, "id": 0})
		return
	var t := get_player(target_id)
	if t == null or t == p or t.map_id != p.map_id:
		gs.notice(p, "You cannot follow that.", "error")
		return
	if not gs.party.same_party(p, t):
		gs.notice(p, "You can only follow members of your party.", "error")
		return
	if GridUtil.dist(p.pos, t.pos) > gs.data.party.follow_max_distance:
		gs.notice(p, "Too far away to follow.", "error")
		return
	gs.training.cancel(p, "follow")
	p.follow_id = target_id
	p.follow_fail_since = 0
	p.move_dir = 0
	gs.send(p, {"t": Proto.S_FOLLOW, "id": target_id, "name": t.name})

func _follow_step(p: ServerPlayer) -> void:
	var t := get_player(p.follow_id)
	var cfg := gs.data.party
	if t == null or t.map_id != p.map_id:
		_cancel_follow(p, "Follow target left the area.")
		return
	if GridUtil.dist(p.pos, t.pos) > cfg.follow_max_distance:
		_cancel_follow(p, "Follow target is too far away.")
		return
	var r := step_toward(p, t.pos, cfg.follow_keep_distance, false)
	if r == StepResult.MOVED or r == StepResult.ARRIVED:
		p.follow_fail_since = 0
		return
	p.next_move_at = gs.now_ms + 150
	if p.follow_fail_since == 0:
		p.follow_fail_since = gs.now_ms
	elif gs.now_ms - p.follow_fail_since > cfg.follow_path_fail_ms:
		_cancel_follow(p, "No path to follow target.")

func _cancel_follow(p: ServerPlayer, why: String) -> void:
	set_follow(p, 0)
	gs.notice(p, why)

## Moves a player a few tiles on its own map (through a dungeon door, D-084): the client sees
## it slide there like a step. Teleport tiles on the destination are not triggered.
func move_player_to(p: ServerPlayer, to: Vector2i) -> void:
	var m := get_map(p.map_id)
	if m == null or m.is_blocked_for(p, to):
		return
	m.move_creature(p, to)
	p.path.clear()
	p.move_dir = 0
	p.walk_goal = Vector2i(-1, -1)
	p.last_step_ms = gs.data.combat.player_step_ms * 2
	p.next_move_at = gs.now_ms + gs.data.combat.player_step_ms
	p.dirty_self = true
	mark_dirty(p)
	gs.quests.on_step(p)

# ---- map transitions -------------------------------------------------------------
func change_map(p: ServerPlayer, map_id: String, pos: Vector2i) -> void:
	var dest := get_map(map_id)
	if dest == null:
		gs.log.error("world", "teleport to unknown map %s" % map_id)
		return
	var old := get_map(p.map_id)
	gs.metrics.hunt_end(p)                # the stay on the old map ends (D-132)
	if old:
		old.remove_creature(p)
	gs.targets.clear(p, "map")
	set_follow(p, 0)
	gs.training.cancel(p, "map")
	p.open_corpse_id = 0
	p.path.clear()
	p.move_dir = 0
	p.walk_goal = Vector2i(-1, -1)
	p.map_id = map_id
	var free := dest.find_free_tile_near(pos, 3, false, null, p)
	p.pos = free if free.x >= 0 else dest.def.spawn_point
	dest.add_creature(p)
	p.next_move_at = gs.now_ms + 200
	p.dirty_self = true
	gs.send(p, {"t": Proto.S_MAP_ENTER, "map": map_id, "x": p.pos.x, "y": p.pos.y, "entities": gs.interest.snapshot(p)})
	gs.quests.on_map_enter(p, map_id)
	gs.dungeons.send_state(p)                # which doors, seals and altars are open for it (D-084)
	gs.hunting.on_map_enter(p, map_id)       # hunting grounds reached (trail shortcut)
	gs.log.debug("world", "%s -> %s %s" % [p.name, map_id, p.pos])

func snapshot(map_id: String) -> Array:
	var m := get_map(map_id)
	var out: Array = []
	if m == null:
		return out
	for c in m.creatures.values():
		out.append(c.net_state())
	for o in m.objects.values():
		out.append(o.net_state())
	for cp in m.corpses.values():
		out.append(cp.net_state())
	for f in m.fields.values():
		out.append(f.net_state())
	return out

# ---- replication ------------------------------------------------------------------
## Once per tick: dirty entities, removals, `self` and `inv` go out to the players who can
## see them (area of interest and partial updates: InterestService).
func flush() -> void:
	gs.interest.flush()
