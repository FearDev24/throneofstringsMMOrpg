class_name MapEditorMinimap
extends Control
## The whole map at one pixel per tile (tile colours from tiles.json, portals and the spawn
## point marked) with the visible area framed. Click or drag to move the camera there.

var ed: Node                    # editor/map_editor.gd
var tex: ImageTexture

func rebuild() -> void:
	var m: MapEditModel = ed.model
	var gd: GameData = ed.gd
	var img := Image.create_empty(m.width(), m.height(), false, Image.FORMAT_RGBA8)
	var cols := {}
	for y in m.height():
		for x in m.width():
			var sym: String = m.grid[y][x]
			if not cols.has(sym):
				var t := gd.tile_for_symbol(sym)
				cols[sym] = Color(str(t.color)) if gd.tiles_by_symbol.has(sym) else Color(1, 0, 1)
			img.set_pixel(x, y, cols[sym])
	for t in m.list("teleports"):
		var p := MapEditModel.entity_pos("teleports", t)
		if m.in_bounds(p):
			img.set_pixel(p.x, p.y, Color(0.85, 0.55, 1.0))
	var sp := m.spawn_point()
	if m.in_bounds(sp):
		img.set_pixel(sp.x, sp.y, Color(1, 0.9, 0.3))
	tex = ImageTexture.create_from_image(img)
	queue_redraw()

## Where the map image sits inside the control (aspect kept, centred).
func _map_rect() -> Rect2:
	var m: MapEditModel = ed.model
	var k := minf(size.x / m.width(), size.y / m.height())
	var s := Vector2(m.width(), m.height()) * k
	return Rect2((size - s) * 0.5, s)

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.5))
	if tex == null or ed.model == null:
		return
	var r := _map_rect()
	draw_texture_rect(tex, r, false)
	draw_rect(r, UiKit.C_FRAME_GOLD, false, 1.0)
	# the part of the map on screen
	var a: Rect2 = ed.map_area()
	var tl: Vector2 = ed._screen_to_world(a.position) / MapEditModel.TS_PX
	var br: Vector2 = ed._screen_to_world(a.end) / MapEditModel.TS_PX
	var k: float = r.size.x / ed.model.width()
	var v := Rect2(r.position + tl * k, (br - tl) * k).intersection(r)
	draw_rect(v, Color(1, 1, 1, 0.9), false, 1.0)

func _gui_input(event: InputEvent) -> void:
	var go := false
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		go = true
	elif event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_LEFT):
		go = true
	if go and ed.model != null:
		var r := _map_rect()
		var t: Vector2 = (event.position - r.position) / (r.size.x / ed.model.width())
		ed.center_on(t * MapEditModel.TS_PX)
		accept_event()
