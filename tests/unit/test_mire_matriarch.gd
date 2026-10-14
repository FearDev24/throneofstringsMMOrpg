extends TestCase
## The Mire Matriarch (Update 3.0, D-089, BossMechanics): Toxic Belch (splash marks round the
## farthest players, poison, contaminated ground), Strangling Roots (a ring: step in or out),
## the pools (shown, hurt on a beat, expire, capped, never at the way in, never the "safe" step),
## three phases with her brood, group scaling only, and whole fights.

var tw: TestWorld
const ROOM := "matriarch_lair"

func before_each() -> void:
	tw = TestWorld.make()
	tw.clear_monsters(ROOM)

func _boss(pos := Vector2i(15, 12)) -> ServerMonster:
	var b := tw.gs.spawns.spawn_free("mire_matriarch", ROOM, pos)
	b.leash_override = 0
	b.home_radius = 2
	b.aggro_override = 30
	tw.gs.boss_mech.reset(b)
	return b

func _player(name: String, pos: Vector2i, voc := "warrior", level := 50) -> ServerPlayer:
	var p := tw.spawn_player(name, voc, ROOM, pos, level)
	p.hp = p.max_hp
	return p

func _map() -> MapInstance:
	return tw.gs.world.get_map(ROOM)

func _fx(p: ServerPlayer, kind: String) -> Array:
	return tw.msgs(p, Proto.S_FX).filter(func(m): return str(m["type"]) == kind)

func _tiles(flat: Array) -> Array:
	var out: Array = []
	for i in range(0, flat.size() - 1, 2):
		out.append(Vector2i(int(flat[i]), int(flat[i + 1])))
	return out

func _cast(b: ServerMonster, sid: String, p: ServerPlayer) -> Dictionary:
	b.target_id = p.id
	b.state = ServerMonster.State.CHASE
	tw.gs.boss_mech._start(b, _map(), sid, p)
	return b.mech.get("cast", {})

func _quiet(b: ServerMonster) -> void:
	b.next_attack_at = tw.now() + 999999
	b.mech["next_at"] = tw.now() + 999999

# ---- data -------------------------------------------------------------------------------------
func test_three_phases_and_no_untelegraphed_damage() -> void:
	var cfg: Dictionary = tw.gs.bosses.by_id["mire_matriarch"]["mechanics"]
	assert_eq((cfg["phases"] as Array).size(), 3)
	var m: Defs.MonsterDefinition = tw.gs.data.monsters["mire_matriarch"]
	assert_true(m.abilities.is_empty(), "every special of hers is marked first (no plain area blasts)")
	for sid in cfg["skills"]:
		var sk: Dictionary = cfg["skills"][sid]
		if str(sk.get("type", "")) != "summon":
			assert_gt(int(sk.get("windup_ms", 0)), 999, "%s gives at least a second to step out" % sid)

# ---- Toxic Belch ------------------------------------------------------------------------------
func test_belch_marks_round_the_farthest_players_and_poisons_who_stays() -> void:
	var b := _boss()
	_quiet(b)
	var near := _player("Near", Vector2i(14, 12))
	var far := _player("Far", Vector2i(22, 12))
	var mid := _player("Mid", Vector2i(18, 9))
	var cast := _cast(b, "belch", near)
	var tiles: Array = cast["tiles"]
	assert_true(tiles.has(far.pos) and tiles.has(mid.pos), "the two farthest are aimed at")
	assert_false(tiles.has(near.pos), "the one in melee is not")
	assert_false(_fx(near, "tg").is_empty(), "everyone sees the marks")
	for d in range(1, 9):
		var to: Vector2i = mid.pos + Fe4rConst.dir_vec(d)
		if not tiles.has(to) and _map().is_walkable(to) and not _map().is_blocked_for(mid, to):
			_map().move_creature(mid, to)
			break
	var hp_far := far.hp
	var hp_mid := mid.hp
	tw.advance(1700)
	assert_lt(far.hp, hp_far, "who stayed is hit")
	assert_false(far.poison.is_empty(), "and poisoned")
	assert_true(tiles.has(mid.pos) == false and mid.hp >= hp_mid - 1 and mid.poison.is_empty(), "who stepped out is not")

