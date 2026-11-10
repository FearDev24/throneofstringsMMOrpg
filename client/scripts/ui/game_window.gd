class_name GameWindow
extends PanelContainer
## Base for on-demand windows (centered, closable, content rebuilt by refresh()).

var gc: Node                   # GameClient
var body: VBoxContainer
var scroll: ScrollContainer
var title_label: Label
var window_id := ""
var dock := "center"           # center | left | right (initial placement)
var user_moved := false        # dragged by its title bar: keep the player's position
var _drag_from := Vector2.INF
var _bar: HBoxContainer
var _rule: Control
var _min_btn: Button = null
var docked := false            # PC: lives in a side column; dragging picks a column slot
var _grip: Control              # bottom-right corner: drag to resize (D-079)
var _resize_from := Vector2.INF
var _size_at_press := Vector2.ZERO
var _base_size := Vector2.ZERO  # the size the window was designed with (its smallest)
var _resized := false
## Where the player's window sizes are kept (ui_prefs [win_size] <id>).
const SIZE_SECTION := "win_size"
## Space kept between a window and the screen's edges (D-080).
const SCREEN_MARGIN := 6.0
## Dialogue-like windows: the height follows the content (set by the window, D-080).
var auto_height := false
## the smallest height of a floating window (the phone tracker goes lower: mobile audit 2026-11-09)
var min_height := 120.0
var _user_sized := false
const UI_PREFS_PATH := "user://ui_prefs.cfg"     # GameClient.UI_PREFS

func _init(p_gc: Node, title: String, min_size := Vector2(240, 160), p_id := "") -> void:
	gc = p_gc
	window_id = p_id if p_id != "" else title.to_lower()
	if UiKit.text_boost > 0 and UiKit.layout_k() > 1.0:
		# bigger text keeps its lines per row (D-078), never wider/taller than the screen
		var vs: Vector2 = p_gc.get_viewport().get_visible_rect().size if p_gc and p_gc.is_inside_tree() else Vector2(1366, 768)
		min_size = Vector2(minf(min_size.x * UiKit.layout_k(), vs.x * 0.45), minf(min_size.y * UiKit.layout_k(), vs.y - 120))
	custom_minimum_size = min_size
	mouse_filter = Control.MOUSE_FILTER_STOP
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 5)
	add_child(root)
	var bar := HBoxContainer.new()
	_bar = bar
	root.add_child(bar)
	title_label = UiKit.label(title, 9, UiKit.C_ACCENT)
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_label.mouse_filter = Control.MOUSE_FILTER_STOP
	title_label.mouse_default_cursor_shape = Control.CURSOR_MOVE
	title_label.gui_input.connect(_on_title_input)
	# room for the frame's gold corner brackets (BronzeStyleBox)
	var inset := 12.0 if UiKit.text_boost > 0 else 5.0
	var lead := Control.new()
	lead.custom_minimum_size.x = inset
	bar.add_child(lead)
	bar.add_child(title_label)
	var close_button := UiKit.button("×", close, 20, 18)
	close_button.tooltip_text = "Close"
	bar.add_child(close_button)
	var tail := Control.new()
	tail.custom_minimum_size.x = inset - 3.0
	bar.add_child(tail)
	_rule = UiKit.thread_rule()
	root.add_child(_rule)
	scroll = ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(min_size.x - 8, min_size.y - 24)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(scroll)
	body = VBoxContainer.new()
	body.add_theme_constant_override("separation", 5)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(body)
	# resize corner (D-079): stretch the window instead of scrolling
	_base_size = min_size
	var foot := HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_END
	foot.add_theme_constant_override("separation", 0)
	root.add_child(foot)
	_grip = ResizeGrip.new()
	_grip.tooltip_text = "Drag to resize"
	_grip.gui_input.connect(_on_grip_input)
	foot.add_child(_grip)
	_apply_saved_size()
	AudioService.ui("ui_open")

