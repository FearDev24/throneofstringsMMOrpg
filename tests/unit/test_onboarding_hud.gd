extends TestCase
## Tutorial hints on the real HUD (docs/ONBOARDING.md): every anchor a tutorial step, the
## finish card or a first-time tip points at exists on screen in BOTH layouts (Mobile and
## PC), the Menu entries are found once the Menu is open, the practice item is found in an
## open backpack, and first-time tips are shown once and reported to the server.

## Stand-in for GameClient: what GameHud, its windows and TutorialHud read from it.
class FakeClient extends Node:
	const UI_PREFS := "user://test_onboarding_ui_prefs.cfg"
	var state := ClientState.new()
	var hud: GameHud = null
	var world = null
	var net = null
	var pc_layout := false
	var map_zoom := 1.0
	var sent: Array = []
	func send(m: Dictionary) -> void:
		sent.append(m)
	func zoom_map(_s: float) -> void:
		pass
	func set_hud_pref(_p: String, _never := false) -> void:
		pass

## Windows GameHud.open_window knows (the ones a hint may point into).
const WINDOW_IDS := ["menu", "inventory", "backpack", "corpse", "npc", "bestiary", "codex", "party", "spellbook"]

var gc: FakeClient
var hud: GameHud
var tut: TutorialHud
var _scale_was := []

## The screen GameClient._apply_scale sets up: a 1280x720 phone at 2x (640x360 of UI),
## a 1920x1080 PC window at 1x.
func _screen(pc: bool) -> void:
	var root: Window = Engine.get_main_loop().root
	_scale_was = [root.content_scale_size, root.content_scale_factor, root.size]
	root.size = Vector2i(1920, 1080) if pc else Vector2i(1280, 720)
	root.content_scale_size = root.size
	root.content_scale_factor = 1.0 if pc else 2.0

func _build(pc: bool) -> void:
	var root: Window = Engine.get_main_loop().root
	_screen(pc)
	gc = FakeClient.new()
	gc.pc_layout = pc
	gc.state.player_id = 1
	gc.state.me = {"name": "Hinter", "voc": "warrior", "level": 1, "hp": 150, "max_hp": 150, "mana": 20, "max_mana": 20}
	gc.state.inv = {"items": [{"id": "health_potion", "count": 5}, {"id": "recruit_cap", "count": 1}], "eq": {}, "gold": 0, "slots": 30}
	gc.state.tutorial = {"step": "move", "index": 0, "count": Onboarding.steps().size(), "done": false, "skipped": false, "tips": []}
	root.add_child(gc)
	UiKit.text_boost = 3 if pc else 0
	hud = GameHud.new()
	hud.pc = pc
	gc.hud = hud
	root.add_child(hud)
	hud.setup(gc)
	tut = TutorialHud.new()
	hud.add_child(tut)
	tut.setup(gc)
	_settle()

## Lays out every container now (the test runs inside one frame, before the deferred sorts).
func _settle() -> void:
	hud._layout()
	for i in 3:
		_sort(hud)
	hud._layout()

func _sort(n: Node) -> void:
	if n is Container:
		n.notification(Container.NOTIFICATION_SORT_CHILDREN)
	for c in n.get_children():
		_sort(c)

func _teardown() -> void:
	hud.free()
	gc.free()
	UiKit.text_boost = 0
	var root: Window = Engine.get_main_loop().root
	root.content_scale_size = _scale_was[0]
	root.content_scale_factor = _scale_was[1]
	root.size = _scale_was[2]

func _all_specs(pc: bool) -> Array:
	var out: Array = []
	for s in Onboarding.steps():
		out.append_array(Onboarding.anchors(s, pc))
	out.append_array(Onboarding.anchors(Onboarding.data().get("finish", {}), pc))
	for id in Onboarding.tip_ids():
		out.append_array(Onboarding.anchors(Onboarding.tip(id), pc))
	return out

func _check_layout(pc: bool) -> void:
	var name := "PC" if pc else "mobile"
	_build(pc)
	var screen := hud.get_viewport_rect()
	var assert_vs := hud.get_viewport_rect().size
	assert_eq(assert_vs, Vector2(1920, 1080) if pc else Vector2(640, 360), "%s: the game's screen" % name)
	for spec in _all_specs(pc):
		var alts: Array = str(spec).split("|")
		# HUD controls are always there; window anchors (win/wbtn/item) need that window
		# open and map anchors a creature nearby: check what they name exists instead
		var fixed := alts.any(func(a): return HintAnchors.kind(a) in ["joystick", "btn", "slot", "menu"])
		if not fixed:
			for a in alts:
				var arg := str(a).get_slice(":", 1)
				match HintAnchors.kind(a):
					"npc": assert_true(GameData.get_instance().npcs.has(arg), "%s: npc %s exists" % [name, arg])
					"monster": assert_true(GameData.get_instance().monsters.has(arg), "%s: monster %s exists" % [name, arg])
					"item": assert_true(GameData.get_instance().items.has(arg), "%s: item %s exists" % [name, arg])
					"win", "wbtn": assert_true(arg in WINDOW_IDS, "%s: window %s exists" % [name, arg])
			continue
		var r := HintAnchors.resolve(hud, spec)
		assert_false(r.is_empty(), "%s HUD: anchor '%s' is on screen" % [name, spec])
		if not r.is_empty():
			var rect: Rect2 = r["rect"]
			assert_true(screen.encloses(rect), "%s HUD: '%s' inside the screen (%s)" % [name, spec, rect])
	_teardown()

