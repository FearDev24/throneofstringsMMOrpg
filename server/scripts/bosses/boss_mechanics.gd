class_name BossMechanics
extends RefCounted
## Boss phases and telegraphed skills (D-087, docs/BOSSES.md "Mechanics"). Data: bosses.json
## `mechanics` of a boss. Everything is decided and resolved here, on the server:
## - a telegraphed skill picks its tiles (and its direction) when it starts, tells the clients
##   ("tg": tiles + time), waits `windup_ms` and then hits ONLY the players standing on those
##   same tiles at that moment ("tg_hit"). Nothing is hit early, nothing outside the marks;
## - one skill at a time, with a pause (`gap_ms`) between two, so marks never overlap and a
##   safe tile always exists;
## - phases change once per fight at their health share, with a banner and a sound; a phase
##   may call reinforcements (no XP, no loot, no bestiary) and speed the boss up a little;
## - the boss healing at home (nobody left to fight) starts a new fight: phases, cooldowns and
##   reinforcements are reset.
## Shapes: front3 (the three tiles in front, 8 directions), cross / diagonal (lines from the
## boss to `arm` tiles, stopped by walls), charge (a straight line to a target, up to `max_len`),
## splash (a diamond of `radius` round each of up to `targets` players: a "+" at radius 1, so a
## diagonal step always leaves it), ring (the tiles from
## `inner` to `outer` tiles round the boss: step in or step out). (D-089, the Mire Matriarch.)
## On a hit a skill may also poison (`poison`: [start, total], never stacked) and root (`slow`,
## `slow_ms`: a stronger slow already there is kept), and leave contaminated ground (`pools`):
## tiles of the marks that stay for `ms` and hurt + poison whoever stands on them at each
## `pool_tick_ms`. Pools are shown, expire, are capped (`max_pool_tiles`), never form in
## `pool_free` (the way in) or a safe zone, are never counted as the safe step of a later mark,
## and go away when the fight resets or the boss dies.

var gs: GameServer
var by_boss := {}                     # monster id -> mechanics config (bosses.json)
var _next_cast_id := 1

func _init(p_gs: GameServer) -> void:
	gs = p_gs
	for b in gs.data.bosses_cfg.get("bosses", []):
		if b.get("mechanics") is Dictionary:
			by_boss[str(b["id"])] = b["mechanics"]

func has(mon: ServerMonster) -> bool:
	return by_boss.has(mon.def.id)

func cfg_of(mon: ServerMonster) -> Dictionary:
	return by_boss.get(mon.def.id, {})

## A fresh fight: phase 1, first special after `first_special_ms`, no reinforcements.
func reset(mon: ServerMonster) -> void:
	if not has(mon):
		return
	_cancel(mon)
	_clear_pools(mon)
	despawn_summons(mon)
	var group := int(mon.mech.get("group", 1))
	var extra := int(mon.mech.get("extra_summons", 0))
	mon.mech = {"phase": 0, "cd": {}, "next_at": gs.now_ms + int(cfg_of(mon).get("first_special_ms", 4000)),
		"summons": [], "started": false, "group": group, "extra_summons": extra, "pools": {}}
	mon.attack_speed_mult = 1.0
	mon.enraged = false
	gs.world.mark_dirty(mon)

## The group that went in through the lever (1-5): more health per extra player and, every two
## extra players, one more reinforcement per call (bosses.json `group`). Never the players'
## level: a strong character still beats an old boss alone.
func scale_for_group(mon: ServerMonster, n: int) -> void:
	if not has(mon):
		return
	var g: Dictionary = cfg_of(mon).get("group", {})
	var extra := maxi(0, n - 1)
	mon.max_hp = int(round(mon.def.hp * (1.0 + float(g.get("hp_per_player", 0.0)) * extra)))
	mon.hp = mon.max_hp
	mon.mech["group"] = n
	mon.mech["extra_summons"] = extra / 2 * int(g.get("summons_per_two", 0))
	gs.world.mark_dirty(mon)

