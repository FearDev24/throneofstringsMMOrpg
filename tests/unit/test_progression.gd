extends TestCase
## Skills by use, training dummy, offline training, stamina, level.

var tw: TestWorld

func before_each() -> void:
	tw = TestWorld.make()
	tw.clear_monsters("greenwood")
	tw.gs.monster_ai.enabled = false

func test_skill_curve_exponential_and_vocation_rates() -> void:
	var gs := tw.gs
	var war: Defs.VocationDefinition = gs.data.vocations["warrior"]
	var mage: Defs.VocationDefinition = gs.data.vocations["mage"]
	var r10 := gs.skills.required_tries(war, "sword", 10)
	var r11 := gs.skills.required_tries(war, "sword", 11)
	var r20 := gs.skills.required_tries(war, "sword", 20)
	assert_near(r10, 50.0, 0.001, "base tries")
	assert_near(r11 / r10, 1.1, 0.0001, "warrior sword rate")
	assert_gt(r20 - gs.skills.required_tries(war, "sword", 19), r11 - r10, "grows exponentially")
	assert_gt(gs.skills.required_tries(mage, "sword", 15), gs.skills.required_tries(war, "sword", 15), "mage melee slower")
	assert_lt(gs.skills.required_tries(mage, "magic", 5), gs.skills.required_tries(war, "magic", 5), "mage magic faster")

func test_correct_skill_gains_and_wrong_does_not() -> void:
	var p := tw.spawn_player("Axeman", "warrior", "greenwood", Vector2i(10, 31), 20)
	tw.gs.inventory.add_item(p, "hand_axe", 1)
	tw.gs.equipment.equip(p, p.inventory.size() - 1)
	assert_eq(p.equipment["weapon"]["id"], "hand_axe")
	var sword0 := float(p.skills["sword"]["tries"])
	var axe0 := float(p.skills["axe"]["tries"])
	var orc := tw.spawn_monster("orc", "greenwood", Vector2i(11, 31))
	tw.send(p, {"t": Proto.C_TARGET, "id": orc.id})
	tw.advance(6100)
	assert_gt(float(p.skills["axe"]["tries"]) + p.skill_level("axe") * 1000, axe0 + 10 * 1000, "axe progressed")
	assert_eq(float(p.skills["sword"]["tries"]), sword0, "sword untouched")

func test_no_skill_for_invalid_targets() -> void:
	var p := tw.spawn_player("Spam", "warrior", "greenwood", Vector2i(10, 31))
	var t0 := float(p.skills["sword"]["tries"])
	for i in 30:
		tw.send(p, {"t": Proto.C_TARGET, "id": 424242})
	var rat := tw.spawn_monster("rat", "greenwood", Vector2i(20, 31))
	tw.send(p, {"t": Proto.C_FIGHT_MODE, "mode": "stand"})
	tw.send(p, {"t": Proto.C_TARGET, "id": rat.id})
	tw.advance(5000)
	assert_eq(float(p.skills["sword"]["tries"]), t0, "no tries when out of range / invalid")

func test_magic_level_from_valid_mana_only() -> void:
	var p := tw.spawn_player("Caster", "mage", "greenwood", Vector2i(10, 31), 3)
	var t0 := float(p.skills["magic"]["tries"])
	tw.send(p, {"t": Proto.C_CAST, "spell": "patch_up"})
	assert_near(float(p.skills["magic"]["tries"]) - t0, 6.0, 0.01, "mana spent counted")
	p.mana = 0
	tw.advance(4100)
	var t1 := float(p.skills["magic"]["tries"])
	p.mana = 0
	tw.send(p, {"t": Proto.C_CAST, "spell": "patch_up"})
	assert_eq(float(p.skills["magic"]["tries"]), t1, "no mana -> no progress")

func test_shielding_when_blocking_with_shield() -> void:
	tw.gs.monster_ai.enabled = true
	var p := tw.spawn_player("Tank", "warrior", "greenwood", Vector2i(10, 31))
	var t0 := float(p.skills["shielding"]["tries"])
	tw.spawn_monster("rat", "greenwood", Vector2i(11, 31))
	tw.advance(6500)
	assert_gt(float(p.skills["shielding"]["tries"]) + p.skill_level("shielding") * 1000, t0 + 10 * 1000, "shielding trained by defending")

