extends Node
## Map editor (dev tool, PC only). Opens resources/maps/<id>.json, draws it with the game's
## own renderer (WorldView: borders, variants, wall faces, decor, roofs, torches and lights;
## EntityView for NPCs, objects and monsters) and saves it in the exact format the server
## loads. The document and its tools live in MapEditModel; this node is the UI around it.
## Guide: docs/MAP_EDITOR.md.
##
##   godot --path . res://editor/map_editor.tscn [-- --open=<map id>]
##   (also: the "Map Editor" button on the game's login screen, PC only)

const TS := 16
const ZOOMS := [0.25, 0.5, 0.75, 1.0, 1.5, 2.0, 3.0, 4.0, 6.0, 8.0]
const TEST_PORT := 7979
const TEST_DATA_DIR := "user://editor_test_data"
const TOP_H := 36
const LEFT_W := 330
const RIGHT_W := 262
const STATUS_H := 26

enum Tool { PAINT, RECT, FILL, LINE, ERASE, PICK, SELECT, PZ, SPAWN_POINT, PORTAL, PLACE, ROOF }
## tool -> [button label, shortcut key, hint shown in the status bar]
const TOOL_INFO := {
	Tool.PAINT: ["Paint", "B", "Paint: left button = left tile, right button = right tile."],
	Tool.RECT: ["Rect", "R", "Rectangle: drag to fill. Hold Shift for an outline only."],
	Tool.FILL: ["Fill", "F", "Fill: replaces the connected area of the same tile."],
	Tool.LINE: ["Line", "L", "Line: drag from start to end."],
	Tool.ERASE: ["Erase", "E", "Eraser: paints the right tile and removes NPCs, objects, portals and spawns under the brush."],
	Tool.PICK: ["Pick", "I", "Eyedropper: left = left tile, right = right tile."],
	Tool.SELECT: ["Select", "V", "Select: click a thing to edit it, drag to move it, Delete to remove it."],
	Tool.PZ: ["PZ", "Z", "Protection zone: left = make PZ, right = remove PZ (swaps to the twin tile)."],
	Tool.SPAWN_POINT: ["Start", "O", "Spawn point: click where players appear on this map."],
	Tool.PORTAL: ["Portal", "T", "Portal: click to place a portal to the target set in the Map tab."],
	Tool.PLACE: ["Place", "", "Place: click to put the chosen thing. Right click or Esc to stop."],
	Tool.ROOF: ["Roof", "", "Roof: drag over a house (walls included)."],
}
const SPECIAL_TILES := ["portal", "stairs", "ladder", "sewer_grate", "shrine", "wood_door", "door_sill",
	"fountain_base", "bridge", "rampart"]
const GROUPS := ["Ground", "Nature", "Water", "Walls", "Special", "Roofs"]
const SHORTCUTS := [
	["B R F L E I", "Paint, Rectangle, Fill, Line, Eraser, Eyedropper"],
	["V Z O T", "Select/move, Protection zone, Spawn point, Portal"],
	["1  2  3", "Brush size 1, 3, 5"],
	["Left / right button", "Use the left / right tile (right tile = eraser background)"],
	["Shift + Rectangle", "Outline only"],
	["Wheel", "Zoom at the cursor"],
	["Middle drag / Space + drag", "Pan"],
	["Home", "Fit the whole map"],
	["G C P M", "Toggle grid, collision, PZ and spawn-area overlays"],
	["Ctrl+Z / Ctrl+Y (Ctrl+Shift+Z)", "Undo / Redo (200 steps)"],
	["Ctrl+N  Ctrl+O  Ctrl+S", "New, Open, Save (Ctrl+Shift+S: Save as)"],
	["Delete", "Delete the selected thing"],
	["Esc", "Cancel / deselect / close a dialog"],
	["F5", "Test in game (saves, starts a local server and a client)"],
	["F1", "This help"],
]

var gd: GameData
var model: MapEditModel
var state: ClientState
var world: WorldView
var overlay: Node2D
var ui: CanvasLayer
var root: Control

var tool := Tool.PAINT
var prev_tool := Tool.PAINT
var brush := 1
var left_sym := "."
var right_sym := ":"
var place := {}                 # {kind, fields} for Tool.PLACE
var roof_style := "red"
var portal_map := "town"
var portal_pos := Vector2i.ZERO
var portal_tile := true
var spawn_count := 3
var spawn_radius := 3
var spawn_respawn := 60
var layers := {"grid": false, "collision": false, "pz": false, "spawns": true, "markers": true,
	"roofs": true, "lighting": true, "creatures": true}
var selection: Array = []       # [kind, index] or ["spawn_point", 0]
var hover := Vector2i(-1, -1)
var drag_button := 0            # mouse button of the stroke in progress
var drag_start := Vector2i.ZERO
var drag_shift := false
var _panning := false
var _pan_last := Vector2.ZERO
var _space := false
var _zoom_i := 5
var _render_pending := false
var _last_render_ms := 0
var _anim_t := 0.0
var _msg_until := 0
var _test_pids: Array = []
var _from_game := false
var _client_shot := ""           # dev: --client-shot=<path@sec,...> is passed to the test client as --shot

# UI refs
var title_label: Label
var status_left: Label
var status_right: Label
var tool_buttons := {}
var brush_buttons := {}
var tile_buttons := {}          # symbol -> Button
var tile_rows: Array = []       # [Button, search text]
var group_boxes := {}           # group -> [header, grid]
var swatch_left: Button
var swatch_right: Button
var search: LineEdit
var tabs: TabContainer
var layer_checks := {}
var minimap: MapEditorMinimap
var inspector: VBoxContainer
var map_fields := {}
var modal_layer: Control

func _ready() -> void:
	process_priority = 100      # after WorldView: torches, roofs and lights are the editor's
	gd = GameData.get_instance()
	_from_game = Engine.has_meta("map_editor_from_game")
	var win := get_window()
	get_tree().root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	if not _from_game and win.mode == Window.MODE_WINDOWED:
		var scr := DisplayServer.screen_get_usable_rect()
		win.size = Vector2i(mini(1600, scr.size.x - 40), mini(900, scr.size.y - 60))
		win.position = scr.position + (scr.size - win.size) / 2
	win.title = "Throne of Strings - Map Editor"
	RenderingServer.set_default_clear_color(Color(0.05, 0.05, 0.07))
	UiKit.text_boost = 3        # PC text size (the UI runs at 1x)
	EntityView.names_in_ui = false
	state = ClientState.new()
	world = WorldView.new()
	add_child(world)
	world.setup(state)
	world.set_process_unhandled_input(false)   # the editor owns the mouse
	var ol := CanvasLayer.new()
	ol.layer = 5
	add_child(ol)
	overlay = MapEditorOverlay.new()
	overlay.ed = self
	ol.add_child(overlay)
	_build_ui()
	var open_id := "town"
	var shots := ""
	var test_now := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--open="): open_id = a.get_slice("=", 1)
		elif a.begins_with("--shots="): shots = a.get_slice("=", 1)
		elif a == "--test-in-game": test_now = true
		elif a.begins_with("--client-shot="): _client_shot = a.get_slice("=", 1)
	if not MapEditModel.list_maps().has(open_id):
		open_id = MapEditModel.list_maps()[0] if not MapEditModel.list_maps().is_empty() else ""
	if open_id != "":
		open_map(open_id)
	else:
		_set_model(MapEditModel.create("new_map", "New Map", 48, 32, "."))
	_select_tool(Tool.PAINT)
	if shots != "":
		_run_screenshots.call_deferred(shots)
	elif test_now:
		_test_in_game.call_deferred()

# ================================================================================ document

func open_map(id: String) -> void:
	var err: Array = []
	var m := MapEditModel.load_map(id, MapEditModel.MAP_DIR, err)
	if m == null:
		message("Cannot open '%s': %s" % [id, " ".join(PackedStringArray(err))], true)
		return
	right_sym = m.most_common_symbol()
	_set_model(m)
	message("Opened %s (%dx%d)." % [id, m.width(), m.height()])

func _set_model(m: MapEditModel) -> void:
	if model != null and model.map_id() != m.map_id():
		_restore_gd_entry(model.map_id())
	model = m
	selection = []
	portal_pos = Vector2i.ZERO
	var targets := _portal_targets()
	if not targets.has(portal_map):
		portal_map = targets[0] if not targets.is_empty() else m.map_id()
	_render()
	fit_map()
	_refresh_all()

## The editor shows unsaved work by putting it in GameData's map table (in this process only);
## when leaving a map, the table gets the saved file back (or loses a never-saved map).
func _restore_gd_entry(id: String) -> void:
	var path := MapEditModel.map_path(id)
	if path != "" and FileAccess.file_exists(path):
		var d = DefUtil.load_json(path)
		if d is Dictionary:
			gd.maps[id] = Defs.MapDefinition.from_dict(d)
	else:
		gd.maps.erase(id)

func _save(after := Callable()) -> void:
	if model.in_action():
		model.commit()
	var v := model.validate(gd)
	if not v.errors.is_empty():
		_show_validation(v, "Cannot save: fix these problems first")
		return
	var err := model.save()
	if err != "":
		message(err, true)
		return
	gd.maps[model.map_id()] = model.to_definition()
	_refresh_title()
	_refresh_map_tab()
	if not v.warnings.is_empty():
		_show_validation(v, "Saved %s with %d warning(s)" % [MapEditModel.map_path(model.map_id()), v.warnings.size()])
	else:
		message("Saved %s." % MapEditModel.map_path(model.map_id()))
	if after.is_valid():
		after.call()

