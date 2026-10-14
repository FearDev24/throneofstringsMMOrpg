extends TestCase
## Orc Chief mechanics (Update 2.1, D-087, BossMechanics): three phases, telegraphed skills
## that hit exactly the marked tiles after their wind-up, the charge, reinforcements without
## rewards, the war cry, taunts, deaths and resets, and whole fights (solo and in a group).

var tw: TestWorld
const ROOM := "orc_lair"

func before_each() -> void:
	tw = TestWorld.make()
	tw.clear_monsters(ROOM)

func _boss(pos := Vector2i(14, 10)) -> ServerMonster:
	var b := tw.gs.spawns.spawn_free("orc_chief", ROOM, pos)
	b.leash_override = 0
	b.home_radius = 2
	b.aggro_override = 30
	tw.gs.boss_mech.reset(b)
	return b

func _player(name: String, pos: Vector2i, voc := "warrior", level := 30) -> ServerPlayer:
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

## Starts a skill right now (the boss targets `p`), bypassing the random choice.
func _cast(b: ServerMonster, sid: String, p: ServerPlayer) -> Dictionary:
	b.target_id = p.id
	b.state = ServerMonster.State.CHASE
	tw.gs.boss_mech._start(b, _map(), sid, p)
	return b.mech.get("cast", {})

func _no_basic_hits(b: ServerMonster) -> void:
	b.next_attack_at = tw.now() + 999999          # only the skill under test hurts

# ---- shapes -----------------------------------------------------------------------------------
func test_front3_covers_the_three_tiles_in_front_in_all_eight_directions() -> void:
	var c := Vector2i(14, 10)
	var want := {
		Vector2i(1, 0): [Vector2i(15, 10), Vector2i(15, 9), Vector2i(15, 11)],
		Vector2i(-1, 0): [Vector2i(13, 10), Vector2i(13, 9), Vector2i(13, 11)],
		Vector2i(0, 1): [Vector2i(14, 11), Vector2i(13, 11), Vector2i(15, 11)],
		Vector2i(0, -1): [Vector2i(14, 9), Vector2i(13, 9), Vector2i(15, 9)],
		Vector2i(1, 1): [Vector2i(15, 11), Vector2i(15, 10), Vector2i(14, 11)],
		Vector2i(-1, 1): [Vector2i(13, 11), Vector2i(13, 10), Vector2i(14, 11)],
		Vector2i(1, -1): [Vector2i(15, 9), Vector2i(15, 10), Vector2i(14, 9)],
		Vector2i(-1, -1): [Vector2i(13, 9), Vector2i(13, 10), Vector2i(14, 9)]}
	for d in want:
		var got := BossMechanics.front3(_map(), c, d)
		assert_eq(got.size(), 3, "3 tiles facing %s" % d)
		for t in want[d]:
			assert_true(got.has(t), "%s: %s in front" % [d, t])
		for t in got:
			assert_eq(GridUtil.dist(t, c), 1, "every tile touches the boss")
	# against the wall the wall tiles are not marked
	assert_eq(BossMechanics.front3(_map(), Vector2i(2, 10), Vector2i(-1, 0)).size(), 0, "nothing to hit inside the wall")

func test_rupture_lines_stop_at_walls_and_leave_safe_tiles() -> void:
	var c := Vector2i(14, 10)
	var cross := BossMechanics.lines(_map(), c, "cross", 6)
	var diag := BossMechanics.lines(_map(), c, "diagonal", 6)
	assert_eq(cross.size(), 24, "four arms of six")
	for t in cross:
		assert_true(t.x == c.x or t.y == c.y, "cross: on the boss's row or column")
	for t in diag:
		assert_eq(absi(t.x - c.x), absi(t.y - c.y), "diagonal: on a diagonal")
	assert_false(cross.has(c) or diag.has(c), "the boss's own tile is never marked")
	var near := BossMechanics.lines(_map(), Vector2i(3, 4), "cross", 6)
	for t in near:
		assert_true(_map().walk[t.y * _map().w + t.x] == 1, "no crack inside a wall %s" % t)
	# every tile next to the boss that is not on the cross is safe from it (and vice versa)
	var safe_both := 0
	for dy in range(-2, 3):
		for dx in range(-2, 3):
			var t := c + Vector2i(dx, dy)
			if t != c and not cross.has(t) and not diag.has(t):
				safe_both += 1
	assert_eq(safe_both, 8, "the knight's-move ring is safe from both shapes")