func _ready() -> void:
	# after the HUD has placed it: a window added to a PC side column is docked right after
	# entering the tree, and the column (not the screen) sets its size
	call_deferred("_clamp_if_floating")
	if auto_height and not _user_sized:
		# its height is only known two frames later: show it then, already at its size, so
		# it does not flash big and shrink (D-081); revealed anyway after 0.3 s
		modulate.a = 0.0
		_hidden_until_fit = true
		get_tree().create_timer(0.3).timeout.connect(_reveal)

var _hidden_until_fit := false
var _placed := false             # auto_height: centred once, on its first fit (D-083)

func _reveal() -> void:
	if _hidden_until_fit and is_instance_valid(self):
		_hidden_until_fit = false
		modulate.a = 1.0

func _clamp_if_floating() -> void:
	if not docked and is_inside_tree():
		_clamp_to_screen()
		fit_to_content()               # the first content was built before it was on screen

## Never larger than the visible area (minus a margin): on a 1600x720 phone a window designed
## 280 px tall would pass the bottom edge (D-080). Its content scrolls instead.
func _clamp_to_screen() -> void:
	var area := get_parent_area_size()
	if area.x <= 0.0 or area.y <= 0.0:
		return
	var most := area - Vector2(SCREEN_MARGIN, SCREEN_MARGIN) * 2.0
	# compare the real size too: the frame and title bar grow with the text size
	if custom_minimum_size.x > most.x or custom_minimum_size.y > most.y or size.y > most.y or size.x > most.x:
		var nv := custom_minimum_size.min(most)
		custom_minimum_size = nv
		scroll.custom_minimum_size = _scroll_for(nv)
		reset_size()
		call_deferred("refresh")            # text wraps to the narrower width

## Dialogue windows (auto_height): as tall as their content, no more (no big empty area), no
## less than a small minimum, never taller than the screen (then the content scrolls).
func fit_to_content() -> void:
	if not auto_height or _user_sized or docked or not is_inside_tree():
		return
	await get_tree().process_frame
	await get_tree().process_frame           # wrapped labels know their height after a layout
	if not is_instance_valid(self) or not is_inside_tree():
		return
	var chrome := _chrome()
	var need := body.get_combined_minimum_size().y + chrome + 4.0
	var area := get_parent_area_size()
	var most := maxf(120.0, area.y - SCREEN_MARGIN * 2.0) if area.y > 0.0 else need
	var h := clampf(need, 120.0, most)
	custom_minimum_size.y = h
	scroll.custom_minimum_size.y = maxf(40.0, h - chrome)
	size.y = 0.0
	reset_size()
	await get_tree().process_frame           # the new size is laid out: centre on it, not the old one
	if not is_instance_valid(self) or not is_inside_tree():
		return
	if gc and gc.hud and not user_moved:
		if not _placed:
			gc.hud._center(self)
			_placed = true
		else:
			# D-083: later fits keep the top where it is (the answers do not jump under the
			# pointer); the window only moves up if its bottom would pass the screen
			var bottom := area.y - SCREEN_MARGIN
			if position.y + size.y > bottom:
				position.y = maxf(SCREEN_MARGIN, bottom - size.y)
	_after_fit()
	_reveal()

## Hook for dialogue windows: runs after each fit, with the window at its final size.
func _after_fit() -> void:
	pass

## Label | value pairs in a grid (stats, D-080): the label quiet, the number bright and easy
## to find; `cols` pairs per line (1 in narrow panels).
func stats(pairs: Array, cols := 1, value_color := UiKit.C_TEXT) -> GridContainer:
	var g := GridContainer.new()
	g.columns = cols * 2
	g.add_theme_constant_override("h_separation", 10)
	g.add_theme_constant_override("v_separation", 2)
	for p in pairs:
		var k := UiKit.label(str(p[0]), 7, UiKit.C_MUTED)
		g.add_child(k)
		var v := UiKit.label(str(p[1]), 8, p[2] if p.size() > 2 else value_color)
		v.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		g.add_child(v)
	body.add_child(g)
	return g