func test_the_belch_leaves_poisoned_ground_that_hurts_on_a_beat_and_dries_up() -> void:
	var b := _boss()
	_quiet(b)
	var p := _player("Stayer", Vector2i(22, 12))
	_cast(b, "belch", p)
	tw.advance(1700)
	_quiet(b)                                         # no new belch while the old ground dries
	var pools: Dictionary = tw.gs.boss_mech.pool_tiles(b)
	assert_false(pools.is_empty(), "contaminated ground is left behind")
	assert_false(_fx(p, "pool").is_empty(), "and shown")
	var cast_tiles := _tiles(_fx(p, "tg_hit")[-1]["tiles"])
	for t in pools:
		assert_true(cast_tiles.has(t), "only where the marks were: %s" % t)
	var spot: Vector2i = pools.keys()[0]
	_map().move_creature(p, spot)
	p.hp = p.max_hp
	p.poison = {}
	tw.advance(1600)
	assert_lt(p.hp, p.max_hp, "standing in it hurts")
	assert_false(p.poison.is_empty(), "and poisons")
	tw.advance(15000, 200)
	assert_true(tw.gs.boss_mech.pool_tiles(b).is_empty(), "it dries up")
	assert_false(_fx(p, "pool_end").is_empty(), "the clients are told")

func test_pools_never_form_at_the_way_in_and_are_capped() -> void:
	var b := _boss()
	_quiet(b)
	var cfg: Dictionary = tw.gs.bosses.by_id["mire_matriarch"]["mechanics"]
	var fr: Array = cfg["pool_free"]
	var p := _player("Doorway", Vector2i(5, 10))
	var q := _player("Wanderer", Vector2i(24, 18))
	for i in 12:
		_map().move_creature(p, Vector2i(5, 10))
		_cast(b, "belch", p)
		tw.advance(1700)
		_map().move_creature(q, Vector2i(4 + (i * 7) % 22, 3 + (i * 5) % 17))
		_cast(b, "belch", q)
		tw.advance(1700)
		for t in tw.gs.boss_mech.pool_tiles(b):
			assert_false(t.x >= int(fr[0]) and t.y >= int(fr[1]) and t.x <= int(fr[2]) and t.y <= int(fr[3]), "no pool at the way in: %s" % t)
		assert_true(tw.gs.boss_mech.pool_tiles(b).size() <= int(cfg["max_pool_tiles"]), "capped")

func test_a_poisoned_tile_is_never_the_safe_step() -> void:
	var b := _boss()
	_quiet(b)
	var p := _player("Cornered", Vector2i(15, 14))
	var pools: Dictionary = b.mech["pools"]
	# poison every tile round the player except the marked ones: no honest way out
	for d in range(1, 9):
		pools[p.pos + Fe4rConst.dir_vec(d)] = tw.now() + 60000
	var cast := _cast(b, "roots", p)
	assert_true(cast.is_empty(), "a mark that leaves only poison to step on is not cast")

func test_reset_and_death_clear_the_ground() -> void:
	var b := _boss()
	_quiet(b)
	var p := _player("Witness", Vector2i(22, 12))
	_cast(b, "belch", p)
	tw.advance(1700)
	assert_false(tw.gs.boss_mech.pool_tiles(b).is_empty())
	tw.gs.boss_mech.reset(b)
	assert_true(tw.gs.boss_mech.pool_tiles(b).is_empty(), "a fresh fight starts on clean mud")
	_quiet(b)
	_cast(b, "belch", p)
	tw.advance(1700)
	tw.gs.combat.damage_monster(p, b, b.hp + 10)
	assert_true(b.mech.get("pools", {}).is_empty(), "her death dries every pool")

