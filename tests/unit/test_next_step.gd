extends TestCase
## "What now?" (QuestService.next_steps; metrics 2026-10-21: most new characters stop between
## levels 5 and 10): quests the character can take now, story first, with who gives them and
## where; the hunting task for its level; the level of the next quest when nothing is open.

var tw: TestWorld

func before_each() -> void:
	tw = TestWorld.make()

func _done(p: ServerPlayer, ids: Array) -> void:
	for id in ids:
		p.quests[id] = {"state": "done", "progress": {}, "done_at": tw.gs.unix_time(), "times": 1}

func test_a_new_character_is_pointed_at_the_story() -> void:
	var p := tw.spawn_player("Novo", "warrior", "town", Vector2i(-1, -1), 1)
	p.quests.clear()
	var nx := tw.gs.quests.next_steps(p)
	assert_false(nx["quests"].is_empty(), "something to do at level 1")
	assert_eq(str(nx["quests"][0]["id"]), "awakening", "the story comes first")
	assert_ne(str(nx["quests"][0]["npc"]), "", "who gives it")
	assert_ne(str(nx["quests"][0]["map"]), "", "and where they stand")
	assert_true(nx["quests"].size() <= 3, "at most three")

func test_only_quests_the_character_can_take() -> void:
	var p := tw.spawn_player("Seis", "warrior", "town", Vector2i(-1, -1), 6)
	p.quests.clear()
	_done(p, ["awakening", "unknown_world", "echoes_of_corruption", "first_threads"])
	var nx := tw.gs.quests.next_steps(p)
	for q in nx["quests"]:
		var d: Defs.QuestDefinition = tw.gs.data.quests[str(q["id"])]
		assert_true(tw.gs.quests.can_accept(p, d), "%s can be taken now" % q["id"])
		assert_true(d.level_req <= 6, "%s fits level 6" % q["id"])
		assert_ne(d.kind, "daily", "dailies are not the next step")

func test_the_hunting_task_fits_the_level() -> void:
	var p := tw.spawn_player("Caca", "warrior", "town", Vector2i(-1, -1), 12)
	var nx := tw.gs.quests.next_steps(p)
	assert_false(nx["hunt"].is_empty(), "a hunting task for level 12")
	var t: Dictionary = tw.gs.hunting.tasks[str(nx["hunt"]["id"])]
	var lv: Array = t["level"]
	assert_true(12 >= int(lv[0]) and (int(lv[1]) <= 0 or 12 <= int(lv[1])), "its level range holds 12")
	assert_false(bool(t.get("elite", false)), "never an elite hunt")

func test_nothing_open_says_when_the_next_quest_comes() -> void:
	var p := tw.spawn_player("Espera", "warrior", "town", Vector2i(-1, -1), 1)
	p.quests.clear()
	for q in tw.gs.data.quests.values():
		if q.level_req <= 1:
			_done(p, [q.id])
	var nx := tw.gs.quests.next_steps(p)
	if nx["quests"].is_empty():
		assert_true(int(nx["later"]) > 1, "the level of the next quest")
	tw.gs.quests.send_log(p)
	var m = tw.last(p, Proto.S_QUESTS)
	assert_true(m != null and m.has("next"), "the quest log carries the next step")