func _confirm_discard(then: Callable) -> void:
	if model == null or not model.dirty:
		then.call()
		return
	var l := UiKit.label("'%s' has unsaved changes." % model.map_id(), 9)
	_open_modal("Unsaved changes", l, [
		["Save", func(): _close_modal(); _save(then)],
		["Discard", func(): _close_modal(); then.call()],
		["Cancel", _close_modal]])

# ================================================================================ render

func request_render() -> void:
	_render_pending = true

func _render() -> void:
	_render_pending = false
	_last_render_ms = Time.get_ticks_msec()
	var def := model.to_definition()
	gd.maps[def.id] = def
	world.load_map(def.id)
	world.player_light.enabled = false          # no player here; torches are driven below
	if not layers.lighting:
		world.ambient.color = Color.WHITE
	for rn in world._roofs:
		rn.visible = layers.roofs
	for tr in world._torches:
		tr[1].enabled = layers.lighting
	if layers.creatures:
		_add_entity_views()
	minimap.rebuild()
	overlay.queue_redraw()

## NPCs, objects and one monster per spawn, drawn by the game's EntityView.
func _add_entity_views() -> void:
	var n := 0
	for e in model.list("npcs"):
		var nd: Defs.NpcDefinition = gd.npcs.get(str(e.get("def", "")))
		var p := MapEditModel.entity_pos("npcs", e)
		n += 1
		state.entity_added.emit({"id": n, "k": "n", "n": nd.name if nd else str(e.get("def", "?")),
			"s": nd.sprite if nd else "", "sz": 16, "x": p.x, "y": p.y, "hp": 100, "fl": false, "st": 0,
			"npc": str(e.get("def", ""))})
	for e in model.list("objects"):
		var p := MapEditModel.entity_pos("objects", e)
		var t := str(e.get("type", ""))
		n += 1
		state.entity_added.emit({"id": n, "k": "o", "n": t.capitalize(), "s": t, "sz": 16, "x": p.x, "y": p.y,
			"hp": 100, "fl": false, "st": 0, "obj": t})
	for e in model.list("spawns"):
		var md: Defs.MonsterDefinition = gd.monsters.get(str(e.get("monster", "")))
		var p := MapEditModel.entity_pos("spawns", e)
		n += 1
		state.entity_added.emit({"id": n, "k": "m", "n": md.name if md else "?", "s": md.sprite if md else "",
			"sz": md.size if md else 16, "x": p.x, "y": p.y, "hp": 100, "fl": false, "st": 0,
			"boss": md.is_boss if md else false})

func _process(delta: float) -> void:
	_anim_t += delta
	if _render_pending and (drag_button == 0 or Time.get_ticks_msec() - _last_render_ms > 140):
		_render()
	# torches flicker like in game (the game only lights the ones near the player)
	for tr in world._torches:
		var l: PointLight2D = tr[1]
		l.enabled = layers.lighting
		l.energy = 0.7 + 0.07 * sin(_anim_t * 7.0 + tr[2]) + 0.05 * sin(_anim_t * 17.3 + tr[2] * 2.0)
		(tr[0] as Sprite2D).frame = int(_anim_t * 8.0 + tr[2]) % 3
	for rn in world._roofs:
		rn.modulate.a = 1.0
	if drag_button != 0 and not Input.is_mouse_button_pressed(drag_button):
		_end_stroke(hover)
	if _msg_until > 0 and Time.get_ticks_msec() > _msg_until:
		_msg_until = 0
		status_right.text = TOOL_INFO[tool][2]
		status_right.add_theme_color_override("font_color", UiKit.C_MUTED)
	minimap.queue_redraw()
	overlay.queue_redraw()

# ================================================================================ camera

func map_area() -> Rect2:
	var s := get_viewport().get_visible_rect().size
	return Rect2(LEFT_W, TOP_H, s.x - LEFT_W - RIGHT_W, s.y - TOP_H - STATUS_H)

func zoom() -> float:
	return ZOOMS[_zoom_i]

## Shows the whole map in the free area between the panels.
func fit_map() -> void:
	var a := map_area()
	var fit := minf(a.size.x / (model.width() * TS), a.size.y / (model.height() * TS))
	_zoom_i = 0
	for i in ZOOMS.size():
		if ZOOMS[i] <= fit:
			_zoom_i = i
	world.camera.zoom = Vector2(zoom(), zoom())
	center_on(Vector2(model.width(), model.height()) * TS * 0.5)

## Puts world pixel `wp` at the centre of the free map area.
func center_on(wp: Vector2) -> void:
	var s := get_viewport().get_visible_rect().size
	var off := (map_area().get_center() - s * 0.5) / zoom()
	world.camera.position = (wp - off).round()
	overlay.queue_redraw()

func center_on_tile(t: Vector2i) -> void:
	center_on(Vector2(t) * TS + Vector2(TS, TS) * 0.5)

func _zoom_at(steps: int, screen_pos: Vector2) -> void:
	var before := _screen_to_world(screen_pos)
	_zoom_i = clampi(_zoom_i + steps, 0, ZOOMS.size() - 1)
	world.camera.zoom = Vector2(zoom(), zoom())
	var after := _screen_to_world(screen_pos)
	world.camera.position += before - after
	overlay.queue_redraw()

func _screen_to_world(sp: Vector2) -> Vector2:
	# Camera2D centres its position on the viewport (anchor mode "drag center")
	var s := get_viewport().get_visible_rect().size
	return world.camera.position + (sp - s * 0.5) / zoom()

func world_to_screen(wp: Vector2) -> Vector2:
	var s := get_viewport().get_visible_rect().size
	return (wp - world.camera.position) * zoom() + s * 0.5

func screen_to_tile(sp: Vector2) -> Vector2i:
	var w := _screen_to_world(sp)
	return Vector2i(floori(w.x / TS), floori(w.y / TS))

# ================================================================================ input

func _input(event: InputEvent) -> void:
	# strokes end on release even when the mouse is over a panel by then
	if event is InputEventMouseButton and not event.pressed and drag_button != 0 and event.button_index == drag_button:
		_end_stroke(screen_to_tile(event.position))
	if event is InputEventMouseButton and not event.pressed and event.button_index == MOUSE_BUTTON_MIDDLE:
		_panning = false

func _unhandled_input(event: InputEvent) -> void:
	if modal_layer.visible:
		if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
			_close_modal()
		return
	if event is InputEventKey:
		if event.keycode == KEY_SPACE:
			_space = event.pressed
			if not event.pressed:
				_panning = false
			get_viewport().set_input_as_handled()
			return
		if event.pressed and not event.echo:
			if _shortcut(event):
				get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseMotion:
		if _panning:
			world.camera.position -= (event.position - _pan_last) / zoom()
			_pan_last = event.position
			overlay.queue_redraw()
			return
		var t := screen_to_tile(event.position)
		if t != hover:
			hover = t
			_on_hover()
			if drag_button != 0:
				_stroke_move(t)
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			_zoom_at(1 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else -1, mb.position)
			return
		if mb.pressed and (mb.button_index == MOUSE_BUTTON_MIDDLE or (_space and mb.button_index == MOUSE_BUTTON_LEFT)):
			_panning = true
			_pan_last = mb.position
			return
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and _panning:
			return
		if not mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			_panning = false
		if mb.pressed and mb.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT] and drag_button == 0:
			_start_stroke(screen_to_tile(mb.position), mb.button_index, mb.shift_pressed)

func _shortcut(k: InputEventKey) -> bool:
	if k.ctrl_pressed:
		match k.keycode:
			KEY_Z:
				if k.shift_pressed: do_redo()
				else: do_undo()
			KEY_Y: do_redo()
			KEY_S:
				if k.shift_pressed: _dlg_save_as()
				else: _save()
			KEY_O: _confirm_discard(_dlg_open)
			KEY_N: _confirm_discard(_dlg_new)
			_: return false
		return true
	for t in TOOL_INFO:
		if TOOL_INFO[t][1] != "" and k.keycode == OS.find_keycode_from_string(TOOL_INFO[t][1]):
			_select_tool(t)
			return true
	match k.keycode:
		KEY_1: _set_brush(1)
		KEY_2: _set_brush(3)
		KEY_3: _set_brush(5)
		KEY_G: _toggle_layer("grid")
		KEY_C: _toggle_layer("collision")
		KEY_P: _toggle_layer("pz")
		KEY_M: _toggle_layer("spawns")
		KEY_HOME: fit_map()
		KEY_EQUAL, KEY_KP_ADD: _zoom_at(1, map_area().get_center())
		KEY_MINUS, KEY_KP_SUBTRACT: _zoom_at(-1, map_area().get_center())
		KEY_DELETE, KEY_BACKSPACE: _delete_selection()
		KEY_ESCAPE:
			if drag_button != 0:
				drag_button = 0
				model.commit()
			elif tool == Tool.PLACE or tool == Tool.ROOF:
				_select_tool(Tool.SELECT)
			else:
				_set_selection([])
		KEY_F1: _dlg_help()
		KEY_F5: _test_in_game()
		_: return false
	return true

# ---- strokes ------------------------------------------------------------------------------

