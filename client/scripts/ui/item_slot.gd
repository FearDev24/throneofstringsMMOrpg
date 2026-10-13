class_name ItemSlot
extends Control
## One item cell (backpack, equipment, depot, corpse). Tap selects; press-and-drag moves
## the item. Drop rules are supplied by the owner window (`accepts` / `dropped`); every
## move is only an INTENT, and the server validates it.
##
## The cell is where items shine: a rarity frame and glow, a light sweep across rare
## icons, small effects that belong to the item (embers on a fire wand, bubbles in a
## potion...), a hover highlight, a pulsing selection and a flash when an item arrives.

signal tapped(slot: ItemSlot)

const SIZE := 22
const RARITY := ["common", "uncommon", "rare", "epic", "legendary"]
const RARITY_COL := [Color(0.8, 0.78, 0.72), Color(0.45, 0.88, 0.42), Color(0.4, 0.64, 1.0),
	Color(0.8, 0.48, 1.0), Color(1.0, 0.76, 0.28)]
## Effect colours: [main, secondary]
const FX_COL := {
	"embers": [Color(1.0, 0.72, 0.25), Color(0.95, 0.3, 0.12)],
	"frost": [Color(0.9, 0.97, 1.0), Color(0.55, 0.8, 1.0)],
	"spark": [Color(1.0, 1.0, 0.75), Color(0.6, 0.8, 1.0)],
	"venom": [Color(0.6, 0.95, 0.35), Color(0.3, 0.7, 0.2)],
	"nature": [Color(0.7, 1.0, 0.45), Color(0.95, 0.95, 0.6)],
	"holy": [Color(1.0, 0.93, 0.6), Color(1.0, 1.0, 0.9)],
	"arcane": [Color(0.85, 0.6, 1.0), Color(0.55, 0.45, 1.0)],
	"bubbles": [Color(1, 1, 1, 0.9), Color(1, 1, 1, 0.55)],
}

var stack: Dictionary = {}          # {id, count, charges?} or {} when empty
var source := ""                    # "inv" | "eq" | "store"
var index := -1                     # position in the inventory / storage list
var slot := ""                      # equipment slot name ("head", ...)
var silhouette := ""                # ui/slot_<name> shown faintly when empty
var selected := false:
	set(v):
		selected = v
		_update_process()
var accepts: Callable               # func(data: Dictionary) -> bool
var dropped: Callable               # func(data: Dictionary) -> void

var tier := 0                       # index in RARITY
var fx := ""
var _tex: Texture2D
var _t := 0.0
var _hover := false
var _flash := 0.0                   # seconds left of the "new item" flash
var _parts: Array = []              # [pos (texels), vel, age, life, color, kind]
var _spawn := 0.0
var _shine: TextureRect

static var _shine_shader: Shader
static var _pixels := {}            # texture rid -> Array[Vector2] of opaque texels

func _init(p_stack: Dictionary = {}, p_source := "", p_index := -1, p_slot := "") -> void:
	stack = p_stack
	source = p_source
	index = p_index
	slot = p_slot
	custom_minimum_size = Vector2(SIZE, SIZE)
	# never stretched by a taller row: the cell stays square (the icon is drawn square too)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_t = randf() * 10.0
	if not stack.is_empty():
		tooltip_text = GameWindow.item_name(str(stack["id"]))
		var d := item_def()
		_tex = AssetRegistry.texture("items", d.icon_for(int(stack.get("count", 1))) if d and d.icon != "" else str(stack["id"]))
		if d:
			tier = maxi(0, RARITY.find(d.rarity))
			fx = d.fx
	mouse_entered.connect(func(): _hover = true; queue_redraw())
	mouse_exited.connect(func(): _hover = false; queue_redraw())

func _ready() -> void:
	if tier >= 2 and _tex:
		_add_shine()
	_update_process()

func item_def() -> Defs.ItemDefinition:
	return GameData.get_instance().item(str(stack.get("id", ""))) if not stack.is_empty() else null

func rarity_color() -> Color:
	return RARITY_COL[tier]

## A short burst of light: the item just arrived here (looted, bought, equipped).
func flash() -> void:
	_flash = 0.6
	for k in 6:
		_emit_at(_random_texel(), Vector2.from_angle(TAU * k / 6.0) * 14.0, 0.45, Color(1, 0.95, 0.75), "star")
	_update_process()

func _update_process() -> void:
	set_process(_tex != null and (tier >= 1 or fx != "") or selected or _flash > 0.0 or not _parts.is_empty())

