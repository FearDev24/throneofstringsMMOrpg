extends TestCase
## Every dungeon object type the server handles can be used from the real HUD (a tap / the USE
## button), not only through the network message. The Sanctum's gather, brew, valve and gauge
## objects (Update 3.0, D-089) were missing from the HUD's list, so its purification and sluice
## puzzles could not be played (found by the 3.1 review, D-090). The list of types is read from
## DungeonService itself, so a future type is covered too.

class FakeClient extends Node:
	const UI_PREFS := "user://test_object_use_ui_prefs.cfg"
	var state := ClientState.new()
	var hud: GameHud = null
	var world = null
	var net = null
	var pc_layout := true
	var map_zoom := 1.0
	var map_zoom_pref := 1.0
	var map_zoom_max := 1.0
	var sent: Array = []
	func send(m: Dictionary) -> void:
		sent.append(m)
	func zoom_map(_s: float) -> void:
		pass
	func set_hud_pref(_p: String, _never := false) -> void:
		pass

var gc: FakeClient
var hud: GameHud
var _scale_was := []

func _build() -> void:
	var root: Window = Engine.get_main_loop().root
	_scale_was = [root.content_scale_size, root.content_scale_factor, root.size]
	root.size = Vector2i(1366, 768)
	root.content_scale_size = root.size
	root.content_scale_factor = 1.0
	gc = FakeClient.new()
	gc.state.player_id = 1
	gc.state.me = {"name": "Tester", "voc": "warrior", "level": 40, "hp": 400, "max_hp": 400, "mana": 60, "max_mana": 60}
	gc.state.entities[1] = {"id": 1, "k": "p", "x": 16, "y": 24}
	gc.state.inv = {"items": [], "eq": {}, "gold": 0, "slots": 30}
	root.add_child(gc)
	UiKit.text_boost = 4
	hud = GameHud.new()
	hud.pc = true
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
	var p := ProjectSettings.globalize_path(FakeClient.UI_PREFS)
	if FileAccess.file_exists(p):
		DirAccess.remove_absolute(p)

## The object types DungeonService.use() dispatches (read from its own source).
func _server_types() -> Array:
	var src := FileAccess.get_file_as_string("res://server/scripts/world/dungeon_service.gd")
	var body := src.substr(src.find("func use("))
	body = body.substr(0, body.find("\nfunc ", 5))
	var out: Array = []
	var re := RegEx.new()
	re.compile("\\n\\t\\t\"([a-z_]+)\": _")
	for m in re.search_all(body):
		out.append(m.get_string(1))
	return out

func test_every_dungeon_object_type_is_usable_from_the_hud() -> void:
	var types := _server_types()
	assert_true(types.has("valve") and types.has("gather") and types.has("brew") and types.has("gauge") and types.has("altar"),
		"the server's object types were read: %s" % [types])
	_build()
	var id := 50
	for t in types:
		id += 1
		var e := {"id": id, "k": "o", "x": 17, "y": 24, "obj": t, "n": "Thing"}
		gc.state.entities[id] = e
		gc.sent.clear()
		hud._interact(e)
		var uses := gc.sent.filter(func(m): return str(m.get("t", "")) == str(Proto.C_OBJECT_USE) and int(m.get("obj", 0)) == id)
		assert_eq(uses.size(), 1, "tapping a %s next to you uses it" % t)
	_teardown()

## What the Sanctum's objects answer reaches the player in Portuguese too (the texts the server
## really builds: a gathered item, a valve turned, a gauge read). Names of things stay in English.
func test_the_sanctum_objects_answer_in_portuguese() -> void:
	Lang.setup()
	Lang.set_language("pt_BR")
	assert_eq(Lang.t("You pick chalky snail shells out of the silt (2 Bog Snail Shell)"),
		"Você tira conchas calcárias de caracol do lodo (2 Bog Snail Shell)")
	assert_eq(Lang.t("Moon Sluice opens."), "Moon Sluice abre.")
	assert_eq(Lang.t("Root Sluice closes. The water drops, shudders, then rushes back. The Root must be the last turned."),
		"Root Sluice fecha. A água baixa, estremece e volta com tudo. A Raiz precisa ser a última a girar.")
	assert_eq(Lang.t("The water stands a hand below the top mark."), "A água está um palmo abaixo da marca mais alta.")
	assert_eq(Lang.t("The kiln is hot, but has nothing to burn. Still missing: 3 Bog Snail Shell."),
		"O forno está quente, mas não tem nada para queimar. Ainda falta: 3 Bog Snail Shell.")
	Lang.set_language("en")