func _start_stroke(t: Vector2i, button: int, shift: bool) -> void:
	drag_button = button
	drag_start = t
	drag_shift = shift
	_stroke_last = t
	var right := button == MOUSE_BUTTON_RIGHT
	var sym := right_sym if right else left_sym
	match tool:
		Tool.PAINT:
			model.begin("Paint")
			model.paint(t, sym, brush)
		Tool.ERASE:
			model.begin("Erase")
			model.paint(t, right_sym, brush)
			model.erase_things(model.brush_cells(t, brush))
		Tool.PZ:
			model.begin("PZ")
			_pz_at(t, not right)
		Tool.LINE, Tool.RECT, Tool.ROOF:
			pass                                # applied on release
		Tool.FILL:
			drag_button = 0
			if model.in_bounds(t):
				var n := model.flood_fill(t, sym)
				message("Filled %d tiles." % n)
		Tool.PICK:
			drag_button = 0
			if model.in_bounds(t):
				_set_tile(model.get_cell(t), right)
				_select_tool(prev_tool if prev_tool != Tool.PICK else Tool.PAINT)
		Tool.SELECT:
			if right:
				drag_button = 0
				_set_selection([])
			else:
				_pick_at(t)
				if not selection.is_empty():
					model.begin("Move")
		Tool.SPAWN_POINT:
			drag_button = 0
			model.set_spawn_point(t)
			_refresh_map_tab()
		Tool.PORTAL:
			drag_button = 0
			if right: return
			_place_portal(t)
		Tool.PLACE:
			drag_button = 0
			if right:
				_select_tool(Tool.SELECT)
			else:
				_place_thing(t)
	request_render()
	overlay.queue_redraw()

func _stroke_move(t: Vector2i) -> void:
	var right := drag_button == MOUSE_BUTTON_RIGHT
	match tool:
		Tool.PAINT:
			model.line(_last_stroke(t), t, right_sym if right else left_sym, brush)
		Tool.ERASE:
			for p in MapEditModel.line_cells(_last_stroke(t), t):
				model.paint(p, right_sym, brush)
				model.erase_things(model.brush_cells(p, brush))
		Tool.PZ:
			for p in MapEditModel.line_cells(_last_stroke(t), t):
				_pz_at(p, not right)
		Tool.SELECT:
			if not selection.is_empty() and model.in_bounds(t):
				_move_selection_to(t)
	_stroke_last = t
	request_render()
	overlay.queue_redraw()

var _stroke_last := Vector2i(-1, -1)

func _last_stroke(t: Vector2i) -> Vector2i:
	return _stroke_last if _stroke_last != Vector2i(-1, -1) and drag_button != 0 else t

func _end_stroke(t: Vector2i) -> void:
	if drag_button == 0:
		return
	var right := drag_button == MOUSE_BUTTON_RIGHT
	var sym := right_sym if right else left_sym
	drag_button = 0
	_stroke_last = Vector2i(-1, -1)
	t = Vector2i(clampi(t.x, 0, model.width() - 1), clampi(t.y, 0, model.height() - 1))
	match tool:
		Tool.LINE:
			model.line(drag_start, t, sym, brush)
		Tool.RECT:
			model.fill_rect(drag_start, t, sym, drag_shift)
		Tool.ROOF:
			if not right:
				var r := MapEditModel.rect_between(drag_start, t)
				var i := model.add_entity("roofs", {"x": r.position.x, "y": r.position.y, "w": r.size.x, "h": r.size.y, "style": roof_style})
				_set_selection(["roofs", i])
	model.commit()
	_refresh_title()
	_refresh_inspector()
	request_render()

func _pz_at(t: Vector2i, on: bool) -> void:
	var miss := model.paint_pz(t, on, gd, brush)
	if miss > 0:
		var td := gd.tile_for_symbol(model.get_cell(t))
		message("'%s' has no %s version: paint a PZ floor (town stone, temple, wood floor, garden grass) instead." % [td.id, "protection-zone" if on else "open"], true)

func _pick_at(t: Vector2i) -> void:
	var at := model.entities_at(t)
	if not at.is_empty():
		_set_selection(at[0])
	elif t == model.spawn_point():
		_set_selection(["spawn_point", 0])
	else:
		_set_selection([])

func _move_selection_to(t: Vector2i) -> void:
	var kind: String = selection[0]
	if kind == "spawn_point":
		model.set_spawn_point(t)
		return
	var e := model.get_entity(kind, selection[1])
	if kind in ["decor", "roofs"]:
		# drag by the grabbed cell: keep the offset inside the footprint
		var off := drag_start - MapEditModel.entity_pos(kind, e) if _grab_off == Vector2i(-99, -99) else _grab_off
		_grab_off = off
		model.move_entity(kind, selection[1], t - off)
	else:
		model.move_entity(kind, selection[1], t)
	_refresh_inspector()

var _grab_off := Vector2i(-99, -99)

func _place_portal(t: Vector2i) -> void:
	if not model.in_bounds(t):
		return
	for i in model.list("teleports").size():
		if MapEditModel.entity_pos("teleports", model.list("teleports")[i]) == t:
			_set_selection(["teleports", i])
			message("There is already a portal here: edit it on the right.")
			return
	model.begin("Add portal")
	var i := model.add_entity("teleports", {"pos": [t.x, t.y], "to_map": portal_map, "to_pos": [portal_pos.x, portal_pos.y]})
	# grates and ladders already look like a way out; anything else gets the portal vortex
	if portal_tile and gd.tiles_by_symbol.has(">") and not model.get_cell(t) in ["g", "L"]:
		model.set_cell(t, ">")
	model.commit()
	_set_selection(["teleports", i])
	_refresh_map_tab()

func _place_thing(t: Vector2i) -> void:
	if place.is_empty() or not model.in_bounds(t):
		return
	var kind: String = place.kind
	var f: Dictionary = place.fields.duplicate(true)
	match kind:
		"npcs", "objects":
			f["pos"] = [t.x, t.y]
		"spawns":
			f["id"] = model.new_spawn_id(str(f.monster), _other_spawn_ids())
			f["center"] = [t.x, t.y]
			f["radius"] = spawn_radius
			f["count"] = spawn_count
			f["respawn_seconds"] = spawn_respawn
		"decor":
			# the clicked cell is the bottom-centre of the footprint (the art stands on it)
			f["x"] = t.x - int(f.w) / 2
			f["y"] = t.y - int(f.h) + 1
	var i := model.add_entity(kind, f)
	_set_selection([kind, i])
	_refresh_title()

func _other_spawn_ids() -> Dictionary:
	var out := {}
	for mid in gd.maps:
		if mid != model.map_id():
			for s in gd.maps[mid].spawns:
				out[s.id] = true
	return out

func _delete_selection() -> void:
	if selection.is_empty() or selection[0] == "spawn_point":
		return
	model.remove_entity(selection[0], selection[1])
	_set_selection([])
	request_render()
	_refresh_title()

func do_undo() -> void:
	if drag_button != 0:
		return
	var n := model.undo_name()
	if model.undo():
		message("Undo: %s" % n)
		_after_history()

func do_redo() -> void:
	if drag_button != 0:
		return
	var n := model.redo_name()
	if model.redo():
		message("Redo: %s" % n)
		_after_history()

func _after_history() -> void:
	if not selection.is_empty() and selection[0] != "spawn_point" and model.get_entity(selection[0], selection[1]).is_empty():
		selection = []
	_render()
	_refresh_all()

# ================================================================================ tools / tiles

func _select_tool(t: int) -> void:
	if t != Tool.PICK:
		prev_tool = tool if tool != Tool.PICK else prev_tool
	elif tool != Tool.PICK:
		prev_tool = tool
	tool = t
	for k in tool_buttons:
		tool_buttons[k].button_pressed = k == t
	_grab_off = Vector2i(-99, -99)
	status_right.text = TOOL_INFO[t][2]
	status_right.add_theme_color_override("font_color", UiKit.C_MUTED)
	_msg_until = 0
	overlay.queue_redraw()

func _set_brush(n: int) -> void:
	brush = n
	for k in brush_buttons:
		brush_buttons[k].button_pressed = k == n
	overlay.queue_redraw()

func _set_tile(sym: String, right: bool) -> void:
	if right:
		right_sym = sym
	else:
		left_sym = sym
		if not tool in [Tool.PAINT, Tool.RECT, Tool.FILL, Tool.LINE]:
			_select_tool(Tool.PAINT)
	_refresh_swatches()

func _toggle_layer(k: String) -> void:
	layers[k] = not layers[k]
	if layer_checks.has(k):
		layer_checks[k].set_pressed_no_signal(layers[k])
	if k in ["roofs", "lighting", "creatures"]:
		_render()
	overlay.queue_redraw()

static func tile_group(t: Defs.TileDefinition) -> String:
	if t.id in SPECIAL_TILES or t.floor_anim != "":
		return "Special"
	if t.autoface or t.vertical_art or t.id == "void":
		return "Walls"
	if t.id.contains("water"):
		return "Water"
	if not t.decor.is_empty():
		return "Nature"
	return "Ground"

static func tile_icon(t: Defs.TileDefinition) -> Texture2D:
	if not t.decor.is_empty():
		return AssetRegistry.texture("objects", str(t.decor[0]))
	if t.autoface and AssetRegistry.exists("tiles", t.id + "_face"):
		return AssetRegistry.texture("tiles", t.id + "_face")
	return AssetRegistry.texture("tiles", t.art if t.art != "" else t.id)

