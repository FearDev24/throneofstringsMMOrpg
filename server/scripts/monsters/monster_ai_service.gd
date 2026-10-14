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
	if mon.dash and now >= mon.next_move_at:
		mon.dash = false
		gs.world.mark_dirty(mon)
	# a boss winding up a telegraphed skill does nothing else (BossMechanics, D-087)
	if not mon.mech.is_empty() or gs.boss_mech.has(mon):
		gs.boss_mech.tick_hazards(mon, map)          # contaminated ground keeps hurting (D-089)
		if mon.state in [ServerMonster.State.CHASE, ServerMonster.State.ATTACK] and gs.boss_mech.think(mon, map):
			return
	match mon.state:
		ServerMonster.State.IDLE, ServerMonster.State.ACQUIRE_TARGET:
			mon.catching_up = false
			mon.state = ServerMonster.State.ACQUIRE_TARGET
			var t: ServerPlayer = _find_target(mon, map) if d.aggressive else null
			if t:
				mon.target_id = t.id
				mon.last_contact_ms = now
				mon.state = ServerMonster.State.CHASE
			else:
				mon.state = ServerMonster.State.IDLE
				_wander(mon, map)
		ServerMonster.State.CHASE, ServerMonster.State.ATTACK:
			var t2 := gs.world.get_player(mon.target_id)
			# leash: too far from its spawn, it walks back. A pursuit profile's max_chase (D-084)
			# replaces leash_radius, so a lure can bring it across a hunt, but not across the world.
			var leash := mon.leash_override if mon.leash_override > 0 else int(mon.chase.get("max_chase", d.leash_radius))
			if mon.leash_override != 0 and GridUtil.dist(mon.pos, mon.spawn_pos) > leash:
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
			# ranged creatures that keep their distance step back from a player at their side
			if d.keep_distance > 0 and d.attack_range > 1 and dist < d.keep_distance and now >= mon.next_move_at \
					and not d.stationary and _step_back(mon, t2, map):
				dist = GridUtil.dist(mon.pos, t2.pos)
			var los := d.attack_range <= 1 or map.has_los(mon.pos, t2.pos)
			mon.catching_up = dist > 2 and mon.chase.has("catch_up")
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
			mon.catching_up = false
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
	mon.catching_up = false
	mon.target_id = 0
	mon.state = ServerMonster.State.RETURN
	mon.path.clear()

func _arrive_home(mon: ServerMonster) -> void:
	mon.state = ServerMonster.State.IDLE
	release_brood(mon)                              # nobody left to fight: its brood melts back into the mud
	if gs.boss_mech.has(mon) and mon.mech.get("started", false):
		gs.boss_mech.reset(mon)                     # nobody left to fight: the next fight starts over
	if gs.data.combat.monster_return_regen and mon.hp < mon.max_hp:
		mon.hp = mon.max_hp
		mon.damage_by_player.clear()
		gs.world.mark_dirty(mon)

## Still worth chasing? Classic: while the target is within aggro_radius*2+2. With a pursuit
## profile (D-084): while it is within lose_distance, and for give_up_ms after it last was,
## so a lure that pulls ahead for a moment is not dropped. A target inside a tile monsters
## may not enter (PZ, entrance halls, the lever room) gives no contact.
func _valid_target(mon: ServerMonster, t: ServerPlayer, map: MapInstance) -> bool:
	if t == null or not t.is_alive() or t.map_id != mon.map_id or map.is_pz(t.pos) or t.gm_on("ghost"):
		return false
	var dist := GridUtil.dist(mon.pos, t.pos)
	if mon.aggro_override > 0:
		return dist <= mon.aggro_override
	if dist <= int(mon.chase.get("lose_distance", mon.def.aggro_radius * 2 + 2)) and not map.monster_barred(t.pos):
		mon.last_contact_ms = gs.now_ms
		return true
	return gs.now_ms - mon.last_contact_ms < int(mon.chase.get("give_up_ms", 0))

## Ranged creature with keep_distance: one step to the free tile farthest from the target that
## still has it in range and in sight. False when there is none (cornered: it keeps shooting).
func _step_back(mon: ServerMonster, t: Creature, map: MapInstance) -> bool:
	var best_d := 0
	var cur := GridUtil.dist(mon.pos, t.pos)
	var dir := 0
	for dd in range(1, Fe4rConst.DIR_MAX + 1):
		var q := mon.pos + Fe4rConst.dir_vec(dd)
		var nd := GridUtil.dist(q, t.pos)
		if nd <= cur or nd <= best_d or nd > mon.def.attack_range or map.is_blocked_for(mon, q) or not map.has_los(q, t.pos):
			continue
		best_d = nd
		dir = dd
	return dir != 0 and gs.world.try_step(mon, dir)

