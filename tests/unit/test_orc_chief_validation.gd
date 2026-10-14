extends TestCase
## Orc Chief validation (Update 2.1.1, D-088): whole fights started by the Orc Fortress lever,
## with reference characters (gear and skills of tools/xp_sim.py at levels 20, 25 and 35), a
## player bot that reacts late (human reaction plus network latency), real deaths (a dead player
## is out of the fight), and the clean-up, rewards and fairness rules around the fight.
## These are SIMULATIONS on the real server code, not human games.

var tw: TestWorld
const ROOM := "orc_lair"
const FORT := "orc_fortress"

## Reference characters: the best gear a level allows and the skills a regular player has there
## (tools/xp_sim.py weapon_for / armor_for / shield_def / skill_at; regenerate if items change).
const REF := {
	"warrior20": {"eq": {"weapon": "dunestrider_scimitar", "head": "sandveil_hood", "body": "chain_armor", "legs": "iron_legs", "feet": "trailstalker_boots", "neck": "garnet_amulet", "ring": "silver_ring", "shield": "fenwood_buckler"}, "skills": {"sword": 38, "magic": 6, "shielding": 32}},
	"archer20": {"eq": {"weapon": "reedstring_bow", "head": "sandveil_hood", "body": "chain_armor", "legs": "iron_legs", "feet": "trailstalker_boots", "neck": "garnet_amulet", "ring": "silver_ring", "ammo": "barbed_arrow"}, "skills": {"distance": 43, "magic": 16, "shielding": 10}},
	"mage20": {"eq": {"weapon": "rimefrost_wand", "head": "sandveil_hood", "body": "chain_armor", "legs": "iron_legs", "feet": "trailstalker_boots", "neck": "garnet_amulet", "ring": "silver_ring"}, "skills": {"club": 15, "magic": 50, "shielding": 10}},
	"cleric20": {"eq": {"weapon": "dawnlight_rod", "head": "sandveil_hood", "body": "chain_armor", "legs": "iron_legs", "feet": "trailstalker_boots", "neck": "garnet_amulet", "ring": "silver_ring", "shield": "fenwood_buckler"}, "skills": {"club": 18, "magic": 37, "shielding": 18}},
	"warrior25": {"eq": {"weapon": "bogcleaver", "head": "sandveil_hood", "body": "dunewalker_mail", "legs": "bogiron_greaves", "feet": "trailstalker_boots", "neck": "garnet_amulet", "ring": "silver_ring", "shield": "fenwood_buckler"}, "skills": {"axe": 43, "magic": 7, "shielding": 36}},
	"archer25": {"eq": {"weapon": "reedstring_bow", "head": "sandveil_hood", "body": "dunewalker_mail", "legs": "bogiron_greaves", "feet": "trailstalker_boots", "neck": "garnet_amulet", "ring": "silver_ring", "ammo": "barbed_arrow"}, "skills": {"distance": 48, "magic": 17, "shielding": 10}},
	"mage25": {"eq": {"weapon": "stormglass_wand", "head": "sandveil_hood", "body": "dunewalker_mail", "legs": "bogiron_greaves", "feet": "trailstalker_boots", "neck": "garnet_amulet", "ring": "silver_ring"}, "skills": {"club": 16, "magic": 55, "shielding": 10}},
	"cleric25": {"eq": {"weapon": "fenbloom_rod", "head": "sandveil_hood", "body": "dunewalker_mail", "legs": "bogiron_greaves", "feet": "trailstalker_boots", "neck": "garnet_amulet", "ring": "silver_ring", "shield": "fenwood_buckler"}, "skills": {"club": 19, "magic": 40, "shielding": 19}},
	"warrior35": {"eq": {"weapon": "stonejaw_crusher", "head": "trackers_hood", "body": "dunewalker_mail", "legs": "bogiron_greaves", "feet": "trailstalker_boots", "neck": "rime_locket", "ring": "bog_opal_ring", "shield": "scarab_shield"}, "skills": {"club": 49, "magic": 7, "shielding": 42}},
	"archer35": {"eq": {"weapon": "reedstring_bow", "head": "trackers_hood", "body": "dunewalker_mail", "legs": "bogiron_greaves", "feet": "trailstalker_boots", "neck": "rime_locket", "ring": "bog_opal_ring", "ammo": "barbed_arrow"}, "skills": {"distance": 55, "magic": 19, "shielding": 10}},
	"mage35": {"eq": {"weapon": "bogroot_wand", "head": "trackers_hood", "body": "dunewalker_mail", "legs": "bogiron_greaves", "feet": "trailstalker_boots", "neck": "rime_locket", "ring": "bog_opal_ring"}, "skills": {"club": 16, "magic": 61, "shielding": 10}},
	"cleric35": {"eq": {"weapon": "fenbloom_rod", "head": "trackers_hood", "body": "dunewalker_mail", "legs": "bogiron_greaves", "feet": "trailstalker_boots", "neck": "rime_locket", "ring": "bog_opal_ring", "shield": "scarab_shield"}, "skills": {"club": 20, "magic": 45, "shielding": 20}},
}
const RANGED := ["archer", "mage", "cleric"]