func tile_label(sym: String) -> String:
	var t: Defs.TileDefinition = gd.tiles_by_symbol.get(sym)
	if t == null:
		return "unknown '%s'" % sym
	return "%s '%s'" % [t.id.capitalize(), sym]

func _tile_tooltip(t: Defs.TileDefinition) -> String:
	var flags: Array = ["walkable" if t.walkable else "solid"]
	if t.pz: flags.append("protection zone")
	if t.blocks_projectile: flags.append("blocks missiles")
	if t.border > 0: flags.append("border %d" % t.border)
	return "%s  '%s'\n%s\nLeft click: left tile · Right click: right tile (eraser)" % [t.id.capitalize(), t.symbol, ", ".join(PackedStringArray(flags))]

# ================================================================================ UI build

func _build_ui() -> void:
	ui = CanvasLayer.new()
	ui.layer = 10
	add_child(ui)
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UiKit.theme()
	ui.add_child(root)
	_build_top()
	_build_left()
	_build_right()
	_build_status()
	modal_layer = Control.new()
	modal_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	modal_layer.visible = false
	root.add_child(modal_layer)

func _panel(anchor_rect: Array) -> PanelContainer:
	var p := PanelContainer.new()
	p.anchor_left = anchor_rect[0]
	p.anchor_top = anchor_rect[1]
	p.anchor_right = anchor_rect[2]
	p.anchor_bottom = anchor_rect[3]
	root.add_child(p)
	return p

func _build_top() -> void:
	var p := _panel([0, 0, 1, 0])
	p.offset_bottom = TOP_H
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 4)
	p.add_child(h)
	for b in [["New", func(): _confirm_discard(_dlg_new), "Ctrl+N"], ["Open", func(): _confirm_discard(_dlg_open), "Ctrl+O"],
			["Save", func(): _save(), "Ctrl+S"], ["Save as", _dlg_save_as, "Ctrl+Shift+S"],
			["Validate", func(): _show_validation(model.validate(gd), "Validation"), ""],
			["Undo", do_undo, "Ctrl+Z"], ["Redo", do_redo, "Ctrl+Y"],
			["Test in game", _test_in_game, "F5"], ["Help", _dlg_help, "F1"], ["Exit", _exit, ""]]:
		var btn := UiKit.button(b[0], b[1], 0, 24)
		btn.tooltip_text = b[2]
		h.add_child(btn)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(sp)
	title_label = UiKit.label("", 10, UiKit.C_ACCENT)
	h.add_child(title_label)

func _build_status() -> void:
	var p := _panel([0, 1, 1, 1])
	p.offset_top = -STATUS_H
	var h := HBoxContainer.new()
	p.add_child(h)
	status_left = UiKit.label("", 8, UiKit.C_TEXT)
	status_left.custom_minimum_size.x = 420
	h.add_child(status_left)
	status_right = UiKit.label("", 8, UiKit.C_MUTED)
	status_right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_right.clip_text = true
	h.add_child(status_right)

func _section(parent: Control, text: String) -> void:
	var l := UiKit.label(text, 9, UiKit.C_ACCENT)
	parent.add_child(l)

func _build_left() -> void:
	var p := _panel([0, 0, 0, 1])
	p.offset_top = TOP_H
	p.offset_bottom = -STATUS_H
	p.offset_right = LEFT_W
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	p.add_child(v)
	_section(v, "Tools")
	var g := GridContainer.new()
	g.columns = 5
	v.add_child(g)
	for t in [Tool.PAINT, Tool.RECT, Tool.FILL, Tool.LINE, Tool.ERASE, Tool.PICK, Tool.SELECT, Tool.PZ, Tool.SPAWN_POINT, Tool.PORTAL]:
		var b := UiKit.button(TOOL_INFO[t][0], _select_tool.bind(t), 58, 24)
		b.toggle_mode = true
		b.tooltip_text = "%s (%s)\n%s" % [TOOL_INFO[t][0], TOOL_INFO[t][1], TOOL_INFO[t][2]]
		g.add_child(b)
		tool_buttons[t] = b
	var bh := HBoxContainer.new()
	bh.add_child(UiKit.label("Brush", 8, UiKit.C_MUTED))
	for n in [1, 3, 5]:
		var b := UiKit.button("%dx%d" % [n, n], _set_brush.bind(n), 46, 22)
		b.toggle_mode = true
		b.button_pressed = n == 1
		b.tooltip_text = "Brush %dx%d (key %d)" % [n, n, [1, 3, 5].find(n) + 1]
		bh.add_child(b)
		brush_buttons[n] = b
	v.add_child(bh)
	var sw := HBoxContainer.new()
	swatch_left = _swatch("Left")
	swatch_right = _swatch("Right")
	sw.add_child(swatch_left)
	sw.add_child(swatch_right)
	v.add_child(sw)
	tabs = TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.add_theme_font_size_override("font_size", UiKit.tsz(9))
	v.add_child(tabs)
	_build_tiles_tab()
	_build_things_tab()
	_build_creatures_tab()
	_build_map_tab()

func _swatch(side: String) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(150, 34)
	b.expand_icon = false
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_font_size_override("font_size", UiKit.tsz(8))
	b.tooltip_text = "%s tile (%s mouse button)%s" % [side, side.to_lower(), "\nThe eraser paints this tile." if side == "Right" else ""]
	b.pressed.connect(func(): tabs.current_tab = 0)
	return b

func _scroll_tab(name: String) -> VBoxContainer:
	var sc := ScrollContainer.new()
	sc.name = name
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tabs.add_child(sc)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 4)
	sc.add_child(v)
	return v

func _icon_button(tex: Texture2D, tip: String, cb: Callable, right_cb := Callable(), sz := 44) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(sz, sz)
	b.icon = tex
	b.expand_icon = true
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	b.tooltip_text = tip
	b.pressed.connect(cb)
	if right_cb.is_valid():
		b.gui_input.connect(func(ev: InputEvent):
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_RIGHT:
				right_cb.call())
	return b

func _grid(parent: Control, cols := 6) -> GridContainer:
	var g := GridContainer.new()
	g.columns = cols
	g.add_theme_constant_override("h_separation", 3)
	g.add_theme_constant_override("v_separation", 3)
	parent.add_child(g)
	return g

func _build_tiles_tab() -> void:
	var v := _scroll_tab("Tiles")
	search = LineEdit.new()
	search.placeholder_text = "Search tiles (name or symbol)"
	search.clear_button_enabled = true
	search.add_theme_font_size_override("font_size", UiKit.tsz(9))
	search.text_changed.connect(_filter_tiles)
	v.add_child(search)
	for grp in GROUPS:
		var header := UiKit.label(grp, 8, UiKit.C_MUTED)
		v.add_child(header)
		var g := _grid(v)
		group_boxes[grp] = [header, g]
	for t: Defs.TileDefinition in gd.tiles:
		var b := _icon_button(tile_icon(t), _tile_tooltip(t), _set_tile.bind(t.symbol, false), _set_tile.bind(t.symbol, true))
		group_boxes[tile_group(t)][1].add_child(b)
		tile_buttons[t.symbol] = b
		tile_rows.append([b, ("%s %s %s" % [t.id, t.id.replace("_", " "), t.symbol]).to_lower(), tile_group(t)])
	for style in MapEditModel.ROOF_STYLES:
		var tex := AssetRegistry.texture("tiles", "roof_" + style)
		var b := _icon_button(tex, "Roof: %s\nDrag over a house to add a roof (hidden while a player is inside)." % style, _pick_roof.bind(style))
		group_boxes["Roofs"][1].add_child(b)
		tile_rows.append([b, "roof %s" % style, "Roofs"])

func _filter_tiles(q: String) -> void:
	q = q.strip_edges().to_lower()
	var shown := {}
	for r in tile_rows:
		var ok: bool = q == "" or str(r[1]).contains(q) or (q.length() == 1 and str(r[1]).ends_with(" " + q))
		r[0].visible = ok
		if ok: shown[r[2]] = true
	for grp in group_boxes:
		group_boxes[grp][0].visible = shown.has(grp)

func _pick_roof(style: String) -> void:
	roof_style = style
	_select_tool(Tool.ROOF)