# ---- per think ------------------------------------------------------------------------
## Called by the monster AI before its normal turn. True = the boss is busy (winding up a
## skill): it neither walks nor swings this turn.
func think(mon: ServerMonster, map: MapInstance) -> bool:
	if not has(mon):
		return false
	if mon.mech.is_empty():
		reset(mon)
	var now := gs.now_ms
	if not mon.mech.get("cast", {}).is_empty():
		if now >= int(mon.mech["cast"]["at"]):
			_resolve(mon, map)
		return true
	var target := gs.world.get_player(mon.target_id)
	if target == null or not target.is_alive() or target.map_id != mon.map_id:
		return false
	mon.mech["started"] = true
	_check_phase(mon, map)
	if not mon.mech.get("cast", {}).is_empty():
		return true                                     # a phase opener (reinforcements) just started
	if now < int(mon.mech["next_at"]):
		return false
	var phase: Dictionary = _phases(mon)[int(mon.mech["phase"])]
	var pick := _choose(mon, map, target, phase.get("skills", []))
	if pick == "":
		return false
	_start(mon, map, pick, target)
	return not mon.mech.get("cast", {}).is_empty()

func _phases(mon: ServerMonster) -> Array:
	return cfg_of(mon).get("phases", [{"at": 1.0, "skills": []}])

func _skill(mon: ServerMonster, sid: String) -> Dictionary:
	return cfg_of(mon).get("skills", {}).get(sid, {})

## Phase changes, once each, in order, at their health share.
func _check_phase(mon: ServerMonster, map: MapInstance) -> void:
	var phases := _phases(mon)
	var share := float(mon.hp) / float(maxi(1, mon.max_hp))
	var cur := int(mon.mech["phase"])
	while cur + 1 < phases.size() and share <= float(phases[cur + 1]["at"]):
		cur += 1
		mon.mech["phase"] = cur
		var ph: Dictionary = phases[cur]
		var en: Dictionary = ph.get("enrage", {})
		if not en.is_empty():
			mon.attack_speed_mult = float(en.get("attack_interval_mult", 1.0))
			mon.enraged = true
			gs.world.mark_dirty(mon)
		gs.fx(mon.map_id, "boss_phase", mon.id, 0, cur + 1, {"name": str(ph.get("name", "")), "x": mon.pos.x, "y": mon.pos.y})
		for p in map.players.values():
			gs.notice(p, "%s enters a new phase: %s!" % [mon.def.name, str(ph.get("name", ""))], "info")
		gs.log.info("boss", "%s enters phase %d (%s)" % [mon.def.name, cur + 1, ph.get("name", "")])
		# a phase's own opening move (reinforcements) comes first, as soon as the boss is free
		for sid in ph.get("on_enter", []):
			mon.mech.get_or_add("pending", []).append(str(sid))
	var pending: Array = mon.mech.get("pending", [])
	if not pending.is_empty() and mon.mech.get("cast", {}).is_empty():
		_start(mon, map, str(pending.pop_front()), gs.world.get_player(mon.target_id))

func _cooldown_mult(mon: ServerMonster) -> float:
	var ph: Dictionary = _phases(mon)[int(mon.mech["phase"])]
	return float(ph.get("enrage", {}).get("cooldown_mult", 1.0))

func _ready_skill(mon: ServerMonster, sid: String) -> bool:
	return gs.now_ms >= int(mon.mech["cd"].get(sid, 0))

