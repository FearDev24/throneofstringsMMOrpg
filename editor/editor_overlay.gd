class_name MapEditorOverlay
extends Node2D
## Map editor overlays, drawn in screen space over the game's renderer so text stays crisp at
## any zoom and the map's ambient tint and lights never touch them: grid, collision, PZ,
## spawn areas, markers (spawn point, portals, footprints), selection and the tool preview.

var ed: Node                    # editor/map_editor.gd

const C_SOLID := Color(0.95, 0.2, 0.15, 0.3)
const C_PZ := Color(0.3, 0.6, 1.0, 0.3)
const C_SPAWN := Color(1.0, 0.55, 0.2)
const C_PORTAL := Color(0.72, 0.42, 1.0)
const C_START := Color(1.0, 0.85, 0.3)
const C_SELECT := Color(1.0, 0.95, 0.35)

func _draw() -> void:
	if ed == null or ed.model == null:
		return
	var m: MapEditModel = ed.model
	var gd: GameData = ed.gd
	var z: float = ed.zoom()
	var cs := MapEditModel.TS_PX * z
	var a: Rect2 = ed.map_area()
	var tl: Vector2i = ed.screen_to_tile(a.position)
	var br: Vector2i = ed.screen_to_tile(a.end)
	var x0 := maxi(0, tl.x)
	var y0 := maxi(0, tl.y)
	var x1 := mini(m.width() - 1, br.x)
	var y1 := mini(m.height() - 1, br.y)
	var font := ThemeDB.fallback_font
	var fs := UiKit.tsz(8)
	# map edge
	draw_rect(Rect2(ed.world_to_screen(Vector2.ZERO), Vector2(m.width(), m.height()) * cs), Color(0.66, 0.5, 0.27, 0.9), false, 1.0)
	if ed.layers.collision or ed.layers.pz:
		for y in range(y0, y1 + 1):
			for x in range(x0, x1 + 1):
				var t := gd.tile_for_symbol(m.grid[y][x])
				var r := _cell(Vector2i(x, y))
				if ed.layers.collision and not t.walkable:
					draw_rect(r, C_SOLID)
				if ed.layers.pz and t.pz:
					draw_rect(r, C_PZ)
					if cs >= 12:
						draw_line(r.position + Vector2(2, r.size.y - 2), r.position + Vector2(r.size.x - 2, 2), Color(0.6, 0.8, 1, 0.5), 1.0)
	if ed.layers.grid and cs >= 6:
		var gc := Color(0, 0, 0, 0.28)
		for x in range(x0, x1 + 2):
			var p: Vector2 = ed.world_to_screen(Vector2(x * MapEditModel.TS_PX, y0 * MapEditModel.TS_PX))
			draw_line(p, p + Vector2(0, (y1 - y0 + 1) * cs), gc, 1.0)
		for y in range(y0, y1 + 2):
			var p: Vector2 = ed.world_to_screen(Vector2(x0 * MapEditModel.TS_PX, y * MapEditModel.TS_PX))
			draw_line(p, p + Vector2((x1 - x0 + 1) * cs, 0), gc, 1.0)
	if ed.layers.spawns:
		for s in m.list("spawns"):
			var c := MapEditModel.entity_pos("spawns", s)
			var rad := int(s.get("radius", 0))
			var r := _rect(Rect2i(c - Vector2i(rad, rad), Vector2i(rad * 2 + 1, rad * 2 + 1)))
			draw_rect(r, Color(C_SPAWN, 0.12))
			draw_rect(r, Color(C_SPAWN, 0.85), false, 1.0)
			var md: Defs.MonsterDefinition = gd.monsters.get(str(s.get("monster", "")))
			_text(r.position + Vector2(3, fs + 2), "%s x%d  %ds" % [md.name if md else s.get("monster", "?"), int(s.get("count", 0)), int(s.get("respawn_seconds", 0))], C_SPAWN, font, fs)
	if ed.layers.markers:
		for kind in ["decor", "roofs"]:
			if ed.tool == ed.Tool.SELECT:
				for e in m.list(kind):
					draw_rect(_rect(MapEditModel.entity_rect(kind, e)), Color(1, 1, 1, 0.45), false, 1.0)
		for t in m.list("teleports"):
			var p := MapEditModel.entity_pos("teleports", t)
			var r := _cell(p)
			draw_rect(r.grow(-1), C_PORTAL, false, 2.0)
			var to := MapEditModel._v(t.get("to_pos", [0, 0]))
			_text(r.position + Vector2(0, -4), "-> %s %d,%d" % [t.get("to_map", ""), to.x, to.y], C_PORTAL, font, fs)
		var sp := m.spawn_point()
		var sr := _cell(sp)
		draw_rect(sr.grow(-1), C_START, false, 2.0)
		_text(sr.position + Vector2(0, -4), "START", C_START, font, fs)
	# selection
	if not ed.selection.is_empty():
		var sel_r: Rect2i
		if ed.selection[0] == "spawn_point":
			sel_r = Rect2i(m.spawn_point(), Vector2i.ONE)
		else:
			var e := m.get_entity(ed.selection[0], ed.selection[1])
			if not e.is_empty():
				sel_r = MapEditModel.entity_rect(ed.selection[0], e)
		if sel_r.size != Vector2i.ZERO:
			var r := _rect(sel_r).grow(2)
			draw_rect(r, Color(0, 0, 0, 0.8), false, 4.0)
			draw_rect(r, C_SELECT, false, 2.0)
	_draw_preview(m, font, fs)

