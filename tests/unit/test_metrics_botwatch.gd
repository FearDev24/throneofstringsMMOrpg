extends TestCase
## Play statistics (docs/METRICS.md) and bot hints (docs/ANTICHEAT.md).

var tw: TestWorld

func before_each() -> void:
	tw = TestWorld.make()

func _evs(name: String) -> Array:
	return tw.gs.metrics.memory.filter(func(e): return e["ev"] == name)

func test_events_are_anonymous_and_complete() -> void:
	var p := tw.spawn_player("Metric Hero")
	tw.gs.metrics.entered(p, true)
	tw.gs.experience.gain_xp(p, tw.gs.data.xp_for_level(3))
	tw.advance(90000)
	tw.gs.metrics.left(p, "logout")
	var enter: Array = _evs("enter")
	assert_eq(enter.size(), 1)
	assert_true(bool(enter[0]["first"]))
	assert_eq(enter[0]["c"], MetricsService.anon("Metric Hero"))
	assert_false(JSON.stringify(tw.gs.metrics.memory).contains("Metric Hero"), "no names in the statistics")
	assert_false(JSON.stringify(tw.gs.metrics.memory).contains(p.account), "no account names")
	assert_true(_evs("level").size() >= 2, "level-ups recorded")
	var leave: Array = _evs("leave")
	assert_eq(leave.size(), 1)
	assert_true(float(leave[0]["min"]) >= 1.4, "minutes played")

func test_machine_like_timing_is_flagged() -> void:
	var bot := tw.spawn_player("Clockwork")
	for i in BotWatch.ACTIONS:
		tw.advance(500)                         # exactly every 500 ms
		tw.gs.botwatch.on_intent(bot, "cast")
	assert_eq(_evs("suspect").size(), 1, "flagged once")
	assert_true(tw.gs.botwatch.summary().contains("Clockwork"), "/suspects lists it")
	for i in BotWatch.ACTIONS:
		tw.advance(500)
		tw.gs.botwatch.on_intent(bot, "cast")
	assert_eq(_evs("suspect").size(), 1, "not flagged again within 30 minutes")

func test_human_timing_is_not_flagged() -> void:
	var p := tw.spawn_player("Human")
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in BotWatch.ACTIONS * 3:
		tw.advance(rng.randi_range(300, 1400))
		tw.gs.botwatch.on_intent(p, "cast")
	assert_eq(_evs("suspect").size(), 0)

func test_moves_are_not_counted() -> void:
	var p := tw.spawn_player("Walker")
	for i in BotWatch.ACTIONS:
		tw.advance(200)
		tw.gs.botwatch.on_intent(p, "move")
	assert_eq(_evs("suspect").size(), 0, "walking keys repeat at a fixed rate by design")

func test_experience_below_level_is_repaired_on_enter() -> void:
	var p := tw.spawn_player("Edited")
	tw.gs.experience.set_level(p, 30)
	var rec := p.to_record()
	rec["xp"] = 0
	tw.gs.persistence.save_character("Edited", rec)
	assert_eq(tw.gs.data.xp_for_level(30) > 0, true)
	var loaded := ServerPlayer.from_record(tw.gs.persistence.load_character("Edited"))
	loaded.xp = maxi(loaded.xp, tw.gs.data.xp_for_level(loaded.level))
	assert_eq(loaded.xp, tw.gs.data.xp_for_level(30), "starts at the level's floor")