## The next skill: the first ready one whose condition holds, in a shuffled order weighted by
## each skill's `weight` (so the boss does not always open the same way).
func _choose(mon: ServerMonster, map: MapInstance, target: ServerPlayer, skills: Array) -> String:
	var pool: Array = []
	for s in skills:
		var sid := str(s)
		if not _ready_skill(mon, sid):
			continue
		var sk := _skill(mon, sid)
		var ok := true
		match str(sk.get("shape", sk.get("type", ""))):
			"front3":
				ok = GridUtil.dist(mon.pos, target.pos) <= 1
			"charge":
				ok = not _charge_target(mon, map, sk).is_empty()
			"shout":
				ok = not alive_summons(mon).is_empty()
			"summon":
				ok = alive_summons(mon).size() < int(sk.get("max_alive", 4)) + int(mon.mech.get("extra_summons", 0))
			"splash":
				ok = not _splash_targets(mon, map, sk).is_empty()
			"ring":
				ok = _players_within(mon, map, int(sk.get("outer", 3))) > 0
		if ok:
			for i in maxi(1, int(sk.get("weight", 1))):
				pool.append(sid)
	if pool.is_empty():
		return ""
	return str(pool[gs.rng.randi_range(0, pool.size() - 1)])

# ---- starting a skill: tiles and direction are fixed here ------------------------------------
func _start(mon: ServerMonster, map: MapInstance, sid: String, target: ServerPlayer) -> void:
	var sk := _skill(mon, sid)
	if sk.is_empty():
		return
	mon.mech["cd"][sid] = gs.now_ms + int(float(sk.get("cooldown_ms", 10000)) * _cooldown_mult(mon))
	var kind := str(sk.get("shape", sk.get("type", "")))
	var tiles: Array[Vector2i] = []
	var cast := {"skill": sid, "kind": kind, "id": _next_cast_id}
	_next_cast_id += 1
	match kind:
		"front3":
			var d := _dir_to(mon.pos, target.pos)
			cast["dir"] = [d.x, d.y]
			tiles = front3(map, mon.pos, d)
		"cross", "diagonal":
			var shape := kind
			if kind == "cross" and bool(sk.get("alternate", false)) and int(mon.mech["phase"]) >= int(sk.get("alternate_from_phase", 99)):
				shape = "diagonal" if int(mon.mech.get("rupture_n", 0)) % 2 == 1 else "cross"
				mon.mech["rupture_n"] = int(mon.mech.get("rupture_n", 0)) + 1
			cast["shape"] = shape
			tiles = lines(map, mon.pos, shape, int(sk.get("arm", 6)))
		"charge":
			var ct := _charge_target(mon, map, sk)
			if ct.is_empty():
				return
			var d2: Vector2i = ct["dir"]
			cast["dir"] = [d2.x, d2.y]
			cast["victim"] = int(ct["victim"])
			tiles = charge_path(map, mon.pos, d2, int(sk.get("max_len", 7)))
		"summon":
			var free := _free_tiles_near(map, mon.pos, int(sk.get("radius", 4)))
			var want: Array = sk.get("monsters", []).duplicate()
			for i in int(mon.mech.get("extra_summons", 0)):
				want.append(str(sk.get("extra", "orc_guard")))      # a bigger group, a bigger call
			var room := int(sk.get("max_alive", 4)) + int(mon.mech.get("extra_summons", 0)) - alive_summons(mon).size()
			for i in mini(mini(want.size(), room), free.size()):
				tiles.append(free[i])
			cast["monsters"] = want.slice(0, tiles.size())
		"splash":
			for v in _splash_targets(mon, map, sk):
				for t in diamond(map, v.pos, int(sk.get("radius", 1))):
					if not tiles.has(t) and not map.is_pz(t):
						tiles.append(t)
		"ring":
			for t in ring(map, mon.pos, int(sk.get("inner", 2)), int(sk.get("outer", 3))):
				if not map.is_pz(t):
					tiles.append(t)
		"shout":
			gs.fx(mon.map_id, "boss_shout", mon.id, 0, 0, {"x": mon.pos.x, "y": mon.pos.y, "r": int(sk.get("radius", 8)), "name": str(sk.get("name", ""))})
			_shout(mon, map, sk)
			mon.mech["next_at"] = gs.now_ms + int(cfg_of(mon).get("gap_ms", 2200))
			return
	if tiles.is_empty():
		return
	if kind != "summon" and not _escapable(map, tiles, mon.mech.get("pools", {})):
		mon.mech["cd"][sid] = gs.now_ms + 1000           # cornered (walls, reinforcements): try again shortly
		return
	cast["tiles"] = tiles
	cast["at"] = gs.now_ms + int(sk.get("windup_ms", 1300))
	mon.mech["cast"] = cast
	if kind != "summon":
		for t in tiles:
			map.danger[t] = cast["id"]
	mon.path.clear()
	if cast.has("dir"):
		var dv := Vector2i(int(cast["dir"][0]), int(cast["dir"][1]))
		if dv.x != 0:
			mon.facing_left = dv.x < 0
		gs.world.mark_dirty(mon)
	gs.fx(mon.map_id, "tg", mon.id, 0, 0, {"id": cast["id"], "kind": kind, "tiles": _flat(tiles), "ms": int(sk.get("windup_ms", 1300)),
		"name": str(sk.get("name", "")), "x": mon.pos.x, "y": mon.pos.y, "look": str(cfg_of(mon).get("look", ""))})