func test_charge_path_ends_before_walls() -> void:
	var path := BossMechanics.charge_path(_map(), Vector2i(20, 10), Vector2i(1, 0), 7)
	assert_eq(path.size(), 5, "x 21..25: the wall at x 26 stops it")
	assert_eq(path[-1], Vector2i(25, 10))
	var diag := BossMechanics.charge_path(_map(), Vector2i(22, 16), Vector2i(1, 1), 7)
	for t in diag:
		assert_true(_map().is_walkable(t), "every charge tile is floor")

# ---- telegraph timing and exact tiles ------------------------------------------------------------
func test_executioner_marks_first_and_hits_only_who_stays_in_the_marks() -> void:
	var b := _boss()
	var tank := _player("Tank", Vector2i(15, 10))
	var side := _player("Side", Vector2i(13, 10))        # behind the boss
	_no_basic_hits(b)
	var cast := _cast(b, "executioner", tank)
	assert_false(cast.is_empty())
	var tg: Dictionary = _fx(tank, "tg")[-1]
	var marked := _tiles(tg["tiles"])
	assert_eq(marked.size(), 3)
	assert_true(marked.has(Vector2i(15, 10)) and marked.has(Vector2i(15, 9)) and marked.has(Vector2i(15, 11)), "faces the tank")
	assert_eq(int(tg["ms"]), 1300, "1.3 s of warning")
	var hp0 := tank.hp
	tw.advance(1150)
	assert_eq(tank.hp, hp0, "no damage during the wind-up")
	assert_true(_fx(tank, "tg_hit").is_empty())
	tw.advance(400)
	assert_lt(tank.hp, hp0, "standing in the marks: hit")
	assert_eq(side.hp, side.max_hp, "outside the marks: untouched")
	var hit: Dictionary = _fx(tank, "tg_hit")[-1]
	assert_eq(_tiles(hit["tiles"]), marked, "the hit tiles are the marked tiles")

func test_stepping_out_in_time_avoids_the_strike() -> void:
	var b := _boss()
	var tank := _player("Dodger", Vector2i(15, 10))
	_no_basic_hits(b)
	_cast(b, "executioner", tank)
	tw.advance(300)
	tw.gs.world.try_step(tank, Fe4rConst.vec_dir(Vector2i(1, 0)))     # one step away: 250 ms
	tw.advance(1200)
	assert_eq(tank.pos, Vector2i(16, 10))
	assert_eq(tank.hp, tank.max_hp, "one step out of the red is enough")

func test_the_direction_is_fixed_when_the_strike_starts() -> void:
	var b := _boss()
	var tank := _player("Mover", Vector2i(15, 10))
	_no_basic_hits(b)
	var cast := _cast(b, "executioner", tank)
	var marked: Array = cast["tiles"].duplicate()
	tw.gs.world.get_map(ROOM).move_creature(tank, Vector2i(14, 11))    # walks round to the south
	tw.advance(1500)
	assert_eq(tank.hp, tank.max_hp, "the axe falls where it was aimed, not where the tank went")
	assert_false(marked.has(Vector2i(14, 11)))

func test_rupture_hits_the_lines_and_spares_the_rest() -> void:
	var b := _boss()
	var a := _player("OnLine", Vector2i(14, 13), "mage")
	var s := _player("OffLine", Vector2i(16, 11), "cleric")
	_no_basic_hits(b)
	var cast := _cast(b, "rupture", a)
	assert_eq(int(_fx(a, "tg")[-1]["ms"]), 1500, "1.5 s of warning")
	tw.advance(1600)
	assert_lt(a.hp, a.max_hp, "on the cross: hit (earth)")
	assert_eq(s.hp, s.max_hp, "between the arms: safe")
	assert_true(cast["tiles"].has(Vector2i(14, 13)))

