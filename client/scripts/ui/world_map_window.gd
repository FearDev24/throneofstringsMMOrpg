class_name WorldMapWindow
extends GameWindow
## World map (lot L2, docs/tibia_reference): the whole of one map with the explored-area fog and
## the marks the minimap keeps (MapMemory), for any map this character has visited. Wheel to
## zoom, drag to pan, right-click to mark, click to walk (on the map you are on).

var canvas: MapCanvas
var map_sel := ""
var _picker: HBoxContainer

func _init(p_gc: Node) -> void:
	super(p_gc, "World map", Vector2(440, 380) if UiKit.text_boost == 0 else Vector2(620, 520), "worldmap")
	map_sel = str(state().map_id)
	_picker = HBoxContainer.new()
	_picker.add_theme_constant_override("separation", 3)
	body.add_child(_picker)
	canvas = MapCanvas.new()
	canvas.win = self
	canvas.custom_minimum_size = custom_minimum_size - Vector2(24, 70)
	body.add_child(canvas)
	text("Wheel: zoom · drag: move · right-click: mark · click: walk", 7, UiKit.C_MUTED)
	refresh()

func memory() -> MapMemory:
	return MapMemory.get_for(str(state().me.get("name", "")))

func refresh() -> void:
	UiKit.clear(_picker)
	var gd := GameData.get_instance()
	for mid in memory().visited():
		var md: Defs.MapDefinition = gd.maps.get(mid)
		if md == null:
			continue
		var id: String = mid
		var b := UiKit.button(md.name, func(): select(id), 0, 16)
		b.name = "Map_" + id
		if id == map_sel:
			b.disabled = true
			b.add_theme_color_override("font_disabled_color", UiKit.C_ACCENT)
		_picker.add_child(b)
	canvas.load_map(map_sel)

func select(id: String) -> void:
	map_sel = id
	canvas.center_on = Vector2(-1, -1)
	refresh()

