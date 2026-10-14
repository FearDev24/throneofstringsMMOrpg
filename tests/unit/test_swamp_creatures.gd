extends TestCase
## Corrupted Swamp creatures (Update 3.0, D-089): the player poison condition (never stacks,
## runs out, cleared on death), the venomous attacks, Root Grasp (snare: a slow that keeps a
## haste), the brood keeper's Brood Call (capped, no rewards, released on death and when it goes
## home), the support creatures' heals, and the region's spawns and pursuit.

var tw: TestWorld
const MAP := "peat_depths"

func before_each() -> void:
	tw = TestWorld.make()
	tw.clear_monsters(MAP)

func _player(name: String, pos: Vector2i, voc := "warrior", lvl := 35) -> ServerPlayer:
	var p := tw.spawn_player(name, voc, MAP, pos, lvl)
	p.hp = p.max_hp
	return p

func _poison_left(p: ServerPlayer) -> int:
	var n := 0
	for t in p.poison.get("ticks", []):
		n += int(t)
	return n

# ---- poison ---------------------------------------------------------------------------------
func test_poison_ticks_down_and_runs_out() -> void:
	var p := _player("Poisoned", Vector2i(16, 8))
	var src := tw.spawn_monster("venomtongue_toad", MAP, Vector2i(30, 30))
	tw.gs.combat.poison_player(p, src, 6, 50)
	assert_eq(_poison_left(p), 50, "the classic list sums to the total")
	assert_true(tw.gs._buff_payload(p).has("poison"), "shown as a status on the HUD")
	var hp0 := p.hp
	tw.advance(3100)
	assert_lt(p.hp, hp0, "a tick hurts")
	tw.advance(60000, 200)
	assert_true(p.poison.is_empty(), "it runs out")
	assert_false(tw.gs._buff_payload(p).has("poison"))
	assert_lt(hp0 - p.hp, 51, "never more than its total (no regeneration counted)")

func test_poison_never_stacks() -> void:
	var p := _player("Stacked", Vector2i(16, 8))
	var src := tw.spawn_monster("venomtongue_toad", MAP, Vector2i(30, 30))
	tw.gs.combat.poison_player(p, src, 6, 50)
	for i in 5:
		tw.gs.combat.poison_player(p, src, 6, 50)
		tw.gs.combat.poison_player(p, src, 3, 15)        # weaker ones are ignored
	assert_eq(_poison_left(p), 50, "five more bites leave it at one poison")
	tw.advance(9200)
	var left := _poison_left(p)
	tw.gs.combat.poison_player(p, src, 6, 50)            # a fresh full one replaces a spent one
	assert_eq(_poison_left(p), 50)
	assert_lt(left, 50)

func test_death_clears_the_poison() -> void:
	var p := _player("Doomed", Vector2i(16, 8))
	var src := tw.spawn_monster("venomtongue_toad", MAP, Vector2i(30, 30))
	tw.gs.combat.poison_player(p, src, 6, 50)
	tw.advance(2900)
	p.hp = 1                                            # just before the tick (regeneration runs too)
	tw.advance(300)
	assert_eq(p.deaths, 1, "the tick killed")
	assert_true(p.poison.is_empty(), "after death no poison is left")

func test_a_god_mode_gm_is_not_poisoned() -> void:
	var p := _player("Godly", Vector2i(16, 8))
	p.is_admin = true
	p.gm = {"god": true}
	tw.gs.combat.poison_player(p, null, 6, 50)
	assert_true(p.poison.is_empty())

func test_venomtongue_bites_can_poison() -> void:
	var p := _player("Bitten", Vector2i(28, 30), "warrior", 60)
	p.is_admin = true
	var t := tw.spawn_monster("venomtongue_toad", MAP, Vector2i(29, 30))
	var got := false
	for i in 40:
		p.hp = p.max_hp
		tw.advance(2000)
		if not p.poison.is_empty():
			got = true
			break
	assert_true(got, "a venomtongue's bite poisons now and then (35%)")

func test_spit_and_belch_carry_poison() -> void:
	var sp: Defs.MonsterDefinition = tw.gs.data.monsters["fen_spitter"]
	assert_eq(sp.abilities[0]["type"], "bolt")
	assert_eq((sp.abilities[0]["poison"] as Array).size(), 2, "the spit poisons")
	var vt: Defs.MonsterDefinition = tw.gs.data.monsters["venomtongue_toad"]
	assert_false(vt.poison_attack.is_empty(), "the bite poisons")

# ---- snare ----------------------------------------------------------------------------------
func test_root_grasp_slows_and_keeps_a_haste() -> void:
	var p := _player("Rooted", Vector2i(10, 22), "warrior", 60)
	var gear := tw.gs.combat.stat_bonus(p, "speed")
	p.buffs["speed"] = {"amount": 0.3, "until": tw.now() + 60000}
	var m := tw.spawn_monster("rootbound_shambler", MAP, Vector2i(11, 22))
	m.target_id = p.id
	m.state = ServerMonster.State.ATTACK
	tw.advance(5000, 100)                              # Root Grasp is ready after half its interval
	assert_false(p.buffs.get("slow", {}).is_empty(), "the roots took hold")
	assert_lt(float(p.buffs["slow"]["amount"]), 0.0)
	assert_true(p.buffs.has("speed"), "the haste is still there")
	assert_eq(tw.gs.combat.player_step_ms(p), int(250 / (1.0 + gear + 0.3 - 0.3)))
	tw.advance(3000, 100)
	assert_eq(tw.gs.combat.player_step_ms(p), int(250 / (1.0 + gear + 0.3)), "only for a moment")