func before_each() -> void:
	tw = TestWorld.make()

func _cfg() -> Dictionary:
	return tw.gs.bosses.by_id["orc_chief"]

func _map() -> MapInstance:
	return tw.gs.world.get_map(ROOM)

func _lever() -> WorldEntities.WorldObject:
	for o in tw.gs.world.get_map(FORT).objects.values():
		if o.type == "boss_lever":
			return o
	return null

## A reference character standing on plate `slot`, with a regular hunter's supplies.
func _ref(name: String, voc: String, lvl: int, slot: int) -> ServerPlayer:
	var r: Dictionary = REF["%s%d" % [voc, lvl]]
	var p := tw.spawn_player(name, voc, FORT, GridUtil.arr_to_v2i(_cfg()["slots"][slot]), lvl)
	for s in r["eq"]:
		p.equipment[s] = {"id": r["eq"][s], "count": 300 if s == "ammo" else 1}
	for sk in r["skills"]:
		p.skills[sk] = {"level": int(r["skills"][sk]), "tries": 0.0}
	tw.gs.experience.recalc_vitals(p)
	p.hp = p.max_hp
	p.mana = p.max_mana
	tw.gs.inventory.add_item(p, "strong_health_potion", 50)
	tw.gs.inventory.add_item(p, "strong_mana_potion", 50)
	return p

## The group pulls the lever like players do; returns the chief waiting inside.
func _enter(players: Array) -> ServerMonster:
	tw.send(players[0], {"t": Proto.C_BOSS_LEVER, "obj": _lever().id})
	tw.advance(1500)
	for p in players:
		assert_eq(p.map_id, ROOM, "%s went in through the lever" % p.name)
	for c in _map().creatures.values():
		if c is ServerMonster and c.def.id == "orc_chief":
			return c
	return null

func _best(p: ServerPlayer, kind: String, b: ServerMonster) -> String:
	## The strongest spell of a kind the character can cast now: "attack" (single target, in
	## range, by expected damage on the chief after its resistances) or "heal" (self).
	var best := ""
	var score := 0.0
	for s in tw.gs.data.spells.values():
		if not s.vocations.has(p.vocation_id) or p.level < s.level_req or p.mana < s.mana:
			continue
		if tw.now() < int(p.cooldowns.get(s.id, 0)) or tw.now() < int(p.cooldowns.get("g:" + s.group, 0)):
			continue
		var v := 0.0
		if kind == "attack" and s.type == "target_damage" and GridUtil.dist(p.pos, b.pos) <= s.range_tiles:
			v = (s.base[0] + s.base[1]) * (1.0 - float(b.def.resistances.get(s.element, 0.0))) * (s.skill_factor[0] + s.skill_factor[1])
		elif kind == "heal" and s.type == "self_heal":
			v = (s.base[0] + s.base[1]) + (s.skill_factor[0] + s.skill_factor[1]) * 10.0
		if v > score:
			score = v
			best = s.id
	return best