func _find_target(mon: ServerMonster, map: MapInstance) -> ServerPlayer:
	var best: ServerPlayer = null
	var best_d := 999
	for p in map.players.values():
		if not p.is_alive() or map.monster_barred(p.pos) or p.gm_on("ghost"):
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
		mon.last_contact_ms = gs.now_ms
		mon.state = ServerMonster.State.CHASE

## Taunt: the monster drops its current target and chases the taunter.
func taunt(mon: ServerMonster, p: ServerPlayer) -> void:
	if not mon.is_alive() or mon.state == ServerMonster.State.RETURN:
		return
	mon.target_id = p.id
	mon.last_contact_ms = gs.now_ms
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
	mon.next_attack_at = now + int(d.attack_interval_ms * mon.attack_speed_mult)
	var melee := d.attack_range <= 1
	if not melee:
		gs.fx(mon.map_id, "shot", mon.id, t.id, 0, {"el": d.attack_element})
	var raw := gs.rng.randi_range(int(d.attack[0]), int(d.attack[1]))
	if mon.dmg_mult != 1.0 and now < mon.dmg_mult_until:
		raw = int(round(raw * mon.dmg_mult))          # a war cry (BossMechanics)
	var res := CombatFormula.vs_player(gs.rng, raw, d.attack_element, melee,
		gs.combat.shield_defense(t), gs.combat.effective_skill(t, "shielding"), gs.combat.total_armor(t), c)
	if res["shield_used"]:
		gs.skills.add_tries(t, "shielding", c.shielding_tries_per_block)
	gs.combat.damage_player(t, int(res["damage"]), mon, d.attack_element, melee)
	var pa: Dictionary = d.poison_attack
	if melee and not pa.is_empty() and int(res["damage"]) > 0 and gs.rng.randf() < float(pa.get("chance", 0.3)):
		gs.combat.poison_player(t, mon, int(pa.get("start", 5)), int(pa.get("total", 40)))

func _abilities(mon: ServerMonster, map: MapInstance) -> void:
	var now := gs.now_ms
	for i in mon.def.abilities.size():
		var a: Dictionary = mon.def.abilities[i]
		var atype := str(a.get("type", ""))
		if atype == "bolt" or atype == "heal":
			_special(mon, map, i, a, atype)
			continue
		if atype == "snare" or atype == "summon":
			_control(mon, map, i, a, atype)
			continue
		if atype != "aoe":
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
				_maybe_poison(mon, p, a, int(res["damage"]))

func _maybe_poison(mon: ServerMonster, p: ServerPlayer, a: Dictionary, dealt: int) -> void:
	var po: Array = a.get("poison", [])
	if po.size() >= 2 and dealt > 0 and p.is_alive():
		gs.combat.poison_player(p, mon, int(po[0]), int(po[1]))

## Swamp abilities (D-089):
## - snare {radius, amount, ms, interval_ms}: roots grip every player within `radius` (not in a
##   protection zone): slowed by `amount` for `ms` (the "slow" buff: a stronger one is kept,
##   a haste stays);
## - summon {monsters, max_alive, below, interval_ms}: once it is under `below` of its health,
##   calls its brood next to it (no experience, loot or bestiary from them; they leave with it).
func _control(mon: ServerMonster, map: MapInstance, i: int, a: Dictionary, atype: String) -> void:
	var now := gs.now_ms
	var ready := int(mon.ability_ready_at.get(i, -1))
	if ready < 0:
		mon.ability_ready_at[i] = now + int(a.get("interval_ms", 8000)) / 2
		return
	if now < ready:
		return
	if atype == "snare":
		var hit := false
		for p in map.players.values():
			if p.is_alive() and not map.is_pz(p.pos) and not p.gm_on("ghost") and GridUtil.dist(p.pos, mon.pos) <= int(a.get("radius", 2)):
				var amount := -float(a.get("amount", 0.3))
				var until := now + int(a.get("ms", 2500))
				var cur: Dictionary = p.buffs.get("slow", {})
				if cur.is_empty() or now >= int(cur.get("until", 0)) or float(cur.get("amount", 0.0)) > amount:
					p.buffs["slow"] = {"amount": amount, "until": until}
					p.dirty_self = true
				gs.fx(mon.map_id, "snare", mon.id, p.id, int(a.get("ms", 2500)))
				hit = true
		mon.ability_ready_at[i] = now + (int(a.get("interval_ms", 9000)) if hit else 1500)
		return
	# summon
	if float(mon.hp) / float(maxi(1, mon.max_hp)) > float(a.get("below", 0.8)) or mon.target_id == 0:
		return
	var brood: Array = mon.mech.get("brood", []).filter(func(cid): return gs.world.get_creature(int(cid)) != null)
	mon.ability_ready_at[i] = now + int(a.get("interval_ms", 20000))
	var room := int(a.get("max_alive", 3)) - brood.size()
	var kinds: Array = a.get("monsters", [])
	if room <= 0 or kinds.is_empty():
		return
	gs.fx(mon.map_id, "brood", mon.id, 0, 0, {"x": mon.pos.x, "y": mon.pos.y, "name": str(a.get("name", ""))})
	for k in mini(room, kinds.size()):
		var at := map.find_free_tile_near(mon.pos, 2, true, null, null)
		if at.x < 0:
			break
		var c := gs.spawns.spawn_free(str(kinds[k]), mon.map_id, at)
		if c == null:
			continue
		c.summoned_by = mon.id
		c.target_id = mon.target_id
		c.state = ServerMonster.State.CHASE
		brood.append(c.id)
	mon.mech["brood"] = brood

