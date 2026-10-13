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
	AudioService.ui("ui_open")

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
	var full_h := custom_minimum_size.y
	_min_btn = UiKit.button("–", func():
		scroll.visible = not scroll.visible
		_min_btn.text = "–" if scroll.visible else "+"
		custom_minimum_size.y = full_h if scroll.visible else 0.0
		reset_size(), 16, 14)
	_bar.add_child(_min_btn)
	_bar.move_child(_min_btn, _bar.get_child_count() - 3)   # before X (and the corner spacer)
	# move to the other side column (only meaningful when both columns exist)
	var swap := UiKit.button("<>", func(): gc.hud.swap_column(self), 18, 14)
	swap.tooltip_text = "Move to the other side"
	_bar.add_child(swap)
	_bar.move_child(swap, _bar.get_child_count() - 4)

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
