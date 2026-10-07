class_name MonsterAIService
extends RefCounted
## Monster state machine: IDLE -> ACQUIRE_TARGET -> CHASE <-> ATTACK -> RETURN.
## Only maps with players are simulated (mobile-friendly server load).

var gs: GameServer
var enabled := true   # admin "/freeze" and deterministic tests
var _claims := {}     # "map|x|y" -> [monster id, until ms]: melee slot reservations around targets
const CLAIM_MS := 900

func _init(p_gs: GameServer) -> void:
	gs = p_gs

var _occupied_maps := {}          # map id -> true while it had players at the last tick

func tick() -> void:
	if not enabled:
		return
	for m in gs.world.maps.values():
		if m.players.is_empty():
			# AI only runs where players are. When the last one leaves, monsters that were
			# fighting would freeze where they stood: send them home (healed) instead. Nobody
			# is there to see it, so they go back at once.
			if _occupied_maps.erase(m.id):
				_settle(m)
			continue
		_occupied_maps[m.id] = true
		for c in m.creatures.values():
			if c is ServerMonster and c.is_alive():
				_think(c, m)

func _think(mon: ServerMonster, map: MapInstance) -> void:
	var now := gs.now_ms
	if now < mon.next_think_at:
		return
	mon.next_think_at = now + gs.data.combat.monster_think_ms
	var d := mon.def
	match mon.state:
		ServerMonster.State.IDLE, ServerMonster.State.ACQUIRE_TARGET:
			mon.state = ServerMonster.State.ACQUIRE_TARGET
			var t: ServerPlayer = _find_target(mon, map) if d.aggressive else null
			if t:
				mon.target_id = t.id
				mon.state = ServerMonster.State.CHASE
			else:
				mon.state = ServerMonster.State.IDLE
				_wander(mon, map)
		ServerMonster.State.CHASE, ServerMonster.State.ATTACK:
			var t2 := gs.world.get_player(mon.target_id)
			if mon.leash_override != 0 and GridUtil.dist(mon.pos, mon.spawn_pos) > (mon.leash_override if mon.leash_override > 0 else d.leash_radius):
				_start_return(mon)
				return
			if not _valid_target(mon, t2, map):
				mon.target_id = 0
				var alt := _find_target(mon, map)
				if alt:
					mon.target_id = alt.id
				else:
					mon.state = ServerMonster.State.RETURN if GridUtil.dist(mon.pos, mon.spawn_pos) > 2 else ServerMonster.State.IDLE
				return
			var dist := GridUtil.dist(mon.pos, t2.pos)
			var los := d.attack_range <= 1 or map.has_los(mon.pos, t2.pos)
			if dist <= d.attack_range and los:
				mon.state = ServerMonster.State.ATTACK
				_attack(mon, t2)
			else:
				mon.state = ServerMonster.State.CHASE
				if now >= mon.next_move_at and not d.stationary:
					var r := WorldService.StepResult.BLOCKED
					if d.attack_range <= 1:
						# Melee: take a free tile around the target (surround it) and path
						# around other creatures instead of queueing behind them.
						var slot := _pick_slot(mon, t2, map)
						if slot.x >= 0:
							r = gs.world.step_toward(mon, slot, 0, true, [], _occupied.bind(map, mon))
						else:
							r = gs.world.step_toward(mon, t2.pos, 1, true)
					else:
						var stop := d.attack_range if (dist <= d.attack_range or los) else 1
						r = gs.world.step_toward(mon, t2.pos, maxi(1, stop), true, [], _occupied.bind(map, mon))
					if r != WorldService.StepResult.MOVED:
						mon.next_move_at = now + 250
			if not mon.is_alive():
				return   # a hit thrown back (Mirror Ward charm) can kill it during its own attack
			_abilities(mon, map)
		ServerMonster.State.RETURN:
			if GridUtil.dist(mon.pos, mon.spawn_pos) <= 1:
				_arrive_home(mon)
			elif now >= mon.next_move_at:
				var r2 := gs.world.step_toward(mon, mon.spawn_pos, 1, true)
				if r2 == WorldService.StepResult.NO_PATH or r2 == WorldService.StepResult.BLOCKED:
					mon.next_move_at = now + 500
					if now - mon.path_at > 6000:
						_arrive_home(mon)