## One fight. The bot: keeps its target, steps out of the marks `react_ms` after they appear
## (human reaction + latency), ranged characters keep their distance (Stand mode, step away
## when the chief is adjacent), heals with spells under 65% and potions under 50%, drinks mana
## under 30%; a mage keeps Mana Ward up; a cleric heals the weakest ally first; a warrior taunts
## the chief back when it turns on someone else. Dead players stay out (as in the game).
func _fight(players: Array, react_ms := 450, miss := 0.0, max_s := 900) -> Dictionary:
	var dice := RandomNumberGenerator.new()
	dice.seed = 2111                                        # the same "attention" in every run
	var noticed := {}
	var b := _enter(players)
	var hp0 := {}
	var xp0 := {}
	for p in players:
		xp0[p.id] = p.xp
		tw.gs.combat.set_fight_mode(p, "stand" if p.vocation_id in RANGED else "chase")
		tw.send(p, {"t": Proto.C_TARGET, "id": b.id})
	var seen := {}
	var t := 0
	var hits_marked := 0
	var deaths := 0
	var dead := {}
	var mpots := 0
	var phases_seen := 0
	while t < max_s * 1000 and b.is_alive():
		tw.advance(100)
		t += 100
		var cast: Dictionary = b.mech.get("cast", {})
		if not cast.is_empty() and not seen.has(cast["id"]):
			seen[cast["id"]] = tw.now()
		phases_seen = maxi(phases_seen, int(b.mech.get("phase", 0)))
		var alive := players.filter(func(q): return q.is_alive() and q.map_id == ROOM)
		for p in players:
			if not dead.has(p.id) and (not p.is_alive() or p.map_id != ROOM):
				dead[p.id] = true
				deaths += 1
		if alive.is_empty():
			break
		for p in alive:
			var ready: bool = tw.now() >= int(p.next_move_at)
			var marked: Array = cast.get("tiles", []) if not cast.is_empty() and cast["kind"] != "summon" else []
			var key := "%d:%d" % [cast.get("id", 0), p.id]
			if not marked.is_empty() and not noticed.has(key):
				noticed[key] = dice.randf() >= miss            # an average player misses some marks
			if marked.has(p.pos) and ready and noticed[key] and tw.now() >= int(seen[cast["id"]]) + react_ms:
				_step(p, b, marked, p.vocation_id in RANGED)
			elif p.vocation_id in RANGED and ready and GridUtil.dist(p.pos, b.pos) <= 1 and players.size() == 1:
				_step(p, b, [], true)                       # kiting alone
			if p.target_id != b.id:
				tw.send(p, {"t": Proto.C_TARGET, "id": b.id})
			# survival first
			var heal := _best(p, "heal", b)
			if p.vocation_id == "cleric" and p.level >= 18:
				var low: ServerPlayer = alive.reduce(func(a, q): return q if float(q.hp) / q.max_hp < float(a.hp) / a.max_hp else a)
				if low != p and low.hp < low.max_hp * 0.7 and p.mana >= 120:
					tw.send(p, {"t": Proto.C_CAST, "spell": "mend_ally", "target": low.id})
					heal = ""
			if heal != "" and p.hp < p.max_hp * 0.65:
				tw.send(p, {"t": Proto.C_CAST, "spell": heal, "target": 0})
			if p.hp < p.max_hp / 2:
				tw.send(p, {"t": Proto.C_USE_ITEM, "item": "strong_health_potion"})
			elif p.mana < p.max_mana * 0.3 and tw.now() >= int(p.cooldowns.get("potion", 0)):
				tw.send(p, {"t": Proto.C_USE_ITEM, "item": "strong_mana_potion"})
				mpots += 1
			if p.vocation_id == "mage" and p.level >= 14 and p.buff_amount("mana_shield", tw.now()) <= 0.0:
				tw.send(p, {"t": Proto.C_CAST, "spell": "mana_ward", "target": 0})
			if p.vocation_id == "warrior" and p.level >= 20 and b.target_id != p.id and players.size() > 1:
				tw.send(p, {"t": Proto.C_CAST, "spell": "taunt", "target": b.id})
			var atk := _best(p, "attack", b)
			if atk != "" and (p.vocation_id != "cleric" or p.mana > p.max_mana * 0.4):
				tw.send(p, {"t": Proto.C_CAST, "spell": atk, "target": b.id})
		hits_marked = int(b.mech.get("skill_damage", 0))
	var pots := 0
	var xp_gain := {}
	for p in players:
		pots += 50 - tw.gs.inventory.count_item(p, "strong_health_potion")
		xp_gain[p.name] = p.xp - int(xp0[p.id])
	return {"won": not b.is_alive(), "seconds": t / 1000.0, "deaths": deaths, "phase": phases_seen + 1,
		"skill_damage": hits_marked, "hp_potions": pots, "mana_potions": mpots, "boss": b, "xp": xp_gain}