func _build_things_tab() -> void:
	var v := _scroll_tab("Things")
	_section(v, "Decor (big sprites, y-sorted)")
	v.add_child(_hint("Click the map: the art stands on the bottom-centre of its footprint. Make the footprint's front rows solid with tiles (the fountain uses 'o')."))
	var g := _grid(v, 5)
	for sid in decor_sprites():
		var tex := AssetRegistry.texture("objects", sid)
		var w := maxi(1, ceili(tex.get_width() / 16.0))
		var h := maxi(1, ceili(tex.get_height() / 16.0) - 2)
		if sid == "fountain":
			h = 4
		g.add_child(_icon_button(tex, "%s\nfootprint %dx%d (edit after placing)" % [sid, w, h],
			_pick_place.bind("decor", {"sprite": sid, "x": 0, "y": 0, "w": w, "h": h}, sid), Callable(), 52))
	_section(v, "Objects")
	var og := _grid(v, 5)
	for ot in MapEditModel.OBJECT_TYPES:
		og.add_child(_icon_button(AssetRegistry.texture("objects", ot), ot.capitalize(), _pick_place.bind("objects", {"type": ot, "pos": [0, 0]}, ot.capitalize()), Callable(), 52))
	_section(v, "Lighting")
	v.add_child(_hint("Cave, dungeon and boss areas are dark: the game hangs a torch on flat wall fronts every few tiles and gives the player a light. Pick the area type in the Map tab."))
	var amb_h := HBoxContainer.new()
	var amb_check := CheckBox.new()
	amb_check.text = "Custom ambient tint"
	amb_check.focus_mode = Control.FOCUS_NONE
	amb_check.add_theme_font_size_override("font_size", UiKit.tsz(8))
	var picker := ColorPickerButton.new()
	picker.custom_minimum_size = Vector2(60, 22)
	picker.edit_alpha = false
	amb_h.add_child(amb_check)
	amb_h.add_child(picker)
	v.add_child(amb_h)
	map_fields["ambient_check"] = amb_check
	map_fields["ambient_picker"] = picker
	amb_check.toggled.connect(func(on: bool):
		if on:
			var c: Color = WorldView.AREA_AMBIENT.get(str(model.data.get("area_type", "hunt")), Color.WHITE)
			model.set_prop("ambient", [snappedf(c.r, 0.01), snappedf(c.g, 0.01), snappedf(c.b, 0.01)])
		else:
			model.set_prop("ambient", [])
		_after_edit())
	picker.popup_closed.connect(func():
		var c := picker.color
		model.set_prop("ambient", [snappedf(c.r, 0.01), snappedf(c.g, 0.01), snappedf(c.b, 0.01)])
		_after_edit())

func _hint(text: String, w := LEFT_W - 36) -> Label:
	var l := UiKit.label(text, 7, UiKit.C_MUTED)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = w
	return l

## Sprites in assets/objects usable as map decor (animation sheets are left out).
static func decor_sprites() -> Array:
	var out: Array = []
	for f in DirAccess.get_files_at("res://assets/objects"):
		var id := f.trim_suffix(".import")
		if not id.ends_with(".png"):
			continue
		id = id.get_basename()
		if out.has(id):
			continue
		var tex := AssetRegistry.texture("objects", id)
		if tex.get_width() >= tex.get_height() * 2:
			continue
		out.append(id)
	out.sort()
	return out

func _pick_place(kind: String, fields: Dictionary, label: String) -> void:
	place = {"kind": kind, "fields": fields, "label": label}
	_select_tool(Tool.PLACE)
	status_right.text = "Place %s: click the map. Right click or Esc to stop." % label

func _build_creatures_tab() -> void:
	var v := _scroll_tab("Creatures")
	_section(v, "Monster spawn")
	var h := HBoxContainer.new()
	h.add_child(_spin("Count", 1, 30, spawn_count, func(x): spawn_count = int(x)))
	h.add_child(_spin("Radius", 0, 20, spawn_radius, func(x): spawn_radius = int(x)))
	v.add_child(h)
	v.add_child(_spin("Respawn (s)", 1, 3600, spawn_respawn, func(x): spawn_respawn = int(x)))
	var g := _grid(v, 5)
	var ids: Array = gd.monsters.keys()
	ids.sort_custom(func(a, b): return gd.monsters[a].xp < gd.monsters[b].xp)
	for mid in ids:
		var md: Defs.MonsterDefinition = gd.monsters[mid]
		g.add_child(_icon_button(UiKit.frame_tex("monsters", md.sprite), "%s%s\nHP %d · XP %d" % [md.name, " (boss)" if md.is_boss else "", md.hp, md.xp],
			_pick_place.bind("spawns", {"monster": mid}, md.name + " spawn"), Callable(), 52))
	_section(v, "NPCs")
	var ng := _grid(v, 5)
	for nid in gd.npcs:
		var nd: Defs.NpcDefinition = gd.npcs[nid]
		ng.add_child(_icon_button(UiKit.frame_tex("npcs", nd.sprite), "%s (%s)" % [nd.name, nid],
			_pick_place.bind("npcs", {"def": nid, "pos": [0, 0]}, nd.name), Callable(), 52))

func _spin(label: String, lo: int, hi: int, value: int, cb: Callable) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_child(UiKit.label(label, 8, UiKit.C_MUTED))
	var s := SpinBox.new()
	s.min_value = lo
	s.max_value = hi
	s.value = value
	s.custom_minimum_size.x = 84
	s.get_line_edit().add_theme_font_size_override("font_size", UiKit.tsz(8))
	s.value_changed.connect(cb)
	h.add_child(s)
	return h

func _build_map_tab() -> void:
	var v := _scroll_tab("Map")
	_section(v, "Map")
	var idl := UiKit.label("", 9)
	map_fields["id"] = idl
	v.add_child(idl)
	var name_e := LineEdit.new()
	name_e.placeholder_text = "Display name"
	name_e.add_theme_font_size_override("font_size", UiKit.tsz(9))
	name_e.text_submitted.connect(func(t): model.set_prop("name", t.strip_edges()); _after_edit())
	name_e.focus_exited.connect(func(): model.set_prop("name", name_e.text.strip_edges()); _after_edit())
	map_fields["name"] = name_e
	v.add_child(UiKit.hbox([UiKit.label("Name", 8, UiKit.C_MUTED), name_e]))
	name_e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var area := OptionButton.new()
	area.focus_mode = Control.FOCUS_NONE
	for a in MapEditModel.AREA_TYPES:
		area.add_item(a)
	area.item_selected.connect(func(i): model.set_prop("area_type", MapEditModel.AREA_TYPES[i]); _after_edit())
	map_fields["area"] = area
	v.add_child(UiKit.hbox([UiKit.label("Area type", 8, UiKit.C_MUTED), area]))
	var ws := _spin("W", MapEditModel.MIN_SIZE, MapEditModel.MAX_SIZE, 64, func(_x): pass)
	var hs := _spin("H", MapEditModel.MIN_SIZE, MapEditModel.MAX_SIZE, 44, func(_x): pass)
	map_fields["w"] = ws.get_child(1)
	map_fields["h"] = hs.get_child(1)
	v.add_child(UiKit.hbox([ws, hs, UiKit.button("Resize", _resize, 0, 22)]))
	v.add_child(_hint("Resize keeps the top-left corner; new cells get the right tile."))
	var spl := UiKit.label("", 8)
	map_fields["spawn"] = spl
	v.add_child(UiKit.hbox([spl, UiKit.button("Set (O)", _select_tool.bind(Tool.SPAWN_POINT), 0, 22),
		UiKit.button("Go", func(): center_on_tile(model.spawn_point()), 0, 22)]))
	_section(v, "Portals")
	v.add_child(_hint("Portal tool (T): click a tile to add a portal leading to the target below. Select a portal to change it."))
	var tm := OptionButton.new()
	tm.focus_mode = Control.FOCUS_NONE
	tm.item_selected.connect(func(i):
		portal_map = tm.get_item_text(i)
		portal_pos = _target_spawn(portal_map)
		_refresh_map_tab())
	map_fields["portal_map"] = tm
	v.add_child(UiKit.hbox([UiKit.label("Target", 8, UiKit.C_MUTED), tm]))
	var px := _spin("X", 0, MapEditModel.MAX_SIZE - 1, 0, func(x): portal_pos.x = int(x))
	var py := _spin("Y", 0, MapEditModel.MAX_SIZE - 1, 0, func(x): portal_pos.y = int(x))
	map_fields["portal_x"] = px.get_child(1)
	map_fields["portal_y"] = py.get_child(1)
	v.add_child(UiKit.hbox([px, py]))
	var ptc := CheckBox.new()
	ptc.text = "Paint the portal tile '>'"
	ptc.button_pressed = portal_tile
	ptc.focus_mode = Control.FOCUS_NONE
	ptc.add_theme_font_size_override("font_size", UiKit.tsz(8))
	ptc.toggled.connect(func(on): portal_tile = on)
	v.add_child(ptc)
	v.add_child(UiKit.button("Portal tool (T)", _select_tool.bind(Tool.PORTAL), 0, 22))
	var pl := ItemList.new()
	pl.custom_minimum_size = Vector2(0, 110)
	pl.add_theme_font_size_override("font_size", UiKit.tsz(8))
	pl.item_selected.connect(func(i):
		_set_selection(["teleports", i])
		center_on_tile(MapEditModel.entity_pos("teleports", model.list("teleports")[i])))
	map_fields["portal_list"] = pl
	v.add_child(pl)

func _build_right() -> void:
	var p := _panel([1, 0, 1, 1])
	p.offset_top = TOP_H
	p.offset_bottom = -STATUS_H
	p.offset_left = -RIGHT_W
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	p.add_child(sc)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 3)
	sc.add_child(v)
	_section(v, "Layers")
	var lg := GridContainer.new()
	lg.columns = 2
	v.add_child(lg)
	for l in [["grid", "Grid (G)"], ["collision", "Solid (C)"], ["pz", "PZ (P)"], ["spawns", "Spawns (M)"],
			["markers", "Markers"], ["roofs", "Roofs"], ["lighting", "Lighting"], ["creatures", "Creatures"]]:
		var c := CheckBox.new()
		c.text = l[1]
		c.button_pressed = layers[l[0]]
		c.focus_mode = Control.FOCUS_NONE
		c.add_theme_font_size_override("font_size", UiKit.tsz(7))
		c.toggled.connect(func(_on): _toggle_layer(l[0]))
		lg.add_child(c)
		layer_checks[l[0]] = c
	_section(v, "Minimap")
	minimap = MapEditorMinimap.new()
	minimap.ed = self
	minimap.custom_minimum_size = Vector2(RIGHT_W - 40, 170)
	v.add_child(minimap)
	_section(v, "Selection")
	inspector = VBoxContainer.new()
	v.add_child(inspector)