class MapCanvas extends Control:
	var win: WorldMapWindow
	var tex: ImageTexture
	var md: Defs.MapDefinition
	var zoom := 3.0
	var center_on := Vector2(-1, -1)        # the tile in the middle of the view
	var _drag_from := Vector2.INF
	var _drag_moved := false
	const ZOOMS := [1.0, 2.0, 3.0, 4.0, 6.0, 8.0]

	func _init() -> void:
		clip_contents = true
		mouse_filter = Control.MOUSE_FILTER_STOP

	func load_map(id: String) -> void:
		md = GameData.get_instance().maps.get(id)
		tex = HudWidgets.Minimap.minimap_texture(md) if md else null
		if md:
			win.memory().ensure(id, md.width, md.height)
			if center_on.x < 0:
				var st: ClientState = win.state()
				center_on = Vector2(st.my_tile()) if st.map_id == id else Vector2(md.width, md.height) * 0.5
				_fit_pending = true
		queue_redraw()

	## On opening a map (UI audit 2026-10-21): the biggest zoom at which the whole map fits, when
	## it fits at 2x or more; a bigger map keeps 3x around the player.
	var _fit_pending := false
	func _fit_zoom() -> void:
		if not _fit_pending or md == null or size.x <= 0.0:
			return
		_fit_pending = false
		var fit := minf(size.x / md.width, size.y / md.height)
		var best := 3.0
		for z in ZOOMS:
			if z >= 2.0 and z <= fit:
				best = z
		zoom = best

	## The view never wanders off the map: a map smaller than the view sits in its middle; a
	## bigger one keeps its edges inside the view.
	func _origin() -> Vector2:
		var view := size / zoom
		var c := center_on
		if md:
			for k in 2:
				var span := float(md.width if k == 0 else md.height)
				c[k] = span * 0.5 if span <= view[k] else clampf(c[k], view[k] * 0.5, span - view[k] * 0.5)
		return c - view * 0.5

	func tile_at(pos: Vector2) -> Vector2i:
		return Vector2i((_origin() + pos / zoom).floor())

	func _gui_input(event: InputEvent) -> void:
		if md == null:
			return
		if event is InputEventMouseButton:
			if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
				var i := ZOOMS.find(zoom)
				zoom = ZOOMS[clampi((i if i >= 0 else 2) + (1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1), 0, ZOOMS.size() - 1)]
				queue_redraw()
				accept_event()
			elif event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
				win.memory().toggle_mark(md.id, tile_at(event.position))
				queue_redraw()
				accept_event()
			elif event.button_index == MOUSE_BUTTON_LEFT:
				if event.pressed:
					_drag_from = event.position
					_drag_moved = false
				else:
					if not _drag_moved and win.state().map_id == md.id:
						var t := tile_at(event.position)
						if t.x >= 0 and t.y >= 0 and t.x < md.width and t.y < md.height:
							win.gc.hud.minimap.tile_clicked.emit(t)      # the same walk as a minimap tap
					_drag_from = Vector2.INF
				accept_event()
		elif event is InputEventMouseMotion and _drag_from != Vector2.INF:
			var d: Vector2 = event.position - _drag_from
			if d.length() > 3.0:
				_drag_moved = true
				center_on = _origin() + size / zoom * 0.5 - d / zoom
				_drag_from = event.position
				queue_redraw()
			accept_event()

	func _process(_dt: float) -> void:
		if visible:
			queue_redraw()

	const C_PARCHMENT := Color(0.11, 0.09, 0.08)       # around the map: dark parchment, not stretched grass
	const C_GRID := Color(0.17, 0.14, 0.11)

	func _draw() -> void:
		_fit_zoom()
		draw_rect(Rect2(Vector2.ZERO, size), C_PARCHMENT)
		var gx := 0.0
		while gx < size.x:                                  # a faint chart grid every 16 px
			draw_line(Vector2(gx, 0), Vector2(gx, size.y), C_GRID, 1.0)
			gx += 16.0
		var gy := 0.0
		while gy < size.y:
			draw_line(Vector2(0, gy), Vector2(size.x, gy), C_GRID, 1.0)
			gy += 16.0
		if tex == null:
			return
		var origin := _origin()
		# only the part of the view that is on the map (outside it the texture would repeat its
		# edge colour across the whole window)
		var map_rect := Rect2(-origin * zoom, Vector2(md.width, md.height) * zoom)
		var dst := map_rect.intersection(Rect2(Vector2.ZERO, size))
		if dst.size.x <= 0.0 or dst.size.y <= 0.0:
			return
		var src := Rect2(origin + dst.position / zoom, dst.size / zoom)
		draw_rect(dst.grow(2.0), Color(0, 0, 0, 0.6), false, 2.0)            # the map's own edge
		draw_texture_rect_region(tex, dst, src)
		var fog := win.memory().fog_texture(md.id)
		if fog:
			draw_texture_rect_region(fog, dst, src)
		HudWidgets.Minimap.draw_marks(self, win.memory().marks(md.id), origin, zoom, Rect2(Vector2.ZERO, size))
		var st: ClientState = win.state()
		if st.map_id == md.id:
			var p := (Vector2(st.my_tile()) - origin + Vector2(0.5, 0.5)) * zoom
			draw_rect(Rect2(p - Vector2(2, 2), Vector2(5, 5)), Color(0.3, 1, 0.3))
			draw_rect(Rect2(p - Vector2(3, 3), Vector2(7, 7)), Color(0, 0, 0, 0.8), false, 1.0)
		draw_rect(Rect2(Vector2.ZERO, size), UiKit.C_FRAME_GOLD, false, 1.0)
		draw_string(ThemeDB.fallback_font, Vector2(6, 14), md.name, HORIZONTAL_ALIGNMENT_LEFT, size.x - 12, UiKit.tsz(8), Color(1, 1, 1, 0.9))