## Fairness: everyone standing in the marks has at least one free tile next to them outside
## the marks (not a wall, not a creature, not contaminated ground), so one step always saves them.
func _escapable(map: MapInstance, tiles: Array, avoid: Dictionary = {}) -> bool:
	for t in tiles:
		for p in _players_at(map, t):
			var out := false
			for d in range(1, 9):
				var to: Vector2i = p.pos + Fe4rConst.dir_vec(d)
				if not tiles.has(to) and not avoid.has(to) and map.is_walkable(to) and not map.is_blocked_for(p, to):
					out = true
					break
			if not out:
				return false
	return true

## Resolution: the same tiles, the players standing on them now.
func _resolve(mon: ServerMonster, map: MapInstance) -> void:
	var cast: Dictionary = mon.mech["cast"]
	mon.mech["cast"] = {}
	_clear_danger(map, cast)
	var sk := _skill(mon, str(cast["skill"]))
	var tiles: Array = cast["tiles"]
	mon.mech["next_at"] = gs.now_ms + int(cfg_of(mon).get("gap_ms", 2200))
	match str(cast["kind"]):
		"summon":
			_spawn_summons(mon, map, tiles, cast.get("monsters", []))
			gs.fx(mon.map_id, "tg_hit", mon.id, 0, 0, {"id": cast["id"], "kind": "summon", "tiles": _flat(tiles)})
			return
		"charge":
			var reached: Array[Vector2i] = []
			var stop := mon.pos
			var hit: Array = []
			for t in tiles:
				var who := _players_at(map, t)
				reached.append(t)
				if not who.is_empty():
					hit.append_array(who)
					break                                    # the boss stops in front of whom it rams
				if map.is_blocked_for(mon, t):
					reached.pop_back()
					break
				stop = t
			gs.fx(mon.map_id, "tg_hit", mon.id, 0, 0, {"id": cast["id"], "kind": "charge", "tiles": _flat(reached),
				"from": [mon.pos.x, mon.pos.y], "to": [stop.x, stop.y]})
			if stop != mon.pos:
				var steps := GridUtil.dist(mon.pos, stop)
				map.move_creature(mon, stop)
				mon.last_step_ms = 70 * steps
				mon.dash = true
				mon.next_move_at = gs.now_ms + 400
				gs.world.mark_dirty(mon)
			for p in hit:
				_damage(mon, p, sk)
				var slow := float(sk.get("slow", 0.0))
				if slow > 0.0 and p.is_alive():
					p.buffs["slow"] = {"amount": -slow, "until": gs.now_ms + int(sk.get("slow_ms", 2000))}   # a haste ("speed") stays
					p.dirty_self = true
			return
	gs.fx(mon.map_id, "tg_hit", mon.id, 0, 0, {"id": cast["id"], "kind": str(cast["kind"]), "tiles": _flat(tiles),
		"shape": str(cast.get("shape", ""))})
	for t in tiles:
		for p in _players_at(map, t):
			_damage(mon, p, sk)
			_after_hit(mon, p, sk)
	if sk.get("pools") is Dictionary:
		_leave_pools(mon, map, tiles, sk["pools"])