func test_training_dummy_consumes_charges_and_cancels_on_move() -> void:
	var p := tw.spawn_player("Trainee", "warrior", "town", Vector2i(14, 28))
	tw.gs.inventory.add_item(p, "training_sword", 1)
	var idx := p.inventory.size() - 1
	var dummy: WorldEntities.WorldObject = null
	for o in tw.gs.world.objects.values():
		if o.type == "training_dummy" and o.pos == Vector2i(13, 27):
			dummy = o
	assert_true(dummy != null)
	var t0 := float(p.skills["sword"]["tries"])
	tw.send(p, {"t": Proto.C_TRAIN_START, "obj": dummy.id, "inv": idx})
	assert_false(p.training.is_empty(), "training started")
	tw.advance(6100)
	var st: Dictionary = p.inventory[idx]
	assert_eq(int(st["charges"]), 297, "3 ticks consumed 3 charges")
	assert_near(float(p.skills["sword"]["tries"]) - t0, 3.0, 0.001, "tries per tick")
	tw.send(p, {"t": Proto.C_MOVE, "d": Fe4rConst.Dir.DOWN})
	tw.advance(300)
	assert_true(p.training.is_empty(), "moving cancels training")
	tw.send(p, {"t": Proto.C_MOVE, "d": 0})

func test_training_ends_when_charges_run_out() -> void:
	var p := tw.spawn_player("Trainee2", "mage", "town", Vector2i(16, 29))
	tw.gs.inventory.add_item(p, "training_wand", 1, 2)
	var idx := p.inventory.size() - 1
	var dummy_id := 0
	for o in tw.gs.world.objects.values():
		if o.type == "training_dummy" and o.pos == Vector2i(15, 27):
			dummy_id = o.id
	var m0 := float(p.skills["magic"]["tries"])
	tw.send(p, {"t": Proto.C_TRAIN_START, "obj": dummy_id, "inv": idx})
	tw.advance(5000)
	assert_true(p.training.is_empty(), "training ended")
	assert_eq(tw.gs.inventory.count_item(p, "training_wand"), 0, "used-up item removed")
	assert_near(float(p.skills["magic"]["tries"]) - m0, 24.0, 0.01, "wand trains magic via mana-equivalent")

func test_training_cancelled_by_spell() -> void:
	var p := tw.spawn_player("Trainee3", "warrior", "town", Vector2i(14, 28), 3)
	tw.gs.inventory.add_item(p, "training_shield", 1)
	var dummy_id := 0
	for o in tw.gs.world.objects.values():
		if o.type == "training_dummy" and o.pos == Vector2i(13, 27):
			dummy_id = o.id
	tw.send(p, {"t": Proto.C_TRAIN_START, "obj": dummy_id, "inv": p.inventory.size() - 1})
	assert_false(p.training.is_empty())
	p.mana = p.max_mana
	tw.send(p, {"t": Proto.C_CAST, "spell": "bruise_bane"})
	assert_true(p.training.is_empty(), "spell cancels training")

func test_offline_training_rules() -> void:
	var cfg := tw.gs.data.training
	assert_eq(OfflineTrainingService.trained_minutes(cfg, 9.0, 720.0), 0.0, "<10 min gives nothing")
	assert_eq(OfflineTrainingService.trained_minutes(cfg, 10.0, 720.0), 10.0)
	assert_eq(OfflineTrainingService.trained_minutes(cfg, 2000.0, 720.0), 720.0, "capped at 12 h")
	assert_eq(OfflineTrainingService.trained_minutes(cfg, 300.0, 100.0), 100.0, "limited by counter")