## The icon's square: pixel-perfect (16 px at 1x, 32 px at 2x in big cells), centred,
## whatever the cell's shape; a cell too small for 1x scales down evenly.
func _icon_rect() -> Rect2:
	var room := minf(size.x, size.y) - (4.0 if minf(size.x, size.y) >= 34.0 else 6.0)
	var tw := float(_tex.get_width()) if _tex else 16.0
	var side := tw * floorf(room / tw) if room >= tw else room
	return Rect2(((size - Vector2(side, side)) * 0.5).floor(), Vector2(side, side))

## A bigger cell (36 px: the icon at 2x) for shops, the forge and the market.
static func big(st: Dictionary, src := "", idx := -1) -> ItemSlot:
	var s := ItemSlot.new(st, src, idx)
	s.custom_minimum_size = Vector2(36, 36)
	return s

## The icon's opaque texels (cached per texture), where effects may appear.
func _texels() -> Array:
	if _tex == null:
		return []
	var key := _tex.get_rid()
	if not _pixels.has(key):
		var pts: Array = []
		var img := _tex.get_image()
		if img:
			for y in img.get_height():
				for x in img.get_width():
					if img.get_pixel(x, y).a > 0.5:
						pts.append(Vector2(x, y))
		_pixels[key] = pts
	return _pixels[key]

func _random_texel(filter := "") -> Vector2:
	var pts := _texels()
	if pts.is_empty():
		return Vector2(8, 8)
	for i in 6:
		var p: Vector2 = pts[randi() % pts.size()]
		var h := float(_tex.get_height())
		if filter == "top" and p.y > h * 0.5: continue
		if filter == "bottom" and p.y < h * 0.45: continue
		return p
	return pts[randi() % pts.size()]

func _emit_at(p: Vector2, v: Vector2, life: float, col: Color, kind := "dot") -> void:
	_parts.append([p, v, 0.0, life, col, kind])

func _process(delta: float) -> void:
	_t += delta
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - delta)
	# spawn the item's own effect
	if fx != "" and _tex:
		_spawn += delta
		var rate: float = {"embers": 0.22, "frost": 0.35, "spark": 0.3, "venom": 0.4, "nature": 0.35,
			"holy": 0.3, "arcane": 0.3, "bubbles": 0.45}.get(fx, 0.4)
		if _spawn > rate:
			_spawn = 0.0
			_spawn_fx()
	if tier >= 3 and _tex and randf() < delta * (0.9 if tier == 3 else 1.6):
		_emit_at(_random_texel(), Vector2.ZERO, 0.5, Color(1, 1, 0.92), "star")
	var alive: Array = []
	for q in _parts:
		q[2] += delta
		q[0] += q[1] * delta
		if q[2] < q[3]:
			alive.append(q)
	_parts = alive
	queue_redraw()
	if not (tier >= 1 or fx != "" or selected or _flash > 0.0 or not _parts.is_empty()):
		set_process(false)

func _spawn_fx() -> void:
	var c: Array = FX_COL.get(fx, [Color.WHITE, Color.WHITE])
	match fx:
		"embers":      # rise from the tip and cool from yellow to red
			_emit_at(_random_texel("top"), Vector2(randf_range(-2, 2), randf_range(-9, -5)), randf_range(0.6, 0.9), c[0], "ember")
		"frost":       # still twinkles and a slowly falling flake
			_emit_at(_random_texel(), Vector2.ZERO, 0.6, c[0], "star")
			if randf() < 0.4:
				_emit_at(_random_texel("bottom"), Vector2(0, 3), 0.8, c[1])
		"spark":       # quick flickers, sometimes a two-texel jag
			_emit_at(_random_texel(), Vector2.ZERO, 0.18, c[0], "jag" if randf() < 0.4 else "dot")
		"venom":       # drops that slip off the bottom
			_emit_at(_random_texel("bottom"), Vector2(0, 5), 0.7, c[0])
		"nature", "holy":   # motes drifting up
			_emit_at(_random_texel(), Vector2(randf_range(-1.5, 1.5), -4), 0.9, c[0] if randf() < 0.7 else c[1])
		"arcane":
			_emit_at(_random_texel(), Vector2.ZERO, 0.5, c[0] if randf() < 0.6 else c[1], "star")
		"bubbles":     # rise inside the liquid, gone when they reach the glass
			var pts := _texels()
			if not pts.is_empty():
				var p := _random_texel("bottom")
				_emit_at(p, Vector2(0, -4), 0.7, c[0], "bubble")