## One step out of the marks (or away from the chief): a free tile, not marked, the ranged ones
## preferring distance, the melee ones staying close.
func _step(p: ServerPlayer, b: ServerMonster, marked: Array, away: bool) -> void:
	var best := 0
	var score := -999.0
	for d in range(1, 9):
		var to: Vector2i = p.pos + Fe4rConst.dir_vec(d)
		if marked.has(to) or _map().danger.has(to) or _map().teleports.has(to) or not _map().is_walkable(to) or _map().is_blocked_for(p, to):
			continue
		var free := 0
		for e in range(1, 9):
			var n: Vector2i = to + Fe4rConst.dir_vec(e)
			if _map().is_walkable(n) and not _map().is_blocked_for(p, n):
				free += 1
		var dist := float(GridUtil.dist(to, b.pos))
		var s := (dist if away else -dist) * 2.0 + free * 0.5 - (0.3 if d > 4 else 0.0)
		if s > score:
			score = s
			best = d
	if best != 0:
		tw.gs.world.try_step(p, best)

func _row(label: String, r: Dictionary) -> String:
	return "%-30s won=%s %5.0fs deaths=%d phase=%d marked_dmg=%d hp_pots=%d mana_pots=%d" % [label, r["won"], r["seconds"], r["deaths"],
		r["phase"], r["skill_damage"], r["hp_potions"], r["mana_potions"]]

# ---- balance -------------------------------------------------------------------------------
## Every vocation alone and groups of 2, 3 and 5 at levels 20, 25 and 35, through the lever, with
## an attentive player (450 ms, sees every mark) and an average one (700 ms, misses one mark in
## four). Printed for the report; asserted: the recommended level wins in a group, and level 35
## wins alone with every vocation (the fight gets easier as characters grow).
func test_balance_matrix_through_the_lever() -> void:
	for profile in [["attentive", 450, 0.0], ["average", 700, 0.25]]:
		_matrix(str(profile[0]), int(profile[1]), float(profile[2]))

func _matrix(profile: String, react_ms: int, miss: float) -> void:
	var setups := [["warrior"], ["archer"], ["mage"], ["cleric"], ["warrior", "cleric"], ["warrior", "mage", "cleric"],
		["warrior", "warrior", "archer", "mage", "cleric"]]
	var times := {}
	for lvl in [20, 25, 35]:
		for setup in setups:
			tw = TestWorld.make()
			var ps: Array = []
			for i in setup.size():
				ps.append(_ref("%s%d" % [str(setup[i]).capitalize(), i], setup[i], lvl, i))
			var r := _fight(ps, react_ms, miss)
			var label := "%s L%d %s" % [profile, lvl, ", ".join(setup)]
			print("    " + _row(label, r))
			times[label] = r
			if lvl >= 25 and setup.size() >= 2:
				assert_true(r["won"], label + " wins")
			if lvl == 35:
				assert_true(r["won"], label + " wins")
	for setup in [["warrior"], ["archer"]]:
		var a: Dictionary = times["%s L20 %s" % [profile, setup[0]]]
		var c: Dictionary = times["%s L35 %s" % [profile, setup[0]]]
		if a["won"]:
			assert_lt(float(c["seconds"]), float(a["seconds"]), "%s: faster at 35 than at 20" % setup[0])