## The bottom-right handle: three gold strokes; the cursor shows which way it stretches.
class ResizeGrip extends Control:
	var vertical_only := false
	func _init() -> void:
		custom_minimum_size = Vector2(14, 10)
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_FDIAGSIZE
	func _draw() -> void:
		var c := Color(0.85, 0.66, 0.36, 0.85)
		if vertical_only:
			for i in 3:
				draw_line(Vector2(3, 3 + i * 3), Vector2(size.x - 2, 3 + i * 3), c, 1.0)
			return
		for i in 3:
			var k := 4.0 + i * 4.0
			draw_line(Vector2(size.x - k, size.y - 1), Vector2(size.x - 1, size.y - k), c, 1.0)

## Height taken by everything around the scrolling area (title bar, rule, footer, frame):
## measured once the window is laid out (it grows with the text size), else an estimate.
func _chrome() -> float:
	if is_inside_tree() and scroll.size.y > 0.0 and size.y > scroll.size.y:
		return size.y - scroll.size.y
	return 24.0 + 2.0 * float(UiKit.tsz(9) - 9)

## Size of the scrolling area for a window size (the title bar and footer around it).
func _scroll_for(win: Vector2) -> Vector2:
	return Vector2(win.x - 8, maxf(40.0, win.y - _chrome()))

func _set_window_size(v: Vector2) -> void:
	var vs := get_viewport_rect().size if is_inside_tree() else Vector2(4096, 4096)
	var w := v.x if not docked else custom_minimum_size.x
	# docked: tall enough for a window's first controls (tabs, a line, a button), even when an
	# older saved height was smaller (UI audit 2026-10-21)
	var smallest := Vector2(minf(_base_size.x, 200.0), minf(_base_size.y, 170.0 if docked else min_height))
	var nv := Vector2(clampf(w, smallest.x, maxf(smallest.x, vs.x - 8)), clampf(v.y, smallest.y, maxf(smallest.y, vs.y - 30)))
	custom_minimum_size = nv
	scroll.custom_minimum_size = _scroll_for(nv)
	if docked:
		scroll.custom_minimum_size.x = 0.0
	reset_size()

func _on_grip_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_resize_from = event.global_position
			_size_at_press = custom_minimum_size
		elif _resize_from != Vector2.INF:
			_resize_from = Vector2.INF
			_user_sized = true
			_save_size()
			refresh()                  # text wraps to the new width
		accept_event()
	elif event is InputEventMouseMotion and _resize_from != Vector2.INF:
		var to_local := get_global_transform().affine_inverse()
		var d: Vector2 = to_local.basis_xform(event.global_position - _resize_from)
		_set_window_size(_size_at_press + (Vector2(0, d.y) if docked else d))
		_resized = true
		accept_event()

func _save_size() -> void:
	var uc := ConfigFile.new()
	uc.load(UI_PREFS_PATH)
	# docked windows keep the column's width: only their height is the player's
	uc.set_value(SIZE_SECTION, window_id + (":docked" if docked else ""), custom_minimum_size if not docked else Vector2(0, custom_minimum_size.y))
	uc.save(UI_PREFS_PATH)

func _apply_saved_size() -> void:
	var uc := ConfigFile.new()
	if uc.load(UI_PREFS_PATH) != OK:
		return
	var key := window_id + (":docked" if docked else "")
	if not uc.has_section_key(SIZE_SECTION, key):
		return
	var v = uc.get_value(SIZE_SECTION, key)
	if v is Vector2:
		_user_sized = true                   # the player chose this size: no auto height
		_set_window_size(Vector2(custom_minimum_size.x if docked or v.x <= 0 else v.x, v.y))

## Drag the window by its title bar (kept inside the screen).
func _on_title_input(event: InputEvent) -> void:
	if docked:
		# docked windows never float over the map or each other: the drag only chooses
		# a column and a place in it (a gold line shows where it will go)
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_drag_from = event.global_position
			elif _drag_from != Vector2.INF:
				_drag_from = Vector2.INF
				gc.hud.dock_drop(self, event.global_position)
		elif event is InputEventMouseMotion and _drag_from != Vector2.INF:
			gc.hud.dock_drag_preview(self, event.global_position)
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_drag_from = event.global_position - global_position if event.pressed else Vector2.INF
	elif event is InputEventMouseMotion and _drag_from != Vector2.INF:
		var vs := get_parent_area_size()
		# screen -> parent coordinates (the mobile HUD can be scaled, Menu > Interface)
		var to_parent := get_parent_control().get_global_transform().affine_inverse() if get_parent_control() else Transform2D()
		position = (to_parent * (event.global_position - _drag_from)).clamp(Vector2.ZERO, (vs - size).max(Vector2.ZERO)).round()
		user_moved = true