# ================================================================================ refresh

func _refresh_all() -> void:
	_refresh_title()
	_refresh_swatches()
	_refresh_map_tab()
	_refresh_inspector()
	overlay.queue_redraw()

func _after_edit() -> void:
	request_render()
	_refresh_title()
	_refresh_inspector()

func _refresh_title() -> void:
	if title_label == null or model == null:
		return
	title_label.text = "%s — %s  (%dx%d, %s)%s" % [model.map_id(), model.data.get("name", ""), model.width(), model.height(),
		model.data.get("area_type", ""), "  *unsaved*" if model.dirty else ""]
	get_window().title = "%s%s - Throne of Strings Map Editor" % ["*" if model.dirty else "", model.map_id()]

func _refresh_swatches() -> void:
	for b in tile_buttons.values():
		b.remove_theme_stylebox_override("normal")
	for pair in [[swatch_left, left_sym, "Left"], [swatch_right, right_sym, "Right"]]:
		var t: Defs.TileDefinition = gd.tiles_by_symbol.get(pair[1])
		pair[0].icon = tile_icon(t) if t else null
		pair[0].text = "%s: %s" % [pair[2], tile_label(pair[1])]
	if tile_buttons.has(right_sym):
		tile_buttons[right_sym].add_theme_stylebox_override("normal", UiKit.box(UiKit.C_BG_LIGHT, Color(0.4, 0.6, 1.0), 2, 2, 2))
	if tile_buttons.has(left_sym):
		tile_buttons[left_sym].add_theme_stylebox_override("normal", UiKit.box(UiKit.C_BG_LIGHT, UiKit.C_ACCENT, 2, 2, 2))

func _portal_targets() -> Array:
	var ids := MapEditModel.list_maps()
	if model and not ids.has(model.map_id()):
		ids.append(model.map_id())
	return ids

func _target_spawn(mid: String) -> Vector2i:
	if model and mid == model.map_id():
		return model.spawn_point()
	var m: Defs.MapDefinition = gd.maps.get(mid)
	return m.spawn_point if m else Vector2i.ZERO

func _refresh_map_tab() -> void:
	if model == null or map_fields.is_empty():
		return
	map_fields.id.text = "Id: %s
File: resources/maps/%s.json" % [model.map_id(), model.map_id()]
	if not map_fields.name.has_focus():
		map_fields.name.text = str(model.data.get("name", ""))
	map_fields.area.select(maxi(0, MapEditModel.AREA_TYPES.find(str(model.data.get("area_type", "hunt")))))
	map_fields.w.set_value_no_signal(model.width())
	map_fields.h.set_value_no_signal(model.height())
	var sp := model.spawn_point()
	map_fields.spawn.text = "Spawn point: %d, %d" % [sp.x, sp.y]
	var tm: OptionButton = map_fields.portal_map
	tm.clear()
	var targets := _portal_targets()
	for mid in targets:
		tm.add_item(mid)
	tm.select(maxi(0, targets.find(portal_map)))
	if portal_pos == Vector2i.ZERO:
		portal_pos = _target_spawn(portal_map)
	map_fields.portal_x.set_value_no_signal(portal_pos.x)
	map_fields.portal_y.set_value_no_signal(portal_pos.y)
	var pl: ItemList = map_fields.portal_list
	pl.clear()
	for t in model.list("teleports"):
		var p := MapEditModel.entity_pos("teleports", t)
		var to := MapEditModel._v(t.get("to_pos", [0, 0]))
		pl.add_item("%d,%d  ->  %s %d,%d" % [p.x, p.y, t.get("to_map", ""), to.x, to.y])
	var amb = model.data.get("ambient")
	var has_amb: bool = amb is Array and amb.size() >= 3
	map_fields.ambient_check.set_pressed_no_signal(has_amb)
	map_fields.ambient_picker.disabled = not has_amb
	if has_amb:
		map_fields.ambient_picker.color = Color(float(amb[0]), float(amb[1]), float(amb[2]))

func _resize() -> void:
	model.resize(int(map_fields.w.value), int(map_fields.h.value), right_sym)
	_render()
	_refresh_all()
	message("Resized to %dx%d." % [model.width(), model.height()])

func _set_selection(s: Array) -> void:
	selection = s
	_grab_off = Vector2i(-99, -99)
	_refresh_inspector()
	overlay.queue_redraw()

func _refresh_inspector() -> void:
	if inspector == null:
		return
	UiKit.clear(inspector)
	if selection.is_empty():
		inspector.add_child(_hint("Nothing selected. Use Select (V) and click a portal, spawn, NPC, object, decor or roof.", RIGHT_W - 40))
		return
	var kind: String = selection[0]
	if kind == "spawn_point":
		var sp := model.spawn_point()
		inspector.add_child(UiKit.label("Spawn point %d, %d" % [sp.x, sp.y], 9))
		inspector.add_child(_hint("Players arrive here with /tp and when the map is the start map. Drag it to move it.", RIGHT_W - 40))
		return
	var idx: int = selection[1]
	var e := model.get_entity(kind, idx)
	if e.is_empty():
		return
	var p := MapEditModel.entity_pos(kind, e)
	match kind:
		"npcs":
			inspector.add_child(UiKit.label("NPC at %d, %d" % [p.x, p.y], 9))
			inspector.add_child(_opt("NPC", gd.npcs.keys(), str(e.get("def", "")), func(v): _edit({"def": v})))
		"objects":
			inspector.add_child(UiKit.label("Object at %d, %d" % [p.x, p.y], 9))
			inspector.add_child(_opt("Type", MapEditModel.OBJECT_TYPES, str(e.get("type", "")), func(v): _edit({"type": v})))
		"teleports":
			inspector.add_child(UiKit.label("Portal at %d, %d" % [p.x, p.y], 9))
			inspector.add_child(_opt("To map", _portal_targets(), str(e.get("to_map", "")), func(v):
				var sp := _target_spawn(v)
				_edit({"to_map": v, "to_pos": [sp.x, sp.y]})))
			var to := MapEditModel._v(e.get("to_pos", [0, 0]))
			inspector.add_child(UiKit.hbox([_spin("X", 0, MapEditModel.MAX_SIZE - 1, to.x, func(x): _edit({"to_pos": [int(x), MapEditModel._v(model.get_entity(kind, idx).get("to_pos"))[1]]})),
				_spin("Y", 0, MapEditModel.MAX_SIZE - 1, to.y, func(y): _edit({"to_pos": [MapEditModel._v(model.get_entity(kind, idx).get("to_pos"))[0], int(y)]}))]))
			inspector.add_child(UiKit.button("Open target map", func():
				var mid := str(e.get("to_map", ""))
				_confirm_discard(func():
					open_map(mid)
					center_on_tile(to)), 0, 22))
		"spawns":
			var md: Defs.MonsterDefinition = gd.monsters.get(str(e.get("monster", "")))
			inspector.add_child(UiKit.label("Spawn '%s'" % e.get("id", ""), 9))
			inspector.add_child(_opt("Monster", gd.monsters.keys(), str(e.get("monster", "")), func(v): _edit({"monster": v})))
			inspector.add_child(UiKit.hbox([_spin("Count", 1, 30, int(e.get("count", 1)), func(x): _edit({"count": int(x)})),
				_spin("Radius", 0, 20, int(e.get("radius", 0)), func(x): _edit({"radius": int(x)}))]))
			inspector.add_child(_spin("Respawn (s)", 1, 3600, int(e.get("respawn_seconds", 60)), func(x): _edit({"respawn_seconds": int(x)})))
			if md:
				inspector.add_child(_hint("%s: HP %d, XP %d, aggro %d tiles." % [md.name, md.hp, md.xp, md.aggro_radius], RIGHT_W - 40))
		"decor":
			inspector.add_child(UiKit.label("Decor at %d, %d" % [p.x, p.y], 9))
			inspector.add_child(_opt("Sprite", decor_sprites(), str(e.get("sprite", "")), func(v): _edit({"sprite": v})))
			inspector.add_child(UiKit.hbox([_spin("W", 1, 32, int(e.get("w", 1)), func(x): _edit({"w": int(x)})),
				_spin("H", 1, 32, int(e.get("h", 1)), func(x): _edit({"h": int(x)}))]))
			inspector.add_child(_hint("Footprint = the solid base. The art is centred on it and may rise above it.", RIGHT_W - 40))
		"roofs":
			inspector.add_child(UiKit.label("Roof at %d, %d" % [p.x, p.y], 9))
			inspector.add_child(_opt("Style", MapEditModel.ROOF_STYLES, str(e.get("style", "red")), func(v): _edit({"style": v})))
			inspector.add_child(UiKit.hbox([_spin("W", 1, 64, int(e.get("w", 1)), func(x): _edit({"w": int(x)})),
				_spin("H", 1, 64, int(e.get("h", 1)), func(x): _edit({"h": int(x)}))]))
	inspector.add_child(UiKit.hbox([UiKit.button("Go to", func(): center_on_tile(p), 0, 22),
		UiKit.button("Delete (Del)", _delete_selection, 0, 22)]))

