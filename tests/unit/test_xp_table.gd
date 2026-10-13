extends TestCase
## The Tibia experience table (D-073) and moving saved characters onto it: the experience
## stays, the level becomes the one that experience reaches.

var tw: TestWorld

func before_each() -> void:
	tw = TestWorld.make()

func test_known_values() -> void:
	var d := tw.gs.data
	assert_eq(d.combat.xp_curve, "tibia")
	assert_eq(d.xp_for_level(2), 100)
	assert_eq(d.xp_for_level(8), 4200)
	assert_eq(d.xp_for_level(20), 98800)
	assert_eq(d.xp_for_level(50), 1847300)
	assert_eq(d.xp_for_level(100), 15694800)

func test_level_for_xp_is_the_inverse() -> void:
	var d := tw.gs.data
	assert_eq(d.level_for_xp(0), 1)
	assert_eq(d.level_for_xp(99), 1)
	assert_eq(d.level_for_xp(100), 2)
	for l in [5, 17, 35, 80]:
		assert_eq(d.level_for_xp(d.xp_for_level(l)), l, "exactly level %d" % l)
		assert_eq(d.level_for_xp(d.xp_for_level(l) - 1), l - 1, "one short of level %d" % l)

func _old_record(name: String, level: int, xp: int) -> void:
	var p := tw.spawn_player(name)
	var rec := p.to_record()
	rec["level"] = level
	rec["xp"] = xp
	rec.erase("xp_table")                   # saved before the table changed
	tw.gs.player_sessions.logout(p, "logout")
	tw.gs.persistence.save_character(name, rec)

func test_saved_characters_move_at_server_start() -> void:
	_old_record("Oldtimer", 99, 480200)     # level 99 on the old 50*(L-1)^2 curve
	var moved := tw.gs.player_sessions.migrate_saved_levels()
	assert_ge(moved, 1)
	var r = tw.gs.persistence.load_character("Oldtimer")
	assert_eq(int(r["xp"]), 480200, "the experience is kept")
	assert_eq(int(r["level"]), tw.gs.data.level_for_xp(480200), "the level follows it")
	assert_eq(int(r["level"]), 32)
	assert_eq(str(r["xp_table"]), "tibia")
	assert_eq(tw.gs.player_sessions.migrate_saved_levels(), 0, "only once")

func test_new_records_are_on_the_table() -> void:
	var p := tw.spawn_player("Fresh")
	p.xp_table = tw.gs.data.combat.xp_curve
	assert_eq(str(p.to_record()["xp_table"]), "tibia")
	assert_eq(ServerPlayer.from_record(p.to_record()).xp_table, "tibia")