## PC layout: docked in the side column. Adds a "–" button that collapses the window to
## its title bar (the column keeps its panel, nothing becomes black).
func set_docked() -> void:
	docked = true
	# The outer sidebar already has the ornate bronze frame. Keep nested windows quiet.
	add_theme_stylebox_override("panel", UiKit.box(Color("15141c"), Color("504536"), 1, 0, 7))
	title_label.add_theme_color_override("font_color", Color("dbc79f"))
	_rule.visible = false
	if _min_btn:
		return
	# the column sets the width (D-080): the scroll area follows it instead of keeping the width
	# the window was created with (bigger text on 1080p made that wider than the column)
	scroll.custom_minimum_size.x = 0.0
	_grip.vertical_only = true                 # the column sets the width; height is the player's
	_grip.mouse_default_cursor_shape = Control.CURSOR_VSIZE
	_apply_saved_size()
	_full_h = custom_minimum_size.y
	_min_btn = UiKit.button("–", func(): set_collapsed(scroll.visible), 16, 14)
	_bar.add_child(_min_btn)
	_bar.move_child(_min_btn, _bar.get_child_count() - 3)   # before X (and the corner spacer)
	# move to the other side column (only meaningful when both columns exist)
	var swap := UiKit.button("<>", func(): gc.hud.swap_column(self), 18, 14)
	swap.tooltip_text = "Move to the other side"
	_bar.add_child(swap)
	_bar.move_child(swap, _bar.get_child_count() - 4)

var _full_h := 0.0

## Docked windows: folds the window to its title bar (or opens it again), like its "–" button.
func set_collapsed(on: bool) -> void:
	if _min_btn == null:
		return
	scroll.visible = not on
	_min_btn.text = "+" if on else "–"
	custom_minimum_size.y = 0.0 if on else _full_h
	reset_size()

func is_collapsed() -> bool:
	return _min_btn != null and not scroll.visible

func state() -> ClientState:
	return gc.state

func send(msg: Dictionary) -> void:
	gc.send(msg)

func refresh() -> void:
	pass

## Called by the HUD when ClientState changes; windows re-render when relevant.
func on_state_changed(_what: String) -> void:
	pass

func close() -> void:
	AudioService.ui("ui_close")
	gc.hud.close_window(self)

func row(children: Array) -> HBoxContainer:
	var h := UiKit.hbox(children)
	body.add_child(h)
	return h

## A row of buttons that wraps to the window's width instead of widening it (D-079).
func flow(children: Array) -> HFlowContainer:
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", 3)
	f.add_theme_constant_override("v_separation", 3)
	f.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for c in children:
		f.add_child(c)
	body.add_child(f)
	return f

func text(t: String, size := 8, color := UiKit.C_TEXT) -> Label:
	var l := UiKit.label(t, size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = custom_minimum_size.x - 20
	body.add_child(l)
	return l

static func item_name(id: String) -> String:
	var d := GameData.get_instance().item(id)
	return d.name if d else id

static func item_button(st: Dictionary, cb: Callable, sz := 24) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(sz, sz)
	var idef := GameData.get_instance().item(str(st["id"]))
	b.icon = AssetRegistry.texture("items", idef.icon_for(int(st.get("count", 1))) if idef else str(st["id"]))
	b.expand_icon = true
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.add_theme_font_size_override("font_size", UiKit.tsz(6))
	var c := int(st.get("count", 1))
	b.text = str(c) if c > 1 else ""
	if st.has("charges"):
		b.text = str(int(st["charges"]))
	b.tooltip_text = item_name(str(st["id"]))
	b.pressed.connect(cb)
	return b