## A hit's lasting effects: poison (never stacked: CombatService) and roots (a slow; a stronger
## one already there is kept, a haste stays).
func _after_hit(mon: ServerMonster, p: ServerPlayer, sk: Dictionary) -> void:
	if not p.is_alive():
		return
	var po: Array = sk.get("poison", [])
	if po.size() == 2:
		gs.combat.poison_player(p, mon, int(po[0]), int(po[1]))
	var slow := float(sk.get("slow", 0.0))
	if slow > 0.0 and not p.gm_on("god"):
		var cur: Dictionary = p.buffs.get("slow", {})
		if cur.is_empty() or gs.now_ms >= int(cur.get("until", 0)) or float(cur.get("amount", 0.0)) > -slow:
			p.buffs["slow"] = {"amount": -slow, "until": gs.now_ms + int(sk.get("slow_ms", 2000))}
			p.dirty_self = true
		gs.fx(mon.map_id, "snare", mon.id, p.id, int(sk.get("slow_ms", 2000)))

# ---- contaminated ground (D-089) --------------------------------------------------------------
## Part of a resolved mark stays poisoned: `share` of its tiles (at least one), never in
## `pool_free` or a safe zone, never more than `max_pool_tiles` alive at once (the oldest make
## room). A tile already poisoned is refreshed, not doubled.
func _leave_pools(mon: ServerMonster, map: MapInstance, tiles: Array, pc: Dictionary) -> void:
	var cfg := cfg_of(mon)
	var free: Array = cfg.get("pool_free", [])
	var cand: Array = []
	for t in tiles:
		if map.is_pz(t) or not map.is_walkable(t):
			continue
		if free.size() == 4 and t.x >= int(free[0]) and t.y >= int(free[1]) and t.x <= int(free[2]) and t.y <= int(free[3]):
			continue
		cand.append(t)
	if cand.is_empty():
		return
	cand.shuffle()
	var n := clampi(int(ceil(cand.size() * float(pc.get("share", 0.5)))), 1, cand.size())
	var pools: Dictionary = mon.mech.get_or_add("pools", {})
	var until := gs.now_ms + int(pc.get("ms", 12000))
	var made: Array = []
	for t in cand.slice(0, n):
		pools[t] = until
		made.append(t)
	var cap := int(cfg.get("max_pool_tiles", 36))
	if pools.size() > cap:
		var order := pools.keys()
		order.sort_custom(func(a, b): return int(pools[a]) < int(pools[b]))
		var gone: Array = []
		for t in order.slice(0, pools.size() - cap):
			pools.erase(t)
			gone.append(t)
		gs.fx(mon.map_id, "pool_end", mon.id, 0, 0, {"tiles": _flat(gone)})
	if not mon.mech.has("pool_next"):
		mon.mech["pool_next"] = gs.now_ms + int(cfg.get("pool_tick_ms", 1500))
	gs.fx(mon.map_id, "pool", mon.id, 0, 0, {"tiles": _flat(made), "ms": int(pc.get("ms", 12000)), "name": str(pc.get("name", "")),
		"look": str(cfg.get("look", ""))})

