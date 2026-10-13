extends TestCase

class FakeClient extends Node:
	const UI_PREFS := "user://test_mission_ui.cfg"
	var state := ClientState.new()
	var hud: GameHud
	var world = null
	var net = null
	var pc_layout := false
	var map_zoom := 1.0
	var world_view_px := Vector2i(640, 360)
	var sent: Array = []
	func send(m: Dictionary) -> void: sent.append(m)
	func zoom_map(_s: float) -> void: pass
	func set_hud_pref(_p: String, _never := false) -> void: pass

static func sample_state(s: ClientState) -> void:
	s.player_id = 1
	s.me = {"name": "Alda", "voc": "warrior", "level": 12, "hp": 280, "max_hp": 315, "mana": 60, "max_mana": 75}
	s.inv = {"items": [{"id": "health_potion", "count": 5}], "eq": {}, "gold": 100, "slots": 30}
	s.quests = [{"id": "echoes_of_corruption", "name": "Echoes of Corruption", "state": "active", "kind": "story", "description": "The Herald felt something wrong in the Greenwood.", "giver": "The Herald", "objectives": [{"text": "Kill Rat", "cur": 4, "need": 6}, {"text": "Kill Wolf", "cur": 1, "need": 2}]}]
	s.hunt = {"tasks": [{"id": "wolves", "name": "Wolves at the Gates", "active": true, "progress": 18, "kills": 60, "monsters": ["Wolf"]}]}
	s.chat_log = [{"ch": "local", "from": "Alda", "text": "Vamos para Greenwood?"}, {"ch": "system", "from": "", "text": "Welcome to Strings."}]

static func settle(node: Node) -> void:
	if node is Container: node.notification(Container.NOTIFICATION_SORT_CHILDREN)
	for child in node.get_children(): settle(child)

static func mission_button(node: Node, key: String) -> Button:
	if node is Button and node.get_meta("mission_key", "") == key: return node
	for child in node.get_children():
		var found := mission_button(child, key)
		if found: return found
	return null

func test_mission_selection_and_live_progress_in_both_layouts() -> void:
	var root: Window = Engine.get_main_loop().root
	var original := [root.size, root.content_scale_size, root.content_scale_factor]
	for pc in [false, true]:
		if FileAccess.file_exists(FakeClient.UI_PREFS): DirAccess.remove_absolute(ProjectSettings.globalize_path(FakeClient.UI_PREFS))
		root.size = Vector2i(1920, 1080) if pc else Vector2i(1280, 720)
		root.content_scale_size = root.size
		root.content_scale_factor = 1.0 if pc else 2.0
		var gc := FakeClient.new()
		gc.pc_layout = pc
		sample_state(gc.state)
		root.add_child(gc)
		UiKit.text_boost = 3 if pc else 0
		var hud := GameHud.new()
		hud.theme = UiKit.theme()
		hud.pc = pc
		gc.hud = hud
		root.add_child(hud)
		hud.setup(gc)
		hud.open_window("quests")
		var missions = hud.windows["quests"]
		var button := mission_button(missions, "quest:echoes_of_corruption")
		assert_true(button != null)
		button.pressed.emit()
		assert_true(hud.windows.has("tracker"))
		assert_true(hud.mission_tracking.has("quest:echoes_of_corruption"))
		missions.tab = "hunt"
		missions.refresh()
		button = mission_button(missions, "hunt:wolves")
		assert_true(button != null, "hunting tasks selectable inside missions")
		button.pressed.emit()
		assert_eq(hud.mission_tracking.visible_entries(gc.state).size(), 2)
		gc.state.hunt["tasks"][0]["progress"] = 19
		gc.state.changed.emit("hunt")
		assert_eq(hud.mission_tracking.visible_entries(gc.state)[1]["objectives"][0]["cur"], 19)
		for i in 4: settle(hud)
		hud._layout()
		assert_lt(missions.body.get_combined_minimum_size().x, missions.size.x, "cards fit without horizontal scrolling")
		var tracker = hud.windows["tracker"]
		mission_button(tracker, "hunt:wolves").pressed.emit()
		assert_false(hud.mission_tracking.has("hunt:wolves"))
		assert_true(hud.mission_tracking.has("quest:echoes_of_corruption"))
		if pc:
			hud.chat.collapse_button.pressed.emit()
			assert_false(hud.chat.log_label.visible)
			assert_true(hud.chat.input.visible, "chat input stays available")
			gc.state.chat_log.append({"ch": "local", "from": "Bela", "text": "Vamos!"})
			hud.chat._render()
			assert_true(hud.chat.tab_btns["chat"].text.ends_with(" *"), "collapsed chat preserves unread notification")
			hud.chat.collapse_button.pressed.emit()
			assert_true(hud.chat.log_label.visible)
			assert_false(hud.chat.tab_btns["chat"].text.ends_with(" *"))
		hud.free()
		gc.free()
	UiKit.text_boost = 0
	root.size = original[0]
	root.content_scale_size = original[1]
	root.content_scale_factor = original[2]
	DirAccess.remove_absolute(ProjectSettings.globalize_path(FakeClient.UI_PREFS))