func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	# recessed cell: dark fill, darker top-left edge, lighter bottom-right edge
	draw_rect(r, UiKit.C_SLOT)
	draw_line(Vector2(0.5, 0.5), Vector2(size.x - 0.5, 0.5), UiKit.C_SLOT_DARK)
	draw_line(Vector2(0.5, 0.5), Vector2(0.5, size.y - 0.5), UiKit.C_SLOT_DARK)
	draw_line(Vector2(1, size.y - 0.5), Vector2(size.x - 0.5, size.y - 0.5), UiKit.C_SLOT_LIGHT)
	draw_line(Vector2(size.x - 0.5, 1), Vector2(size.x - 0.5, size.y - 0.5), UiKit.C_SLOT_LIGHT)
	var inner := _icon_rect()
	if stack.is_empty():
		if silhouette != "" and AssetRegistry.has_final("ui", "slot_" + silhouette):
			draw_texture_rect(AssetRegistry.texture("ui", "slot_" + silhouette), inner, false, Color(1, 1, 1, 0.55))
	else:
		var rc := rarity_color()
		if tier >= 1:
			# soft glow behind the icon (breathing from rare up) and a tinted inner rim
			var breathe := 1.0 if tier < 2 else 0.8 + 0.2 * sin(_t * 2.4)
			var c := r.get_center()
			var rad := minf(size.x, size.y) * 0.5
			for k in 4:
				draw_circle(c, rad * (1.0 - k * 0.2), Color(rc, (0.05 + 0.025 * tier) * breathe))
			draw_rect(r.grow(-1.5), Color(rc, 0.22 + 0.06 * tier), false, 1.0)
			# corner gems
			var g := 2.0 if size.x < 30 else 3.0
			for cp in [Vector2(1, 1), Vector2(size.x - 1 - g, 1), Vector2(1, size.y - 1 - g), Vector2(size.x - 1 - g, size.y - 1 - g)]:
				draw_rect(Rect2(cp, Vector2(g, g)), Color(rc, 0.85))
				draw_rect(Rect2(cp, Vector2(1, 1)), Color(1, 1, 1, 0.5))
		if _tex:
			draw_texture_rect(_tex, inner, false)
		_draw_parts(inner)
		var f := ThemeDB.fallback_font
		var label := ""
		if stack.has("charges"):
			label = str(int(stack["charges"]))
		elif int(stack.get("count", 1)) > 1:
			label = str(int(stack["count"]))
		var it := int(stack.get("tier", 0))
		if it > 0:
			_draw_tier_badge(f, it)
		if label != "":
			var w := f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 7).x
			var p := Vector2(size.x - w - 1.5, size.y - 2)
			draw_string_outline(f, p, label, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.tsz_hud(7), 2, Color(0, 0, 0, 0.9))
			draw_string(f, p, label, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.tsz_hud(7), Color(1, 1, 1))
	if _flash > 0.0:
		var k2 := _flash / 0.6
		draw_rect(r, Color(1, 0.95, 0.75, 0.25 * k2))
		draw_rect(r.grow(-0.5), Color(1, 0.9, 0.55, k2), false, 1.0)
	if _hover and not stack.is_empty():
		draw_rect(r, Color(1, 1, 1, 0.06))
		draw_rect(r.grow(-0.5), Color(rarity_color() if tier >= 1 else UiKit.C_FRAME_GOLD, 0.9), false, 1.0)
	if selected:
		draw_rect(r.grow(-0.5), Color(UiKit.C_ACCENT, 0.7 + 0.3 * sin(_t * 5.0)), false, 1.0)
		draw_rect(r.grow(-1.5), Color(UiKit.C_ACCENT, 0.25), false, 1.0)

## Item tier (Weaver's Anvil, D-056): a thread-coloured diamond with the tier number in the
## top-left corner, lit on its upper-left facets.
const C_TIER := Color(0.95, 0.55, 0.88)
func _draw_tier_badge(f: Font, t: int) -> void:
	var s := 4.0 if size.x < 30 else 5.0
	var c := Vector2(s + 0.5, s + 0.5)
	var pts := PackedVector2Array([c + Vector2(0, -s), c + Vector2(s, 0), c + Vector2(0, s), c + Vector2(-s, 0)])
	draw_colored_polygon(pts, Color(0.18, 0.06, 0.2, 0.95))
	var inner := PackedVector2Array([c + Vector2(0, -s + 1), c + Vector2(s - 1, 0), c + Vector2(0, s - 1), c + Vector2(-s + 1, 0)])
	draw_colored_polygon(inner, C_TIER.darkened(0.25))
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -s + 1), c + Vector2(0, 0), c + Vector2(-s + 1, 0)]), C_TIER.lightened(0.2))
	var txt := str(t)
	var fs := UiKit.tsz_hud(6)
	var w := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var p := Vector2(c.x - w * 0.5, c.y + fs * 0.36)
	draw_string_outline(f, p, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 2, Color(0.12, 0.02, 0.12))
	draw_string(f, p, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1))