## Tiles occupied by other living creatures (players included) — avoided by pathfinding.
## Passed to step_toward as a callable: only built when a path is recomputed.
func _occupied(map: MapInstance, self_mon: Creature) -> Array:
	var out: Array = []
	for c in map.creatures.values():
		if c != self_mon and c.is_alive():
			out.append(c.pos)
	return out

## Best free tile adjacent (Chebyshev 1) to the target for this monster: walkable, not PZ,
## not occupied, not reserved by another monster; closest first (orthogonal preferred).
func _pick_slot(mon: ServerMonster, t: Creature, map: MapInstance) -> Vector2i:
	var now := gs.now_ms
	var best := Vector2i(-1, -1)
	var best_score := 1.0e9
	var cur_key := "%s|%d|%d" % [map.id, mon.pos.x, mon.pos.y]
	for dy in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			if dx == 0 and dy == 0:
				continue
			var q: Vector2i = t.pos + Vector2i(dx, dy)
			if q != mon.pos and (not map.is_walkable(q) or map.is_blocked_for(mon, q)):
				continue
			var key := "%s|%d|%d" % [map.id, q.x, q.y]
			var cl = _claims.get(key)
			if cl != null and int(cl[0]) != mon.id and int(cl[1]) > now:
				continue
			# steps needed with 8-dir movement (diagonals ~1.4), orthogonal slots slightly preferred
			var ax := absi(q.x - mon.pos.x)
			var ay := absi(q.y - mon.pos.y)
			var score := float(maxi(ax, ay) - mini(ax, ay)) + 1.4 * mini(ax, ay)
			if dx != 0 and dy != 0:
				score += 0.3
			if score < best_score:
				best_score = score
				best = q
	if best.x >= 0:
		_claims["%s|%d|%d" % [map.id, best.x, best.y]] = [mon.id, now + CLAIM_MS]
	if _claims.size() > 512:
		for k in _claims.keys():
			if int(_claims[k][1]) <= now:
				_claims.erase(k)
	return best

func _start_return(mon: ServerMonster) -> void:
	mon.target_id = 0
	mon.state = ServerMonster.State.RETURN
	mon.path.clear()

func _arrive_home(mon: ServerMonster) -> void:
	mon.state = ServerMonster.State.IDLE
	if gs.data.combat.monster_return_regen and mon.hp < mon.max_hp:
		mon.hp = mon.max_hp
		mon.damage_by_player.clear()
		gs.world.mark_dirty(mon)

func _valid_target(mon: ServerMonster, t: ServerPlayer, map: MapInstance) -> bool:
	return t != null and t.is_alive() and t.map_id == mon.map_id and not map.is_pz(t.pos) and not t.gm_on("ghost") \
		and GridUtil.dist(mon.pos, t.pos) <= (mon.aggro_override if mon.aggro_override > 0 else mon.def.aggro_radius * 2 + 2)

func _find_target(mon: ServerMonster, map: MapInstance) -> ServerPlayer:
	var best: ServerPlayer = null
	var best_d := 999
	for p in map.players.values():
		if not p.is_alive() or map.is_pz(p.pos) or p.gm_on("ghost"):
			continue
		var dd := GridUtil.dist(mon.pos, p.pos)
		if dd <= (mon.aggro_override if mon.aggro_override > 0 else mon.def.aggro_radius) and dd < best_d:
			best = p
			best_d = dd
	return best

func on_attacked(mon: ServerMonster, attacker: ServerPlayer) -> void:
	if mon.state == ServerMonster.State.RETURN:
		return
	var cur := gs.world.get_player(mon.target_id)
	if cur == null or not cur.is_alive() or cur.map_id != mon.map_id:
		mon.target_id = attacker.id
		mon.state = ServerMonster.State.CHASE