## Unlimited progression: a much stronger character has an easy time.
func test_a_high_level_character_beats_it_easily() -> void:
	var p := _ref("Veteran", "warrior", 35, 0)
	tw.gs.experience.set_level(p, 80)
	p.skills["club"] = {"level": 80, "tries": 0.0}
	tw.gs.experience.recalc_vitals(p)
	p.hp = p.max_hp
	var r := _fight([p])
	print("    " + _row("L80 warrior (L35 gear)", r))
	assert_true(r["won"])
	assert_eq(int(r["deaths"]), 0)
	assert_lt(float(r["seconds"]), 120.0, "a level 80 kills it alone within two minutes")

# ---- telegraph fairness ----------------------------------------------------------------------
## Latency: with 700 ms between the mark appearing and the player's first step (a slow human on
## a 300 ms ping), a solo warrior still steps out of every blow.
func test_marks_can_be_dodged_with_a_late_reaction() -> void:
	var p := _ref("Laggy", "warrior", 25, 0)
	var r := _fight([p], 700)
	print("    " + _row("L25 warrior, 700 ms reaction", r))
	assert_true(r["won"])
	assert_eq(int(r["skill_damage"]), 0, "no marked blow landed")
	tw = TestWorld.make()
	var q := _ref("Late", "warrior", 25, 0)
	var r2 := _fight([q], 1400)
	print("    " + _row("L25 warrior, 1400 ms reaction", r2))
	assert_gt(int(r2["skill_damage"]), 0, "reacting after 1.4 s is too late: the wind-ups are 1.2-1.5 s")

func test_a_cornered_player_is_never_marked_without_a_way_out() -> void:
	var p := _ref("Cornered", "warrior", 35, 0)
	var b := _enter([p])
	_map().move_creature(b, Vector2i(3, 3))
	_map().move_creature(p, Vector2i(2, 2))                # the room's corner
	var walls := 0
	for d in range(1, 9):
		var to: Vector2i = p.pos + Fe4rConst.dir_vec(d)
		if to != b.pos and _map().is_walkable(to) and not _map().is_blocked_for(p, to):
			tw.spawn_monster("orc_guard", ROOM, to)       # reinforcements close every way out
		else:
			walls += 1
	assert_true(not tw.gs.boss_mech._escapable(_map(), [p.pos]), "boxed in")
	b.target_id = p.id
	tw.gs.boss_mech._start(b, _map(), "executioner", p)
	assert_true(b.mech.get("cast", {}).is_empty(), "no strike marked on a player who cannot step out")
	assert_true(_map().danger.is_empty())

## Every marked shape lies on the floor the players can see: no tile outside the room, none in
## a wall, and the hit lands exactly on the sent tiles (the client draws the same list).
func test_marks_sent_are_the_tiles_hit_in_all_directions() -> void:
	var p := _ref("Target", "warrior", 35, 0)
	var b := _enter([p])
	b.next_attack_at = tw.now() + 9999999
	var center := Vector2i(14, 10)
	_map().move_creature(b, center)
	for d in range(1, 9):
		var at: Vector2i = center + Fe4rConst.dir_vec(d)
		_map().move_creature(p, at)
		p.hp = p.max_hp
		tw.clear_msgs()
		b.target_id = p.id
		tw.gs.boss_mech._cancel(b)
		tw.gs.boss_mech._start(b, _map(), "executioner", p)
		var sent: Array = tw.msgs(p, Proto.S_FX).filter(func(m): return str(m["type"]) == "tg")
		assert_eq(sent.size(), 1, "dir %d: one mark message" % d)
		var flat: Array = sent[0]["tiles"]
		var tiles: Array = []
		for i in range(0, flat.size() - 1, 2):
			tiles.append(Vector2i(int(flat[i]), int(flat[i + 1])))
		assert_true(tiles.has(p.pos), "dir %d: the target's tile is marked" % d)
		for tt in tiles:
			assert_true(_map().is_walkable(tt), "dir %d: %s is floor" % [d, tt])
		tw.advance(1400)
		assert_lt(p.hp, p.max_hp, "dir %d: who stayed was hit" % d)

