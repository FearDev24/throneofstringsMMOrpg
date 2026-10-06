extends TestCase
## Achievements (docs/ACHIEVEMENTS.md, D-065): every kind reads the right value, reaching one
## is saved with its date and points, and the counters behind them grow in play.

var tw: TestWorld

func before_each() -> void:
	tw = TestWorld.make()

func _a(id: String) -> Dictionary:
	for a in tw.gs.achievements.list:
		if str(a["id"]) == id:
			return a
	return {}

func test_data_is_sound() -> void:
	var gd := tw.gs.data
	var ids := {}
	for a in tw.gs.achievements.list:
		assert_false(ids.has(a["id"]), "unique id %s" % a["id"])
		ids[a["id"]] = true
		assert_gt(int(a.get("goal", 0)), 0, "%s has a goal" % a["id"])
		if a.has("monster"):
			assert_true(gd.monsters.has(str(a["monster"])), "%s: monster exists" % a["id"])

func test_kills_and_level_unlock_with_points() -> void:
	var p := tw.spawn_player("Achiever", "warrior", "greenwood", Vector2i(-1, -1), 19)
	tw.gs.achievements.check(p)
	assert_false(p.achievements.has("first_blood"))
	var m := tw.spawn_monster("rat", "greenwood", p.pos + Vector2i(1, 0))
	tw.gs.combat.damage_monster(p, m, m.hp + 99)
	tw.advance(3500)
	assert_true(p.achievements.has("first_blood"), "first kill")
	assert_eq(tw.gs.achievements.points(p), 5)
	tw.gs.experience.set_level(p, 20)
	tw.advance(3500)
	assert_true(p.achievements.has("level_20"), "level 20")
	var q := ServerPlayer.from_record(p.to_record())
	assert_true(q.achievements.has("level_20"), "saved")

func test_counters_grow_in_play() -> void:
	var p := tw.spawn_player("Counter", "warrior", "greenwood", Vector2i(-1, -1), 30)
	var m := tw.spawn_monster("orc", "greenwood", p.pos + Vector2i(1, 0))
	tw.gs.forge.make_furious(m)
	tw.gs.combat.damage_monster(p, m, m.hp + 999)
	assert_eq(int(p.stats.get("furious_kills", 0)), 1, "furious kills are counted")
	p.stats["max_tier"] = 10
	p.bank = 100000
	p.hunting["points"] = 100
	tw.gs.achievements.check(p)
	for id in ["weaver_1", "weaver_5", "weaver_10", "saver", "lodge_trapper", "lodge_master"]:
		assert_true(p.achievements.has(id), id)

func test_bosses_and_quests_kinds() -> void:
	var p := tw.spawn_player("Lord", "warrior", "town", Vector2i(-1, -1), 60)
	p.bosstiary = {"orc_chief": {"seen": true, "kills": 10}, "mire_matriarch": {"seen": true, "kills": 1},
		"hoarfrost_wyrm": {"seen": true, "kills": 1}}
	assert_eq(tw.gs.achievements.value(p, _a("lair_breaker")), 3)
	assert_eq(tw.gs.achievements.value(p, _a("chief_hunter")), 10)
	tw.send(p, {"t": Proto.C_ACH_GET})
	var msg = tw.last(p, Proto.S_ACH)
	assert_true(p.achievements.has("lair_breaker") and p.achievements.has("chief_hunter"))
	assert_gt(int(msg["points"]), 0)
	assert_eq(msg["list"].size(), tw.gs.achievements.list.size())