func _draw_preview(m: MapEditModel, font: Font, fs: int) -> void:
	var h: Vector2i = ed.hover
	if not m.in_bounds(h):
		return
	var tool: int = ed.tool
	var T = ed.Tool
	var col := Color(1, 1, 1, 0.9)
	if ed.drag_button != 0 and tool in [T.RECT, T.ROOF]:
		var r := MapEditModel.rect_between(ed.drag_start, h)
		draw_rect(_rect(r), Color(1, 1, 1, 0.18))
		draw_rect(_rect(r), col, false, 2.0)
		_text(_rect(r).end + Vector2(4, 0), "%dx%d" % [r.size.x, r.size.y], col, font, fs)
		return
	if ed.drag_button != 0 and tool == T.LINE:
		for p in MapEditModel.line_cells(ed.drag_start, h):
			for q in m.brush_cells(p, ed.brush):
				draw_rect(_cell(q), Color(1, 1, 1, 0.22))
		return
	if tool in [T.PAINT, T.ERASE, T.PZ, T.LINE]:
		var r := _rect(Rect2i(h - Vector2i.ONE * ((ed.brush - 1) / 2), Vector2i.ONE * ed.brush))
		draw_rect(r, Color(1, 0.4, 0.35) if tool == T.ERASE else (Color(0.5, 0.75, 1) if tool == T.PZ else col), false, 2.0)
	elif tool == T.PLACE and not ed.place.is_empty() and ed.place.kind == "decor":
		var f: Dictionary = ed.place.fields
		var r := Rect2i(h.x - int(f.w) / 2, h.y - int(f.h) + 1, int(f.w), int(f.h))
		draw_rect(_rect(r), Color(1, 1, 1, 0.15))
		draw_rect(_rect(r), col, false, 2.0)
	else:
		draw_rect(_cell(h), col, false, 1.0)

func _cell(p: Vector2i) -> Rect2:
	return _rect(Rect2i(p, Vector2i.ONE))

func _rect(r: Rect2i) -> Rect2:
	var z: float = ed.zoom()
	return Rect2(ed.world_to_screen(Vector2(r.position) * MapEditModel.TS_PX), Vector2(r.size) * MapEditModel.TS_PX * z)

func _text(p: Vector2, s: String, c: Color, font: Font, fs: int) -> void:
	draw_string_outline(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0, 0, 0, 0.9))
	draw_string(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, c)