func test_charge_rams_the_back_line_and_stops_in_front_of_it() -> void:
	var b := _boss()
	var tank := _player("Tank", Vector2i(15, 10))
	var back := _player("Archer", Vector2i(14, 15), "archer")
	_no_basic_hits(b)
	var cast := _cast(b, "charge", tank)
	assert_eq(int(cast.get("victim", 0)), back.id, "the farthest player is the charge's target")
	var marked: Array = cast["tiles"]
	assert_true(marked.has(Vector2i(14, 15)))
	var hp0 := back.hp
	tw.advance(1000)
	assert_eq(b.pos, Vector2i(14, 10), "does not move during the wind-up")
	tw.advance(300)
	assert_lt(back.hp, hp0, "rammed")
	assert_eq(b.pos, Vector2i(14, 14), "stops in front of its victim, never on its tile")
	assert_lt(float(back.buffs["speed"]["amount"]), 0.0, "slowed for a moment")
	assert_eq(tw.gs.combat.player_step_ms(back), int(250 / 0.65), "35% slower")
	tw.advance(2100)
	assert_eq(tw.gs.combat.player_step_ms(back), 250, "and only for 2 s")

func test_charge_that_misses_ends_at_the_wall() -> void:
	var b := _boss(Vector2i(19, 10))
	var tank := _player("Tank", Vector2i(18, 10))
	var far := _player("Far", Vector2i(24, 10), "mage")
	_no_basic_hits(b)
	var cast := _cast(b, "charge", tank)
	tw.gs.world.get_map(ROOM).move_creature(far, Vector2i(24, 13))     # steps out of the band
	tw.advance(1400)
	assert_eq(far.hp, far.max_hp, "out of the band: missed")
	assert_eq(b.pos, Vector2i(25, 10), "ran to the last floor tile before the wall")
	assert_true(_map().is_walkable(b.pos) or _map().creatures_at(b.pos).has(b))

# ---- phases, reinforcements, the war cry ---------------------------------------------------------
func test_phases_change_once_with_reinforcements_and_rage() -> void:
	var b := _boss()
	var tank := _player("Tank", Vector2i(15, 10))
	tank.is_admin = true                                   # this test is about the phases, not surviving
	tank.gm["god"] = true
	b.target_id = tank.id
	b.state = ServerMonster.State.CHASE
	tw.advance(500)
	assert_eq(int(b.mech["phase"]), 0)
	b.hp = int(b.max_hp * 0.69)
	tw.advance(600)
	assert_eq(int(b.mech["phase"]), 1, "Call of the Horde at 70%")
	var ph := _fx(tank, "boss_phase")
	assert_eq(ph.size(), 1, "announced once")
	assert_eq(str(b.mech["cast"].get("skill", "")), "call_of_war", "opens with the reinforcements")
	tw.advance(1700)
	var adds := tw.gs.boss_mech.alive_summons(b)
	assert_eq(adds.size(), 3, "two guards and an archer")
	for a in adds:
		assert_eq(a.summoned_by, b.id)
	b.hp = int(b.max_hp * 0.69)
	tw.advance(2000)
	assert_eq(_fx(tank, "boss_phase").size(), 1, "the same threshold again: no second announce")
	b.hp = int(b.max_hp * 0.34)
	tw.advance(2000)
	assert_eq(int(b.mech["phase"]), 2, "Last Stand at 35%")
	assert_true(b.enraged and is_equal_approx(b.attack_speed_mult, 0.8), "rage: 20% faster swings")
	assert_true(b.net_state().get("enr", false), "the clients draw the rage")
	assert_true(tw.gs.boss_mech.alive_summons(b).size() <= 4, "never more than four reinforcements")
	assert_eq(_fx(tank, "boss_phase").size(), 2)