## Taunt: the monster drops its current target and chases the taunter.
func taunt(mon: ServerMonster, p: ServerPlayer) -> void:
	if not mon.is_alive() or mon.state == ServerMonster.State.RETURN:
		return
	mon.target_id = p.id
	mon.state = ServerMonster.State.CHASE

func _wander(mon: ServerMonster, map: MapInstance) -> void:
	if mon.def.stationary or gs.now_ms < mon.next_wander_at or gs.now_ms < mon.next_move_at:
		return
	mon.next_wander_at = gs.now_ms + gs.rng.randi_range(2500, 6000)
	var d := gs.rng.randi_range(1, Fe4rConst.DIR_MAX)
	var to := mon.pos + Fe4rConst.dir_vec(d)
	var roam := mon.home_radius if mon.home_radius > 0 else maxi(2, gs.spawns.radius_of(mon.spawn_id))
	if GridUtil.dist(to, mon.spawn_pos) <= roam:
		gs.world.try_step(mon, d)

func _attack(mon: ServerMonster, t: ServerPlayer) -> void:
	var now := gs.now_ms
	if now < mon.next_attack_at:
		return
	var d := mon.def
	var c := gs.data.combat
	mon.next_attack_at = now + d.attack_interval_ms
	var melee := d.attack_range <= 1
	if not melee:
		gs.fx(mon.map_id, "shot", mon.id, t.id, 0, {"el": d.attack_element})
	var raw := gs.rng.randi_range(int(d.attack[0]), int(d.attack[1]))
	var res := CombatFormula.vs_player(gs.rng, raw, d.attack_element, melee,
		gs.combat.shield_defense(t), gs.combat.effective_skill(t, "shielding"), gs.combat.total_armor(t), c)
	if res["shield_used"]:
		gs.skills.add_tries(t, "shielding", c.shielding_tries_per_block)
	gs.combat.damage_player(t, int(res["damage"]), mon, d.attack_element, melee)

func _abilities(mon: ServerMonster, map: MapInstance) -> void:
	var now := gs.now_ms
	for i in mon.def.abilities.size():
		var a: Dictionary = mon.def.abilities[i]
		if str(a.get("type", "")) != "aoe":
			continue
		var ready := int(mon.ability_ready_at.get(i, -1))
		if ready < 0:
			mon.ability_ready_at[i] = now + int(a.get("interval_ms", 6000))
			continue
		if now < ready:
			continue
		mon.ability_ready_at[i] = now + int(a.get("interval_ms", 6000))
		var radius := int(a.get("radius", 1))
		var el := str(a.get("element", "physical"))
		gs.fx(mon.map_id, "aoe", mon.id, 0, 0, {"x": mon.pos.x, "y": mon.pos.y, "r": radius, "el": el, "name": str(a.get("name", ""))})
		for p in map.players.values():
			if not mon.is_alive():
				return
			if p.is_alive() and GridUtil.dist(p.pos, mon.pos) <= radius and not map.is_pz(p.pos):
				var dmg := gs.rng.randi_range(int(a["damage"][0]), int(a["damage"][1]))
				var res := CombatFormula.vs_player(gs.rng, dmg, el, false, 0, 0, gs.combat.total_armor(p), gs.data.combat)
				gs.combat.damage_player(p, int(res["damage"]), mon, el, false)

## The map just emptied: every monster away from its spot (or still on a target) goes home.
func _settle(map: MapInstance) -> void:
	for c in map.creatures.values():
		if not (c is ServerMonster) or not c.is_alive():
			continue
		var mon: ServerMonster = c
		if mon.target_id == 0 and mon.state == ServerMonster.State.IDLE and GridUtil.dist(mon.pos, mon.spawn_pos) <= 2:
			continue
		mon.target_id = 0
		mon.path.clear()
		if mon.pos != mon.spawn_pos and not map.is_blocked_for(mon, mon.spawn_pos):
			map.move_creature(mon, mon.spawn_pos)
			gs.world.mark_dirty(mon)
		_arrive_home(mon)