func test_offline_training_full_cycle_server_side() -> void:
	var p := tw.spawn_player("Sleeper", "warrior", "town", Vector2i(21, 32))
	var statue_id := 0
	for o in tw.gs.world.objects.values():
		if o.type == "training_statue":
			statue_id = o.id
	tw.make_premium(p)                     # the statue is a Premium benefit (D-104)
	var lvl0 := p.skill_level("sword")
	var sh0 := p.skill_level("shielding") * 100000.0 + float(p.skills["shielding"]["tries"])
	tw.send(p, {"t": Proto.C_OFFLINE_TRAIN, "obj": statue_id, "skill": "sword"})
	assert_false(tw.gs.world.players.has(p.id), "logged out")
	var rec: Dictionary = tw.gs.persistence.load_character("Sleeper")
	assert_eq(rec["offline_training"]["skill"], "sword")
	# 2 hours later
	tw.gs.unix_offset += 2 * 3600
	var p2 := ServerPlayer.from_record(rec)
	p2.voc = tw.gs.data.vocations["warrior"]
	tw.gs.skills.ensure_skills(p2)
	var rep := tw.gs.offline_training.apply_on_login(p2)
	assert_eq(int(rep["trained_min"]), 120)
	assert_gt(p2.skill_level("sword"), lvl0, "sword advanced")
	assert_gt(p2.skill_level("shielding") * 100000.0 + float(p2.skills["shielding"]["tries"]), sh0, "shielding share")
	assert_near(float(p2.offline_training["minutes_available"]), 600.0, 0.5, "counter consumed")
	assert_eq(p2.offline_training["skill"], "", "cleared")

func test_offline_training_too_short() -> void:
	var p := tw.spawn_player("Napper", "mage", "town", Vector2i(21, 32))
	var statue_id := 0
	for o in tw.gs.world.objects.values():
		if o.type == "training_statue": statue_id = o.id
	tw.make_premium(p)
	tw.send(p, {"t": Proto.C_OFFLINE_TRAIN, "obj": statue_id, "skill": "magic"})
	tw.gs.unix_offset += 5 * 60
	var p2 := ServerPlayer.from_record(tw.gs.persistence.load_character("Napper"))
	p2.voc = tw.gs.data.vocations["mage"]
	var m0 := float(p2.skills["magic"]["tries"])
	var rep := tw.gs.offline_training.apply_on_login(p2)
	assert_true(rep["too_short"])
	assert_eq(float(p2.skills["magic"]["tries"]), m0, "no progress under 10 minutes")

func test_offline_training_rejects_client_skill_hacks() -> void:
	var p := tw.spawn_player("Hacker", "warrior", "town", Vector2i(21, 32))
	tw.make_premium(p)
	var statue_id := 0
	for o in tw.gs.world.objects.values():
		if o.type == "training_statue": statue_id = o.id
	tw.send(p, {"t": Proto.C_OFFLINE_TRAIN, "obj": statue_id, "skill": "level"})
	assert_true(tw.gs.world.players.has(p.id), "invalid skill refused")
	var far := tw.spawn_player("Far", "warrior", "town", Vector2i(17, 12))
	tw.make_premium(far)
	tw.send(far, {"t": Proto.C_OFFLINE_TRAIN, "obj": statue_id, "skill": "sword"})
	assert_true(tw.gs.world.players.has(far.id), "must stand next to the statue")

func test_stamina_multipliers_and_regen() -> void:
	var c := tw.gs.data.stamina
	var p := tw.spawn_player("Stam", "warrior")
	p.stamina_minutes = 2450
	assert_eq(tw.gs.stamina.xp_multiplier(p), 1.0, "rested without Premium: no bonus (D-104)")
	tw.make_premium(p)
	assert_eq(tw.gs.stamina.xp_multiplier(p), 1.5, "rested with Premium: +50%")
	p.stamina_minutes = 2400
	assert_eq(tw.gs.stamina.xp_multiplier(p), 1.0, "the bonus is only the first 2 hours (above 40 h)")
	p.stamina_minutes = 1000
	assert_eq(tw.gs.stamina.xp_multiplier(p), 1.0, "normal")
	p.stamina_minutes = 800
	assert_eq(tw.gs.stamina.xp_multiplier(p), 0.5, "low")
	p.stamina_minutes = 0
	assert_eq(tw.gs.stamina.xp_multiplier(p), 0.0, "empty -> no xp")
	assert_eq(StaminaService.regen(c, 1000.0, 9.0), 1000.0, "no regen before 10 min")
	assert_near(StaminaService.regen(c, 1000.0, 40.0), 1010.0, 0.001, "1 per 3 min")
	assert_near(StaminaService.regen(c, 2400.0, 70.0), 2410.0, 0.001, "1 per 6 min above 40 h")
	assert_eq(StaminaService.regen(c, 100.0, 100000.0), 2520.0, "capped")