# ---- clean-up, multiplayer, rewards ----------------------------------------------------------
func _phase2(players: Array) -> ServerMonster:
	var b := _enter(players)
	for p in players:
		tw.send(p, {"t": Proto.C_TARGET, "id": b.id})
	tw.advance(500)
	b.hp = int(b.max_hp * 0.3)                              # past both thresholds at once
	tw.advance(4000)
	return b

func test_two_thresholds_at_once_call_both_reinforcements() -> void:
	var p := _ref("Burst", "warrior", 35, 0)
	p.is_admin = true
	p.gm = {"god": true}
	var b := _phase2([p])
	assert_eq(int(b.mech["phase"]), 2)
	assert_eq(tw.gs.boss_mech.alive_summons(b).size(), 4, "Call of War (3) and Last Call (1 more, capped at 4)")

## A player whose connection drops in battle stays in the world (D-013) and keeps its target, as
## anywhere else; alone and without healing a level-20 character falls, and the room is clean.
func test_a_disconnected_solo_player_leaves_a_clean_room() -> void:
	var p := _ref("Dropper", "warrior", 20, 0)
	var b := _phase2([p])
	assert_false(tw.gs.boss_mech.alive_summons(b).is_empty())
	tw.gs.on_disconnect(p.session_id)
	assert_eq(p.map_id, ROOM, "in battle: the character stays (no escape by disconnecting)")
	tw.advance(300000, 200)
	assert_false(p.is_alive() and p.map_id == ROOM, "the character is gone from the lair (fell or left)")
	assert_true(b.is_alive(), "an idle level 20 does not kill the chief")
	assert_eq(int(b.mech.get("phase", -1)), 0, "the fight starts over")
	assert_eq(b.hp, b.max_hp)
	assert_true(tw.gs.boss_mech.alive_summons(b).is_empty(), "reinforcements gone")
	assert_true(_map().danger.is_empty(), "no marks left")
	assert_eq(_map().creatures.values().filter(func(c): return c is ServerMonster).size(), 1,
		"only the chief in the room: no regular orc respawns in the arena (D-088)")

func test_a_solo_death_resets_the_fight_and_the_group_cannot_come_back_at_once() -> void:
	var p := _ref("Fallen", "mage", 20, 0)
	var b := _phase2([p])
	p.hp = 1
	tw.gs.combat.damage_player(p, 50, b)
	assert_false(p.map_id == ROOM and p.is_alive(), "died")
	tw.advance(30000, 200)
	assert_eq(int(b.mech.get("phase", -1)), 0, "the next fight starts over")
	assert_true(tw.gs.boss_mech.alive_summons(b).is_empty())
	assert_eq(b.hp, b.max_hp)
	assert_gt(tw.gs.bosses.cooldown_left(p, "orc_chief"), 19 * 3600, "the 20 h cooldown still holds after a loss")

func test_a_six_player_group_takes_only_the_five_on_the_plates() -> void:
	var ps: Array = []
	for i in 5:
		ps.append(_ref("P%d" % i, "warrior", 35, i))
	var sixth := tw.spawn_player("Sixth", "warrior", FORT, GridUtil.arr_to_v2i(_cfg()["exit"]), 35)
	var b := _enter(ps)
	assert_eq(sixth.map_id, FORT, "only five plates: the sixth stays out")
	assert_eq(b.max_hp, int(round(4200 * (1.0 + 0.6 * 4))), "health for five")
	var other := _ref("Next", "warrior", 35, 0)
	tw.send(other, {"t": Proto.C_BOSS_LEVER, "obj": _lever().id})
	tw.advance(1500)
	assert_eq(other.map_id, FORT, "the arena is busy")