func test_every_hint_anchor_exists_in_the_mobile_hud() -> void:
	_check_layout(false)

func test_every_hint_anchor_exists_in_the_pc_hud() -> void:
	_check_layout(true)

func test_menu_and_backpack_anchors_follow_the_open_windows() -> void:
	# mobile: MENU first; once the Menu is open, the entry itself
	_build(false)
	var closed := HintAnchors.resolve(hud, "menu:bestiary")
	assert_eq(closed.get("rect"), HintAnchors.rect(hud, "btn:menu"), "menu closed: points at MENU")
	hud.open_window("menu")
	_settle()
	var open := HintAnchors.resolve(hud, "menu:bestiary")
	assert_false(open.is_empty(), "menu open: Bestiary entry found")
	assert_ne(open.get("rect"), HintAnchors.rect(hud, "btn:menu"), "menu open: not the MENU button any more")
	hud.close_window(hud.windows["menu"])
	hud.open_window("inventory")
	_settle()
	var cap := HintAnchors.resolve(hud, "wbtn:inventory:Equip|item:recruit_cap|menu:inventory")
	assert_eq(str(cap.get("id", "")), "item:recruit_cap", "the cap in the open inventory")
	_teardown()
	# PC: the backpack is docked; the menu grid has a button per window, Help included
	_build(true)
	for w in ["bestiary", "codex", "spellbook", "party", "backpack"]:
		assert_true(HintAnchors.rect(hud, "menu:" + w).has_area(), "PC menu button for %s" % w)
	assert_true(HintAnchors.rect(hud, "slot:attack").has_area(), "PC attack hotkey slot")
	hud.open_window("backpack")
	_settle()
	assert_eq(str(HintAnchors.resolve(hud, "wbtn:backpack:Equip|item:recruit_cap|menu:backpack").get("id", "")), "item:recruit_cap", "the cap in the PC backpack")
	_teardown()

func test_first_time_tips_show_once_and_are_saved_on_the_server() -> void:
	_build(false)
	tut.show_tip("low_hp")
	assert_true(tut.tip_card.visible, "tip shown")
	var reports: Array = gc.sent.filter(func(m): return m["t"] == Proto.C_TUTORIAL and m["op"] == "tip")
	assert_eq(reports.size(), 1, "reported as read")
	assert_eq(str(reports[0]["id"]), "low_hp")
	tut.show_tip("low_hp")
	assert_eq(gc.sent.filter(func(m): return m["t"] == Proto.C_TUTORIAL).size(), 1, "never twice")
	# dying replaces the low-health tip; other tips queue behind the one on screen
	tut.show_tip("death")
	assert_eq(tut.tip_title.text, str(Onboarding.tip("death")["title"]), "death replaces low health")
	tut.show_tip("rune")
	assert_eq(tut.tip_title.text, str(Onboarding.tip("death")["title"]), "rune waits")
	tut.close_tip()
	assert_eq(tut.tip_title.text, str(Onboarding.tip("rune")["title"]), "then the rune tip")
	# a tip the server already has as read never shows (e.g. a character from an old save)
	gc.state.tutorial["tips"] = ["level_up"]
	var n := gc.sent.size()
	tut.show_tip("level_up")
	assert_eq(gc.sent.size(), n, "already read on the server")
	# the step card shows the server's step, for this layout
	gc.state.tutorial = {"step": "loot", "index": 3, "count": 7, "done": false, "skipped": false, "tips": []}
	gc.state.changed.emit("tutorial")
	assert_true(tut.card.visible)
	assert_eq(tut.card_title.text, str(Onboarding.step("loot")["title"]))
	assert_eq(tut.card_text.text, Onboarding.text(Onboarding.step("loot"), false), "mobile wording")
	# Skip asks once more before telling the server
	tut._on_skip()
	assert_eq(gc.sent.filter(func(m): return m["t"] == Proto.C_TUTORIAL and m["op"] == "skip").size(), 0, "first press only arms it")
	tut._on_skip()
	assert_eq(gc.sent.filter(func(m): return m["t"] == Proto.C_TUTORIAL and m["op"] == "skip").size(), 1, "second press skips")
	_teardown()

func test_name_rules_match_the_server() -> void:
	var tw := TestWorld.make()
	var s := 900
	tw.gs.on_connect(s, "test")
	tw.gs.handle_message(s, {"t": Proto.C_HELLO, "v": Proto.VERSION})
	tw.gs.handle_message(s, {"t": Proto.C_REGISTER, "account": "namer", "password": "secret123"})
	tw.gs.handle_message(s, {"t": Proto.C_LOGIN, "account": "namer", "password": "secret123"})
	for nm in ["Ro", "Rowan", "sir  rowan", "R2d2", " Ann ", "Abcdefghijklmnopq", "Mary Ann", "Mary-Ann", "Zed"]:
		var client_ok := Screens.CharacterScreen.name_problem(nm) == ""
		var before: int = (tw.sent.get(s, []) as Array).size()
		tw.gs.handle_message(s, {"t": Proto.C_CREATE_CHAR, "name": nm, "vocation": "mage"})
		var reply: Dictionary = tw.sent[s][tw.sent[s].size() - 1]
		var server_ok: bool = reply["t"] == Proto.S_CHAR_LIST
		assert_true(tw.sent[s].size() > before, "server answered for '%s'" % nm)
		assert_eq(client_ok, server_ok, "client and server agree on '%s'" % nm)
		if server_ok:
			assert_eq(str(reply["created"]), Screens.CharacterScreen.final_name(nm), "the name shown before creating is the saved one")
