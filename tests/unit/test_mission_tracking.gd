extends TestCase

const PREFS := "user://test_mission_tracking.cfg"

func before_each() -> void:
	if FileAccess.file_exists(PREFS): DirAccess.remove_absolute(ProjectSettings.globalize_path(PREFS))

func test_tracking_is_opt_in_and_saved_per_character_without_overwriting_preferences() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("hud", "hide_chat", true)
	cfg.save(PREFS)
	var a := MissionTracking.new(PREFS, "Alda")
	assert_true(a.selected.is_empty())
	a.set_tracked("quest:wolves", true)
	a.set_tracked("quest:wolves", true)
	a.set_tracked("hunt:wolves", true)
	assert_eq(a.selected.size(), 2, "different sources, no duplicates")
	var b := MissionTracking.new(PREFS, "Other")
	assert_true(b.selected.is_empty(), "other character has its own choices")
	var reloaded := MissionTracking.new(PREFS, "ALDA")
	assert_true(reloaded.has("hunt:wolves"))
	reloaded.set_tracked("quest:wolves", false)
	assert_false(MissionTracking.new(PREFS, "alda").has("quest:wolves"))
	cfg.load(PREFS)
	assert_true(cfg.get_value("hud", "hide_chat", false), "other preferences preserved")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PREFS))

func test_tracking_updates_from_real_kills_and_removes_reported_tasks() -> void:
	var tw := TestWorld.make()
	var p := tw.spawn_player("Tracker", "warrior", "greenwood", Vector2i(10, 12), 10)
	p.hunting["active"] = {"wolves": 0}
	var s := ClientState.new()
	var tracker := MissionTracking.new(PREFS, "Tracker")
	tracker.set_tracked("hunt:wolves", true)
	tw.gs.hunting.send(p)
	s.apply(tw.last(p, Proto.S_HUNT))
	assert_eq(tracker.visible_entries(s)[0]["objectives"][0]["cur"], 0)
	var m := tw.spawn_monster("wolf", "greenwood", Vector2i(11, 12))
	tw.gs.combat.damage_monster(p, m, m.hp + 1, "physical", false)
	s.apply(tw.last(p, Proto.S_HUNT))
	assert_eq(tracker.visible_entries(s)[0]["objectives"][0]["cur"], 1, "server kill update is visible immediately")
	p.hunting["active"]["wolves"] = 60
	tw.gs.hunting.send(p)
	s.apply(tw.last(p, Proto.S_HUNT))
	assert_true(tracker.visible_entries(s)[0]["complete"], "finished task remains until report")
	p.hunting["active"].erase("wolves")
	tw.gs.hunting.send(p)
	s.apply(tw.last(p, Proto.S_HUNT))
	assert_true(tracker.visible_entries(s).is_empty(), "reported/cancelled task disappears")
	p.hunting["active"]["wolves"] = 0
	tw.gs.hunting.send(p)
	s.apply(tw.last(p, Proto.S_HUNT))
	assert_eq(tracker.visible_entries(s)[0]["objectives"][0]["cur"], 0, "repeat task starts with fresh progress")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PREFS))

func test_completed_quests_are_separate_and_deselection_hides_only_the_selected_entry() -> void:
	var s := ClientState.new()
	s.quests = [{"id": "one", "name": "One", "state": "active", "objectives": [{"text": "Kill Wolf", "cur": 2, "need": 10}]},
		{"id": "two", "name": "Two", "state": "done", "objectives": []}]
	var tracker := MissionTracking.new(PREFS, "Tester")
	tracker.set_tracked("quest:one", true)
	tracker.set_tracked("quest:two", true)
	assert_eq(tracker.visible_entries(s).size(), 1)
	assert_eq(MissionTracking.entries(s, true).size(), 1)
	tracker.set_tracked("quest:one", false)
	assert_true(tracker.visible_entries(s).is_empty())
	assert_eq(s.quests[0]["objectives"][0]["cur"], 2, "selection never modifies progress")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PREFS))