## Called on every monster turn of a boss with mechanics (also between its skills): the pools
## hurt whoever stands on them, at a steady beat, and dry up when their time is over.
func tick_hazards(mon: ServerMonster, map: MapInstance) -> void:
	var pools: Dictionary = mon.mech.get("pools", {})
	if pools.is_empty():
		return
	var now := gs.now_ms
	var gone: Array = []
	for t in pools.keys():
		if now >= int(pools[t]):
			pools.erase(t)
			gone.append(t)
	if not gone.is_empty():
		gs.fx(mon.map_id, "pool_end", mon.id, 0, 0, {"tiles": _flat(gone)})
	if pools.is_empty():
		mon.mech.erase("pool_next")
		return
	if now < int(mon.mech.get("pool_next", 0)):
		return
	var cfg := cfg_of(mon)
	mon.mech["pool_next"] = now + int(cfg.get("pool_tick_ms", 1500))
	var hz: Dictionary = cfg.get("pool_hit", {})
	for p in map.players.values():
		if pools.has(p.pos) and p.is_alive() and not map.is_pz(p.pos) and not p.gm_on("ghost"):
			if hz.get("damage") is Array:
				_damage(mon, p, {"damage": hz["damage"], "element": str(hz.get("element", "earth"))})
			_after_hit(mon, p, {"poison": hz.get("poison", [])})

func pool_tiles(mon: ServerMonster) -> Dictionary:
	return mon.mech.get("pools", {})

func _clear_pools(mon: ServerMonster) -> void:
	var pools: Dictionary = mon.mech.get("pools", {})
	if not pools.is_empty():
		gs.fx(mon.map_id, "pool_end", mon.id, 0, 0, {"tiles": _flat(pools.keys())})
		pools.clear()
	mon.mech.erase("pool_next")

func _damage(mon: ServerMonster, p: ServerPlayer, sk: Dictionary) -> void:
	if not p.is_alive() or not mon.is_alive():
		return
	var el := str(sk.get("element", "physical"))
	var dmg := gs.rng.randi_range(int(sk["damage"][0]), int(sk["damage"][1]))
	var res := CombatFormula.vs_player(gs.rng, dmg, el, false, 0, 0, gs.combat.total_armor(p), gs.data.combat)
	mon.mech["skill_damage"] = int(mon.mech.get("skill_damage", 0)) + int(res["damage"])     # fight statistics (logs, tests)
	gs.combat.damage_player(p, int(res["damage"]), mon, el, false)

func _players_at(map: MapInstance, t: Vector2i) -> Array:
	var out: Array = []
	for c in map.creatures_at(t):
		if c is ServerPlayer and c.is_alive() and not map.is_pz(t) and not c.gm_on("ghost"):
			out.append(c)
	return out

## Interrupted (the boss died, the room was cleared): the marks go away, nothing is hit.
func _cancel(mon: ServerMonster) -> void:
	var cast: Dictionary = mon.mech.get("cast", {})
	if not cast.is_empty():
		gs.fx(mon.map_id, "tg_end", mon.id, 0, 0, {"id": cast["id"], "x": mon.pos.x, "y": mon.pos.y})
		mon.mech["cast"] = {}
		var map := gs.world.get_map(mon.map_id)
		if map:
			_clear_danger(map, cast)

func _clear_danger(map: MapInstance, cast: Dictionary) -> void:
	for t in cast.get("tiles", []):
		if map.danger.get(t) == cast["id"]:
			map.danger.erase(t)

func on_death(mon: ServerMonster) -> void:
	if not has(mon) or mon.mech.is_empty():
		return
	_cancel(mon)
	_clear_pools(mon)
	despawn_summons(mon)

# ---- shapes (pure: tested on their own) -------------------------------------------------------
static func dir8(v: Vector2i) -> Vector2i:
	return Vector2i(signi(v.x), signi(v.y))

func _dir_to(a: Vector2i, b: Vector2i) -> Vector2i:
	var d := dir8(b - a)
	return d if d != Vector2i.ZERO else Vector2i(0, 1)