# ---- Strangling Roots ------------------------------------------------------------------------
func test_roots_mark_a_ring_and_slow_who_stays_keeping_a_stronger_slow() -> void:
	var b := _boss()
	_quiet(b)
	var a := _player("InRing", Vector2i(17, 12))
	var c := _player("Hugger", Vector2i(16, 12))
	var cast := _cast(b, "roots", a)
	for t in cast["tiles"]:
		var d := GridUtil.dist(t, b.pos)
		assert_true(d >= 2 and d <= 3, "only the ring: %s" % t)
	assert_false((cast["tiles"] as Array).has(c.pos), "next to her is safe")
	a.buffs["slow"] = {"amount": -0.8, "until": tw.now() + 5000}     # already rooted harder
	tw.advance(1600)
	assert_false(a.buffs.get("slow", {}).is_empty())
	assert_eq(float(a.buffs["slow"]["amount"]), -0.8, "the stronger slow is kept")
	assert_true(c.buffs.get("slow", {}).is_empty(), "the one who stepped in is free")
	a.buffs.erase("slow")
	tw.gs.boss_mech._cancel(b)
	b.mech["cd"] = {}
	_cast(b, "roots", a)
	tw.advance(1600)
	assert_eq(float(a.buffs["slow"]["amount"]), -0.45, "rooted")

# ---- phases, brood, group ----------------------------------------------------------------------
func test_phases_bring_the_brood_and_her_rage() -> void:
	var b := _boss()
	var p := _player("Hunter", Vector2i(14, 12), "warrior", 80)
	p.is_admin = true
	p.gm = {"god": true}
	tw.send(p, {"t": Proto.C_TARGET, "id": b.id})
	b.hp = int(b.max_hp * 0.6)
	tw.advance(4000, 200)
	assert_eq(int(b.mech["phase"]), 1, "Rising Rot")
	assert_false(tw.gs.boss_mech.alive_summons(b).is_empty(), "the brood rises")
	b.hp = int(b.max_hp * 0.25)
	tw.advance(4000, 200)
	assert_eq(int(b.mech["phase"]), 2, "Drowning Heart")
	assert_true(b.enraged)
	var xp0 := p.xp
	for s in tw.gs.boss_mech.alive_summons(b):
		tw.gs.combat.damage_monster(p, s, s.hp + 100)
	assert_eq(p.xp, xp0, "her brood gives no experience")

func test_group_scaling_is_health_and_brood_only() -> void:
	var b := _boss()
	tw.gs.boss_mech.scale_for_group(b, 5)
	assert_eq(b.max_hp, int(round(7200 * (1.0 + 0.6 * 4))), "more health per player")
	assert_eq(int(b.mech["extra_summons"]), 2, "one more of the brood every two players")
	var dmg: Array = tw.gs.bosses.by_id["mire_matriarch"]["mechanics"]["skills"]["tongue"]["damage"]
	assert_eq(int(dmg[1]), 150, "the blows do not grow with the group or anyone's level")

# ---- whole fights ------------------------------------------------------------------------------
func _geared(p: ServerPlayer, weapon: String, skill: String, lvl: int) -> ServerPlayer:
	p.equipment["weapon"] = {"id": weapon, "count": 1}
	p.equipment["body"] = {"id": "chain_armor", "count": 1}
	p.equipment["legs"] = {"id": "iron_legs", "count": 1}
	p.equipment["head"] = {"id": "iron_helmet", "count": 1}
	if skill != "":
		p.skills[skill] = {"level": lvl, "tries": 0.0}
	p.skills["shielding"] = {"level": lvl, "tries": 0.0}
	tw.gs.experience.recalc_vitals(p)
	p.hp = p.max_hp
	return p