func test_a_stronger_slow_is_kept() -> void:
	var p := _player("Held", Vector2i(10, 22), "warrior", 60)
	p.buffs["slow"] = {"amount": -0.4, "until": tw.now() + 3000}       # a colossus' Strangling Roots
	var m := tw.spawn_monster("rootbound_shambler", MAP, Vector2i(11, 22))
	m.target_id = p.id
	m.state = ServerMonster.State.ATTACK
	tw.advance(5000, 100)
	assert_true(float(p.buffs["slow"]["amount"]) <= -0.3)

# ---- summon -----------------------------------------------------------------------------------
func _keeper_fight() -> Array:
	var p := _player("Hunter", Vector2i(28, 22), "warrior", 80)
	p.is_admin = true
	p.gm = {"god": true}
	var k := tw.spawn_monster("brood_keeper", MAP, Vector2i(29, 22))
	k.target_id = p.id
	k.state = ServerMonster.State.ATTACK
	k.hp = int(k.max_hp * 0.8)                        # wounded: she calls her brood
	tw.advance(1000, 100)
	tw.advance(10000, 100)
	return [p, k]

func _brood(k: ServerMonster) -> Array:
	return tw.gs.world.get_map(MAP).creatures.values().filter(func(c): return c is ServerMonster and c.summoned_by == k.id)

func test_brood_call_is_capped_and_gives_nothing() -> void:
	var pk := _keeper_fight()
	var p: ServerPlayer = pk[0]
	var k: ServerMonster = pk[1]
	var brood := _brood(k)
	assert_true(brood.size() >= 1 and brood.size() <= 3, "her brood answers (at most 3 alive): %d" % brood.size())
	for i in 4:
		tw.advance(19000, 200)
	assert_true(_brood(k).size() <= 3, "never more than three")
	var xp0 := p.xp
	var corpses0 := tw.gs.world.get_map(MAP).corpses.size()
	var s: ServerMonster = _brood(k)[0]
	tw.gs.combat.damage_monster(p, s, s.hp + 100)
	assert_eq(p.xp, xp0, "a spawnling of the brood gives no experience")
	assert_eq(tw.gs.world.get_map(MAP).corpses.size(), corpses0, "and leaves no corpse")
	assert_false(p.bestiary.has("spawnling") and int(p.bestiary["spawnling"].get("kills", 0)) > 0, "nor a bestiary kill")

func test_the_brood_leaves_with_its_keeper() -> void:
	var pk := _keeper_fight()
	var p: ServerPlayer = pk[0]
	var k: ServerMonster = pk[1]
	assert_false(_brood(k).is_empty())
	tw.gs.combat.damage_monster(p, k, k.hp + 100)
	tw.advance(200)
	assert_true(_brood(k).is_empty(), "killed: her brood melts back into the mud")

func test_the_brood_leaves_when_she_goes_home() -> void:
	var pk := _keeper_fight()
	var p: ServerPlayer = pk[0]
	var k: ServerMonster = pk[1]
	assert_false(_brood(k).is_empty())
	tw.gs.world.change_map(p, "mirefen_verge", Vector2i(39, 6))       # the hunter leaves
	tw.advance(60000, 200)
	assert_true(_brood(k).is_empty(), "nobody to fight: the brood is gone")

# ---- the region ------------------------------------------------------------------------------
func test_every_swamp_map_spawns_its_creatures() -> void:
	var want := {"mirefen_verge": ["spawnling", "fen_spitter", "bog_lurker"], "rootwood_hollow": ["rootbound_shambler", "sporecap"],
		"peat_grottos": ["peat_crawler", "mirelight_wisp"], "peat_depths": ["venomtongue_toad", "brood_keeper"],
		"sunken_galleries": ["drowned_sentry", "drowned_chanter"], "drowned_crypts": ["drowned_sentry", "venomtongue_toad"],
		"blighted_ruins": ["blightroot_colossus", "drowned_chanter"]}
	var t2 := TestWorld.make()
	for mid in want:
		var seen := {}
		for c in t2.gs.world.get_map(mid).creatures.values():
			if c is ServerMonster:
				seen[c.def.id] = true
		for m in want[mid]:
			assert_true(seen.has(m), "%s: %s spawned" % [mid, m])

func test_lures_follow_and_never_reach_the_camp() -> void:
	var t2 := TestWorld.make()
	var m := t2.gs.world.get_map("mirefen_verge")
	assert_false(m.def.chase.is_empty(), "the Verge has a pursuit profile for long lures")
	assert_true(int(m.def.chase["max_chase"]) >= 30)
	for x in range(33, 46):
		for y in range(2, 10):
			assert_true(m.monster_barred(Vector2i(x, y)), "the wardens' camp (%d,%d) is closed to monsters" % [x, y])