func test_reinforcements_give_no_xp_no_loot_no_bestiary_and_leave_with_the_boss() -> void:
	var b := _boss()
	var p := _player("Slayer", Vector2i(15, 10), "warrior", 40)
	var tiles: Array[Vector2i] = [Vector2i(10, 6), Vector2i(18, 14)]
	tw.gs.boss_mech._spawn_summons(b, _map(), tiles, ["orc_guard", "orc_archer"])
	var adds := tw.gs.boss_mech.alive_summons(b)
	assert_eq(adds.size(), 2)
	var xp0 := p.xp
	var corpses0 := tw.gs.world.corpses.size()
	tw.gs.combat.damage_monster(p, adds[0], adds[0].hp + 1, "physical")
	assert_eq(p.xp, xp0, "no experience")
	assert_eq(tw.gs.world.corpses.size(), corpses0, "no corpse, no loot")
	assert_eq(int(p.bestiary.get("orc_guard", 0)), 0, "no bestiary kill")
	tw.gs.combat.damage_monster(p, b, b.hp + 1, "physical")
	assert_true(tw.gs.boss_mech.alive_summons(b).is_empty(), "the rest leave with their chief")
	assert_gt(p.xp, xp0, "the boss itself still gives its experience")
	assert_eq(int(p.bosstiary.get("orc_chief", {}).get("kills", 0)), 1, "and counts in the Bosstiary")
	var boss_corpse := false
	for c in tw.gs.world.corpses.values():
		if c.monster_id == "orc_chief":
			boss_corpse = true
	assert_true(boss_corpse, "and leaves its loot")

func test_war_cry_buffs_reinforcements_for_a_while_without_stacking() -> void:
	var b := _boss()
	var p := _player("Listener", Vector2i(15, 10))
	tw.gs.boss_mech._spawn_summons(b, _map(), [Vector2i(10, 6)], ["orc_guard"])
	var g: ServerMonster = tw.gs.boss_mech.alive_summons(b)[0]
	b.mech["phase"] = 1
	_cast(b, "shout", p)
	_cast(b, "shout", p)
	assert_true(absf(g.dmg_mult - 1.3) < 0.001, "1.3x, set twice, not 1.69x")
	assert_eq(_fx(p, "boss_shout").size(), 2)
	tw.advance(10100)
	assert_gt(tw.now(), g.dmg_mult_until, "and it wears off after 10 s")

# ---- taunt, death, reset ----------------------------------------------------------------------
func test_a_taunt_takes_the_boss_and_its_strike_follows_the_taunter() -> void:
	var b := _boss()
	var mage := _player("Mage", Vector2i(13, 10), "mage")
	var tank := _player("Tank", Vector2i(15, 10), "warrior", 40)
	b.target_id = mage.id
	b.state = ServerMonster.State.CHASE
	tw.gs.monster_ai.taunt(b, tank)
	assert_eq(b.target_id, tank.id)
	_no_basic_hits(b)
	var cast := _cast(b, "executioner", tank)
	assert_true(cast["tiles"].has(tank.pos), "the axe aims at the taunter")
	assert_false(cast["tiles"].has(mage.pos))

func test_a_boss_dying_mid_swing_hits_nobody_and_clears_its_marks() -> void:
	var b := _boss()
	var tank := _player("Finisher", Vector2i(15, 10), "warrior", 40)
	_no_basic_hits(b)
	var cast := _cast(b, "executioner", tank)
	tw.advance(500)
	tw.gs.combat.damage_monster(tank, b, b.hp + 1, "physical")
	var ends := _fx(tank, "tg_end")
	assert_eq(ends.size(), 1, "the marks are cleared")
	assert_eq(int(ends[0]["id"]), int(cast["id"]))
	var hp := tank.hp
	tw.advance(1500)
	assert_eq(tank.hp, hp, "nothing lands after the boss died")

func test_everyone_leaving_resets_the_fight() -> void:
	var b := _boss()
	var p := _player("Leaver", Vector2i(15, 10))
	b.target_id = p.id
	b.state = ServerMonster.State.CHASE
	b.hp = int(b.max_hp * 0.5)
	tw.advance(2500)
	assert_eq(int(b.mech["phase"]), 1)
	tw.advance(1800)
	assert_false(tw.gs.boss_mech.alive_summons(b).is_empty(), "reinforcements came")
	tw.gs.world.change_map(p, "town", Vector2i(17, 12))        # disconnects / leaves: the room empties
	tw.advance(1500)
	assert_eq(b.hp, b.max_hp, "back home, healed")
	assert_eq(int(b.mech["phase"]), 0, "phase 1 again")
	assert_true(tw.gs.boss_mech.alive_summons(b).is_empty(), "reinforcements gone")
	assert_true(b.mech.get("cast", {}).is_empty())