func test_offline_training_is_premium_and_trains_5_percent_more() -> void:
	var statue_id := 0
	for o in tw.gs.world.objects.values():
		if o.type == "training_statue": statue_id = o.id
	var free := tw.spawn_player("Freebie", "warrior", "town", Vector2i(21, 32))
	tw.send(free, {"t": Proto.C_OFFLINE_TRAIN, "obj": statue_id, "skill": "sword"})
	assert_true(tw.gs.world.players.has(free.id), "without Premium: refused, still online")
	assert_eq(str(free.offline_training.get("skill", "")), "", "nothing started")
	# the same 2 hours, with and without the Premium flag kept from the start
	var tries := {}
	for prem in [false, true]:
		var q := tw.spawn_player("Trainer%s" % str(prem), "warrior", "town", Vector2i(21, 32))
		q.offline_training = {"skill": "sword", "started_at": tw.gs.unix_time() - 7200, "minutes_available": 720.0,
			"counter_updated_at": tw.gs.unix_time() - 7200, "premium": prem}
		var lv0 := q.skill_level("sword")
		tw.gs.offline_training.apply_on_login(q)
		# every try gained: the levels climbed plus what is left in the current one
		var total := float(q.skills["sword"]["tries"])
		for l in range(lv0, q.skill_level("sword")):
			total += tw.gs.skills.required_tries(q.voc, "sword", l)
		tries[prem] = total
		assert_false(q.offline_training.has("premium"), "the flag is cleared")
	assert_gt(float(tries[false]), 0.0, "trained without the flag")
	assert_near(float(tries[true]) / float(tries[false]), 1.05, 0.001, "Premium trains 5% more")

func test_stamina_drains_while_hunting() -> void:
	var p := tw.spawn_player("Drain", "warrior", "greenwood", Vector2i(10, 31))
	var s0 := p.stamina_minutes
	for i in 4:
		tw.gs.combat.mark_battle(p)
		tw.advance(30000, 500)
	assert_near(p.stamina_minutes, s0 - 2.0, 0.001, "2 minutes of hunting drain 2 stamina minutes")

func test_level_up_increases_vitals() -> void:
	var p := tw.spawn_player("Grower", "warrior")
	var hp0 := p.max_hp
	tw.gs.experience.gain_xp(p, tw.gs.data.xp_for_level(3))
	assert_eq(p.level, 3)
	assert_eq(p.max_hp, hp0 + 2 * 15)

func test_training_gear_follows_the_vocation() -> void:
	var gd := tw.gs.data
	for pair in [["warrior", "training_sword", true], ["warrior", "training_wand", false], ["archer", "training_bow", true],
			["archer", "training_wand", true], ["archer", "training_axe", false], ["mage", "training_wand", true],
			["mage", "training_bow", false], ["cleric", "training_wand", true], ["cleric", "training_club", false],
			["warrior", "training_shield", true], ["archer", "training_shield", false], ["mage", "training_shield", false]]:
		assert_eq(gd.item(pair[1]).allowed_for(pair[0]), pair[2], "%s / %s" % [pair[0], pair[1]])
	# the server refuses to start training with another vocation's gear
	var p := tw.spawn_player("Mage Trainee", "mage", "town", Vector2i(-1, -1), 8)
	tw.gs.inventory.add_item(p, "training_sword", 1)
	var dummy: WorldEntities.WorldObject = null
	for o in tw.gs.world.objects.values():
		if o.type == "training_dummy" and o.map_id == "town":
			dummy = o
	tw.gs.world.change_map(p, "town", dummy.pos + Vector2i(1, 0))
	tw.gs.training.start(p, dummy.id, 0)
	assert_true(p.training.is_empty(), "a mage cannot train with a sword")
