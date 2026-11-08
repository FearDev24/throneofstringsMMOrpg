extends TestCase
## Update 1 (D-075): no level cap, the experience table at very high levels, the death penalty
## on the cubic table, and the recalibrated rewards (monsters, bosses, quests, tasks).

var tw: TestWorld

func before_each() -> void:
	tw = TestWorld.make()

# ---- the table, with no maximum ---------------------------------------------------------
func test_table_to_level_2000_and_the_step_formula() -> void:
	var d := tw.gs.data
	assert_false("max_level" in d.combat, "the level cap is gone from the configuration")
	var known := {199: 127439400, 200: 129389800, 201: 131360000, 500: 2058474800, 1000: 16566949800, 2000: 132933899800}
	for lv in known:
		assert_eq(d.xp_for_level(lv), int(known[lv]), "total experience for level %d" % lv)
	for lv in [1, 2, 8, 20, 30, 50, 75, 100, 150, 199, 200, 201, 500, 1000, 2000, 100000]:
		assert_eq(d.xp_to_next(lv), 50 * (lv * lv - 3 * lv + 4), "XP from %d to %d" % [lv, lv + 1])
	var prev := -1
	for lv in range(1, 2101):
		var x := d.xp_for_level(lv)
		assert_gt(x, prev, "the table grows at level %d" % lv)
		prev = x

func test_level_for_xp_at_any_level() -> void:
	var d := tw.gs.data
	for lv in [1, 2, 199, 200, 201, 500, 1000, 2000, 50000, 800000]:
		var x := d.xp_for_level(lv)
		assert_eq(d.level_for_xp(x), lv, "exactly level %d" % lv)
		if lv > 1:
			assert_eq(d.level_for_xp(x - 1), lv - 1, "one short of level %d" % lv)
		assert_eq(d.level_for_xp(x + d.xp_to_next(lv) - 1), lv, "the last point of level %d" % lv)

func test_numeric_limits_saturate_instead_of_wrapping() -> void:
	var d := tw.gs.data
	var top := GameData.TABLE_MAX_LEVEL
	assert_gt(d.xp_for_level(top), 0, "the last level of the table is still a positive integer")
	assert_lt(d.xp_for_level(top), GameData.XP_MAX, "and below the 64-bit maximum")
	assert_eq(d.xp_for_level(top + 1), GameData.XP_MAX, "beyond it the table saturates")
	assert_eq(d.level_for_xp(GameData.XP_MAX), top)
	var p := tw.spawn_player("Overflow", "warrior")
	p.xp = GameData.XP_MAX - 10
	tw.gs.experience.gain_xp(p, 1000)
	assert_eq(p.xp, GameData.XP_MAX, "experience never wraps around")

func test_levelling_past_200_keeps_giving_vitals() -> void:
	for voc in ["warrior", "archer", "mage", "cleric"]:
		var p := tw.spawn_player("Past" + voc.capitalize(), voc)
		tw.gs.experience.set_level(p, 199)
		var hp199 := p.max_hp
		var mp199 := p.max_mana
		tw.gs.experience.gain_xp(p, tw.gs.data.xp_for_level(201) - p.xp)
		assert_eq(p.level, 201, "%s: 199 -> 201 in one go" % voc)
		assert_eq(p.max_hp - hp199, 2 * p.voc.hp_per_level, "%s: HP for each level" % voc)
		assert_eq(p.max_mana - mp199, 2 * p.voc.mana_per_level, "%s: mana for each level" % voc)
		tw.gs.experience.gain_xp(p, tw.gs.data.xp_for_level(2000) - p.xp)
		assert_eq(p.level, 2000, "%s: level 2000" % voc)
		assert_eq(p.max_hp, p.voc.base_hp + 1999 * p.voc.hp_per_level)
		assert_eq(p.max_mana, p.voc.base_mana + 1999 * p.voc.mana_per_level)
	var g := tw.spawn_player("Gm")
	tw.gs.experience.set_level(g, 5000)
	assert_eq(g.level, 5000, "set_level has no cap either")

func test_high_levels_survive_saving_and_the_net_state() -> void:
	var p := tw.spawn_player("Elder", "mage")
	tw.gs.experience.set_level(p, 2000)
	p.xp_table = "tibia"
	tw.gs.persistence.save_character("Elder", p.to_record())
	var back := ServerPlayer.from_record(tw.gs.persistence.load_character("Elder"))
	assert_eq(back.level, 2000)
	assert_eq(back.xp, tw.gs.data.xp_for_level(2000), "the experience comes back exact from the JSON save")
	var st := p.self_state(tw.gs.data, tw.gs.now_ms)
	assert_eq(int(st["xp_next"]), tw.gs.data.xp_for_level(2001), "the client is told the next level's experience")
	assert_eq(int(st["level"]), 2000)

func test_saved_characters_keep_their_experience() -> void:
	# a record from before the table changed, far above the old cap
	var p := tw.spawn_player("Veteran")
	var rec := p.to_record()
	rec["xp"] = 140000000                   # above level 200 on the new table
	rec["level"] = 1600
	rec.erase("xp_table")
	tw.gs.player_sessions.logout(p, "logout")
	tw.gs.persistence.save_character("Veteran", rec)
	tw.gs.player_sessions.migrate_saved_levels()
	var r = tw.gs.persistence.load_character("Veteran")
	assert_eq(int(r["xp"]), 140000000, "experience untouched")
	assert_eq(int(r["level"]), tw.gs.data.level_for_xp(140000000))
	assert_gt(int(r["level"]), 200, "no cap at 200")

