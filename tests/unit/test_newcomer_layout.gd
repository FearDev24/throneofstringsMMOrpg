extends TestCase
## Update 1.4A (D-083) on the real HUD: a brand-new character follows the story in the quest
## tracker and, on PC, starts without the empty Hunt Analyzer and with a bigger map; existing
## characters and saved choices are kept as they were; an NPC conversation closes when the
## player walks away.

## Stand-in for GameClient (what GameHud and its windows read from it).
class FakeClient extends Node:
	const UI_PREFS := "user://test_newcomer_ui_prefs.cfg"
	var state := ClientState.new()
	var hud: GameHud = null
	var world = null
	var net = null
	var pc_layout := true
	var map_zoom := 1.0
	var map_zoom_pref := 0.0
	var map_zoom_max := 1.5
	var zooms: Array = []
	var sent: Array = []
	func send(m: Dictionary) -> void:
		sent.append(m)
	func zoom_map(s: float) -> void:
		zooms.append(s)
	func set_hud_pref(_p: String, _never := false) -> void:
		pass

var gc: FakeClient
var hud: GameHud
var _scale_was := []

func before_each() -> void:
	var p := ProjectSettings.globalize_path(FakeClient.UI_PREFS)
	if FileAccess.file_exists(p):
		DirAccess.remove_absolute(p)

func _build(pc: bool, zoom_pref := 0.0) -> void:
	var root: Window = Engine.get_main_loop().root
	_scale_was = [root.content_scale_size, root.content_scale_factor, root.size]
	root.size = Vector2i(1366, 768) if pc else Vector2i(1600, 720)
	root.content_scale_size = root.size
	root.content_scale_factor = 1.0 if pc else 2.0
	gc = FakeClient.new()
	gc.pc_layout = pc
	gc.map_zoom_pref = zoom_pref
	gc.state.player_id = 1
	gc.state.me = {"name": "Newbie", "voc": "warrior", "level": 1, "hp": 150, "max_hp": 150, "mana": 20, "max_mana": 20}
	gc.state.entities[1] = {"id": 1, "k": "p", "x": 16, "y": 24}
	gc.state.inv = {"items": [], "eq": {}, "gold": 0, "slots": 30}
	root.add_child(gc)
	UiKit.text_boost = 4 if pc else 0
	hud = GameHud.new()
	hud.pc = pc
	gc.hud = hud
	root.add_child(hud)
	hud.setup(gc)

func _teardown() -> void:
	hud.free()
	gc.free()
	UiKit.text_boost = 0
	var root: Window = Engine.get_main_loop().root
	root.content_scale_size = _scale_was[0]
	root.content_scale_factor = _scale_was[1]
	root.size = _scale_was[2]
	DirAccess.remove_absolute(ProjectSettings.globalize_path(FakeClient.UI_PREFS))

func _quest(id: String, st: String, kind := "story") -> Dictionary:
	return {"id": id, "name": id, "kind": kind, "state": st, "giver": "The Herald", "complete": false,
		"objectives": [{"text": "something", "cur": 0, "need": 1}]}

## The quest log the server sends right after entering.
func _log(quests: Array) -> void:
	gc.state.quests = quests
	gc.state.changed.emit("quests")
	hud._first_quest_log()          # deferred in game (after the docked windows): run it now

func test_a_new_character_follows_the_story_without_the_analyzer_and_with_a_bigger_map() -> void:
	_build(true)
	assert_false(hud.windows.has("analyzer"), "nothing decided before the quest log")
	_log([_quest("awakening", "active")])
	assert_true(hud.windows.has("tracker"), "the tracker shows the first story quest")
	assert_true(hud.mission_tracking.has("quest:awakening"))
	assert_false(hud.windows.has("analyzer"), "no empty Hunt Analyzer for a newcomer")
	assert_eq(gc.zooms.size(), 1, "the map grows once, to the biggest size that keeps a column")
	# the next story quest is tracked as soon as it begins; side quests are not
	_log([_quest("awakening", "done"), _quest("unknown_world", "active"), _quest("rat_problem", "active", "side")])
	assert_true(hud.mission_tracking.has("quest:unknown_world"))
	assert_false(hud.mission_tracking.has("quest:rat_problem"), "only the story is followed")
	assert_eq(gc.zooms.size(), 1, "decided once per session")
	_teardown()

func test_existing_characters_keep_the_analyzer_and_their_map_size() -> void:
	_build(true)
	_log([_quest("awakening", "done"), _quest("unknown_world", "active")])
	assert_true(hud.windows.has("analyzer"), "a character past the first quest: as before")
	assert_false(hud.windows.has("tracker"), "no tracker forced on it")
	assert_false(hud.mission_tracking.has("quest:unknown_world"))
	assert_true(gc.zooms.is_empty(), "map size untouched")
	_teardown()
	# a newcomer on a client where the player already chose a map size keeps that size
	_build(true, 1.25)
	_log([_quest("awakening", "active")])
	assert_true(gc.zooms.is_empty(), "a chosen map size is kept")
	assert_false(hud.windows.has("analyzer"))
	_teardown()

func test_saved_tracking_choices_are_never_overridden() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("mission_tracking", "newbie", ["hunt:wolves"])
	cfg.save(FakeClient.UI_PREFS)
	_build(true)
	_log([_quest("awakening", "active")])
	assert_false(hud.mission_tracking.has("quest:awakening"), "the player's own choice stays")
	assert_eq(hud.mission_tracking.selected, ["hunt:wolves"])
	_teardown()

func test_untracking_a_story_quest_stops_following_the_story() -> void:
	_build(true)
	_log([_quest("awakening", "active")])
	hud.set_mission_tracked("quest:awakening", false)
	_log([_quest("awakening", "done"), _quest("unknown_world", "active")])
	assert_false(hud.mission_tracking.has("quest:unknown_world"), "the player turned it off")
	_teardown()
	# and the decision is remembered for the character in the next session
	_build(true)
	_log([_quest("unknown_world", "active")])
	assert_false(hud.mission_tracking.has("quest:unknown_world"))
	_teardown()

func test_mobile_newcomer_gets_the_tracker_too() -> void:
	_build(false)
	_log([_quest("awakening", "active")])
	assert_true(hud.windows.has("tracker"))
	assert_false(hud.windows.has("analyzer"))
	assert_true(gc.zooms.is_empty(), "the phone map size is not the PC zoom")
	_teardown()

func test_npc_conversation_closes_when_the_player_walks_away() -> void:
	_build(true)
	var herald: Defs.NpcDefinition = GameData.get_instance().npcs["herald"]
	gc.state.entities[50] = {"id": 50, "k": "n", "npc": "herald", "x": 17, "y": 22}
	gc.state.npc = {"npc": 50, "name": "The Herald", "text": "Another soul...", "topics": ["where am i?"]}
	gc.state.changed.emit("npc")
	var w = hud.windows.get("npc")
	assert_true(w != null, "conversation open")
	assert_false(w.gone(), "standing where the talk began")
	gc.state.entities[50]["x"] = 17 + herald.talk_range + 3
	assert_false(w.gone(), "the NPC stepping away while the player stands still keeps it")
	gc.state.entities[50]["x"] = 17
	gc.state.entities[1]["y"] = 22 + herald.talk_range          # moved, still in reach
	assert_false(w.gone(), "moving inside the talk range keeps it")
	gc.state.entities[1]["y"] = 22 + herald.talk_range + 1
	assert_true(w.gone(), "out of reach: it closes")
	gc.state.entities[1]["y"] = 23
	gc.state.entities.erase(50)
	assert_true(w.gone(), "the NPC out of sight: it closes")
	_teardown()