func test_the_lever_starts_a_fresh_fight_and_time_up_clears_it() -> void:
	var lever: WorldEntities.WorldObject = null
	for o in tw.gs.world.get_map("orc_fortress").objects.values():
		if o.type == "boss_lever":
			lever = o
	var bcfg: Dictionary = tw.gs.bosses.by_id["orc_chief"]
	var p := tw.spawn_player("Puller", "warrior", "orc_fortress", GridUtil.arr_to_v2i(bcfg["slots"][0]), 40)
	tw.send(p, {"t": Proto.C_BOSS_LEVER, "obj": lever.id})
	tw.advance(1500)
	assert_eq(p.map_id, ROOM)
	var chief: ServerMonster = null
	for c in _map().creatures.values():
		if c is ServerMonster and c.def.id == "orc_chief":
			chief = c
	assert_true(chief != null and int(chief.mech.get("phase", -1)) == 0, "the boss starts at phase 1 with its mechanics")
	assert_eq(chief.max_hp, 4200)
	assert_gt(tw.gs.bosses.cooldown_left(p, "orc_chief"), 19 * 3600, "the 20 h cooldown is unchanged")

# ---- whole fights ---------------------------------------------------------------------------------
## A simple player bot: keeps its target, steps out of any marked tile when the wind-up starts,
## drinks a potion under half health; a cleric heals the lowest ally instead of attacking.
func _fight(players: Array, dodge: bool, max_s := 300) -> Dictionary:
	var b := _boss()
	tw.gs.boss_mech.scale_for_group(b, players.size())      # as the lever does
	for p in players:
		tw.gs.inventory.add_item(p, "strong_health_potion", 40)
		tw.gs.inventory.add_item(p, "strong_mana_potion", 40)
		tw.send(p, {"t": Proto.C_TARGET, "id": b.id})       # clerics too: their rod hits while they are not healing
	var deaths := 0
	var t := 0
	var dodged := 0
	var taken := 0
	var last_hp := {}
	for p in players:
		last_hp[p.id] = p.hp
	while t < max_s * 1000 and b.is_alive():
		tw.advance(200)
		t += 200
		var cast: Dictionary = b.mech.get("cast", {})
		for p in players:
			taken += maxi(0, int(last_hp[p.id]) - p.hp)
			if p.map_id != ROOM:
				deaths += 1
				tw.gs.world.change_map(p, ROOM, Vector2i(5, 10))
				p.hp = p.max_hp
				tw.send(p, {"t": Proto.C_TARGET, "id": b.id})
				continue
			if dodge and not cast.is_empty() and (cast["tiles"] as Array).has(p.pos) and tw.now() >= p.next_move_at:
				for d in range(1, 9):
					var to: Vector2i = p.pos + Fe4rConst.dir_vec(d)
					if not (cast["tiles"] as Array).has(to) and _map().is_walkable(to) and not _map().is_blocked_for(p, to):
						tw.gs.world.try_step(p, d)
						dodged += 1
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
		pots += 40 - tw.gs.inventory.count_item(p, "strong_health_potion")
	return {"won": not b.is_alive(), "seconds": t / 1000.0, "deaths": deaths, "dodged": dodged, "phase": int(b.mech.get("phase", 0)),
		"skill_damage": int(b.mech.get("skill_damage", 0)),
		"damage_taken": taken, "potions": pots}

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

func test_a_solo_warrior_who_dodges_wins_one_who_does_not_suffers() -> void:
	var w := _geared(_player("Solo", Vector2i(12, 10), "warrior", 30), "battle_axe", "axe", 60)
	w.equipment["shield"] = {"id": "iron_shield", "count": 1}
	var good := _fight([w], true)
	print("    solo warrior L30 dodging: ", good)
	assert_true(good["won"], "a level 30 warrior who steps out of the red wins alone")
	assert_eq(int(good["phase"]), 2, "and saw all three phases")
	tw = TestWorld.make()
	tw.clear_monsters(ROOM)
	var w2 := _geared(_player("Careless", Vector2i(12, 10), "warrior", 30), "battle_axe", "axe", 60)
	w2.equipment["shield"] = {"id": "iron_shield", "count": 1}
	var bad := _fight([w2], false)
	print("    solo warrior L30 standing still: ", bad)
	assert_gt(int(bad["skill_damage"]), int(good["skill_damage"]) * 3, "ignoring the marks: three times the special damage, at least")
	assert_ge(int(bad["potions"]) + int(bad["deaths"]) * 10, int(good["potions"]) + int(good["deaths"]) * 10, "and more potions (or deaths)")