func _fight(players: Array, dodge: bool, max_s := 420) -> Dictionary:
	var b := _boss()
	tw.gs.boss_mech.scale_for_group(b, players.size())
	for p in players:
		tw.gs.inventory.add_item(p, "strong_health_potion", 60)
		tw.gs.inventory.add_item(p, "strong_mana_potion", 60)
		tw.send(p, {"t": Proto.C_TARGET, "id": b.id})
	var deaths := 0
	var t := 0
	var taken := 0
	var last_hp := {}
	for p in players:
		last_hp[p.id] = p.hp
	while t < max_s * 1000 and b.is_alive():
		tw.advance(200)
		t += 200
		var cast: Dictionary = b.mech.get("cast", {})
		var pools: Dictionary = b.mech.get("pools", {})
		for p in players:
			taken += maxi(0, int(last_hp[p.id]) - p.hp)
			if p.map_id != ROOM:
				deaths += 1
				tw.gs.world.change_map(p, ROOM, Vector2i(5, 10))
				p.hp = p.max_hp
				tw.send(p, {"t": Proto.C_TARGET, "id": b.id})
				continue
			var bad := func(to: Vector2i) -> bool: return pools.has(to) or (not cast.is_empty() and (cast["tiles"] as Array).has(to))
			if dodge and bad.call(p.pos) and tw.now() >= p.next_move_at:
				for d in range(1, 9):
					var to: Vector2i = p.pos + Fe4rConst.dir_vec(d)
					if not bad.call(to) and _map().is_walkable(to) and not _map().is_blocked_for(p, to):
						tw.gs.world.try_step(p, d)
						break
			if p.hp < p.max_hp / 2:
				tw.send(p, {"t": Proto.C_USE_ITEM, "item": "strong_health_potion"})
				last_hp[p.id] = p.hp
				continue
			last_hp[p.id] = p.hp
			if p.vocation_id == "cleric":
				var low: ServerPlayer = players.reduce(func(a, q): return q if q.map_id == ROOM and float(q.hp) / q.max_hp < float(a.hp) / a.max_hp else a)
				if p.mana < 60:
					tw.send(p, {"t": Proto.C_USE_ITEM, "item": "strong_mana_potion"})
				elif low.hp < low.max_hp * 0.8 and low != p:
					tw.send(p, {"t": Proto.C_CAST, "spell": "mend_ally", "target": low.id})
				else:
					tw.send(p, {"t": Proto.C_CAST, "spell": "frost_lance", "target": b.id})
			elif p.vocation_id == "mage" and p.mana > 40:
				tw.send(p, {"t": Proto.C_CAST, "spell": "ember_lance", "target": b.id})
			elif p.vocation_id == "mage":
				tw.send(p, {"t": Proto.C_USE_ITEM, "item": "strong_mana_potion"})
	var pots := 0
	for p in players:
		pots += 60 - tw.gs.inventory.count_item(p, "strong_health_potion")
	return {"won": not b.is_alive(), "seconds": t / 1000.0, "deaths": deaths, "phase": int(b.mech.get("phase", 0)),
		"skill_damage": int(b.mech.get("skill_damage", 0)), "damage_taken": taken, "potions": pots}

func test_a_group_of_four_that_reads_the_ground_wins() -> void:
	var w := _geared(_player("Tank", Vector2i(12, 12), "warrior", 48), "battle_axe", "axe", 75)
	w.equipment["shield"] = {"id": "iron_shield", "count": 1}
	var w2 := _geared(_player("Blade", Vector2i(12, 13), "warrior", 48), "battle_axe", "axe", 75)
	var m := _player("Caster", Vector2i(8, 10), "mage", 48)
	m.skills["magic"] = {"level": 45, "tries": 0.0}
	var c := _player("Healer", Vector2i(7, 12), "cleric", 48)
	c.skills["magic"] = {"level": 45, "tries": 0.0}
	var r := _fight([w, w2, m, c], true)
	print("    four L48 reading the ground: ", r)
	assert_true(r["won"], "a level 48 group of four wins")
	assert_eq(int(r["phase"]), 2, "and saw all three phases")
	assert_lt(float(r["seconds"]), 400.0, "inside the room's time")

func test_standing_in_the_marks_costs_far_more() -> void:
	var w := _geared(_player("Careful", Vector2i(12, 12), "warrior", 60), "battle_axe", "axe", 85)
	w.equipment["shield"] = {"id": "iron_shield", "count": 1}
	var good := _fight([w], true, 240)
	print("    solo L60 reading the ground: ", good)
	tw = TestWorld.make()
	tw.clear_monsters(ROOM)
	var w2 := _geared(_player("Careless", Vector2i(12, 12), "warrior", 60), "battle_axe", "axe", 85)
	w2.equipment["shield"] = {"id": "iron_shield", "count": 1}
	var bad := _fight([w2], false, 240)
	print("    solo L60 standing still: ", bad)
	var per_s_good := float(good["skill_damage"]) / maxf(1.0, float(good["seconds"]))
	var per_s_bad := float(bad["skill_damage"]) / maxf(1.0, float(bad["seconds"]))
	assert_gt(per_s_bad, per_s_good * 2.5, "ignoring the marks and the pools: far more special damage per second")