## The walkable tiles within `r` (8-way distance) of `c`, `c` included.
static func disk(map: MapInstance, c: Vector2i, r: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for yy in range(c.y - r, c.y + r + 1):
		for xx in range(c.x - r, c.x + r + 1):
			var t := Vector2i(xx, yy)
			if map.in_bounds(t) and map.walk[t.y * map.w + t.x] == 1:
				out.append(t)
	return out

## The walkable tiles within `r` steps of `c` without diagonals (a diamond; a "+" at r = 1).
static func diamond(map: MapInstance, c: Vector2i, r: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for t in disk(map, c, r):
		if absi(t.x - c.x) + absi(t.y - c.y) <= r:
			out.append(t)
	return out

## The walkable tiles from `inner` to `outer` tiles round `c` (8-way distance).
static func ring(map: MapInstance, c: Vector2i, inner: int, outer: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for t in disk(map, c, outer):
		if GridUtil.dist(t, c) >= inner:
			out.append(t)
	return out

## The players a splash aims at: up to `targets`, within `range`, the farthest first (the back line
## is not safe), outside safe zones.
func _splash_targets(mon: ServerMonster, map: MapInstance, sk: Dictionary) -> Array:
	var cand: Array = []
	for p in map.players.values():
		if p.is_alive() and not map.is_pz(p.pos) and not p.gm_on("ghost") and GridUtil.dist(p.pos, mon.pos) <= int(sk.get("range", 8)):
			cand.append(p)
	cand.sort_custom(func(a, b): return GridUtil.dist(a.pos, mon.pos) > GridUtil.dist(b.pos, mon.pos))
	return cand.slice(0, int(sk.get("targets", 2)))

func _players_within(mon: ServerMonster, map: MapInstance, r: int) -> int:
	var n := 0
	for p in map.players.values():
		if p.is_alive() and not map.is_pz(p.pos) and not p.gm_on("ghost") and GridUtil.dist(p.pos, mon.pos) <= r:
			n += 1
	return n

## The three tiles in front of `pos` facing `d` (8 directions): straight on, the front tile and
## its two side neighbours; diagonal, the corner and the two tiles beside it. Walls are skipped.
static func front3(map: MapInstance, pos: Vector2i, d: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var cand: Array[Vector2i] = []
	if d.x != 0 and d.y != 0:
		cand = [pos + d, pos + Vector2i(d.x, 0), pos + Vector2i(0, d.y)]
	elif d.x != 0:
		cand = [pos + d, pos + d + Vector2i(0, -1), pos + d + Vector2i(0, 1)]
	else:
		cand = [pos + d, pos + d + Vector2i(-1, 0), pos + d + Vector2i(1, 0)]
	for t in cand:
		if map.in_bounds(t) and map.walk[t.y * map.w + t.x] == 1:
			out.append(t)
	return out

## Lines from `pos`: the 4 straight ones (cross) or the 4 diagonals, each up to `arm` tiles and
## stopped by the first wall (a crack does not pass through stone). The boss's own tile is safe.
static func lines(map: MapInstance, pos: Vector2i, shape: String, arm: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var dirs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)] if shape == "cross" \
		else [Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]
	for d in dirs:
		for k in range(1, arm + 1):
			var t: Vector2i = pos + d * k
			if not map.in_bounds(t) or map.walk[t.y * map.w + t.x] == 0:
				break
			out.append(t)
	return out

## The charge's line: from `pos` along `d`, up to `max_len` tiles, ending before a wall, an
## object, a protection zone or a tile monsters may not enter.
static func charge_path(map: MapInstance, pos: Vector2i, d: Vector2i, max_len: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for k in range(1, max_len + 1):
		var t: Vector2i = pos + d * k
		if not map.is_walkable(t) or map.monster_barred(t):
			break
		if d.x != 0 and d.y != 0 and (not map.is_walkable(pos + d * (k - 1) + Vector2i(d.x, 0)) and not map.is_walkable(pos + d * (k - 1) + Vector2i(0, d.y))):
			break                                     # no squeezing between two wall corners
		out.append(t)
	return out

## Who to charge: a player 3+ tiles away (the back line first: the farthest one), whose
## direction gives a path of at least 2 tiles. {} when nobody fits.
func _charge_target(mon: ServerMonster, map: MapInstance, sk: Dictionary) -> Dictionary:
	var best := {}
	var best_d := -1
	for p in map.players.values():
		if not p.is_alive() or map.is_pz(p.pos) or p.gm_on("ghost"):
			continue
		var dist := GridUtil.dist(mon.pos, p.pos)
		if dist < int(sk.get("min_dist", 3)) or dist > int(sk.get("max_len", 7)):
			continue
		var d := dir8(p.pos - mon.pos)
		var path := charge_path(map, mon.pos, d, int(sk.get("max_len", 7)))
		if path.size() < 2 or not path.has(p.pos):
			continue                                    # only someone the band really reaches (D-088)
		if dist > best_d:
			best_d = dist
			best = {"victim": p.id, "dir": d}
	return best

func _free_tiles_near(map: MapInstance, pos: Vector2i, radius: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for yy in range(pos.y - radius, pos.y + radius + 1):
		for xx in range(pos.x - radius, pos.x + radius + 1):
			var t := Vector2i(xx, yy)
			if GridUtil.dist(t, pos) < 2 or not map.is_walkable(t) or map.monster_barred(t) or not map.creatures_at(t).is_empty():
				continue
			out.append(t)
	# spread out: farthest from each other first (a ring round the boss, not a clump)
	out.shuffle()
	var picked: Array[Vector2i] = []
	for t in out:
		if picked.all(func(q): return GridUtil.dist(q, t) >= 2):
			picked.append(t)
	return picked

static func _flat(tiles: Array) -> Array:
	var out: Array = []
	for t in tiles:
		out.append(t.x)
		out.append(t.y)
	return out

# ---- reinforcements and the war cry --------------------------------------------------------------
func alive_summons(mon: ServerMonster) -> Array:
	var out: Array = []
	for sid in mon.mech.get("summons", []):
		var c = gs.world.get_creature(int(sid))
		if c is ServerMonster and c.is_alive():
			out.append(c)
	mon.mech["summons"] = out.map(func(x): return x.id)
	return out

func _spawn_summons(mon: ServerMonster, map: MapInstance, tiles: Array, kinds: Array) -> void:
	for i in tiles.size():
		var mid := str(kinds[i])
		var mdef: Defs.MonsterDefinition = gs.data.monsters.get(mid)
		if mdef == null:
			continue
		var t: Vector2i = tiles[i]
		if map.is_blocked_for(mon, t):
			t = map.find_free_tile_near(t, 2, true, gs.rng)
			if t.x < 0:
				continue
		var s := ServerMonster.new(mdef)
		s.spawn_pos = t
		s.summoned_by = mon.id
		s.leash_override = 0
		s.home_radius = 2
		s.aggro_override = maxi(map.w, map.h)
		gs.world.add_monster(s, mon.map_id, t)
		mon.mech["summons"].append(s.id)

## Reinforcements leave with their chief (death, reset, a new group): no corpse, no loot.
func despawn_summons(mon: ServerMonster) -> void:
	for sid in mon.mech.get("summons", []):
		var c = gs.world.get_creature(int(sid))
		if c is ServerMonster and c.is_alive():
			gs.fx(c.map_id, "boss_summon_gone", c.id, 0, 0, {"x": c.pos.x, "y": c.pos.y})
			gs.world.remove_creature(c)
			gs.targets.on_creature_gone(c, "gone")
	if not mon.mech.is_empty():
		mon.mech["summons"] = []

## War cry: the reinforcements near the boss hit harder for a while (set, never stacked), and
## the boss itself a little.
func _shout(mon: ServerMonster, map: MapInstance, sk: Dictionary) -> void:
	var until := gs.now_ms + int(sk.get("duration_ms", 10000))
	for s in alive_summons(mon):
		if GridUtil.dist(s.pos, mon.pos) <= int(sk.get("radius", 8)):
			s.dmg_mult = float(sk.get("damage_mult", 1.25))
			s.dmg_mult_until = until
	mon.dmg_mult = float(sk.get("self_damage_mult", 1.0))
	mon.dmg_mult_until = until