## A real group kill: every member gets its experience and one Bosstiary kill once, one corpse
## with the loot, the shortcut for those who took part (healers too), nothing from reinforcements.
func test_a_group_kill_rewards_once() -> void:
	var w := _ref("Tank", "warrior", 35, 0)
	var c := _ref("Healer", "cleric", 35, 1)
	var a := _ref("Shooter", "archer", 35, 2)
	tw.gs.party.invite(w, c.id)
	tw.gs.party.accept(c, w.id)
	var r := _fight([w, c, a])
	assert_true(r["won"], "the trio wins")
	var b: ServerMonster = r["boss"]
	for p in [w, c, a]:
		assert_eq(int(p.bosstiary["orc_chief"]["kills"]), 1, "%s: one Bosstiary kill" % p.name)
		assert_true(p.flags.has("orc_fortress.shortcut"), "%s: the shortcut" % p.name)
		assert_gt(int(r["xp"][p.name]), 0, "%s: experience" % p.name)
	var corpses := _map().corpses.values()
	assert_eq(corpses.size(), 1, "one corpse (the chief's): reinforcements leave none")
	assert_true(tw.gs.boss_mech.alive_summons(b).is_empty())
	assert_true(_map().danger.is_empty())
	var before := w.xp
	tw.advance(5000)
	assert_eq(w.xp, before, "no experience paid twice")

## The charge's slow is its own buff: a haste the player cast before is still there afterwards.
func test_the_charge_slow_keeps_a_haste() -> void:
	var w := _ref("Front", "warrior", 35, 0)
	var r := _ref("Runner", "mage", 35, 1)
	var b := _enter([w, r])
	b.next_attack_at = tw.now() + 9999999
	_map().move_creature(b, Vector2i(14, 10))
	_map().move_creature(w, Vector2i(6, 6))
	_map().move_creature(r, Vector2i(14, 15))
	var gear := tw.gs.combat.stat_bonus(r, "speed")                       # the boots' set bonus
	r.buffs["speed"] = {"amount": 0.3, "until": tw.now() + 60000}       # Greater Haste
	b.target_id = r.id
	tw.gs.boss_mech._start(b, _map(), "charge", r)
	assert_false(b.mech.get("cast", {}).is_empty(), "the charge is marked")
	tw.advance(1300)
	assert_lt(r.hp, r.max_hp, "rammed")
	assert_eq(tw.gs.combat.player_step_ms(r), int(250 / (1.0 + gear + 0.3 - 0.35)), "haste and slow together")
	tw.advance(2100)
	assert_eq(tw.gs.combat.player_step_ms(r), int(250 / (1.0 + gear + 0.3)), "the haste is still there after the slow")

## The charge goes only for someone its band really reaches (one of the 8 directions): never a
## run into empty floor "roughly towards" a player standing off the line.
func test_the_charge_only_targets_players_on_its_band() -> void:
	var p := _ref("Offline", "archer", 35, 0)
	var b := _enter([p])
	_map().move_creature(b, Vector2i(14, 10))
	var sk: Dictionary = tw.gs.boss_mech.cfg_of(b)["skills"]["charge"]
	_map().move_creature(p, Vector2i(19, 12))                 # 5 right, 2 down: off every line
	assert_true(tw.gs.boss_mech._charge_target(b, _map(), sk).is_empty(), "nobody on a line: no charge")
	_map().move_creature(p, Vector2i(18, 14))                 # on the diagonal
	var ct: Dictionary = tw.gs.boss_mech._charge_target(b, _map(), sk)
	assert_eq(int(ct.get("victim", 0)), p.id, "on the diagonal: charged")
	assert_true(BossMechanics.charge_path(_map(), b.pos, ct["dir"], 7).has(p.pos))
