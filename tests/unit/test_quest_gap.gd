extends TestCase
## Levels 12 to 19 (launch review 2026-10-22, suggestion 6): there is a quest to take at every
## level of the gap between The Stone in the Sand (11) and the Orc Fortress (20), and the main
## story goes on past the paused Wyrm step, pointing at Captain Brannoc.

var tw: TestWorld

func before_each() -> void:
	tw = TestWorld.make()

func _done(p: ServerPlayer, ids: Array) -> void:
	for id in ids:
		p.quests[id] = {"state": "done", "progress": {}, "done_at": tw.gs.unix_time(), "times": 1}

const STORY := ["awakening", "unknown_world", "echoes_of_corruption", "first_threads", "loose_threads_1",
	"loose_threads_2", "loose_threads_3", "loose_threads_4", "loose_threads_5", "loose_threads_6"]

func test_every_level_of_the_gap_has_a_new_quest() -> void:
	for lvl in range(12, 20):
		var p := tw.spawn_player("Gap%d" % lvl, "warrior", "town", Vector2i(-1, -1), lvl)
		p.quests.clear()
		_done(p, STORY)
		var open: Array = []
		for id in tw.gs.data.quests:
			var d: Defs.QuestDefinition = tw.gs.data.quests[id]
			if d.level_req >= 12 and d.level_req <= lvl and not d.id.begins_with("addon_") and tw.gs.quests.can_accept(p, d):
				open.append(d.id)
		assert_false(open.is_empty(), "level %d: a quest from the 12-19 range to take (%s)" % [lvl, open])

func test_the_story_goes_on_after_the_stone_in_the_sand() -> void:
	var p := tw.spawn_player("Hist", "warrior", "town", Vector2i(-1, -1), 14)
	p.quests.clear()
	_done(p, STORY)
	var d: Defs.QuestDefinition = tw.gs.data.quests["loose_threads_ice"]
	assert_eq(d.kind, "main", "it is the main story")
	assert_true(tw.gs.quests.can_accept(p, d), "Old Hesk gives it after The Stone in the Sand")
	var nx := tw.gs.quests.next_steps(p)
	assert_eq(str(nx["quests"][0]["id"]), "loose_threads_ice", "and it is the next step shown")
	assert_true(d.complete_text.contains("Brannoc"), "its end points at Captain Brannoc and the orcs")

func test_each_new_quest_has_its_giver_and_real_targets() -> void:
	var npcs: Dictionary = tw.gs.data.npcs
	for qid in ["hollow_halls", "ember_scales", "loose_threads_ice", "frost_and_stone", "caravan_road"]:
		var d: Defs.QuestDefinition = tw.gs.data.quests[qid]
		var giver: Defs.NpcDefinition = npcs.get(d.giver)
		assert_true(giver != null and giver.quests.has(qid), "%s is offered by %s" % [qid, d.giver])
		for o in d.objectives:
			if str(o.get("type", "")) == "kill":
				assert_true(tw.gs.data.monsters.has(str(o["monster"])), "%s: %s exists" % [qid, o["monster"]])
			elif str(o.get("type", "")) == "collect":
				assert_true(tw.gs.data.item(str(o["item"])) != null, "%s: %s exists" % [qid, o["item"]])

func test_whispers_in_the_fen_opens_where_the_verge_starts() -> void:
	assert_eq(tw.gs.data.quests["mire_whispers"].level_req, 18, "level 18 (D-089)")