func test_a_group_of_three_wins_faster_than_alone() -> void:
	var w := _geared(_player("Tank", Vector2i(12, 10), "warrior", 25), "battle_axe", "axe", 55)
	w.equipment["shield"] = {"id": "iron_shield", "count": 1}
	var m := _player("Caster", Vector2i(8, 10), "mage", 25)
	m.skills["magic"] = {"level": 30, "tries": 0.0}
	var c := _player("Healer", Vector2i(7, 12), "cleric", 25)
	c.skills["magic"] = {"level": 30, "tries": 0.0}
	var r := _fight([w, m, c], true)
	print("    trio L25 dodging: ", r)
	assert_true(r["won"], "a level 25 trio wins")
	assert_eq(int(r["phase"]), 2)

## The balance matrix of the report (STRINGS_UPDATE_2_1_ORC_CHIEF.md): every vocation alone and
## groups of 2, 3 and 5 at level 20 and 25, with the same simple bot (dodging). Printed, and
## only the groups at the recommended level must win.
func test_balance_matrix() -> void:
	var gear := {"warrior": ["battle_axe", "axe"], "archer": ["long_bow", "distance"], "mage": ["ember_wand", "magic"], "cleric": ["sacred_rod", "magic"]}
	var setups := [["warrior"], ["archer"], ["mage"], ["cleric"], ["warrior", "cleric"], ["warrior", "mage", "cleric"],
		["warrior", "warrior", "archer", "mage", "cleric"]]
	for lvl in [20, 25]:
		for setup in setups:
			tw = TestWorld.make()
			tw.clear_monsters(ROOM)
			var ps: Array = []
			for i in setup.size():
				var v: String = setup[i]
				var p := _geared(_player("%s%d" % [v.capitalize(), i], Vector2i(9 - i, 9 + (i % 3)), v, lvl), gear[v][0], gear[v][1], lvl * 2)
				if v == "warrior":
					p.equipment["shield"] = {"id": "iron_shield", "count": 1}
				if v == "archer":
					tw.gs.inventory.add_item(p, "arrow", 100)
					p.equipment["ammo"] = {"id": "arrow", "count": 100}
				if v in ["mage", "cleric"]:
					p.skills["magic"] = {"level": int(lvl * 1.2), "tries": 0.0}
				ps.append(p)
			var r := _fight(ps, true, 600)
			print("    L%d %-36s %s" % [lvl, ", ".join(setup), r])
			if lvl == 25 and setup.size() >= 3:
				assert_true(r["won"], "L25 %s wins" % [setup])

func test_auto_chase_never_walks_into_the_marks_but_keys_can() -> void:
	var b := _boss()
	var tank := _player("Chaser", Vector2i(15, 10))
	var other := _player("Other", Vector2i(12, 12), "mage")
	_no_basic_hits(b)
	_cast(b, "executioner", tank)                   # marks (15,9) (15,10) (15,11)
	tw.gs.world.get_map(ROOM).move_creature(tank, Vector2i(17, 10))
	tw.send(tank, {"t": Proto.C_TARGET, "id": b.id})   # chase mode: walks to the boss
	tw.advance(1100)
	assert_false(tw.gs.world.get_map(ROOM).danger.has(tank.pos), "auto-chase waited outside the red (%s)" % tank.pos)
	tw.advance(400)
	assert_eq(tank.hp, tank.max_hp, "and was not hit")
	assert_true(tw.gs.world.get_map(ROOM).danger.is_empty(), "the marks are gone once the strike lands")
	# a player may still walk into the red on purpose, with the keys
	_cast(b, "executioner", tank)
	var marked: Array = b.mech["cast"]["tiles"]
	var free_dir := 0
	for d in range(1, 9):
		if marked.has(tank.pos + Fe4rConst.dir_vec(d)):
			free_dir = d
	if free_dir != 0:
		tank.next_move_at = 0
		assert_true(tw.gs.world.try_step(tank, free_dir), "keys still move into a marked tile")
	assert_eq(other.hp, other.max_hp)