func _edit(fields: Dictionary) -> void:
	if selection.is_empty():
		return
	model.update_entity(selection[0], selection[1], fields)
	request_render()
	_refresh_title()
	if selection[0] == "teleports":
		_refresh_map_tab()

func _opt(label: String, items: Array, current: String, cb: Callable) -> HBoxContainer:
	var o := OptionButton.new()
	o.focus_mode = Control.FOCUS_NONE
	o.add_theme_font_size_override("font_size", UiKit.tsz(8))
	var sorted := items.duplicate()
	sorted.sort()
	if not sorted.has(current):
		sorted.push_front(current)
	for it in sorted:
		o.add_item(str(it))
	o.select(sorted.find(current))
	o.item_selected.connect(func(i): cb.call(o.get_item_text(i)); _refresh_inspector.call_deferred())
	return UiKit.hbox([UiKit.label(label, 8, UiKit.C_MUTED), o])

func _on_hover() -> void:
	if model == null:
		return
	if model.in_bounds(hover):
		var sym := model.get_cell(hover)
		var t := gd.tile_for_symbol(sym)
		var what := ""
		for e in model.entities_at(hover):
			what += "  · %s" % _thing_name(e[0], model.get_entity(e[0], e[1]))
		status_left.text = "%d, %d   %s   %s%s%s" % [hover.x, hover.y, tile_label(sym), "walkable" if t.walkable else "solid",
			" · PZ" if t.pz else "", what]
	else:
		status_left.text = ""
	overlay.queue_redraw()

func _thing_name(kind: String, e: Dictionary) -> String:
	match kind:
		"npcs": return "NPC " + str(e.get("def", ""))
		"objects": return str(e.get("type", "")).capitalize()
		"teleports": return "portal to %s" % e.get("to_map", "")
		"spawns": return "spawn %s x%d" % [e.get("monster", ""), int(e.get("count", 0))]
		"decor": return "decor " + str(e.get("sprite", ""))
		"roofs": return "%s roof" % e.get("style", "")
	return kind

func message(text: String, bad := false) -> void:
	if status_right == null:
		print(text)
		return
	status_right.text = text
	status_right.add_theme_color_override("font_color", UiKit.C_BAD if bad else UiKit.C_GOOD)
	_msg_until = Time.get_ticks_msec() + 5000

# ================================================================================ dialogs

func _open_modal(title: String, body: Control, buttons: Array, min_w := 420) -> void:
	UiKit.clear(modal_layer)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	modal_layer.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	modal_layer.add_child(center)
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(min_w, 0)
	center.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	p.add_child(v)
	var t := UiKit.label(title, 11, UiKit.C_ACCENT)
	v.add_child(t)
	v.add_child(body)
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_END
	for b in buttons:
		h.add_child(UiKit.button(b[0], b[1], 90, 26))
	v.add_child(h)
	modal_layer.visible = true

func _close_modal() -> void:
	modal_layer.visible = false
	UiKit.clear(modal_layer)

func _field(parent: Control, label: String, ctl: Control) -> void:
	var l := UiKit.label(label, 8, UiKit.C_MUTED)
	l.custom_minimum_size.x = 110
	ctl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(UiKit.hbox([l, ctl]))

func _line_edit(text: String, ph := "") -> LineEdit:
	var e := LineEdit.new()
	e.text = text
	e.placeholder_text = ph
	e.add_theme_font_size_override("font_size", UiKit.tsz(9))
	return e

func _dlg_new() -> void:
	var v := VBoxContainer.new()
	var id_e := _line_edit("", "e.g. frost_cave")
	var name_e := _line_edit("", "e.g. Frost Cave")
	var area := OptionButton.new()
	for a in MapEditModel.AREA_TYPES: area.add_item(a)
	area.select(1)
	var w := SpinBox.new(); w.min_value = MapEditModel.MIN_SIZE; w.max_value = MapEditModel.MAX_SIZE; w.value = 64
	var h := SpinBox.new(); h.min_value = MapEditModel.MIN_SIZE; h.max_value = MapEditModel.MAX_SIZE; h.value = 44
	var fill := OptionButton.new()
	var border := OptionButton.new()
	border.add_item("none")
	var fills: Array = []
	var borders: Array = [""]
	for t: Defs.TileDefinition in gd.tiles:
		if t.walkable and t.decor.is_empty() and not t.id in SPECIAL_TILES:
			fill.add_item("%s '%s'" % [t.id, t.symbol]); fills.append(t.symbol)
		elif not t.walkable:
			border.add_item("%s '%s'" % [t.id, t.symbol]); borders.append(t.symbol)
	fill.select(0)
	border.select(maxi(0, borders.find("T")))
	_field(v, "Id (file name)", id_e)
	_field(v, "Name", name_e)
	_field(v, "Area type", area)
	_field(v, "Width", w)
	_field(v, "Height", h)
	_field(v, "Fill with", fill)
	_field(v, "Border (2 tiles)", border)
	var err := UiKit.label("", 8, UiKit.C_BAD)
	v.add_child(err)
	v.add_child(_hint("Id: lowercase letters, digits and _ only. The map is saved as resources/maps/<id>.json."))
	_open_modal("New map", v, [["Create", func():
		var id := id_e.text.strip_edges()
		if not MapEditModel.valid_id(id):
			err.text = "Invalid id: use a-z, 0-9 and _ (for example frost_cave)."
			return
		if MapEditModel.list_maps().has(id) or gd.maps.has(id):
			err.text = "A map '%s' already exists. Open it instead, or pick another id." % id
			return
		var m := MapEditModel.create(id, name_e.text.strip_edges() if name_e.text.strip_edges() != "" else id.capitalize(),
			int(w.value), int(h.value), fills[fill.selected], MapEditModel.AREA_TYPES[area.selected])
		var bsym: String = borders[border.selected]
		if bsym != "":
			m.fill_rect(Vector2i(0, 0), Vector2i(m.width() - 1, m.height() - 1), bsym, true)
			m.fill_rect(Vector2i(1, 1), Vector2i(m.width() - 2, m.height() - 2), bsym, true)
		m.clear_history()
		_close_modal()
		_set_model(m)
		left_sym = fills[fill.selected]
		right_sym = fills[fill.selected]
		_refresh_swatches()
		message("New map '%s' (%dx%d). Save it with Ctrl+S." % [id, m.width(), m.height()])],
		["Cancel", _close_modal]])
	id_e.grab_focus.call_deferred()

func _dlg_open() -> void:
	var list := ItemList.new()
	list.custom_minimum_size = Vector2(460, 300)
	list.add_theme_font_size_override("font_size", UiKit.tsz(9))
	var ids := MapEditModel.list_maps()
	for mid in ids:
		var m: Defs.MapDefinition = gd.maps.get(mid)
		list.add_item("%s   %s  (%dx%d, %s)" % [mid, m.name if m else "", m.width if m else 0, m.height if m else 0, m.area_type if m else ""])
	var go := func():
		var sel := list.get_selected_items()
		if sel.is_empty():
			return
		_close_modal()
		open_map(ids[sel[0]])
	list.item_activated.connect(func(_i): go.call())
	_open_modal("Open map (resources/maps)", list, [["Open", go], ["Cancel", _close_modal]], 480)

func _dlg_save_as() -> void:
	var v := VBoxContainer.new()
	var id_e := _line_edit(model.map_id())
	_field(v, "New id", id_e)
	var err := UiKit.label("", 8, UiKit.C_BAD)
	v.add_child(err)
	v.add_child(_hint("Saves a copy as resources/maps/<id>.json and keeps editing the copy."))
	var do_save := func(id: String):
		var old := model.map_id()
		model.begin("Save as")
		model.set_prop("id", id)
		_close_modal()
		_restore_gd_entry(old)
		# spawn ids are global: the copy's spawns get fresh ids when the originals keep theirs
		var taken := _other_spawn_ids()
		for i in model.list("spawns").size():
			var s: Dictionary = model.list("spawns")[i]
			if taken.has(str(s.get("id", ""))):
				model.update_entity("spawns", i, {"id": model.new_spawn_id(str(s.get("monster", "")), taken)})
		model.commit()
		_save()
		_render()
		_refresh_all()
	_open_modal("Save as", v, [["Save", func():
		var id := id_e.text.strip_edges()
		if not MapEditModel.valid_id(id):
			err.text = "Invalid id: use a-z, 0-9 and _."
			return
		if id != model.map_id() and MapEditModel.list_maps().has(id):
			err.text = "'%s' exists. Press Save again to overwrite it." % id
			if not id_e.has_meta("confirm") or id_e.get_meta("confirm") != id:
				id_e.set_meta("confirm", id)
				return
		do_save.call(id)], ["Cancel", _close_modal]])

func _dlg_help() -> void:
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 18)
	for s in SHORTCUTS:
		g.add_child(UiKit.label(s[0], 9, UiKit.C_ACCENT))
		g.add_child(UiKit.label(s[1], 9))
	var v := VBoxContainer.new()
	v.add_child(g)
	v.add_child(_hint("Full guide: docs/MAP_EDITOR.md"))
	_open_modal("Map editor shortcuts", v, [["Close", _close_modal]], 560)