func _draw_parts(inner: Rect2) -> void:
	if _parts.is_empty() or _tex == null:
		return
	var s := inner.size / Vector2(_tex.get_size())
	var px := s.floor().max(Vector2.ONE)
	for q in _parts:
		var k: float = q[2] / q[3]
		var a := sin(PI * k)
		var col: Color = q[4]
		var at: Vector2 = inner.position + (q[0] as Vector2).floor() * s
		match str(q[5]):
			"ember":
				col = col.lerp(FX_COL["embers"][1], k)
				draw_rect(Rect2(at, px), Color(col, a))
			"star":
				draw_rect(Rect2(at, px), Color(col, a))
				if a > 0.5:
					var arm := Color(col, 0.5 * a)
					draw_rect(Rect2(at - Vector2(px.x, 0), px), arm)
					draw_rect(Rect2(at + Vector2(px.x, 0), px), arm)
					draw_rect(Rect2(at - Vector2(0, px.y), px), arm)
					draw_rect(Rect2(at + Vector2(0, px.y), px), arm)
			"jag":
				draw_rect(Rect2(at, px), Color(col, a))
				draw_rect(Rect2(at + Vector2(px.x, px.y), px), Color(col, a * 0.7))
			"bubble":
				# only inside the liquid: stop at transparent texels
				var t := Vector2i((q[0] as Vector2).floor())
				var img_has := _texels().has(Vector2(t))
				if img_has:
					draw_rect(Rect2(at, px), Color(col, 0.65 * a))
			_:
				draw_rect(Rect2(at, px), Color(col, a))

## Rare and better icons: a band of light sweeps across them every few seconds.
func _add_shine() -> void:
	if _shine_shader == null:
		_shine_shader = Shader.new()
		_shine_shader.code = """
shader_type canvas_item;
render_mode blend_add;
uniform float period = 4.0;
uniform float offset = 0.0;
uniform float strength = 0.7;
void fragment() {
	vec4 t = texture(TEXTURE, UV);
	vec2 texel = floor(UV / TEXTURE_PIXEL_SIZE) * TEXTURE_PIXEL_SIZE;   // stay on the pixel grid
	float cyc = mod(TIME + offset, period) / 0.9;                       // the sweep takes 0.9 s
	float band = texel.x + texel.y * 0.8;
	float d = abs(band - (cyc * 2.6 - 0.5));
	float a = step(d, 0.12) * (1.0 - d / 0.12 * 0.5);
	COLOR = vec4(vec3(1.0, 0.98, 0.9), t.a * a * strength);
}
"""
	_shine = TextureRect.new()
	_shine.texture = _tex
	_shine.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_shine.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_shine.stretch_mode = TextureRect.STRETCH_SCALE
	_shine.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shine.position = _icon_rect().position
	_shine.size = _icon_rect().size
	var m := ShaderMaterial.new()
	m.shader = _shine_shader
	m.set_shader_parameter("period", [0.0, 0.0, 4.5, 3.5, 2.8][tier])
	m.set_shader_parameter("offset", randf() * 4.0)
	m.set_shader_parameter("strength", [0.0, 0.0, 0.5, 0.65, 0.8][tier])
	_shine.material = m
	add_child(_shine)
	resized.connect(func():
		_shine.position = _icon_rect().position
		_shine.size = _icon_rect().size)

func _make_custom_tooltip(_for_text: String) -> Object:
	if stack.is_empty():
		return null
	return ItemTooltip.build(item_def(), stack)

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		if not get_viewport().gui_is_dragging():
			tapped.emit(self)
			accept_event()

func _get_drag_data(_at: Vector2) -> Variant:
	if stack.is_empty() or source == "":
		return null
	var prev := TextureRect.new()
	prev.texture = _tex
	prev.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	prev.size = Vector2(20, 20)
	prev.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	prev.position = Vector2(-10, -10)
	prev.modulate = Color(1, 1, 1, 0.85)
	var holder := Control.new()
	holder.add_child(prev)
	set_drag_preview(holder)
	return {"fe4r_item": true, "src": source, "index": index, "slot": slot, "id": str(stack["id"])}

func _can_drop_data(_at: Vector2, data: Variant) -> bool:
	return data is Dictionary and data.get("fe4r_item", false) and accepts.is_valid() and accepts.call(data)

func _drop_data(_at: Vector2, data: Variant) -> void:
	if dropped.is_valid():
		dropped.call(data)