## A brood keeper died or left: its spawnlings go with it.
func release_brood(mon: ServerMonster) -> void:
	for cid in mon.mech.get("brood", []):
		var c = gs.world.get_creature(int(cid))
		if c is ServerMonster and c.is_alive():
			gs.fx(c.map_id, "boss_summon_gone", c.id, 0, 0, {"x": c.pos.x, "y": c.pos.y})
			gs.world.remove_creature(c)
			gs.targets.on_creature_gone(c, "gone")
	if mon.mech.has("brood"):
		mon.mech.erase("brood")

## Abilities beside the area hit (D-084):
## - bolt {range, damage, element, interval_ms}: a spell at a player in range and in sight,
##   preferring one that is NOT its current target (shamans pressing the back line);
## - heal {radius, amount, interval_ms}: heals the most hurt creature nearby (itself
##   included, bosses excluded), only once one has lost at least a quarter of its health.
func _special(mon: ServerMonster, map: MapInstance, i: int, a: Dictionary, atype: String) -> void:
	var now := gs.now_ms
	var ready := int(mon.ability_ready_at.get(i, -1))
	if ready < 0:
		mon.ability_ready_at[i] = now + int(a.get("interval_ms", 6000)) / 2
		return
	if now < ready:
		return
	if atype == "heal":
		var hurt: ServerMonster = null
		for c in map.creatures.values():
			if c is ServerMonster and c.is_alive() and not c.def.is_boss and GridUtil.dist(c.pos, mon.pos) <= int(a.get("radius", 3)) \
					and c.hp * 4 <= c.max_hp * 3 and (hurt == null or float(c.hp) / c.max_hp < float(hurt.hp) / hurt.max_hp):
				hurt = c
		if hurt == null:
			return
		mon.ability_ready_at[i] = now + int(a.get("interval_ms", 6000))
		var amount := gs.rng.randi_range(int(a["amount"][0]), int(a["amount"][1]))
		hurt.hp = mini(hurt.max_hp, hurt.hp + amount)
		gs.world.mark_dirty(hurt)
		gs.fx(mon.map_id, "heal", mon.id, hurt.id, amount)
		return
	var picks: Array = []
	for p in map.players.values():
		if p.is_alive() and not map.is_pz(p.pos) and not p.gm_on("ghost") and GridUtil.dist(p.pos, mon.pos) <= int(a.get("range", 5)) \
				and map.has_los(mon.pos, p.pos):
			picks.append(p)
	if picks.is_empty():
		return
	var others := picks.filter(func(x): return x.id != mon.target_id)
	var pool: Array = others if not others.is_empty() else picks
	var victim: ServerPlayer = pool[gs.rng.randi_range(0, pool.size() - 1)]
	mon.ability_ready_at[i] = now + int(a.get("interval_ms", 6000))
	var el := str(a.get("element", "fire"))
	gs.fx(mon.map_id, "shot", mon.id, victim.id, 0, {"el": el})
	var dmg := gs.rng.randi_range(int(a["damage"][0]), int(a["damage"][1]))
	var res := CombatFormula.vs_player(gs.rng, dmg, el, false, 0, 0, gs.combat.total_armor(victim), gs.data.combat)
	gs.combat.damage_player(victim, int(res["damage"]), mon, el, false)
	_maybe_poison(mon, victim, a, int(res["damage"]))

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