# ---- death -----------------------------------------------------------------------------
func _die(p: ServerPlayer) -> int:
	var xp0 := p.xp
	var orc := tw.spawn_monster("orc", p.map_id, p.pos + Vector2i(1, 0))
	tw.gs.combat.damage_player(p, p.hp, orc)
	return xp0 - p.xp

func test_death_penalty_by_level() -> void:
	var d := tw.gs.data
	for lv in [10, 25, 50, 100, 150, 200, 1000]:
		var p := tw.spawn_player("Mortal%d" % lv, "warrior", "greenwood", Vector2i(10, 31))
		tw.gs.experience.set_level(p, lv)
		p.xp += d.xp_to_next(lv) * 9 / 10          # 90% into the level
		var expect := mini(int(p.xp * 0.05), int(d.xp_to_next(lv) * 0.5))
		var lost := _die(p)
		assert_eq(lost, expect, "level %d: min(5%% of the total, half a level)" % lv)
		assert_lt(lost, d.xp_to_next(lv), "level %d: less than one level" % lv)
		assert_eq(p.level, lv, "level %d: 90%% into the level, a death does not drop it" % lv)

func test_death_can_drop_a_level_and_it_is_won_back() -> void:
	var d := tw.gs.data
	var p := tw.spawn_player("Unlucky", "mage", "greenwood", Vector2i(10, 31))
	tw.gs.experience.set_level(p, 120)              # just reached 120
	var lost := _die(p)
	assert_eq(lost, d.xp_to_next(120) / 2, "half a level at 120")
	assert_eq(p.level, 119, "back to 119")
	assert_eq(p.max_hp, p.voc.base_hp + 118 * p.voc.hp_per_level, "vitals follow the level down")
	tw.gs.experience.gain_xp(p, lost)
	assert_eq(p.level, 120, "and up again")

func test_early_deaths_cost_what_they_used_to() -> void:
	var p := tw.spawn_player("Rookie", "archer", "greenwood", Vector2i(10, 31))
	tw.gs.experience.set_level(p, 12)
	var expect := int(p.xp * 0.05)
	assert_eq(_die(p), expect, "below ~level 30 the 5% rule is the smaller one")

# ---- rewards ---------------------------------------------------------------------------
func test_monster_experience_is_sane() -> void:
	var d := tw.gs.data
	for m in d.monsters.values():
		assert_gt(m.xp, 0, "%s gives experience" % m.id)
		if not m.is_boss:
			# reward follows the effort: never more than 1 XP per HP for common creatures here
			assert_true(m.xp <= m.hp, "%s: XP within its health" % m.id)
	# a boss is worth far more than any creature of its own region: the creatures of its
	# dungeon (the lever map). Per region, not one cap for the world (D-131): a cap from the Orc
	# Chief held the level-58 forge thralls below the level-50 sentinels.
	for bid in ["orc_chief", "mire_matriarch", "hoarfrost_wyrm", "forgelord", "unspooler"]:
		var b: Defs.MonsterDefinition = d.monsters[bid]
		var strongest := 0
		var lever_map := str(tw.gs.bosses.by_id[bid]["lever_map"])
		for sd in d.maps[lever_map].spawns:
			strongest = maxi(strongest, d.monsters[sd.monster].xp)
		assert_gt(strongest, 0, "%s: its region has creatures" % bid)
		assert_gt(b.xp, strongest * 10, "%s: a boss is worth far more than any creature of its region" % bid)
		assert_lt(b.xp, d.xp_to_next(100), "%s: but less than one level at 100" % bid)
	assert_lt(d.monsters["orc_chief"].xp, d.monsters["mire_matriarch"].xp)
	assert_lt(d.monsters["mire_matriarch"].xp, d.monsters["hoarfrost_wyrm"].xp)
	assert_lt(d.monsters["hoarfrost_wyrm"].xp, d.monsters["unspooler"].xp)

func test_quest_rewards_are_bounded_fractions_of_a_level() -> void:
	var d := tw.gs.data
	for q in d.quests.values():
		var xp := int(q.rewards.get("xp", 0))
		if xp <= 0:
			continue
		var lv := maxi(q.level_req, 1)
		var span := d.xp_for_level(lv + 3) - d.xp_for_level(lv)
		assert_true(xp <= span * 3 / 2, "%s: at most 1.5x of the three levels from its level" % q.id)
		assert_true(xp * 10 >= span, "%s: still worth a tenth of them (quests stay relevant)" % q.id)

func test_tasks_are_a_quarter_of_their_kills() -> void:
	var d := tw.gs.data
	for t in tw.gs.hunting.cfg["tasks"]:
		if bool(t.get("furious", false)):
			continue
		var avg := 0.0
		for mid in t["monsters"]:
			avg += d.monsters[str(mid)].xp
		avg /= t["monsters"].size()
		var kills_xp := avg * int(t["kills"])
		assert_ge(int(t["xp"]), int(kills_xp * 0.2), "%s: at least ~20%% of the kills" % t["id"])
		assert_true(int(t["xp"]) <= int(kills_xp * 0.3) + 100, "%s: at most ~30%% of the kills" % t["id"])

func test_data_loads_and_validates() -> void:
	var errs := tw.gs.data.validate()
	assert_eq(errs, [], "GameData validates")