## Error and warning list; a message naming a tile ("at 12,7") jumps there when clicked.
func _show_validation(v: Dictionary, title: String) -> void:
	var box := VBoxContainer.new()
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(560, mini(360, 40 + 26 * (v.errors.size() + v.warnings.size())))
	sc.add_child(box)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if v.errors.is_empty() and v.warnings.is_empty():
		box.add_child(UiKit.label("No problems found. The map is ready for the server.", 9, UiKit.C_GOOD))
	for pair in [[v.errors, "Error", UiKit.C_BAD], [v.warnings, "Warning", UiKit.C_XP]]:
		for m in pair[0]:
			var b := Button.new()
			b.flat = true
			b.focus_mode = Control.FOCUS_NONE
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.text = "%s: %s" % [pair[1], m]
			b.add_theme_font_size_override("font_size", UiKit.tsz(8))
			b.add_theme_color_override("font_color", pair[2])
			b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			b.custom_minimum_size.x = 540
			var at := _coords_in(m)
			if at.x >= 0:
				b.tooltip_text = "Click to go to %d, %d" % [at.x, at.y]
				b.pressed.connect(func(): _close_modal(); center_on_tile(at); hover = at; overlay.queue_redraw())
			box.add_child(b)
	_open_modal(title, sc, [["Close", _close_modal]], 600)

static func _coords_in(m: String) -> Vector2i:
	var re := RegEx.new()
	re.compile("(\\d+),(\\d+)")
	var r := re.search(m)
	return Vector2i(int(r.get_string(1)), int(r.get_string(2))) if r else Vector2i(-1, -1)

# ================================================================================ test in game

## Saves, starts a local dev server (own port and data folder) and a client that logs in as the
## dev admin and teleports to this map's spawn point with /tp.
func _test_in_game() -> void:
	_save(func():
		for pid in _test_pids:
			if OS.is_process_running(pid):
				OS.kill(pid)
		_test_pids.clear()
		var exe := OS.get_executable_path()
		var proj := ProjectSettings.globalize_path("res://")
		var srv := OS.create_process(exe, ["--headless", "--path", proj, "--", "--server", "--port=%d" % TEST_PORT,
			"--data-dir=%s" % TEST_DATA_DIR, "--no-backup"])
		if srv <= 0:
			message("Could not start the server (%s). See docs/MAP_EDITOR.md to test by hand." % exe, true)
			return
		_test_pids.append(srv)
		var sp := model.spawn_point()
		var say := "/tp %s %d %d@6" % [model.map_id(), sp.x, sp.y]
		message("Starting a local server on port %d; the client opens in a few seconds..." % TEST_PORT)
		get_tree().create_timer(4.0).timeout.connect(func():
			var args := ["--path", proj, "--", "--client", "--host=127.0.0.1", "--port=%d" % TEST_PORT,
				"--auto=admin:editortest:Mapper:warrior", "--register", "--say=" + say]
			if _client_shot != "":
				args.append("--shot=" + _client_shot)
			var cli := OS.create_process(exe, args)
			if cli > 0:
				_test_pids.append(cli)
				message("Client started: account admin, character Mapper, teleporting to %s %d,%d." % [model.map_id(), sp.x, sp.y])
			else:
				message("Could not start the client.", true)))

func _exit() -> void:
	_confirm_discard(func():
		for pid in _test_pids:
			if OS.is_process_running(pid):
				OS.kill(pid)
		UiKit.text_boost = 0
		if _from_game:
			Engine.remove_meta("map_editor_from_game")
			_restore_gd_entry(model.map_id())
			get_tree().root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
			get_tree().change_scene_to_file("res://main.tscn")
		else:
			get_tree().quit())

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		for pid in _test_pids:
			if OS.is_process_running(pid):
				OS.kill(pid)

# ================================================================================ screenshots

## Dev: --shots=<dir> opens real maps, drives the editor and saves viewport screenshots
## (docs/editor_screens), then quits.
func _run_screenshots(dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	await _frames(20)
	open_map("town")
	await _shot(dir, "01_town_overview.png")
	_zoom_i = ZOOMS.find(2.0)
	world.camera.zoom = Vector2(2, 2)
	center_on_tile(Vector2i(30, 22))
	_toggle_layer("grid")
	_set_selection(["decor", 0])
	_select_tool(Tool.SELECT)
	await _shot(dir, "02_town_fountain_grid_selection.png")
	_toggle_layer("grid")
	_toggle_layer("collision")
	_toggle_layer("pz")
	_toggle_layer("roofs")
	await _shot(dir, "03_town_collision_pz_overlays.png")
	_toggle_layer("collision")
	_toggle_layer("pz")
	_toggle_layer("roofs")
	open_map("greenwood")
	_set_selection(["spawns", 0])
	await _shot(dir, "04_greenwood_spawns_inspector.png")
	tabs.current_tab = 0
	search.text = "tree"
	_filter_tiles("tree")
	await _shot(dir, "05_palette_search_tree.png")
	search.text = ""
	_filter_tiles("")
	open_map("mossy_cave")
	_zoom_i = ZOOMS.find(2.0)
	world.camera.zoom = Vector2(2, 2)
	center_on_tile(model.spawn_point() + Vector2i(8, 0))
	tabs.current_tab = 1
	await _shot(dir, "06_cave_lighting_torches.png")
	tabs.current_tab = 2
	open_map("hollowmere_sewers")
	await _shot(dir, "07_sewers_creatures_tab.png")
	# a new map painted with the tools (never saved)
	var m := MapEditModel.create("demo_meadow", "Demo Meadow", 40, 26, ".", "hunt")
	m.fill_rect(Vector2i(0, 0), Vector2i(39, 25), "T", true)
	m.fill_rect(Vector2i(1, 1), Vector2i(38, 24), "T", true)
	m.line(Vector2i(2, 13), Vector2i(37, 13), ":", 3)
	m.flood_fill(Vector2i(10, 5), ",")
	m.fill_rect(Vector2i(24, 3), Vector2i(34, 9), "~")
	m.fill_rect(Vector2i(6, 17), Vector2i(14, 22), "_")
	m.fill_rect(Vector2i(6, 17), Vector2i(14, 22), "#", true)
	m.set_cell(Vector2i(10, 17), "_")
	m.paint(Vector2i(20, 20), "f", 3)
	m.add_entity("roofs", {"x": 6, "y": 17, "w": 9, "h": 5, "style": "thatch"})
	m.add_entity("spawns", {"id": "demo_meadow_wolf_1", "monster": "wolf", "center": [28, 18], "radius": 3, "count": 3, "respawn_seconds": 60})
	m.add_entity("teleports", {"pos": [2, 13], "to_map": "town", "to_pos": [59, 21]})
	m.set_cell(Vector2i(2, 13), ">")
	m.set_spawn_point(Vector2i(4, 13))
	m.clear_history()
	tabs.current_tab = 3
	_set_model(m)
	# drive the real input path: a 3x3 flower stroke with the mouse, then Ctrl+Z / Ctrl+Y
	_select_tool(Tool.PAINT)
	_set_brush(3)
	_set_tile("f", false)
	await _frames(2)
	var a := world_to_screen(Vector2(4, 9) * TS + Vector2(8, 8))
	var b := world_to_screen(Vector2(14, 9) * TS + Vector2(8, 8))
	_mouse(a, MOUSE_BUTTON_LEFT, true)
	await _frames(2)
	_motion(b)
	await _frames(2)
	_mouse(b, MOUSE_BUTTON_LEFT, false)
	await _frames(2)
	print("[check] mouse stroke painted flowers: %s (undo steps %d)" % [model.get_cell(Vector2i(9, 10)) == "f", model.undo_size()])
	_key(KEY_Z, true)
	await _frames(2)
	print("[check] Ctrl+Z undid the stroke: %s" % (model.get_cell(Vector2i(9, 10)) != "f"))
	_key(KEY_Y, true)
	await _frames(2)
	print("[check] Ctrl+Y redid the stroke: %s" % (model.get_cell(Vector2i(9, 10)) == "f"))
	_select_tool(Tool.SELECT)
	_set_brush(1)
	_set_selection(["teleports", 0])
	await _shot(dir, "08_new_map_painted.png")
	m.set_spawn_point(Vector2i(28, 5))
	m.add_entity("teleports", {"pos": [37, 20], "to_map": "nowhere", "to_pos": [1, 1]})
	_show_validation(m.validate(gd), "Cannot save: fix these problems first")
	await _shot(dir, "09_validation_messages.png")
	_close_modal()
	_dlg_help()
	await _shot(dir, "10_help_shortcuts.png")
	_close_modal()
	_dlg_new()
	await _shot(dir, "11_new_map_dialog.png")
	_close_modal()
	_restore_gd_entry("demo_meadow")
	get_tree().quit()

func _mouse(p: Vector2, button: int, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.pressed = down
	e.position = p
	e.global_position = p
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	Input.parse_input_event(e)

func _motion(p: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = p
	e.global_position = p
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	Input.parse_input_event(e)

func _key(k: Key, ctrl: bool) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k
		e.ctrl_pressed = ctrl
		e.pressed = down
		Input.parse_input_event(e)

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _shot(dir: String, file: String) -> void:
	if _render_pending:
		_render()
	await _frames(12)
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(dir.path_join(file))
	print("[shot] ", dir.path_join(file))
